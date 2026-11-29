package flux.langs.tscript;

import flux.langs.tscript.TsAst;

/** Qué tipo de ámbito es (los locales son Function y Block). */
enum abstract TsScopeKind(Int)
{
	var KBuiltin = 0;
	var KGlobal = 1;
	var KNamespace = 2;
	var KClass = 3;
	var KFunction = 4;
	var KBlock = 5;
}

/** Un ámbito: sus nombres, el de afuera y lo que se importó con `use`. */
class TsScope
{
	public var vars:Map<String, Dynamic> = new Map<String, Dynamic>();

	/** Los nombres que son variables (con `var` o parámetros); los otros son funciones, clases y namespaces. */
	public var isVar:Map<String, Bool> = new Map<String, Bool>();

	public var parent:TsScope;
	public var kind:TsScopeKind;

	/** En un ámbito de clase, la clase. */
	public var cls:TsClass = null;

	/** En la llamada a un método, el objeto (`this`). */
	public var self:TsObject = null;

	/** En una llamada, la función. */
	public var fn:TsFunction = null;

	/** `use namespace X;` */
	public var uses:Array<TsNamespace> = null;

	/** `from X use a as b;` */
	public var aliases:Map<String, TsAlias> = null;

	public function new(kind:TsScopeKind, parent:TsScope)
	{
		this.kind = kind;
		this.parent = parent;
	}

	public inline function isLocal():Bool
		return kind == KFunction || kind == KBlock;

	public function declareVar(name:String, value:Dynamic):Void
	{
		vars.set(name, value);
		isVar.set(name, true);
	}
}

/** Un nombre importado de un namespace o de una clase (`from X use a as b`). */
class TsAlias
{
	public var owner:Dynamic;
	public var name:String;

	public function new(owner:Dynamic, name:String)
	{
		this.owner = owner;
		this.name = name;
	}
}

class TsNamespace
{
	public var name:String;
	public var scope:TsScope;

	public function new(name:String, scope:TsScope)
	{
		this.name = name;
		this.scope = scope;
	}

	public function toString():String
		return '<Namespace $name>';
}

/** Una función de TScript: declarada, anónima (con su clausura), un método o una del sistema. */
class TsFunction
{
	public var name:String;
	public var decl:TsFuncDecl;

	/** El ámbito donde se busca lo que la función usa. */
	public var home:TsScope;

	/** La clase de un método o de una función static. */
	public var cls:TsClass = null;

	public var isStatic:Bool = false;
	public var isLambda:Bool = false;
	public var closureNames:Array<String> = null;
	public var closureValues:Array<Dynamic> = null;

	/** Las funciones del sistema (print, los métodos de los tipos...). */
	public var native:Array<Dynamic>->Dynamic = null;

	public function new(name:String, decl:TsFuncDecl, home:TsScope)
	{
		this.name = name;
		this.decl = decl;
		this.home = home;
	}

	public static function makeNative(name:String, fn:Array<Dynamic>->Dynamic):TsFunction
	{
		var f:TsFunction = new TsFunction(name, null, null);
		f.native = fn;
		return f;
	}

	public function toString():String
	{
		if (name != null)
			return '<Function ' + (cls != null ? cls.name + '.' : '') + name + '>';
		return '<Function anonymous ' + (decl != null ? Std.string(decl.line) : '') + '>';
	}
}

/** Un método unido a su objeto (`obj.metodo` sin llamarlo). */
class TsMethod
{
	public var self:TsObject;
	public var fn:TsFunction;

	public function new(self:TsObject, fn:TsFunction)
	{
		this.self = self;
		this.fn = fn;
	}

	public function toString():String
		return fn.toString();
}

/** Un miembro de una clase. */
class TsMember
{
	public static inline var VAR:Int = 0;
	public static inline var FUNCTION:Int = 1;
	public static inline var NESTED:Int = 2;

	public var name:String;
	public var owner:TsClass;
	public var visibility:String;
	public var isStatic:Bool;
	public var kind:Int;
	public var fn:TsFunction = null;
	public var init:TsExpr = null;

	/** El valor de una variable static, o la clase/namespace de adentro. */
	public var value:Dynamic = null;

	/** La clave de la variable en los objetos. */
	public var key:String;

	public function new(name:String, owner:TsClass, visibility:String, isStatic:Bool, kind:Int)
	{
		this.name = name;
		this.owner = owner;
		this.visibility = visibility;
		this.isStatic = isStatic;
		this.kind = kind;
		key = owner.id + ':' + name;
	}
}

/** Una clase de TScript. */
class TsClass
{
	static var nextId:Int = 1;

	public var id(default, null):Int;
	public var name:String;
	public var decl:TsClassDecl;

	/** El ámbito de la clase (para los nombres dentro de los métodos). */
	public var scope:TsScope;

	public var superClass:TsClass = null;
	public var resolved:Bool = false;
	public var members:Map<String, TsMember> = new Map<String, TsMember>();

	/** Las variables de los objetos, en orden. */
	public var attributes:Array<TsMember> = [];

	public var ctor:TsFunction = null;
	public var ctorVisibility:String = 'public';

	public function new(decl:TsClassDecl, outer:TsScope)
	{
		id = nextId++;
		this.decl = decl;
		name = decl.name;
		scope = new TsScope(KClass, outer);
		scope.cls = this;
	}

	/** Si esta clase es `other` o hereda de ella. */
	public function isSubclassOf(other:TsClass):Bool
	{
		var c:TsClass = this;
		while (c != null)
		{
			if (c == other)
				return true;
			c = c.superClass;
		}
		return false;
	}

	public function toString():String
		return '<Type $name>';
}

/** Un objeto de una clase de TScript. */
class TsObject
{
	public var cls:TsClass;
	public var attrs:Map<String, Dynamic> = new Map<String, Dynamic>();

	public function new(cls:TsClass)
		this.cls = cls;

	public function toString():String
		return '<${cls.name}>';
}

/** Un Range de TScript: `inicio:fin` (sin incluir el fin). */
class TsRange
{
	public var begin:Int;
	public var end:Int;

	public function new(begin:Int, end:Int)
	{
		this.begin = begin;
		this.end = end;
	}

	public inline function size():Int
		return end > begin ? end - begin : 0;

	public function toString():String
		return '$begin:$end';
}

/** Un Dictionary de TScript (claves String, en el orden en que se agregaron). */
class TsDict
{
	public var keys:Array<String> = [];
	public var map:Map<String, Dynamic> = new Map<String, Dynamic>();

	public function new() {}

	public inline function has(key:String):Bool
		return map.exists(key);

	public inline function get(key:String):Dynamic
		return map.get(key);

	public function set(key:String, value:Dynamic):Void
	{
		if (!map.exists(key))
			keys.push(key);
		map.set(key, value);
	}

	public function remove(key:String):Bool
	{
		if (!map.exists(key))
			return false;
		map.remove(key);
		keys.remove(key);
		return true;
	}

	public function copy():TsDict
	{
		var d:TsDict = new TsDict();
		for (k in keys)
			d.set(k, map.get(k));
		return d;
	}
}

/** Un tipo de TScript que no es una clase del script: Integer, String, Array... o uno de Haxe. */
class TsType
{
	public var name:String;

	/** Lo que hace `Tipo(...)`: convertir o crear (null si no se puede). */
	public var ctor:Array<Dynamic>->Dynamic = null;

	/** Sus funciones static (`String.join`, `Real.inf`...). */
	public var statics:Map<String, Dynamic> = new Map<String, Dynamic>();

	public function new(name:String)
		this.name = name;

	public function toString():String
		return '<Type $name>';
}

/** Lo que tira `throw` (se atrapa con try/catch). */
class TsThrow
{
	public var value:Dynamic;
	public var line:Int;

	public function new(value:Dynamic, line:Int)
	{
		this.value = value;
		this.line = line;
	}
}

/** Lo que tira `terminate()`: termina el script sin error. */
class TsTerminate
{
	public function new() {}
}
