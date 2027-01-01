package flux.vslice.modules;

#if FLUX_VSLICE_SCRIPTS
import flux.vslice.api.Module;
import flux.vslice.api.ScriptEvent;
import flux.vslice.api.VSDialogue;
import flux.vslice.api.VSFunkinSprite;
import flux.vslice.api.VSLevel;
import flux.vslice.api.VSliceApi;
import flux.vslice.api.VSliceExtras;
import flux.vslice.api.VSliceGraphics;
import flux.vslice.api.VSliceOptions;
import flux.vslice.modules.VSliceProxies;

using StringTools;

/**
 * Qué clase de Flux/Psych usa cada `import funkin...` de un módulo .hxc.
 * Lo que no está aquí se busca normal (flixel.*, openfl.*, etc.) y si no
 * existe queda como VSMissing (el módulo carga igual y avisa en la consola).
 */
class VSliceTypes
{
	static var aliases:Map<String, Dynamic>;

	/** Clase de Flux/Psych -> su nombre en V-Slice (para ReflectUtil.getClassNameOf). */
	static var vsliceNames:Map<String, String>;

	/**
	 * El nombre que tendría la clase en V-Slice: "substates.PauseSubState" ->
	 * "funkin.play.PauseSubState" (los mods comparan con esos nombres).
	 */
	public static function vsliceClassName(cls:Dynamic):String
	{
		if (cls == null)
			return null;
		if (aliases == null)
			init();
		var name:String = Type.getClassName(cls);
		var vsliceName:String = vsliceNames.get(name);
		return vsliceName != null ? vsliceName : name;
	}

	/** Las clases que en V-Slice son scripts del juego base: los mods las usan sin importar nada. */
	static var globals:Map<String, Dynamic>;

	/**
	 * Una clase que un script usa sin importar, o null: las que en V-Slice son scripts del juego base (`new SpraycanAtlasSprite(0, 0)`)
	 * y, por su nombre corto, las que Flux conoce (un `_merge` usa los imports del script que cambia, y Flux no los tiene).
	 */
	public static function resolveGlobal(name:String):Dynamic
	{
		if (name == null || name.length < 3 || name.charAt(0) != name.charAt(0).toUpperCase() || FluxVSliceModules.classes.exists(name))
			return null; // si un mod trae la suya, va esa
		if (globals == null)
		{
			if (aliases == null)
				init();
			globals = [
				'SpraycanAtlasSprite' => VSSpraycan, #if FLUX_ANIMATE 'ABotAtlasSprite' => VSABotAtlasSprite, #end 'FlxSprite' => flixel.FlxSprite, 'FlxTween' => flixel.tweens.FlxTween, 'FlxEase' => flixel.tweens.FlxEase,
				'FlxTimer' => flixel.util.FlxTimer, 'FlxMath' => flixel.math.FlxMath, 'FlxText' => flixel.text.FlxText, 'FlxSound' => flixel.sound.FlxSound,
				'FlxGraphic' => flixel.graphics.FlxGraphic, 'FlxFlicker' => flixel.effects.FlxFlicker, 'FlxRuntimeShader' => flixel.addons.display.FlxRuntimeShader,
				'FlxSpriteGroup' => flixel.group.FlxSpriteGroup, 'FlxCamera' => flixel.FlxCamera, 'FlxObject' => flixel.FlxObject
			];
			for (path => type in aliases)
			{
				var short:String = path.substr(path.lastIndexOf('.') + 1);
				if (type != VSDataType && !globals.exists(short))
					globals.set(short, type);
			}
		}
		return globals.get(name);
	}

	public static function resolve(path:String):Dynamic
	{
		if (aliases == null)
			init();
		if (path == null)
			return null;
		var type:Dynamic = aliases.get(path);
		if (type != null)
			return type;
		// 0.9 movió algunas clases de paquete ("funkin.assets.Paths" es "funkin.Paths")
		if (path.startsWith('funkin.assets.'))
			return resolve('funkin.' + path.substr('funkin.assets.'.length));

		// "funkin.modding.events.ScriptEvent.HitNoteScriptEvent" -> "funkin.modding.events.HitNoteScriptEvent"
		var parts:Array<String> = path.split('.');
		if (parts.length > 2)
		{
			var module:String = parts[parts.length - 2];
			if (module.length > 0 && module.charAt(0) == module.charAt(0).toUpperCase())
			{
				parts.splice(parts.length - 2, 1);
				return aliases.get(parts.join('.'));
			}
		}
		return null;
	}

	/** `import funkin.modding.events.*;` -> todas las clases conocidas de ese paquete. */
	public static function expandStar(pack:String):Array<String>
	{
		if (aliases == null)
			init();
		var result:Array<String> = [];
		var prefix:String = pack + '.';
		for (key in aliases.keys())
			if (key.startsWith(prefix) && key.indexOf('.', prefix.length) < 0)
				result.push(key);
		return result;
	}

	/** Variables que todo módulo tiene sin importar nada (los "default imports" de V-Slice). */
	public static function applyGlobals(variables:Map<String, Dynamic>):Void
	{
		variables.set('Reflect', VSReflectUtil);
		var defaults:Map<String, Dynamic> = new Map<String, Dynamic>();
		defaults.set('Paths', VSPaths);
		defaults.set('Assets', VSAssets);
		defaults.set('Preferences', VSPreferences);
		defaults.set('Constants', VSConstants);
		defaults.set('FlxG', flixel.FlxG);
		for (name => type in defaults)
			if (!variables.exists(name))
				variables.set(name, type);
	}

	static function init():Void
	{
		aliases = new Map<String, Dynamic>();
		vsliceNames = new Map<String, String>();
		var add = function(names:Array<String>, type:Dynamic)
		{
			for (name in names)
			{
				aliases.set(name, type);
				if (name.startsWith('funkin.') && Std.isOfType(type, Class))
				{
					var className:String = Type.getClassName(type);
					// solo las de Psych y Flux (las de Flixel se llaman igual en V-Slice)
					if (className != null && !className.startsWith('funkin.') && !className.startsWith('flixel.') && !vsliceNames.exists(className))
						vsliceNames.set(className, name);
				}
			}
		}

		// Polymod cambia Reflect por ReflectUtil
		add(['Reflect', 'funkin.util.ReflectUtil'], VSReflectUtil);

		// clases estándar (así "import Math;" funciona igual en todas las plataformas)
		add(['Math'], Math);
		add(['Std'], Std);
		add(['StringTools'], StringTools);
		add(['Type'], Type);
		add(['Lambda'], Lambda);
		add(['Date'], Date);
		add(['DateTools'], DateTools);
		add(['haxe.Json'], haxe.Json);
		add(['haxe.ds.StringMap'], haxe.ds.StringMap);
		add(['haxe.ds.IntMap'], haxe.ds.IntMap);
		add(['haxe.ds.ObjectMap'], haxe.ds.ObjectMap);

		// --- módulos y eventos ---
		add(['funkin.modding.module.Module', 'funkin.modding.module.ScriptedModule'], Module);
		add(['funkin.play.event.SongEvent', 'funkin.play.event.ScriptedSongEvent'], flux.vslice.api.SongEvent);
		add(['funkin.data.event.SongEventRegistry'], flux.vslice.api.SongEvent.VSSongEventRegistry);
		add(['funkin.data.stage.StageRegistry'], VSStageRegistry);
		add(['funkin.modding.PolymodErrorHandler'], VSPolymodErrorHandler);
		add(['funkin.play.notes.notekind.NoteKind', 'funkin.play.notes.notekind.ScriptedNoteKind'], flux.vslice.api.NoteKind);
		add(['funkin.play.notes.notekind.NoteKindManager'], flux.vslice.api.NoteKind.VSNoteKindManager);
		add(['funkin.modding.module.ModuleHandler'], VSModuleHandler);
		add(['funkin.modding.ModStore'], VSModStore);
		add(['funkin.modding.events.ScriptEventDispatcher'], VSScriptEventDispatcher);
		add(['funkin.modding.events.ScriptEvent'], ScriptEvent);
		add(['funkin.modding.events.ScriptEventType'], ScriptEventType);
		add(['funkin.modding.events.UpdateScriptEvent'], UpdateScriptEvent);
		add(['funkin.modding.events.NoteScriptEvent'], NoteScriptEvent);
		add(['funkin.modding.events.HitNoteScriptEvent'], HitNoteScriptEvent);
		add(['funkin.modding.events.HoldNoteScriptEvent'], HoldNoteScriptEvent);
		add(['funkin.modding.events.GhostMissNoteScriptEvent'], GhostMissNoteScriptEvent);
		add(['funkin.modding.events.SongEventScriptEvent'], SongEventScriptEvent);
		add(['funkin.modding.events.SongTimeScriptEvent'], SongTimeScriptEvent);
		add(['funkin.modding.events.CountdownScriptEvent'], CountdownScriptEvent);
		add(['funkin.modding.events.SongLoadScriptEvent'], SongLoadScriptEvent);
		add(['funkin.modding.events.StateChangeScriptEvent'], StateChangeScriptEvent);
		add(['funkin.modding.events.SubStateScriptEvent'], SubStateScriptEvent);
		add(['funkin.modding.events.FocusScriptEvent'], FocusScriptEvent);
		add(['funkin.modding.events.PauseScriptEvent'], PauseScriptEvent);
		add(['funkin.modding.events.SongRetryEvent'], SongRetryEvent);
		add(['funkin.play.Countdown.CountdownStep', 'funkin.play.CountdownStep'], CountdownStep);
		add(['funkin.modding.events.DialogueScriptEvent'], DialogueScriptEvent);

		// --- conversaciones ---
		add(['funkin.play.cutscene.dialogue.Conversation', 'funkin.play.cutscene.dialogue.ScriptedConversation'], VSConversation);
		add(['funkin.play.cutscene.dialogue.DialogueBox', 'funkin.play.cutscene.dialogue.ScriptedDialogueBox'], VSDialogueBox);
		add(['funkin.play.cutscene.dialogue.Speaker', 'funkin.play.cutscene.dialogue.ScriptedSpeaker'], VSSpeaker);
		add(['funkin.data.dialogue.ConversationRegistry', 'funkin.data.dialogue.conversation.ConversationRegistry'], VSConversationRegistry);
		add(['funkin.data.dialogue.DialogueBoxRegistry', 'funkin.data.dialogue.dialoguebox.DialogueBoxRegistry'], VSDialogueBoxRegistry);
		add(['funkin.data.dialogue.SpeakerRegistry', 'funkin.data.dialogue.speaker.SpeakerRegistry'], VSSpeakerRegistry);

		// --- juego (Psych) ---
		add(['funkin.play.PlayState'], states.PlayState);
		add(['funkin.play.PauseSubState'], substates.PauseSubState);
		add(['funkin.play.GameOverSubState'], VSGameOverSubState);
		vsliceNames.set('substates.GameOverSubstate', 'funkin.play.GameOverSubState');
		add(['funkin.play.Countdown'], VSCountdown);
		add(['funkin.play.cutscene.VideoCutscene'], VSVideoCutscene);
		add(['funkin.play.cutscene.CutsceneType', 'funkin.play.cutscene.VideoCutscene.CutsceneType'], VSCutsceneType);
		add(['funkin.play.PlayStatePlaylist'], VSPlayStatePlaylist);
		add(['funkin.play.scoring.Scoring'], VSScoring);
		add(['funkin.play.notes.NoteSprite'], objects.Note);
		add(['funkin.play.notes.StrumlineNote'], objects.StrumNote);
		add(['funkin.play.notes.Strumline'], VSStrumline);
		add([
			'funkin.play.character.BaseCharacter',
			'funkin.play.character.SparrowCharacter',
			'funkin.play.character.MultiSparrowCharacter',
			'funkin.play.character.PackerCharacter',
			'funkin.play.character.AnimateAtlasCharacter',
			'funkin.play.character.MultiAnimateAtlasCharacter'
		], objects.Character);
		add([
			'funkin.play.character.CharacterDataParser',
			'funkin.data.character.CharacterDataParser',
			'funkin.data.character.CharacterData.CharacterDataParser'
		], VSCharacterDataParser);
		add(['funkin.play.components.HealthIcon'], objects.HealthIcon);
		add(['funkin.play.character.CharacterType', 'funkin.play.character.BaseCharacter.CharacterType'], VSCharacterType);
		add(['funkin.data.song.SongData.SongEventData', 'funkin.data.song.SongEventData'], VSSongEventData);
		add(['funkin.play.stage.Stage'], VSStage);
		add(['funkin.play.stage.StageProp'], flux.vslice.VSliceProp);
		add(['funkin.play.stage.Bopper'], VSBopper);
		add(['funkin.play.song.Song'], VSSong);
		add(['funkin.audio.VoicesGroup'], VSVoices);
		add(['funkin.Conductor'], VSConductor);
		add(['funkin.Highscore', 'funkin.save.Highscore'], VSHighscore);
		add(['funkin.save.Save'], VSSave);
		add(['funkin.Paths', 'funkin.graphics.Paths'], VSPaths);
		// En V-Slice, Polymod pone los archivos de los mods en Assets: aquí se leen del disco
		add(['funkin.Assets', 'openfl.utils.Assets', 'openfl.Assets', 'lime.utils.Assets'], VSAssets);
		add(['funkin.Preferences'], VSPreferences);
		add(['funkin.util.Constants'], VSConstants);
		add(['funkin.graphics.FunkinSprite'], VSFunkinSprite);
		add(['funkin.FunkinMemory'], VSFunkinMemory);
		add(['funkin.util.FlxTweenUtil'], VSFlxTweenUtil);
		add(['flixel.util.FlxColor'], VSFlxColor); // un abstract: el script no lo puede usar directo
		add(['flixel.input.keyboard.FlxKey'], VSFlxKey); // también abstracts
		add(['flixel.input.FlxInput.FlxInputState', 'flixel.input.FlxInputState'], VSFlxInputState);
		add(['funkin.input.PreciseInputManager'], VSPreciseInputManager);
		add(['funkin.graphics.shaders.HSVShader'], flux.vslice.api.VSHSVShader);
		add(['funkin.graphics.shaders.AdjustColorShader'], VSAdjustColorShader);
		add(['funkin.graphics.shaders.RuntimeRainShader'], shaders.RainShader);
		add(['funkin.graphics.shaders.DropShadowShader'], VSDropShadowShader);
		add(['funkin.graphics.shaders.TextureSwap'], VSTextureSwap);
		add(['funkin.graphics.shaders.WiggleEffectRuntime', 'funkin.graphics.shaders.WiggleEffect'], VSWiggleEffectRuntime);
		add([
			'funkin.graphics.shaders.WiggleEffectType',
			'funkin.graphics.shaders.WiggleEffectRuntime.WiggleEffectType'
		], VSWiggleEffectType);
		add(['funkin.graphics.shaders.GaussianBlurShader'], VSGaussianBlurShader);
		add(['funkin.audio.visualize.ABotVis'], VSABotVis);
		#if FLUX_ANIMATE
		add(['funkin.graphics.adobeanimate.FlxAtlasSprite'], VSFlxAtlasSprite);
		#end
		add(['funkin.effects.RetroCameraFade'], VSRetroCameraFade);
		add(['funkin.effects.IntervalShake'], VSIntervalShake);
		add(['funkin.effects.FunkTrail'], VSFunkTrail);
		add(['funkin.util.Sequence', 'funkin.util.TimerUtil.Sequence'], VSSequence);
		add(['funkin.data.song.SongRegistry'], VSSongRegistry);

		// --- utilidades ---
		add(['funkin.util.SortUtil'], VSSortUtil);
		add(['funkin.util.MathUtil'], VSMathUtil);
		add(['funkin.util.HapticUtil'], VSHapticUtil);
		add(['funkin.util.TouchUtil'], VSTouchUtil);
		add(['funkin.mobile.input.ControlsHandler'], VSControlsHandler);
		add(['funkin.ui.FullScreenScaleMode'], VSFullScreenScaleMode);
		// tipos de datos que solo se usan en anotaciones (así no avisa que faltan)
		add([
			'funkin.data.stage.StageData',
			'funkin.data.event.SongEventSchema',
			'funkin.data.event.SongEventData',
			'funkin.data.story.level.LevelData',
			'funkin.data.song.SongData',
			'funkin.data.song.SongData.SongNoteData',
			'funkin.data.song.SongData.SongMetadata',
			'funkin.data.character.CharacterData',
			'funkin.play.song.Song.SongDifficulty',
			'funkin.play.event.SongEvent.SongEventParams',
			'funkin.data.stage.StageData.StageDataCharacter',
			'funkin.play.notes.NoteDirection',
			'funkin.play.notes.SustainTrail'
		], VSDataType);
		add(['funkin.graphics.FunkinCamera'], flixel.FlxCamera);
		add(['funkin.audio.FunkinSound'], VSFunkinSound);
		add(['funkin.ui.MusicBeatState'], backend.MusicBeatState);
		add(['funkin.ui.MusicBeatSubState'], backend.MusicBeatSubstate);
		add(['funkin.ui.title.TitleState'], states.TitleState);
		add(['funkin.ui.mainmenu.MainMenuState'], states.MainMenuState);
		add(['funkin.ui.story.StoryMenuState'], states.StoryMenuState);
		add(['funkin.ui.freeplay.FreeplayState'], states.FreeplayState);
		add(['funkin.ui.credits.CreditsState'], states.CreditsState);
		add(['funkin.ui.credits.CreditsDataHandler'], VSCreditsDataHandler);
		add(['funkin.ui.story.Level', 'funkin.ui.story.ScriptedLevel'], VSLevel);
		add(['funkin.ui.story.LevelProp'], flux.vslice.VSliceProp);
		add(['funkin.data.story.level.LevelRegistry'], VSLevelRegistry);
		// --- el menú de opciones: lo que agregan los módulos sale en Opciones > V-Slice Mods ---
		add(['funkin.ui.options.OptionsState'], options.OptionsState);
		add(['funkin.ui.options.PreferencesMenu'], VSPreferencesMenu);
		add(['funkin.ui.options.OptionsState.OptionsMenu', 'funkin.ui.options.OptionsMenu'], VSOptionsMenu);
		add(['funkin.ui.Page', 'funkin.ui.options.OptionsState.Page'], VSPage);
		add(['funkin.ui.Codex'], VSCodex);
		add(['funkin.ui.TextMenuList'], VSTextMenuList);
		add(['funkin.ui.TextMenuList.TextMenuItem', 'funkin.ui.TextMenuItem'], VSMenuItem);
		add([
			'funkin.ui.options.items.CheckboxPreferenceItem',
			'funkin.ui.options.items.NumberPreferenceItem',
			'funkin.ui.options.items.EnumPreferenceItem',
			'funkin.ui.AtlasText',
			'funkin.ui.AtlasText.AtlasFont'
		], VSDataType);
	}
}
#end
