package flux.scripting;

#if LUA_ALLOWED
/**
 * Otra VM que corre un script de Lua de Psych (un FunkinLua) en vez de LuaJIT:
 *
 *  - `.luauc`: Luau (FluxLuauClassic)
 *  - `.luaj`, `.luajx` y `.luajxx`: LuaJ (FluxLuaJPsych)
 *
 * Para el juego son iguales que un `.lua`: se cargan en los mismos lugares, tienen las mismas
 * funciones y reciben las mismas llamadas. Los elige FluxLuaBackends.
 */
interface FluxLuaBackend
{
	/** Corre el script (el archivo, o `source` si no es null). `false` si falló (el error ya se mostró). */
	function run(?source:String):Bool;

	/** Como FunkinLua.call: Function_Continue si la función no existe, falla o no devuelve nada. */
	function callFunction(name:String, args:Array<Dynamic>):Dynamic;

	function set(name:String, value:Dynamic):Void;
	function get(name:String):Dynamic;

	/** Para FunkinLua.getBool (luaDebugMode, luaDeprecatedWarnings...) */
	function getBool(name:String):Bool;

	function destroy():Void;
}
#end
