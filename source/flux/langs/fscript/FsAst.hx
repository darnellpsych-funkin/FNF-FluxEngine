package flux.langs.fscript;

/** Una expresión de FScript con dónde empieza y termina (como los Span del original). */
class FsExpr
{
	public var e:FsExprDef;
	public var line:Int;
	public var col:Int;
	public var endLine:Int;
	public var endCol:Int;

	/** Si es una llamada pegada `f(x)` (de Flux, como en F#): se puede seguir con `.campo`. */
	public var call:Bool = false;

	/** "List.map" para `List.map`: el nombre completo de una cadena de `.` (lo calcula el intérprete). */
	public var path:String = null;

	public function new(e:FsExprDef, line:Int, col:Int, endLine:Int, endCol:Int)
	{
		this.e = e;
		this.line = line;
		this.col = col;
		this.endLine = endLine;
		this.endCol = endCol;
	}
}

/** Un parámetro: un nombre, `()` o (de Flux) un patrón como `(a, b)`. */
typedef FsParam =
{
	var name:String;
	var line:Int;
	var col:Int;
	@:optional var pattern:FsPattern;
}

typedef FsCase =
{
	var pattern:FsPattern;
	var guard:Null<FsExpr>;
	var body:FsExpr;
}

typedef FsField =
{
	var name:String;
	var value:FsExpr;
}

typedef FsRecBinding =
{
	var name:String;
	var value:FsExpr; // ya con los parámetros como fun
	var line:Int;
}

enum FsMapEntry
{
	MEKeyValue(key:FsExpr, value:FsExpr);
	MESpread(value:FsExpr);
}

enum FsInterpPart
{
	IPText(text:String);
	IPExpr(e:FsExpr);
}

enum FsExprDef
{
	EUnit;
	EInt(v:Int);
	EFloat(v:Float);
	EBool(v:Bool);
	EStr(v:String);
	EVar(name:String);
	ETypeApply(e:FsExpr, types:Array<FsTypeRef>);
	EParen(e:FsExpr);
	ELambda(param:FsParam, body:FsExpr);
	EApply(fn:FsExpr, arg:FsExpr);
	EIf(cond:FsExpr, yes:FsExpr, no:FsExpr);
	ERaise(e:FsExpr);
	EFor(name:String, source:FsExpr, body:FsExpr);
	EMatch(e:FsExpr, cases:Array<FsCase>);
	ELet(name:String, value:FsExpr, body:FsExpr, isRec:Bool, mutable:Bool);
	ELetPattern(pattern:FsPattern, value:FsExpr, body:FsExpr);
	ELetRecGroup(bindings:Array<FsRecBinding>, body:FsExpr);
	EList(items:Array<FsExpr>);
	ERange(a:FsExpr, b:FsExpr);
	ETuple(items:Array<FsExpr>);
	ERecord(fields:Array<FsField>);
	EMap(entries:Array<FsMapEntry>);
	ERecordUpdate(target:FsExpr, updates:Array<FsField>, structural:Bool);
	EFieldGet(target:FsExpr, field:String);
	EIndexGet(target:FsExpr, key:FsExpr);
	EBinOp(op:String, a:FsExpr, b:FsExpr);
	ESome(e:FsExpr);
	ENone;
	ETypeOf(name:String);
	ENameOf(name:String);
	EInterp(parts:Array<FsInterpPart>);
	// de Flux
	ENeg(e:FsExpr);
	EAssign(target:FsExpr, value:FsExpr);
}

class FsPattern
{
	public var p:FsPatternDef;
	public var line:Int;

	public function new(p:FsPatternDef, line:Int)
	{
		this.p = p;
		this.line = line;
	}
}

typedef FsMapClause =
{
	var key:FsPattern;
	var value:FsPattern;
}

typedef FsFieldPattern =
{
	var name:String;
	var pattern:FsPattern;
}

enum FsPatternDef
{
	PWild;
	PVar(name:String);
	PLit(value:Dynamic);
	PNil;
	PCons(head:FsPattern, tail:FsPattern);
	PTuple(items:Array<FsPattern>);
	PRecord(fields:Array<FsFieldPattern>);
	PMap(clauses:Array<FsMapClause>, tail:Null<FsPattern>);
	PSome(p:FsPattern);
	PNone;
	PUnion(qualifier:Null<String>, caseName:String, payload:Null<FsPattern>);
	PTypeRef(type:FsTypeRef);
}

typedef FsTypeField =
{
	var name:String;
	var type:FsTypeRef;
}

enum FsTypeRef
{
	TRName(name:String);
	TRVar(name:String);
	TRApplied(name:String, args:Array<FsTypeRef>);
	TRTuple(items:Array<FsTypeRef>);
	TRFun(a:FsTypeRef, b:FsTypeRef);
	TRPostfix(inner:FsTypeRef, kind:String);
	TRMap(key:FsTypeRef, value:FsTypeRef);
	TRRecord(fields:Array<FsTypeField>);
	TRStructural(fields:Array<FsTypeField>);
}

typedef FsUnionCase =
{
	var name:String;
	var payload:Null<FsTypeRef>;
}

class FsTypeDef
{
	public var name:String;
	public var params:Array<String>;
	public var isRec:Bool;
	public var fields:Array<FsTypeField>;
	public var cases:Array<FsUnionCase>;
	public var line:Int;

	public function new(name:String, params:Array<String>, isRec:Bool, fields:Array<FsTypeField>, cases:Array<FsUnionCase>, line:Int)
	{
		this.name = name;
		this.params = params;
		this.isRec = isRec;
		this.fields = fields;
		this.cases = cases;
		this.line = line;
	}
}

enum FsStmt
{
	SType(def:FsTypeDef);
	SImport(alias:String, path:String, line:Int);
	SLet(name:String, value:FsExpr, isRec:Bool, mutable:Bool, line:Int);
	SLetPattern(pattern:FsPattern, value:FsExpr, line:Int);
	SLetRecGroup(bindings:Array<FsRecBinding>, line:Int);
	/** `[<Import(...)>] let nombre : tipo` (para los backends de .NET): no se puede ejecutar. */
	SBackendImport(name:String, line:Int);
	SExpr(e:FsExpr);
}
