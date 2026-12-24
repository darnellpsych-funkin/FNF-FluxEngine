package flux.scripting;

#if (LUAJ_ALLOWED && LUA_ALLOWED)
import flux.FluxFiles;
import llua.Lua.Lua_helper;
import psychlua.FunkinLua;
import psychlua.LuaUtils;

/**
 * Los `.luaj`, `.luajx` y `.luajxx` de las canciones: el Lua de Psych corriendo en LuaJ.
 *
 * Son FunkinLua normales (ver FluxLuaBackend), así que un `.lua` de Psych al que se le cambia la
 * extensión sigue funcionando. Las funciones de Psych se buscan la primera vez que el script las usa,
 * así también aparecen las que se agregan más tarde (createGlobalCallback, createCallback...).
 */
class FluxLuaJPsych extends FluxLuaJ implements FluxLuaBackend
{
	var funk:FunkinLua;
	var wrappers:Map<String, Dynamic> = new Map();

	public function new(funk:FunkinLua)
	{
		super(funk.scriptName);
		this.funk = funk;
		contexts.push(() -> PlayState.instance);
	}

	public function run(?source:String):Bool
	{
		modFolder = funk.modFolder;
		if (source == null)
		{
			source = FluxFiles.getContent(origin);
			if (source == null)
			{
				showError('$origin: no se pudo leer el archivo');
				return false;
			}
		}
		return runCode(source, '@' + origin);
	}

	public function callFunction(name:String, args:Array<Dynamic>):Dynamic
	{
		var result:Dynamic = call(name, args);
		return result == null ? LuaUtils.Function_Continue : result;
	}

	public function getBool(name:String):Bool
		return get(name) == true;

	/** Las variables que pone el juego llegan como en el Lua de Psych: las listas son tablas. */
	override public function set(name:String, value:Dynamic):Void
	{
		tables = true;
		super.set(name, value);
		tables = false;
	}

	override function gameObject():Dynamic
		return PlayState.instance != null ? PlayState.instance : super.gameObject();

	override function findFunction(name:String):Dynamic
	{
		var wrapper:Dynamic = wrappers.get(name);
		if (wrapper == null && callbackOf(name) != null)
		{
			var script:FunkinLua = funk;
			wrapper = tableFunction(Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic {
				var callback:Dynamic = callbackOf(name);
				if (callback == null)
					return null;
				FunkinLua.lastCalledScript = script; // luaTrace mira el luaDebugMode de este script
				return Reflect.callMethod(null, callback, args);
			}));
			wrappers.set(name, wrapper);
		}
		return wrapper;
	}

	/** Como CallbackHandler: primero la de todos y después la del script. */
	function callbackOf(name:String):Dynamic
	{
		var callback:Dynamic = Lua_helper.callbacks.get(name);
		return callback != null ? callback : funk.callbacks.get(name);
	}

	override function knownNames():Array<String>
	{
		var names:Array<String> = super.knownNames();
		for (name in Lua_helper.callbacks.keys())
			names.push(name);
		for (name in funk.callbacks.keys())
			names.push(name);
		return names;
	}

	override function getField(target:Dynamic, key:Dynamic):Dynamic
	{
		if (Std.isOfType(target, FunkinLua) && Std.isOfType(key, String)) // require('algo.luauc').funcion()
		{
			var script:FunkinLua = target;
			var name:String = key;
			return Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic return script.call(name, args));
		}
		return super.getField(target, key);
	}

	override function loadOther(path:String):Dynamic
	{
		// el Lua de Psych en Luau también es un FunkinLua: recibe los eventos de la canción
		if (FluxLuaBackends.owns(path))
			return new FunkinLua(path);
		return super.loadOther(path);
	}
}
#end
