package flux.pslice;

#if FLUX_PSLICE
import flixel.FlxState;

/**
 * Compatibilidad con los mods hechos para P-Slice
 * (https://github.com/Psych-Slice/P-Slice, de Mikolka9144, licencia Apache 2.0).
 *
 * - API de Lua de P-Slice (`mikolka/stages/EventLoader.hx`): versionPS, markAsPicoCapable,
 *   changeTransStickers, getFreeplayCharacter y setFreeplayCharacter.
 * - Las clases que los mods usan por nombre (`mikolka.vslice.StickerSubState` en
 *   setPropertyFromClass o en un import de HScript).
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
	}
	#end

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
