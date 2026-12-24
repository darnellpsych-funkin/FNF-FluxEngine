package flux.langs.gdscript;

/** GDScript para Flux: lo que arma el parser (GdParser) y compila GdCompiler. */
enum GdExpr
{
	/** null, true, false, un entero o un texto */
	EConst(value:Dynamic);

	/** Un número escrito con punto (5.0) */
	EFloat(value:Float);

	EName(name:String);
	ESelf;
	EArray(items:Array<GdExpr>);
	EDict(keys:Array<GdExpr>, values:Array<GdExpr>);

	/** `-a`, `+a`, `~a`, `not a` */
	EUnop(op:String, e:GdExpr);

	EBinop(op:String, a:GdExpr, b:GdExpr);
	EAnd(a:GdExpr, b:GdExpr);
	EOr(a:GdExpr, b:GdExpr);

	/** `a if cond else b` */
	ETernary(cond:GdExpr, a:GdExpr, b:GdExpr);

	ECall(fn:GdExpr, args:Array<GdExpr>);

	/** `super(...)` (name null) o `super.nombre(...)` */
	ESuper(name:String, args:Array<GdExpr>);

	EField(obj:GdExpr, name:String);
	EIndex(obj:GdExpr, index:GdExpr);
	ELambda(fn:GdFuncDef);
	EAwait(e:GdExpr);

	/** `a is Tipo` y `a is not Tipo` */
	EIs(e:GdExpr, type:GdTypeRef, negated:Bool);

	EAs(e:GdExpr, type:GdTypeRef);

	/** `a in b` y `a not in b` */
	EIn(a:GdExpr, b:GdExpr, negated:Bool);

	/** `$Ruta` y `%Nombre` */
	ENode(path:String);

	/** Un valor que el compilador guardó antes (lo que devolvió un await) */
	ETemp(slot:Int);
}

/** `int`, `Array[String]`, `Enemigo.Estado`... */
class GdTypeRef
{
	public var name:String;
	public var args:Array<GdTypeRef>;

	public function new(name:String, ?args:Array<GdTypeRef>)
	{
		this.name = name;
		this.args = args != null ? args : [];
	}

	public function toString():String
		return args.length > 0 ? '$name[${args.join(', ')}]' : name;
}

class GdStmt
{
	public var line:Int;
	public var def:GdStmtDef;

	public function new(line:Int, def:GdStmtDef)
	{
		this.line = line;
		this.def = def;
	}
}

enum GdStmtDef
{
	SExpr(e:GdExpr);
	SVar(v:GdVarDef);

	/** `a = b`, o `a += b` (op '+') */
	SAssign(target:GdExpr, op:String, value:GdExpr);

	SIf(cond:GdExpr, body:Array<GdStmt>, orelse:Array<GdStmt>);
	SWhile(cond:GdExpr, body:Array<GdStmt>);
	SFor(name:String, type:GdTypeRef, iter:GdExpr, body:Array<GdStmt>);
	SMatch(e:GdExpr, branches:Array<GdBranch>);
	SReturn(e:GdExpr);
	SBreak;
	SContinue;
	SPass;
	SAssert(cond:GdExpr, message:GdExpr);
}

class GdBranch
{
	public var line:Int;
	public var patterns:Array<GdPattern> = [];

	/** `when condición` */
	public var guard:GdExpr;

	public var body:Array<GdStmt>;

	public function new(line:Int)
		this.line = line;
}

enum GdPattern
{
	/** `_` */
	PAny;

	PExpr(e:GdExpr);

	/** `var x` */
	PBind(name:String);

	/** `[1, _, ..]`: open es el `..` */
	PArray(items:Array<GdPattern>, open:Bool);

	/** `{"vida": 0, "nombre", ..}`: en values va null si solo importa que esté */
	PDict(keys:Array<GdExpr>, values:Array<GdPattern>, open:Bool);
}

/** Una variable o una constante, de una clase o de una función. */
class GdVarDef
{
	public var name:String;
	public var line:Int;
	public var type:GdTypeRef;

	/** `:=`, el tipo es el del valor */
	public var inferred:Bool = false;

	public var value:GdExpr;
	public var isConst:Bool = false;
	public var isStatic:Bool = false;
	public var onready:Bool = false;

	/** Las anotaciones @export... que tiene */
	public var exported:Bool = false;

	/** `set(valor):` y `get:`, o el nombre de la función en `set = nombre` */
	public var setter:GdFuncDef;

	public var getter:GdFuncDef;
	public var setterName:String;
	public var getterName:String;

	public function new(name:String, line:Int)
	{
		this.name = name;
		this.line = line;
	}
}

class GdParam
{
	public var name:String;
	public var type:GdTypeRef;
	public var inferred:Bool = false;
	public var value:GdExpr;

	public function new(name:String)
		this.name = name;
}

class GdFuncDef
{
	/** null en una lambda sin nombre */
	public var name:String;

	public var line:Int;
	public var params:Array<GdParam> = [];

	/** `...resto` */
	public var rest:String;

	public var returnType:GdTypeRef;
	public var isStatic:Bool = false;
	public var isLambda:Bool = false;
	public var body:Array<GdStmt> = [];

	public function new(name:String, line:Int)
	{
		this.name = name;
		this.line = line;
	}
}

class GdEnumDef
{
	/** null en `enum {A, B}` */
	public var name:String;

	public var line:Int;
	public var names:Array<String> = [];

	/** null: el anterior más uno */
	public var values:Array<GdExpr> = [];

	public function new(name:String, line:Int)
	{
		this.name = name;
		this.line = line;
	}
}

class GdClassDef
{
	/** El de `class Nombre` o el de `class_name Nombre`; null si no tiene */
	public var name:String;

	public var line:Int = 1;

	/** `extends Nombre` */
	public var parent:GdTypeRef;

	/** `extends "res://base.gd"` */
	public var parentPath:String;

	public var vars:Array<GdVarDef> = [];
	public var consts:Array<GdVarDef> = [];
	public var enums:Array<GdEnumDef> = [];
	public var funcs:Array<GdFuncDef> = [];
	public var signals:Array<{name:String, params:Array<String>, line:Int}> = [];
	public var classes:Array<GdClassDef> = [];

	public function new(name:String)
		this.name = name;
}
