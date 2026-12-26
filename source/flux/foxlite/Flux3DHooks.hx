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
		FluxFoxLite.levelFolder = function() return Paths.currentLevel;
		Flux3D.addScene = addScene;
		Flux3D.imageOf = function(name:String):Dynamic return Paths.fileExists('images/$name.png', IMAGE) ? Paths.image(name) : null;
		Flux3D.callScripts = function(name:String, args:Array<Dynamic>) if (PlayState.instance != null) PlayState.instance.callOnScripts(name, args);
		FluxFoxLite.onWarning = function(message:String) report('[FoxLite] $message', FlxColor.YELLOW);
		#if FLUX_VSLICE_SCRIPTS
		FluxFoxLite.findMore = flux.vslice.api.VSliceApi.VSAssets.findFile; // los módulos .hxc usan los archivos de su mod
		#end
		#if FLUX3DRTX_ALLOWED
		flux.rtx.FluxRtx.quality = function() return ClientPrefs.data.rtxQuality;
		flux.rtx.FluxRtx.notesStyle = function() return ClientPrefs.data.rtxNotes;
		flux3drtx.flixel.RtxPsychNotes.directionOf = function(sprite:FlxSprite, lane:Int):Int return flux.keys.FluxKeys.strumDir(lane, sprite); // multi-keys
		#end
		Flux3D.spriteProblem = function(sprite:FlxSprite):String {
			if (Std.isOfType(sprite, objects.Character) && (cast sprite : objects.Character).isAnimateAtlas)
				return 'usa un atlas de Adobe Animate, y esos todavía no se pueden poner en una escena 3D.';
			return null;
		};
	}

	/** Como `addLuaSprite`: adelante de todo, o atrás de los personajes. */
	static function addScene(scene:FlxSprite, front:Bool):Void
	{
		var game:PlayState = PlayState.instance;
		if (game == null || FlxG.state != game)
			FlxG.state.add(scene);
		else if (front || game.isDead)
			LuaUtils.getTargetInstance().add(scene);
		else
			game.insert(game.members.indexOf(LuaUtils.getLowestCharacterGroup()), scene);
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
			// Un objeto no puede ir a Lua: ahí llega `true` si se pudo crear. (Los textos, los números y las listas, sí.)
			Lua_helper.add_callback(funk.lua, name, Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic {
				var result:Dynamic = Reflect.callMethod(null, func, args);
				return (Std.isOfType(result, Bool) || Std.isOfType(result, Array) || Std.isOfType(result, String) || Std.isOfType(result, Float)) ? result : result != null;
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
