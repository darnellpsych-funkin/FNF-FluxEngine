package flux.langs.tscript;

import flux.langs.LangError;
import flux.langs.tscript.TsAst;
import flux.langs.tscript.TsLexer;

/** Lee los tokens de TScript y arma el programa (la gramática EBNF de la documentación de TScript). */
class TsParser
{
	var tokens:Array<TsToken>;
	var lines:Array<Int>;
	var pos:Int = 0;
	var file:String;

	public function new(code:String, ?file:String)
	{
		this.file = file;
		var lexer:TsLexer = new TsLexer(code, file);
		tokens = lexer.tokens;
		lines = lexer.lines;
	}

	/** El programa entero. */
	public function parseProgram():Array<TsStmt>
	{
		var body:Array<TsStmt> = [];
		while (!isEof())
			body.push(parseStatement());
		return body;
	}

	// ------------------------------------------------------------------
	// tokens
	// ------------------------------------------------------------------

	inline function peek(offset:Int = 0):TsToken
		return tokens[pos + offset < tokens.length ? pos + offset : tokens.length - 1];

	inline function line():Int
		return lines[pos < lines.length ? pos : lines.length - 1];

	inline function next():TsToken
		return tokens[pos < tokens.length - 1 ? pos++ : pos];

	inline function isEof():Bool
		return peek() == TEof;

	function fail(message:String):Dynamic
		throw new LangError(message, line(), file);

	function describe(token:TsToken):String
	{
		return switch (token)
		{
			case TId(n): '"$n"';
			case TKeyword(n): '"$n"';
			case TInt(v): '$v';
			case TReal(v): '$v';
			case TStr(_): 'un texto';
			case TOp(o): '"$o"';
			case TEof: 'el final del archivo';
		}
	}

	function isOp(op:String, offset:Int = 0):Bool
	{
		return switch (peek(offset))
		{
			case TOp(o): o == op;
			default: false;
		}
	}

	function isKeyword(word:String, offset:Int = 0):Bool
	{
		return switch (peek(offset))
		{
			case TKeyword(w): w == word;
			default: false;
		}
	}

	function expectOp(op:String):Void
	{
		if (!isOp(op))
			fail('Se esperaba "$op" y hay ${describe(peek())}');
		pos++;
	}

	function expectKeyword(word:String):Void
	{
		if (!isKeyword(word))
			fail('Se esperaba "$word" y hay ${describe(peek())}');
		pos++;
	}

	function maybeOp(op:String):Bool
	{
		if (isOp(op))
		{
			pos++;
			return true;
		}
		return false;
	}

	function maybeKeyword(word:String):Bool
	{
		if (isKeyword(word))
		{
			pos++;
			return true;
		}
		return false;
	}

	function identifier():String
	{
		return switch (next())
		{
			case TId(n): n;
			case TKeyword(k): fail('"$k" es una palabra reservada y no se puede usar como nombre');
			default:
				pos--;
				fail('Se esperaba un nombre y hay ${describe(peek())}');
		}
	}

	inline function stmt(s:TsStmtDef, at:Int):TsStmt
		return {s: s, line: at};

	inline function expr(e:TsExprDef, at:Int):TsExpr
		return {e: e, line: at};

	// ------------------------------------------------------------------
	// declaraciones e instrucciones
	// ------------------------------------------------------------------

	function parseStatement():TsStmt
	{
		var at:Int = line();
		switch (peek())
		{
			case TKeyword('var'):
				return parseVar();
			case TKeyword('function') if (peek(1).match(TId(_))):
				pos++;
				return stmt(SFunction(parseFunctionRest(identifier(), at)), at);
			case TKeyword('class'):
				return stmt(SClass(parseClass()), at);
			case TKeyword('namespace'):
				pos++;
				var name:String = identifier();
				return stmt(SNamespace(name, parseBraces()), at);
			case TKeyword('use') | TKeyword('from'):
				return parseUse();
			case TKeyword('include'):
				pos++;
				var path:String = switch (next())
				{
					case TStr(s): s;
					default: fail('include necesita el nombre del archivo entre comillas');
				}
				expectOp(';');
				return stmt(SInclude(path), at);
			case TOp('{'):
				return stmt(SBlock(parseBraces()), at);
			case TOp(';'):
				pos++;
				return stmt(SEmpty, at);
			case TKeyword('if'):
				pos++;
				var cond:TsExpr = parseExpression();
				expectKeyword('then');
				var then:TsStmt = parseStatement();
				var otherwise:TsStmt = maybeKeyword('else') ? parseStatement() : null;
				return stmt(SIf(cond, then, otherwise), at);
			case TKeyword('for'):
				return parseFor();
			case TKeyword('while'):
				pos++;
				var cond:TsExpr = parseExpression();
				expectKeyword('do');
				return stmt(SWhile(cond, parseStatement()), at);
			case TKeyword('do'):
				pos++;
				var body:TsStmt = parseStatement();
				expectKeyword('while');
				var cond:TsExpr = parseExpression();
				expectOp(';');
				return stmt(SDoWhile(body, cond), at);
			case TKeyword('break'):
				pos++;
				expectOp(';');
				return stmt(SBreak, at);
			case TKeyword('continue'):
				pos++;
				expectOp(';');
				return stmt(SContinue, at);
			case TKeyword('return'):
				pos++;
				var value:TsExpr = isOp(';') ? null : parseExpression();
				expectOp(';');
				return stmt(SReturn(value), at);
			case TKeyword('throw'):
				pos++;
				var value:TsExpr = parseExpression();
				expectOp(';');
				return stmt(SThrow(value), at);
			case TKeyword('try'):
				pos++;
				var body:TsStmt = parseStatement();
				expectKeyword('catch');
				expectKeyword('var');
				var name:String = identifier();
				expectKeyword('do');
				return stmt(STry(body, name, parseStatement()), at);
			case TKeyword('constructor') | TKeyword('public') | TKeyword('protected') | TKeyword('private') | TKeyword('static'):
				fail('"${switch (peek()) { case TKeyword(k): k; default: ''; }}" solo va dentro de una clase');
			default:
		}
		// asignación o expresión
		var target:TsExpr = parseExpression();
		switch (peek())
		{
			case TOp(op) if (op == '=' || op == '+=' || op == '-=' || op == '*=' || op == '/=' || op == '//=' || op == '%=' || op == '^='):
				pos++;
				checkAssignable(target);
				var value:TsExpr = parseExpression();
				expectOp(';');
				return stmt(SAssign(target, op, value), at);
			default:
		}
		expectOp(';');
		return stmt(SExpr(target), at);
	}

	function checkAssignable(target:TsExpr):Void
	{
		switch (target.e)
		{
			case EName(_) | ESuper(_) | EMember(_, _) | EIndex(_, _):
			default:
				throw new LangError('No se le puede asignar un valor a esto', target.line, file);
		}
	}

	function parseBraces():Array<TsStmt>
	{
		expectOp('{');
		var body:Array<TsStmt> = [];
		while (!isOp('}'))
		{
			if (isEof())
				fail('Falta cerrar con "}"');
			body.push(parseStatement());
		}
		pos++;
		return body;
	}

	function parseVar():TsStmt
	{
		var at:Int = line();
		expectKeyword('var');
		var names:Array<String> = [];
		var inits:Array<TsExpr> = [];
		do
		{
			names.push(identifier());
			inits.push(maybeOp('=') ? parseExpression() : null);
		}
		while (maybeOp(','));
		expectOp(';');
		return stmt(SVar(names, inits), at);
	}

	function parseParams():Array<TsParamDecl>
	{
		expectOp('(');
		var params:Array<TsParamDecl> = [];
		if (!isOp(')'))
			do
			{
				var name:String = identifier();
				params.push({name: name, def: maybeOp('=') ? parseExpression() : null});
			}
			while (maybeOp(','));
		expectOp(')');
		return params;
	}

	function parseFunctionRest(name:String, at:Int):TsFuncDecl
	{
		var params:Array<TsParamDecl> = parseParams();
		return {
			name: name,
			params: params,
			body: parseBraces(),
			line: at
		};
	}

	function parseName():Array<String>
	{
		var path:Array<String> = [identifier()];
		while (isOp('.') && peek(1).match(TId(_)))
		{
			pos++;
			path.push(identifier());
		}
		return path;
	}

	function parseUse():TsStmt
	{
		var at:Int = line();
		var from:Array<String> = null;
		if (maybeKeyword('from'))
			from = parseName();
		expectKeyword('use');
		var items:Array<TsUseItem> = [];
		do
		{
			if (maybeKeyword('namespace'))
				items.push({isNamespace: true, path: parseName(), alias: null});
			else
			{
				var path:Array<String> = parseName();
				var alias:String = null;
				if (peek().match(TId('as')))
				{
					pos++;
					alias = identifier();
				}
				items.push({isNamespace: false, path: path, alias: alias});
			}
		}
		while (maybeOp(','));
		expectOp(';');
		return stmt(SUse(from, items), at);
	}

	function parseFor():TsStmt
	{
		var at:Int = line();
		expectKeyword('for');
		if (maybeKeyword('var'))
		{
			var name:String = identifier();
			if (!peek().match(TId('in')))
				fail('Se esperaba "in" y hay ${describe(peek())}');
			pos++;
			var iterable:TsExpr = parseExpression();
			expectKeyword('do');
			return stmt(SFor(true, expr(EName(name), at), iterable, parseStatement()), at);
		}
		var first:TsExpr = parseExpression();
		if (peek().match(TId('in')))
		{
			pos++;
			switch (first.e)
			{
				case EName(_) | EMember(_, _):
				default:
					throw new LangError('La variable del for tiene que ser un nombre', first.line, file);
			}
			var iterable:TsExpr = parseExpression();
			expectKeyword('do');
			return stmt(SFor(false, first, iterable, parseStatement()), at);
		}
		expectKeyword('do');
		return stmt(SFor(false, null, first, parseStatement()), at);
	}

	function parseClass():TsClassDecl
	{
		var at:Int = line();
		expectKeyword('class');
		var name:String = identifier();
		var superName:Array<String> = null;
		if (maybeOp(':'))
			superName = parseName();
		expectOp('{');
		var decl:TsClassDecl = {
			name: name,
			superName: superName,
			members: [],
			ctor: null,
			ctorVisibility: 'public',
			superArgs: null,
			directives: [],
			line: at
		};
		var visibility:String = 'public';
		while (!maybeOp('}'))
		{
			if (isEof())
				fail('Falta cerrar la clase $name con "}"');
			switch (peek())
			{
				case TKeyword(v) if (v == 'public' || v == 'protected' || v == 'private'):
					pos++;
					expectOp(':');
					visibility = v;
				case TKeyword('constructor'):
					var ctorLine:Int = line();
					pos++;
					if (decl.ctor != null)
						fail('La clase $name ya tiene un constructor');
					var params:Array<TsParamDecl> = parseParams();
					if (maybeOp(':'))
					{
						expectKeyword('super');
						expectOp('(');
						var args:Array<TsExpr> = [];
						if (!isOp(')'))
							do
								args.push(parseExpression())
							while (maybeOp(','));
						expectOp(')');
						decl.superArgs = args;
					}
					decl.ctor = {
						name: 'constructor',
						params: params,
						body: parseBraces(),
						line: ctorLine
					};
					decl.ctorVisibility = visibility;
				case TKeyword('use') | TKeyword('from'):
					decl.directives.push(parseUse());
				case TOp(';'):
					pos++;
				default:
					var isStatic:Bool = maybeKeyword('static');
					var member:TsStmt = switch (peek())
					{
						case TKeyword('var'): parseVar();
						case TKeyword('function'):
							var fnLine:Int = line();
							pos++;
							stmt(SFunction(parseFunctionRest(identifier(), fnLine)), fnLine);
						case TKeyword('class'):
							var clsLine:Int = line();
							stmt(SClass(parseClass()), clsLine);
						case TKeyword('namespace'):
							var nsLine:Int = line();
							pos++;
							var nsName:String = identifier();
							stmt(SNamespace(nsName, parseBraces()), nsLine);
						default:
							fail('En una clase va "var", "function", "constructor", "class" o una visibilidad, y hay ${describe(peek())}');
					}
					decl.members.push({visibility: visibility, isStatic: isStatic, decl: member});
			}
		}
		return decl;
	}

	// ------------------------------------------------------------------
	// expresiones (de menor a mayor precedencia)
	// ------------------------------------------------------------------

	public function parseExpression():TsExpr
		return parseOr();

	function parseOr():TsExpr
	{
		var left:TsExpr = parseAnd();
		while (true)
		{
			var at:Int = line();
			if (maybeKeyword('or'))
				left = expr(EBinop('or', left, parseAnd()), at);
			else if (maybeKeyword('xor'))
				left = expr(EBinop('xor', left, parseAnd()), at);
			else
				return left;
		}
	}

	function parseAnd():TsExpr
	{
		var left:TsExpr = parseNot();
		while (isKeyword('and'))
		{
			var at:Int = line();
			pos++;
			left = expr(EBinop('and', left, parseNot()), at);
		}
		return left;
	}

	function parseNot():TsExpr
	{
		if (isKeyword('not'))
		{
			var at:Int = line();
			pos++;
			return expr(EUnop('not', parseNot()), at);
		}
		return parseCompare();
	}

	function parseCompare():TsExpr
	{
		var left:TsExpr = parseRange();
		while (true)
		{
			switch (peek())
			{
				case TOp(op) if (op == '==' || op == '!=' || op == '<' || op == '<=' || op == '>' || op == '>='):
					var at:Int = line();
					pos++;
					left = expr(EBinop(op, left, parseRange()), at);
				default:
					return left;
			}
		}
	}

	function parseRange():TsExpr
	{
		var left:TsExpr = parseAdd();
		while (isOp(':'))
		{
			var at:Int = line();
			pos++;
			left = expr(EBinop(':', left, parseAdd()), at);
		}
		return left;
	}

	function parseAdd():TsExpr
	{
		var left:TsExpr = parseMul();
		while (true)
		{
			switch (peek())
			{
				case TOp(op) if (op == '+' || op == '-'):
					var at:Int = line();
					pos++;
					left = expr(EBinop(op, left, parseMul()), at);
				default:
					return left;
			}
		}
	}

	function parseMul():TsExpr
	{
		var left:TsExpr = parseUnary();
		while (true)
		{
			switch (peek())
			{
				case TOp(op) if (op == '*' || op == '/' || op == '//' || op == '%'):
					var at:Int = line();
					pos++;
					left = expr(EBinop(op, left, parseUnary()), at);
				default:
					return left;
			}
		}
	}

	function parseUnary():TsExpr
	{
		switch (peek())
		{
			case TOp(op) if (op == '-' || op == '+'):
				var at:Int = line();
				pos++;
				return expr(EUnop(op, parseUnary()), at);
			default:
				return parsePower();
		}
	}

	function parsePower():TsExpr
	{
		var left:TsExpr = parsePostfix();
		while (isOp('^'))
		{
			var at:Int = line();
			pos++;
			var right:TsExpr = switch (peek())
			{
				case TOp(op) if (op == '-' || op == '+'):
					var unaryLine:Int = line();
					pos++;
					expr(EUnop(op, parsePostfix()), unaryLine);
				default: parsePostfix();
			}
			left = expr(EBinop('^', left, right), at);
		}
		return left;
	}

	function parsePostfix():TsExpr
	{
		var e:TsExpr = parsePrimary();
		while (true)
		{
			var at:Int = line();
			if (maybeOp('.'))
				e = expr(EMember(e, identifier()), at);
			else if (maybeOp('['))
			{
				var index:TsExpr = parseExpression();
				expectOp(']');
				e = expr(EIndex(e, index), at);
			}
			else if (maybeOp('('))
			{
				var args:Array<TsExpr> = [];
				var names:Array<String> = [];
				var named:Bool = false;
				if (!isOp(')'))
					do
					{
						if (peek().match(TId(_)) && isOp('=', 1))
						{
							names.push(identifier());
							pos++;
							named = true;
						}
						else
						{
							if (named)
								fail('Después de un argumento con nombre no puede ir uno sin nombre');
							names.push(null);
						}
						args.push(parseExpression());
					}
					while (maybeOp(','));
				expectOp(')');
				e = expr(ECall(e, args, names), at);
			}
			else
				return e;
		}
	}

	function parsePrimary():TsExpr
	{
		var at:Int = line();
		var token:TsToken = next();
		switch (token)
		{
			case TInt(v):
				return expr(EConst(v), at);
			case TReal(v):
				return expr(EConst(v), at);
			case TStr(s):
				// varios textos seguidos son uno solo: "abc" "def"
				var text:String = s;
				while (true)
				{
					switch (peek())
					{
						case TStr(more):
							pos++;
							text += more;
						default:
							break;
					}
				}
				return expr(EConst(text), at);
			case TKeyword('null'):
				return expr(EConst(null), at);
			case TKeyword('true'):
				return expr(EConst(true), at);
			case TKeyword('false'):
				return expr(EConst(false), at);
			case TKeyword('this'):
				return expr(EThis, at);
			case TKeyword('super'):
				expectOp('.');
				return expr(ESuper(identifier()), at);
			case TKeyword('function'):
				return parseLambda(at);
			case TId(name):
				return expr(EName(name), at);
			case TOp('('):
				var inner:TsExpr = parseExpression();
				expectOp(')');
				return inner;
			case TOp('['):
				var items:Array<TsExpr> = [];
				while (!isOp(']'))
				{
					items.push(parseExpression());
					if (!maybeOp(','))
						break;
				}
				expectOp(']');
				return expr(EArray(items), at);
			case TOp('{'):
				var keys:Array<String> = [];
				var values:Array<TsExpr> = [];
				while (!isOp('}'))
				{
					var key:String = switch (next())
					{
						case TStr(s): s;
						case TId(n): n;
						case TKeyword(k): k;
						default:
							pos--;
							fail('Una clave de un diccionario es un nombre o un texto, y hay ${describe(peek())}');
					}
					expectOp(':');
					keys.push(key);
					values.push(parseExpression());
					if (!maybeOp(','))
						break;
				}
				expectOp('}');
				return expr(EDict(keys, values), at);
			default:
				pos--;
				return fail('No se esperaba ${describe(token)}');
		}
	}

	function parseLambda(at:Int):TsExpr
	{
		var names:Array<String> = [];
		var values:Array<TsExpr> = [];
		if (maybeOp('['))
		{
			while (!isOp(']'))
			{
				if (peek().match(TId(_)) && isOp('=', 1))
				{
					names.push(identifier());
					pos++;
					values.push(parseExpression());
				}
				else
				{
					var value:TsExpr = parseExpression();
					switch (value.e)
					{
						case EName(n):
							names.push(n);
						default:
							throw new LangError('Un valor de la clausura sin nombre tiene que ser una variable (o usa nombre = valor)', value.line, file);
					}
					values.push(value);
				}
				if (!maybeOp(','))
					break;
			}
			expectOp(']');
		}
		var fn:TsFuncDecl = parseFunctionRest(null, at);
		return expr(ELambda(fn, names, values), at);
	}
}
