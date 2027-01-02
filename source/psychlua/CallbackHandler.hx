#if LUA_ALLOWED
package psychlua;

class CallbackHandler
{
	public static inline function call(l:State, fname:String):Int
	{
		if(fname == flux.safety.FluxSafeLua.CALLBACK) return flux.safety.FluxSafeLua.answer(l); // Flux Engine: el modo seguro de los archivos

		// Flux Engine: los .luag tienen sus propias funciones
		#if LUA_GLOBAL_ALLOWED
		var luaGlobal = flux.scripting.FluxLuaGlobal.ofState(l);
		if(luaGlobal != null) return luaGlobal.handleCallback(l, fname);
		#end
		// Flux Engine: los scripts de los mods de LuaSlice tienen la API de LuaSlice
		#if FLUX_LUASLICE
		var luaSlice = flux.luaslice.FluxLuaSlice.ofState(l);
		if(luaSlice != null) return luaSlice.handleCallback(l, fname);
		#end

		try
		{
			//trace('calling $fname');
			var cbf:Dynamic = Lua_helper.callbacks.get(fname);

			//Local functions have the lowest priority
			//This is to prevent a "for" loop being called in every single operation,
			//so that it only loops on reserved/special functions
			if(cbf == null) 
			{
				//trace('checking last script');
				var last:FunkinLua = FunkinLua.lastCalledScript;
				if(last == null || last.lua != l)
				{
					//trace('looping thru scripts');
					if(PlayState.instance != null) // Flux Engine: puede no haber canción
					for (script in PlayState.instance.luaArray)
						if(script != FunkinLua.lastCalledScript && script != null && script.lua == l)
						{
							//trace('found script');
							cbf = script.callbacks.get(fname);
							break;
						}
				}
				else cbf = last.callbacks.get(fname);
			}
			
			if(cbf == null) return 0;

			var nparams:Int = Lua.gettop(l);
			var args:Array<Dynamic> = [];

			for (i in 0...nparams) {
				args[i] = Convert.fromLua(l, i + 1);
			}

			var ret:Dynamic = null;
			/* return the number of results */

			ret = Reflect.callMethod(null,cbf,args);

			if(ret != null){
				Convert.toLua(l, ret);
				return 1;
			}
		}
		catch(e:haxe.Exception)
		{
			if(Lua_helper.sendErrorsToLua)
			{
				LuaL.error(l, 'CALLBACK ERROR! ${e.details()}');
				return 0;
			}
			throw e;
		}
		return 0;
	}
}
#end