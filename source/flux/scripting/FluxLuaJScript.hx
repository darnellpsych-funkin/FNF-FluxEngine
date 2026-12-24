package flux.scripting;

#if LUAJ_ALLOWED
import flixel.FlxG;
import luaj.LuaJ;

/**
 * Un script de LuaJ que no necesita una canción: los globales (`.luajg`, `.luajgx`) y los de los menús
 * (`states/MainMenuState.luaj`). Los de las canciones son FluxLuaJPsych.
 */
class FluxLuaJScript extends FluxScript
{
	public var script(default, null):FluxLuaJ;

	/** @param extension Para no usar la de `origin` (el código que viene de otro script) */
	public function new(origin:String, code:String, ?extension:String)
	{
		super(origin, code);
		language = 'LuaJ';
		script = new FluxLuaJStandalone(origin, extension != null ? LuaJ.dialectOf('x$extension') : null);
		script.set('close', destroy);
	}

	override public function execute():Bool
	{
		if (!active || code == null)
			return false;
		script.modFolder = modFolder;
		var ok:Bool = script.runCode(code, '@' + origin);
		returnValue = script.returnValue;
		return ok;
	}

	override public function exists(name:String):Bool
		return active && (name == 'onUpdate' || script.exists(name)); // onUpdate mueve esperar()

	override public function call(name:String, ?args:Array<Dynamic>):Dynamic
		return active ? script.call(name, args) : null;

	override public function set(name:String, value:Dynamic):Void
		script.set(name, value);

	override public function get(name:String):Dynamic
		return script.get(name);

	override public function destroy():Void
	{
		super.destroy();
		script.destroy();
	}
}

private class FluxLuaJStandalone extends FluxLuaJ
{
	public function new(origin:String, ?dialect:Int)
	{
		super(origin, dialect);
		standalone = true;
		contexts.push(() -> FlxG.state); // los campos del menú se usan directo
	}
}
#end
