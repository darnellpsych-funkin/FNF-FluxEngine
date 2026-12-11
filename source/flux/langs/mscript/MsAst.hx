package flux.langs.mscript;

/*
 * mscript (https://github.com/chrisrink10/mscript), de Chris Rink, licencia Apache 2.0:
 * ver LICENSE-mscript.txt en esta carpeta.
 *
 * Flux Engine: el árbol de un programa de mscript. Sigue las expresiones y las sentencias
 * de lang.h del original; lo que cambia:
 * - `a[b, c]` ya llega como `a[b][c]` (el original lo reescribe igual en el parser).
 * - `&&` y `||` son nodos aparte (EAnd, EOr) para no evaluar el lado derecho si no hace falta.
 * - El `select(...)` queda como condicionales anidados, como en el original.
 */
enum MsExprDef
{
	/** Un número ya convertido: Int, Float o MsFloat. */
	ENum(value:Dynamic);
	EStr(value:String);
	EBool(value:Bool);
	ENull;
	EIdent(name:String);
	/** `$nombre`: una función o un valor de MsLib. */
	EBuiltin(name:String);
	/** `@nombre`: una variable global que se guarda (la base de datos de mscript). */
	EGlobal(name:String);
	EArray(items:Array<MsExpr>);
	/** `{clave: valor}`: si names[i] no es null, la clave es ese texto; si no, keys[i] se evalúa. */
	EObject(names:Array<String>, keys:Array<MsExpr>, values:Array<MsExpr>);
	EFunc(fn:MsFuncDef);
	/** `-`, `!` o `~` */
	EUnary(op:String, e:MsExpr);
	EBinary(op:String, a:MsExpr, b:MsExpr);
	EAnd(a:MsExpr, b:MsExpr);
	EOr(a:MsExpr, b:MsExpr);
	ECond(cond:MsExpr, a:MsExpr, b:MsExpr);
	ECall(fn:MsExpr, args:Array<MsExpr>);
	/** `a.nombre` o `a?.nombre` */
	EField(obj:MsExpr, name:String, safe:Bool);
	/** `a[i]` o `a?[i]` */
	EIndex(obj:MsExpr, index:MsExpr, safe:Bool);
}

class MsExpr
{
	public var e:MsExprDef;
	public var line:Int;

	public function new(e:MsExprDef, line:Int)
	{
		this.e = e;
		this.line = line;
	}
}

class MsFuncDef
{
	/** null en las funciones anónimas */
	public var name:String;
	public var params:Array<String>;
	public var body:Array<MsStmt>;
	public var line:Int;

	public function new(name:String, params:Array<String>, body:Array<MsStmt>, line:Int)
	{
		this.name = name;
		this.params = params;
		this.body = body;
		this.line = line;
	}
}

enum MsStmtDef
{
	SExpr(e:MsExpr);
	/** `var a := 1, b;` (values[i] es null si no tiene valor) */
	SVar(names:Array<String>, values:Array<MsExpr>);
	/** `func nombre(...) { }`: igual que `var nombre := func nombre(...) { }` */
	SFunc(fn:MsFuncDef);
	/** `a := 1;` y `a, b := 1, 2;` */
	SAssign(targets:Array<MsExpr>, values:Array<MsExpr>);
	/** `a += 1;` (op es el operador sin el `=`) */
	SCompound(target:MsExpr, op:String, value:MsExpr);
	/** `if`: el `else if` llega como un else con un solo SIf adentro */
	SIf(cond:MsExpr, then:Array<MsStmt>, otherwise:Array<MsStmt>);
	/** `for var i := inicio : fin : paso { }` (el fin se incluye; step es null si no tiene) */
	SForRange(target:MsExpr, declare:Bool, start:MsExpr, end:MsExpr, step:MsExpr, body:Array<MsStmt>);
	/** `for var x in lista { }` */
	SForIn(target:MsExpr, declare:Bool, iter:MsExpr, body:Array<MsStmt>);
	/** `for condición { }` */
	SWhile(cond:MsExpr, body:Array<MsStmt>);
	SBreak;
	SContinue;
	SReturn(e:MsExpr);
	SDel(target:MsExpr);
	/** `import a.b;` o `import a.b : alias;` */
	SImport(path:Array<String>, alias:String);
}

class MsStmt
{
	public var s:MsStmtDef;
	public var line:Int;

	public function new(s:MsStmtDef, line:Int)
	{
		this.s = s;
		this.line = line;
	}
}
