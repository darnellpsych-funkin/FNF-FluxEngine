package flux.langs.gdscript;

import flux.langs.gdscript.GdClass;
import flux.langs.gdscript.GdMethods;
import flux.langs.gdscript.GdValues;

/** Un tipo de los que trae el lenguaje, como valor: `Vector2(1, 2)`, `Vector2.ZERO`, `Color.from_hsv(...)`, `String.num(5)`. */
class GdType extends GdValue
{
	public var name(default, null):String;

	var statics:Map<String, Dynamic> = null;

	public function new(name:String)
		this.name = name;

	/** El tipo con el que se guarda una variable `var x: name`. */
	public static function conversion(name:String):GdConv
	{
		return switch (name)
		{
			case 'int': CInt;
			case 'float': CFloat;
			case 'bool': CBool;
			case 'String' | 'StringName' | 'NodePath': CString;
			default: COther;
		}
	}

	/** Lo que tiene una variable con ese tipo si no se le pone nada. */
	public static function initial(name:String):Dynamic
	{
		return switch (name)
		{
			case 'int': 0;
			case 'float': 0.0;
			case 'bool': false;
			case 'String' | 'StringName' | 'NodePath': '';
			case 'Vector2': new GdVector2(0, 0);
			case 'Vector2i': new GdVector2(0, 0, true);
			case 'Vector3': new GdVector3(0, 0, 0);
			case 'Vector3i': new GdVector3(0, 0, 0, true);
			case 'Rect2' | 'Rect2i': new GdRect2(new GdVector2(0, 0), new GdVector2(0, 0));
			case 'Color': new GdColor(0, 0, 0, 1);
			case 'Dictionary': new GdDict();
			default: isList(name) ? ([] : Array<Dynamic>) : null;
		}
	}

	/** Si el valor inicial es una lista o un diccionario (hay que crear uno nuevo cada vez). */
	public static function isFresh(name:String):Bool
		return name == 'Dictionary' || isList(name);

	static function isList(name:String):Bool
		return name == 'Array' || ((StringTools.startsWith(name, 'Packed') || StringTools.startsWith(name, 'Pool')) && StringTools.endsWith(name, 'Array'));

	public static function is(name:String, v:Dynamic):Bool
	{
		return switch (name)
		{
			case 'int': GdOps.isInt(v);
			case 'float': GdOps.isFloat(v);
			case 'bool': Std.isOfType(v, Bool);
			case 'String' | 'StringName' | 'NodePath': GdOps.isString(v);
			case 'Vector2': Std.isOfType(v, GdVector2) && !(cast v : GdVector2).whole;
			case 'Vector2i': Std.isOfType(v, GdVector2) && (cast v : GdVector2).whole;
			case 'Vector3': Std.isOfType(v, GdVector3) && !(cast v : GdVector3).whole;
			case 'Vector3i': Std.isOfType(v, GdVector3) && (cast v : GdVector3).whole;
			case 'Rect2' | 'Rect2i': Std.isOfType(v, GdRect2);
			case 'Color': Std.isOfType(v, GdColor);
			case 'Dictionary': Std.isOfType(v, GdDict);
			case 'Callable': GdOps.isCallable(v);
			case 'Signal': Std.isOfType(v, GdSignal);
			case 'Variant': true;
			default: isList(name) && GdOps.isArray(v);
		}
	}

	static function f(args:Array<Dynamic>, i:Int, otherwise:Float = 0):Float
		return i < args.length ? GdOps.toFloat(args[i]) : otherwise;

	static function vec(v:Dynamic):GdVector2
	{
		if (Std.isOfType(v, GdVector2))
			return cast v;
		throw 'Acá va un Vector2 (hay ${GdOps.typeName(v)})';
	}

	/** Color(...) */
	public static function color(args:Array<Dynamic>):GdColor
	{
		if (args.length == 0)
			return new GdColor(0, 0, 0, 1);
		var first:Dynamic = args[0];
		if (args.length <= 2)
		{
			var made:GdColor = null;
			if (Std.isOfType(first, GdColor))
				made = cast first;
			else if (GdOps.isString(first))
				made = GdColor.parse(first);
			else if (GdOps.isNumber(first)) // un FlxColor
				made = GdColor.fromInt(GdOps.toInt(first));
			if (made == null)
				throw 'No se entiende el color ${GdOps.repr(first)}';
			return args.length == 2 ? cast made.with('a', args[1]) : made;
		}
		return new GdColor(f(args, 0), f(args, 1), f(args, 2), f(args, 3, 1));
	}

	/** Tipo(...) */
	public function create(interp:GdInterp, args:Array<Dynamic>):Dynamic
	{
		switch (name)
		{
			case 'int':
				return args.length == 0 ? 0 : GdOps.isFloat(args[0]) ? GdOps.whole(args[0]) : GdOps.isString(args[0]) ? GdText.call(args[0], 'to_int',
					[]) : GdOps.toInt(args[0]);
			case 'float':
				return args.length == 0 ? 0.0 : GdOps.toFloat(args[0]);
			case 'bool':
				return args.length > 0 && GdOps.truthy(args[0]);
			case 'String' | 'StringName' | 'NodePath':
				return args.length == 0 ? '' : GdOps.str(args[0]);
			case 'Vector2' | 'Vector2i':
				var whole:Bool = name == 'Vector2i';
				if (args.length == 1)
					return new GdVector2(vec(args[0]).x, vec(args[0]).y, whole);
				if (args.length == 0)
					return new GdVector2(0, 0, whole);
				return new GdVector2(f(args, 0), f(args, 1), whole);
			case 'Vector3' | 'Vector3i':
				var whole:Bool = name == 'Vector3i';
				if (args.length == 1 && Std.isOfType(args[0], GdVector3))
				{
					var v:GdVector3 = cast args[0];
					return new GdVector3(v.x, v.y, v.z, whole);
				}
				return new GdVector3(f(args, 0), f(args, 1), f(args, 2), whole);
			case 'Rect2' | 'Rect2i':
				if (args.length == 0)
					return new GdRect2(new GdVector2(0, 0), new GdVector2(0, 0));
				if (args.length == 2)
					return new GdRect2(vec(args[0]), vec(args[1]));
				return new GdRect2(new GdVector2(f(args, 0), f(args, 1)), new GdVector2(f(args, 2), f(args, 3)));
			case 'Color':
				return color(args);
			case 'Dictionary':
				if (args.length == 0)
					return new GdDict();
				return Std.isOfType(args[0], GdDict) ? args[0] : GdDict.fromHaxe(args[0]);
			case 'Callable':
				if (args.length == 2)
					return interp.methodCallable(args[0], GdOps.str(args[1]));
				return args.length == 1 ? args[0] : GdCallable.native('null', function(_) return null);
			case 'Signal':
				if (args.length == 2)
				{
					var signal:GdSignal = GdNodes.findSignal(interp, args[0], GdOps.str(args[1]));
					if (signal == null)
						throw 'No existe la señal "${args[1]}" en ${GdOps.typeName(args[0])}';
					return signal;
				}
				return args.length == 1 ? args[0] : new GdSignal('');
			default: // las listas
				var out:Array<Dynamic> = [];
				if (args.length > 0)
				{
					if (GdOps.isArray(args[0]))
						out = (args[0] : Array<Dynamic>).copy();
					else
					{
						out = GdHost.items(args[0]);
						if (out == null)
							throw '$name() necesita una lista (hay ${GdOps.typeName(args[0])})';
					}
				}
				return out;
		}
	}

	override public function getField(name:String):Dynamic
	{
		if (statics == null)
			statics = makeStatics();
		if (statics.exists(name))
			return statics.get(name);
		if (this.name == 'Color')
		{
			var named:Null<Int> = GdColors.NAMES.get(name.toUpperCase()); // (en Godot 3 iban en minúscula)
			if (named != null)
				return GdColor.fromInt(named | 0xFF000000);
		}
		return GdValue.NONE;
	}

	function makeStatics():Map<String, Dynamic>
	{
		var map:Map<String, Dynamic> = new Map();
		switch (name)
		{
			case 'Vector2' | 'Vector2i':
				var whole:Bool = name == 'Vector2i';
				for (key => v in ['ZERO' => [0, 0], 'ONE' => [1, 1], 'LEFT' => [-1, 0], 'RIGHT' => [1, 0], 'UP' => [0, -1], 'DOWN' => [0, 1]])
					map.set(key, new GdVector2(v[0], v[1], whole));
				map.set('INF', new GdVector2(Math.POSITIVE_INFINITY, Math.POSITIVE_INFINITY));
				map.set('AXIS_X', 0);
				map.set('AXIS_Y', 1);
			case 'Vector3' | 'Vector3i':
				for (key => v in [
					'ZERO' => [0, 0, 0], 'ONE' => [1, 1, 1], 'LEFT' => [-1, 0, 0], 'RIGHT' => [1, 0, 0], 'UP' => [0, 1, 0], 'DOWN' => [0, -1, 0],
					'FORWARD' => [0, 0, -1], 'BACK' => [0, 0, 1]
				])
					map.set(key, new GdVector3(v[0], v[1], v[2], name == 'Vector3i'));
			case 'Color':
				map.set('TRANSPARENT', new GdColor(1, 1, 1, 0));
			default:
		}
		return map;
	}

	/** Color.html(...), String.num(...) */
	override public function callMethod(interp:GdInterp, method:String, args:Array<Dynamic>):Dynamic
	{
		switch ('$name.$method')
		{
			case 'Color.from_hsv':
				return GdColor.fromHsv(f(args, 0), f(args, 1), f(args, 2), f(args, 3, 1));
			case 'Color.html' | 'Color.from_string':
				var made:GdColor = GdColor.parse(GdOps.str(args[0]));
				if (made == null && args.length > 1)
					return args[1];
				if (made == null)
					throw 'No se entiende el color "${args[0]}"';
				return made;
			case 'Color.html_is_valid':
				return GdText.call(GdOps.str(args[0]), 'is_valid_html_color', []);
			case 'Color.hex': // 0xRRGGBBAA
				var n:Int = GdOps.toInt(args[0]);
				return new GdColor(((n >>> 24) & 0xFF) / 255, ((n >> 16) & 0xFF) / 255, ((n >> 8) & 0xFF) / 255, (n & 0xFF) / 255);
			case 'Color.color8' | 'Color.from_rgba8':
				return new GdColor(f(args, 0) / 255, f(args, 1) / 255, f(args, 2) / 255, f(args, 3, 255) / 255);
			case 'Vector2.from_angle':
				return new GdVector2(Math.cos(f(args, 0)), Math.sin(f(args, 0)));
			case 'String.num':
				var decimals:Int = args.length > 1 ? GdOps.toInt(args[1]) : -1;
				return decimals < 0 ? GdOps.num(f(args, 0)) : GdOps.fixed(f(args, 0), decimals, true);
			case 'String.num_int64' | 'String.num_uint64':
				var base:Int = args.length > 1 ? GdOps.toInt(args[1]) : 10;
				var n:Float = f(args, 0);
				if (base == 10)
					return GdOps.num(GdOps.truncate(n));
				var digits:String = '0123456789abcdefghijklmnopqrstuvwxyz';
				var text:String = '';
				var rest:Float = GdOps.truncate(Math.abs(n));
				do
				{
					text = digits.charAt(Std.int(rest % base)) + text;
					rest = Math.ffloor(rest / base);
				}
				while (rest > 0);
				return n < 0 ? '-$text' : text;
			case 'String.chr':
				return String.fromCharCode(GdOps.toInt(args[0]));
			case 'Callable.create':
				return interp.methodCallable(args[0], GdOps.str(args[1]));
			default:
				return method == 'new' ? create(interp, args) : GdValue.NONE;
		}
	}

	override public function typeName():String
		return 'GDScriptNativeClass';

	override public function toString():String
		return name;
}

/** Las funciones de Vector2, Color, Rect2... y de las señales y las funciones. */
class GdValueLib
{
	static inline function n(v:Dynamic):Float
		return GdOps.toFloat(v);

	static function v2(v:Dynamic):GdVector2
	{
		if (Std.isOfType(v, GdVector2))
			return cast v;
		throw 'Acá va un Vector2 (hay ${GdOps.typeName(v)})';
	}

	static function map(v:GdStruct, op:Float->Float):GdStruct
		return v.fromNumbers([for (x in v.numbers()) op(x)]);

	static function sign(x:Float):Float
		return x > 0 ? 1 : x < 0 ? -1 : 0;

	public static function vector2(interp:GdInterp, v:GdVector2, name:String, args:Array<Dynamic>):Dynamic
	{
		switch (name)
		{
			case 'length':
				return v.length();
			case 'length_squared':
				return v.x * v.x + v.y * v.y;
			case 'normalized':
				return v.normalized();
			case 'is_normalized':
				return Math.abs(v.length() - 1) < 0.001;
			case 'angle':
				return v.angle();
			case 'angle_to':
				var to:GdVector2 = v2(args[0]);
				return Math.atan2(v.x * to.y - v.y * to.x, v.x * to.x + v.y * to.y);
			case 'angle_to_point':
				var to:GdVector2 = v2(args[0]);
				return Math.atan2(to.y - v.y, to.x - v.x);
			case 'rotated':
				return v.rotated(n(args[0]));
			case 'distance_to':
				var to:GdVector2 = v2(args[0]);
				return Math.sqrt((to.x - v.x) * (to.x - v.x) + (to.y - v.y) * (to.y - v.y));
			case 'distance_squared_to':
				var to:GdVector2 = v2(args[0]);
				return (to.x - v.x) * (to.x - v.x) + (to.y - v.y) * (to.y - v.y);
			case 'direction_to':
				var to:GdVector2 = v2(args[0]);
				return new GdVector2(to.x - v.x, to.y - v.y).normalized();
			case 'dot':
				return v.x * v2(args[0]).x + v.y * v2(args[0]).y;
			case 'cross':
				return v.x * v2(args[0]).y - v.y * v2(args[0]).x;
			case 'lerp' | 'linear_interpolate':
				return v.lerpTo(v2(args[0]), n(args[1]));
			case 'slerp':
				var to:GdVector2 = v2(args[0]);
				var size:Float = v.length() + (to.length() - v.length()) * n(args[1]);
				var angle:Float = GdOps.toFloat(GdLib.functions.get('lerp_angle').run(interp, [v.angle(), to.angle(), args[1]]));
				return new GdVector2(Math.cos(angle) * size, Math.sin(angle) * size);
			case 'move_toward':
				var to:GdVector2 = v2(args[0]);
				var dx:Float = to.x - v.x;
				var dy:Float = to.y - v.y;
				var size:Float = Math.sqrt(dx * dx + dy * dy);
				return size <= n(args[1]) || size < 0.00001 ? to : new GdVector2(v.x + dx / size * n(args[1]), v.y + dy / size * n(args[1]));
			case 'limit_length' | 'clamped':
				var max:Float = args.length > 0 ? n(args[0]) : 1;
				var size:Float = v.length();
				return size > max && size > 0 ? new GdVector2(v.x / size * max, v.y / size * max) : v;
			case 'clamp' | 'clampf' | 'clampi':
				var min:GdVector2 = Std.isOfType(args[0], GdVector2) ? cast args[0] : new GdVector2(n(args[0]), n(args[0]));
				var max:GdVector2 = Std.isOfType(args[1], GdVector2) ? cast args[1] : new GdVector2(n(args[1]), n(args[1]));
				return new GdVector2(Math.min(Math.max(v.x, min.x), max.x), Math.min(Math.max(v.y, min.y), max.y), v.whole);
			case 'min':
				return new GdVector2(Math.min(v.x, v2(args[0]).x), Math.min(v.y, v2(args[0]).y), v.whole);
			case 'max':
				return new GdVector2(Math.max(v.x, v2(args[0]).x), Math.max(v.y, v2(args[0]).y), v.whole);
			case 'abs':
				return map(v, Math.abs);
			case 'sign':
				return map(v, sign);
			case 'floor':
				return map(v, Math.ffloor);
			case 'ceil':
				return map(v, Math.fceil);
			case 'round' | 'snapped' | 'snappedf' | 'posmod':
				return GdLib.functions.exists(name) && name != 'posmod' ? GdLib.functions.get(name == 'snappedf' ? 'snapped' : name)
					.run(interp, ([v] : Array<Dynamic>).concat(args)) : map(v, function(x) {
						var r:Float = x % n(args[0]);
						return r < 0 ? r + n(args[0]) : r;
					});
			case 'aspect':
				return v.x / v.y;
			case 'orthogonal':
				return new GdVector2(v.y, -v.x);
			case 'reflect':
				var normal:GdVector2 = v2(args[0]);
				var d:Float = 2 * (v.x * normal.x + v.y * normal.y);
				return new GdVector2(normal.x * d - v.x, normal.y * d - v.y);
			case 'bounce':
				var normal:GdVector2 = v2(args[0]);
				var d:Float = 2 * (v.x * normal.x + v.y * normal.y);
				return new GdVector2(v.x - normal.x * d, v.y - normal.y * d);
			case 'slide':
				var normal:GdVector2 = v2(args[0]);
				var d:Float = v.x * normal.x + v.y * normal.y;
				return new GdVector2(v.x - normal.x * d, v.y - normal.y * d);
			case 'project':
				var to:GdVector2 = v2(args[0]);
				var d:Float = (v.x * to.x + v.y * to.y) / (to.x * to.x + to.y * to.y);
				return new GdVector2(to.x * d, to.y * d);
			case 'is_equal_approx':
				return Math.abs(v.x - v2(args[0]).x) < 0.00001 && Math.abs(v.y - v2(args[0]).y) < 0.00001;
			case 'is_zero_approx':
				return Math.abs(v.x) < 0.00001 && Math.abs(v.y) < 0.00001;
			case 'max_axis_index' | 'max_axis':
				return v.x < v.y ? 1 : 0;
			case 'min_axis_index' | 'min_axis':
				return v.x < v.y ? 0 : 1;
			default:
				// las de un FlxPoint: camera.scroll.set(0, 0) cambia el de la cámara
				if (v.source == null)
					return GdValue.NONE;
				var fn:Dynamic = Reflect.getProperty(v.source, name);
				if (!Reflect.isFunction(fn))
					return GdValue.NONE;
				return GdHost.fromHaxe(Reflect.callMethod(v.source, fn, GdOps.argsToHaxe(args)));
		}
	}

	public static function vector3(interp:GdInterp, v:GdVector3, name:String, args:Array<Dynamic>):Dynamic
	{
		var to:GdVector3 = args.length > 0 && Std.isOfType(args[0], GdVector3) ? cast args[0] : null;
		return switch (name)
		{
			case 'length': v.length();
			case 'length_squared': v.x * v.x + v.y * v.y + v.z * v.z;
			case 'normalized': v.length() == 0 ? v : v.scaleBy('/', v.length());
			case 'distance_to' if (to != null): (cast v.combine('-', to) : GdVector3).length();
			case 'direction_to' if (to != null): vector3(interp, cast to.combine('-', v), 'normalized', []);
			case 'dot' if (to != null): v.x * to.x + v.y * to.y + v.z * to.z;
			case 'cross' if (to != null): new GdVector3(v.y * to.z - v.z * to.y, v.z * to.x - v.x * to.z, v.x * to.y - v.y * to.x);
			case 'lerp' if (to != null): v.lerpTo(to, n(args[1]));
			case 'abs': map(v, Math.abs);
			case 'sign': map(v, sign);
			case 'floor': map(v, Math.ffloor);
			case 'ceil': map(v, Math.fceil);
			default: GdValue.NONE;
		}
	}

	public static function color(c:GdColor, name:String, args:Array<Dynamic>):Dynamic
	{
		switch (name)
		{
			case 'lightened':
				var by:Float = n(args[0]);
				return new GdColor(c.r + (1 - c.r) * by, c.g + (1 - c.g) * by, c.b + (1 - c.b) * by, c.a);
			case 'darkened':
				var by:Float = n(args[0]);
				return new GdColor(c.r * (1 - by), c.g * (1 - by), c.b * (1 - by), c.a);
			case 'inverted':
				return new GdColor(1 - c.r, 1 - c.g, 1 - c.b, c.a);
			case 'lerp' | 'linear_interpolate':
				return c.lerpTo(cast args[0], n(args[1]));
			case 'blend':
				var over:GdColor = cast args[0];
				var rest:Float = 1 - over.a;
				var alpha:Float = c.a * rest + over.a;
				if (alpha == 0)
					return new GdColor(0, 0, 0, 0);
				return new GdColor((c.r * c.a * rest + over.r * over.a) / alpha, (c.g * c.a * rest + over.g * over.a) / alpha,
					(c.b * c.a * rest + over.b * over.a) / alpha, alpha);
			case 'to_html':
				return c.toHtml(args.length == 0 || GdOps.truthy(args[0]));
			case 'to_argb32':
				return c.toInt();
			case 'to_rgba32':
				var argb:Int = c.toInt();
				return (argb << 8) | (argb >>> 24);
			case 'get_luminance':
				return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b;
			case 'is_equal_approx':
				var a:Array<Float> = c.numbers();
				var b:Array<Float> = (cast args[0] : GdColor).numbers();
				for (i in 0...4)
					if (Math.abs(a[i] - b[i]) >= 0.00001)
						return false;
				return true;
			case 'clamp':
				return map(c, function(x) return x < 0 ? 0 : x > 1 ? 1 : x);
			default:
				return GdValue.NONE;
		}
	}

	public static function rect(r:GdRect2, name:String, args:Array<Dynamic>):Dynamic
	{
		var x:Float = r.position.x;
		var y:Float = r.position.y;
		var end:GdVector2 = r.end();
		var other:GdRect2 = args.length > 0 && Std.isOfType(args[0], GdRect2) ? cast args[0] : null;
		function make(x1:Float, y1:Float, x2:Float, y2:Float):GdRect2
			return new GdRect2(new GdVector2(x1, y1), new GdVector2(x2 - x1, y2 - y1));
		switch (name)
		{
			case 'has_point':
				var p:GdVector2 = v2(args[0]);
				return p.x >= x && p.y >= y && p.x < end.x && p.y < end.y;
			case 'intersects' if (other != null):
				return x < other.end().x && end.x > other.position.x && y < other.end().y && end.y > other.position.y;
			case 'encloses' if (other != null):
				return other.position.x >= x && other.position.y >= y && other.end().x <= end.x && other.end().y <= end.y;
			case 'intersection' | 'clip' if (other != null):
				if (!rect(r, 'intersects', args))
					return make(0, 0, 0, 0);
				return make(Math.max(x, other.position.x), Math.max(y, other.position.y), Math.min(end.x, other.end().x), Math.min(end.y, other.end().y));
			case 'merge' if (other != null):
				return make(Math.min(x, other.position.x), Math.min(y, other.position.y), Math.max(end.x, other.end().x), Math.max(end.y, other.end().y));
			case 'expand':
				var p:GdVector2 = v2(args[0]);
				return make(Math.min(x, p.x), Math.min(y, p.y), Math.max(end.x, p.x), Math.max(end.y, p.y));
			case 'grow':
				var by:Float = n(args[0]);
				return make(x - by, y - by, end.x + by, end.y + by);
			case 'get_area':
				return r.size.x * r.size.y;
			case 'has_area':
				return r.size.x > 0 && r.size.y > 0;
			case 'get_center':
				return new GdVector2(x + r.size.x / 2, y + r.size.y / 2);
			case 'abs':
				return make(Math.min(x, end.x), Math.min(y, end.y), Math.max(x, end.x), Math.max(y, end.y));
			default:
				return GdValue.NONE;
		}
	}

	public static function signal(s:GdSignal, name:String, args:Array<Dynamic>):Dynamic
	{
		switch (name)
		{
			case 'connect':
				s.connect(args[0], args.length > 1 && (GdOps.toInt(args[1]) & 4) != 0);
				return 0;
			case 'disconnect':
				s.disconnect(args[0]);
				return null;
			case 'emit':
				s.emit(args);
				return null;
			case 'is_connected':
				return s.isConnected(args[0]);
			case 'has_connections':
				return s.connections.length > 0;
			case 'get_connections':
				return [for (c in s.connections) GdDict.of(['signal', 'callable', 'flags'], [s, c.fn, c.once ? 4 : 0])];
			case 'get_name':
				return s.name;
			case 'get_object':
				return s.owner;
			case 'is_null':
				return false;
			default:
				return GdValue.NONE;
		}
	}

	/** Las de una función de GDScript o de Haxe. */
	public static function callable(interp:GdInterp, fn:Dynamic, name:String, args:Array<Dynamic>):Dynamic
	{
		var own:GdCallable = Std.isOfType(fn, GdCallable) ? cast fn : null;
		switch (name)
		{
			case 'call' | 'call_func': // (call_func: Godot 3)
				return GdOps.call(fn, args);
			case 'callv':
				return GdOps.call(fn, args[0]);
			case 'call_deferred':
				interp.tree.defer(function() GdOps.call(fn, args));
				return null;
			case 'bind' | 'bindv':
				if (own == null)
					own = GdCallable.native('función', function(list) return GdOps.call(fn, list));
				return own.bind(name == 'bindv' ? args[0] : args);
			case 'unbind':
				if (own == null)
					own = GdCallable.native('función', function(list) return GdOps.call(fn, list));
				return own.unbind(GdOps.toInt(args[0]));
			case 'is_valid':
				return own == null || own.self == null || !own.self.freed;
			case 'is_null':
				return false;
			case 'is_custom':
				return own == null || own.fn == null || own.fn.isLambda;
			case 'get_method':
				return own != null ? own.name() : '';
			case 'get_object':
				return own != null ? own.self : null;
			case 'get_bound_arguments':
				return own != null && own.bound != null ? own.bound.copy() : [];
			case 'get_bound_arguments_count':
				return own != null && own.bound != null ? own.bound.length : 0;
			case 'get_argument_count':
				return own != null ? own.argCount() : 0;
			default:
				return GdValue.NONE;
		}
	}
}
