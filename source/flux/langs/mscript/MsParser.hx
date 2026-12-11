package flux.langs.mscript;

import flux.langs.mscript.MsAst;
import flux.langs.mscript.MsLexer;

/*
 * mscript (https://github.com/chrisrink10/mscript), de Chris Rink, licencia Apache 2.0:
 * ver LICENSE-mscript.txt en esta carpeta.
 *
 * Flux Engine: el parser, hecho siguiendo parser.c del original (la misma gramática y
 * precedencia) y los chequeos de verifier.c que se pueden hacer al leer: break y continue
 * solo dentro de un for, return solo dentro de una función, cuántos valores tiene una
 * asignación múltiple y que var no declare $builtins ni @globales.
 * Cambios:
 * - `**` va de derecha a izquierda y su lado derecho es otra potencia (el original
 *   leía un término entero: 2 ** 3 * 4 era 2 ** 12).
 * - `a ? b : c ? d : e` se puede encadenar.
 * - Después de un punto y como clave de un objeto se pueden usar palabras reservadas
 *   (obj.str, {from: 1}): los objetos del juego tienen campos con esos nombres.
 * - En `{clave: valor}` un nombre solo es texto, como en JavaScript ({x: 1} es {"x": 1});
 *   para usar el valor de una variable va entre paréntesis: {(clave): valor}.
 */
class MsParser
{
	var tokens:Array<MsToken>;
	var pos:Int = 0;
	var file:String;

	/** Cuántos for hay alrededor (se vuelve 0 al entrar a una función). */
	var loops:Int = 0;
	var funcs:Int = 0;

	public static function parse(code:String, ?file:String):Array<MsStmt>
	{
		var p:MsParser = new MsParser(MsLexer.tokenize(code, file), file);
		var out:Array<MsStmt> = [];
		while (p.peek().type != TEof)
			out.push(p.statement());
		return out;
	}

	function new(tokens:Array<MsToken>, file:String)
	{
		this.tokens = tokens;
		this.file = file;
	}

	// ---------- tokens ----------

	inline function peek(offset:Int = 0):MsToken
		return tokens[pos + offset < tokens.length ? pos + offset : tokens.length - 1];

	inline function advance():MsToken
		return tokens[pos < tokens.length - 1 ? pos++ : pos];

	inline function isOp(op:String, offset:Int = 0):Bool
	{
		var t:MsToken = peek(offset);
		return t.type == TOp && t.text == op;
	}

	inline function isKw(kw:String):Bool
	{
		var t:MsToken = peek();
		return t.type == TKeyword && t.text == kw;
	}

	function fail(message:String, ?tok:MsToken):LangError
	{
		if (tok == null)
			tok = peek();
		return new LangError(message, tok.line, file);
	}

	function unexpected(what:String):LangError
	{
		var t:MsToken = peek();
		if (t.type == TReserved)
			return fail('"${t.text}" es una palabra reservada de mscript: no se puede usar como nombre');
		return fail('Se esperaba $what y vino ${t.toString()}');
	}

	function expectOp(op:String):MsToken
	{
		if (!isOp(op))
			throw unexpected('"$op"');
		return advance();
	}

	function expectName(what:String):String
	{
		if (peek().type != TIdent)
			throw unexpected(what);
		return advance().text;
	}

	inline function end():Void
		expectOp(';');

	// ---------- sentencias ----------

	function statement():MsStmt
	{
		var t:MsToken = peek();
		var line:Int = t.line;
		if (t.type == TKeyword)
		{
			switch (t.text)
			{
				case 'break' | 'continue':
					advance();
					if (loops == 0)
						throw fail('"${t.text}" solo puede ir dentro de un for', t);
					end();
					return new MsStmt(t.text == 'break' ? SBreak : SContinue, line);
				case 'del':
					advance();
					var target:MsExpr = expression();
					checkTarget(target, 'del');
					end();
					return new MsStmt(SDel(target), line);
				case 'for':
					return forStatement();
				case 'if':
					return ifStatement();
				case 'import':
					return importStatement();
				case 'return':
					advance();
					if (funcs == 0)
						throw fail('"return" solo puede ir dentro de una función', t);
					var value:MsExpr = null;
					if (!isOp(';'))
						value = expression();
					end();
					return new MsStmt(SReturn(value), line);
				case 'func':
					var fn:MsFuncDef = funcExpr(true);
					return new MsStmt(SFunc(fn), line);
				case 'var':
					advance();
					return varStatement(line);
				case 'else':
					throw fail('"else" sin un if antes');
				default:
			}
		}
		if (t.type == TReserved)
			throw unexpected('una sentencia');
		if (t.type == TIdent || t.type == TGlobal)
			return assignment(line);
		var e:MsExpr = expression();
		end();
		return new MsStmt(SExpr(e), line);
	}

	function varStatement(line:Int):MsStmt
	{
		var names:Array<String> = [];
		var values:Array<MsExpr> = [];
		while (true)
		{
			var t:MsToken = peek();
			if (t.type == TBuiltin || t.type == TGlobal)
				throw fail('"var" no puede declarar ${t.toString()} (las $$funciones y las @globales ya existen)');
			names.push(expectName('un nombre después de "var"'));
			if (isOp(':='))
			{
				advance();
				values.push(expression());
			}
			else
				values.push(null);
			if (isOp(','))
			{
				advance();
				continue;
			}
			break;
		}
		end();
		return new MsStmt(SVar(names, values), line);
	}

	static final COMPOUND:Array<String> = ['+=', '-=', '*=', '/=', '\\=', '%=', '&=', '|=', '^=', '<<=', '>>='];

	function assignment(line:Int):MsStmt
	{
		var first:MsExpr = expression();
		if (isOp(':='))
		{
			checkTarget(first, ':=');
			advance();
			var value:MsExpr = expression();
			end();
			return new MsStmt(SAssign([first], [value]), line);
		}
		if (isOp(','))
		{
			checkTarget(first, ':=');
			var targets:Array<MsExpr> = [first];
			while (isOp(','))
			{
				advance();
				var target:MsExpr = expression();
				checkTarget(target, ':=');
				targets.push(target);
			}
			expectOp(':=');
			var values:Array<MsExpr> = [expression()];
			while (isOp(','))
			{
				advance();
				values.push(expression());
			}
			if (values.length != targets.length)
				throw fail('La asignación tiene ${targets.length} lugares y ${values.length} valores', peek(-1));
			end();
			return new MsStmt(SAssign(targets, values), line);
		}
		var t:MsToken = peek();
		if (t.type == TOp && COMPOUND.indexOf(t.text) >= 0)
		{
			checkTarget(first, t.text);
			advance();
			var value:MsExpr = expression();
			end();
			return new MsStmt(SCompound(first, t.text.substr(0, t.text.length - 1), value), line);
		}
		end();
		return new MsStmt(SExpr(first), line);
	}

	/** Lo que puede ir a la izquierda de := (o en del, o en un for) */
	function checkTarget(e:MsExpr, where:String):Void
	{
		switch (e.e)
		{
			case EIdent(_) | EGlobal(_):
			case EField(_, _, false) | EIndex(_, _, false):
			case EBuiltin(name):
				throw new LangError('No se puede cambiar $$$name (es una función de mscript)', e.line, file);
			default:
				throw new LangError('A la izquierda de "$where" tiene que ir un nombre, un @global, a.campo o a[i]', e.line, file);
		}
	}

	function block():Array<MsStmt>
	{
		expectOp('{');
		var out:Array<MsStmt> = [];
		while (!isOp('}'))
		{
			if (peek().type == TEof)
				throw fail('Falta "}" para cerrar el bloque');
			out.push(statement());
		}
		advance();
		return out;
	}

	function loopBody():Array<MsStmt>
	{
		loops++;
		var body:Array<MsStmt> = block();
		loops--;
		return body;
	}

	function forStatement():MsStmt
	{
		var line:Int = advance().line;
		var declare:Bool = false;
		if (isKw('var'))
		{
			advance();
			declare = true;
		}
		if (peek().type == TOp && peek().text == '{')
			throw unexpected('algo después de "for"');
		var first:MsExpr = expression();
		if (isOp(':=') || (peek().type == TKeyword && peek().text == 'in'))
		{
			if (declare)
			{
				switch (first.e)
				{
					case EIdent(_):
					default:
						throw new LangError('Después de "for var" va un nombre', first.line, file);
				}
			}
			else
				checkTarget(first, 'for');

			if (isOp(':='))
			{
				advance();
				var start:MsExpr = expression();
				if (!isOp(':'))
					throw unexpected('":" y el final del for (for var i := 1 : 10 { })');
				advance();
				var finish:MsExpr = expression();
				var step:MsExpr = null;
				if (isOp(':'))
				{
					advance();
					step = expression();
				}
				return new MsStmt(SForRange(first, declare, start, finish, step, loopBody()), line);
			}
			advance();
			var iter:MsExpr = expression();
			return new MsStmt(SForIn(first, declare, iter, loopBody()), line);
		}
		if (declare)
			throw unexpected('":=" o "in" (for var x in lista { })');
		return new MsStmt(SWhile(first, loopBody()), line);
	}

	function ifStatement():MsStmt
	{
		var line:Int = advance().line;
		var cond:MsExpr = expression();
		var then:Array<MsStmt> = block();
		var otherwise:Array<MsStmt> = null;
		if (isKw('else'))
		{
			advance();
			otherwise = isKw('if') ? [ifStatement()] : block();
		}
		return new MsStmt(SIf(cond, then, otherwise), line);
	}

	function importStatement():MsStmt
	{
		var line:Int = advance().line;
		var path:Array<String> = [expectName('el nombre del módulo')];
		while (isOp('.'))
		{
			advance();
			path.push(expectName('un nombre después del punto'));
		}
		var alias:String = null;
		if (isOp(':'))
		{
			advance();
			alias = expectName('el nombre para el módulo (import a.b : nombre;)');
		}
		end();
		return new MsStmt(SImport(path, alias), line);
	}

	/** `func nombre(a, b) { }` o `func (a, b) { }` */
	function funcExpr(needName:Bool):MsFuncDef
	{
		var line:Int = advance().line;
		var name:String = null;
		if (peek().type == TIdent)
			name = advance().text;
		else if (needName)
			throw unexpected('el nombre de la función');
		expectOp('(');
		var params:Array<String> = [];
		while (!isOp(')'))
		{
			var p:String = expectName('el nombre de un parámetro');
			if (params.indexOf(p) >= 0)
				throw fail('El parámetro "$p" está dos veces');
			params.push(p);
			if (isOp(','))
				advance();
			else if (!isOp(')'))
				throw unexpected('"," o ")"');
		}
		advance();
		var savedLoops:Int = loops;
		loops = 0;
		funcs++;
		var body:Array<MsStmt> = block();
		funcs--;
		loops = savedLoops;
		return new MsFuncDef(name, params, body, line);
	}

	// ---------- expresiones ----------

	public function expression():MsExpr
	{
		if (isKw('select'))
			return select();
		return conditional();
	}

	/** `select(cond: valor, cond2: valor2, porDefecto)`: el primer valor cuya condición es verdadera */
	function select():MsExpr
	{
		var t:MsToken = advance();
		expectOp('(');
		var conds:Array<MsExpr> = [];
		var values:Array<MsExpr> = [];
		var fallback:MsExpr = null;
		while (true)
		{
			var e:MsExpr = conditional();
			if (isOp(':'))
			{
				advance();
				conds.push(e);
				values.push(conditional());
				if (isOp(')'))
					break;
				expectOp(',');
				continue;
			}
			if (conds.length == 0)
				throw unexpected('":" (select necesita al menos una condición: select(c: valor))');
			fallback = e;
			if (!isOp(')'))
				throw unexpected('")" después del valor por defecto');
			break;
		}
		advance();
		var result:MsExpr = fallback != null ? fallback : new MsExpr(ENull, t.line);
		var i:Int = conds.length;
		while (i-- > 0)
			result = new MsExpr(ECond(conds[i], values[i], result), conds[i].line);
		return result;
	}

	function conditional():MsExpr
	{
		var cond:MsExpr = or();
		if (!isOp('?'))
			return cond;
		advance();
		var a:MsExpr = conditional();
		expectOp(':');
		var b:MsExpr = conditional();
		return new MsExpr(ECond(cond, a, b), cond.line);
	}

	function or():MsExpr
	{
		var left:MsExpr = and();
		while (isOp('||'))
		{
			advance();
			left = new MsExpr(EOr(left, and()), left.line);
		}
		return left;
	}

	function and():MsExpr
	{
		var left:MsExpr = binary(0);
		while (isOp('&&'))
		{
			advance();
			left = new MsExpr(EAnd(left, binary(0)), left.line);
		}
		return left;
	}

	/** Los niveles de la tabla, del que pega menos al que pega más (como en parser.c) */
	static final LEVELS:Array<Array<String>> = [
		['==', '!='],
		['<', '<=', '>', '>='],
		['|'],
		['^'],
		['&'],
		['<<', '>>'],
		['+', '-'],
		['*', '/', '\\', '%'],
	];

	function binary(level:Int):MsExpr
	{
		if (level >= LEVELS.length)
			return power();
		var left:MsExpr = binary(level + 1);
		while (true)
		{
			var t:MsToken = peek();
			if (t.type != TOp || LEVELS[level].indexOf(t.text) < 0)
				return left;
			advance();
			left = new MsExpr(EBinary(t.text, left, binary(level + 1)), left.line);
		}
	}

	function power():MsExpr
	{
		var left:MsExpr = unary();
		if (!isOp('**'))
			return left;
		advance();
		return new MsExpr(EBinary('**', left, power()), left.line);
	}

	function unary():MsExpr
	{
		var t:MsToken = peek();
		if (t.type == TOp && (t.text == '-' || t.text == '!' || t.text == '~'))
		{
			advance();
			var inner:MsExpr = unary();
			// -3 ya es un número
			if (t.text == '-')
				switch (inner.e)
				{
					case ENum(v) if (v != 0):
						return new MsExpr(ENum(MsValues.negate(v)), t.line);
					default:
				}
			return new MsExpr(EUnary(t.text, inner), t.line);
		}
		return accessors(atom());
	}

	function accessors(e:MsExpr):MsExpr
	{
		while (true)
		{
			var t:MsToken = peek();
			if (t.type != TOp)
				return e;
			switch (t.text)
			{
				case '(':
					advance();
					e = new MsExpr(ECall(e, list(')')), t.line);
				case '[' | '?[':
					advance();
					var safe:Bool = t.text == '?[';
					var keys:Array<MsExpr> = list(']');
					if (keys.length == 0)
						throw fail('Falta lo que va adentro de []', t);
					// a[b, c] es a[b][c]
					for (k in keys)
						e = new MsExpr(EIndex(e, k, safe), t.line);
				case '.' | '?.':
					advance();
					var n:MsToken = peek();
					if (n.type != TIdent && n.type != TReserved)
						throw unexpected('un nombre después de "${t.text}"');
					advance();
					e = new MsExpr(EField(e, n.text, t.text == '?.'), t.line);
				default:
					return e;
			}
		}
	}

	/** Expresiones separadas por comas hasta `close` (se puede dejar una coma al final) */
	function list(close:String):Array<MsExpr>
	{
		var out:Array<MsExpr> = [];
		while (!isOp(close))
		{
			out.push(expression());
			if (isOp(','))
				advance();
			else if (!isOp(close))
				throw unexpected('"," o "$close"');
		}
		advance();
		return out;
	}

	function atom():MsExpr
	{
		var t:MsToken = peek();
		switch (t.type)
		{
			case TNum:
				advance();
				return new MsExpr(ENum(t.num), t.line);
			case TStr:
				advance();
				return new MsExpr(EStr(t.text), t.line);
			case TIdent:
				advance();
				return new MsExpr(EIdent(t.text), t.line);
			case TBuiltin:
				advance();
				return new MsExpr(EBuiltin(t.text), t.line);
			case TGlobal:
				advance();
				return new MsExpr(EGlobal(t.text), t.line);
			case TKeyword:
				switch (t.text)
				{
					case 'true' | 'false':
						advance();
						return new MsExpr(EBool(t.text == 'true'), t.line);
					case 'null':
						advance();
						return new MsExpr(ENull, t.line);
					case 'func':
						return new MsExpr(EFunc(funcExpr(false)), t.line);
					default:
				}
			case TOp:
				switch (t.text)
				{
					case '(':
						advance();
						var inner:MsExpr = expression();
						expectOp(')');
						return inner;
					case '[':
						advance();
						return new MsExpr(EArray(list(']')), t.line);
					case '{':
						return object();
					default:
				}
			default:
		}
		throw unexpected('un valor');
	}

	function object():MsExpr
	{
		var t:MsToken = advance();
		var names:Array<String> = [];
		var keys:Array<MsExpr> = [];
		var values:Array<MsExpr> = [];
		while (!isOp('}'))
		{
			var k:MsToken = peek();
			if ((k.type == TIdent || k.type == TReserved) && isOp(':', 1))
			{
				advance();
				names.push(k.text);
				keys.push(null);
			}
			else
			{
				var key:MsExpr = expression();
				switch (key.e)
				{
					case EStr(s):
						names.push(s);
						keys.push(null);
					default:
						names.push(null);
						keys.push(key);
				}
			}
			expectOp(':');
			values.push(expression());
			if (isOp(','))
				advance();
			else if (!isOp('}'))
				throw unexpected('"," o "}"');
		}
		advance();
		return new MsExpr(EObject(names, keys, values), t.line);
	}
}
