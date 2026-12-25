package ale.hscript.std.hl;

#if hl
import Math as StdMath;

@:publicFields
class Math
{
	static var PI(get, never):Float;
	static function get_PI():Float
		return StdMath.PI;

	static var NaN(get, never):Float;
	static function get_NaN():Float
		return StdMath.NaN;

	static var POSITIVE_INFINITY(get, never):Float;
	static function get_POSITIVE_INFINITY():Float
		return StdMath.POSITIVE_INFINITY;

	static var NEGATIVE_INFINITY(get, never):Float;
	static function get_NEGATIVE_INFINITY():Float
		return StdMath.NEGATIVE_INFINITY;

	static function sqrt(v:Float):Float
		return StdMath.sqrt(v);

	static function abs(v:Float):Float
		return StdMath.abs(v);

	static function floor(v:Float):Int
		return StdMath.floor(v);

	static function round(v:Float):Int
		return StdMath.round(v);

	static function ceil(v:Float):Int
		return StdMath.ceil(v);

	static function isFinite(f:Float):Bool
		return StdMath.isFinite(f);

	static function isNaN(f:Float):Bool
		return StdMath.isNaN(f);

	static function ffloor(v:Float):Float
		return StdMath.ffloor(v);

	static function fround(v:Float):Float
		return StdMath.fround(v);

	static function fceil(v:Float):Float
		return StdMath.fceil(v);

	static function cos(v:Float):Float
		return StdMath.cos(v);

	static function sin(v:Float):Float
		return StdMath.sin(v);

	static function exp(v:Float):Float
		return StdMath.exp(v);

	static function log(v:Float):Float
		return StdMath.log(v);

	static function tan(v:Float):Float
		return StdMath.tan(v);

	static function atan(v:Float):Float
		return StdMath.atan(v);

	static function acos(v:Float):Float
		return StdMath.acos(v);

	static function asin(v:Float):Float
		return StdMath.asin(v);

	static function pow(v:Float, exp:Float):Float
		return StdMath.pow(v, exp);

	static function atan2(y:Float, x:Float):Float
		return StdMath.atan2(y, x);

	static function random():Float
		return StdMath.random();

	static function min(a:Float, b:Float):Float
		return StdMath.min(a, b);

	static function max(a:Float, b:Float):Float
		return StdMath.max(a, b);
}
#end
