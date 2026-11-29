package flux.langs.tsclassic;

typedef TssExpr =
{
	var e:TssExprDef;
	var line:Int;
}

enum TssExprDef
{
	EInt(value:Int);
	EFloat(value:Float);
	EChar(code:Int);
	EStr(value:String);
	EBool(value:Bool);
	/** Una variable local o global (o algo de Flux: una función de Haxe, una clase...). */
	EVar(name:String);
	/** `::nombre`: la variable global, aunque haya una local con ese nombre. */
	EGlobal(name:String);
	/** `objeto.campo` (los objetos del juego, en Flux). */
	EMember(target:TssExpr, name:String);
	/** `funcion(...)` */
	ECall(name:String, args:Array<TssExpr>);
	/** `texto.Metodo(...)` u `objeto.metodo(...)` */
	EMethod(target:TssExpr, name:String, args:Array<TssExpr>);
	/** `=`, `+=`, `-=`, `*=`, `/=`, `%=`, `&=`, `|=` */
	EAssign(target:TssExpr, op:String, value:TssExpr);
	/** `!`, `-`, `+` */
	EUnop(op:String, value:TssExpr);
	/** `++x`, `x++`, `--x` y `x--` (como en TScript: los cuatro son el de adelante). */
	EIncDec(target:TssExpr, delta:Int);
	EBinop(op:String, left:TssExpr, right:TssExpr);
}

typedef TssStmt =
{
	var s:TssStmtDef;
	var line:Int;
}

enum TssStmtDef
{
	SDecl(type:String, names:Array<String>, inits:Array<TssExpr>);
	SExpr(e:TssExpr);
	SBlock(body:Array<TssStmt>);
	SIf(cond:TssExpr, then:TssStmt, otherwise:Null<TssStmt>);
	SWhile(cond:TssExpr, body:TssStmt);
	SDoWhile(body:TssStmt, cond:TssExpr);
	SFor(init:Array<TssStmt>, cond:Null<TssExpr>, step:Array<TssExpr>, body:TssStmt);
	SBreak;
	SContinue;
	SReturn(value:Null<TssExpr>);
	SGoto(label:String);
	SLabel(name:String);
	SEmpty;
}

typedef TssParam =
{
	var type:String;
	var byRef:Bool;
	var name:String;
	var def:Null<TssExpr>;
}

typedef TssFunc =
{
	var name:String;
	var type:String;
	var params:Array<TssParam>;
	/** null en un prototipo (`int f(int a);`). */
	var body:Null<Array<TssStmt>>;
	var line:Int;
	var file:String;
}

enum TssGlobal
{
	GVar(decl:TssStmt);
	GFunc(fn:TssFunc);
}
