package flux.langs.escript;

/**
 * El árbol de EScript (como los AST::* de EScript 0.7.2, pero en enums de Haxe).
 */
class EsExpr
{
	public var e:EsExprDef;
	public var line:Int;

	public function new(e:EsExprDef, line:Int)
	{
		this.e = e;
		this.line = line;
	}
}

enum EsExprDef
{
	EBool(value:Bool);
	ENum(value:Float);
	EStr(value:String);
	EVoid;
	/** `$nombre` */
	EIdValue(name:String);
	/** Un nombre suelto: variable local, estática, atributo de `this` o global. */
	EVar(name:String);
	/** `obj.nombre` */
	EAttr(obj:EsExpr, name:String);
	/** `obj[índice]` (obj._get(índice)) */
	EIndex(obj:EsExpr, index:EsExpr);
	/** `f(a, b)`; un argumento null es uno salteado `f(,2)`; expand: los índices de `x...` */
	ECall(fn:EsExpr, args:Array<EsExpr>, expand:Array<Int>);
	ENew(type:EsExpr, args:Array<EsExpr>, expand:Array<Int>);
	EArray(items:Array<EsExpr>, expand:Array<Int>);
	/** clave, valor, clave, valor... */
	EMap(entries:Array<EsExpr>);
	EAnd(a:EsExpr, b:EsExpr);
	EOr(a:EsExpr, b:EsExpr);
	ENot(a:EsExpr);
	ECond(cond:EsExpr, a:EsExpr, b:EsExpr);
	/** `a op b` = a."op"(b) */
	EBin(op:String, a:EsExpr, b:EsExpr);
	/** `op a` = a."op_pre"() */
	EPre(op:String, a:EsExpr);
	/** `a op` = a."op_post"() */
	EPost(op:String, a:EsExpr);
	/** `a += b`, `++a`, `a--`... (lv es null si `a` no se puede asignar) */
	EUpdate(lv:EsLValue, target:EsExpr, op:String, rhs:EsExpr, post:Bool);
	/** `a = b` */
	EAssign(lv:EsLValue, value:EsExpr);
	/** `obj.nombre @(...) := valor` / `::=` */
	ESet(obj:EsExpr, name:String, value:EsExpr, flags:Int);
	EFn(def:EsFnDef);
	/** `{ ...; valor; }` como expresión */
	EBlockExpr(block:EsBlock);
	/** `(expr)` (para `new (f())`) */
	EParen(inner:EsExpr);
	/** El iterador de un foreach (SYS_CALL_GET_ITERATOR). */
	EGetIterator(e:EsExpr);
}

enum EsLValue
{
	LVar(name:String);
	LAttr(obj:EsExpr, name:String);
	LIndex(obj:EsExpr, index:EsExpr);
	LMulti(items:Array<EsLValue>);
}

class EsParam
{
	/** "" para un parámetro ignorado (`fn(a, ..., b)`). */
	public var name:String;
	public var defaultValue:EsExpr;
	public var types:Array<EsExpr>;
	public var multi:Bool;

	public function new(name:String)
	{
		this.name = name;
		types = [];
	}
}

class EsFnDef
{
	public var params:Array<EsParam> = [];
	public var body:EsBlock;
	/** Los parámetros de `@(super(...))` (o null). */
	public var superArgs:Array<EsExpr>;
	public var line:Int;
	public var codeStart:Int;
	public var codeEnd:Int;

	public function new(line:Int)
	{
		this.line = line;
	}
}

class EsBlock
{
	public var stmts:Array<EsStmt> = [];
	/** Las variables `var` del bloque (en orden). */
	public var vars:Array<String> = [];
	/** Las variables `static` del bloque. */
	public var statics:Array<String> = [];
	public var line:Int;

	public function new(line:Int)
	{
		this.line = line;
	}

	public function declareLocal(name:String):Bool
	{
		if (vars.indexOf(name) >= 0 || statics.indexOf(name) >= 0)
			return false;
		vars.push(name);
		return true;
	}

	public function declareStatic(name:String):Bool
	{
		if (vars.indexOf(name) >= 0 || statics.indexOf(name) >= 0)
			return false;
		statics.push(name);
		return true;
	}

	public inline function hasVars():Bool
		return vars.length > 0 || statics.length > 0;
}

class EsStmt
{
	public var s:EsStmtDef;
	public var line:Int;

	public function new(s:EsStmtDef, line:Int)
	{
		this.s = s;
		this.line = line;
	}
}

class EsCase
{
	/** Antes de qué sentencia del bloque empieza. */
	public var index:Int;

	/** null = default */
	public var expr:EsExpr;

	public function new(index:Int, expr:EsExpr)
	{
		this.index = index;
		this.expr = expr;
	}
}

enum EsStmtDef
{
	SExpr(e:EsExpr);
	SBlock(block:EsBlock);
	SIf(cond:EsExpr, then:EsStmt, els:EsStmt);
	/** init; mientras pre (antes) / post (después, do-while); incr; cuerpo; else */
	SLoop(init:EsStmt, pre:EsExpr, post:EsExpr, incr:EsStmt, body:EsStmt, els:EsStmt);
	SSwitch(decision:EsExpr, block:EsBlock, cases:Array<EsCase>);
	STry(body:EsBlock, catchBlock:EsBlock, varName:String);
	SBreak;
	SContinue;
	SReturn(e:EsExpr);
	SExit(e:EsExpr);
	SThrow(e:EsExpr);
	SYield(e:EsExpr);
	SOnce(stmt:EsStmt);
}
