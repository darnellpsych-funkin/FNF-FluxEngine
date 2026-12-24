package flux.scripting;

#if GDSCRIPT_ALLOWED
import flixel.FlxBasic;
import flixel.FlxCamera;
import flixel.FlxSprite;
import flixel.FlxState;
import flixel.graphics.FlxGraphic;
import flixel.graphics.frames.FlxFramesCollection;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.input.keyboard.FlxKey;
import flux.FluxFiles;
import flux.langs.LangText;
import flux.langs.gdscript.GdInterp;
import haxe.io.Path;
import openfl.display.BitmapData;
import openfl.media.Sound;
import psychlua.LuaUtils;

using StringTools;

/** Lo que GDScript necesita de este engine (FluxGDNodes es igual en los tres; esto no). */
class FluxGDHooks
{
	// ---------- el juego ----------

	/** Donde se agregan los nodos: el estado (o el substate del script, o la pantalla de Game Over). */
	public static function root(parent:Dynamic):FlxTypedGroup<FlxBasic>
	{
		if (PlayState.instance != null && FlxG.state == PlayState.instance)
			return cast LuaUtils.getTargetInstance();
		return Std.isOfType(parent, FlxState) ? cast parent : FlxG.state;
	}

	/** En qué lugar van los nodos con z_index menor que 0: atrás de los personajes. -1 si no hay. */
	public static function behindIndex(group:Dynamic):Int
	{
		if (PlayState.instance == null || group != PlayState.instance)
			return 0;
		return PlayState.instance.members.indexOf(LuaUtils.getLowestCharacterGroup());
	}

	/** La cámara de un CanvasLayer: 1 es la del HUD y desde 2 va arriba de todo. null: la del juego. */
	public static function layerCamera(layer:Int):FlxCamera
	{
		if (layer <= 0)
			return null;
		var game:PlayState = PlayState.instance;
		if (game != null && FlxG.state == game)
			return layer == 1 ? game.camHUD : game.camOther;
		return FlxG.cameras.list[FlxG.cameras.list.length - 1];
	}

	/** Un objeto de los que se guardan por su nombre (`makeLuaSprite('fondo')`, `setVar`). */
	public static function findObject(name:String):Dynamic
		return MusicBeatState.getVariables().get(name);

	/** Un nodo con nombre: los otros scripts también lo ven (getProperty('Nombre.x') en Lua). */
	public static function register(name:String, obj:Dynamic):Void
		if (!MusicBeatState.getVariables().exists(name))
			MusicBeatState.getVariables().set(name, obj);

	public static function unregister(name:String, obj:Dynamic):Void
		if (MusicBeatState.getVariables().get(name) == obj)
			MusicBeatState.getVariables().remove(name);

	/** La animación de un personaje va con sus offsets. */
	public static function playAnim(sprite:FlxSprite, name:String):Bool
	{
		if (Std.isOfType(sprite, objects.Character))
			(cast sprite : objects.Character).playAnim(name, true);
		else if (Std.isOfType(sprite, psychlua.ModchartSprite) && sprite.animation.exists(name))
			(cast sprite : psychlua.ModchartSprite).playAnim(name, true);
		else
			return false;
		return true;
	}

	public static function antialiasing():Bool
		return ClientPrefs.data.antialiasing;

	public static function defaultFont():String
		return Paths.font('vcr.ttf');

	/** Una clase del juego por su nombre corto (FlxBackdrop, HealthIcon...). */
	public static function resolveClass(name:String):Dynamic
	{
		#if FLUXSCRIPT_ALLOWED
		return fluxscript.FluxClasses.find(name);
		#else
		return null;
		#end
	}

	public static function isPaused():Bool
		return PlayState.instance != null && FlxG.state == PlayState.instance && PlayState.instance.paused;

	public static function setPaused(paused:Bool):Void
		if (paused && !isPaused() && PlayState.instance != null && FlxG.state == PlayState.instance)
			@:privateAccess PlayState.instance.openPauseMenu();

	public static function setTimeScale(value:Float):Void
	{
		if (PlayState.instance != null && FlxG.state == PlayState.instance)
			PlayState.instance.playbackRate = value;
		else
			FlxG.timeScale = value;
	}

	public static function reload():Void
	{
		if (PlayState.instance != null && FlxG.state == PlayState.instance)
			substates.PauseSubState.restartSong();
		else
			MusicBeatState.resetState();
	}

	public static function changeState(name:String):Void
	{
		var state:FlxState = FluxHxsPreset.stateOf(name);
		if (state == null)
			throw 'No existe el menú "$name" (son los del juego, o los de states/ del mod)';
		MusicBeatState.switchState(state);
	}

	/** get_tree().quit(): vuelve al menú, como exitSong(). */
	public static function quit():Void
	{
		if (PlayState.instance == null || FlxG.state != PlayState.instance)
		{
			MusicBeatState.switchState(new states.MainMenuState());
			return;
		}
		MusicBeatState.switchState(PlayState.isStoryMode ? new states.StoryMenuState() : new states.FreeplayState());
		FlxG.sound.playMusic(Paths.music('freakyMenu'));
		PlayState.changedDifficulty = false;
		PlayState.chartingMode = false;
		PlayState.instance.transitioning = true;
		FlxG.camera.followLerp = 0;
		Mods.loadTopMod();
	}

	// ---------- teclas ----------

	/** Las acciones de Godot con las teclas del juego. */
	static function control(name:String):String
	{
		return switch (name.toLowerCase())
		{
			case 'ui_accept' | 'ui_select' | 'ui_text_submit': 'accept';
			case 'ui_cancel': 'back';
			case 'left' | 'down' | 'up' | 'right': 'note_' + name.toLowerCase();
			default: name.toLowerCase();
		}
	}

	public static function action(name:String, what:String):Bool
	{
		var key:String = control(name);
		if (!Controls.instance.keyboardBinds.exists(key))
			throw 'No existe la acción "$name" (están ui_left, ui_accept, ui_cancel, note_left, reset, pause...)';
		return switch (what)
		{
			case 'just_pressed': Controls.instance.justPressed(key);
			case 'just_released': Controls.instance.justReleased(key);
			default: Controls.instance.pressed(key);
		}
	}

	public static function actionHasKey(name:String, key:FlxKey):Bool
	{
		var keys:Array<FlxKey> = Controls.instance.keyboardBinds.get(control(name));
		return keys != null && keys.contains(key);
	}

	// ---------- archivos ----------

	/** Busca primero en el mod del script ("res://" es la carpeta de su mod) y después en el de ahora. */
	static function inMod<T>(find:Void->T):T
	{
		#if MODS_ALLOWED
		var script:FluxScript = GdInterp.current != null ? cast GdInterp.current.owner : null;
		var mod:String = script != null ? script.modFolder : null;
		var now:String = Mods.currentModDirectory;
		if (mod != null && mod.length > 0 && mod != now)
		{
			var found:T = null;
			Mods.currentModDirectory = mod;
			try
				found = find()
			catch (e:Dynamic)
			{
				Mods.currentModDirectory = now;
				throw e;
			}
			Mods.currentModDirectory = now;
			if (found != null)
				return found;
		}
		#end
		return find();
	}

	/** Un archivo del mod: al lado del script, en los mods o en assets. */
	static function findFile(path:String, from:String):String
	{
		if (from != null)
		{
			var near:String = Path.directory(from) + '/' + path;
			if (FluxFiles.exists(near) && !FluxFiles.isDirectory(near))
				return Path.normalize(near);
		}
		return inMod(function() {
			for (name in [path, 'scripts/$path'])
			{
				var found:String = FluxHxsPreset.findFile(name);
				if (found != null && !FluxFiles.isDirectory(found))
					return found;
			}
			return null;
		});
	}

	public static function readFile(path:String, from:String):{file:String, code:String}
	{
		var file:String = findFile(path, from);
		return file != null ? {file: file, code: LangText.read(file)} : null;
	}

	/** Las carpetas donde puede haber archivos con class_name. */
	public static function scriptFolders(script:FluxScript):Array<String>
	{
		var list:Array<String> = [];
		function add(path:String):Void
			if (path != null && path.length > 0 && !list.contains(path) && FluxFiles.isDirectory(path))
				list.push(path);
		add(Path.directory(script.origin));
		for (folder in ['scripts', 'clases', 'classes', 'nodes'])
		{
			#if MODS_ALLOWED
			if (script.modFolder != null && script.modFolder.length > 0)
				add(Paths.mods('${script.modFolder}/$folder'));
			if (Mods.currentModDirectory != null && Mods.currentModDirectory.length > 0)
				add(Paths.mods('${Mods.currentModDirectory}/$folder'));
			add(Paths.mods(folder));
			#end
			add(Paths.getSharedPath(folder));
		}
		return list;
	}

	/** `texture = "fondo"`: el nombre de una imagen, o la ruta de un archivo. */
	public static function texture(name:String):Dynamic
	{
		var path:String = GdInterp.plainPath(name);
		var made:Dynamic = switch (Path.extension(name).toLowerCase())
		{
			case '': image(path.startsWith('images/') ? path : 'images/$path');
			case 'xml': atlas(path);
			default: image(path);
		}
		if (made == null)
			throw 'No existe la imagen "$name"';
		return made;
	}

	/** 'images/fondo.png', o la ruta de cualquier imagen. */
	public static function image(path:String):FlxGraphic
	{
		var ext:String = Path.extension(path).toLowerCase();
		if (path.startsWith('images/') && (ext == 'png' || ext == ''))
		{
			var key:String = Path.withoutExtension(path.substr(7));
			var found:FlxGraphic = inMod(function() return Paths.fileExists('images/$key.png', IMAGE) ? Paths.image(key) : null);
			if (found != null)
				return found;
		}
		if (ext != 'png' && ext != 'jpg' && ext != 'jpeg' && ext != 'bmp')
			return null;
		var file:String = findFile(path, null);
		if (file == null)
			return null;
		if (Paths.currentTrackedAssets.exists(file))
			return Paths.currentTrackedAssets.get(file);
		var bytes:haxe.io.Bytes = FluxFiles.getBytes(file);
		return bytes != null ? Paths.cacheBitmap(file, null, BitmapData.fromBytes(bytes)) : null;
	}

	/** 'images/personaje.xml': la imagen con sus cuadros. */
	public static function atlas(path:String):FlxFramesCollection
	{
		var key:String = Path.withoutExtension(path.startsWith('images/') ? path.substr(7) : path);
		return inMod(function():FlxFramesCollection return Paths.fileExists('images/$key.png', IMAGE) ? Paths.getAtlas(key) : null);
	}

	/** 'sounds/x.ogg', 'music/x.ogg' o 'songs/...' */
	public static function sound(path:String):Sound
	{
		var key:String = Path.withoutExtension(path);
		if (key.indexOf('/') < 0)
			key = 'sounds/$key';
		return inMod(function() return Paths.returnSound(key, null, true, false));
	}

	/** 'fonts/x.ttf' o 'x.ttf' */
	public static function font(path:String):String
	{
		var found:String = inMod(function() {
			var file:String = Paths.font(path.startsWith('fonts/') ? path.substr(6) : path);
			return FluxFiles.exists(file) || openfl.utils.Assets.exists(file, FONT) ? file : null;
		});
		return found != null ? found : path;
	}

	// ---------- funciones ----------

	/** Pone la API de Lua de Psych (makeLuaSprite, doTweenX...); lo de los .hxs ya lo puso el handler. */
	public static function fill(script:FluxGDScript):Void
	{
		#if FLUXSCRIPT_ALLOWED
		script.helper.persistent = FluxScriptHandler.creatingGlobal;
		fluxscript.psych.FluxPsych.apply(script.helper);
		script.takeHelper();
		#end
	}
}
#end
