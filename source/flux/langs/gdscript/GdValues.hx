package flux.langs.gdscript;

import flux.langs.gdscript.GdClass;

/** GDScript para Flux: los valores que no son de Haxe. */
class GdValue
{
	/** Un campo que no existe (null puede ser un valor). */
	public static final NONE:Dynamic = new GdNone();

	/** Lo que entiende el juego (un Color es un FlxColor, un Dictionary es un objeto...). */
	public function toHaxe():Dynamic
		return this;

	/** En un if. */
	public function truthy():Bool
		return true;

	public function equals(other:Dynamic):Bool
		return other == this;

	public function typeName():String
		return 'Object';

	/** `valor.name`, o NONE. */
	public function getField(name:String):Dynamic
		return NONE;

	/** `valor.name = value`. Devuelve false si no lo tiene. */
	public function setField(name:String, value:Dynamic):Bool
		return false;

	/** `valor.name(args)`, o NONE si no tiene esa función. */
	public function callMethod(interp:GdInterp, name:String, args:Array<Dynamic>):Dynamic
		return NONE;

	/** Como se ve con print(). */
	public function toString():String
		return typeName();
}

private class GdNone
{
	public function new() {}

	public function toString():String
		return '<nada>';
}

/**
 * Los valores que se copian (Vector2, Color, Rect2...). Acá no cambian nunca: `a.x = 5` guarda en `a`
 * uno nuevo, así dos variables no comparten el mismo.
 */
class GdStruct extends GdValue
{
	/** Una copia con ese campo cambiado, o null si no lo tiene. */
	public function with(name:String, value:Dynamic):GdStruct
		return null;

	/** Sus números, para sumar, comparar o pasar de a poco de uno a otro. */
	public function numbers():Array<Float>
		return [];

	/** Uno igual con otros números. */
	public function fromNumbers(list:Array<Float>):GdStruct
		return this;

	override public function equals(other:Dynamic):Bool
	{
		if (!Std.isOfType(other, GdStruct))
			return false;
		var a:Array<Float> = numbers();
		var b:Array<Float> = (cast other : GdStruct).numbers();
		if (a.length != b.length)
			return false;
		for (i in 0...a.length)
			if (a[i] != b[i])
				return false;
		return true;
	}

	/** Vector2(0, 0) es falso, como en Godot. */
	override public function truthy():Bool
	{
		for (n in numbers())
			if (n != 0)
				return true;
		return false;
	}

	/** a + b, a - b, a * b y a / b, número por número. */
	public function combine(op:String, other:GdStruct):GdStruct
	{
		var a:Array<Float> = numbers();
		var b:Array<Float> = other.numbers();
		if (a.length != b.length)
			return null;
		return fromNumbers([for (i in 0...a.length) operate(op, a[i], b[i])]);
	}

	/** a * 2, a / 2... */
	public function scaleBy(op:String, value:Float):GdStruct
		return fromNumbers([for (n in numbers()) operate(op, n, value)]);

	/** 2 / a... */
	public function scaleFrom(op:String, value:Float):GdStruct
		return fromNumbers([for (n in numbers()) operate(op, value, n)]);

	public static function operate(op:String, a:Float, b:Float):Float
	{
		return switch (op)
		{
			case '+': a + b;
			case '-': a - b;
			case '*': a * b;
			case '/': a / b;
			case '%': a % b;
			default: Math.NaN;
		}
	}

	public function lerpTo(other:GdStruct, weight:Float):GdStruct
	{
		var a:Array<Float> = numbers();
		var b:Array<Float> = other.numbers();
		return fromNumbers([for (i in 0...a.length) a[i] + ((i < b.length ? b[i] : 0) - a[i]) * weight]);
	}
}

class GdVector2 extends GdStruct
{
	public var x(default, null):Float;
	public var y(default, null):Float;

	/** Vector2i */
	public var whole(default, null):Bool;

	/**
	 * El FlxPoint del juego del que salió. Si no cambió desde entonces se vuelve a pasar ese mismo, así
	 * `FlxTween.tween(sprite.scale, {"x": 2}, 1)` mueve el del sprite.
	 */
	public var source:Dynamic = null;

	public function new(x:Float, y:Float, whole:Bool = false, ?source:Dynamic)
	{
		this.whole = whole;
		this.x = whole ? GdOps.truncate(x) : x;
		this.y = whole ? GdOps.truncate(y) : y;
		this.source = source;
	}

	override public function toHaxe():Dynamic
	{
		if (source != null)
		{
			var now:GdVector2 = GdHost.platform.toVector(source);
			if (now != null && now.x == x && now.y == y)
				return source;
		}
		return GdHost.platform.vectorToHaxe(this);
	}

	override public function typeName():String
		return whole ? 'Vector2i' : 'Vector2';

	override public function getField(name:String):Dynamic
	{
		return switch (name)
		{
			case 'x': x;
			case 'y': y;
			default: GdValue.NONE;
		}
	}

	override public function with(name:String, value:Dynamic):GdStruct
	{
		return switch (name)
		{
			case 'x': new GdVector2(GdOps.toFloat(value), y, whole);
			case 'y': new GdVector2(x, GdOps.toFloat(value), whole);
			default: null;
		}
	}

	override public function numbers():Array<Float>
		return [x, y];

	override public function fromNumbers(list:Array<Float>):GdStruct
		return new GdVector2(list[0], list[1], whole);

	/** Vector2 * Vector2i es un Vector2. */
	override public function combine(op:String, other:GdStruct):GdStruct
	{
		if (whole && Std.isOfType(other, GdVector2) && !(cast other : GdVector2).whole)
			return new GdVector2(x, y).combine(op, other);
		return super.combine(op, other);
	}

	public function length():Float
		return Math.sqrt(x * x + y * y);

	public function normalized():GdVector2
	{
		var size:Float = length();
		return size == 0 ? new GdVector2(0, 0) : new GdVector2(x / size, y / size);
	}

	public function angle():Float
		return Math.atan2(y, x);

	public function rotated(by:Float):GdVector2
	{
		var sin:Float = Math.sin(by);
		var cos:Float = Math.cos(by);
		return new GdVector2(x * cos - y * sin, x * sin + y * cos);
	}

	override public function toString():String
		return '(${GdOps.num(x)}, ${GdOps.num(y)})';
}

class GdVector3 extends GdStruct
{
	public var x(default, null):Float;
	public var y(default, null):Float;
	public var z(default, null):Float;
	public var whole(default, null):Bool;

	public function new(x:Float, y:Float, z:Float, whole:Bool = false)
	{
		this.whole = whole;
		this.x = whole ? GdOps.truncate(x) : x;
		this.y = whole ? GdOps.truncate(y) : y;
		this.z = whole ? GdOps.truncate(z) : z;
	}

	override public function toHaxe():Dynamic
		return {x: x, y: y, z: z};

	override public function typeName():String
		return whole ? 'Vector3i' : 'Vector3';

	override public function getField(name:String):Dynamic
	{
		return switch (name)
		{
			case 'x': x;
			case 'y': y;
			case 'z': z;
			default: GdValue.NONE;
		}
	}

	override public function with(name:String, value:Dynamic):GdStruct
	{
		return switch (name)
		{
			case 'x': new GdVector3(GdOps.toFloat(value), y, z, whole);
			case 'y': new GdVector3(x, GdOps.toFloat(value), z, whole);
			case 'z': new GdVector3(x, y, GdOps.toFloat(value), whole);
			default: null;
		}
	}

	override public function numbers():Array<Float>
		return [x, y, z];

	override public function fromNumbers(list:Array<Float>):GdStruct
		return new GdVector3(list[0], list[1], list[2], whole);

	public function length():Float
		return Math.sqrt(x * x + y * y + z * z);

	override public function toString():String
		return '(${GdOps.num(x)}, ${GdOps.num(y)}, ${GdOps.num(z)})';
}

class GdRect2 extends GdStruct
{
	public var position(default, null):GdVector2;
	public var size(default, null):GdVector2;

	public function new(position:GdVector2, size:GdVector2)
	{
		this.position = position;
		this.size = size;
	}

	override public function toHaxe():Dynamic
		return {x: position.x, y: position.y, width: size.x, height: size.y};

	override public function typeName():String
		return 'Rect2';

	override public function getField(name:String):Dynamic
	{
		return switch (name)
		{
			case 'position': position;
			case 'size': size;
			case 'end': end();
			default: GdValue.NONE;
		}
	}

	override public function with(name:String, value:Dynamic):GdStruct
	{
		if (!Std.isOfType(value, GdVector2))
			return null;
		var v:GdVector2 = cast value;
		return switch (name)
		{
			case 'position': new GdRect2(v, size);
			case 'size': new GdRect2(position, v);
			case 'end': new GdRect2(position, new GdVector2(v.x - position.x, v.y - position.y));
			default: null;
		}
	}

	public function end():GdVector2
		return new GdVector2(position.x + size.x, position.y + size.y);

	override public function numbers():Array<Float>
		return [position.x, position.y, size.x, size.y];

	override public function fromNumbers(list:Array<Float>):GdStruct
		return new GdRect2(new GdVector2(list[0], list[1]), new GdVector2(list[2], list[3]));

	override public function toString():String
		return '[P: $position, S: $size]';
}

class GdColor extends GdStruct
{
	public var r(default, null):Float;
	public var g(default, null):Float;
	public var b(default, null):Float;
	public var a(default, null):Float;

	public function new(r:Float, g:Float, b:Float, a:Float = 1)
	{
		this.r = r;
		this.g = g;
		this.b = b;
		this.a = a;
	}

	/** De un FlxColor (0xAARRGGBB). */
	public static function fromInt(argb:Int):GdColor
		return new GdColor(((argb >> 16) & 0xFF) / 255, ((argb >> 8) & 0xFF) / 255, (argb & 0xFF) / 255, ((argb >> 24) & 0xFF) / 255);

	static function byte(value:Float):Int
	{
		var n:Int = Math.round(value * 255);
		return n < 0 ? 0 : n > 255 ? 255 : n;
	}

	/** Un FlxColor. */
	public function toInt():Int
		return (byte(a) << 24) | (byte(r) << 16) | (byte(g) << 8) | byte(b);

	override public function toHaxe():Dynamic
		return toInt();

	override public function typeName():String
		return 'Color';

	/** Un color siempre es verdadero, salvo el negro opaco (como en Godot). */
	override public function truthy():Bool
		return !(r == 0 && g == 0 && b == 0 && a == 1);

	override public function numbers():Array<Float>
		return [r, g, b, a];

	override public function fromNumbers(list:Array<Float>):GdStruct
		return new GdColor(list[0], list[1], list[2], list[3]);

	override public function getField(name:String):Dynamic
	{
		return switch (name)
		{
			case 'r': r;
			case 'g': g;
			case 'b': b;
			case 'a': a;
			case 'r8': byte(r);
			case 'g8': byte(g);
			case 'b8': byte(b);
			case 'a8': byte(a);
			case 'h': hsv()[0];
			case 's': hsv()[1];
			case 'v': hsv()[2];
			default: GdValue.NONE;
		}
	}

	override public function with(name:String, value:Dynamic):GdStruct
	{
		var n:Float = GdOps.toFloat(value);
		return switch (name)
		{
			case 'r': new GdColor(n, g, b, a);
			case 'g': new GdColor(r, n, b, a);
			case 'b': new GdColor(r, g, n, a);
			case 'a': new GdColor(r, g, b, n);
			case 'r8': new GdColor(n / 255, g, b, a);
			case 'g8': new GdColor(r, n / 255, b, a);
			case 'b8': new GdColor(r, g, n / 255, a);
			case 'a8': new GdColor(r, g, b, n / 255);
			case 'h': fromHsv(n, hsv()[1], hsv()[2], a);
			case 's': fromHsv(hsv()[0], n, hsv()[2], a);
			case 'v': fromHsv(hsv()[0], hsv()[1], n, a);
			default: null;
		}
	}

	/** [tono, saturación, brillo], de 0 a 1 */
	public function hsv():Array<Float>
	{
		var max:Float = Math.max(r, Math.max(g, b));
		var min:Float = Math.min(r, Math.min(g, b));
		var delta:Float = max - min;
		var h:Float = 0;
		if (delta != 0)
		{
			if (max == r)
				h = (g - b) / delta;
			else if (max == g)
				h = 2 + (b - r) / delta;
			else
				h = 4 + (r - g) / delta;
			h /= 6;
			if (h < 0)
				h += 1;
		}
		return [h, max == 0 ? 0 : delta / max, max];
	}

	public static function fromHsv(h:Float, s:Float, v:Float, a:Float = 1):GdColor
	{
		h = (h - Math.ffloor(h)) * 6;
		var i:Int = Std.int(h);
		var f:Float = h - i;
		var p:Float = v * (1 - s);
		var q:Float = v * (1 - s * f);
		var t:Float = v * (1 - s * (1 - f));
		return switch (i)
		{
			case 0: new GdColor(v, t, p, a);
			case 1: new GdColor(q, v, p, a);
			case 2: new GdColor(p, v, t, a);
			case 3: new GdColor(p, q, v, a);
			case 4: new GdColor(t, p, v, a);
			default: new GdColor(v, p, q, a);
		}
	}

	/** 'red', '#ff0000', 'ff0000', '#f00' o con la transparencia al final ('ff000080'). null si no es un color. */
	public static function parse(text:String):GdColor
	{
		var key:String = StringTools.replace(StringTools.replace(text, ' ', ''), '_', '').toLowerCase();
		var named:Null<Int> = GdColors.find(key);
		if (named != null)
			return fromInt(named);
		if (StringTools.startsWith(key, '#'))
			key = key.substr(1);
		if (!~/^[0-9a-f]+$/.match(key))
			return null;
		if (key.length == 3 || key.length == 4)
			key = [for (i in 0...key.length) key.charAt(i) + key.charAt(i)].join('');
		if (key.length != 6 && key.length != 8)
			return null;
		function part(i:Int):Float
			return Std.parseInt('0x' + key.substr(i * 2, 2)) / 255;
		return new GdColor(part(0), part(1), part(2), key.length == 8 ? part(3) : 1);
	}

	public function toHtml(alpha:Bool = true):String
	{
		var text:String = StringTools.hex(byte(r), 2) + StringTools.hex(byte(g), 2) + StringTools.hex(byte(b), 2);
		return (alpha ? text + StringTools.hex(byte(a), 2) : text).toLowerCase();
	}

	override public function toString():String
		return '(${GdOps.num(r)}, ${GdOps.num(g)}, ${GdOps.num(b)}, ${GdOps.num(a)})';
}

/** Dictionary: mantiene el orden, y las claves pueden ser de cualquier tipo. */
class GdDict extends GdValue
{
	public var keys(default, null):Array<Dynamic> = [];
	public var values(default, null):Array<Dynamic> = [];

	// dónde está cada clave; las que no son textos ni enteros se buscan una por una
	var texts:Map<String, Int> = new Map();
	var ints:Map<Int, Int> = new Map();

	public function new() {}

	public static function of(keys:Array<Dynamic>, values:Array<Dynamic>):GdDict
	{
		var dict:GdDict = new GdDict();
		for (i in 0...keys.length)
			dict.set(keys[i], values[i]);
		return dict;
	}

	/** De un objeto anónimo o un Map de Haxe. */
	public static function fromHaxe(obj:Dynamic):GdDict
	{
		var dict:GdDict = new GdDict();
		if (Std.isOfType(obj, haxe.Constraints.IMap))
		{
			var map:haxe.Constraints.IMap<Dynamic, Dynamic> = cast obj;
			for (key in map.keys())
				dict.set(key, map.get(key));
		}
		else if (obj != null)
			for (name in Reflect.fields(obj))
				dict.set(name, Reflect.field(obj, name));
		return dict;
	}

	public var size(get, never):Int;

	inline function get_size():Int
		return keys.length;

	public function indexOf(key:Dynamic):Int
	{
		if (Std.isOfType(key, String))
		{
			var at:Null<Int> = texts.get(key);
			return at != null ? at : -1;
		}
		if (GdOps.isInt(key))
		{
			var at:Null<Int> = ints.get(key);
			if (at != null)
				return at;
			return -1;
		}
		for (i in 0...keys.length)
			if (!Std.isOfType(keys[i], String) && GdOps.equal(keys[i], key))
				return i;
		return -1;
	}

	inline public function has(key:Dynamic):Bool
		return indexOf(key) >= 0;

	public function get(key:Dynamic, ?otherwise:Dynamic):Dynamic
	{
		var at:Int = indexOf(key);
		return at >= 0 ? values[at] : otherwise;
	}

	public function set(key:Dynamic, value:Dynamic):Void
	{
		var at:Int = indexOf(key);
		if (at >= 0)
		{
			values[at] = value;
			return;
		}
		note(key, keys.length);
		keys.push(key);
		values.push(value);
	}

	function note(key:Dynamic, at:Int):Void
	{
		if (Std.isOfType(key, String))
			texts.set(key, at);
		else if (GdOps.isInt(key))
			ints.set(key, at);
	}

	public function erase(key:Dynamic):Bool
	{
		var at:Int = indexOf(key);
		if (at < 0)
			return false;
		keys.splice(at, 1);
		values.splice(at, 1);
		reindex();
		return true;
	}

	/** Después de sacar o de mover claves. */
	public function reindex():Void
	{
		texts = new Map();
		ints = new Map();
		for (i in 0...keys.length)
			note(keys[i], i);
	}

	public function clear():Void
	{
		keys = [];
		values = [];
		reindex();
	}

	public function copy(deep:Bool = false):GdDict
	{
		var dict:GdDict = new GdDict();
		for (i in 0...keys.length)
			dict.set(keys[i], deep ? GdOps.duplicate(values[i], true) : values[i]);
		return dict;
	}

	/** Un objeto anónimo (`{x = 5}` para un FlxTween), con todo lo de adentro pasado también. */
	override public function toHaxe():Dynamic
		return GdOps.toHaxe(this);

	override public function truthy():Bool
		return keys.length > 0;

	override public function equals(other:Dynamic):Bool
	{
		if (!Std.isOfType(other, GdDict))
			return false;
		var dict:GdDict = cast other;
		if (dict == this)
			return true;
		if (dict.size != size)
			return false;
		if (!GdOps.dive(this)) // ya se están comparando más afuera
			return true;
		var same:Bool = true;
		try
		{
			for (i in 0...keys.length)
			{
				var at:Int = dict.indexOf(keys[i]);
				if (at < 0 || !GdOps.equal(values[i], dict.values[at]))
				{
					same = false;
					break;
				}
			}
		}
		catch (e:Dynamic)
		{
			GdOps.rise();
			throw e;
		}
		GdOps.rise();
		return same;
	}

	override public function typeName():String
		return 'Dictionary';

	override public function getField(name:String):Dynamic
	{
		var at:Int = indexOf(name);
		return at >= 0 ? values[at] : GdValue.NONE;
	}

	override public function setField(name:String, value:Dynamic):Bool
	{
		set(name, value);
		return true;
	}

	override public function toString():String
	{
		if (keys.length == 0)
			return '{ }';
		return GdOps.inside(this, function() return '{ ' + [for (i in 0...keys.length) GdOps.repr(keys[i]) + ': ' + GdOps.repr(values[i])].join(', ') + ' }',
			'{ ... }');
	}
}

typedef GdConnection =
{
	/** Un GdCallable o una función de Haxe */
	var fn:Dynamic;

	var once:Bool;
}

class GdSignal extends GdValue
{
	public var name(default, null):String;

	/** El objeto que la tiene (o null) */
	public var owner(default, null):Dynamic;

	public var connections(default, null):Array<GdConnection> = [];

	public function new(name:String, ?owner:Dynamic)
	{
		this.name = name;
		this.owner = owner;
	}

	public function connect(fn:Dynamic, once:Bool = false):Void
	{
		if (!GdOps.isCallable(fn))
			throw 'connect() necesita una función (hay ${GdOps.typeName(fn)})';
		if (!isConnected(fn))
			connections.push({fn: fn, once: once});
	}

	public function disconnect(fn:Dynamic):Bool
	{
		for (c in connections)
			if (GdOps.sameFunction(c.fn, fn))
			{
				connections = [for (other in connections) if (other != c) other];
				return true;
			}
		return false;
	}

	public function isConnected(fn:Dynamic):Bool
	{
		for (c in connections)
			if (GdOps.sameFunction(c.fn, fn))
				return true;
		return false;
	}

	public function emit(args:Array<Dynamic>):Void
	{
		if (connections.length == 0)
			return;
		var list:Array<GdConnection> = connections.copy();
		connections = [for (c in connections) if (!c.once) c];
		for (c in list)
			GdOps.callSafe(c.fn, args, 'la señal $name');
	}

	override public function typeName():String
		return 'Signal';

	override public function toString():String
		return 'Signal::$name';
}

/** Una función de un script de GDScript, con su objeto (y con las variables que guardó, si es una lambda). */
class GdCallable extends GdValue
{
	public var fn(default, null):GdFunc;
	public var self(default, null):GdInstance;
	public var interp(default, null):GdInterp;

	/** Los valores de afuera que usa una lambda */
	public var captured(default, null):Array<Dynamic>;

	/** Los de bind() */
	public var bound(default, null):Array<Dynamic>;

	/** Cuántos valores del final se ignoran: unbind() */
	public var unbound(default, null):Int = 0;

	/** Lo que hace, si no es una función del script (una de texto, de una lista...) */
	var custom:(args:Array<Dynamic>) -> Dynamic;

	var customName:String;

	/** El objeto del que es (`caja.queue_free`), para poder compararlas */
	var customOwner:Dynamic;

	var haxeFn:Dynamic = null;

	public function new(interp:GdInterp, fn:GdFunc, self:GdInstance, ?captured:Array<Dynamic>, ?bound:Array<Dynamic>)
	{
		this.interp = interp;
		this.fn = fn;
		this.self = self;
		this.captured = captured;
		this.bound = bound;
	}

	public static function native(name:String, custom:(args:Array<Dynamic>) -> Dynamic, ?owner:Dynamic):GdCallable
	{
		var callable:GdCallable = new GdCallable(null, null, null);
		callable.customName = name;
		callable.custom = custom;
		callable.customOwner = owner;
		return callable;
	}

	public function bind(extra:Array<Dynamic>):GdCallable
	{
		var other:GdCallable = copy();
		other.bound = extra.concat(bound != null ? bound : []);
		return other;
	}

	public function unbind(count:Int):GdCallable
	{
		var other:GdCallable = copy();
		other.unbound = unbound + count;
		return other;
	}

	function copy():GdCallable
	{
		var other:GdCallable = new GdCallable(interp, fn, self, captured, bound);
		other.custom = custom;
		other.customName = customName;
		other.customOwner = customOwner;
		other.unbound = unbound;
		return other;
	}

	public function call(args:Array<Dynamic>):Dynamic
	{
		if (unbound > 0)
			args = args.slice(0, args.length > unbound ? args.length - unbound : 0);
		if (bound != null && bound.length > 0)
			args = args.concat(bound);
		if (custom != null)
			return custom(args);
		if (interp.disposed)
			return null;
		return interp.callFunc(fn, self, args, captured, true);
	}

	/**
	 * La función de Haxe que recibe el juego (el onComplete de un FlxTween, una señal de Flixel...). Siempre es la
	 * misma, así se puede sacar después con remove().
	 */
	override public function toHaxe():Dynamic
	{
		if (haxeFn == null)
			haxeFn = Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic return GdOps.toHaxe(GdOps.callSafe(this, args, name())));
		return haxeFn;
	}

	public function name():String
		return customName != null ? customName : fn == null ? '' : fn.name != null ? fn.name : '<lambda>';

	public function argCount():Int
		return fn != null ? fn.paramNames.length : 0;

	override public function equals(other:Dynamic):Bool
	{
		if (other == this)
			return true;
		if (!Std.isOfType(other, GdCallable))
			return false;
		var callable:GdCallable = cast other;
		if (custom != null)
			return customOwner != null && callable.customOwner == customOwner && callable.customName == customName && GdOps.equal(callable.bound, bound);
		return fn != null && !fn.isLambda && callable.fn == fn && callable.self == self && GdOps.equal(callable.bound, bound);
	}

	override public function typeName():String
		return 'Callable';

	override public function toString():String
		return (self != null ? self.cls.name + '::' : '') + name();
}

/** Lo que devuelve una función que todavía está en un `await`. */
class GdCoroutine extends GdValue
{
	public var done(default, null):Bool = false;
	public var result(default, null):Dynamic = null;

	var waiting:Array<Dynamic->Void> = [];

	public function new() {}

	public function whenDone(resume:Dynamic->Void):Void
	{
		if (done)
			resume(result);
		else
			waiting.push(resume);
	}

	public function finish(value:Dynamic):Void
	{
		if (done)
			return;
		done = true;
		result = value;
		var list:Array<Dynamic->Void> = waiting;
		waiting = [];
		for (resume in list)
			resume(value);
	}

	override public function toHaxe():Dynamic
		return done ? GdOps.toHaxe(result) : null;

	override public function typeName():String
		return 'GDScriptFunctionState';
}
