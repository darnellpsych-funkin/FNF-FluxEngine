package flux.langs.gdscript;

import flux.langs.gdscript.GdAst;
import flux.langs.gdscript.GdLexer.GdTok;
import flux.langs.gdscript.GdLexer.GdToken;

/**
 * GDScript para Flux: el parser. Sigue la gramática y las precedencias de Godot 4, y también
 * entiende lo de Godot 3 que se puede: `onready var`, `export var`, `setget` y `yield`.
 */
class GdParser
{
	/** El `class_name` de un archivo, o null. */
	public static function classNameOf(code:String):String
	{
		if (code == null || code.indexOf('class_name') < 0)
			return null;
		for (line in code.split('\n'))
		{
			var text:String = StringTools.trim(line);
			if (StringTools.startsWith(text, 'class_name ') || StringTools.startsWith(text, 'class_name\t'))
			{
				var word:EReg = ~/^class_name\s+([^\s#,]+)/;
				return word.match(text) ? word.matched(1) : null;
			}
		}
		return null;
	}

	var toks:Array<GdToken>;
	var p:Int = 0;

	/** Cuántos paréntesis (o corchetes, o llaves) hay abiertos: adentro no importan las líneas. */
	var grouped:Int = 0;

	/** El token con el que empezó la instrucción de ahora. */
	var start:Int = 0;

	/** La sangría del bloque de ahora. */
	var indent:Int = 0;

	/** Se está leyendo el cuerpo de una lambda: puede terminar en el paréntesis de afuera, aunque sea adentro de un if. */
	var inLambda:Bool = false;

	/** El final de la línea, cuando termina la instrucción. */
	var eol:GdToken = new GdToken(TEol, '', 0);

	function new(code:String)
		toks = GdLexer.tokenize(code);

	/** Un archivo `.gd` entero: es una clase. */
	public static function parseFile(code:String):GdClassDef
	{
		var parser:GdParser = new GdParser(code);
		var cls:GdClassDef = new GdClassDef(null);
		parser.indent = parser.toks[0].indent;
		parser.classBody(cls);
		if (parser.toks[parser.p].type != TEof)
			throw parser.badIndent(parser.toks[parser.p]);
		return cls;
	}

	/** Un archivo, o instrucciones sueltas (`runGDScript` desde Lua): esas quedan en una función `_run`. */
	public static function parseAny(code:String):GdClassDef
	{
		try
			return parseFile(code)
		catch (e:LangError)
		{
			var tokens:Array<GdToken> = GdLexer.tokenize(code);
			for (t in tokens)
				if (t.nl && t.indent == tokens[0].indent && t.type == TKeyword)
					switch (t.text)
					{
						case 'func' | 'extends' | 'class_name' | 'class' | 'signal' | 'enum' | 'static': // es un archivo
							throw e;
						default:
					}
			return parseLoose(code);
		}
	}

	static function parseLoose(code:String):GdClassDef
	{
		var parser:GdParser = new GdParser(code);
		var cls:GdClassDef = new GdClassDef(null);
		var fn:GdFuncDef = new GdFuncDef('_run', 1);
		parser.indent = parser.toks[0].indent;
		while (parser.toks[parser.p].type != TEof)
		{
			if (parser.toks[parser.p].indent != parser.indent)
				throw parser.badIndent(parser.toks[parser.p]);
			parser.statementLine(fn.body);
			if (!parser.atLineEnd())
				throw parser.fail('Sobra ${parser.tok()}');
		}
		cls.funcs.push(fn);
		return cls;
	}

	// ---------- tokens ----------

	function tok():GdToken
	{
		var t:GdToken = toks[p];
		if (t.nl && grouped == 0 && p != start)
		{
			eol.line = p > 0 ? toks[p - 1].line : t.line;
			return eol;
		}
		return t;
	}

	function advance():GdToken
	{
		var t:GdToken = tok();
		if (t.type != TEol && t.type != TEof)
			p++;
		return t;
	}

	/** El que está después del de ahora, sin mirar las líneas. */
	inline function after(count:Int = 1):GdToken
		return toks[p + count < toks.length ? p + count : toks.length - 1];

	/** No queda nada más en esta línea. */
	inline function atLineEnd():Bool
		return toks[p].nl || toks[p].type == TEof;

	function isOp(text:String):Bool
	{
		var t:GdToken = tok();
		return t.type == TOp && t.text == text;
	}

	function isKw(text:String):Bool
	{
		var t:GdToken = tok();
		return t.type == TKeyword && t.text == text;
	}

	function isName(text:String):Bool
	{
		var t:GdToken = tok();
		return t.type == TName && t.text == text;
	}

	function acceptOp(text:String):Bool
	{
		if (!isOp(text))
			return false;
		p++;
		return true;
	}

	function acceptKw(text:String):Bool
	{
		if (!isKw(text))
			return false;
		p++;
		return true;
	}

	function fail(message:String, ?t:GdToken):LangError
		return new LangError(message, (t != null ? t : tok()).line);

	function badIndent(t:GdToken):LangError
		return fail('La sangría de esta línea no coincide con la de su bloque', t);

	function expectOp(text:String, where:String):Void
	{
		if (!acceptOp(text))
			throw fail('Falta "$text" $where (hay ${tok()})');
	}

	function expectKw(text:String, where:String):Void
	{
		if (!acceptKw(text))
			throw fail('Falta "$text" $where (hay ${tok()})');
	}

	function expectName(what:String):String
	{
		var t:GdToken = tok();
		if (t.type != TName)
			throw fail('Acá va $what (hay $t)');
		p++;
		return t.text;
	}

	/** Después de un punto también puede ir una palabra del lenguaje (texto.match(...)). */
	function memberName():String
	{
		var t:GdToken = tok();
		if (t.type != TName && t.type != TKeyword)
			throw fail('Después del punto va un nombre (hay $t)');
		p++;
		return t.text;
	}

	function colon(where:String):Void
		expectOp(':', where);

	// ---------- clases ----------

	function classBody(cls:GdClassDef):Void
	{
		while (true)
		{
			var t:GdToken = toks[p];
			if (t.type == TEof)
				return;
			if (t.nl)
			{
				if (t.indent < indent)
					return;
				if (t.indent > indent)
					throw badIndent(t);
			}
			else if (t.type == TOp && t.text == ';')
			{
				p++;
				continue;
			}
			else
				throw fail('Sobra $t', t);
			start = p;
			member(cls);
		}
	}

	function member(cls:GdClassDef):Void
	{
		var onready:Bool = false;
		var exported:Bool = false;
		var isStatic:Bool = false;

		// las anotaciones pueden estar en la línea de arriba
		while (true)
		{
			var t:GdToken = tok();
			if (t.type == TAnnotation)
			{
				p++;
				if (isOp('('))
					callArgs();
				if (t.text == 'onready')
					onready = true;
				else if (StringTools.startsWith(t.text, 'export'))
					exported = true;
			}
			else if (t.type == TName && isOldKeyword(t.text)) // Godot 3
			{
				p++;
				if (t.text == 'onready')
					onready = true;
				else if (t.text == 'export')
				{
					exported = true;
					if (isOp('('))
						callArgs();
				}
			}
			else if (t.type == TKeyword && t.text == 'static')
			{
				p++;
				isStatic = true;
			}
			else if (t.type == TEol)
			{
				if (toks[p].type == TEof || toks[p].indent != indent)
					return;
				start = p;
			}
			else
				break;
		}

		var t:GdToken = tok();
		if (t.type == TEof)
			return;
		if (t.type != TKeyword)
			throw fail('Acá va una variable, una función, una señal... (hay $t). Las instrucciones van adentro de una función, como _ready()');
		p++;
		switch (t.text)
		{
			case 'var':
				var v:GdVarDef = varDef(true);
				v.onready = onready;
				v.exported = exported;
				v.isStatic = isStatic;
				cls.vars.push(v);
			case 'const':
				cls.consts.push(constDef());
			case 'func':
				var f:GdFuncDef = funcDef(expectName('el nombre de la función'), t.line);
				f.isStatic = isStatic;
				cls.funcs.push(f);
			case 'signal':
				var name:String = expectName('el nombre de la señal');
				var names:Array<String> = isOp('(') ? [for (param in funcParams(null)) param.name] : [];
				cls.signals.push({name: name, params: names, line: t.line});
			case 'enum':
				cls.enums.push(enumDef(t.line));
			case 'class':
				cls.classes.push(innerClass(t.line));
			case 'extends':
				extendsClause(cls);
			case 'class_name':
				cls.name = expectName('el nombre de la clase');
				if (acceptOp(','))
					advance(); // el ícono (Godot 3)
				if (acceptKw('extends'))
					extendsClause(cls);
			case 'pass':
			default:
				throw fail('"${t.text}" no va acá: las instrucciones van adentro de una función, como _ready()', t);
		}
		if (!atLineEnd() && !isOp(';'))
			throw fail('Sobra ${tok()}');
	}

	static function isOldKeyword(word:String):Bool
	{
		return switch (word)
		{
			case 'onready' | 'export' | 'tool' | 'remote' | 'master' | 'puppet' | 'remotesync' | 'mastersync' | 'puppetsync': true;
			default: false;
		}
	}

	function extendsClause(cls:GdClassDef):Void
	{
		var t:GdToken = tok();
		if (t.type == TStr)
		{
			p++;
			cls.parentPath = t.text;
			if (acceptOp('.'))
				cls.parent = typeRef();
		}
		else
			cls.parent = typeRef();
	}

	function innerClass(line:Int):GdClassDef
	{
		var cls:GdClassDef = new GdClassDef(expectName('el nombre de la clase'));
		cls.line = line;
		if (acceptKw('extends'))
			extendsClause(cls);
		colon('después del nombre de la clase');
		if (!atLineEnd())
		{
			start = p;
			member(cls);
			return cls;
		}
		var t:GdToken = toks[p];
		if (t.type == TEof || t.indent <= indent)
			throw fail('La clase ${cls.name} no tiene nada adentro (se puede poner "pass")', t);
		var old:Int = indent;
		indent = t.indent;
		deeper();
		classBody(cls);
		depth--;
		indent = old;
		return cls;
	}

	function enumDef(line:Int):GdEnumDef
	{
		var def:GdEnumDef = new GdEnumDef(tok().type == TName ? advance().text : null, line);
		expectOp('{', 'en el enum');
		grouped++;
		while (!isOp('}'))
		{
			def.names.push(expectName('un nombre del enum'));
			def.values.push(acceptOp('=') ? expr() : null);
			if (!acceptOp(','))
				break;
		}
		grouped--;
		closeGroup('}', 'el enum');
		return def;
	}

	/** Cierra un grupo. Se llama con `grouped` ya bajado: el signo puede estar en otra línea. */
	function closeGroup(sign:String, what:String):Void
	{
		var t:GdToken = toks[p];
		if (t.type != TOp || t.text != sign)
			throw fail('Falta "$sign" para cerrar $what (hay $t)', t);
		p++;
	}

	/** Lo que va después de `var`. `property`: puede tener set y get. */
	function varDef(property:Bool):GdVarDef
	{
		var v:GdVarDef = new GdVarDef(expectName('el nombre de la variable'), toks[p - 1].line);
		if (acceptOp(':='))
		{
			v.inferred = true;
			v.value = expr();
		}
		else
		{
			if (isOp(':') && !(property && propertyStarts()))
			{
				p++;
				v.type = typeRef();
			}
			if (acceptOp('='))
				v.value = expr();
		}
		if (property)
		{
			if (acceptOp(':'))
				propertyBody(v);
			else if (isName('setget')) // Godot 3
			{
				p++;
				if (!isOp(','))
					v.setterName = expectName('el nombre de la función');
				if (acceptOp(','))
					v.getterName = expectName('el nombre de la función');
			}
		}
		return v;
	}

	/** Estamos en un ":" ¿sigue `set`/`get`, o el tipo? */
	function propertyStarts():Bool
	{
		var next:GdToken = after();
		if (next.nl)
			return true;
		if (next.type != TName || (next.text != 'set' && next.text != 'get'))
			return false;
		var sign:GdToken = after(2);
		return !sign.nl && sign.type == TOp && (sign.text == '=' || sign.text == '(' || sign.text == ':');
	}

	function propertyBody(v:GdVarDef):Void
	{
		if (!atLineEnd()) // en la misma línea: `set = a, get = b`
		{
			do
				accessor(v)
			while (acceptOp(','));
			return;
		}
		var t:GdToken = toks[p];
		if (t.type == TEof || t.indent <= indent)
			throw fail('Después de ":" va set o get', t);
		var old:Int = indent;
		indent = t.indent;
		while (true)
		{
			t = toks[p];
			if (t.type == TEof || t.indent < indent)
				break;
			if (t.indent > indent)
				throw badIndent(t);
			start = p;
			accessor(v);
			acceptOp(',');
			if (!atLineEnd())
				throw fail('Sobra ${tok()}');
		}
		indent = old;
	}

	function accessor(v:GdVarDef):Void
	{
		var t:GdToken = tok();
		var what:String = expectName('set o get');
		if (what != 'set' && what != 'get')
			throw fail('Acá va set o get (hay $t)', t);
		if (acceptOp('='))
		{
			var name:String = expectName('el nombre de la función');
			if (what == 'set')
				v.setterName = name;
			else
				v.getterName = name;
			return;
		}
		var fn:GdFuncDef = new GdFuncDef('@${v.name}_$what', t.line);
		if (isOp('('))
			fn.params = funcParams(fn);
		if (what == 'set' && fn.params.length != 1)
			throw fail('set necesita el nombre del valor: set(valor):', t);
		colon('después de $what');
		fn.body = block();
		if (what == 'set')
			v.setter = fn;
		else
			v.getter = fn;
	}

	function constDef():GdVarDef
	{
		var v:GdVarDef = new GdVarDef(expectName('el nombre de la constante'), toks[p - 1].line);
		v.isConst = true;
		if (acceptOp(':='))
			v.inferred = true;
		else
		{
			if (acceptOp(':'))
				v.type = typeRef();
			expectOp('=', 'en la constante ${v.name}');
		}
		v.value = expr();
		return v;
	}

	function funcDef(name:String, line:Int, isLambda:Bool = false):GdFuncDef
	{
		var fn:GdFuncDef = new GdFuncDef(name, line);
		fn.isLambda = isLambda;
		fn.params = funcParams(fn);
		if (acceptOp('->'))
			fn.returnType = typeRef();
		colon('después de los paréntesis de la función');
		var old:Bool = inLambda;
		inLambda = isLambda;
		fn.body = block();
		inLambda = old;
		return fn;
	}

	function funcParams(fn:GdFuncDef):Array<GdParam>
	{
		var list:Array<GdParam> = [];
		expectOp('(', 'después del nombre');
		grouped++;
		while (!isOp(')'))
		{
			if (acceptOp('...'))
			{
				var rest:String = expectName('el nombre del parámetro');
				if (acceptOp(':'))
					typeRef();
				if (fn != null)
					fn.rest = rest;
				break;
			}
			acceptKw('var'); // (Godot 3)
			var param:GdParam = new GdParam(expectName('el nombre de un parámetro'));
			if (acceptOp(':='))
			{
				param.inferred = true;
				param.value = expr();
			}
			else
			{
				if (acceptOp(':'))
					param.type = typeRef();
				if (acceptOp('='))
					param.value = expr();
			}
			list.push(param);
			if (!acceptOp(','))
				break;
		}
		grouped--;
		closeGroup(')', 'los parámetros');
		return list;
	}

	function typeRef():GdTypeRef
	{
		var name:String = expectName('un tipo');
		while (acceptOp('.'))
			name += '.' + memberName();
		var args:Array<GdTypeRef> = [];
		if (acceptOp('['))
		{
			grouped++;
			do
				args.push(typeRef())
			while (acceptOp(','));
			grouped--;
			closeGroup(']', 'el tipo');
		}
		return new GdTypeRef(name, args);
	}

	// ---------- instrucciones ----------

	/** Lo que va después de los dos puntos: en la misma línea, o abajo con más sangría. */
	function block():Array<GdStmt>
	{
		deeper();
		var out:Array<GdStmt> = [];
		var oldGrouped:Int = grouped;
		var oldIndent:Int = indent;
		var oldStart:Int = start;
		grouped = 0;
		var t:GdToken = toks[p];
		if (!atLineEnd())
		{
			statementLine(out);
			if (!atLineEnd() && !lambdaEnds())
				throw fail('Sobra ${tok()}');
		}
		else
		{
			if (t.type == TEof || t.indent <= oldIndent)
				throw fail('Después de ":" va un bloque con más sangría (o "pass" si no hace nada)', p > 0 ? toks[p - 1] : t);
			indent = t.indent;
			while (true)
			{
				t = toks[p];
				if (t.type == TEof || !t.nl || t.indent < indent || lambdaEnds())
					break;
				if (t.indent > indent)
					throw badIndent(t);
				statementLine(out);
				if (!atLineEnd())
				{
					if (lambdaEnds()) // termina adentro de un paréntesis: `f(func(): ... )`
						break;
					throw fail('Sobra ${tok()}');
				}
			}
		}
		grouped = oldGrouped;
		indent = oldIndent;
		start = oldStart;
		depth--;
		return out;
	}

	/** Lo que sigue es de afuera de la lambda. */
	function lambdaEnds():Bool
	{
		var t:GdToken = toks[p];
		return inLambda && t.type == TOp && (t.text == ')' || t.text == ']' || t.text == '}' || t.text == ',');
	}

	/** Las instrucciones de una línea, separadas con `;`. */
	function statementLine(out:Array<GdStmt>):Void
	{
		while (true)
		{
			start = p;
			var stmt:GdStmt = statement();
			if (stmt != null)
				out.push(stmt);
			if (atLineEnd() || !acceptOp(';') || atLineEnd())
				return;
		}
	}

	function statement():GdStmt
	{
		var t:GdToken = tok();
		if (t.type == TAnnotation) // @warning_ignore("...")
		{
			p++;
			if (isOp('('))
				callArgs();
			return atLineEnd() ? null : statement();
		}
		var def:GdStmtDef = null;
		if (t.type == TKeyword)
		{
			switch (t.text)
			{
				case 'pass' | 'breakpoint':
					p++;
					def = SPass;
				case 'var':
					p++;
					def = SVar(varDef(false));
				case 'const':
					p++;
					def = SVar(constDef());
				case 'if':
					p++;
					def = ifStatement();
				case 'while':
					p++;
					var cond:GdExpr = expr();
					colon('después de la condición del while');
					def = SWhile(cond, block());
				case 'for':
					p++;
					var name:String = expectName('el nombre de la variable del for');
					var type:GdTypeRef = acceptOp(':') ? typeRef() : null;
					expectKw('in', 'en el for');
					var iter:GdExpr = expr();
					colon('después del for');
					def = SFor(name, type, iter, block());
				case 'match':
					p++;
					def = matchStatement();
				case 'break':
					p++;
					def = SBreak;
				case 'continue':
					p++;
					def = SContinue;
				case 'return':
					p++;
					def = SReturn(exprEnds() ? null : expr());
				case 'assert':
					p++;
					var args:Array<GdExpr> = callArgs();
					if (args.length == 0 || args.length > 2)
						throw fail('assert va con una condición y, si se quiere, un mensaje', t);
					def = SAssert(args[0], args[1]);
				case 'elif' | 'else':
					throw fail('Este "${t.text}" no tiene su if (mira la sangría)', t);
				case 'static' | 'class' | 'signal' | 'enum' | 'extends' | 'class_name':
					throw fail('"${t.text}" no va adentro de una función', t);
				default:
			}
		}
		if (def == null)
			def = exprStatement();
		return new GdStmt(t.line, def);
	}

	/** Ya no sigue ninguna expresión (un return sin nada). */
	function exprEnds():Bool
	{
		var t:GdToken = tok();
		if (t.type == TEol || t.type == TEof)
			return true;
		return t.type == TOp && (t.text == ';' || t.text == ')' || t.text == ']' || t.text == '}' || t.text == ',');
	}

	function exprStatement():GdStmtDef
	{
		var first:GdToken = tok();
		var e:GdExpr = expr();
		var t:GdToken = tok();
		if (t.type != TOp)
			return SExpr(e);
		var op:String = switch (t.text)
		{
			case '=': '';
			case '+=' | '-=' | '*=' | '/=' | '%=' | '**=' | '&=' | '|=' | '^=' | '<<=' | '>>=': t.text.substr(0, t.text.length - 1);
			default: null;
		}
		if (op == null)
			return SExpr(e);
		switch (e)
		{
			case EName(_) | EField(_, _) | EIndex(_, _):
			default:
				throw fail('A eso no se le puede poner un valor', first);
		}
		p++;
		return SAssign(e, op == '' ? null : op, expr());
	}

	function ifStatement(elifs:Int = 0):GdStmtDef
	{
		if (elifs > 300)
			throw fail('Hay demasiados elif seguidos: para eso está match');
		var cond:GdExpr = expr();
		colon('después de la condición del if');
		var body:Array<GdStmt> = block();
		var orelse:Array<GdStmt> = null;
		var t:GdToken = toks[p];
		if (t.nl && t.indent == indent && t.type == TKeyword)
		{
			if (t.text == 'elif')
			{
				start = p;
				p++;
				orelse = [new GdStmt(t.line, ifStatement(elifs + 1))];
			}
			else if (t.text == 'else')
			{
				start = p;
				p++;
				colon('después de else');
				orelse = block();
			}
		}
		return SIf(cond, body, orelse);
	}

	function matchStatement():GdStmtDef
	{
		var value:GdExpr = expr();
		colon('después del match');
		var t:GdToken = toks[p];
		if (!atLineEnd() || t.type == TEof || t.indent <= indent)
			throw fail('Los casos del match van abajo, con más sangría', t);
		var old:Int = indent;
		indent = t.indent;
		var branches:Array<GdBranch> = [];
		while (true)
		{
			t = toks[p];
			if (t.type == TEof || !t.nl || t.indent < indent)
				break;
			if (t.indent > indent)
				throw badIndent(t);
			start = p;
			var branch:GdBranch = new GdBranch(t.line);
			do
				branch.patterns.push(pattern())
			while (acceptOp(','));
			if (isName('when'))
			{
				p++;
				branch.guard = expr();
			}
			colon('después del caso del match');
			branch.body = block();
			branches.push(branch);
		}
		indent = old;
		return SMatch(value, branches);
	}

	function pattern():GdPattern
	{
		if (isName('_'))
		{
			p++;
			return PAny;
		}
		if (acceptKw('var'))
			return PBind(expectName('el nombre de la variable'));
		if (acceptOp('['))
		{
			deeper();
			grouped++;
			var items:Array<GdPattern> = [];
			var open:Bool = false;
			while (!isOp(']'))
			{
				if (acceptOp('..'))
				{
					open = true;
					break;
				}
				items.push(pattern());
				if (!acceptOp(','))
					break;
			}
			grouped--;
			closeGroup(']', 'la lista');
			depth--;
			return PArray(items, open);
		}
		if (acceptOp('{'))
		{
			deeper();
			grouped++;
			var keys:Array<GdExpr> = [];
			var values:Array<GdPattern> = [];
			var open:Bool = false;
			while (!isOp('}'))
			{
				if (acceptOp('..'))
				{
					open = true;
					break;
				}
				keys.push(expr());
				values.push(acceptOp(':') ? pattern() : null);
				if (!acceptOp(','))
					break;
			}
			grouped--;
			closeGroup('}', 'el diccionario');
			depth--;
			return PDict(keys, values, open);
		}
		return PExpr(expr());
	}

	// ---------- expresiones (de menor a mayor precedencia) ----------

	/** Cuántas cosas hay una adentro de otra ahora: con miles se acabaría la pila del juego. */
	var depth:Int = 0;

	static inline var MAX_NESTED:Int = 100;

	/** Cuántas cuentas seguidas puede tener una expresión (a + b + c...). */
	static inline var MAX_CHAIN:Int = 400;

	function deeper():Void
		if (++depth > MAX_NESTED)
			throw fail('Hay demasiadas cosas una adentro de otra');

	function longer(count:Int):Int
	{
		if (count >= MAX_CHAIN)
			throw fail('Esta expresión es demasiado larga: hay que partirla en varias');
		return count + 1;
	}

	function expr():GdExpr
	{
		deeper();
		var e:GdExpr = ternary();
		var count:Int = 0;
		while (acceptKw('as'))
		{
			count = longer(count);
			e = EAs(e, typeRef());
		}
		depth--;
		return e;
	}

	function ternary():GdExpr
	{
		var a:GdExpr = orExpr();
		if (!acceptKw('if'))
			return a;
		var cond:GdExpr = orExpr();
		expectKw('else', 'en "a if condición else b"');
		deeper();
		var e:GdExpr = ETernary(cond, a, ternary());
		depth--;
		return e;
	}

	function orExpr():GdExpr
	{
		var e:GdExpr = andExpr();
		var count:Int = 0;
		while (acceptKw('or') || acceptOp('||'))
		{
			count = longer(count);
			e = EOr(e, andExpr());
		}
		return e;
	}

	function andExpr():GdExpr
	{
		var e:GdExpr = notExpr();
		var count:Int = 0;
		while (acceptKw('and') || acceptOp('&&'))
		{
			count = longer(count);
			e = EAnd(e, notExpr());
		}
		return e;
	}

	function notExpr():GdExpr
	{
		if (!acceptKw('not') && !acceptOp('!'))
			return inExpr();
		deeper();
		var e:GdExpr = EUnop('not', notExpr());
		depth--;
		return e;
	}

	function inExpr():GdExpr
	{
		var e:GdExpr = comparison();
		var count:Int = 0;
		while (true)
		{
			count = longer(count);
			if (acceptKw('in'))
				e = EIn(e, comparison(), false);
			else if (isKw('not') && after().type == TKeyword && after().text == 'in')
			{
				p += 2;
				e = EIn(e, comparison(), true);
			}
			else
				return e;
		}
	}

	function comparison():GdExpr
	{
		var e:GdExpr = binary(0);
		var count:Int = 0;
		while (true)
		{
			count = longer(count);
			var t:GdToken = tok();
			if (t.type != TOp)
				return e;
			switch (t.text)
			{
				case '==' | '!=' | '<' | '>' | '<=' | '>=':
					p++;
					e = EBinop(t.text, e, binary(0));
				default:
					return e;
			}
		}
	}

	static final LEVELS:Array<Array<String>> = [['|'], ['^'], ['&'], ['<<', '>>'], ['+', '-'], ['*', '/', '%']];

	function binary(level:Int):GdExpr
	{
		if (level == LEVELS.length)
			return unary();
		var e:GdExpr = binary(level + 1);
		var count:Int = 0;
		while (true)
		{
			count = longer(count);
			var t:GdToken = tok();
			if (t.type != TOp || LEVELS[level].indexOf(t.text) < 0)
				return e;
			p++;
			e = EBinop(t.text, e, binary(level + 1));
		}
	}

	function unary():GdExpr
	{
		var t:GdToken = tok();
		if (t.type == TOp && (t.text == '-' || t.text == '+' || t.text == '~'))
		{
			p++;
			deeper();
			var e:GdExpr = unary();
			depth--;
			if (t.text == '-')
			{
				switch (e)
				{
					case EConst(value) if (GdOps.isInt(value)):
						return EConst(-(value : Int));
					case EFloat(value):
						return EFloat(-value);
					default:
				}
			}
			return EUnop(t.text, e);
		}
		return power();
	}

	function power():GdExpr
	{
		var e:GdExpr = isExpr();
		var count:Int = 0;
		while (acceptOp('**'))
		{
			count = longer(count);
			var signed:Bool = isOp('-') || isOp('+') || isOp('~');
			e = EBinop('**', e, signed ? unary() : isExpr());
		}
		return e;
	}

	function isExpr():GdExpr
	{
		var e:GdExpr = awaitExpr();
		while (acceptKw('is'))
		{
			var negated:Bool = acceptKw('not');
			e = EIs(e, typeRef(), negated);
		}
		return e;
	}

	function awaitExpr():GdExpr
	{
		if (!acceptKw('await'))
			return postfix(primary());
		deeper();
		var e:GdExpr = EAwait(awaitExpr());
		depth--;
		return e;
	}

	function postfix(e:GdExpr):GdExpr
	{
		var count:Int = 0;
		while (true)
		{
			count = longer(count);
			var t:GdToken = tok();
			if (t.type != TOp)
				return e;
			switch (t.text)
			{
				case '.':
					p++;
					e = EField(e, memberName());
				case '(':
					e = ECall(e, callArgs());
				case '[':
					p++;
					grouped++;
					var index:GdExpr = expr();
					grouped--;
					closeGroup(']', 'el índice');
					e = EIndex(e, index);
				default:
					return e;
			}
		}
	}

	function callArgs():Array<GdExpr>
	{
		var args:Array<GdExpr> = [];
		expectOp('(', 'para los valores');
		grouped++;
		while (!isOp(')'))
		{
			args.push(expr());
			if (!acceptOp(','))
				break;
		}
		grouped--;
		closeGroup(')', 'el paréntesis');
		return args;
	}

	function primary():GdExpr
	{
		var t:GdToken = tok();
		switch (t.type)
		{
			case TNum:
				p++;
				return t.isFloat || !GdOps.isInt(t.value) ? EFloat(t.value) : EConst(t.value);
			case TStr:
				p++;
				return EConst(t.text);
			case TName:
				p++;
				return EName(t.text);
			case TNode:
				p++;
				return ENode(t.text);
			case TKeyword:
				switch (t.text)
				{
					case 'true' | 'false':
						p++;
						return EConst(t.text == 'true');
					case 'null':
						p++;
						return EConst(null);
					case 'self':
						p++;
						return ESelf;
					case 'super':
						p++;
						var name:String = acceptOp('.') ? memberName() : null;
						if (!isOp('('))
							throw fail('super se usa como super(...) o super.funcion(...)', t);
						return ESuper(name, callArgs());
					case 'func':
						p++;
						return ELambda(funcDef(tok().type == TName ? advance().text : null, t.line, true));
					case 'preload':
						p++;
						return ECall(EName('preload'), callArgs());
					case 'yield': // Godot 3: yield(objeto, "señal")
						p++;
						var args:Array<GdExpr> = callArgs();
						if (args.length < 2)
							throw fail('yield va con un objeto y el nombre de una señal: yield(get_tree().create_timer(1.0), "timeout")', t);
						return EAwait(switch (args[1])
						{
							case EConst(name) if (Std.isOfType(name, String)): EField(args[0], name);
							default: ECall(EName('Signal'), args);
						});
					default:
				}
			case TOp:
				switch (t.text)
				{
					case '(':
						p++;
						grouped++;
						var e:GdExpr = expr();
						grouped--;
						closeGroup(')', 'el paréntesis');
						return e;
					case '[':
						p++;
						grouped++;
						var items:Array<GdExpr> = [];
						while (!isOp(']'))
						{
							items.push(expr());
							if (!acceptOp(','))
								break;
						}
						grouped--;
						closeGroup(']', 'la lista');
						return EArray(items);
					case '{':
						p++;
						return dictionary();
					case '%': // %Nombre
						var next:GdToken = after();
						if (next.glued && (next.type == TName || next.type == TStr))
						{
							p += 2;
							return ENode('%' + next.text);
						}
					default:
				}
			default:
		}
		throw fail(t.type == TEol || t.type == TEof ? 'Acá falta un valor' : 'No se entiende $t acá', t);
	}

	function dictionary():GdExpr
	{
		var keys:Array<GdExpr> = [];
		var values:Array<GdExpr> = [];
		grouped++;
		while (!isOp('}'))
		{
			var t:GdToken = tok();
			var sign:GdToken = after();
			if (t.type == TName && sign.type == TOp && sign.text == '=') // {nombre = valor}, como en Lua
			{
				p += 2;
				keys.push(EConst(t.text));
			}
			else
			{
				keys.push(expr());
				expectOp(':', 'después de la clave');
			}
			values.push(expr());
			if (!acceptOp(','))
				break;
		}
		grouped--;
		closeGroup('}', 'el diccionario');
		return EDict(keys, values);
	}
}
