package flux.langs.tsclassic;

import flux.langs.LangError;
import flux.langs.tsclassic.TssAst;
import flux.langs.tsclassic.TssLexer;

/** El parser de TScript clásico: como C, con los tipos de TScript y sus reglas. */
class TssParser
{
	public static var TYPES(default, null):Array<String> = ['void', 'bool', 'char', 'int', 'long', 'string', 'object', 'array', 'float', 'double'];

	static var KEYWORDS(default, null):Array<String> = [
		'if', 'else', 'while', 'do', 'for', 'break', 'continue', 'return', 'goto', 'true', 'false'
	];

	var tokens:Array<TssToken>;
	var lines:Array<Int>;
	var files:Array<String>;
	var pos:Int = 0;

	public function new(code:String, file:String, ?includeHandler:String->String)
	{
		var lexer:TssLexer = new TssLexer(code, file, includeHandler);
		tokens = lexer.tokens;
		lines = lexer.lines;
		files = lexer.files;
	}

	inline function peek(offset:Int = 0):TssToken
		return tokens[pos + offset < tokens.length ? pos + offset : tokens.length - 1];

	inline function line():Int
		return lines[pos < lines.length ? pos : lines.length - 1];

	inline function file():String
		return files[pos < files.length ? pos : files.length - 1];

	inline function next():TssToken
		return tokens[pos < tokens.length - 1 ? pos++ : pos];

	function fail(message:String):Dynamic
		throw new LangError(message, line(), file());

	function describe(t:TssToken):String
	{
		return switch (t)
		{
			case TId(n): '"$n"';
			case TInt(v): '$v';
			case TFloat(v): '$v';
			case TChar(c): "'" + String.fromCharCode(c) + "'";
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

	function isWord(word:String, offset:Int = 0):Bool
	{
		return switch (peek(offset))
		{
			case TId(n): n == word;
			default: false;
		}
	}

	function isType(offset:Int = 0):Bool
	{
		return switch (peek(offset))
		{
			case TId(n): TYPES.indexOf(n) >= 0;
			default: false;
		}
	}

	function expectOp(op:String):Void
	{
		if (!isOp(op))
			fail('Se esperaba "$op" y hay ${describe(peek())}');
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

	function identifier():String
	{
		return switch (next())
		{
			case TId(n) if (KEYWORDS.indexOf(n) < 0 && TYPES.indexOf(n) < 0): n;
			default:
				pos--;
				fail('Se esperaba un nombre y hay ${describe(peek())}');
		}
	}

	inline function expr(e:TssExprDef, at:Int):TssExpr
		return {e: e, line: at};

	inline function stmt(s:TssStmtDef, at:Int):TssStmt
		return {s: s, line: at};

	// ------------------------------------------------------------------
	// el programa
	// ------------------------------------------------------------------

	public function parseProgram():Array<TssGlobal>
	{
		var program:Array<TssGlobal> = [];
		while (peek() != TEof)
		{
			if (maybeOp(';'))
				continue;
			var at:Int = line();
			var where:String = file();
			if (!isType())
				fail('Afuera de las funciones solo van declaraciones (int x; void f() {...}), y hay ${describe(peek())}');
			var type:String = typeName(next());
			// `void string::Append(...)`: las funciones de los encabezados del sistema
			if (peek().match(TId(_)) && isOp('::', 1))
			{
				while (!isOp(';') && peek() != TEof)
					pos++;
				maybeOp(';');
				continue;
			}
			var name:String = identifier();
			if (isOp('('))
			{
				var params:Array<TssParam> = parseParams();
				var body:Array<TssStmt> = null;
				if (!maybeOp(';'))
					body = parseBraces();
				program.push(GFunc({
					name: name,
					type: type,
					params: params,
					body: body,
					line: at,
					file: where
				}));
			}
			else
			{
				program.push(GVar(parseDeclarators(type, name, at)));
				expectOp(';');
			}
		}
		return program;
	}

	function typeName(t:TssToken):String
	{
		return switch (t)
		{
			case TId(n): n == 'long' ? 'int' : (n == 'double' ? 'float' : n);
			default: 'object';
		}
	}

	function parseParams():Array<TssParam>
	{
		expectOp('(');
		var params:Array<TssParam> = [];
		if (isWord('void') && isOp(')', 1))
			pos++;
		if (!isOp(')'))
			do
			{
				if (!isType())
					fail('Un parámetro necesita su tipo (int, string...), y hay ${describe(peek())}');
				var type:String = typeName(next());
				var byRef:Bool = maybeOp('&');
				var name:String = identifier();
				var def:TssExpr = maybeOp('=') ? parseExpression() : null;
				params.push({type: type, byRef: byRef, name: name, def: def});
			}
			while (maybeOp(','));
		expectOp(')');
		return params;
	}

	/** `nombre [= valor], otro [= valor]` (el tipo y el primer nombre ya se leyeron). */
	function parseDeclarators(type:String, first:String, at:Int):TssStmt
	{
		var names:Array<String> = [first];
		var inits:Array<TssExpr> = [maybeOp('=') ? parseExpression() : null];
		while (maybeOp(','))
		{
			names.push(identifier());
			inits.push(maybeOp('=') ? parseExpression() : null);
		}
		return stmt(SDecl(type, names, inits), at);
	}

	function parseBraces():Array<TssStmt>
	{
		expectOp('{');
		var body:Array<TssStmt> = [];
		while (!isOp('}'))
		{
			if (peek() == TEof)
				fail('Falta cerrar con "}"');
			body.push(parseStatement());
		}
		pos++;
		return body;
	}

	// ------------------------------------------------------------------
	// instrucciones
	// ------------------------------------------------------------------

	function parseStatement():TssStmt
	{
		var at:Int = line();
		if (isOp('{'))
			return stmt(SBlock(parseBraces()), at);
		if (maybeOp(';'))
			return stmt(SEmpty, at);
		if (isType() && peek(1).match(TId(_)))
		{
			var type:String = typeName(next());
			var decl:TssStmt = parseDeclarators(type, identifier(), at);
			expectOp(';');
			return decl;
		}
		switch (peek())
		{
			case TId('if'):
				pos++;
				expectOp('(');
				var cond:TssExpr = parseExpression();
				expectOp(')');
				var then:TssStmt = parseStatement();
				var otherwise:TssStmt = null;
				if (isWord('else'))
				{
					pos++;
					otherwise = parseStatement();
				}
				return stmt(SIf(cond, then, otherwise), at);
			case TId('while'):
				pos++;
				expectOp('(');
				var cond:TssExpr = parseExpression();
				expectOp(')');
				return stmt(SWhile(cond, parseStatement()), at);
			case TId('do'):
				pos++;
				var body:TssStmt = parseStatement();
				if (!isWord('while'))
					fail('Se esperaba "while" después del do');
				pos++;
				expectOp('(');
				var cond:TssExpr = parseExpression();
				expectOp(')');
				expectOp(';');
				return stmt(SDoWhile(body, cond), at);
			case TId('for'):
				pos++;
				expectOp('(');
				var init:Array<TssStmt> = [];
				if (!isOp(';'))
				{
					if (isType())
					{
						var type:String = typeName(next());
						init.push(parseDeclarators(type, identifier(), at));
					}
					else
						do
							init.push(stmt(SExpr(parseExpression()), at))
						while (maybeOp(','));
				}
				expectOp(';');
				var cond:TssExpr = isOp(';') ? null : parseExpression();
				expectOp(';');
				var step:Array<TssExpr> = [];
				if (!isOp(')'))
					do
						step.push(parseExpression())
					while (maybeOp(','));
				expectOp(')');
				return stmt(SFor(init, cond, step, parseStatement()), at);
			case TId('break'):
				pos++;
				expectOp(';');
				return stmt(SBreak, at);
			case TId('continue'):
				pos++;
				expectOp(';');
				return stmt(SContinue, at);
			case TId('return'):
				pos++;
				var value:TssExpr = isOp(';') ? null : parseExpression();
				expectOp(';');
				return stmt(SReturn(value), at);
			case TId('goto'):
				pos++;
				var label:String = identifier();
				expectOp(';');
				return stmt(SGoto(label), at);
			case TId(name) if (isOp(':', 1) && KEYWORDS.indexOf(name) < 0):
				pos += 2;
				return stmt(SLabel(name), at);
			default:
		}
		var e:TssExpr = parseExpression();
		expectOp(';');
		return stmt(SExpr(e), at);
	}

	// ------------------------------------------------------------------
	// expresiones (como en C)
	// ------------------------------------------------------------------

	public function parseExpression():TssExpr
		return parseOr();

	function parseOr():TssExpr
	{
		var left:TssExpr = parseAnd();
		while (isOp('||'))
		{
			var at:Int = line();
			pos++;
			left = expr(EBinop('||', left, parseAnd()), at);
		}
		return left;
	}

	function parseAnd():TssExpr
	{
		var left:TssExpr = parseEquality();
		while (isOp('&&'))
		{
			var at:Int = line();
			pos++;
			left = expr(EBinop('&&', left, parseEquality()), at);
		}
		return left;
	}

	function parseEquality():TssExpr
	{
		var left:TssExpr = parseRelation();
		while (isOp('==') || isOp('!='))
		{
			var at:Int = line();
			var op:String = isOp('==') ? '==' : '!=';
			pos++;
			left = expr(EBinop(op, left, parseRelation()), at);
		}
		return left;
	}

	function parseRelation():TssExpr
	{
		var left:TssExpr = parseAdd();
		while (true)
		{
			switch (peek())
			{
				case TOp(op) if (op == '<' || op == '<=' || op == '>' || op == '>='):
					var at:Int = line();
					pos++;
					left = expr(EBinop(op, left, parseAdd()), at);
				default:
					return left;
			}
		}
	}

	function parseAdd():TssExpr
	{
		var left:TssExpr = parseMul();
		while (isOp('+') || isOp('-'))
		{
			var at:Int = line();
			var op:String = isOp('+') ? '+' : '-';
			pos++;
			left = expr(EBinop(op, left, parseMul()), at);
		}
		return left;
	}

	function parseMul():TssExpr
	{
		var left:TssExpr = parseUnary();
		while (isOp('*') || isOp('/') || isOp('%'))
		{
			var at:Int = line();
			var op:String = isOp('*') ? '*' : (isOp('/') ? '/' : '%');
			pos++;
			left = expr(EBinop(op, left, parseUnary()), at);
		}
		return left;
	}

	function parseUnary():TssExpr
	{
		var at:Int = line();
		switch (peek())
		{
			case TOp(op) if (op == '!' || op == '-' || op == '+'):
				pos++;
				return expr(EUnop(op, parseUnary()), at);
			case TOp(op) if (op == '++' || op == '--'):
				pos++;
				var target:TssExpr = parseUnary();
				checkTarget(target);
				return expr(EIncDec(target, op == '++' ? 1 : -1), at);
			default:
				return parsePostfix();
		}
	}

	function checkTarget(target:TssExpr):Void
	{
		switch (target.e)
		{
			case EVar(_) | EGlobal(_) | EMember(_, _):
			default:
				throw new LangError('Esto no es una variable', target.line, file());
		}
	}

	function parsePostfix():TssExpr
	{
		var e:TssExpr = parsePrimary();
		while (true)
		{
			var at:Int = line();
			if (maybeOp('.'))
			{
				var name:String = switch (next())
				{
					case TId(n): n;
					default:
						pos--;
						fail('Se esperaba un nombre después del punto');
				}
				if (isOp('('))
					e = expr(EMethod(e, name, parseArgs()), at);
				else
					e = expr(EMember(e, name), at);
			}
			else if (isOp('++') || isOp('--'))
			{
				var delta:Int = isOp('++') ? 1 : -1;
				checkTarget(e);
				pos++;
				e = expr(EIncDec(e, delta), at);
			}
			else
				break;
		}
		// la asignación: la variable que está justo antes del "=" (`b = -1 + b = a + b` como en TScript)
		switch (peek())
		{
			case TOp(op) if (op == '=' || op == '+=' || op == '-=' || op == '*=' || op == '/=' || op == '%=' || op == '&=' || op == '|='):
				switch (e.e)
				{
					case EVar(_) | EGlobal(_) | EMember(_, _):
						var at:Int = line();
						pos++;
						return expr(EAssign(e, op, parseExpression()), at);
					default:
				}
			default:
		}
		return e;
	}

	function parseArgs():Array<TssExpr>
	{
		expectOp('(');
		var args:Array<TssExpr> = [];
		if (!isOp(')'))
			do
				args.push(parseExpression())
			while (maybeOp(','));
		expectOp(')');
		return args;
	}

	function parsePrimary():TssExpr
	{
		var at:Int = line();
		var t:TssToken = next();
		switch (t)
		{
			case TInt(v):
				return expr(EInt(v), at);
			case TFloat(v):
				return expr(EFloat(v), at);
			case TChar(c):
				return expr(EChar(c), at);
			case TStr(s):
				var text:String = s;
				while (true)
					switch (peek())
					{
						case TStr(more):
							pos++;
							text += more;
						default:
							break;
					}
				return expr(EStr(text), at);
			case TId('true'):
				return expr(EBool(true), at);
			case TId('false'):
				return expr(EBool(false), at);
			case TOp('('):
				var inner:TssExpr = parseExpression();
				expectOp(')');
				return inner;
			case TOp('::'):
				return expr(EGlobal(identifier()), at);
			case TId(name) if (KEYWORDS.indexOf(name) < 0 && TYPES.indexOf(name) < 0):
				if (isOp('('))
					return expr(ECall(name, parseArgs()), at);
				return expr(EVar(name), at);
			default:
				pos--;
				return fail('No se esperaba ${describe(t)}');
		}
	}
}
