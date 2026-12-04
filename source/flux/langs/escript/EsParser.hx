package flux.langs.escript;

import flux.langs.escript.EsAst;
import flux.langs.escript.EsLexer;

/** Las propiedades de un atributo (Attribute.h). */
class EsFlag
{
	public static inline var CONST:Int = 1;
	public static inline var PRIVATE:Int = 2;
	public static inline var TYPE:Int = 4;
	public static inline var INIT:Int = 8;
	public static inline var REFERENCE:Int = 16;
	public static inline var OVERRIDE:Int = 32;
}

private typedef EsAnnotation =
{
	var name:String;
	var args:Array<EsExpr>;
}

/**
 * El parser de EScript: el mismo lenguaje que el Parser.cpp de EScript 0.7.2 (que parte
 * cada expresión en el operador más débil), pero escrito como un parser de Pratt con las
 * mismas precedencias y asociatividades.
 */
class EsParser
{
	/** Operators.cpp: menor número = se une más fuerte. */
	public static final PREC:Map<String, Int> = [
		'@' => 0, '.' => 1, 'new' => 2, 'fn' => 3, '++' => 4, '--' => 4, '_-' => 4, '~' => 4, '!' => 4, '*' => 5, '/' => 5, '%' => 6, '+' => 7,
		'-' => 7, '<<' => 8, '>>' => 8, '<' => 9, '>' => 9, '>=' => 9, '<=' => 9, '~=' => 9, '==' => 10, '!=' => 10, '===' => 10, '!==' => 10,
		'---|>' => 10, '->' => 10, '=>' => 11, '&' => 12, '^' => 13, '|' => 14, '&&' => 15, '||' => 16, '?' => 17, '=' => 18, ':=' => 19,
		'::=' => 19, '*=' => 19, '/=' => 19, '%=' => 19, '+=' => 19, '-=' => 19, '&=' => 19, '^=' => 19, '|=' => 19, '...' => 20
	];

	static final RIGHT:Map<String, Bool> = [
		'@' => true, 'fn' => true, '++' => true, '--' => true, '_-' => true, '~' => true, '!' => true, '&&' => true, '||' => true, '=' => true,
		':=' => true, '::=' => true, '*=' => true, '/=' => true, '%=' => true, '+=' => true, '-=' => true, '&=' => true, '^=' => true, '|=' => true
	];

	/** El nombre de la variable oculta del iterador de un foreach. */
	public static inline var IT_VAR:String = ' __it';

	var toks:Array<EsToken>;
	var p:Int = 0;
	var file:String;
	var scopes:Array<EsBlock> = [];
	var warn:(msg:String, line:Int) -> Void;

	public function new(tokens:Array<EsToken>, file:String, warn:(msg:String, line:Int) -> Void)
	{
		this.toks = tokens;
		this.file = file;
		this.warn = warn != null ? warn : function(_, _) {};
	}

	/** Lee todo el código (el bloque raíz). */
	public static function parse(code:String, file:String, ?warn:(msg:String, line:Int) -> Void):EsBlock
	{
		var parser:EsParser = new EsParser(EsLexer.tokenize(code, file), file, warn);
		return parser.parseRoot();
	}

	// ---------------------------------------------------------------------
	// tokens

	inline function peek():EsToken
		return toks[p];

	inline function peekTok():EsTok
		return toks[p].tok;

	inline function tokAt(i:Int):EsTok
		return i < toks.length ? toks[i].tok : TEof;

	function next():EsToken
	{
		var t:EsToken = toks[p];
		if (p < toks.length - 1)
			p++;
		return t;
	}

	function error(msg:String, ?t:EsToken):Dynamic
		throw new LangError(msg, (t != null ? t : peek()).line, file);

	inline function mk(e:EsExprDef, line:Int):EsExpr
		return new EsExpr(e, line);

	inline function st(s:EsStmtDef, line:Int):EsStmt
		return new EsStmt(s, line);

	function isSemi():Bool
		return peekTok().match(TSemi);

	function isOp(op:String):Bool
		return switch (peekTok())
		{
			case TOp(o): o == op;
			default: false;
		}

	function isControl(name:String):Bool
		return switch (peekTok())
		{
			case TControl(n): n == name;
			default: false;
		}

	function expectLParen(msg:String):Void
	{
		if (!peekTok().match(TLParen))
			error(msg);
		p++;
	}

	function expectRParen(msg:String):Void
	{
		if (!peekTok().match(TRParen))
			error(msg);
		p++;
	}

	// ---------------------------------------------------------------------
	// sentencias

	public function parseRoot():EsBlock
	{
		var root:EsBlock = new EsBlock(1);
		scopes.push(root);
		while (!peekTok().match(TEof))
		{
			if (peekTok().match(TRBrace))
				error("Syntax error: '}'");
			var s:EsStmt = parseStatement();
			if (s != null)
				root.stmts.push(s);
		}
		scopes.pop();
		return root;
	}

	function parseBlock():EsBlock
	{
		var t:EsToken = peek();
		if (!t.tok.match(TLBrace))
			error('No Block!');
		p++;
		var b:EsBlock = new EsBlock(t.line);
		scopes.push(b);
		while (true)
		{
			switch (peekTok())
			{
				case TRBrace:
					p++;
					break;
				case TEof:
					error('Unclosed Block {...', t);
				default:
			}
			var s:EsStmt = parseStatement();
			if (s != null)
				b.stmts.push(s);
		}
		scopes.pop();
		return b;
	}

	/** Una sentencia simple termina en ';' (o justo antes de '}'). */
	function simple(s:EsStmt):EsStmt
	{
		switch (peekTok())
		{
			case TSemi:
				p++;
			case TRBrace | TEof:
			default:
				error("Syntax error in Block (Missing ';' ?).");
		}
		return s;
	}

	function optExpr():EsExpr
		return switch (peekTok())
		{
			case TSemi | TRBrace | TEof: null;
			default: parseExpression();
		}

	function parseStatement():EsStmt
	{
		var t:EsToken = peek();
		switch (t.tok)
		{
			case TSemi:
				p++;
				return null;
			case TLBrace:
				if (!isMapBrace(p))
					return st(SBlock(parseBlock()), t.line);
			case TOp('@'):
				p++;
				var anns:Array<EsAnnotation> = parseAnnotations();
				var stmt:EsStmt = parseStatement();
				for (a in anns)
				{
					if (a.name == 'once')
					{
						if (a.args != null)
							error("'once' annotation does not accept parameters", t);
						stmt = st(SOnce(stmt), t.line);
					}
					else
						warn("Invalid statement annotation: '" + a.name + "'", t.line);
				}
				return stmt;
			case TControl(name):
				switch (name)
				{
					case 'if':
						return parseIf();
					case 'for':
						return parseFor();
					case 'while':
						return parseWhile();
					case 'do':
						return parseDo();
					case 'foreach':
						return parseForeach();
					case 'switch':
						return parseSwitch();
					case 'try':
						return parseTry();
					case 'continue':
						p++;
						return simple(st(SContinue, t.line));
					case 'break':
						p++;
						return simple(st(SBreak, t.line));
					case 'return':
						p++;
						return simple(st(SReturn(optExpr()), t.line));
					case 'exit':
						p++;
						return simple(st(SExit(optExpr()), t.line));
					case 'throw':
						p++;
						return simple(st(SThrow(optExpr()), t.line));
					case 'yield':
						p++;
						return simple(st(SYield(optExpr()), t.line));
					case 'var' | 'static':
					case 'namespace':
						error('"namespace" is not supported.', t);
					default:
						error('Unexpected "$name".', t);
				}
			default:
		}
		var e:EsExpr = parseExpression();
		return simple(st(SExpr(e), t.line));
	}

	function parseElse():EsStmt
	{
		if (isControl('else'))
		{
			p++;
			return parseStatement();
		}
		return null;
	}

	function parseIf():EsStmt
	{
		var t:EsToken = next();
		expectLParen('[if] expects (');
		var cond:EsExpr = parseExpression();
		expectRParen('[if] expects (...)');
		var actionIsBlock:Bool = peekTok().match(TLBrace);
		var action:EsStmt = parseStatement();
		if (!actionIsBlock && action != null)
		{
			switch (action.s)
			{
				case SBlock(b) if (b.stmts.length > 0):
					switch (b.stmts[0].s)
					{
						case SLoop(_, _, _, _, _, els) if (els != null):
							warn("[if] Loops using 'else' should be wrapped in a block.", t.line);
						default:
					}
				default:
			}
		}
		return st(SIf(cond, action, parseElse()), t.line);
	}

	function parseFor():EsStmt
	{
		var t:EsToken = next();
		expectLParen("for expects '('");
		var lb:EsBlock = new EsBlock(t.line);
		scopes.push(lb);
		var init:EsStmt = null;
		if (!isSemi())
		{
			var l:Int = peek().line;
			init = st(SExpr(parseExpression()), l);
		}
		if (!isSemi())
			error('[for] expects ;');
		p++;
		var cond:EsExpr = isSemi() ? null : parseExpression();
		if (!isSemi())
			error('[for] expects ;');
		p++;
		var incr:EsStmt = null;
		if (!peekTok().match(TRParen))
		{
			var l:Int = peek().line;
			incr = st(SExpr(parseExpression()), l);
		}
		expectRParen('[for] expects )');
		scopes.pop();
		var body:EsStmt = parseStatement();
		var els:EsStmt = parseElse();
		lb.stmts.push(st(SLoop(init, cond, null, incr, body, els), t.line));
		return st(SBlock(lb), t.line);
	}

	function parseWhile():EsStmt
	{
		var t:EsToken = next();
		expectLParen('while expects (');
		var lb:EsBlock = new EsBlock(t.line);
		scopes.push(lb);
		var cond:EsExpr = parseExpression();
		expectRParen('[while] expects (...)');
		scopes.pop();
		var body:EsStmt = parseStatement();
		var els:EsStmt = parseElse();
		lb.stmts.push(st(SLoop(null, cond, null, null, body, els), t.line));
		return st(SBlock(lb), t.line);
	}

	function parseDo():EsStmt
	{
		var t:EsToken = next();
		var body:EsStmt = parseStatement();
		if (!isControl('while'))
			error('[do-while] expects while');
		p++;
		expectLParen('[do-while] expects (');
		var lb:EsBlock = new EsBlock(t.line);
		scopes.push(lb);
		var cond:EsExpr = parseExpression();
		expectRParen('[do-while] expects (...)');
		scopes.pop();
		var els:EsStmt = null;
		if (isControl('else'))
		{
			p++;
			els = parseStatement();
		}
		else
		{
			switch (peekTok())
			{
				case TSemi:
					p++;
				case TRBrace | TEof:
				default:
					error('[do-while] expects ;');
			}
		}
		lb.stmts.push(st(SLoop(null, null, cond, null, body, els), t.line));
		return st(SBlock(lb), t.line);
	}

	function parseForeachVar(lb:EsBlock):String
	{
		if (isControl('var'))
		{
			p++;
			switch (peekTok())
			{
				case TIdent(n):
					p++;
					if (!lb.declareLocal(n))
						warn("Duplicate local variable '" + n + "'", peek().line);
					return n;
				default:
					error('var expects identifier.');
			}
		}
		switch (peekTok())
		{
			case TIdent(n):
				p++;
				return n;
			default:
				return error('[foreach] expects Identifier');
		}
	}

	function parseForeach():EsStmt
	{
		var t:EsToken = next();
		expectLParen('foreach expects (');
		var lb:EsBlock = new EsBlock(t.line);
		scopes.push(lb);
		var arr:EsExpr = parseExpression();
		if (!isControl('as'))
			error('[foreach] expects as');
		p++;
		var key:String = null;
		var value:String = parseForeachVar(lb);
		if (peekTok().match(TComma))
		{
			p++;
			key = value;
			value = parseForeachVar(lb);
		}
		expectRParen('[foreach] expects )');
		scopes.pop();
		var line:Int = t.line;
		var body:EsStmt = parseStatement();
		var els:EsStmt = parseElse();

		lb.declareLocal(IT_VAR);
		inline function it():EsExpr
			return mk(EVar(IT_VAR), line);
		inline function itCall(name:String):EsExpr
			return mk(ECall(mk(EAttr(it(), name), line), [], []), line);
		var init:EsStmt = st(SExpr(mk(EAssign(LVar(IT_VAR), mk(EGetIterator(arr), line)), line)), line);
		var check:EsExpr = mk(ENot(itCall('end')), line);
		var incr:EsStmt = st(SExpr(itCall('next')), line);
		var wrapper:EsBlock = new EsBlock(line);
		if (key != null)
			wrapper.stmts.push(st(SExpr(mk(EAssign(LVar(key), itCall('key')), line)), line));
		wrapper.stmts.push(st(SExpr(mk(EAssign(LVar(value), itCall('value')), line)), line));
		if (body != null)
			wrapper.stmts.push(body);
		lb.stmts.push(st(SLoop(init, check, null, incr, st(SBlock(wrapper), line), els), line));
		return st(SBlock(lb), line);
	}

	function parseSwitch():EsStmt
	{
		var t:EsToken = next();
		expectLParen('[switch] expects (');
		var decision:EsExpr = parseExpression();
		expectRParen('[switch] expects (...)');
		var bt:EsToken = peek();
		if (!bt.tok.match(TLBrace))
			error('[switch] expects {...}');
		p++;
		var block:EsBlock = new EsBlock(bt.line);
		scopes.push(block);
		var cases:Array<EsCase> = [];
		var defaultRead:Bool = false;
		while (true)
		{
			switch (peekTok())
			{
				case TRBrace:
					p++;
					break;
				case TEof:
					error('Unclosed Block {...', bt);
				case TIdent('case'):
					if (defaultRead)
						error("[case] 'case' after 'default:'");
					p++;
					var e:EsExpr = parseExpression();
					if (!peekTok().match(TColon))
						error("[case] ':' expected.'");
					p++;
					cases.push(new EsCase(block.stmts.length, e));
					continue;
				case TIdent('default') if (tokAt(p + 1).match(TColon)):
					p += 2;
					if (defaultRead)
						error('[default] Only one default case allowed.');
					defaultRead = true;
					cases.push(new EsCase(block.stmts.length, null));
					continue;
				default:
			}
			var s:EsStmt = parseStatement();
			if (s != null)
				block.stmts.push(s);
		}
		scopes.pop();
		if (!defaultRead)
			cases.push(new EsCase(block.stmts.length, null));
		return st(SSwitch(decision, block, cases), t.line);
	}

	function parseTry():EsStmt
	{
		var t:EsToken = next();
		if (!peekTok().match(TLBrace))
			error('[try-catch] expects {');
		var body:EsBlock = parseBlock();
		if (!isControl('catch'))
			error('[try-catch] expects catch');
		p++;
		expectLParen('[try-catch] expects (');
		var name:String = null;
		switch (peekTok())
		{
			case TIdent(n):
				p++;
				name = n;
			default:
		}
		expectRParen('[try-catch] expects ([Identifier])');
		if (!peekTok().match(TLBrace))
			error('[try-catch] expects {');
		var catchBlock:EsBlock = parseBlock();
		return st(STry(body, catchBlock, name), t.line);
	}

	// ---------------------------------------------------------------------
	// expresiones

	public function parseExpression():EsExpr
		return parseExpr(20);

	/** Lee una expresión con los operadores que se unen más fuerte que `limit`. */
	function parseExpr(limit:Int):EsExpr
	{
		var left:EsExpr = parsePrefix();
		while (true)
		{
			var t:EsToken = peek();
			switch (t.tok)
			{
				case TLParen:
					if (limit <= 1)
						return left;
					p++;
					var args = parseArgs();
					left = mk(ECall(left, args.items, args.expand), t.line);
				case TLBracket:
					if (limit <= 1)
						return left;
					p++;
					var idx:EsExpr = parseExpression();
					if (!peekTok().match(TRBracket))
						error('Expected ]');
					p++;
					left = mk(EIndex(left, idx), t.line);
				case TOp(op):
					if (op == '@')
					{
						// obj.attr @(const, private) := valor
						if (limit <= 19)
							return left;
						p++;
						var anns:Array<EsAnnotation> = parseAnnotations();
						var opTok:EsToken = peek();
						var setOp:String = switch (opTok.tok)
						{
							case TOp(o) if (o == ':=' || o == '::='): o;
							default: error("Annotations are only allowed before ':=' or '::='.");
						}
						p++;
						left = parseSet(left, setOp, anns, opTok);
						continue;
					}
					var prec:Null<Int> = PREC.get(op);
					if (prec == null || prec >= limit)
						return left;
					switch (op)
					{
						case '.':
							p++;
							left = mk(EAttr(left, parseMemberName()), t.line);
						case '?':
							p++;
							var a:EsExpr = parseExpr(20);
							if (!peekTok().match(TColon))
								error("Expected ':'");
							p++;
							var b:EsExpr = parseExpr(17);
							left = mk(ECond(left, a, b), t.line);
						case '&&':
							p++;
							left = mk(EAnd(left, parseExpr(16)), t.line);
						case '||':
							p++;
							left = mk(EOr(left, parseExpr(17)), t.line);
						case '=':
							p++;
							var lv:EsLValue = toLValue(left, true);
							left = mk(EAssign(lv, parseExpr(19)), t.line);
						case ':=' | '::=':
							p++;
							left = parseSet(left, op, null, t);
						case '*=' | '/=' | '%=' | '+=' | '-=' | '&=' | '^=' | '|=':
							p++;
							var v:EsExpr = parseExpr(20);
							left = mk(EUpdate(toLValue(left, false), left, op, v, false), t.line);
						case 'new' | 'fn':
							error('Syntax error near "$op".');
						default:
							p++;
							if (startsOperandAfter(op))
							{
								var right:EsExpr = parseExpr(RIGHT.exists(op) ? prec + 1 : prec);
								left = mk(EBin(op, left, right), t.line);
							}
							else if (op == '++' || op == '--')
								left = mk(EUpdate(toLValue(left, false), left, op, null, true), t.line);
							else
								left = mk(EPost(op, left), t.line);
					}
				default:
					return left;
			}
		}
	}

	/** Si después del operador viene algo que es su operando derecho (y no es un operador postfijo). */
	function startsOperandAfter(op:String):Bool
	{
		return switch (peekTok())
		{
			case TNum(_) | TStr(_) | TIdent(_) | TValueId(_) | TBool(_) | TVoid | TLParen | TLBracket | TLBrace: true;
			case TControl(n): n == 'var' || n == 'static';
			case TOp(o):
				var po:Null<Int> = PREC.get(o);
				var pc:Int = PREC.get(op);
				po != null && (po < pc || (po == pc && RIGHT.exists(op)));
			default: false;
		}
	}

	function parsePrefix():EsExpr
	{
		var t:EsToken = peek();
		switch (t.tok)
		{
			case TOp(op):
				p++;
				switch (op)
				{
					case 'new':
						var target:EsExpr = parseExpr(2);
						return switch (target.e)
						{
							case ECall(f, args, expand): mk(ENew(f, args, expand), t.line);
							default: mk(ENew(target, [], []), t.line);
						}
					case 'fn':
						return parseFunction(t);
					case '_-':
						var e:EsExpr = parseExpr(5);
						return switch (e.e)
						{
							case ENum(v): mk(ENum(-v), t.line);
							default: mk(EPre('_-', e), t.line);
						}
					case '+':
						var e:EsExpr = parseExpr(7);
						return switch (e.e)
						{
							case ENum(_): e;
							default: mk(EPre('+', e), t.line);
						}
					case '!':
						return mk(ENot(parseExpr(5)), t.line);
					case '++' | '--':
						var e:EsExpr = parseExpr(5);
						return mk(EUpdate(toLValue(e, false), e, op, null, false), t.line);
					case '@':
						return error('Annotations are not allowed here.', t);
					default:
						var prec:Int = PREC.get(op);
						var e:EsExpr = parseExpr(RIGHT.exists(op) ? prec + 1 : prec);
						return mk(EPre(op, e), t.line);
				}
			default:
				return parsePrimary();
		}
	}

	function parsePrimary():EsExpr
	{
		var t:EsToken = peek();
		switch (t.tok)
		{
			case TNum(v):
				p++;
				return mk(ENum(v), t.line);
			case TStr(s):
				p++;
				// "a" "b" -> "ab"
				var more:Bool = false;
				var buf:StringBuf = null;
				while (true)
				{
					switch (peekTok())
					{
						case TStr(s2):
							if (buf == null)
							{
								buf = new StringBuf();
								buf.add(s);
							}
							buf.add(s2);
							p++;
							more = true;
							continue;
						default:
					}
					break;
				}
				return mk(EStr(more ? buf.toString() : s), t.line);
			case TBool(b):
				p++;
				return mk(EBool(b), t.line);
			case TVoid:
				p++;
				return mk(EVoid, t.line);
			case TValueId(n):
				p++;
				return mk(EIdValue(n), t.line);
			case TIdent(n):
				p++;
				return mk(EVar(n), t.line);
			case TControl('var') | TControl('static'):
				p++;
				var isStatic:Bool = t.tok.match(TControl('static'));
				switch (peekTok())
				{
					case TIdent(n):
						p++;
						var b:EsBlock = scopes[scopes.length - 1];
						if (!(isStatic ? b.declareStatic(n) : b.declareLocal(n)))
							warn((isStatic ? "Duplicate static variable '" : "Duplicate local variable '") + n + "'", t.line);
						return mk(EVar(n), t.line);
					default:
						return error(isStatic ? 'static expects identifier.' : 'var expects identifier.', t);
				}
			case TLParen:
				p++;
				if (peekTok().match(TRParen))
					error('Syntax error.');
				var e:EsExpr = parseExpression();
				expectRParen('Expected )');
				return mk(EParen(e), t.line);
			case TLBracket:
				p++;
				var items:Array<EsExpr> = [];
				var expand:Array<Int> = [];
				while (true)
				{
					if (peekTok().match(TRBracket))
					{
						p++;
						break;
					}
					var e:EsExpr = parseExpression();
					if (isOp('...'))
					{
						p++;
						expand.push(items.length);
					}
					items.push(e);
					switch (peekTok())
					{
						case TComma:
							p++;
						case TRBracket:
						default:
							error('Expected ]');
					}
				}
				return mk(EArray(items, expand), t.line);
			case TLBrace:
				if (isMapBrace(p))
					return parseMap();
				return mk(EBlockExpr(parseBlock()), t.line);
			case TControl(_):
				return error('Expressions cannot contain control statements.', t);
			case TEof:
				return error('Unexpected end of file.', t);
			default:
				return error('Syntax error.', t);
		}
	}

	function parseMemberName():String
	{
		var t:EsToken = peek();
		p++;
		return switch (t.tok)
		{
			case TIdent(n): n;
			case TOp(o): o;
			case TStr(s): s;
			case TValueId(n): n;
			case TControl(n): n;
			default: error("Syntax error after '.'.", t);
		}
	}

	function parseArgs():{items:Array<EsExpr>, expand:Array<Int>}
	{
		var items:Array<EsExpr> = [];
		var expand:Array<Int> = [];
		while (true)
		{
			switch (peekTok())
			{
				case TRParen:
					p++;
					break;
				case TComma:
					p++;
					items.push(null);
					continue;
				default:
			}
			var e:EsExpr = parseExpression();
			if (isOp('...'))
			{
				p++;
				expand.push(items.length);
			}
			items.push(e);
			switch (peekTok())
			{
				case TComma:
					p++;
				case TRParen:
				default:
					error('Expected )');
			}
		}
		return {items: items, expand: expand};
	}

	function parseMap():EsExpr
	{
		var t:EsToken = next();
		var entries:Array<EsExpr> = [];
		while (true)
		{
			if (peekTok().match(TRBrace))
			{
				p++;
				break;
			}
			var key:EsExpr = peekTok().match(TColon) ? mk(EVoid, peek().line) : parseExpression();
			if (!peekTok().match(TColon))
				error('Map: Expected : ');
			p++;
			var value:EsExpr = switch (peekTok())
			{
				case TRBrace | TComma: mk(EVoid, peek().line);
				default: parseExpression();
			}
			entries.push(key);
			entries.push(value);
			switch (peekTok())
			{
				case TRBrace:
					p++;
					break;
				case TComma:
					p++;
				default:
					error('Syntax error in Map.');
			}
		}
		return mk(EMap(entries), t.line);
	}

	/**
	 * Si la llave que empieza en `index` es un Map ({a:1}) o un bloque, como el pass_1 de
	 * EScript: es Map si tiene un ':' (que no sea de un ?:) antes de cualquier ';'.
	 */
	function isMapBrace(index:Int):Bool
	{
		var j:Int = index + 1;
		var depth:Int = 0;
		var shortIf:Int = 0;
		while (j < toks.length)
		{
			var t:EsTok = toks[j].tok;
			j++;
			switch (t)
			{
				case TLParen | TLBracket | TLBrace:
					depth++;
					continue;
				case TRParen | TRBracket:
					depth--;
					continue;
				case TRBrace:
					if (depth == 0)
						return false;
					depth--;
					continue;
				case TEof:
					return false;
				default:
			}
			if (depth > 0)
				continue;
			switch (t)
			{
				case TColon:
					if (shortIf > 0)
						shortIf--;
					else
						return true;
				case TSemi | TControl(_):
					return false;
				case TOp('?'):
					shortIf++;
				default:
			}
		}
		return false;
	}

	function parseFunction(fnTok:EsToken):EsExpr
	{
		var def:EsFnDef = new EsFnDef(fnTok.line);
		def.codeStart = fnTok.pos;
		if (peekTok().match(TLParen))
		{
			p++;
			def.params = parseParams();
		}
		switch (peekTok())
		{
			case TOp('.') if (tokAt(p + 1).match(TLParen)):
				// fn(a).(a+1, 2){} (la forma vieja de @(super(...)))
				p += 2;
				def.superArgs = parseArgs().items;
			case TOp('@'):
				var at:EsToken = next();
				for (a in parseAnnotations())
				{
					if (a.name == 'super')
					{
						if (a.args == null)
							error("'super' annotation needs parameter list.", at);
						def.superArgs = a.args;
					}
					else
						warn("Annotation is invalid for functions: '" + a.name + "'", at.line);
				}
			default:
		}
		if (!peekTok().match(TLBrace))
			error('[fn] Syntax error.');
		def.body = parseBlock();
		def.codeEnd = toks[p - 1].pos + 1;
		return mk(EFn(def), fnTok.line);
	}

	function parseParams():Array<EsParam>
	{
		var params:Array<EsParam> = [];
		var multiSeen:Bool = false;
		if (peekTok().match(TRParen))
		{
			p++;
			return params;
		}
		while (true)
		{
			var param:EsParam;
			if (isOp('...') && (tokAt(p + 1).match(TRParen) || tokAt(p + 1).match(TComma)))
			{
				p++;
				if (multiSeen)
					error('[fn] Only one multi parameter (...) allowed.');
				multiSeen = true;
				param = new EsParam('');
				param.multi = true;
			}
			else
			{
				var types:Array<EsExpr> = [];
				var name:String = null;
				if (peekTok().match(TLBracket))
				{
					p++;
					while (true)
					{
						types.push(parseExpression());
						switch (peekTok())
						{
							case TComma:
								p++;
								continue;
							case TRBracket:
								p++;
							default:
								error('Expected ]');
						}
						break;
					}
					switch (peekTok())
					{
						case TIdent(n):
							p++;
							name = n;
						default:
							error('[fn] Error in parameter definition.');
					}
				}
				else
				{
					var e:EsExpr = parseExpr(2);
					switch (peekTok())
					{
						case TIdent(n):
							p++;
							types.push(e);
							name = n;
						default:
							switch (e.e)
							{
								case EVar(n):
									name = n;
								default:
									error('[fn] Error in parameter definition.');
							}
					}
				}
				param = new EsParam(name);
				param.types = types;
				if (isOp('...') || isOp('*'))
				{
					p++;
					if (multiSeen)
						error('[fn] Only one multi parameter (...) allowed.');
					multiSeen = true;
					param.multi = true;
				}
				if (isOp('='))
				{
					p++;
					param.defaultValue = parseExpression();
				}
			}
			params.push(param);
			switch (peekTok())
			{
				case TComma:
					p++;
				case TRParen:
					p++;
					break;
				default:
					error('[fn] SyntaxError.');
			}
		}
		return params;
	}

	function parseAnnotations():Array<EsAnnotation>
	{
		if (!peekTok().match(TLParen))
			error('Annotation expects brackets.');
		p++;
		var list:Array<EsAnnotation> = [];
		while (true)
		{
			if (peekTok().match(TRParen))
			{
				p++;
				break;
			}
			var t:EsToken = next();
			var name:String = switch (t.tok)
			{
				case TIdent(n): n;
				case TControl(n): n;
				default: error('Identifier expected in annotation', t);
			}
			var args:Array<EsExpr> = null;
			if (peekTok().match(TLParen))
			{
				p++;
				args = parseArgs().items;
			}
			list.push({name: name, args: args});
			switch (peekTok())
			{
				case TComma:
					p++;
				case TRParen:
				default:
					error('Syntax error in annotation.');
			}
		}
		return list;
	}

	function parseSet(left:EsExpr, op:String, anns:Array<EsAnnotation>, opTok:EsToken):EsExpr
	{
		var flags:Int = op == '::=' ? EsFlag.TYPE : 0;
		var inverse:Int = 0;
		if (anns != null)
			for (a in anns)
			{
				switch (a.name)
				{
					case 'const':
						flags |= EsFlag.CONST;
					case 'init':
						if (flags & EsFlag.TYPE != 0)
							warn("'@(init)' is used in combination with @(type) or '::='.", opTok.line);
						flags |= EsFlag.INIT;
					case 'member':
						if (flags & EsFlag.TYPE != 0)
							warn("'@(member)' is used in combination with @(type) or '::=' and is ignored.", opTok.line);
						else
							inverse |= EsFlag.TYPE;
					case 'override':
						flags |= EsFlag.OVERRIDE;
					case 'private':
						if (inverse & EsFlag.PRIVATE != 0)
							warn("'@(private)' is used in combination with @(public) and is ignored.", opTok.line);
						else
							flags |= EsFlag.PRIVATE;
					case 'public':
						if (flags & EsFlag.PRIVATE != 0)
							warn("'@(public)' is used in combination with @(private) and is ignored.", opTok.line);
						else
							inverse |= EsFlag.PRIVATE;
					case 'type':
						if (inverse & EsFlag.TYPE != 0)
							warn("'@(member)' is used in combination with @(type) or '::=' and is ignored.", opTok.line);
						else
							flags |= EsFlag.TYPE;
						if (flags & EsFlag.INIT != 0)
							warn("'@(init)' is used in combination with @(type) or '::='.", opTok.line);
					default:
						error("Invalid annotation: '" + a.name + "'", opTok);
				}
			}
		var value:EsExpr = parseExpr(20);
		var target:EsExpr = left;
		while (true)
		{
			switch (target.e)
			{
				case EParen(inner):
					target = inner;
					continue;
				default:
			}
			break;
		}
		return switch (target.e)
		{
			case EAttr(obj, name):
				mk(ESet(obj, name, value, flags), opTok.line);
			case EVar(name):
				warn("Use '=' for assigning to local variables instead of '" + op + "' ", opTok.line);
				mk(EAssign(LVar(name), value), opTok.line);
			default:
				error("No valid member-LValue before '" + op + "' ", opTok);
		}
	}

	/** Lo que está antes de '=' (o de +=, ++...): null si no se puede asignar (y no es '='). */
	function toLValue(e:EsExpr, forAssign:Bool):EsLValue
	{
		switch (e.e)
		{
			case EVar(n):
				return LVar(n);
			case EAttr(o, n):
				return LAttr(o, n);
			case EIndex(o, i):
				return LIndex(o, i);
			case EParen(inner):
				return toLValue(inner, forAssign);
			case EArray(items, expand) if (forAssign && expand.length == 0):
				return LMulti([for (item in items) toLValue(item, true)]);
			default:
				if (forAssign)
					error("No valid LValue before '=' ");
				return null;
		}
	}
}
