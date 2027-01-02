package flux.nightmarevision;

#if FLUX_NIGHTMAREVISION
import flixel.FlxBasic;

/**
 * Flux Engine: las clases de NightmareVision que los scripts de sus mods usan por nombre (en `import`), y
 * versiones "de mentira" de las que en Psych son distintas:
 *
 * - NMVConductor: el Conductor de NightmareVision se escribe `crotchet` y `stepCrotchet` (en Psych
 *   `crochet` y `stepCrochet`); este tiene los dos nombres.
 * - NMVClientPrefs: en NightmareVision las opciones son variables de la clase (`ClientPrefs.downScroll`);
 *   en Psych están en `ClientPrefs.data`. Este tiene las dos formas.
 * - NMVStage: el `stage` de los scripts de escenario (`stage.add(sprite)` pone el sprite atrás de los personajes).
 *
 * Los nombres son los de NightmareVision 2026 (funkin.backend.Conductor...), los de la versión 1 de julio de
 * 2025 (funkin.data.Conductor, funkin.objects.character.Character...) y los de antes (meta.data.Conductor,
 * gameObjects.Character...).
 */
class NMVApi
{
	public static final CLASSES:Map<String, Dynamic> = [
		// estados y substates
		'funkin.states.PlayState' => states.PlayState,
		'meta.states.PlayState' => states.PlayState,
		'funkin.states.MainMenuState' => states.MainMenuState,
		'funkin.states.FreeplayState' => states.FreeplayState,
		'funkin.states.StoryMenuState' => states.StoryMenuState,
		'funkin.states.TitleState' => states.TitleState,
		'funkin.backend.MusicBeatState' => backend.MusicBeatState,
		'meta.states.MusicBeatState' => backend.MusicBeatState,
		'funkin.backend.MusicBeatSubstate' => backend.MusicBeatSubstate,
		'meta.states.substate.MusicBeatSubstate' => backend.MusicBeatSubstate,
		'funkin.states.substates.GameOverSubstate' => substates.GameOverSubstate,
		'meta.states.substate.GameOverSubstate' => substates.GameOverSubstate,
		'funkin.states.substates.PauseSubState' => substates.PauseSubState,
		// datos y utilidades
		'funkin.Paths' => backend.Paths,
		'meta.data.Paths' => backend.Paths,
		'funkin.Mods' => backend.Mods,
		'funkin.backend.Conductor' => NMVConductor,
		'funkin.data.Conductor' => NMVConductor,
		'meta.data.Conductor' => NMVConductor,
		'funkin.data.ClientPrefs' => NMVClientPrefs,
		'meta.data.ClientPrefs' => NMVClientPrefs,
		'funkin.utils.CoolUtil' => backend.CoolUtil,
		'meta.data.CoolUtil' => backend.CoolUtil,
		'funkin.backend.Difficulty' => backend.Difficulty,
		'funkin.data.WeekData' => backend.WeekData,
		'funkin.data.StageData' => backend.StageData,
		'funkin.data.Highscore' => backend.Highscore,
		'funkin.data.Song' => backend.Song,
		'funkin.data.Chart' => backend.Song,
		'meta.data.Song' => backend.Song,
		'funkin.input.Controls' => backend.Controls,
		'funkin.data.Controls' => backend.Controls,
		'meta.data.Controls' => backend.Controls,
		'funkin.scripting.ScriptConstants' => NMVScriptConstants,
		// objetos
		'funkin.objects.Character' => objects.Character,
		'funkin.objects.character.Character' => objects.Character,
		'gameObjects.Character' => objects.Character,
		'funkin.objects.BGSprite' => objects.BGSprite,
		'gameObjects.BGSprite' => objects.BGSprite,
		'funkin.objects.HealthIcon' => objects.HealthIcon,
		'gameObjects.HealthIcon' => objects.HealthIcon,
		'funkin.objects.Bar' => objects.Bar,
		'funkin.objects.Alphabet' => objects.Alphabet,
		'funkin.objects.note.Note' => objects.Note,
		'funkin.objects.Note' => objects.Note,
		'gameObjects.Note' => objects.Note,
		'funkin.objects.note.StrumNote' => objects.StrumNote,
		'funkin.objects.StrumNote' => objects.StrumNote,
		'gameObjects.StrumNote' => objects.StrumNote,
		'funkin.objects.note.NoteSplash' => objects.NoteSplash,
		'funkin.objects.NoteSplash' => objects.NoteSplash,
		'funkin.objects.FunkinSprite' => flixel.FlxSprite,
		'funkin.backend.FunkinCamera' => flixel.FlxCamera,
		'funkin.audio.FunkinSound' => flixel.sound.FlxSound,
		'funkin.backend.FunkinShader.FunkinRuntimeShader' => flixel.addons.display.FlxRuntimeShader,
	];

	/** La clase de Flux para el `import` de un script de NightmareVision, o null. */
	public static inline function resolveImport(path:String):Dynamic
		return CLASSES.get(path);
}

/** El Conductor de NightmareVision (static, con `crotchet` y `stepCrotchet`) sobre el de Psych. */
@:keep
class NMVConductor
{
	public static var ROWS_PER_BEAT:Int = 48;
	public static var BEATS_PER_MEASURE:Int = 4;
	public static var ROWS_PER_MEASURE:Int = 48 * 4;
	public static var MAX_NOTE_ROW:Int = 1 << 30;

	public static var bpm(get, set):Float;
	public static var crotchet(get, never):Float;
	public static var stepCrotchet(get, never):Float;
	public static var crochet(get, never):Float;
	public static var stepCrochet(get, never):Float;
	public static var songPosition(get, set):Float;
	public static var visualPosition(get, never):Float;
	public static var lastSongPos(get, never):Float;
	public static var offset(get, set):Float;
	public static var safeZoneOffset(get, never):Float;
	public static var bpmChangeMap(get, never):Array<backend.Conductor.BPMChangeEvent>;

	static function get_bpm():Float return Conductor.bpm;
	static function set_bpm(value:Float):Float return Conductor.bpm = value;
	static function get_crotchet():Float return Conductor.crochet;
	static function get_stepCrotchet():Float return Conductor.stepCrochet;
	static function get_crochet():Float return Conductor.crochet;
	static function get_stepCrochet():Float return Conductor.stepCrochet;
	static function get_songPosition():Float return Conductor.songPosition;
	static function set_songPosition(value:Float):Float return Conductor.songPosition = value;
	static function get_visualPosition():Float return Conductor.songPosition + ClientPrefs.data.videoOffset;
	static function get_lastSongPos():Float return Conductor.songPosition;
	static function get_offset():Float return Conductor.offset;
	static function set_offset(value:Float):Float return Conductor.offset = value;
	static function get_safeZoneOffset():Float return Conductor.safeZoneOffset;
	static function get_bpmChangeMap():Array<backend.Conductor.BPMChangeEvent> return Conductor.bpmChangeMap;

	public static function getCrotchetAtTime(time:Float):Float return Conductor.getCrotchetAtTime(time);
	public static function getBPMFromSeconds(time:Float):Dynamic return Conductor.getBPMFromSeconds(time);
	public static function getBPMFromStep(step:Float):Dynamic return Conductor.getBPMFromStep(step);
	public static function beatToSeconds(beat:Float):Float return Conductor.beatToSeconds(beat);
	public static function getStep(time:Float):Float return Conductor.getStep(time);
	public static function getStepRounded(time:Float):Float return Conductor.getStepRounded(time);
	public static function getBeat(time:Float):Float return Conductor.getBeat(time);
	public static function getBeatRounded(time:Float):Int return Conductor.getBeatRounded(time);
	public static function calculateCrotchet(bpm:Float):Float return Conductor.calculateCrochet(bpm);
	public static function calculateCrochet(bpm:Float):Float return Conductor.calculateCrochet(bpm);
	public static function mapBPMChanges(song:Dynamic):Void Conductor.mapBPMChanges(song);

	/** Los milisegundos desde el último cambio de BPM antes de `time`. */
	public static function timeSinceLastBPMChange(time:Float):Float
	{
		var last:Float = 0;
		for (change in Conductor.bpmChangeMap)
			if (change.songTime <= time)
				last = change.songTime;
		return time - last;
	}
}

/** Las opciones como las lee NightmareVision (`ClientPrefs.downScroll`), sobre las de Psych (`ClientPrefs.data`). */
@:keep
class NMVClientPrefs
{
	public static var data(get, never):backend.ClientPrefs.SaveVariables;
	public static var gameplaySettings(get, never):Map<String, Dynamic>;
	public static var downScroll(get, never):Bool;
	public static var middleScroll(get, never):Bool;
	public static var opponentStrums(get, never):Bool;
	public static var ghostTapping(get, never):Bool;
	public static var flashing(get, never):Bool;
	public static var camZooms(get, never):Bool;
	public static var lowQuality(get, never):Bool;
	public static var shaders(get, never):Bool;
	public static var globalAntialiasing(get, never):Bool;
	public static var gpuCaching(get, never):Bool;
	public static var framerate(get, never):Int;
	public static var hideHud(get, never):Bool;
	public static var showRatings(get, never):Bool;
	public static var scoreZoom(get, never):Bool;
	public static var healthBarAlpha(get, never):Float;
	public static var timeBarType(get, never):String;
	public static var noReset(get, never):Bool;
	public static var autoPause(get, never):Bool;
	public static var hitsoundVolume(get, never):Float;
	public static var noteOffset(get, never):Int;
	public static var ratingOffset(get, never):Int;
	public static var safeFrames(get, never):Float;
	public static var sickWindow(get, never):Float;
	public static var goodWindow(get, never):Float;
	public static var badWindow(get, never):Float;
	public static var comboOffset(get, never):Array<Int>;
	public static var noteSplashType(get, never):String;
	// las de NightmareVision que Psych no tiene
	public static var mechanics:Bool = true;
	public static var modcharts:Bool = true;
	public static var camFollowsCharacters:Bool = false;
	public static var useEpicRankings:Bool = false;
	public static var epicWindow:Float = 22.5;
	public static var streamedMusic:Bool = false;
	public static var inDevMode:Bool = false;
	public static var quants:Bool = false;
	public static var underlayType:String = 'None';
	public static var underlayOpacity:Float = 0;

	static function get_data() return ClientPrefs.data;
	static function get_gameplaySettings() return ClientPrefs.data.gameplaySettings;
	static function get_downScroll() return ClientPrefs.data.downScroll;
	static function get_middleScroll() return ClientPrefs.data.middleScroll;
	static function get_opponentStrums() return ClientPrefs.data.opponentStrums;
	static function get_ghostTapping() return ClientPrefs.data.ghostTapping;
	static function get_flashing() return ClientPrefs.data.flashing;
	static function get_camZooms() return ClientPrefs.data.camZooms;
	static function get_lowQuality() return ClientPrefs.data.lowQuality;
	static function get_shaders() return ClientPrefs.data.shaders;
	static function get_globalAntialiasing() return ClientPrefs.data.antialiasing;
	static function get_gpuCaching() return ClientPrefs.data.cacheOnGPU;
	static function get_framerate() return ClientPrefs.data.framerate;
	static function get_hideHud() return ClientPrefs.data.hideHud;
	static function get_showRatings() return !ClientPrefs.data.hideHud;
	static function get_scoreZoom() return ClientPrefs.data.scoreZoom;
	static function get_healthBarAlpha() return ClientPrefs.data.healthBarAlpha;
	static function get_timeBarType() return ClientPrefs.data.timeBarType;
	static function get_noReset() return ClientPrefs.data.noReset;
	static function get_autoPause() return ClientPrefs.data.autoPause;
	static function get_hitsoundVolume() return ClientPrefs.data.hitsoundVolume;
	static function get_noteOffset() return ClientPrefs.data.noteOffset;
	static function get_ratingOffset() return ClientPrefs.data.ratingOffset;
	static function get_safeFrames() return ClientPrefs.data.safeFrames;
	static function get_sickWindow() return ClientPrefs.data.sickWindow;
	static function get_goodWindow() return ClientPrefs.data.goodWindow;
	static function get_badWindow() return ClientPrefs.data.badWindow;
	static function get_comboOffset() return ClientPrefs.data.comboOffset;
	static function get_noteSplashType() return ClientPrefs.data.splashAlpha > 0 ? 'Both' : 'None';

	public static function getGameplaySetting(name:String, ?defaultValue:Dynamic):Dynamic
		return ClientPrefs.getGameplaySetting(name, defaultValue);
}

/** `ScriptConstants` de NightmareVision con los valores de Psych (Function_Stop...). */
@:keep
class NMVScriptConstants
{
	public static var STOP_FUNC:Dynamic = psychlua.LuaUtils.Function_Stop;
	public static var CONTINUE_FUNC:Dynamic = psychlua.LuaUtils.Function_Continue;
	public static var HALT_FUNC:Dynamic = psychlua.LuaUtils.Function_StopAll;
}

/**
 * El `stage` de los scripts de escenario de NightmareVision. Allá el escenario es un grupo donde después se
 * ponen los personajes: lo que se agrega con `stage.add()` queda atrás de ellos, igual que acá.
 */
@:keep
@:access(states.PlayState)
class NMVStage
{
	public var curStage(get, never):String;

	public function new() {}

	function get_curStage():String
		return PlayState.curStage;

	public function add(object:FlxBasic):FlxBasic
		return insertBehindCharacters(PlayState.instance, object);

	public function insert(position:Int, object:FlxBasic):FlxBasic
		return PlayState.instance != null ? PlayState.instance.insert(position, object) : null;

	public function remove(object:FlxBasic, splice:Bool = false):FlxBasic
		return PlayState.instance != null ? PlayState.instance.remove(object, splice) : null;

	/** Pone `object` justo atrás del primero de los personajes (gf, dad o bf); si no están, al final. */
	public static function insertBehindCharacters(game:PlayState, object:FlxBasic):FlxBasic
	{
		if (game == null)
			return FlxG.state.add(object);
		var index:Int = -1;
		for (group in [game.gfGroup, game.dadGroup, game.boyfriendGroup])
		{
			var i:Int = game.members.indexOf(group);
			if (i >= 0 && (index < 0 || i < index))
				index = i;
		}
		return index < 0 ? game.add(object) : game.insert(index, object);
	}
}
#end
