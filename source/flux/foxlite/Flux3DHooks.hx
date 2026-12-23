package flux.foxlite;

#if FEATURE_FOXLITE
import psychlua.FunkinLua;
import psychlua.LuaUtils;
#if LUA_ALLOWED
import llua.Lua.Lua_helper;
#end

/**
 * Flux: lo del 3D que es distinto en cada engine (este archivo es el de Psych, y sirve también para P-Slice).
 */
class Flux3DHooks
{
	public static function setup():Void
	{
		Flux3D.variables = function() return MusicBeatState.getVariables();
		Flux3D.findObject = findObject;
		Flux3D.onError = function(message:String) report(message, FlxColor.RED);
		FluxFoxLite.onWarning = function(message:String) report('[FoxLite] $message', FlxColor.YELLOW);
		#if FLUX_VSLICE_SCRIPTS
		FluxFoxLite.findMore = flux.vslice.api.VSliceApi.VSAssets.findFile; // los módulos .hxc usan los archivos de su mod
		#end
		Flux3D.spriteProblem = function(sprite:FlxSprite):String {
			if (Std.isOfType(sprite, objects.Character) && (cast sprite : objects.Character).isAnimateAtlas)
				return 'usa un atlas de Adobe Animate, y esos todavía no se pueden poner en una escena 3D.';
			return null;
		};
	}

	/** Un personaje, un sprite de Lua o cualquier campo del PlayState ("boyfriend", "miSprite", "healthBar.bg"). */
	static function findObject(name:String):Dynamic
	{
		var parts:Array<String> = name.split('.');
		var object:Dynamic = LuaUtils.getObjectDirectly(parts[0]);
		for (i in 1...parts.length)
		{
			if (object == null) return null;
			object = Reflect.getProperty(object, parts[i]);
		}
		return object;
	}

	static function report(message:String, color:FlxColor):Void
	{
		if (PlayState.instance != null && FlxG.state == PlayState.instance)
			PlayState.instance.addTextToDebug(message, color);
		else
			trace(message);
	}

	#if LUA_ALLOWED
	/** Las funciones de `Flux3D` en un script de Lua. */
	public static function implement(funk:FunkinLua):Void
	{
		FluxFoxLite.setPaths();
		for (name => func in Flux3D.functions())
		{
			// Un objeto no puede ir a Lua: ahí llega `true` si se pudo crear.
			Lua_helper.add_callback(funk.lua, name, Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic {
				var result:Dynamic = Reflect.callMethod(null, func, args);
				return (Std.isOfType(result, Bool) || Std.isOfType(result, Array)) ? result : result != null;
			}));
		}
	}
	#end

	/** Las funciones de `Flux3D` en los demás lenguajes. */
	public static function apply(set:(name:String, value:Dynamic) -> Void):Void
	{
		FluxFoxLite.setPaths();
		for (name => func in Flux3D.functions())
			set(name, func);
	}
}
#end
