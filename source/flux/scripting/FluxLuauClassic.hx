package flux.scripting;

#if LUAU_CLASSIC
import flixel.util.FlxColor;
import llua.Lua.Lua_helper;
import psychlua.FunkinLua;
import psychlua.LuaUtils;

using StringTools;

/**
 * Scripts `.luauc` ("Luau clásico"): el Lua de Psych (getProperty, makeLuaSprite, doTweenX,
 * onCreate, onBeatHit...) corriendo en Luau en vez de LuaJIT.
 *
 * Son FunkinLua normales (FunkinLua crea uno de estos cuando el archivo es .luauc): tienen las
 * mismas funciones y callbacks que un .lua y se cargan en los mismos lugares (scripts/,
 * data/<canción>/, stages/, characters/, custom_events/, custom_notetypes/ y addLuaScript).
 * Las funciones de Psych se buscan la primera vez que el script las usa (en Lua_helper.callbacks
 * y después en las del script), así también aparecen las que se agregan más tarde
 * (createGlobalCallback, createCallback...).
 *
 * Como es Luau, además tienen task.wait/delay, `continue`, `+=`, if-expresiones, los tipos de
 * Roblox (Color3, Vector2, Enum...) y require/import como los .luau. Las listas y objetos que
 * devuelven las funciones de Psych llegan como tablas, igual que en LuaJIT; `bit` y `unpack`
 * funcionan como en LuaJIT.
 */
class FluxLuauClassic extends FluxLuau
{
	public static inline var EXTENSION:String = '.luauc';

	public static inline function isClassic(file:String):Bool
		return file != null && file.toLowerCase().endsWith(EXTENSION);

	var funk:FunkinLua;
	var wrappers:Map<String, Dynamic> = new Map();

	/** Mientras carga, los errores se juntan acá (el que hizo fallar la carga sale como en Psych). */
	var loadErrors:Array<String> = null;

	public function new(funk:FunkinLua)
	{
		super(funk.scriptName, null);
		this.funk = funk;
		language = 'Luau clásico';
		tables = true;
		set('__flux_findglobal', findCallback);
	}

	/**
	 * Corre el script (el archivo, o `source` si no es null). Si falla avisa como Psych
	 * (ventana de error en Windows, texto rojo en los demás) y devuelve false.
	 */
	public function run(?source:String):Bool
	{
		if (source == null)
		{
			try
			{
				source = sys.io.File.getContent(origin);
			}
			catch (e:Dynamic)
			{
				showLoadError('no se pudo leer el archivo: $e');
				return false;
			}
		}

		loadErrors = [];
		var ok:Bool = runChunk('=' + EXTENSION, CLASSIC_PRELUDE) && runChunk('@' + origin, source);
		var errors:Array<String> = loadErrors;
		loadErrors = null;
		if (!ok)
		{
			showLoadError(errors.length > 0 ? errors[errors.length - 1] : 'error');
			return false;
		}
		for (message in errors) // de un task.spawn o un task.defer que falló mientras cargaba
			error(message);
		return true;
	}

	/** Como FunkinLua.call: Function_Continue si la función no existe, falla o no devuelve nada. */
	public function callFunction(name:String, args:Array<Dynamic>):Dynamic
	{
		var result:Dynamic = call(name, args);
		return result == null ? LuaUtils.Function_Continue : result;
	}

	/** Para FunkinLua.getBool (luaDebugMode, luaDeprecatedWarnings...) */
	public function getBool(name:String):Bool
		return get(name) == true;

	/** Los errores salen como en el Lua de Psych: "ERROR (onUpdate): ..." si el script tiene luaDebugMode. */
	override function error(message:String):Void
	{
		if (loadErrors != null)
		{
			loadErrors.push(message);
			return;
		}
		FunkinLua.luaTrace('ERROR (' + funk.lastCalledFunction + '): ' + message, false, false, FlxColor.RED);
	}

	function showLoadError(message:String):Void
	{
		trace(message);
		#if windows
		lime.app.Application.current.window.alert(message, 'Error on lua script!');
		#else
		FunkinLua.luaTrace('$origin\n$message', true, false, FlxColor.RED);
		#end
	}

	/** La función de Psych que se llama así (getProperty, makeLuaSprite...), o null si no hay. */
	function findCallback(name:String):Dynamic
	{
		var wrapper:Dynamic = wrappers.get(name);
		if (wrapper == null && (Lua_helper.callbacks.get(name) != null || funk.callbacks.get(name) != null))
		{
			wrapper = Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic {
				// como CallbackHandler: primero la global y después la del script
				var callback:Dynamic = Lua_helper.callbacks.get(name);
				if (callback == null)
					callback = funk.callbacks.get(name);
				return callback == null ? null : Reflect.callMethod(null, callback, args);
			});
			wrappers.set(name, wrapper);
		}
		return wrapper;
	}

	/** Lo de LuaJIT (Lua 5.1) que usan los scripts de Psych y Luau no trae. */
	static var CLASSIC_PRELUDE:String = "
if rawget(_G, 'unpack') == nil then unpack = table.unpack end
if rawget(_G, 'bit') == nil then
	local b = bit32
	-- LuaJIT devuelve los números con signo (de -2147483648 a 2147483647)
	local function signed(x)
		x %= 4294967296
		return if x >= 2147483648 then x - 4294967296 else x
	end
	local function wrap(fn)
		return function(...) return signed(fn(...)) end
	end
	bit = {
		band = wrap(b.band), bor = wrap(b.bor), bxor = wrap(b.bxor), bnot = wrap(b.bnot),
		lshift = wrap(b.lshift), rshift = wrap(b.rshift), arshift = wrap(b.arshift),
		rol = wrap(b.lrotate), ror = wrap(b.rrotate), bswap = wrap(b.byteswap),
		tobit = function(x) return signed(math.floor(x + 0.5)) end,
		tohex = function(x, n)
			n = n or 8
			local form = if n < 0 then '%08X' else '%08x'
			n = math.clamp(math.abs(n), 1, 8)
			return string.sub(string.format(form, math.floor(x) % 4294967296), 9 - n)
		end,
	}
end
";
}
#end
