package flux.nightmarevision;

#if (FLUX_NIGHTMAREVISION && HSCRIPT_ALLOWED)
import flixel.FlxBasic;
import flixel.util.FlxAxes;
import haxe.io.Path;
import psychlua.HScript;
import psychlua.LuaUtils;
import flux.nightmarevision.NMVApi;

using StringTools;

/** Qué es un script de NightmareVision, según la carpeta de donde salió. */
enum abstract NMVScriptKind(Int)
{
	var GLOBAL;
	var STAGE;
	var CHARACTER;
	var EVENT;
	var NOTETYPE;
}

typedef NMVScriptInfo =
{
	var mod:String;
	var kind:NMVScriptKind;
	var name:String;
}

/**
 * Flux Engine: los scripts .hx de los mods de NightmareVision en el HScript de Psych (Iris).
 *
 * Al cargar uno (PlayState.initHScript llama a scriptLoaded, antes del onCreate de Psych):
 * - Tiene las clases y valores que NightmareVision pone en todos sus scripts (Conductor con
 *   stepCrotchet, ClientPrefs.downScroll, BlendMode, FlxBackdrop, songName...), sin pisar lo que el
 *   script ya definió. Los `import` de las clases de NightmareVision van a las de Flux (NMVApi.CLASSES).
 * - Se llama `onLoad()`, como en NightmareVision.
 * - Escenarios: `add()` mientras carga el escenario pone las cosas atrás de los personajes (en
 *   NightmareVision el escenario se arma antes que ellos) y hay un `stage`. Personajes: `parent` es el
 *   personaje. Eventos (data/events/): `onTrigger(v1, v2)` cuando pasa el evento, y `onFirstPush`,
 *   `onPush` y `offsetStrumTime` con cada evento de la canción. Tipos de nota (data/notetypes/):
 *   `hit(note, campo)`, `spawnNote(note)` y `postSpawnNote(note)` solo con las notas de su tipo.
 * - goodNoteHit, opponentNoteHit y noteMiss reciben (nota, campo) como en NightmareVision (campo 0 = el
 *   jugador, 1 = el oponente), y onCountdownTick(número).
 *
 * Lo que es solo de NightmareVision (modificadores de su modchart, PlayField, NoteSkin, flixel-animate,
 * zIndex...) no está.
 */
@:access(states.PlayState)
class NMVScripts
{
	static var songScripts:Null<NMVSongScripts> = null;

	public static function init():Void
	{
		for (name => cls in NMVApi.CLASSES)
			crowplexus.iris.Iris.addProxyImport(name, cls);
	}

	/** Si `file` es un script de un mod de NightmareVision: su mod, qué clase de script es y su nombre. */
	public static function infoOf(file:String):Null<NMVScriptInfo>
	{
		#if MODS_ALLOWED
		if (file == null)
			return null;
		var path:String = file.replace('\\', '/');
		var root:String = Paths.mods();
		var start:Int = path.indexOf(root);
		if (start != 0 && (start < 0 || path.charAt(start - 1) != '/'))
			return null;
		var rest:String = path.substr(start + root.length);
		var slash:Int = rest.indexOf('/');
		if (slash <= 0)
			return null;
		var mod:String = rest.substr(0, slash);
		if (!FluxNightmareVision.isMod(mod))
			return null;

		var parts:Array<String> = rest.substr(slash + 1).split('/');
		var lower:Array<String> = [for (part in parts) part.toLowerCase()];
		var name:String = Path.withoutExtension(parts[parts.length - 1]);
		function under(folder:String):Bool
		{
			var folderParts:Array<String> = folder.split('/');
			if (lower.length <= folderParts.length)
				return false;
			for (i in 0...folderParts.length)
				if (lower[i] != folderParts[i])
					return false;
			return true;
		}

		var kind:NMVScriptKind = GLOBAL;
		if (under('data/stages') || under('stages'))
		{
			kind = STAGE;
			// data/stages/<escenario>/script.hx
			if (name.toLowerCase() == 'script' && parts.length >= 2)
				name = parts[parts.length - 2];
		}
		else if (under('data/characters') || under('characters'))
			kind = CHARACTER;
		else if (under('data/events') || under('events') || under('custom_events'))
			kind = EVENT;
		else if (under('data/notetypes') || under('notetypes') || under('custom_notetypes'))
			kind = NOTETYPE;
		return {mod: mod, kind: kind, name: name};
		#else
		return null;
		#end
	}

	/** Lo llama PlayState.initHScript con cada .hx recién cargado, antes de su onCreate. */
	public static function scriptLoaded(script:HScript, file:String):Void
	{
		if (script == null)
			return;
		var info:Null<NMVScriptInfo> = infoOf(file);
		if (info == null)
			return;

		var game:PlayState = PlayState.instance;
		preset(script, info);
		switch (info.kind)
		{
			case STAGE:
				script.set('add', addToStage);
				script.set('stage', new NMVStage());
			case CHARACTER:
				var character:objects.Character = characterNamed(game, info.name);
				if (character != null)
					script.set('parent', character);
			case EVENT:
				if (game != null)
				{
					var list:Array<HScript> = registry(game).events.get(info.name);
					if (list == null)
						registry(game).events.set(info.name, list = []);
					list.push(script);
				}
			default:
		}
		adaptCallbacks(script, info);

		if (functionOf(script, 'onLoad') != null)
			script.call('onLoad');
		if (info.kind == EVENT && game != null)
			pushEvents(game, script, info.name);
	}

	/** Lo llama PlayState.triggerEvent: el `onTrigger(v1, v2)` de los scripts de ese evento. */
	public static function triggerEvent(game:PlayState, eventName:String, value1:String, value2:String):Void
	{
		if (songScripts == null || songScripts.game != game)
			return;
		var list:Array<HScript> = songScripts.events.get(eventName);
		if (list == null)
			return;
		for (script in list)
			if (functionOf(script, 'onTrigger') != null)
				script.call('onTrigger', [value1, value2]);
	}

	static function registry(game:PlayState):NMVSongScripts
	{
		if (songScripts == null || songScripts.game != game)
			songScripts = {game: game, events: new Map()};
		return songScripts;
	}

	/** Las clases y valores que NightmareVision pone en sus scripts, sin pisar las variables del script. */
	static function preset(script:HScript, info:NMVScriptInfo):Void
	{
		inline function add(name:String, value:Dynamic)
			script.set(name, value, false);

		// estas dos sí se cambian: las de Psych tienen otros nombres (y las de acá también tienen los de Psych)
		script.set('Conductor', NMVConductor);
		script.set('ClientPrefs', NMVClientPrefs);

		add('ScriptConstants', NMVScriptConstants);
		add('Function_Halt', LuaUtils.Function_StopAll);
		add('StringMap', haxe.ds.StringMap);
		add('IntMap', haxe.ds.IntMap);
		add('ObjectMap', haxe.ds.ObjectMap);
		add('Assets', lime.utils.Assets);
		add('OpenFlAssets', openfl.utils.Assets);
		add('FlxSound', flixel.sound.FlxSound);
		add('FunkinSound', flixel.sound.FlxSound);
		add('FlxFlicker', flixel.effects.FlxFlicker);
		add('FlxSpriteUtil', flixel.util.FlxSpriteUtil);
		add('FlxBackdrop', flixel.addons.display.FlxBackdrop);
		add('FlxTiledSprite', flixel.addons.display.FlxTiledSprite);
		add('FlxPoint', flixel.math.FlxPoint.FlxBasePoint);
		add('FlxTypedGroup', flixel.group.FlxGroup.FlxTypedGroup);
		add('FlxSpriteGroup', flixel.group.FlxSpriteGroup.FlxTypedSpriteGroup);
		add('FlxEmitter', flixel.effects.particles.FlxEmitter.FlxTypedEmitter);
		add('FlxCameraFollowStyle', flixel.FlxCamera.FlxCameraFollowStyle);
		add('FlxTextBorderStyle', flixel.text.FlxText.FlxTextBorderStyle);
		add('FlxBarFillDirection', flixel.ui.FlxBar.FlxBarFillDirection);
		add('FlxTextAlign', {LEFT: 'left', CENTER: 'center', RIGHT: 'right', JUSTIFY: 'justify'});
		add('FlxAxes', {X: FlxAxes.X, Y: FlxAxes.Y, XY: FlxAxes.XY, NONE: FlxAxes.NONE});
		add('BlendMode', blendModes());
		add('Controls', backend.Controls);
		add('MusicBeatState', backend.MusicBeatState);
		add('CoolUtil', backend.CoolUtil);
		add('StageData', backend.StageData);
		add('GameOverSubstate', substates.GameOverSubstate);
		add('Bar', objects.Bar);
		add('HealthIcon', objects.HealthIcon);
		add('NoteSplash', objects.NoteSplash);
		add('BGSprite', objects.BGSprite);
		add('StrumNote', objects.StrumNote);
		add('FunkinSprite', flixel.FlxSprite);
		add('curBpm', Conductor.bpm);
		add('crotchet', Conductor.crochet);
		add('stepCrotchet', Conductor.stepCrochet);
		add('modFolder', info.mod);
		add('inGameOver', false);
		var song:backend.Song.SwagSong = PlayState.SONG;
		if (song != null)
		{
			add('inPlaystate', true);
			add('bpm', song.bpm);
			add('scrollSpeed', song.speed);
			add('songName', song.song);
			add('isStoryMode', PlayState.isStoryMode);
			add('difficulty', PlayState.storyDifficulty);
			add('weekRaw', PlayState.storyWeek);
			add('seenCutscene', PlayState.seenCutscene);
		}
	}

	/**
	 * Los callbacks que NightmareVision llama con otros argumentos que Psych: se envuelven para que el
	 * script los reciba como en NightmareVision.
	 */
	static function adaptCallbacks(script:HScript, info:NMVScriptInfo):Void
	{
		// goodNoteHit(nota, campo), opponentNoteHit(nota, campo), noteMiss(nota, campo); campo 0 = jugador, 1 = oponente.
		// En los tipos de nota, hit(nota, campo) antes, solo con las notas de su tipo.
		for (callback in ['goodNoteHitPre', 'goodNoteHit', 'opponentNoteHitPre', 'opponentNoteHit', 'noteMiss'])
		{
			var field:Int = callback.startsWith('opponent') ? 1 : 0;
			var own:Bool = info.kind == NOTETYPE && (callback == 'goodNoteHit' || callback == 'opponentNoteHit');
			var original:Dynamic = functionOf(script, callback);
			if (original == null && !own)
				continue;
			script.set(callback, Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic {
				var note:Dynamic = args.length > 0 ? args[0] : null;
				var nmvArgs:Array<Dynamic> = [note, field];
				if (own && note != null && note.noteType == info.name && functionOf(script, 'hit') != null)
					script.call('hit', nmvArgs);
				return original != null ? Reflect.callMethod(null, original, nmvArgs) : null;
			}));
		}

		// onCountdownTick(número): Psych manda (tick, número)
		var countdown:Dynamic = functionOf(script, 'onCountdownTick');
		if (countdown != null)
			script.set('onCountdownTick', Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic {
				var counter:Dynamic = args.length > 1 ? args[1] : (args.length > 0 ? args[0] : 0);
				return Reflect.callMethod(null, countdown, [counter]);
			}));

		// tipos de nota: spawnNote(nota) y postSpawnNote(nota) cuando aparece una nota de su tipo
		if (info.kind == NOTETYPE && (functionOf(script, 'spawnNote') != null || functionOf(script, 'postSpawnNote') != null))
		{
			var spawned:Dynamic = functionOf(script, 'onSpawnNote');
			script.set('onSpawnNote', Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic {
				var note:Dynamic = args.length > 0 ? args[0] : null;
				if (note != null && note.noteType == info.name)
				{
					if (functionOf(script, 'spawnNote') != null)
						script.call('spawnNote', [note]);
					if (functionOf(script, 'postSpawnNote') != null)
						script.call('postSpawnNote', [note]);
				}
				return spawned != null ? Reflect.callMethod(null, spawned, args) : null;
			}));
		}
	}

	/** onFirstPush(evento) y onPush(evento) con cada evento de la canción, y offsetStrumTime (ms de adelanto). */
	static function pushEvents(game:PlayState, script:HScript, eventName:String):Void
	{
		if (game.eventNotes == null)
			return;
		var first:Bool = true;
		var moved:Bool = false;
		for (event in game.eventNotes)
		{
			if (event.event != eventName)
				continue;
			if (first && functionOf(script, 'onFirstPush') != null)
				script.call('onFirstPush', [event]);
			first = false;
			if (functionOf(script, 'onPush') != null)
				script.call('onPush', [event]);
			if (functionOf(script, 'offsetStrumTime') != null)
			{
				var result:Dynamic = script.call('offsetStrumTime', [event]);
				var early:Float = result != null ? Std.parseFloat(Std.string(result.returnValue)) : 0;
				if (!Math.isNaN(early) && early != 0)
				{
					event.strumTime -= early;
					moved = true;
				}
			}
		}
		if (moved)
			game.eventNotes.sort(PlayState.sortByTime);
	}

	/** `add()` de los scripts de escenario: mientras se arma la canción, atrás de los personajes. */
	static function addToStage(object:FlxBasic):FlxBasic
	{
		var game:PlayState = PlayState.instance;
		if (game == null || game.generatedMusic)
			return FlxG.state.add(object);
		return NMVStage.insertBehindCharacters(game, object);
	}

	static function characterNamed(game:PlayState, name:String):objects.Character
	{
		if (game == null)
			return null;
		for (character in [game.boyfriend, game.dad, game.gf])
			if (character != null && character.curCharacter == name)
				return character;
		for (map in [game.boyfriendMap, game.dadMap, game.gfMap])
			if (map != null && map.exists(name))
				return map.get(name);
		return null;
	}

	static function functionOf(script:HScript, name:String):Dynamic
	{
		if (script == null || !script.exists(name))
			return null;
		var value:Dynamic = script.get(name);
		return (value != null && Reflect.isFunction(value)) ? value : null;
	}

	static function blendModes():Dynamic
	{
		var modes:Dynamic = {};
		for (name in ['ADD', 'ALPHA', 'DARKEN', 'DIFFERENCE', 'ERASE', 'HARDLIGHT', 'INVERT', 'LAYER', 'LIGHTEN', 'MULTIPLY', 'NORMAL', 'OVERLAY', 'SCREEN', 'SHADER', 'SUBTRACT'])
			Reflect.setField(modes, name, LuaUtils.blendModeFromString(name.toLowerCase()));
		return modes;
	}
}

typedef NMVSongScripts =
{
	var game:PlayState;
	var events:Map<String, Array<HScript>>;
}
#end
