package flux.langs.escript;

import flux.langs.escript.EsParser.EsFlag;

/**
 * Los objetos de EScript que no son de Haxe directo.
 *
 * Valores: void = null, Bool, Number = Float, String = String de Haxe, Array = Array de
 * Haxe, Map = EsMap, Identifier = EsIdent. El resto (ExtObject, Type, funciones,
 * excepciones...) son EsObj. Lo que no es de EScript (los objetos del juego) se usa con
 * Reflect.
 */
class EsAttr
{
	public var value:Dynamic;
	public var flags:Int;

	public inline function new(value:Dynamic, flags:Int)
	{
		this.value = value;
		this.flags = flags;
	}

	public inline function isConst():Bool
		return flags & EsFlag.CONST != 0;

	public inline function isPrivate():Bool
		return flags & EsFlag.PRIVATE != 0;

	public inline function isTypeAttr():Bool
		return flags & EsFlag.TYPE != 0;

	public inline function isInit():Bool
		return flags & EsFlag.INIT != 0;
}

/** Un error de EScript tirado desde Haxe: un valor (lo que se tiró) o un mensaje. */
class EsError
{
	public var value:Dynamic;
	public var message:String;

	public function new(value:Dynamic, ?message:String)
	{
		this.value = value;
		this.message = message;
	}

	public function toString():String
		return message != null ? message : Std.string(value);
}

/** `exit` desde adentro de una función llamada desde Haxe. */
class EsExit
{
	public var value:Dynamic;

	public function new(value:Dynamic)
		this.value = value;
}

/** Un parámetro salteado: f(,2). */
class EsUndef
{
	public static final U:EsUndef = new EsUndef();

	function new() {}
}

class EsIdent
{
	public var name:String;

	public inline function new(name:String)
		this.name = name;

	public function toString():String
		return name;
}

class EsMapEntry
{
	public var key:Dynamic;
	public var value:Dynamic;

	public inline function new(key:Dynamic, value:Dynamic)
	{
		this.key = key;
		this.value = value;
	}
}

/** Un Map de EScript: las claves son textos (key.toString()) y se recorre en orden. */
class EsMap
{
	public var data:Map<String, EsMapEntry> = new Map();

	var sorted:Array<String>;
	var size:Int = 0;

	public function new() {}

	public inline function count():Int
		return size;

	public inline function getEntry(key:String):EsMapEntry
		return data.get(key);

	public function get(key:String):Dynamic
	{
		var e:EsMapEntry = data.get(key);
		return e != null ? e.value : null;
	}

	public function set(key:String, keyObj:Dynamic, value:Dynamic):Void
	{
		var e:EsMapEntry = data.get(key);
		if (e != null)
		{
			e.key = keyObj;
			e.value = value;
			return;
		}
		data.set(key, new EsMapEntry(keyObj, value));
		size++;
		sorted = null;
	}

	public function remove(key:String):Bool
	{
		if (!data.remove(key))
			return false;
		size--;
		sorted = null;
		return true;
	}

	public function clear():Void
	{
		data = new Map();
		size = 0;
		sorted = null;
	}

	/** Las claves en orden (como std::map). */
	public function keys():Array<String>
	{
		if (sorted == null)
		{
			sorted = [for (k in data.keys()) k];
			sorted.sort(function(a, b) return a < b ? -1 : (a > b ? 1 : 0));
		}
		return sorted;
	}

	public function copy():EsMap
	{
		var m:EsMap = new EsMap();
		for (k in keys())
		{
			var e:EsMapEntry = data.get(k);
			m.set(k, e.key, EsVM.copyValue(e.value));
		}
		return m;
	}

	public function swap(other:EsMap):Void
	{
		var d = data;
		data = other.data;
		other.data = d;
		var s:Int = size;
		size = other.size;
		other.size = s;
		sorted = null;
		other.sorted = null;
	}
}

/** Un objeto con atributos (ExtObject y lo que hereda de él). */
class EsObj
{
	static var counter:Int = 0;

	public var type:EsType;
	public var attrs:Map<String, EsAttr>;
	public var uid(default, null):Int;

	public function new(type:EsType)
	{
		this.type = type;
		uid = ++counter;
	}

	/** Si se le pueden poner atributos propios. */
	public function canHoldAttrs():Bool
		return true;

	/** El nombre de la clase de C++ en EScript (getTypeName()). */
	public function typeName():String
		return 'ExtObject';

	public function accessAttr(name:String, localOnly:Bool):EsAttr
	{
		if (attrs != null)
		{
			var a:EsAttr = attrs.get(name);
			if (a != null)
				return a;
		}
		if (localOnly || type == null)
			return null;
		return type.findTypeAttr(name);
	}

	public function setAttr(name:String, attr:EsAttr):Bool
	{
		if (!canHoldAttrs())
			return false;
		if (attrs == null)
			attrs = new Map();
		attrs.set(name, attr);
		return true;
	}

	/** Copia los atributos de otro objeto (los valores se copian). */
	public function cloneAttrsFrom(other:EsObj):Void
	{
		if (other.attrs == null)
			return;
		for (k in other.attrs.keys())
		{
			var a:EsAttr = other.attrs.get(k);
			setAttr(k, new EsAttr(EsVM.copyValue(a.value), a.flags));
		}
	}

	public function clone():EsObj
	{
		var c:EsObj = new EsObj(type);
		c.cloneAttrsFrom(this);
		return c;
	}
}

/** Object (sin atributos propios). */
class EsPlainObj extends EsObj
{
	override public function canHoldAttrs():Bool
		return false;

	override public function typeName():String
		return 'Object';

	override public function clone():EsObj
		return new EsPlainObj(type);
}

class EsType extends EsObj
{
	public static final HINT:String = 'This may be a result of: Adding object attributes to a Type AFTER inheriting from that Type, '
		+ 'adding object attributes to a Type AFTER creating instances of that Type, '
		+ 'or adding object attributes to a Type whose instances cannot store object attributes. ';

	public var base:EsType;
	public var callByValue:Bool = false;
	public var containsObjAttrs:Bool = false;
	public var allowsInheritance:Bool = false;

	/** Los tipos de EScript (Number, Array...) que tienen caminos rápidos. */
	public var builtin:Bool = false;

	/** Si el script cambió un operador (o _get/_set) de un tipo builtin. */
	public var customOps:Bool = false;

	public function new(base:EsType, typeOfType:EsType)
	{
		super(typeOfType);
		this.base = base;
		attrs = new Map();
		if (base != null)
			base.copyObjAttrsTo(this);
	}

	override public function typeName():String
		return 'Type';

	override public function accessAttr(name:String, localOnly:Bool):EsAttr
	{
		var a:EsAttr = attrs.get(name);
		if (a != null || localOnly)
			return a;
		if (base != null)
		{
			a = base.findTypeAttr(name);
			if (a != null)
				return a;
		}
		return type != null ? type.findTypeAttr(name) : null;
	}

	/** Un atributo de tipo (en este tipo o en sus bases). */
	public function findTypeAttr(name:String):EsAttr
	{
		var t:EsType = this;
		while (t != null)
		{
			var a:EsAttr = t.attrs.get(name);
			if (a != null)
			{
				if (a.flags & EsFlag.TYPE == 0)
					throw new EsError(null, "(findTypeAttribute) type-attribute expected but object-attribute found. ('" + name + "')\n" + HINT);
				return a;
			}
			t = t.base;
		}
		return null;
	}

	override public function setAttr(name:String, attr:EsAttr):Bool
	{
		attrs.set(name, attr);
		if (attr.flags & EsFlag.TYPE == 0)
			containsObjAttrs = true;
		if (builtin && isFastName(name))
			customOps = true;
		return true;
	}

	static function isFastName(name:String):Bool
	{
		if (name.length == 0)
			return false;
		var c:Int = StringTools.fastCodeAt(name, 0);
		var word:Bool = (c >= 'a'.code && c <= 'z'.code) || (c >= 'A'.code && c <= 'Z'.code) || c == '_'.code;
		return !word || name == '_get' || name == '_set' || StringTools.endsWith(name, '_pre') || StringTools.endsWith(name, '_post');
	}

	public function copyObjAttrsTo(obj:EsObj):Void
	{
		if (!containsObjAttrs)
			return;
		for (k in attrs.keys())
		{
			var a:EsAttr = attrs.get(k);
			if (a.flags & EsFlag.TYPE != 0)
				continue;
			obj.setAttr(k, new EsAttr(EsVM.copyValue(a.value), a.flags));
		}
	}

	public function isBaseOf(t:EsType):Bool
	{
		while (t != null)
		{
			if (t == this)
				return true;
			t = t.base;
		}
		return false;
	}

	public inline function hasBase(t:EsType):Bool
		return t != null && t.isBaseOf(this);

	override public function clone():EsObj
		return new EsType(base, type);
}

class EsNamespace extends EsObj
{
	override public function typeName():String
		return 'Namespace';

	override public function clone():EsObj
	{
		var c:EsNamespace = new EsNamespace(type);
		c.cloneAttrsFrom(this);
		return c;
	}
}

class EsException extends EsObj
{
	public var message:String = '';
	public var file:String = '';
	public var line:Int = -1;
	public var stackInfo:String = '';

	public function new(type:EsType, message:String)
	{
		super(type);
		this.message = message;
		type.copyObjAttrsTo(this);
	}

	override public function typeName():String
		return 'Exception';

	public function describe():String
	{
		var s:StringBuf = new StringBuf();
		s.add('[#');
		s.add(typeName());
		s.add(' "');
		s.add(message);
		s.add('"');
		if (line >= 0 || (file != null && file.length > 0))
		{
			s.add(' near ');
			if (file != null && file.length > 0)
				s.add("'" + file + "'");
			if (line >= 0)
				s.add(':' + line);
		}
		if (stackInfo != null && stackInfo.length > 0)
			s.add('\n' + stackInfo);
		s.add(']');
		return s.toString();
	}

	override public function clone():EsObj
	{
		var c:EsException = new EsException(type, message);
		c.file = file;
		c.line = line;
		c.stackInfo = stackInfo;
		c.cloneAttrsFrom(this);
		return c;
	}
}

typedef EsNativeFn = (vm:EsVM, self:Dynamic, args:Array<Dynamic>) -> Dynamic;

/** Una función de Haxe (Function de EScript). */
class EsNative extends EsObj
{
	public var name:String;
	public var minParams:Int;
	public var maxParams:Int;
	public var fn:EsNativeFn;
	public var calls:Int = 0;

	public function new(type:EsType, name:String, minParams:Int, maxParams:Int, fn:EsNativeFn)
	{
		super(type);
		this.name = name;
		this.minParams = minParams;
		this.maxParams = maxParams;
		this.fn = fn;
	}

	override public function canHoldAttrs():Bool
		return false;

	override public function typeName():String
		return 'Function';

	override public function clone():EsObj
		return this;
}

class EsStaticData
{
	public var names:Array<String> = [];
	public var values:Array<Dynamic> = [];

	public function new() {}

	public function declare(name:String):Int
	{
		names.push(name);
		values.push(null);
		return names.length - 1;
	}
}

/** Las instrucciones de una función (InstructionBlock). */
class EsCode
{
	public var ops:Array<Int> = [];
	public var args:Array<Int> = [];
	public var lines:Array<Int> = [];
	public var nums:Array<Float> = [];
	public var strs:Array<String> = [];
	public var fns:Array<EsUserFn> = [];
	public var locals:Array<String> = ['this', 'thisFn', '__result'];

	/** Si hay parámetros con valor por defecto (hace falta saber cuáles se pasaron). */
	public var hasDefaults:Bool = false;

	var strIndex:Map<String, Int> = new Map();

	public function new() {}

	public function str(s:String):Int
	{
		var i:Null<Int> = strIndex.get(s);
		if (i != null)
			return i;
		strs.push(s);
		strIndex.set(s, strs.length - 1);
		return strs.length - 1;
	}

	public function num(n:Float):Int
	{
		for (i in 0...nums.length)
			if (nums[i] == n && (n != 0 || 1 / nums[i] == 1 / n))
				return i;
		nums.push(n);
		return nums.length - 1;
	}

	public function declareLocal(name:String):Int
	{
		locals.push(name);
		return locals.length - 1;
	}
}

class EsUserFn extends EsObj
{
	public var code:EsCode;
	public var statics:EsStaticData;
	public var paramCount:Int = 0;
	public var minParams:Int = 0;

	/** -1 si tiene un multi-parámetro. */
	public var maxParams:Int = 0;

	/** El índice del multi-parámetro, o -1. */
	public var multiParam:Int = -1;

	/** -1 para el código de un archivo (o de eval). */
	public var line:Int = -1;

	public var file:String = '';
	public var source:String;
	public var codeStart:Int = 0;
	public var codeEnd:Int = 0;

	public function new(type:EsType)
		super(type);

	override public function typeName():String
		return 'UserFunction';

	public function getCode():String
	{
		if (source == null)
			return '';
		if (line < 0)
			return source;
		return source.substring(codeStart, codeEnd);
	}

	override public function clone():EsObj
	{
		var c:EsUserFn = new EsUserFn(type);
		c.code = code;
		c.statics = statics;
		c.paramCount = paramCount;
		c.minParams = minParams;
		c.maxParams = maxParams;
		c.multiParam = multiParam;
		c.line = line;
		c.file = file;
		c.source = source;
		c.codeStart = codeStart;
		c.codeEnd = codeEnd;
		c.cloneAttrsFrom(this);
		return c;
	}
}

/** `obj -> fn` y los parámetros ligados. */
class EsBinder extends EsObj
{
	public var obj:Dynamic;
	public var objBound:Bool;
	public var fn:Dynamic;
	public var params:Array<Dynamic>;

	public function new(type:EsType, obj:Dynamic, objBound:Bool, fn:Dynamic, params:Array<Dynamic>)
	{
		super(type);
		this.obj = obj;
		this.objBound = objBound;
		this.fn = fn;
		this.params = params != null ? params : [];
	}

	override public function canHoldAttrs():Bool
		return false;

	override public function typeName():String
		return 'FnBinder';

	override public function clone():EsObj
		return new EsBinder(type, obj, objBound, fn, params.copy());
}

/** Un iterador de Haxe (de Array, Map, String o Collection). */
class EsIter extends EsObj
{
	override public function canHoldAttrs():Bool
		return false;

	override public function typeName():String
		return 'Iterator';

	public function end():Bool
		return true;

	public function key():Dynamic
		return null;

	public function value():Dynamic
		return null;

	public function next():Void {}

	public function reset():Void {}
}

class EsArrayIter extends EsIter
{
	var arr:Array<Dynamic>;
	var i:Int = 0;

	public function new(type:EsType, arr:Array<Dynamic>)
	{
		super(type);
		this.arr = arr;
	}

	override public function typeName():String
		return 'ArrayIterator';

	override public function end():Bool
		return i >= arr.length;

	override public function key():Dynamic
		return i;

	override public function value():Dynamic
		return i < arr.length ? arr[i] : null;

	override public function next():Void
		i++;

	override public function reset():Void
		i = 0;

	override public function clone():EsObj
	{
		var c:EsArrayIter = new EsArrayIter(type, arr);
		c.i = i;
		return c;
	}
}

class EsMapIter extends EsIter
{
	var map:EsMap;
	var keys:Array<String>;
	var i:Int = 0;

	public function new(type:EsType, map:EsMap)
	{
		super(type);
		this.map = map;
		keys = map.keys().copy();
	}

	override public function typeName():String
		return 'MapIterator';

	override public function end():Bool
		return i >= keys.length;

	override public function key():Dynamic
	{
		if (i >= keys.length)
			return null;
		var e:EsMapEntry = map.getEntry(keys[i]);
		return e != null ? e.key : null;
	}

	override public function value():Dynamic
	{
		if (i >= keys.length)
			return null;
		var e:EsMapEntry = map.getEntry(keys[i]);
		return e != null ? e.value : null;
	}

	override public function next():Void
		i++;

	override public function reset():Void
	{
		keys = map.keys().copy();
		i = 0;
	}
}

/** El iterador de una función con yield. */
class EsYieldIter extends EsObj
{
	public var frame:EsFrame;
	public var current:Dynamic;
	public var counter:Int = 0;

	public function new(type:EsType, frame:EsFrame, value:Dynamic)
	{
		super(type);
		this.frame = frame;
		this.current = value;
	}

	override public function canHoldAttrs():Bool
		return false;

	override public function typeName():String
		return 'YieldIterator';
}

/** Una llamada a una función de EScript (FunctionCallContext). */
class EsFrame
{
	public var fn:EsUserFn;
	public var code:EsCode;
	public var pc:Int = 0;
	public var locals:Array<Dynamic>;

	/** Los parámetros que no se pasaron (sólo si la función tiene valores por defecto). */
	public var unset:Array<Bool>;

	public var stack:Array<Dynamic> = [];
	public var caller:Dynamic;
	public var handler:Int = -1;
	public var ctorCall:Bool = false;
	public var callerAsResult:Bool = false;
	public var stopAfterEnding:Bool = false;
	public var parent:EsFrame;

	public function new(fn:EsUserFn, caller:Dynamic)
	{
		this.fn = fn;
		this.code = fn.code;
		this.caller = caller;
		// (sin resize: en hxcpp los lugares nuevos de un Array<Dynamic> quedan en 0, no en null)
		var n:Int = code.locals.length;
		locals = [caller, fn];
		for (_ in 2...n)
			locals.push(null);
	}

	public inline function initCaller(c:Dynamic):Void
	{
		caller = c;
		locals[0] = c;
	}

	public function currentLine():Int
	{
		var i:Int = pc > 0 ? pc - 1 : 0;
		return i < code.lines.length ? code.lines[i] : -1;
	}
}
