package flux.langs.tscript;

/** Una expresión de TScript con su línea. */
typedef TsExpr =
{
	var e:TsExprDef;
	var line:Int;
}

enum TsExprDef
{
	/** null, true/false, un Integer, un Real o un String. */
	EConst(value:Dynamic);
	EArray(items:Array<TsExpr>);
	EDict(keys:Array<String>, values:Array<TsExpr>);
	/** `function [x, y = 2*x] (a) { ... }` */
	ELambda(fn:TsFuncDecl, closureNames:Array<String>, closureValues:Array<TsExpr>);
	EName(name:String);
	EThis;
	/** `super.nombre` */
	ESuper(name:String);
	EMember(target:TsExpr, name:String);
	EIndex(target:TsExpr, index:TsExpr);
	/** `names[i]` es el nombre de un argumento con nombre (`f(b = 2)`), o null. */
	ECall(fn:TsExpr, args:Array<TsExpr>, names:Array<String>);
	/** `-`, `+` y `not`. */
	EUnop(op:String, value:TsExpr);
	/** `+ - * / // % ^ == != < <= > >= : and or xor` */
	EBinop(op:String, left:TsExpr, right:TsExpr);
}

/** Una instrucción (o declaración) de TScript con su línea. */
typedef TsStmt =
{
	var s:TsStmtDef;
	var line:Int;
}

enum TsStmtDef
{
	SVar(names:Array<String>, inits:Array<TsExpr>);
	SFunction(fn:TsFuncDecl);
	SClass(cls:TsClassDecl);
	SNamespace(name:String, body:Array<TsStmt>);
	/** `use namespace a.b;`, `from a use b, c as d;`, `use a.b as c;` */
	SUse(from:Array<String>, items:Array<TsUseItem>);
	SExpr(e:TsExpr);
	/** `=`, `+=`, `-=`, `*=`, `/=`, `//=`, `%=`, `^=` */
	SAssign(target:TsExpr, op:String, value:TsExpr);
	SBlock(body:Array<TsStmt>);
	SIf(cond:TsExpr, then:TsStmt, otherwise:Null<TsStmt>);
	/** `for var i in x do`, `for i in x do` (variable que ya existe) y `for x do`. */
	SFor(declare:Bool, target:Null<TsExpr>, iterable:TsExpr, body:TsStmt);
	SWhile(cond:TsExpr, body:TsStmt);
	SDoWhile(body:TsStmt, cond:TsExpr);
	SBreak;
	SContinue;
	SReturn(value:Null<TsExpr>);
	SThrow(value:TsExpr);
	STry(body:TsStmt, name:String, handler:TsStmt);
	SInclude(path:String);
	SEmpty;
}

typedef TsUseItem =
{
	var isNamespace:Bool;
	var path:Array<String>;
	var alias:Null<String>;
}

typedef TsParamDecl =
{
	var name:String;
	var def:Null<TsExpr>;
}

typedef TsFuncDecl =
{
	var name:String;
	var params:Array<TsParamDecl>;
	var body:Array<TsStmt>;
	var line:Int;
}

/** Un miembro de una clase: una variable, función, clase o namespace con su visibilidad. */
typedef TsMemberDecl =
{
	var visibility:String;
	var isStatic:Bool;
	var decl:TsStmt;
}

typedef TsClassDecl =
{
	var name:String;
	var superName:Null<Array<String>>;
	var members:Array<TsMemberDecl>;
	var ctor:Null<TsFuncDecl>;
	var ctorVisibility:String;
	var superArgs:Null<Array<TsExpr>>;
	var directives:Array<TsStmt>;
	var line:Int;
}
