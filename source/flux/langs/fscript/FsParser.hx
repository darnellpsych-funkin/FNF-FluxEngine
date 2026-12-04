package flux.langs.fscript;

import flux.langs.LangError;
import flux.langs.fscript.FsAst;
import flux.langs.fscript.FsLexer;

/**
 * El parser de FScript, que sigue al original (src/FScript.Language/Parser.fs) con sus
 * reglas de sangría: bloques, casos de match alineados, listas y records de varias
 * líneas, aplicación de funciones en la línea de abajo, etc.
 *
 * Lo que agrega Flux (como en F#): `-x`, `<>`, `x <- valor`, `let mutable`,
 * `f(x)` pegado (se puede seguir con `.campo`, para los objetos del juego), `::` que
 * agrupa a la derecha y parámetros con patrón (`fun (a, b) -> ...`).
 */
class FsParser
{
	var tokens:Array<FsToken>;
	var index:Int = 0;
	var file:String;
	var allowIndentedApplication:Bool = true;
	var allowBinaryNewlineSkipping:Bool = true;

	static var BUILTIN_TYPES:Array<String> = [
		'unit', 'int', 'float', 'numeric', 'bool', 'string', 'type', 'list', 'List', 'option', 'Option', 'task', 'Task', 'map', 'Map'
	];

	public function new(tokens:Array<FsToken>, file:String)
	{
		this.tokens = tokens;
		this.file = file;
	}

	public static function parse(src:String, file:String, line:Int = 1, col:Int = 1):Array<FsStmt>
		return new FsParser(FsLexer.tokenize(src, file, line, col), file).program();

	// ---------- tokens ----------

	inline function peek():FsToken
		return tokens[index];

	function peekAt(offset:Int):FsToken
	{
		var i:Int = index + offset;
		return tokens[i < tokens.length ? i : tokens.length - 1];
	}

	function next():FsToken
	{
		var t:FsToken = tokens[index];
		if (index < tokens.length - 1)
			index++;
		return t;
	}

	function match(kind:String):Bool
	{
		if (tokens[index].kind == kind)
		{
			next();
			return true;
		}
		return false;
	}

	function expect(kind:String, message:String):FsToken
	{
		var t:FsToken = tokens[index];
		if (t.kind != kind)
			throw fail(message, t);
		return next();
	}

	function expectIdent(message:String):FsToken
	{
		var t:FsToken = tokens[index];
		if (t.kind != 'IDENT')
			throw fail(message, t);
		return next();
	}

	inline function skipNewlines():Void
		while (tokens[index].kind == 'NL')
			index++;

	function fail(message:String, t:FsToken):LangError
		return new LangError(message + describe(t), t.line, file);

	static function describe(t:FsToken):String
	{
		return switch (t.kind)
		{
			case 'EOF': ' (y se terminó el archivo)';
			case 'NL' | 'INDENT' | 'DEDENT': '';
			case 'IDENT': ' (encontró "${t.value}")';
			case 'INT' | 'FLOAT' | 'BOOL': ' (encontró ${t.value})';
			case 'STR' | 'INTERP': ' (encontró un string)';
			default: ' (encontró "${t.kind}")';
		}
	}

	static inline function isUpper(name:String):Bool
	{
		var c:Int = name.charCodeAt(0);
		return name.length > 0 && c >= 'A'.code && c <= 'Z'.code;
	}

	static function isStartAtom(kind:String):Bool
	{
		return switch (kind)
		{
			case 'IDENT' | 'INT' | 'FLOAT' | 'STR' | 'INTERP' | 'BOOL' | '(' | '[' | '{' | 'let' | 'fun' | 'if' | 'raise' | 'for' | 'match' | 'typeof' | 'nameof': true;
			default: false;
		}
	}

	static function isStartPatternAtom(kind:String):Bool
	{
		return switch (kind)
		{
			case 'IDENT' | 'INT' | 'FLOAT' | 'STR' | 'BOOL' | '[' | '(' | '{': true;
			default: false;
		}
	}

	inline function mk(e:FsExprDef, from:FsExpr, to:FsExpr):FsExpr
		return new FsExpr(e, from.line, from.col, to.endLine, to.endCol);

	inline function mkTok(e:FsExprDef, from:FsToken, to:FsToken):FsExpr
		return new FsExpr(e, from.line, from.col, to.endLine, to.endCol);

	inline function mkTokExpr(e:FsExprDef, from:FsToken, to:FsExpr):FsExpr
		return new FsExpr(e, from.line, from.col, to.endLine, to.endCol);

	function lambdas(params:Array<FsParam>, body:FsExpr):FsExpr
	{
		var result:FsExpr = body;
		var i:Int = params.length - 1;
		while (i >= 0)
		{
			result = new FsExpr(ELambda(params[i], result), params[i].line, params[i].col, body.endLine, body.endCol);
			i--;
		}
		return result;
	}

	// ---------- strings interpolados ----------

	function parseInterpolated(raw:String, t:FsToken):FsExpr
	{
		var parts:Array<FsInterpPart> = [];
		var text = new StringBuf();
		var hasText:Bool = false;
		function flush()
		{
			if (hasText)
			{
				parts.push(IPText(text.toString()));
				text = new StringBuf();
				hasText = false;
			}
		}
		var i:Int = 0;
		var n:Int = raw.length;
		while (i < n)
		{
			var c:Int = raw.charCodeAt(i);
			if (c == '{'.code && i + 1 < n && raw.charCodeAt(i + 1) == '{'.code)
			{
				text.addChar('{'.code);
				hasText = true;
				i += 2;
			}
			else if (c == '}'.code && i + 1 < n && raw.charCodeAt(i + 1) == '}'.code)
			{
				text.addChar('}'.code);
				hasText = true;
				i += 2;
			}
			else if (c == '{'.code)
			{
				flush();
				var start:Int = i + 1;
				var j:Int = start;
				var depth:Int = 1;
				var inString:Bool = false;
				var escaped:Bool = false;
				while (j < n && depth > 0)
				{
					var d:Int = raw.charCodeAt(j);
					if (inString)
					{
						if (escaped)
							escaped = false;
						else if (d == '\\'.code)
							escaped = true;
						else if (d == '"'.code)
							inString = false;
					}
					else if (d == '"'.code)
						inString = true;
					else if (d == '{'.code)
						depth++;
					else if (d == '}'.code)
						depth--;
					j++;
				}
				if (depth != 0)
					throw new LangError('Un {...} sin cerrar en un string interpolado', t.line, file);
				var exprText:String = raw.substring(start, j - 1);
				if (StringTools.trim(exprText).length == 0)
					throw new LangError('Un {} vacío en un string interpolado', t.line, file);
				var line:Int = t.line;
				var col:Int = t.col + 2;
				for (k in 0...start)
				{
					if (raw.charCodeAt(k) == '\n'.code)
					{
						line++;
						col = 1;
					}
					else
						col++;
				}
				var stmts:Array<FsStmt> = FsParser.parse(exprText, file, line, col);
				var expr:FsExpr = null;
				if (stmts.length == 1)
					switch (stmts[0])
					{
						case SExpr(e):
							expr = e;
						default:
					}
				if (expr == null)
					throw new LangError('Adentro de {...} tiene que haber una sola expresión', t.line, file);
				parts.push(IPExpr(expr));
				i = j;
			}
			else if (c == '}'.code)
				throw new LangError('Un "}" suelto en un string interpolado (usa "}}")', t.line, file);
			else if (c == '\\'.code && i + 1 < n)
			{
				var e:Int = raw.charCodeAt(i + 1);
				text.addChar(e == 'n'.code ? '\n'.code : (e == 't'.code ? '\t'.code : e));
				hasText = true;
				i += 2;
			}
			else
			{
				text.addChar(c);
				hasText = true;
				i++;
			}
		}
		flush();
		if (parts.length == 0)
			parts.push(IPText(''));
		return mkTok(EInterp(parts), t, t);
	}

	// ---------- sangría ----------

	function consumeLayoutSeparators():Bool
	{
		var consumed:Bool = false;
		var progress:Bool = true;
		while (progress)
		{
			progress = false;
			while (match('NL'))
				consumed = progress = true;
			while (match('INDENT'))
				consumed = progress = true;
			while (match('DEDENT'))
				consumed = progress = true;
		}
		return consumed;
	}

	function hasTokenBeforeOnSameLine(tokenIndex:Int, line:Int):Bool
	{
		var i:Int = tokenIndex - 1;
		while (i >= 0)
		{
			var t:FsToken = tokens[i];
			switch (t.kind)
			{
				case 'NL':
					return false;
				case 'INDENT' | 'DEDENT':
					i--;
				default:
					return t.line == line;
			}
		}
		return false;
	}

	function hasTokenAfterOnSameLine(tokenIndex:Int, line:Int):Bool
	{
		var i:Int = tokenIndex + 1;
		while (i < tokens.length)
		{
			var t:FsToken = tokens[i];
			switch (t.kind)
			{
				case 'NL' | 'INDENT' | 'DEDENT':
					i++;
				default:
					return t.line == line;
			}
		}
		return false;
	}

	function checkOpener(tokenIndex:Int, t:FsToken, what:String):Void
	{
		if (!hasTokenAfterOnSameLine(tokenIndex, t.line))
			throw new LangError('El "${t.kind}" no puede quedar solo en su línea: déjalo junto al primer $what', t.line, file);
	}

	function checkCloser(tokenIndex:Int, t:FsToken, what:String):Void
	{
		if (!hasTokenBeforeOnSameLine(tokenIndex, t.line))
			throw new LangError('El "${t.kind}" no puede quedar solo en su línea: déjalo junto al último $what', t.line, file);
	}

	// ---------- tipos ----------

	function parseQualifiedTypeName():String
	{
		var name:String = expectIdent('Se esperaba el nombre de un tipo').value;
		while (match('.'))
			name += '.' + expectIdent('Se esperaba un nombre después del "."').value;
		return name;
	}

	function parseTypeParameters():Array<String>
	{
		var params:Array<String> = [];
		if (!match('<'))
			return params;
		do
		{
			var t:FsToken = peek();
			if (t.kind != 'TYVAR')
				throw fail("Se esperaba un parámetro de tipo como 'a", t);
			if (params.contains(t.value))
				throw fail("Parámetro de tipo repetido '" + t.value, t);
			next();
			params.push(t.value);
		}
		while (match(','));
		expect('>', 'Se esperaba ">" después de los parámetros de tipo');
		return params;
	}

	function parseTypeRefAtom():FsTypeRef
	{
		skipNewlines();
		var t:FsToken = peek();
		switch (t.kind)
		{
			case 'IDENT':
				var name:String = parseQualifiedTypeName();
				if (match('<'))
				{
					if (BUILTIN_TYPES.contains(name))
						throw fail('El tipo "$name" se escribe con su propia sintaxis (int list, string option...)', t);
					var args:Array<FsTypeRef> = parseTypeArguments();
					return TRApplied(name, args);
				}
				return TRName(name);
			case 'TYVAR':
				next();
				return TRVar(t.value);
			case '{':
				next();
				var structural:Bool = match('|');
				var fields:Array<FsTypeField> = [];
				function field()
				{
					var nameTok:FsToken = expectIdent('Se esperaba el nombre de un campo');
					for (f in fields)
						if (f.name == nameTok.value)
							throw fail('Campo repetido "${nameTok.value}"', nameTok);
					expect(':', 'Se esperaba ":" después del nombre del campo');
					fields.push({name: nameTok.value, type: parseTypeRef()});
				}
				if ((structural && peek().kind == '|') || (!structural && peek().kind == '}'))
					throw fail('El tipo record necesita al menos un campo', peek());
				field();
				while (match(';'))
					if ((structural && peek().kind != '|') || (!structural && peek().kind != '}'))
						field();
				if (structural)
					expect('|', 'Se esperaba "|}"');
				expect('}', 'Se esperaba "}"');
				return structural ? TRStructural(fields) : TRRecord(fields);
			case '(':
				next();
				var first:FsTypeRef = parseTypeRef();
				if (match('*'))
				{
					var items:Array<FsTypeRef> = [first, parseTypeRef()];
					while (match('*'))
						items.push(parseTypeRef());
					expect(')', 'Se esperaba ")" en el tipo tupla');
					return TRTuple(items);
				}
				expect(')', 'Se esperaba ")" en el tipo');
				return first;
			default:
				throw fail('Se esperaba un tipo', t);
		}
	}

	function parseTypeArguments():Array<FsTypeRef>
	{
		var args:Array<FsTypeRef> = [parseTypeRef()];
		while (match(','))
			args.push(parseTypeRef());
		expect('>', 'Se esperaba ">" después de los tipos');
		return args;
	}

	function parseTypeRefPostfix():FsTypeRef
	{
		var t:FsTypeRef = parseTypeRefAtom();
		while (true)
		{
			var p:FsToken = peek();
			if (p.kind != 'IDENT')
				break;
			switch (p.value)
			{
				case 'list' | 'option' | 'task':
					next();
					t = TRPostfix(t, p.value);
				case 'map':
					next();
					if (match('['))
					{
						var key:FsTypeRef = parseTypeRef();
						expect(']', 'Se esperaba "]" después del tipo de la clave');
						t = TRMap(key, t);
					}
					else
						t = TRPostfix(t, 'map');
				default:
					break;
			}
		}
		return t;
	}

	function parseTypeRef():FsTypeRef
	{
		var left:FsTypeRef = parseTypeRefPostfix();
		if (match('->'))
			return TRFun(left, parseTypeRef());
		return left;
	}

	// ---------- parámetros ----------

	function parseParam():FsParam
	{
		skipNewlines();
		var t:FsToken = peek();
		if (t.kind == 'IDENT')
		{
			next();
			return {name: t.value, line: t.line, col: t.col};
		}
		if (t.kind == '(')
		{
			next();
			skipNewlines();
			if (match(')'))
				return {name: '()', line: t.line, col: t.col};
			if (peek().kind == 'IDENT' && peekAt(1).kind == ':')
			{
				var nameTok:FsToken = next();
				next();
				parseTypeRef();
				expect(')', 'Se esperaba ")" después del parámetro con tipo');
				return {name: nameTok.value, line: t.line, col: t.col};
			}
			// Flux: un patrón, como fun (a, b) -> ...
			var pattern:FsPattern = parsePatternCons();
			if (match(','))
			{
				var items:Array<FsPattern> = [pattern, parsePatternCons()];
				while (match(','))
					items.push(parsePatternCons());
				pattern = new FsPattern(PTuple(items), t.line);
			}
			expect(')', 'Se esperaba ")" después del parámetro');
			switch (pattern.p)
			{
				case PVar(name):
					return {name: name, line: t.line, col: t.col};
				default:
					return {name: '<patrón>', line: t.line, col: t.col, pattern: pattern};
			}
		}
		throw fail('Se esperaba un parámetro', t);
	}

	function parseParamsAligned():Array<FsParam>
	{
		var args:Array<FsParam> = [];
		var firstCol:Int = -1;
		while (true)
		{
			var sawNewline:Bool = false;
			while (match('NL'))
				sawNewline = true;
			while (match('INDENT')) {}
			while (match('DEDENT')) {}
			var k:String = peek().kind;
			if (k != 'IDENT' && k != '(')
				break;
			var param:FsParam = parseParam();
			if (firstCol < 0)
				firstCol = param.col;
			else if (sawNewline && param.col != firstCol)
				throw new LangError('Los parámetros de un let en varias líneas tienen que estar alineados', param.line, file);
			args.push(param);
		}
		return args;
	}

	// ---------- type ----------

	function parseTypeDecl():FsStmt
	{
		var typeTok:FsToken = expect('type', 'Se esperaba "type"');
		var isRec:Bool = match('rec');
		var nameTok:FsToken = expectIdent('Se esperaba el nombre del tipo después de "type"');
		var name:String = nameTok.value;
		var params:Array<String> = parseTypeParameters();
		if (params.length > 0 && BUILTIN_TYPES.contains(name))
			throw fail('El nombre "$name" es de un tipo de FScript', nameTok);
		skipNewlines();
		expect('=', 'Se esperaba "=" en el type');
		var hasOuterIndent:Bool = false;
		if (match('NL'))
		{
			while (match('NL')) {}
			if (match('INDENT'))
				hasOuterIndent = true;
		}
		var fields:Array<FsTypeField> = [];
		var cases:Array<FsUnionCase> = [];
		switch (peek().kind)
		{
			case '{':
				var lbIndex:Int = index;
				var lb:FsToken = next();
				checkOpener(lbIndex, lb, 'campo');
				function field():Int
				{
					skipNewlines();
					var fieldTok:FsToken = expectIdent('Se esperaba el nombre de un campo');
					skipNewlines();
					expect(':', 'Se esperaba ":" después del nombre del campo');
					fields.push({name: fieldTok.value, type: parseTypeRef()});
					return fieldTok.col;
				}
				var firstCol:Int = field();
				var done:Bool = false;
				while (!done)
				{
					if (match(';'))
					{
						if (peek().kind != '}')
							field();
						else
							done = true;
					}
					else
					{
						var sawNewline:Bool = false;
						while (match('NL'))
							sawNewline = true;
						while (match('INDENT')) {}
						while (match('DEDENT')) {}
						if (sawNewline)
						{
							switch (peek().kind)
							{
								case '}':
									done = true;
								case 'IDENT':
									if (field() != firstCol)
										throw fail('Los campos del type tienen que estar alineados', peek());
								default:
									throw fail('Se esperaba un campo o "}"', peek());
							}
						}
						else
							done = true;
					}
				}
				var rbIndex:Int = index;
				var rb:FsToken = expect('}', 'Se esperaba "}" en el type');
				checkCloser(rbIndex, rb, 'campo');
			case '|' | 'IDENT':
				function unionCase()
				{
					skipNewlines();
					match('|');
					var caseTok:FsToken = expectIdent('Se esperaba el nombre de un caso');
					if (!isUpper(caseTok.value))
						throw fail('Los casos de una unión empiezan con mayúscula', caseTok);
					skipNewlines();
					cases.push({name: caseTok.value, payload: match('of') ? parseTypeRef() : null});
				}
				unionCase();
				while (true)
				{
					while (match('NL')) {}
					while (match('INDENT')) {}
					if (peek().kind == '|')
						unionCase();
					else
						break;
				}
			default:
				throw fail('Se esperaba un record { ... } o los casos de una unión', peek());
		}
		if (hasOuterIndent)
		{
			skipNewlines();
			if (!match('DEDENT'))
				throw fail('Se esperaba el final del type', peek());
			while (match('DEDENT')) {}
		}
		return SType(new FsTypeDef(name, params, isRec, fields, cases, typeTok.line));
	}

	// ---------- patrones ----------

	function parsePattern():FsPattern
	{
		skipNewlines();
		var t:FsToken = peek();
		switch (t.kind)
		{
			case 'IDENT':
				var name:String = t.value;
				next();
				if (name == '_')
					return new FsPattern(PWild, t.line);
				if (isUpper(name) && match('.'))
				{
					var caseTok:FsToken = expectIdent('Se esperaba el nombre del caso después del "."');
					if (!isUpper(caseTok.value))
						throw fail('Los casos de una unión empiezan con mayúscula', caseTok);
					var payload:FsPattern = isStartPatternAtom(peek().kind) ? parsePattern() : null;
					return new FsPattern(PUnion(name, caseTok.value, payload), t.line);
				}
				if (name == 'None')
					return new FsPattern(PNone, t.line);
				if (name == 'Some')
					return new FsPattern(PSome(parsePattern()), t.line);
				if (isUpper(name))
				{
					var payload:FsPattern = isStartPatternAtom(peek().kind) ? parsePattern() : null;
					return new FsPattern(PUnion(null, name, payload), t.line);
				}
				return new FsPattern(PVar(name), t.line);
			case 'INT' | 'FLOAT' | 'STR' | 'BOOL':
				next();
				return new FsPattern(PLit(t.value), t.line);
			case '-' if (peekAt(1).kind == 'INT' || peekAt(1).kind == 'FLOAT'):
				// Flux: un número negativo
				next();
				var num:FsToken = next();
				var negative:Dynamic = null;
				if (num.kind == 'INT')
					negative = -(num.value : Int);
				else
					negative = -(num.value : Float);
				return new FsPattern(PLit(negative), t.line);
			case '[':
				var lbIndex:Int = index;
				next();
				checkOpener(lbIndex, t, 'elemento');
				if (match(']'))
					return new FsPattern(PNil, t.line);
				var items:Array<FsPattern> = [parsePatternCons()];
				while (match(';'))
					if (peek().kind != ']')
						items.push(parsePatternCons());
				var rbIndex:Int = index;
				var rb:FsToken = expect(']', 'Se esperaba "]" en el patrón de lista');
				checkCloser(rbIndex, rb, 'elemento');
				var result:FsPattern = new FsPattern(PNil, rb.line);
				var i:Int = items.length - 1;
				while (i >= 0)
				{
					result = new FsPattern(PCons(items[i], result), items[i].line);
					i--;
				}
				return result;
			case '(':
				next();
				var first:FsPattern = parsePatternCons();
				if (match(','))
				{
					var items:Array<FsPattern> = [first, parsePatternCons()];
					while (match(','))
						items.push(parsePatternCons());
					expect(')', 'Se esperaba ")" después del patrón de tupla');
					return new FsPattern(PTuple(items), t.line);
				}
				expect(')', 'Se esperaba ")" después del patrón');
				return first;
			case '{':
				var lbIndex:Int = index;
				next();
				checkOpener(lbIndex, t, 'campo');
				skipNewlines();
				if (match('}'))
					return new FsPattern(PMap([], null), t.line);
				if (peek().kind == '|')
				{
					next();
					var fields:Array<FsTypeField> = [];
					function typeField()
					{
						var nameTok:FsToken = expectIdent('Se esperaba el nombre de un campo');
						expect(':', 'Se esperaba ":" en el patrón de tipo');
						fields.push({name: nameTok.value, type: parseTypeRef()});
					}
					typeField();
					while (match(';'))
						if (peek().kind != '|')
							typeField();
					expect('|', 'Se esperaba "|}"');
					var rbIndex:Int = index;
					var rb:FsToken = expect('}', 'Se esperaba "}"');
					checkCloser(rbIndex, rb, 'campo');
					return new FsPattern(PTypeRef(TRStructural(fields)), t.line);
				}
				if (peek().kind == '[')
				{
					var clauses:Array<FsMapClause> = [];
					function clause()
					{
						expect('[', 'Se esperaba "[" en la clave del patrón de map');
						var key:FsPattern = parsePatternCons();
						expect(']', 'Se esperaba "]" en la clave del patrón de map');
						skipNewlines();
						expect('=', 'Se esperaba "=" después de la clave');
						clauses.push({key: key, value: parsePatternCons()});
					}
					clause();
					skipNewlines();
					var tail:FsPattern = null;
					var done:Bool = false;
					while (!done)
					{
						if (match(';'))
						{
							skipNewlines();
							if (peek().kind == '..')
							{
								next();
								tail = parsePatternCons();
								skipNewlines();
								done = true;
							}
							else if (peek().kind == '[')
							{
								clause();
								skipNewlines();
							}
							else if (peek().kind == '}')
								done = true;
							else
								throw fail('Se esperaba otra clave o "..resto"', peek());
						}
						else if (peek().kind == '..')
						{
							next();
							tail = parsePatternCons();
							skipNewlines();
							done = true;
						}
						else if (peek().kind == '[')
						{
							clause();
							skipNewlines();
						}
						else
							done = true;
					}
					var rbIndex:Int = index;
					var rb:FsToken = expect('}', 'Se esperaba "}" en el patrón de map');
					checkCloser(rbIndex, rb, 'campo');
					return new FsPattern(PMap(clauses, tail), t.line);
				}
				// { Campo: tipo } (un patrón de tipo) o { Campo = patrón }
				var mark:Int = index;
				var isTypeRef:Bool = false;
				if (peek().kind == 'IDENT')
				{
					next();
					skipNewlines();
					isTypeRef = peek().kind == ':';
				}
				index = mark;
				if (isTypeRef)
				{
					var fields:Array<FsTypeField> = [];
					function typeField()
					{
						skipNewlines();
						var nameTok:FsToken = expectIdent('Se esperaba el nombre de un campo');
						skipNewlines();
						expect(':', 'Se esperaba ":" en el patrón de tipo');
						fields.push({name: nameTok.value, type: parseTypeRef()});
					}
					typeField();
					while (match(';'))
						if (peek().kind != '}')
							typeField();
					var rbIndex:Int = index;
					var rb:FsToken = expect('}', 'Se esperaba "}"');
					checkCloser(rbIndex, rb, 'campo');
					return new FsPattern(PTypeRef(TRRecord(fields)), t.line);
				}
				var fields:Array<FsFieldPattern> = [];
				function field()
				{
					skipNewlines();
					var nameTok:FsToken = expectIdent('Se esperaba el nombre de un campo');
					for (f in fields)
						if (f.name == nameTok.value)
							throw fail('Campo repetido "${nameTok.value}" en el patrón', nameTok);
					skipNewlines();
					expect('=', 'Se esperaba "=" en el patrón de record');
					fields.push({name: nameTok.value, pattern: parsePatternCons()});
				}
				field();
				while (match(';'))
					if (peek().kind != '}')
						field();
				var rbIndex:Int = index;
				var rb:FsToken = expect('}', 'Se esperaba "}" en el patrón de record');
				checkCloser(rbIndex, rb, 'campo');
				return new FsPattern(PRecord(fields), t.line);
			default:
				throw fail('Esto no puede ir en un patrón', t);
		}
	}

	function parsePatternCons():FsPattern
	{
		var left:FsPattern = parsePattern();
		if (match('::'))
			return new FsPattern(PCons(left, parsePatternCons()), left.line);
		return left;
	}

	// ---------- expresiones ----------

	function parseEntryExpr():FsExpr
	{
		var prevApp:Bool = allowIndentedApplication;
		var prevSkip:Bool = allowBinaryNewlineSkipping;
		allowIndentedApplication = false;
		allowBinaryNewlineSkipping = false;
		try
		{
			// el valor puede seguir en la línea de abajo, más adentro
			var progress:Bool = true;
			while (progress)
			{
				progress = false;
				while (match('NL'))
					progress = true;
				while (match('INDENT'))
					progress = true;
			}
			var e:FsExpr = parseExpr();
			allowIndentedApplication = prevApp;
			allowBinaryNewlineSkipping = prevSkip;
			return e;
		}
		catch (ex:Dynamic)
		{
			allowIndentedApplication = prevApp;
			allowBinaryNewlineSkipping = prevSkip;
			throw ex;
		}
	}

	/** Lo de adentro de ( ... ) con el "(" ya leído: (), (x) o una tupla. */
	function parseParenRest(lp:FsToken):FsExpr
	{
		if (peek().kind == ')')
			return mkTok(EUnit, lp, next());
		var first:FsExpr = parseExpr();
		if (match(','))
		{
			var items:Array<FsExpr> = [first, parseExpr()];
			while (match(','))
				items.push(parseExpr());
			return mkTok(ETuple(items), lp, expect(')', 'Se esperaba ")" después de la tupla'));
		}
		return mkTok(EParen(first), lp, expect(')', 'Se esperaba ")"'));
	}

	function parseFields(closer:String, what:String):Array<FsField>
	{
		var fields:Array<FsField> = [];
		function field()
		{
			var nameTok:FsToken = expectIdent('Se esperaba el nombre de un campo en el $what');
			skipNewlines();
			expect('=', 'Se esperaba "=" en el campo del $what');
			fields.push({name: nameTok.value, value: parseEntryExpr()});
		}
		field();
		while (true)
		{
			var hasSeparator:Bool = match(';') ? {
				consumeLayoutSeparators();
				true;
			} : consumeLayoutSeparators();
			if (hasSeparator && peek().kind != closer)
				field();
			else
				break;
		}
		return fields;
	}

	function parsePrimary():FsExpr
	{
		skipNewlines();
		var t:FsToken = peek();
		switch (t.kind)
		{
			case 'INT':
				next();
				return mkTok(EInt(t.value), t, t);
			case 'FLOAT':
				next();
				return mkTok(EFloat(t.value), t, t);
			case 'STR':
				next();
				return mkTok(EStr(t.value), t, t);
			case 'BOOL':
				next();
				return mkTok(EBool(t.value), t, t);
			case 'INTERP':
				next();
				return parseInterpolated(t.value, t);
			case 'IDENT':
				if (t.value == 'export' && peekAt(1).kind == 'let')
					throw fail('"export let" solo puede ir afuera de todo', t);
				next();
				if (t.value == 'None')
					return mkTok(ENone, t, t);
				if (t.value == 'Some')
				{
					var arg:FsExpr = parsePrimary();
					return mkTokExpr(ESome(arg), t, arg);
				}
				return mkTok(EVar(t.value), t, t);
			case '(':
				next();
				return parseParenRest(t);
			case '[':
				var lbIndex:Int = index;
				next();
				checkOpener(lbIndex, t, 'elemento');
				consumeLayoutSeparators();
				if (match(']'))
					return mkTok(EList([]), t, t);
				var first:FsExpr = parseEntryExpr();
				if (match('..'))
				{
					var second:FsExpr = parseEntryExpr();
					if (peek().kind == ';' || peek().kind == '..')
						throw fail('Un rango se escribe [a..b]', peek());
					return mkTok(ERange(first, second), t, expect(']', 'Se esperaba "]" en el rango'));
				}
				var items:Array<FsExpr> = [first];
				while (true)
				{
					var hasSeparator:Bool = match(';') ? {
						consumeLayoutSeparators();
						true;
					} : consumeLayoutSeparators();
					if (hasSeparator && peek().kind != ']')
						items.push(parseEntryExpr());
					else
						break;
				}
				var rbIndex:Int = index;
				var rb:FsToken = expect(']', 'Se esperaba "]" en la lista');
				checkCloser(rbIndex, rb, 'elemento');
				return mkTok(EList(items), t, rb);
			case '{':
				var lbIndex:Int = index;
				next();
				checkOpener(lbIndex, t, 'campo');
				consumeLayoutSeparators();
				if (match('}'))
					return mkTok(EMap([]), t, t);
				if (match('|'))
				{
					if (peek().kind == '|')
						throw fail('El record {| |} necesita al menos un campo', peek());
					// {| r with Campo = x |} o {| Campo = x |}
					var mark:Int = index;
					var target:FsExpr = parseExpr();
					skipNewlines();
					if (match('with'))
					{
						var updates:Array<FsField> = parseFields('|', 'record');
						expect('|', 'Se esperaba "|}"');
						var rbIndex:Int = index;
						var rb:FsToken = expect('}', 'Se esperaba "}"');
						checkCloser(rbIndex, rb, 'campo');
						return mkTok(ERecordUpdate(target, updates, true), t, rb);
					}
					index = mark;
					var fields:Array<FsField> = parseFields('|', 'record');
					expect('|', 'Se esperaba "|}"');
					var rbIndex:Int = index;
					var rb:FsToken = expect('}', 'Se esperaba "}"');
					checkCloser(rbIndex, rb, 'campo');
					return mkTok(ERecord(fields), t, rb);
				}
				if (peek().kind == '[' || peek().kind == '..')
				{
					var entries:Array<FsMapEntry> = [];
					function entry()
					{
						if (match('..'))
							entries.push(MESpread(parseEntryExpr()));
						else
						{
							expect('[', 'Se esperaba "[" en la clave del map');
							var key:FsExpr = parseExpr();
							expect(']', 'Se esperaba "]" después de la clave');
							skipNewlines();
							expect('=', 'Se esperaba "=" en el map');
							entries.push(MEKeyValue(key, parseEntryExpr()));
						}
					}
					entry();
					while (true)
					{
						var hasSeparator:Bool = match(';') ? {
							consumeLayoutSeparators();
							true;
						} : consumeLayoutSeparators();
						if (peek().kind == '}')
							break;
						if (!hasSeparator)
							throw fail('Se esperaba ";", otra línea o "}" en el map', peek());
						entry();
					}
					var rbIndex:Int = index;
					var rb:FsToken = expect('}', 'Se esperaba "}" en el map');
					checkCloser(rbIndex, rb, 'campo');
					return mkTok(EMap(entries), t, rb);
				}
				// { r with Campo = x } o { Campo = x }
				var mark:Int = index;
				var target:FsExpr = parseExpr();
				skipNewlines();
				if (match('with'))
				{
					var updates:Array<FsField> = parseFields('}', 'record');
					var rbIndex:Int = index;
					var rb:FsToken = expect('}', 'Se esperaba "}"');
					checkCloser(rbIndex, rb, 'campo');
					return mkTok(ERecordUpdate(target, updates, false), t, rb);
				}
				index = mark;
				var fields:Array<FsField> = parseFields('}', 'record');
				var rbIndex:Int = index;
				var rb:FsToken = expect('}', 'Se esperaba "}" en el record');
				checkCloser(rbIndex, rb, 'campo');
				return mkTok(ERecord(fields), t, rb);
			case 'let':
				return parseLetExpr();
			case 'fun':
				return parseLambda();
			case 'if':
				next();
				return parseIfRest(t);
			case 'raise':
				next();
				var value:FsExpr = parsePrimary();
				return mkTokExpr(ERaise(value), t, value);
			case 'for':
				return parseFor();
			case 'match':
				return parseMatch();
			case 'typeof':
				next();
				var nameTok:FsToken = expectIdent('Se esperaba el nombre de un tipo después de "typeof"');
				return mkTok(ETypeOf(nameTok.value), t, nameTok);
			case 'nameof':
				next();
				var nameTok:FsToken = expectIdent('Se esperaba un nombre después de "nameof"');
				return mkTok(ENameOf(nameTok.value), t, nameTok);
			case '-':
				// Flux: -x (y -f x es -(f x), como en F#)
				next();
				var value:FsExpr = parseApplication();
				switch (value.e)
				{
					case EInt(v):
						return mkTokExpr(EInt(-v), t, value);
					case EFloat(v):
						return mkTokExpr(EFloat(-v), t, value);
					default:
						return mkTokExpr(ENeg(value), t, value);
				}
			case 'INDENT':
				throw fail('Sangría de más en la expresión', t);
			case 'DEDENT':
				throw fail('Falta sangría en la expresión', t);
			default:
				throw fail('Se esperaba una expresión', t);
		}
	}

	static function isCallTarget(e:FsExpr):Bool
	{
		return switch (e.e)
		{
			case EVar(_) | EFieldGet(_, _) | EIndexGet(_, _) | ETypeApply(_, _): true;
			case EApply(_, _): e.call;
			default: false;
		}
	}

	function parsePostfix():FsExpr
	{
		var expr:FsExpr = parsePrimary();
		while (true)
		{
			var t:FsToken = peek();
			if (t.kind == '.')
			{
				next();
				var fieldTok:FsToken = expectIdent('Se esperaba el nombre de un campo después del "."');
				expr = new FsExpr(EFieldGet(expr, fieldTok.value), expr.line, expr.col, fieldTok.endLine, fieldTok.endCol);
			}
			else if (t.kind == '<' && t.line == expr.endLine && t.col == expr.endCol && expr.e.match(EVar(_) | EFieldGet(_, _)))
			{
				// f<Tipo>: los tipos no se usan al correr
				var mark:Int = index;
				next();
				var types:Array<FsTypeRef> = null;
				try
				{
					types = parseTypeArguments();
				}
				catch (e:LangError)
					types = null;
				if (types == null)
				{
					index = mark;
					break;
				}
				switch (expr.e)
				{
					case EVar(name) if (BUILTIN_TYPES.contains(name)):
						throw new LangError('El tipo "$name" se escribe con su propia sintaxis', expr.line, file);
					default:
				}
				var closing:FsToken = tokens[index - 1];
				expr = new FsExpr(ETypeApply(expr, types), expr.line, expr.col, closing.endLine, closing.endCol);
			}
			else if (t.kind == '[')
			{
				// xs[0]: pegado a lo de antes y con algo adentro
				if (t.line == expr.endLine && t.col == expr.endCol && peekAt(1).kind != ']')
				{
					next();
					var key:FsExpr = parseExpr();
					var rb:FsToken = expect(']', 'Se esperaba "]" después del índice');
					expr = new FsExpr(EIndexGet(expr, key), expr.line, expr.col, rb.endLine, rb.endCol);
				}
				else
					break;
			}
			else if (t.kind == '(' && t.line == expr.endLine && t.col == expr.endCol && isCallTarget(expr))
			{
				// Flux: f(x) pegado, como un método de F#: game.boyfriend.playAnim("hey", true).x
				next();
				var arg:FsExpr = parseParenRest(t);
				expr = new FsExpr(EApply(expr, arg), expr.line, expr.col, arg.endLine, arg.endCol);
				expr.call = true;
			}
			else
				break;
		}
		return expr;
	}

	function parseApplication():FsExpr
	{
		var expr:FsExpr = parsePostfix();
		var hasMultilineArgBlock:Bool = false;
		while (true)
		{
			var t:FsToken = peek();
			if (t.line == expr.endLine && isStartAtom(t.kind))
			{
				var arg:FsExpr = parsePostfix();
				expr = mk(EApply(expr, arg), expr, arg);
				continue;
			}
			var mark:Int = index;
			var sawNewline:Bool = false;
			while (match('NL'))
				sawNewline = true;
			if (sawNewline && allowIndentedApplication)
			{
				if (match('INDENT'))
					hasMultilineArgBlock = true;
				var candidate:FsToken = peek();
				// un argumento en la línea de abajo, más a la derecha que la función
				if (candidate.col > expr.col && isStartAtom(candidate.kind))
				{
					var arg:FsExpr = parsePostfix();
					expr = mk(EApply(expr, arg), expr, arg);
					continue;
				}
				if (hasMultilineArgBlock && candidate.kind == 'DEDENT')
				{
					next();
					break;
				}
			}
			index = mark;
			break;
		}
		return expr;
	}

	static function precedence(kind:String):Int
	{
		return switch (kind)
		{
			case '*' | '/' | '%': 7;
			case '+' | '-': 6;
			case '@': 5;
			case '::': 4;
			case '=' | '<' | '>' | '<=' | '>=' | '<>': 3;
			case '&&': 2;
			case '||': 1;
			case '|>': 0;
			default: -1;
		}
	}

	function parseBinary(minPrec:Int):FsExpr
	{
		var left:FsExpr = parseApplication();
		while (true)
		{
			if (allowBinaryNewlineSkipping)
			{
				// un operador en la línea de abajo (como |> después de un bloque) sigue la expresión
				while (true)
				{
					skipNewlines();
					var mark:Int = index;
					if (match('DEDENT') && precedence(peek().kind) >= minPrec)
						continue;
					index = mark;
					break;
				}
			}
			var op:FsToken = peek();
			var prec:Int = precedence(op.kind);
			if (prec < minPrec)
				break;
			next();
			// :: agrupa a la derecha (1 :: 2 :: [])
			var right:FsExpr = parseBinary(op.kind == '::' ? prec : prec + 1);
			left = mk(EBinOp(op.kind, left, right), left, right);
		}
		return left;
	}

	function parseIfRest(start:FsToken):FsExpr
	{
		var cond:FsExpr = parseExpr();
		skipNewlines();
		expect('then', 'Se esperaba "then"');
		var yes:FsExpr = parseExprOrBlock();
		skipNewlines();
		while (match('DEDENT'))
			skipNewlines();
		var no:FsExpr;
		switch (peek().kind)
		{
			case 'else':
				next();
				no = parseExprOrBlock();
			case 'elif':
				no = parseIfRest(next());
			default:
				throw fail('Se esperaba "else" o "elif" (en FScript el if siempre tiene else)', peek());
		}
		return mkTokExpr(EIf(cond, yes, no), start, no);
	}

	function parseFor():FsExpr
	{
		var forTok:FsToken = expect('for', 'Se esperaba "for"');
		var nameTok:FsToken = expectIdent('Se esperaba el nombre de la variable después de "for"');
		skipNewlines();
		if (peek().kind != 'IDENT' || peek().value != 'in')
			throw fail('Se esperaba "in" en el for', peek());
		next();
		var source:FsExpr = parsePostfix();
		skipNewlines();
		if (peek().kind != 'IDENT' || peek().value != 'do')
			throw fail('Se esperaba "do" en el for', peek());
		next();
		var body:FsExpr = parseExprOrBlock();
		return mkTokExpr(EFor(nameTok.value, source, body), forTok, body);
	}

	function parseLambda():FsExpr
	{
		var funTok:FsToken = expect('fun', 'Se esperaba "fun"');
		var params:Array<FsParam> = [];
		while (true)
		{
			skipNewlines();
			var k:String = peek().kind;
			if (k == 'IDENT' || k == '(')
				params.push(parseParam());
			else
				break;
		}
		if (params.length == 0)
			throw fail('La función necesita al menos un parámetro (o ())', peek());
		skipNewlines();
		expect('->', 'Se esperaba "->" en la función');
		var body:FsExpr = parseExprOrBlock();
		var result:FsExpr = body;
		var i:Int = params.length - 1;
		while (i >= 0)
		{
			result = mkTokExpr(ELambda(params[i], result), funTok, result);
			i--;
		}
		return result;
	}

	function parseMatch():FsExpr
	{
		var matchTok:FsToken = expect('match', 'Se esperaba "match"');
		var scrutinee:FsExpr = parseExpr();
		skipNewlines();
		expect('with', 'Se esperaba "with" en el match');
		var cases:Array<FsCase> = [];
		function parseCase()
		{
			skipNewlines();
			match('|');
			var pattern:FsPattern = parsePatternCons();
			skipNewlines();
			var guard:FsExpr = null;
			if (match('when'))
			{
				guard = parseExpr();
				skipNewlines();
			}
			expect('->', 'Se esperaba "->" en el caso del match');
			cases.push({pattern: pattern, guard: guard, body: parseExprOrBlock()});
		}
		if (match('NL'))
		{
			while (match('NL')) {}
			var indented:Bool = match('INDENT');
			var first:FsToken = peek();
			if (first.kind == 'EOF' || first.kind == 'DEDENT')
				throw fail('Se esperaba un caso del match', first);
			var caseCol:Int = first.col;
			if (caseCol < matchTok.col)
				throw fail('Los casos del match tienen que empezar en la columna del match o más adentro', first);
			function aligned()
			{
				if (peek().col != caseCol)
					throw fail('Los casos del match tienen que estar alineados', peek());
			}
			aligned();
			parseCase();
			while (true)
			{
				skipNewlines();
				switch (peek().kind)
				{
					case '|':
						aligned();
						parseCase();
					case 'DEDENT' if (indented):
						next();
						break;
					case 'INDENT':
						throw fail('Los casos del match tienen que estar alineados', peek());
					default:
						if (indented)
							throw fail('Se esperaba otro caso del match o el final del bloque', peek());
						break;
				}
			}
		}
		else
		{
			parseCase();
			while (true)
			{
				skipNewlines();
				if (peek().kind == '|')
					parseCase();
				else
					break;
			}
		}
		return mkTokExpr(EMatch(scrutinee, cases), matchTok, scrutinee);
	}

	/** Si después de `let` viene `mutable nombre` (de Flux). */
	function matchMutable():Bool
	{
		if (peek().kind == 'IDENT' && peek().value == 'mutable' && peekAt(1).kind == 'IDENT')
		{
			next();
			return true;
		}
		return false;
	}

	function parseLetBody(letTok:FsToken, makeBody:FsExpr->FsExpr):FsExpr
	{
		if (peek().kind == 'IDENT' && peek().value == 'in')
			throw fail('FScript no usa "in" en los let: escribe lo que sigue en la línea de abajo', peek());
		var body:FsExpr;
		if (peek().kind == 'INDENT')
		{
			next();
			body = parseBlock();
		}
		else
			body = parseExprOrBlock();
		return makeBody(body);
	}

	function parseRecGroupRest(first:FsRecBinding):Array<FsRecBinding>
	{
		var bindings:Array<FsRecBinding> = [first];
		while (true)
		{
			skipNewlines();
			if (!match('and'))
				break;
			var nameTok:FsToken = expectIdent('Se esperaba un nombre después de "and"');
			parseTypeParameters();
			var params:Array<FsParam> = parseParamsAligned();
			if (params.length == 0)
				throw fail('Cada función de "let rec ... and ..." necesita parámetros', nameTok);
			skipNewlines();
			if (match(':'))
				parseTypeRef();
			if (peek().kind == ':')
				throw fail('Los parámetros con tipo van entre paréntesis: (x: int)', peek());
			expect('=', 'Se esperaba "=" en el let');
			var value:FsExpr = parseExprOrBlock();
			bindings.push({name: nameTok.value, value: lambdas(params, value), line: nameTok.line});
		}
		return bindings;
	}

	/** Lo común de `let` (en un bloque y arriba de todo): el nombre, los parámetros y el valor. */
	function parseLetHead():
		{
			name:String,
			params:Array<FsParam>,
			pattern:FsPattern,
			value:FsExpr,
			isRec:Bool,
			mutable:Bool,
			letTok:FsToken
		}
	{
		var letTok:FsToken = expect('let', 'Se esperaba "let"');
		var isRec:Bool = match('rec');
		var mutable:Bool = false;
		var name:String = null;
		var pattern:FsPattern = null;
		var params:Array<FsParam> = [];
		var nameTok:FsToken = peek();
		if (isRec)
		{
			if (peek().kind == '(')
				throw fail('"let rec" no acepta patrones', peek());
			nameTok = expectIdent('Se esperaba un nombre después de "let rec"');
			name = nameTok.value;
			parseTypeParameters();
			params = parseParamsAligned();
			if (params.length == 0)
				throw fail('"let rec" necesita al menos un parámetro', nameTok);
		}
		else if (peek().kind == '(')
		{
			pattern = parsePatternCons();
			if (!pattern.p.match(PTuple(_)))
				throw new LangError('En un let solo se puede desarmar una tupla: let (a, b) = ...', pattern.line, file);
		}
		else
		{
			mutable = matchMutable();
			nameTok = expectIdent('Se esperaba un nombre después de "let"');
			name = nameTok.value;
			var typeParams:Array<String> = parseTypeParameters();
			params = parseParamsAligned();
			if (typeParams.length > 0 && params.length == 0)
				throw fail('Un let genérico necesita un parámetro', nameTok);
			if (mutable && params.length > 0)
				throw fail('Una función no puede ser mutable', nameTok);
		}
		skipNewlines();
		if (match(':'))
		{
			if (params.length == 0)
				throw fail('El tipo de lo que devuelve solo va en las funciones', peek());
			parseTypeRef();
		}
		if (peek().kind == ':')
			throw fail('Los parámetros con tipo van entre paréntesis: (x: int)', peek());
		expect('=', 'Se esperaba "=" en el let');
		var value:FsExpr = parseExprOrBlock();
		return {
			name: name,
			params: params,
			pattern: pattern,
			value: value,
			isRec: isRec,
			mutable: mutable,
			letTok: letTok
		};
	}

	function parseLetExpr():FsExpr
	{
		var head = parseLetHead();
		var letTok:FsToken = head.letTok;
		if (head.isRec)
		{
			var bindings:Array<FsRecBinding> = parseRecGroupRest({name: head.name, value: lambdas(head.params, head.value), line: letTok.line});
			return parseLetBody(letTok, function(body) {
				if (bindings.length == 1)
					return mkTokExpr(ELet(head.name, bindings[0].value, body, true, false), letTok, body);
				return mkTokExpr(ELetRecGroup(bindings, body), letTok, body);
			});
		}
		return parseLetBody(letTok, function(body) {
			if (head.pattern != null)
				return mkTokExpr(ELetPattern(head.pattern, head.value, body), letTok, body);
			return mkTokExpr(ELet(head.name, lambdas(head.params, head.value), body, false, head.mutable), letTok, body);
		});
	}

	function parseExprOrBlock():FsExpr
	{
		var sawNewline:Bool = false;
		while (match('NL'))
			sawNewline = true;
		if (sawNewline && match('INDENT'))
			return parseBlock();
		return parseExpr();
	}

	function parseExpr():FsExpr
	{
		var left:FsExpr = parseBinary(0);
		if (peek().kind == '<-')
		{
			// Flux: objeto.campo <- valor (y las variables de let mutable)
			next();
			var value:FsExpr = parseExprOrBlock();
			return mk(EAssign(left, value), left, value);
		}
		return left;
	}

	function parseBlock():FsExpr
	{
		var statements:Array<FsStmt> = [];
		var blockCol:Int = -1;
		while (true)
		{
			skipNewlines();
			var t:FsToken = peek();
			switch (t.kind)
			{
				case 'DEDENT':
					next();
					skipNewlines();
					var k:Int = 0;
					while (peekAt(k).kind == 'NL' || peekAt(k).kind == 'INDENT' || peekAt(k).kind == 'DEDENT')
						k++;
					var significant:FsToken = peekAt(k);
					// una línea que vuelve a la columna del bloque lo sigue (después de un argumento más adentro)
					var continuation:Bool = blockCol >= 0 && switch (significant.kind)
					{
						case 'EOF' | 'DEDENT' | ')' | ']' | '}': false;
						default: significant.col >= blockCol;
					}
					if (!continuation)
						break;
				case ')' | ']' | '}' | 'EOF':
					break;
				case 'let':
					if (blockCol < 0)
						blockCol = t.col;
					statements.push(parseLetStmt(false));
				case 'import':
					throw fail('"import" solo puede ir arriba de todo', t);
				case '#':
					throw fail('Usa import "archivo.fss" as Nombre, arriba de todo', t);
				case 'module':
					throw fail('FScript no tiene "module": el nombre sale del import', t);
				case '[' if (peekAt(1).kind == '<'):
					throw fail('Los atributos [<...>] no van adentro de un bloque', t);
				default:
					if (blockCol < 0)
						blockCol = t.col;
					statements.push(SExpr(parseExpr()));
			}
		}
		if (statements.length == 0)
			throw fail('Un bloque vacío', peek());
		return desugar(statements);
	}

	/** Las líneas de un bloque como lets uno adentro de otro (desde la última, sin recursión). */
	function desugar(stmts:Array<FsStmt>):FsExpr
	{
		var rest:FsExpr = null;
		var i:Int = stmts.length - 1;
		while (i >= 0)
		{
			var last:Bool = rest == null;
			switch (stmts[i])
			{
				case SExpr(e):
					rest = last ? e : mk(ELet('_', e, rest, false, false), e, rest);
				case SLet(_, _, _, _, line) | SLetPattern(_, _, line) | SLetRecGroup(_, line) if (last):
					throw new LangError('Un bloque no puede terminar con un let: agrega lo que devuelve', line, file);
				case SLet(name, value, isRec, mutable, line):
					rest = new FsExpr(ELet(name, value, rest, isRec, mutable), line, value.col, rest.endLine, rest.endCol);
				case SLetPattern(pattern, value, line):
					rest = new FsExpr(ELetPattern(pattern, value, rest), line, value.col, rest.endLine, rest.endCol);
				case SLetRecGroup(bindings, line):
					rest = new FsExpr(ELetRecGroup(bindings, rest), line, 1, rest.endLine, rest.endCol);
				default:
					throw new LangError('Esto solo puede ir arriba de todo', 0, file);
			}
			i--;
		}
		return rest;
	}

	function parseLetStmt(exported:Bool):FsStmt
	{
		if (exported && peekAt(1).kind == '(')
			throw fail('"export let" necesita un nombre, no una tupla', peekAt(1));
		var head = parseLetHead();
		var line:Int = head.letTok.line;
		if (head.isRec)
		{
			var bindings:Array<FsRecBinding> = parseRecGroupRest({name: head.name, value: lambdas(head.params, head.value), line: line});
			if (bindings.length == 1)
				return SLet(head.name, bindings[0].value, true, false, line);
			return SLetRecGroup(bindings, line);
		}
		if (head.pattern != null)
			return SLetPattern(head.pattern, head.value, line);
		return SLet(head.name, lambdas(head.params, head.value), false, head.mutable, line);
	}

	/** [<Nombre(args)>]: los atributos solo sirven para los backends de .NET (Import). */
	function parseAttribute():{name:String, line:Int}
	{
		expect('[', 'Se esperaba "["');
		expect('<', 'Se esperaba "<"');
		var nameTok:FsToken = expectIdent('Se esperaba el nombre del atributo');
		if (match('('))
		{
			while (true)
			{
				var arg:FsToken = next();
				if (arg.kind != 'STR' && arg.kind != 'IDENT')
					throw fail('Los argumentos de un atributo son strings o nombres', arg);
				if (!match(','))
				{
					expect(')', 'Se esperaba ")" en el atributo');
					break;
				}
			}
		}
		expect('>', 'Se esperaba ">" en el atributo');
		expect(']', 'Se esperaba "]" en el atributo');
		return {name: nameTok.value, line: nameTok.line};
	}

	function parseStmt():FsStmt
	{
		skipNewlines();
		if (peek().kind == 'IDENT' && peek().value == 'export' && peekAt(1).kind == 'let')
		{
			next();
			return parseLetStmt(true);
		}
		var importAttr:Bool = false;
		var hasAttributes:Bool = false;
		while (peek().kind == '[' && peekAt(1).kind == '<')
		{
			var attr = parseAttribute();
			hasAttributes = true;
			if (attr.name == 'Import')
				importAttr = true;
			skipNewlines();
		}
		var t:FsToken = peek();
		switch (t.kind)
		{
			case '#':
				throw fail('#include y #import ya no existen: usa import "archivo.fss" as Nombre', t);
			case 'import':
				if (hasAttributes)
					throw fail('Los import no llevan atributos', t);
				next();
				var pathTok:FsToken = next();
				if (pathTok.kind != 'STR' || StringTools.trim(pathTok.value).length == 0)
					throw fail('Se esperaba el archivo entre comillas después de "import"', pathTok);
				expect('as', 'Falta "as": import "archivo.fss" as Nombre');
				var aliasTok:FsToken = expectIdent('Se esperaba el nombre después de "as"');
				return SImport(aliasTok.value, pathTok.value, t.line);
			case 'module':
				throw fail('FScript no tiene "module": el nombre sale del import', t);
			case 'type':
				return parseTypeDecl();
			case 'let':
				if (importAttr)
				{
					next();
					var nameTok:FsToken = expectIdent('Se esperaba un nombre');
					expect(':', 'El let de un [<Import>] necesita su tipo completo');
					parseTypeRef();
					if (peek().kind == '=')
						throw fail('El let de un [<Import>] no lleva cuerpo', peek());
					return SBackendImport(nameTok.value, t.line);
				}
				return parseLetStmt(false);
			default:
				if (hasAttributes)
					throw fail('Después de un atributo va un type o un let', t);
				return SExpr(parseExpr());
		}
	}

	public function program():Array<FsStmt>
	{
		var stmts:Array<FsStmt> = [];
		skipNewlines();
		while (peek().kind != 'EOF')
		{
			if (peek().kind == 'DEDENT')
			{
				next();
				continue;
			}
			stmts.push(parseStmt());
			skipNewlines();
		}
		return stmts;
	}
}
