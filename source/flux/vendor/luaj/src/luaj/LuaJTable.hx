package luaj;

/** Un objeto de una clase del script (`class Algo ... end`) que está guardado en Haxe. Vuelve al script tal como era. */
@:cppInclude('luaj_haxe.h')
@:allow(luaj.LuaJ)
@:access(luaj.LuaJ)
class LuaJTable
{
	public var script(default, null):LuaJ;

	var ref:Int;

	function new(script:LuaJ, ref:Int)
	{
		this.script = script;
		this.ref = ref;
	}

	/** Un campo que está en el mismo objeto (sin los de la clase). */
	public function get(name:String):Dynamic
	{
		if (script.closed)
			return null;
		var L = script.current;
		LuaJNative.checkStack(L, 8);
		LuaJNative.getRef(L, ref);
		LuaJNative.rawGetField(L, -1, name);
		var value:Dynamic = script.toHaxe(L, -1);
		LuaJNative.setTop(L, -3);
		return value;
	}

	public function set(name:String, value:Dynamic):Void
	{
		if (script.closed)
			return;
		var L = script.current;
		LuaJNative.checkStack(L, 8);
		LuaJNative.getRef(L, ref);
		script.push(L, value);
		LuaJNative.rawSetField(L, -2, name);
		LuaJNative.setTop(L, -2);
	}
}
