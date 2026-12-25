package flux.scripting;

#if FLUXSCRIPT_ALLOWED
import flux.FluxFiles;

/** Lo que FluxScope necesita de este engine (FluxScope es igual en los tres; esto no). */
class FluxScopeHooks
{
	public static function init():Void
		FluxScriptHandler.init();

	/** El script que se está creando es global (`.jsg`, `.pyg`...): corre en todos los menús y las canciones. */
	public static function creatingGlobal():Bool
		return FluxScriptHandler.creatingGlobal;

	/** `game` en los scripts. */
	public static function gameObject(parent:Dynamic):Dynamic
		return parent != null ? parent : FlxG.state;

	/** Un objeto de los que se guardan por su nombre (`makeLuaSprite('fondo')`, `setVar`). */
	public static function findObject(name:String):Dynamic
		return MusicBeatState.getVariables().get(name);

	/** Las variables que Psych les da a los scripts de Lua, con su valor de ahora. `FluxScope.UNKNOWN` si no es una. */
	public static function luaVariable(name:String):Dynamic
	{
		switch (name)
		{
			case 'screenWidth': return FlxG.width;
			case 'screenHeight': return FlxG.height;
			case 'version': return #if FLUX_SLICE mikolka.vslice.ui.MainMenuState #else states.MainMenuState #end.psychEngineVersion;
			case 'currentModDirectory': return Mods.currentModDirectory;
			case 'downscroll': return ClientPrefs.data.downScroll;
			case 'middlescroll': return ClientPrefs.data.middleScroll;
			case 'framerate': return ClientPrefs.data.framerate;
			case 'ghostTapping': return ClientPrefs.data.ghostTapping;
			case 'hideHud': return ClientPrefs.data.hideHud;
			case 'timeBarType': return ClientPrefs.data.timeBarType;
			case 'scoreZoom': return ClientPrefs.data.scoreZoom;
			case 'cameraZoomOnBeat': return ClientPrefs.data.camZooms;
			case 'flashingLights': return ClientPrefs.data.flashing;
			case 'noteOffset': return ClientPrefs.data.noteOffset;
			case 'healthBarAlpha': return ClientPrefs.data.healthBarAlpha;
			case 'noResetButton': return ClientPrefs.data.noReset;
			case 'lowQuality': return ClientPrefs.data.lowQuality;
			case 'shadersEnabled': return ClientPrefs.data.shaders;
			case 'curBpm': return Conductor.bpm;
			case 'crochet': return Conductor.crochet;
			case 'stepCrochet': return Conductor.stepCrochet;
			default:
		}
		var game:PlayState = PlayState.instance;
		if (game == null || PlayState.SONG == null)
			return FluxScope.UNKNOWN;
		return switch (name)
		{
			case 'bpm': PlayState.SONG.bpm;
			case 'scrollSpeed': PlayState.SONG.speed;
			case 'songLength': FlxG.sound.music != null ? FlxG.sound.music.length : 0;
			case 'songName': PlayState.SONG.song;
			case 'songPath': Paths.formatToSongPath(PlayState.SONG.song);
			case 'loadedSongName': backend.Song.loadedSongName;
			case 'loadedSongPath': Paths.formatToSongPath(backend.Song.loadedSongName);
			case 'curStage': PlayState.SONG.stage;
			case 'isStoryMode': PlayState.isStoryMode;
			case 'difficulty': PlayState.storyDifficulty;
			case 'difficultyName': Difficulty.getString(false);
			case 'difficultyPath': Difficulty.getFilePath();
			case 'weekRaw': PlayState.storyWeek;
			case 'week': backend.WeekData.weeksList[PlayState.storyWeek];
			case 'seenCutscene': PlayState.seenCutscene;
			case 'hasVocals': PlayState.SONG.needsVoices;
			case 'score': game.songScore;
			case 'misses': game.songMisses;
			case 'hits': game.songHits;
			case 'deaths': PlayState.deathCounter;
			case 'rating': game.ratingPercent;
			case 'inGameOver': substates.GameOverSubstate.instance != null;
			case 'mustHitSection' | 'altAnim' | 'gfSection':
				var section:Dynamic = PlayState.SONG.notes[@:privateAccess game.curSection];
				section != null && Reflect.field(section, name) == true;
			case 'botPlay': game.cpuControlled;
			case 'practice': game.practiceMode;
			case 'boyfriendName': game.boyfriend != null ? game.boyfriend.curCharacter : PlayState.SONG.player1;
			case 'dadName': game.dad != null ? game.dad.curCharacter : PlayState.SONG.player2;
			case 'gfName': game.gf != null ? game.gf.curCharacter : PlayState.SONG.gfVersion;
			case 'defaultBoyfriendX': game.BF_X;
			case 'defaultBoyfriendY': game.BF_Y;
			case 'defaultOpponentX': game.DAD_X;
			case 'defaultOpponentY': game.DAD_Y;
			case 'defaultGirlfriendX': game.GF_X;
			case 'defaultGirlfriendY': game.GF_Y;
			default: FluxScope.UNKNOWN;
		}
	}

	/** Clases con otro nombre y abstracts (`flixel.util.FlxColor`...). */
	public static function resolveImport(path:String):Dynamic
	{
		var found:Dynamic = FluxHxsPreset.resolveImport(path);
		return found != null ? found : (path == 'FlxColor' ? FluxHxsPreset.resolveImport('flixel.util.FlxColor') : null);
	}

	/** `'red'`, `'FF0000'`, `'#FF0000'`... o un número. */
	public static function colorOf(value:Dynamic):Int
		return Std.isOfType(value, String) ? CoolUtil.colorFromString(value) : value;

	public static function fileExists(path:String):Bool
		return FluxFiles.exists(path) && !FluxFiles.isDirectory(path);

	/** Un archivo de los mods o de assets. */
	public static function findFile(path:String):String
	{
		var found:String = FluxHxsPreset.findFile(path);
		return found != null && !FluxFiles.isDirectory(found) ? found : null;
	}

	public static function readFile(path:String):String
		return FluxFiles.getContent(path);

	/** Cuándo se cambió un archivo (para volver a leer las clases que ya se cargaron). */
	public static function fileTime(path:String):Float
	{
		#if sys
		try
			return sys.FileSystem.stat(path).mtime.getTime()
		catch (e:Dynamic) {}
		#end
		return 0;
	}

	/** Las carpetas donde puede haber clases para otros scripts, con `/` al final. */
	public static function classFolders():Array<String>
	{
		var list:Array<String> = [];
		for (folder in ['scripts/classes', 'classes', 'source', 'scripts'])
		{
			#if MODS_ALLOWED
			if (Mods.currentModDirectory != null && Mods.currentModDirectory.length > 0)
				list.push(Paths.mods('${Mods.currentModDirectory}/$folder/'));
			for (mod in Mods.getGlobalMods())
				list.push(Paths.mods('$mod/$folder/'));
			list.push(Paths.mods('$folder/'));
			#end
			list.push(Paths.getSharedPath('$folder/'));
		}
		return list;
	}

	/** Pone lo que tienen los otros lenguajes y la API de Lua de Psych. */
	public static function fill(scope:FluxScope, helper:FluxScope.FluxScopeHelper):Void
	{
		var wrapper:FluxScript = FluxScriptLang.wrap(helper);
		wrapper.modFolder = helper.modFolder;
		FluxScriptHandler.preset(wrapper);
		FluxHxsPreset.apply(wrapper);
		fluxscript.psych.FluxPsych.apply(helper);
	}
}
#end
