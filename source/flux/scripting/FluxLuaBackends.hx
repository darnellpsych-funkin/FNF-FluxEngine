package flux.scripting;

#if LUA_ALLOWED
import psychlua.FunkinLua;

using StringTools;

/** Los scripts de Lua de Psych que no corren en LuaJIT (ver FluxLuaBackend). */
class FluxLuaBackends
{
	/** Las extensiones que hay en esta build (además de `.lua`). */
	public static var EXTENSIONS(default, null):Array<String> = [
		#if LUAU_CLASSIC '.luauc', #end
		#if LUAJ_ALLOWED '.luaj', '.luajx', '.luajxx' #end
	];

	/** La extensión del archivo si es una de esas; si no, null. */
	public static function extensionOf(file:String):String
	{
		if (file == null)
			return null;
		var lower:String = file.toLowerCase();
		for (extension in EXTENSIONS)
			if (lower.endsWith(extension)) return extension;
		return null;
	}

	public static inline function owns(file:String):Bool
		return extensionOf(file) != null;

	/** La VM para ese script, o null si es un `.lua` normal. */
	public static function create(funk:FunkinLua):FluxLuaBackend
	{
		return switch (extensionOf(funk.scriptName))
		{
			#if LUAU_CLASSIC
			case '.luauc': new FluxLuauClassic(funk);
			#end
			#if LUAJ_ALLOWED
			case '.luaj' | '.luajx' | '.luajxx': new FluxLuaJPsych(funk);
			#end
			default: null;
		}
	}
}
#end
