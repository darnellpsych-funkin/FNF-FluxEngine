package ale.hscript.std;

import ale.hscript.interp.ScriptedInstance;
import ale.hscript.interp.ScriptedClass;
import ale.hscript.interp.IExtensible;

import Std as StdStd;

@:publicFields
class Std
{
	@:haxe.warning('-WDeprecated')
	inline static function is(v:Dynamic, t:Dynamic):Bool
		return StdStd.is(v, t);

	static function isOfType(v:Dynamic, t:Dynamic):Bool
		return #if (ALE_HS_CLASSES == 'true') t is ScriptedClass && v is ScriptedInstance ? v.isOfType(t) :
			v is IExtensible ? v._ALE_HSCRIPT_IsOfType(t) : #end
			StdStd.isOfType(v, t);

	inline static function downcast<T:{}, S:T>(value:T, c:Class<S>):S
		return StdStd.downcast(value, c);

	@:haxe.warning('-WDeprecated')
	inline static function instance<T:{}, S:T>(value:T, c:Class<S>):S
		return StdStd.instance(value, c);

	inline static function string(s:Dynamic):String
		return StdStd.string(s);

	inline static function int(x:Float):Int
		return StdStd.int(x);

	inline static function parseInt(x:String):Null<Int>
		return StdStd.parseInt(x);

	inline static function parseFloat(x:String):Float
		return StdStd.parseFloat(x);

	inline static function random(x:Int):Int
		return StdStd.random(x);
}