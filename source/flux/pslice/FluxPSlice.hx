package flux.pslice;

#if FLUX_PSLICE
import flixel.FlxState;
import flux.pslice.PSliceClasses;
#if FLUX_VSLICE_SCRIPTS
import flux.vslice.api.VSFunkinSprite;
import flux.vslice.api.VSliceApi;
import flux.vslice.api.VSliceExtras;
import flux.vslice.api.VSliceGraphics;
#end

/**
 * Compatibilidad con los mods hechos para P-Slice
 * (https://github.com/Psych-Slice/P-Slice, de Mikolka9144, licencia Apache 2.0).
 *
 * - API de Lua de P-Slice (`mikolka/stages/EventLoader.hx`): versionPS, markAsPicoCapable,
 *   changeTransStickers, getFreeplayCharacter y setFreeplayCharacter, y las de celular (PSliceMobile).
 * - Las clases que los mods usan por nombre (`mikolka.vslice.StickerSubState` en
 *   setPropertyFromClass o en un import de HScript): ver CLASSES y PSliceClasses.
 * - El `metadata.json` de las canciones: Erect y Nightmare aparte, instrumentales... (PSliceMeta).
 * - Los escenarios y personajes que P-Slice trae y Flux no: va el más parecido (`fixSong`).
 * - La transición con stickers al salir de una canción, si el mod la usa.
 * - Los eventos de chart de P-Slice (PSliceEvents) y la Nene con ABot (PicoCapableStage).
 */
class FluxPSlice
{
	/** La versión de P-Slice cuya API tiene Flux (`versionPS` en Lua). */
	public static inline var VERSION:String = '3.4.2';

	/** Clases de P-Slice -> las de Flux. */
	public static final CLASSES:Map<String, Dynamic> = [
		'mikolka.vslice.StickerSubState' => StickerSubState,
		'mikolka.stages.scripts.PicoCapableStage' => PicoCapableStage,
		'mikolka.stages.objects.ABotPixel' => ABotPixel,
		'mikolka.vslice.freeplay.FreeplayState' => states.FreeplayState,
		'mikolka.vslice.ui.StoryMenuState' => states.StoryMenuState,
		'mikolka.vslice.ui.MainMenuState' => states.MainMenuState,
		'mikolka.stages.cutscenes.dialogueBox.DialogueBoxPsych' => cutscenes.DialogueBoxPsych,
		'mikolka.stages.cutscenes.VideoCutscene' => PSliceVideo,
		'mikolka.vslice.components.crash.UserErrorSubstate' => PSliceError,
		'mikolka.funkin.custom.NativeFileSystem' => PSliceFiles,
		'mikolka.compatibility.ModsHelper' => PSliceMods,
		'mikolka.compatibility.VsliceOptions' => PSliceOptions,
		'mobile.backend.TouchUtil' => PSliceTouch,
		'mobile.backend.StorageUtil' => PSliceStorage,
		#if FLUX_VSLICE_SCRIPTS
		// P-Slice las trae de V-Slice: van las que Flux tiene para los módulos .hxc
		'mikolka.funkin.FlxAtlasSprite' => VSFlxAtlasSprite,
		'mikolka.funkin.FunkinSprite' => VSFunkinSprite,
		'mikolka.funkin.IntervalShake' => VSIntervalShake,
		'mikolka.funkin.FunkinSound' => VSFunkinSound,
		'mikolka.funkin.Constants' => VSConstants,
		'mikolka.funkin.utils.MathUtil' => VSMathUtil,
		#end
	];

	public static function init():Void
	{
		for (name => cls in CLASSES)
		{
			#if HSCRIPT_ALLOWED
			crowplexus.iris.Iris.addProxyImport(name, cls);
			#end
			flux.scripting.FluxLuaCompat.aliases.set(name, cls);
		}
	}

	#if LUA_ALLOWED
	public static function implement(funk:psychlua.FunkinLua):Void
	{
		var lua:llua.State = funk.lua;
		funk.set('versionPS', VERSION);
		llua.Lua.Lua_helper.add_callback(lua, 'markAsPicoCapable', function(?force:Bool = false) {
			new PicoCapableStage(force == true);
		});
		llua.Lua.Lua_helper.add_callback(lua, 'changeTransStickers', function(?stickerSet:String = null, ?stickerPack:String = null) {
			// "null" o vacío: no cambia ese valor
			if (stickerSet != null && stickerSet != '' && stickerSet != 'null')
				StickerSubState.STICKER_SET = stickerSet;
			if (stickerPack != null && stickerPack != '' && stickerPack != 'null')
				StickerSubState.STICKER_PACK = stickerPack;
		});
		llua.Lua.Lua_helper.add_callback(lua, 'getFreeplayCharacter', function() {
			return freeplayCharacter;
		});
		llua.Lua.Lua_helper.add_callback(lua, 'setFreeplayCharacter', function(character:String, ?modded:Bool = false) {
			setFreeplayCharacter(character, modded == true ? Mods.currentModDirectory : '');
		});
		PSliceMobile.implement(funk);
	}
	#end

	/**
	 * Los escenarios Erect y los personajes del juego base que P-Slice trae y Flux no: si el mod tampoco los incluye, va el que
	 * más se parece (`limoRideErect` -> `limo`, `pico-player` -> `pico-playable`).
	 */
	public static function fixSong(song:backend.Song.SwagSong):Void
	{
		#if FLUX_VSLICE
		if (song == null)
			return;
		if (song.stage == 'schoolPico' && !Paths.fileExists('stages/schoolPico.json', TEXT))
			song.stage = 'school';
		song.stage = flux.vslice.FluxVSliceStage.available(song.stage);
		song.player1 = flux.vslice.FluxVSliceCharacters.available(song.player1);
		song.player2 = flux.vslice.FluxVSliceCharacters.available(song.player2);
		song.gfVersion = flux.vslice.FluxVSliceCharacters.available(song.gfVersion);
		#end
	}

	/** El personaje de Freeplay elegido (como en P-Slice; el Freeplay de V-Slice lo va a usar). */
	public static var freeplayCharacter(get, never):String;

	/** El mod del personaje de Freeplay ('' si es de los que trae el juego). */
	public static var freeplayCharacterMod(get, never):String;

	static function get_freeplayCharacter():String
	{
		var saved:Dynamic = FlxG.save.data.fluxFreeplayCharacter;
		return (saved != null && saved.char_name != null) ? saved.char_name : 'bf';
	}

	static function get_freeplayCharacterMod():String
	{
		var saved:Dynamic = FlxG.save.data.fluxFreeplayCharacter;
		return (saved != null && saved.mod_dir != null) ? saved.mod_dir : '';
	}

	public static function setFreeplayCharacter(character:String, ?modDirectory:String = ''):Void
	{
		FlxG.save.data.fluxFreeplayCharacter = {mod_dir: modDirectory == null ? '' : modDirectory, char_name: character};
		FlxG.save.flush();
	}

	/**
	 * Para la pausa y el final de la canción: si el mod usa los stickers de P-Slice
	 * (changeTransStickers, StickerSubState.STICKER_SET o una carpeta images/transitionSwag),
	 * los stickers tapan la pantalla y después se va al menú de semanas o a Freeplay.
	 * false si no hay stickers: la transición de siempre.
	 */
	public static function stickersToMenu(parent:FlxState):Bool
	{
		if (!wantsStickers() || StickerSubState.currentInfo() == null)
		{
			StickerSubState.reset();
			return false;
		}
		var story:Bool = PlayState.isStoryMode;
		parent.openSubState(new StickerSubState(null, function(_) {
			FlxG.sound.playMusic(Paths.music('freakyMenu'));
			return story ? new states.StoryMenuState() : new states.FreeplayState();
		}));
		return true;
	}

	static function wantsStickers():Bool
	{
		if (StickerSubState.requested)
			return true;
		#if MODS_ALLOWED
		var mod:String = Mods.currentModDirectory;
		if (mod != null && mod.length > 0 && sys.FileSystem.exists(Paths.mods('$mod/images/transitionSwag')))
			return true;
		#end
		return false;
	}
}
#end
