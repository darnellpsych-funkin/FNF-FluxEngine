package flux.pslice;

#if FLUX_PSLICE
import flixel.FlxObject;
import openfl.display.BitmapData;
import openfl.media.Sound;

using StringTools;

/** `mobile.backend.TouchUtil` de P-Slice: en la PC el dedo es el mouse. */
@:keep
class PSliceTouch
{
	public static var pressed(get, never):Bool;
	public static var justPressed(get, never):Bool;
	public static var justReleased(get, never):Bool;
	public static var released(get, never):Bool;

	/** En P-Slice, el dedo (FlxTouch): el mouse tiene lo mismo (x, y, screenX, justPressed...). */
	public static var touch(get, never):Dynamic;

	static function get_pressed():Bool return FlxG.mouse.pressed;
	static function get_justPressed():Bool return FlxG.mouse.justPressed;
	static function get_justReleased():Bool return FlxG.mouse.justReleased;
	static function get_released():Bool return FlxG.mouse.released;
	static function get_touch():Dynamic return FlxG.mouse;

	public static function overlaps(object:FlxObject, ?camera:FlxCamera):Bool
		return object != null && FlxG.mouse.overlaps(object, camera != null ? camera : object.camera);

	/** También con el objeto girado. */
	public static function overlapsComplex(object:FlxObject, ?camera:FlxCamera):Bool
	{
		if (object == null)
			return false;
		var views:Array<FlxCamera> = camera != null ? [camera] : object.cameras;
		for (view in views)
		{
			var point:FlxPoint = FlxG.mouse.getWorldPosition(view);
			if (object.angle != 0 && Std.isOfType(object, FlxSprite))
			{
				// el punto como si el sprite no estuviera girado
				var sprite:FlxSprite = cast object;
				var center:FlxPoint = FlxPoint.get(sprite.x + sprite.origin.x, sprite.y + sprite.origin.y);
				point.pivotDegrees(center, -sprite.angle);
				center.put();
			}
			var over:Bool = object.overlapsPoint(point, true, view);
			point.put();
			if (over)
				return true;
		}
		return false;
	}
}

/** `mobile.backend.StorageUtil`: la carpeta del juego. */
@:keep
class PSliceStorage
{
	public static function getStorageDirectory(?force:Bool = false):String
		return Sys.getCwd();

	public static function saveContent(fileName:String, fileData:String, ?alert:Bool = true):Void
	{
		if (!FileSystem.exists('saves'))
			FileSystem.createDirectory('saves');
		flux.safety.FluxSafeClasses.FluxSafeFile.saveContent('saves/' + haxe.io.Path.withoutDirectory(fileName), fileData);
	}
}

/** `mikolka.funkin.custom.NativeFileSystem`: los archivos del juego y de los mods. */
@:keep
class PSliceFiles
{
	public static function exists(path:String):Bool
		return path != null && flux.safety.FluxSafeClasses.FluxSafeFileSystem.exists(path);

	public static function getContent(path:String):String
		return exists(path) ? flux.safety.FluxSafeClasses.FluxSafeFile.getContent(path) : null;

	public static function getBitmap(path:String):BitmapData
		return exists(path) ? BitmapData.fromFile(path) : null;

	public static function getSound(path:String):Sound
		return exists(path) ? Sound.fromFile(path) : null;

	public static function readDirectory(directory:String):Array<String>
		return isDirectory(directory) ? flux.safety.FluxSafeClasses.FluxSafeFileSystem.readDirectory(directory) : [];

	public static function isDirectory(directory:String):Bool
		return exists(directory) && FileSystem.isDirectory(directory);

	/** El nombre como está en el disco (acá las mayúsculas las resuelve Paths). */
	public static function getPathLike(path:String):String
		return exists(path) ? path : null;
}

/** `mikolka.compatibility.ModsHelper` */
@:keep
class PSliceMods
{
	public static function isModDirEnabled(directory:String):Bool
		return Mods.parseList().enabled.contains(directory);

	public static function loadModDir(directory:String):Void
		Mods.currentModDirectory = directory;

	public static function setDirectoryFromWeek(?data:backend.WeekData):Void
		backend.WeekData.setDirectoryFromWeek(data);

	public static function getActiveMod():String
		return Mods.currentModDirectory;

	public static function getGlobalMods():Array<String>
		return Mods.getGlobalMods();

	public static function resetActiveMods():Void
	{
		Mods.pushGlobalMods();
		Mods.loadTopMod();
	}

	/** Los mods activos con personajes para el Freeplay de V-Slice. */
	public static function getModsWithPlayersRegistry():Array<String>
		return Mods.parseList().enabled.filter(mod -> PSliceFiles.readDirectory(Paths.mods('$mod/registry/players')).filter(file -> file.endsWith('.json')).length > 0);

	public static function setFiltersOnCam(camera:FlxCamera, value:Array<openfl.filters.BitmapFilter>):Void
	{
		camera.filters = value;
		camera.filtersEnabled = true;
	}
}

/** `mikolka.compatibility.VsliceOptions`: las opciones con los nombres de P-Slice. */
@:keep
class PSliceOptions
{
	public static var ALLOW_COLORING(get, never):Bool;
	public static var FLASHBANG(get, never):Bool;
	public static var ANTIALIASING(get, never):Bool;
	public static var LOW_QUALITY(get, never):Bool;
	public static var CAM_ZOOMING(get, never):Bool;
	public static var FP_CARDS(get, never):Bool;
	public static var SHADERS(get, never):Bool;
	public static var LEGACY_BAR(get, never):Bool;
	public static var NAUGHTYNESS(get, never):Bool;
	public static var VIBRATION(get, never):Bool;
	public static var LAST_MOD(get, set):Dynamic;

	static function get_ALLOW_COLORING():Bool return true;
	static function get_FLASHBANG():Bool return ClientPrefs.data.flashing;
	static function get_ANTIALIASING():Bool return ClientPrefs.data.antialiasing;
	static function get_LOW_QUALITY():Bool return ClientPrefs.data.lowQuality;
	static function get_CAM_ZOOMING():Bool return ClientPrefs.data.camZooms;
	static function get_FP_CARDS():Bool return true;
	static function get_SHADERS():Bool return ClientPrefs.data.shaders;
	static function get_LEGACY_BAR():Bool return false;
	static function get_NAUGHTYNESS():Bool return true;
	static function get_VIBRATION():Bool return false;

	static function get_LAST_MOD():Dynamic
		return {mod_dir: FluxPSlice.freeplayCharacterMod, char_name: FluxPSlice.freeplayCharacter};

	static function set_LAST_MOD(value:Dynamic):Dynamic
	{
		if (value != null)
			FluxPSlice.setFreeplayCharacter(value.char_name, value.mod_dir);
		return value;
	}
}

/** `mikolka.vslice.components.crash.UserErrorSubstate`: acá el aviso sale en el texto de debug, sin parar la canción. */
@:keep
class PSliceError
{
	public static function makeMessage(errorMessage:String, description:String):Void
	{
		var text:String = '$errorMessage: ${description != null ? description.replace('\n', ' ') : ''}';
		if (PlayState.instance != null && FlxG.state == PlayState.instance)
			PlayState.instance.addTextToDebug(text, FlxColor.RED);
		else
			trace(text);
	}
}

/** `mikolka.stages.cutscenes.VideoCutscene` */
@:keep
class PSliceVideo
{
	public static function playVideo(videoName:String, onEnd:Void->Void):Void
	{
		if (videoName == null)
			return;
		#if VIDEOS_ALLOWED
		var game:PlayState = PlayState.instance;
		game.startVideo(videoName);
		if (game.videoCutscene != null)
		{
			game.videoCutscene.finishCallback = game.videoCutscene.onSkip = function()
			{
				game.videoCutscene = null;
				if (onEnd != null)
					onEnd();
			};
			return;
		}
		#end
		if (onEnd != null)
			new FlxTimer().start(0.01, _ -> onEnd());
	}
}
#end
