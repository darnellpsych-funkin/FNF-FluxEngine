package flux.langs.gdscript;

import flux.langs.gdscript.GdClass;
import flux.langs.gdscript.GdMethods;
import flux.langs.gdscript.GdNodes;
import flux.langs.gdscript.GdTree;
import flux.langs.gdscript.GdType;
import flux.langs.gdscript.GdValues;

/** Una función de las que están siempre: print, lerp, range... */
class GdBuiltin
{
	public var name:String;
	public var min:Int;

	/** -1: las que quiera */
	public var max:Int;

	public var run:(interp:GdInterp, args:Array<Dynamic>) -> Dynamic;

	/** Lo que devuelve, si siempre es lo mismo */
	public var type:GdConv;

	/** Devuelve lo mismo que recibe: abs(int) es un int y abs(float) un float */
	public var sameType:Bool = false;

	public function new(name:String, min:Int, max:Int, type:GdConv, run:(interp:GdInterp, args:Array<Dynamic>) -> Dynamic)
	{
		this.name = name;
		this.min = min;
		this.max = max;
		this.type = type;
		this.run = run;
	}

	public function check(count:Int):Void
	{
		if (count < min)
			throw '$name() necesita ${max == min ? '' : 'por lo menos '}$min ${min == 1 ? 'valor' : 'valores'} (hay $count)';
		if (max >= 0 && count > max)
			throw '$name() recibe ${max == 0 ? 'nada' : max == 1 ? 'un valor' : '$max valores'} (hay $count)';
	}
}

/** Los números al azar, con seed() como en Godot (la lista de números no es la misma que la de Godot). */
class GdRandom
{
	public static var global:GdRandom = new GdRandom();

	public var seed(default, set):Int = 0;

	var state:Int = 1;

	public function new()
		randomize();

	public function randomize():Void
		seed = Std.int(Math.random() * 2147483647) + 1;

	function set_seed(value:Int):Int
	{
		state = value ^ 0x5DEECE6D;
		if (state == 0)
			state = 1;
		for (_ in 0...4)
			next();
		return seed = value;
	}

	/** xorshift de 32 bits */
	public function next():Int
	{
		state ^= state << 13;
		state ^= state >>> 17;
		state ^= state << 5;
		return state;
	}

	/** De 0 a 1 */
	public function float():Float
		return (next() & 0x7FFFFFF) / 134217727.0;

	public function range(from:Float, to:Float):Float
		return from + (to - from) * float();

	public function int(from:Float, to:Float):Dynamic
	{
		if (from > to)
		{
			var other:Float = from;
			from = to;
			to = other;
		}
		return GdOps.whole(from + Math.ffloor((next() & 0x7FFFFFFF) / 2147483648.0 * (to - from + 1)));
	}

	/** Campana (randfn) */
	public function normal(mean:Float, deviation:Float):Float
	{
		var u:Float = float();
		if (u < 1e-9)
			u = 1e-9;
		return mean + deviation * Math.cos(2 * Math.PI * float()) * Math.sqrt(-2 * Math.log(u));
	}
}

class GdLib
{
	public static final PI:Float = Math.PI;
	public static final TAU:Float = Math.PI * 2;

	static inline var EPSILON:Float = 0.00001;

	public static final functions:Map<String, GdBuiltin> = new Map();

	/** PI, KEY_SPACE, TYPE_INT, HORIZONTAL_ALIGNMENT_CENTER... */
	public static final constants:Map<String, Dynamic> = new Map();

	/** int, String, Vector2, Color... */
	public static final types:Map<String, GdType> = new Map();

	/** Las clases que no son del juego: Timer, Tween, JSON, Input... */
	public static final classes:Map<String, GdNodeClass> = new Map();

	static var installed:Bool = false;

	static function def(names:String, min:Int, max:Int, type:GdConv, run:(args:Array<Dynamic>) -> Dynamic, sameType:Bool = false):Void
	{
		for (name in names.split(' '))
		{
			var fn:GdBuiltin = new GdBuiltin(name, min, max, type, function(_, args) return run(args));
			fn.sameType = sameType;
			functions.set(name, fn);
		}
	}

	static function defInterp(name:String, min:Int, max:Int, type:GdConv, run:(interp:GdInterp, args:Array<Dynamic>) -> Dynamic):Void
		functions.set(name, new GdBuiltin(name, min, max, type, run));

	static inline function f(v:Dynamic):Float
		return GdOps.isNumber(v) ? (v : Float) : GdOps.toFloat(v);

	static inline function i(v:Dynamic):Int
		return GdOps.toInt(v);

	/** Una cuenta de un número que también vale para cada número de un Vector2 o un Color. */
	static function math(names:String, op:Float->Float, keepInt:Bool = false):Void
		def(names, 1, 1, keepInt ? CNone : CFloat, function(a):Dynamic {
			var v:Dynamic = a[0];
			if (Std.isOfType(v, GdStruct))
				return (cast v : GdStruct).fromNumbers([for (n in (cast v : GdStruct).numbers()) op(n)]);
			if (keepInt && GdOps.isInt(v))
				return GdOps.whole(op(v));
			return op(f(v));
		}, keepInt);

	static function posmod(a:Float, b:Float):Float
	{
		var r:Float = a % b;
		return r != 0 && (r < 0) != (b < 0) ? r + b : r;
	}

	static function round(v:Float):Float // (Math.round(-0.5) es 0, en Godot es -1)
		return v < 0 ? -Math.ffloor(-v + 0.5) : Math.ffloor(v + 0.5);

	static function snapped(v:Float, step:Float):Float
		return step != 0 ? Math.ffloor(v / step + 0.5) * step : v;

	static function wrap(v:Float, min:Float, max:Float):Float
	{
		var size:Float = max - min;
		return size == 0 ? min : min + posmod(v - min, size);
	}

	public static function lerp(a:Dynamic, b:Dynamic, weight:Float):Dynamic
	{
		if (GdOps.isNumber(a) && GdOps.isNumber(b))
			return (a : Float) + ((b : Float) - (a : Float)) * weight;
		if (Std.isOfType(a, GdStruct) && Std.isOfType(b, GdStruct))
			return (cast a : GdStruct).lerpTo(cast b, weight);
		throw 'lerp() necesita dos números, dos Vector2 o dos Color (hay ${GdOps.typeName(a)} y ${GdOps.typeName(b)})';
	}

	static function angleDifference(from:Float, to:Float):Float
	{
		var diff:Float = (to - from) % TAU;
		return (2 * diff) % TAU - diff;
	}

	static function moveToward(from:Float, to:Float, delta:Float):Float
		return Math.abs(to - from) <= delta ? to : from + (to > from ? delta : -delta);

	static function nearly(a:Float, b:Float):Bool
	{
		if (a == b)
			return true;
		var tolerance:Float = EPSILON * Math.abs(a);
		return Math.abs(a - b) < (tolerance < EPSILON ? EPSILON : tolerance);
	}

	/** El mayor (o el menor) de varios valores. */
	static function best(args:Array<Dynamic>, sign:Int):Dynamic
	{
		var found:Dynamic = args[0];
		for (at in 1...args.length)
			if (GdOps.compare(args[at], found) * sign > 0)
				found = args[at];
		return found;
	}

	static function clamp(v:Dynamic, min:Dynamic, max:Dynamic):Dynamic
	{
		if (Std.isOfType(v, GdStruct) && Std.isOfType(min, GdStruct) && Std.isOfType(max, GdStruct))
		{
			var a:Array<Float> = (cast min : GdStruct).numbers();
			var b:Array<Float> = (cast max : GdStruct).numbers();
			var n:Array<Float> = (cast v : GdStruct).numbers();
			return (cast v : GdStruct).fromNumbers([for (at in 0...n.length) n[at] < a[at] ? a[at] : n[at] > b[at] ? b[at] : n[at]]);
		}
		return GdOps.less(v, min) ? min : GdOps.less(max, v) ? max : v;
	}

	/** La curva de ease(x, curva) de Godot. */
	static function easeCurve(x:Float, curve:Float):Float
	{
		x = x < 0 ? 0 : x > 1 ? 1 : x;
		if (curve > 0)
			return curve < 1 ? 1 - Math.pow(1 - x, 1 / curve) : Math.pow(x, curve);
		if (curve < 0)
			return x < 0.5 ? Math.pow(x * 2, -curve) * 0.5 : (1 - Math.pow(1 - (x - 0.5) * 2, -curve)) * 0.5 + 0.5;
		return 0;
	}

	public static function text(args:Array<Dynamic>, separator:String = ''):String
		return [for (arg in args) GdOps.str(arg)].join(separator);

	/** "nivel_*" */
	public static function globMatch(text:String, pattern:String, ignoreCase:Bool = false):Bool
	{
		if (ignoreCase)
		{
			text = text.toLowerCase();
			pattern = pattern.toLowerCase();
		}
		if (pattern.indexOf('*') < 0 && pattern.indexOf('?') < 0)
			return text == pattern;
		function match(t:Int, p:Int):Bool
		{
			while (p < pattern.length)
			{
				var c:String = pattern.charAt(p);
				if (c == '*')
				{
					for (at in t...text.length + 1)
						if (match(at, p + 1))
							return true;
					return false;
				}
				if (t >= text.length || (c != '?' && c != text.charAt(t)))
					return false;
				t++;
				p++;
			}
			return t == text.length;
		}
		return match(0, 0);
	}

	public static function hash(v:Dynamic):Int
	{
		var text:String = GdOps.repr(v);
		var h:Int = 5381;
		for (at in 0...text.length)
			h = ((h << 5) + h) + StringTools.fastCodeAt(text, at);
		return h & 0x7FFFFFFF;
	}

	/** La lista de range(). */
	public static function range(args:Array<Dynamic>):Array<Dynamic>
	{
		var iter:GdIter = rangeIter(args);
		GdOps.checkSize(iter.count(), 'La lista de range()');
		var list:Array<Dynamic> = [];
		while (iter.next())
			list.push(iter.value);
		return list;
	}

	public static function rangeIter(args:Array<Dynamic>):GdIter
	{
		functions.get('range').check(args.length);
		return switch (args.length)
		{
			case 1: GdIter.range(0, i(args[0]), 1);
			case 2: GdIter.range(i(args[0]), i(args[1]), 1);
			default: GdIter.range(i(args[0]), i(args[1]), i(args[2]));
		}
	}

	/** Lo llama cada intérprete al crearse; se hace una sola vez. */
	public static function install():Void
	{
		if (installed)
			return;
		installed = true;
		// ---------- cuentas ----------
		math('abs', Math.abs, true);
		math('absf', Math.abs);
		math('sign', function(v) return v > 0 ? 1 : v < 0 ? -1 : 0, true);
		math('signf', function(v) return v > 0 ? 1 : v < 0 ? -1 : 0);
		math('floor', Math.ffloor, true);
		math('floorf', Math.ffloor);
		math('ceil', Math.fceil, true);
		math('ceilf', Math.fceil);
		math('round', round, true);
		math('roundf', round);
		math('sqrt', Math.sqrt);
		math('sin', Math.sin);
		math('cos', Math.cos);
		math('tan', Math.tan);
		math('asin', Math.asin);
		math('acos', Math.acos);
		math('atan', Math.atan);
		math('sinh', function(v) return (Math.exp(v) - Math.exp(-v)) / 2);
		math('cosh', function(v) return (Math.exp(v) + Math.exp(-v)) / 2);
		math('tanh', function(v) return 1 - 2 / (Math.exp(2 * v) + 1));
		math('asinh', function(v) return Math.log(v + Math.sqrt(v * v + 1)));
		math('acosh', function(v) return Math.log(v + Math.sqrt(v * v - 1)));
		math('atanh', function(v) return Math.log((1 + v) / (1 - v)) / 2);
		math('exp', Math.exp);
		math('log', Math.log);
		math('deg_to_rad deg2rad', function(v) return v * Math.PI / 180);
		math('rad_to_deg rad2deg', function(v) return v * 180 / Math.PI);
		math('linear_to_db linear2db', function(v) return Math.log(v) * 8.6858896380650365530225783783321);
		math('db_to_linear db2linear', function(v) return Math.exp(v * 0.11512925464970228420089957273422));
		def('absi', 1, 1, CInt, function(a) return GdOps.whole(Math.abs(f(a[0]))));
		def('signi', 1, 1, CInt, function(a) return f(a[0]) > 0 ? 1 : f(a[0]) < 0 ? -1 : 0);
		def('floori', 1, 1, CInt, function(a) return GdOps.whole(Math.ffloor(f(a[0]))));
		def('ceili', 1, 1, CInt, function(a) return GdOps.whole(Math.fceil(f(a[0]))));
		def('roundi', 1, 1, CInt, function(a) return GdOps.whole(round(f(a[0]))));
		def('atan2', 2, 2, CFloat, function(a) return Math.atan2(f(a[0]), f(a[1])));
		def('pow', 2, 2, CNone, function(a) return GdOps.pow(a[0], a[1]), true);
		def('fmod', 2, 2, CFloat, function(a) return f(a[0]) % f(a[1]));
		def('fposmod', 2, 2, CFloat, function(a) return posmod(f(a[0]), f(a[1])));
		def('posmod', 2, 2, CInt, function(a) {
			if (f(a[1]) == 0)
				throw 'No se puede dividir por cero';
			return GdOps.whole(posmod(i(a[0]), i(a[1])));
		});
		def('min', 1, -1, CNone, function(a) return best(a, -1), true);
		def('max', 1, -1, CNone, function(a) return best(a, 1), true);
		def('minf', 2, 2, CFloat, function(a) return Math.min(f(a[0]), f(a[1])));
		def('maxf', 2, 2, CFloat, function(a) return Math.max(f(a[0]), f(a[1])));
		def('mini', 2, 2, CInt, function(a) return i(a[0]) < i(a[1]) ? i(a[0]) : i(a[1]));
		def('maxi', 2, 2, CInt, function(a) return i(a[0]) > i(a[1]) ? i(a[0]) : i(a[1]));
		def('clamp', 3, 3, CNone, function(a) return clamp(a[0], a[1], a[2]), true);
		def('clampf', 3, 3, CFloat, function(a) return clamp(f(a[0]), f(a[1]), f(a[2])));
		def('clampi', 3, 3, CInt, function(a) return clamp(i(a[0]), i(a[1]), i(a[2])));
		def('lerp', 3, 3, CNone, function(a) return lerp(a[0], a[1], f(a[2])));
		def('lerpf', 3, 3, CFloat, function(a) return lerp(f(a[0]), f(a[1]), f(a[2])));
		def('lerp_angle', 3, 3, CFloat, function(a) return f(a[0]) + angleDifference(f(a[0]), f(a[1])) * f(a[2]));
		def('angle_difference', 2, 2, CFloat, function(a) return angleDifference(f(a[0]), f(a[1])));
		def('rotate_toward', 3, 3, CFloat, function(a) {
			var diff:Float = angleDifference(f(a[0]), f(a[1]));
			return f(a[0]) + (Math.abs(diff) <= f(a[2]) ? diff : diff > 0 ? f(a[2]) : -f(a[2]));
		});
		def('inverse_lerp', 3, 3, CFloat, function(a) return (f(a[2]) - f(a[0])) / (f(a[1]) - f(a[0])));
		def('remap range_lerp', 5, 5, CFloat, function(a) return f(a[3]) + (f(a[0]) - f(a[1])) / (f(a[2]) - f(a[1])) * (f(a[4]) - f(a[3])));
		def('smoothstep', 3, 3, CFloat, function(a) {
			if (nearly(f(a[0]), f(a[1])))
				return f(a[0]);
			var s:Float = (f(a[2]) - f(a[0])) / (f(a[1]) - f(a[0]));
			s = s < 0 ? 0 : s > 1 ? 1 : s;
			return s * s * (3 - 2 * s);
		});
		def('move_toward', 3, 3, CFloat, function(a) return moveToward(f(a[0]), f(a[1]), f(a[2])));
		def('ease', 2, 2, CFloat, function(a) return easeCurve(f(a[0]), f(a[1])));
		def('snapped stepify', 2, 2, CNone, function(a):Dynamic {
			if (Std.isOfType(a[0], GdStruct))
			{
				var steps:Array<Float> = Std.isOfType(a[1], GdStruct) ? (cast a[1] : GdStruct).numbers() : null;
				var n:Array<Float> = (cast a[0] : GdStruct).numbers();
				return (cast a[0] : GdStruct).fromNumbers([for (at in 0...n.length) snapped(n[at], steps != null ? steps[at] : f(a[1]))]);
			}
			var v:Float = snapped(f(a[0]), f(a[1]));
			return GdOps.isInt(a[0]) && GdOps.isInt(a[1]) ? GdOps.whole(v) : v;
		}, true);
		def('snappedf', 2, 2, CFloat, function(a) return snapped(f(a[0]), f(a[1])));
		def('snappedi', 2, 2, CInt, function(a) return GdOps.whole(snapped(f(a[0]), f(a[1]))));
		def('wrap', 3, 3, CNone, function(a):Dynamic {
			var v:Float = wrap(f(a[0]), f(a[1]), f(a[2]));
			return GdOps.isInt(a[0]) && GdOps.isInt(a[1]) && GdOps.isInt(a[2]) ? GdOps.whole(v) : v;
		}, true);
		def('wrapf', 3, 3, CFloat, function(a) return wrap(f(a[0]), f(a[1]), f(a[2])));
		def('wrapi', 3, 3, CInt, function(a) return GdOps.whole(wrap(i(a[0]), i(a[1]), i(a[2]))));
		def('pingpong', 2, 2, CFloat, function(a) {
			var size:Float = f(a[1]);
			return size == 0 ? 0 : size - Math.abs(posmod(f(a[0]), size * 2) - size);
		});
		def('nearest_po2', 1, 1, CInt, function(a) {
			var v:Int = 1;
			while (v < i(a[0]) && v < 0x40000000)
				v <<= 1;
			return v;
		});
		def('step_decimals', 1, 1, CInt, function(a) {
			var text:String = GdOps.num(f(a[0]));
			var dot:Int = text.indexOf('.');
			return dot < 0 ? 0 : text.length - dot - 1;
		});
		def('is_nan', 1, 1, CBool, function(a) return Math.isNaN(f(a[0])));
		def('is_inf', 1, 1, CBool, function(a) return !Math.isNaN(f(a[0])) && !Math.isFinite(f(a[0])));
		def('is_finite', 1, 1, CBool, function(a) return Math.isFinite(f(a[0])));
		def('is_equal_approx', 2, 2, CBool, function(a) return nearly(f(a[0]), f(a[1])));
		def('is_zero_approx', 1, 1, CBool, function(a) return Math.abs(f(a[0])) < EPSILON);
		def('cubic_interpolate', 5, 5, CFloat, function(a) {
			var from:Float = f(a[0]);
			var to:Float = f(a[1]);
			var pre:Float = f(a[2]);
			var post:Float = f(a[3]);
			var w:Float = f(a[4]);
			return 0.5 * ((from * 2) + (-pre + to) * w + (2 * pre - 5 * from + 4 * to - post) * (w * w) + (-pre + 3 * from - 3 * to + post) * (w * w * w));
		});
		def('bezier_interpolate', 5, 5, CFloat, function(a) {
			var t:Float = f(a[4]);
			var o:Float = 1 - t;
			return f(a[0]) * o * o * o + f(a[1]) * o * o * t * 3 + f(a[2]) * o * t * t * 3 + f(a[3]) * t * t * t;
		});

		// ---------- al azar ----------
		def('randf', 0, 0, CFloat, function(_) return GdRandom.global.float());
		def('randi', 0, 0, CInt, function(_) return GdRandom.global.next() & 0x7FFFFFFF);
		def('randf_range rand_range', 2, 2, CFloat, function(a) return GdRandom.global.range(f(a[0]), f(a[1])));
		def('randi_range', 2, 2, CInt, function(a) return GdRandom.global.int(i(a[0]), i(a[1])));
		def('randfn', 2, 2, CFloat, function(a) return GdRandom.global.normal(f(a[0]), f(a[1])));
		def('randomize', 0, 0, CNone, function(_) {
			GdRandom.global.randomize();
			return null;
		});
		def('seed', 1, 1, CNone, function(a) {
			GdRandom.global.seed = i(a[0]);
			return null;
		});

		// ---------- texto ----------
		defInterp('print', 0, -1, CNone, function(interp, a) return interp.print(text(a)));
		defInterp('prints', 0, -1, CNone, function(interp, a) return interp.print(text(a, ' ')));
		defInterp('printt', 0, -1, CNone, function(interp, a) return interp.print(text(a, '\t')));
		defInterp('printraw', 0, -1, CNone, function(interp, a) return interp.print(text(a)));
		defInterp('print_debug', 0, -1, CNone, function(interp, a) return interp.print(text(a)));
		defInterp('print_rich', 0, -1, CNone, function(interp, a) return interp.print(~/\[\/?[a-z_]+(=[^\]]*)?\]/g.replace(text(a), '')));
		defInterp('printerr', 0, -1, CNone, function(interp, a) return interp.reportText(text(a)));
		defInterp('push_error', 0, -1, CNone, function(interp, a) return interp.reportText(text(a)));
		defInterp('push_warning', 0, -1, CNone, function(interp, a) return interp.warn(text(a)));
		defInterp('print_stack', 0, 0, CNone, function(_, _) return null);
		def('str', 0, -1, CString, function(a) return text(a));
		def('char', 1, 1, CString, function(a) return String.fromCharCode(i(a[0])));
		def('ord', 1, 1, CInt, function(a) return (GdOps.str(a[0]) : String).charCodeAt(0));
		def('var_to_str var2str', 1, 1, CString, function(a) return GdOps.repr(a[0]));
		defInterp('str_to_var', 1, 1, CNone, function(interp, a) return interp.evalText(GdOps.str(a[0])));
		functions.set('str2var', functions.get('str_to_var'));
		def('type_string', 1, 1, CString, function(a) return GdOps.TYPE_NAMES[i(a[0])]);
		def('typeof', 1, 1, CInt, function(a) return GdOps.typeId(a[0]));
		def('hash', 1, 1, CInt, function(a) return hash(a[0]));
		def('len', 1, 1, CInt, function(a) return length(a[0]));
		def('to_json', 1, 1, CString, function(a) return GdJson.stringify(a[0]));
		def('parse_json', 1, 1, CNone, function(a) return GdJson.parse(GdOps.str(a[0])));

		// ---------- objetos ----------
		def('range', 1, 3, COther, range);
		def('is_instance_valid', 1, 1, CBool, function(a) return a[0] != null && !GdNodes.isFreed(a[0]));
		defInterp('is_instance_of', 2, 2, CBool, function(interp, a) return interp.isInstance(a[0], a[1]));
		def('is_same', 2, 2, CBool, function(a) return a[0] == a[1]);
		def('weakref', 1, 1, CNone, function(a) return GdCallable.native('get_ref', function(_) return a[0]));
		def('convert type_convert', 2, 2, CNone, function(a):Dynamic {
			return switch (i(a[1]))
			{
				case 1: GdOps.truthy(a[0]);
				case 2: GdOps.toInt(a[0]);
				case 3: GdOps.toFloat(a[0]);
				case 4: GdOps.str(a[0]);
				default: a[0];
			}
		});
		defInterp('load', 1, -1, CNone, function(interp, a) return interp.load(GdOps.str(a[0])));
		defInterp('preload', 1, 1, CNone, function(interp, a) return interp.load(GdOps.str(a[0])));
		def('Color8', 3, 4, COther, function(a) return new GdColor(f(a[0]) / 255, f(a[1]) / 255, f(a[2]) / 255, a.length > 3 ? f(a[3]) / 255 : 1));
		def('ColorN', 1, 2, COther, function(a) return GdType.color(a));
		defInterp('get_stack', 0, 0, COther, function(_, _) return ([] : Array<Dynamic>));

		// ---------- para esperar en una canción ----------
		defInterp('wait', 1, 1, CNone, function(interp, a) return interp.tree.createTimer(f(a[0])).timeout());
		defInterp('wait_beats', 1, 1, CNone, function(interp, a) return interp.waitFor('curBeat', f(a[0]), true));
		defInterp('wait_steps', 1, 1, CNone, function(interp, a) return interp.waitFor('curStep', f(a[0]), true));
		defInterp('until_beat', 1, 1, CNone, function(interp, a) return interp.waitFor('curBeat', f(a[0]), false));
		defInterp('until_step', 1, 1, CNone, function(interp, a) return interp.waitFor('curStep', f(a[0]), false));

		// ---------- constantes ----------
		constants.set('PI', Math.PI);
		constants.set('TAU', TAU);
		constants.set('INF', Math.POSITIVE_INFINITY);
		constants.set('NAN', Math.NaN);
		for (at in 0...GdOps.TYPE_NAMES.length)
			constants.set('TYPE_' + GdHost.snake(GdOps.TYPE_NAMES[at]).toUpperCase(), at);
		for (name => value in [
			'OK' => 0, 'FAILED' => 1, 'ERR_FILE_NOT_FOUND' => 7, 'TYPE_NIL' => 0, 'TYPE_BOOL' => 1, 'TYPE_INT' => 2, 'TYPE_FLOAT' => 3, 'TYPE_REAL' => 3,
			'TYPE_STRING' => 4, 'TYPE_VECTOR2' => 5, 'TYPE_VECTOR2I' => 6, 'TYPE_RECT2' => 7, 'TYPE_RECT2I' => 8, 'TYPE_VECTOR3' => 9, 'TYPE_VECTOR3I' => 10,
			'TYPE_COLOR' => 20, 'TYPE_STRING_NAME' => 21, 'TYPE_NODE_PATH' => 22, 'TYPE_OBJECT' => 24, 'TYPE_CALLABLE' => 25, 'TYPE_SIGNAL' => 26,
			'TYPE_DICTIONARY' => 27, 'TYPE_ARRAY' => 28, 'CONNECT_DEFERRED' => 1, 'CONNECT_PERSIST' => 2, 'CONNECT_ONE_SHOT' => 4, 'CONNECT_ONESHOT' => 4,
			'HORIZONTAL_ALIGNMENT_LEFT' => 0, 'HORIZONTAL_ALIGNMENT_CENTER' => 1, 'HORIZONTAL_ALIGNMENT_RIGHT' => 2, 'HORIZONTAL_ALIGNMENT_FILL' => 3,
			'VERTICAL_ALIGNMENT_TOP' => 0, 'VERTICAL_ALIGNMENT_CENTER' => 1, 'VERTICAL_ALIGNMENT_BOTTOM' => 2, 'VERTICAL_ALIGNMENT_FILL' => 3,
			'MOUSE_BUTTON_LEFT' => 1, 'MOUSE_BUTTON_RIGHT' => 2, 'MOUSE_BUTTON_MIDDLE' => 3, 'MOUSE_BUTTON_WHEEL_UP' => 4, 'MOUSE_BUTTON_WHEEL_DOWN' => 5,
			'BUTTON_LEFT' => 1, 'BUTTON_RIGHT' => 2, 'BUTTON_MIDDLE' => 3
		])
			constants.set(name, value);
		for (name => code in GdKeys.CODES)
			constants.set('KEY_$name', code);

		// ---------- tipos ----------
		for (name in [
			'bool', 'int', 'float', 'String', 'StringName', 'NodePath', 'Vector2', 'Vector2i', 'Vector3', 'Vector3i', 'Rect2', 'Rect2i', 'Color', 'Array',
			'Dictionary', 'Callable', 'Signal', 'PackedStringArray', 'PackedInt32Array', 'PackedInt64Array', 'PackedFloat32Array', 'PackedFloat64Array',
			'PackedVector2Array', 'PackedColorArray', 'PackedByteArray', 'PoolStringArray', 'PoolIntArray', 'PoolRealArray', 'PoolVector2Array'
		])
			types.set(name, new GdType(name));

		installClasses();
	}

	// ---------- clases que no son del juego ----------

	static function addClass(name:String, parents:Array<String>, ?make:(interp:GdInterp, args:Array<Dynamic>) -> Dynamic, ?match:(v:Dynamic) -> Bool):GdNodeClass
	{
		var cls:GdNodeClass = new GdNodeClass(name, parents, make, match);
		classes.set(name, cls);
		return cls;
	}

	static function installClasses():Void
	{
		addClass('Object', [], null, function(v) return v != null && !GdOps.isNumber(v) && !GdOps.isString(v) && !Std.isOfType(v, Bool) && !GdOps.isArray(v)
			&& !Std.isOfType(v, GdStruct) && !Std.isOfType(v, GdDict));
		addClass('RefCounted', ['Object']);
		addClass('Reference', ['Object']); // (Godot 3)
		addClass('Resource', ['RefCounted', 'Object']);
		addClass('Node', ['Object'], null, function(v) return Std.isOfType(v, GdTimer) || (Std.isOfType(v, GdInstance) && (cast v : GdInstance).native != null)
			|| (v != null && Type.typeof(v).match(TClass(_)) && !Std.isOfType(v, GdValue) && !GdOps.isString(v) && !GdOps.isArray(v)));
		var timer:GdNodeClass = addClass('Timer', ['Node', 'Object'], function(_, _) return new GdTimer(), function(v) return Std.isOfType(v, GdTimer));
		timer.statics.set('TIMER_PROCESS_IDLE', 1);
		timer.statics.set('TIMER_PROCESS_PHYSICS', 0);
		addClass('SceneTreeTimer', ['RefCounted', 'Object'], null, function(v) return Std.isOfType(v, GdTimer));
		addClass('SceneTree', ['Object'], null, function(v) return Std.isOfType(v, GdTree));
		var tween:GdNodeClass = addClass('Tween', ['RefCounted', 'Object'], null, function(v) return Std.isOfType(v, GdTween));
		for (at in 0...GdEase.TRANS.length)
			tween.statics.set('TRANS_' + GdEase.TRANS[at], at);
		for (at in 0...GdEase.EASES.length)
			tween.statics.set('EASE_' + GdEase.EASES[at], at);
		addClass('RandomNumberGenerator', ['RefCounted', 'Object'], function(_, _) return new GdRandomObject(), function(v) return Std.isOfType(v, GdRandomObject));

		addClass('JSON', ['Resource', 'RefCounted', 'Object'], function(_, _) return new GdJson(), function(v) return Std.isOfType(v, GdJson))
			.fn('stringify', function(a) return GdJson.stringify(a[0], a.length > 1 ? GdOps.str(a[1]) : ''))
			.fn('print', function(a) return GdJson.stringify(a[0], a.length > 1 ? GdOps.str(a[1]) : ''))
			.fn('parse_string', function(a) {
				try
					return GdJson.parse(GdOps.str(a[0]))
				catch (e:Dynamic)
					return null;
			});

		addClass('Time', ['Object'])
			.fn('get_ticks_msec', function(_) return GdOps.whole(haxe.Timer.stamp() * 1000))
			.fn('get_ticks_usec', function(_) return Math.ffloor(haxe.Timer.stamp() * 1000000))
			.fn('get_unix_time_from_system', function(_) return Date.now().getTime() / 1000)
			.fn('get_time_string_from_system', function(_) return DateTools.format(Date.now(), '%H:%M:%S'))
			.fn('get_date_string_from_system', function(_) return DateTools.format(Date.now(), '%Y-%m-%d'))
			.fn('get_datetime_string_from_system', function(_) return DateTools.format(Date.now(), '%Y-%m-%dT%H:%M:%S'))
			.fn('get_datetime_dict_from_system', function(_) return dateDict(true, true))
			.fn('get_date_dict_from_system', function(_) return dateDict(true, false))
			.fn('get_time_dict_from_system', function(_) return dateDict(false, true));

		addClass('OS', ['Object'])
			.fn('get_name', function(_) return GdHost.platform.osName())
			.fn('has_feature', function(a) return GdHost.platform.hasFeature(GdOps.str(a[0])))
			.fn('is_debug_build', function(_) return #if debug true #else false #end)
			.fn('get_ticks_msec', function(_) return GdOps.whole(haxe.Timer.stamp() * 1000))
			.fn('get_datetime', function(_) return dateDict(true, true))
			.fn('get_time', function(_) return dateDict(false, true));

		addClass('Input', ['Object'])
			.fn('is_action_pressed', function(a) return GdHost.platform.action(GdOps.str(a[0]), 'pressed'))
			.fn('is_action_just_pressed', function(a) return GdHost.platform.action(GdOps.str(a[0]), 'just_pressed'))
			.fn('is_action_just_released', function(a) return GdHost.platform.action(GdOps.str(a[0]), 'just_released'))
			.fn('get_action_strength', function(a) return GdHost.platform.action(GdOps.str(a[0]), 'pressed') ? 1 : 0)
			.fn('get_axis', function(a) return axis(a[0], a[1]))
			.fn('get_vector', function(a) {
				var v:GdVector2 = new GdVector2(axis(a[0], a[1]), axis(a[2], a[3]));
				return v.length() > 1 ? v.normalized() : v;
			})
			.fn('is_key_pressed', function(a) return GdHost.platform.key(i(a[0]), 'pressed'))
			.fn('is_physical_key_pressed', function(a) return GdHost.platform.key(i(a[0]), 'pressed'))
			.fn('is_key_just_pressed', function(a) return GdHost.platform.key(i(a[0]), 'just_pressed')) // (no está en Godot)
			.fn('is_mouse_button_pressed', function(a) return GdHost.platform.mouseButton(i(a[0]), 'pressed'))
			.fn('is_mouse_button_just_pressed', function(a) return GdHost.platform.mouseButton(i(a[0]), 'just_pressed')); // (no está en Godot)

		var engine:GdEngineClass = new GdEngineClass();
		classes.set('Engine', engine);
		engine.fn('get_frames_per_second', function(_) return GdHost.platform.framesPerSecond())
			.fn('get_process_frames', function(_) return GdInterp.current != null ? GdInterp.current.tree.frame : 0)
			.fn('is_editor_hint', function(_) return false)
			.fn('get_version_info', function(_) return GdDict.of(['major', 'minor', 'string'], [4, 0, '4.0 (SKEngine)']));

		for (kind in ['InputEventKey', 'InputEventMouseButton', 'InputEventMouseMotion'])
			addClass(kind, ['InputEventWithModifiers', 'InputEvent', 'Resource', 'RefCounted', 'Object'], null,
				function(v) return Std.isOfType(v, GdInput.GdInputEvent) && (cast v : GdInput.GdInputEvent).kind == kind);
		addClass('InputEvent', ['Resource', 'RefCounted', 'Object'], null, function(v) return Std.isOfType(v, GdInput.GdInputEvent));
		addClass('InputEventMouse', ['InputEvent', 'Resource', 'RefCounted', 'Object'], null,
			function(v) return Std.isOfType(v, GdInput.GdInputEvent) && (cast v : GdInput.GdInputEvent).kind != 'InputEventKey');

		addClass('ResourceLoader', ['Object'])
			.fn('load', function(a) return GdInterp.current.load(GdOps.str(a[0])))
			.fn('exists', function(a) return GdInterp.current.fileExists(GdOps.str(a[0])));

		var file:GdNodeClass = addClass('FileAccess', ['RefCounted', 'Object'], null, function(v) return Std.isOfType(v, GdFile));
		for (name => value in ['READ' => 1, 'WRITE' => 2, 'READ_WRITE' => 3, 'WRITE_READ' => 7])
			file.statics.set(name, value);
		file.fn('file_exists', function(a) return GdInterp.current.fileExists(GdOps.str(a[0])))
			.fn('get_open_error', function(_) return 0)
			.fn('get_file_as_string', function(a) {
				var found = GdInterp.current.readFile(GdOps.str(a[0]));
				return found != null ? found.code : '';
			})
			.fn('open', function(a) {
				if (a.length > 1 && i(a[1]) != 1)
					throw 'FileAccess acá solo lee archivos. Para guardar algo están initSaveData, setDataFromSave y flushSaveData';
				var found = GdInterp.current.readFile(GdOps.str(a[0]));
				return found != null ? new GdFile(found.code, GdOps.str(a[0])) : null;
			});
	}

	static function axis(negative:Dynamic, positive:Dynamic):Int
		return (GdHost.platform.action(GdOps.str(positive), 'pressed') ? 1 : 0) - (GdHost.platform.action(GdOps.str(negative), 'pressed') ? 1 : 0);

	static function dateDict(date:Bool, time:Bool):GdDict
	{
		var now:Date = Date.now();
		var dict:GdDict = new GdDict();
		if (date)
		{
			dict.set('year', now.getFullYear());
			dict.set('month', now.getMonth() + 1);
			dict.set('day', now.getDate());
			dict.set('weekday', now.getDay());
		}
		if (time)
		{
			dict.set('hour', now.getHours());
			dict.set('minute', now.getMinutes());
			dict.set('second', now.getSeconds());
		}
		return dict;
	}

	public static function length(v:Dynamic):Int
	{
		if (GdOps.isString(v))
			return (v : String).length;
		if (GdOps.isArray(v))
			return (v : Array<Dynamic>).length;
		if (Std.isOfType(v, GdDict))
			return (cast v : GdDict).size;
		var items:Array<Dynamic> = v != null && !GdOps.isNumber(v) && !Std.isOfType(v, GdValue) ? GdHost.items(v) : null;
		if (items == null)
			throw 'len() necesita un texto, una lista o un diccionario (hay ${GdOps.typeName(v)})';
		return items.length;
	}

	/** Las funciones de un valor, para los errores. */
	public static function methodNames(v:Dynamic):Array<String>
	{
		if (GdOps.isString(v))
			return GdText.NAMES;
		if (GdOps.isArray(v))
			return GdList.NAMES;
		if (Std.isOfType(v, GdDict))
			return GdDictLib.NAMES;
		return [for (name in GdNodes.NAMES.keys()) name];
	}
}

/** RandomNumberGenerator.new() */
class GdRandomObject extends GdValue
{
	var random:GdRandom = new GdRandom();

	public function new() {}

	override public function getField(name:String):Dynamic
		return name == 'seed' || name == 'state' ? random.seed : GdValue.NONE;

	override public function setField(name:String, value:Dynamic):Bool
	{
		if (name != 'seed' && name != 'state')
			return false;
		random.seed = GdOps.toInt(value);
		return true;
	}

	override public function callMethod(interp:GdInterp, name:String, args:Array<Dynamic>):Dynamic
	{
		return switch (name)
		{
			case 'randf': random.float();
			case 'randi': random.next() & 0x7FFFFFFF;
			case 'randf_range': random.range(GdOps.toFloat(args[0]), GdOps.toFloat(args[1]));
			case 'randi_range': random.int(GdOps.toInt(args[0]), GdOps.toInt(args[1]));
			case 'randfn': random.normal(args.length > 0 ? GdOps.toFloat(args[0]) : 0, args.length > 1 ? GdOps.toFloat(args[1]) : 1);
			case 'randomize':
				random.randomize();
				null;
			default: GdValue.NONE;
		}
	}

	override public function typeName():String
		return 'RandomNumberGenerator';
}

/** Engine: time_scale se puede cambiar. */
class GdEngineClass extends GdNodeClass
{
	public function new()
		super('Engine', ['Object'], null);

	override public function getField(name:String):Dynamic
		return name == 'time_scale' ? GdHost.platform.timeScale() : super.getField(name);

	override public function setField(name:String, value:Dynamic):Bool
	{
		if (name != 'time_scale')
			return false;
		GdHost.platform.setTimeScale(GdOps.toFloat(value));
		return true;
	}
}

/** Un archivo abierto con FileAccess.open(). */
class GdFile extends GdValue
{
	var text:String;
	var path:String;
	var pos:Int = 0;

	public function new(text:String, path:String)
	{
		this.text = text;
		this.path = path;
	}

	override public function callMethod(interp:GdInterp, name:String, args:Array<Dynamic>):Dynamic
	{
		switch (name)
		{
			case 'get_as_text':
				return text;
			case 'get_line':
				var end:Int = text.indexOf('\n', pos);
				if (end < 0)
					end = text.length;
				var line:String = text.substring(pos, end);
				pos = end + 1;
				return StringTools.replace(line, '\r', '');
			case 'get_csv_line':
				var line:String = callMethod(interp, 'get_line', []);
				var list:Array<Dynamic> = cast line.split(args.length > 0 ? GdOps.str(args[0]) : ',');
				return list;
			case 'eof_reached':
				return pos >= text.length;
			case 'get_length':
				return text.length;
			case 'get_position':
				return pos;
			case 'seek':
				pos = GdOps.toInt(args[0]);
				return null;
			case 'get_path':
				return path;
			case 'is_open':
				return true;
			case 'close' | 'flush':
				return null;
			default:
				return GdValue.NONE;
		}
	}

	override public function typeName():String
		return 'FileAccess';
}

/** JSON: con los Dictionary en orden. */
class GdJson extends GdValue
{
	/** `var json = JSON.new(); json.parse(texto); json.data` */
	var data:Dynamic = null;

	var error:String = '';

	public function new() {}

	/** load("res://datos.json"): lo que tiene está en .data */
	public static function of(text:String):GdJson
	{
		var made:GdJson = new GdJson();
		made.data = parse(text);
		return made;
	}

	override public function getField(name:String):Dynamic
		return name == 'data' ? data : GdValue.NONE;

	override public function callMethod(interp:GdInterp, name:String, args:Array<Dynamic>):Dynamic
	{
		switch (name)
		{
			case 'parse':
				try
				{
					data = parse(GdOps.str(args[0]));
					error = '';
					return 0;
				}
				catch (e:Dynamic)
				{
					data = null;
					error = LangError.text(e);
					return 43;
				}
			case 'get_data':
				return data;
			case 'get_error_message':
				return error;
			case 'get_error_line':
				return 0;
			case 'stringify':
				return stringify(args[0], args.length > 1 ? GdOps.str(args[1]) : '');
			default:
				return GdValue.NONE;
		}
	}

	override public function typeName():String
		return 'JSON';

	public static function stringify(v:Dynamic, tab:String = '', depth:Int = 0):String
	{
		if (v == null)
			return 'null';
		if (GdOps.isNumber(v))
			return Math.isFinite(v) ? GdOps.num(v) : 'null';
		if (Std.isOfType(v, Bool))
			return v ? 'true' : 'false';
		if (GdOps.isString(v))
			return haxe.Json.stringify((v : String));
		if (!GdOps.dive(v))
			throw 'No se puede pasar a JSON: tiene demasiadas cosas adentro, o se tiene a sí mismo';
		var text:String;
		try
			text = stringifyInside(v, tab, depth)
		catch (e:Dynamic)
		{
			GdOps.rise();
			throw e;
		}
		GdOps.rise();
		return text;
	}

	static function stringifyInside(v:Dynamic, tab:String, depth:Int):String
	{
		var open:String = tab != '' ? '\n' + StringTools.rpad('', tab, tab.length * (depth + 1)) : '';
		var close:String = tab != '' ? '\n' + StringTools.rpad('', tab, tab.length * depth) : '';
		if (GdOps.isArray(v))
		{
			var list:Array<Dynamic> = v;
			return list.length == 0 ? '[]' : '[' + open + [for (item in list) stringify(item, tab, depth + 1)].join(',' + open) + close + ']';
		}
		if (GdOps.isMap(v) || GdOps.isAnonymous(v))
			v = GdDict.fromHaxe(v);
		if (Std.isOfType(v, GdDict))
		{
			var dict:GdDict = cast v;
			if (dict.size == 0)
				return '{}';
			var colon:String = tab != '' ? ': ' : ':';
			return '{' + open + [
				for (at in 0...dict.size)
					haxe.Json.stringify(GdOps.str(dict.keys[at])) + colon + stringify(dict.values[at], tab, depth + 1)
			].join(',' + open) + close + '}';
		}
		return haxe.Json.stringify(GdOps.str(v));
	}

	/** Lo que da haxe.Json, con diccionarios en vez de objetos. En el orden del texto. */
	public static function parse(text:String):Dynamic
		return new GdJsonParser(text).run();
}

private class GdJsonParser
{
	var text:String;
	var pos:Int = 0;

	public function new(text:String)
		this.text = text;

	public function run():Dynamic
	{
		var v:Dynamic = value();
		space();
		if (pos < text.length)
			throw fail();
		return v;
	}

	function fail():String
		return 'El JSON no está bien en la línea ' + (text.substr(0, pos).split('\n').length);

	function space():Void
		while (pos < text.length && StringTools.isSpace(text, pos))
			pos++;

	function word(w:String, v:Dynamic):Dynamic
	{
		if (text.substr(pos, w.length) != w)
			throw fail();
		pos += w.length;
		return v;
	}

	function value():Dynamic
	{
		space();
		switch (text.charAt(pos))
		{
			case '{':
				var dict:GdDict = new GdDict();
				pos++;
				space();
				if (text.charAt(pos) == '}')
				{
					pos++;
					return dict;
				}
				while (true)
				{
					space();
					if (text.charAt(pos) != '"')
						throw fail();
					var key:String = string();
					space();
					if (text.charAt(pos++) != ':')
						throw fail();
					dict.set(key, value());
					space();
					var c:String = text.charAt(pos++);
					if (c == '}')
						return dict;
					if (c != ',')
						throw fail();
				}
			case '[':
				var list:Array<Dynamic> = [];
				pos++;
				space();
				if (text.charAt(pos) == ']')
				{
					pos++;
					return list;
				}
				while (true)
				{
					list.push(value());
					space();
					var c:String = text.charAt(pos++);
					if (c == ']')
						return list;
					if (c != ',')
						throw fail();
				}
			case '"':
				return string();
			case 't':
				return word('true', true);
			case 'f':
				return word('false', false);
			case 'n':
				return word('null', null);
			default:
				var number:EReg = ~/^-?[0-9]+(\.[0-9]+)?([eE][+-]?[0-9]+)?/;
				if (!number.match(text.substr(pos, 64)))
					throw fail();
				var piece:String = number.matched(0);
				pos += piece.length;
				var n:Float = Std.parseFloat(piece);
				return number.matched(1) == null && number.matched(2) == null ? GdOps.whole(n) : n;
		}
		return null;
	}

	function string():String
	{
		var out:StringBuf = new StringBuf();
		pos++;
		while (true)
		{
			if (pos >= text.length)
				throw fail();
			var c:String = text.charAt(pos++);
			if (c == '"')
				return out.toString();
			if (c != '\\')
			{
				out.add(c);
				continue;
			}
			c = text.charAt(pos++);
			switch (c)
			{
				case 'n':
					out.add('\n');
				case 't':
					out.add('\t');
				case 'r':
					out.add('\r');
				case 'b':
					out.add(String.fromCharCode(8));
				case 'f':
					out.add(String.fromCharCode(12));
				case 'u':
					var code:Null<Int> = Std.parseInt('0x' + text.substr(pos, 4));
					if (code == null)
						throw fail();
					pos += 4;
					if (code >= 0xD800 && code < 0xDC00 && text.substr(pos, 2) == '\\u') // un emoji son dos
					{
						var low:Null<Int> = Std.parseInt('0x' + text.substr(pos + 2, 4));
						if (low != null)
						{
							code = 0x10000 + ((code - 0xD800) << 10) + (low - 0xDC00);
							pos += 6;
						}
					}
					out.add(String.fromCharCode(code));
				default:
					out.add(c);
			}
		}
	}
}
