package flux.vslice.modules;

#if FLUX_VSLICE_SCRIPTS
import backend.Conductor;
import backend.Difficulty;
import backend.Paths;
import flixel.FlxBasic;
import flixel.FlxG;
import flixel.animation.FlxAnimationController;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.math.FlxPoint;
import flux.vslice.FluxVSliceCamera;
import flux.vslice.api.VSBaseCharacter;
import flux.vslice.api.VSScripted;
import flux.vslice.api.VSliceApi;
import flux.vslice.modules.VSliceProxies;
import haxe.ds.ObjectMap;
import objects.Character;
import objects.Note;
import objects.StrumNote;
import flux.vslice.api.VSHSVShader;
import states.PlayState;

using StringTools;

/**
 * Traduce nombres de V-Slice a Psych cuando un módulo .hxc lee o escribe un
 * campo. Ej: `state.playerStrumline`, `note.hasBeenHit`, `note.kind`,
 * `sprite.zIndex`, `character.playAnimation(...)`.
 *
 * Solo lo usa el intérprete de los .hxc (FluxVSliceInterp); los scripts de
 * Psych (.lua, .hx, .rhx...) no se ven afectados.
 */
@:keep
@:access(states.PlayState)
class VSliceAdapter
{
	/** Valor especial: "no lo manejo, usá el campo normal". */
	public static var UNHANDLED(default, null):Dynamic = new VSliceUnhandled();

	static var zIndexes:ObjectMap<FlxBasic, Int> = new ObjectMap<FlxBasic, Int>();

	/** Lo que mueve la barra entera; lo demás de healthBarBG es solo del marco. */
	static final BAR_BG_FIELDS:Array<String> = ['x', 'y', 'sprite', 'setPosition', 'screenCenter'];

	static var healthBarBG:VSHealthBarBG;

	static var cachedGame:PlayState;
	static var playerStrumline:VSStrumline;
	static var opponentStrumline:VSStrumline;

	/** PlayState.currentStage (null si un script lo puso en null para cambiar de escenario). */
	static var stage:VSStage;

	/** Dónde estaba el escenario que se sacó con PlayState.remove(currentStage). */
	static var lastStageIndex:Int = -1;

	static var voices:VSVoices;
	static var song:VSSong;
	static var chart:VSSongDifficulty;
	static var songEvents:Array<VSSongEventData>;

	/** Datos de V-Slice que se le ponen a los personajes (name, characterType...). */
	static var characterExtras:ObjectMap<Character, Dynamic> = new ObjectMap<Character, Dynamic>();

	public static function getField(o:Dynamic, f:String):Dynamic
	{
		if (o == null)
			return UNHANDLED;

		switch (f)
		{
			case 'zIndex':
				if (Std.isOfType(o, FlxBasic))
					return getZIndex(cast o);
			case 'color':
				// el blanco de siempre de Flixel es 0xFFFFFF, sin alfa: con FlxTween.color(prop, 1, x, colorDeAntes) el prop
				// terminaba invisible (en V-Slice los props ya traen el alfa en su color)
				if (Std.isOfType(o, flixel.FlxSprite))
					return (cast o : flixel.FlxSprite).color | 0xFF000000;
			case 'refresh':
				if (Std.isOfType(o, FlxTypedGroup) && Reflect.getProperty(o, 'refresh') == null)
					return function() sortByZIndex(o);
			case 'onFinish' | 'onFrameChange' | 'onLoop':
				// animation.onFinish.add(...) de Flixel 5.9+ (Flux usa 5.6, que tiene finishCallback)
				if (Std.isOfType(o, FlxAnimationController) && Reflect.field(o, f) == null)
					return animationSignal(cast o, f);
			case 'scriptGet' | 'scriptSet' | 'scriptCall':
				var access:Dynamic = scriptAccess(o, f);
				if (access != null)
					return access;
			default:
		}

		if (o == VSFlxKey)
		{
			// FlxKey.F1, FlxKey.TAB...
			var key:Null<Int> = VSFlxKey.byName(f);
			return key != null ? key : UNHANDLED;
		}
		if (Std.isOfType(o, PlayState))
			return playStateGet(cast o, f);
		if (Std.isOfType(o, objects.Bar))
			return barGet(cast o, f);
		if (Std.isOfType(o, Note))
			return noteGet(cast o, f);
		if (Std.isOfType(o, StrumNote))
			return strumGet(cast o, f);
		if (Std.isOfType(o, Character))
			return characterGet(cast o, f);
		if (Std.isOfType(o, VSTallies))
			return (o : VSTallies).getValue(f);
		if (Std.isOfType(o, objects.HealthIcon))
			return iconGet(cast o, f);
		if (Std.isOfType(o, VSHealthBarBG) && !BAR_BG_FIELDS.contains(f))
			return Reflect.getProperty((o : VSHealthBarBG).sprite, f);
		if (Std.isOfType(o, substates.GameOverSubstate))
			return gameOverGet(cast o, f);
		return UNHANDLED;
	}

	// ----- los íconos de la barra de vida y la pantalla de game over -----

	static function iconGet(icon:objects.HealthIcon, f:String):Dynamic
	{
		return switch (f)
		{
			case 'characterId': icon.getCharacter();
			case 'loadCharacter': function(id:String) icon.changeIcon(id);
			case 'configure': function(data:Dynamic) if (data != null && data.id != null) icon.changeIcon(data.id);
			case 'size': icon.scale;
			case 'isPixel': !icon.antialiasing;
			case 'autoUpdate': true;
			case 'bopEvery': 4;
			case 'bopAngle': 0;
			case 'iconOffset': FlxPoint.weak(0, 0);
			case 'playAnimation': function(name:String, ?fallback:String, restart:Bool = false) if (icon.animation.exists(name)) icon.animation.play(name, restart);
			case 'snapToTargetSize' | 'toggleOldIcon' | 'updatePosition' | 'onStepHit': Reflect.makeVarArgs(function(_) return null);
			default: UNHANDLED;
		}
	}

	static function iconSet(icon:objects.HealthIcon, f:String, value:Dynamic):Bool
	{
		switch (f)
		{
			case 'characterId':
				icon.changeIcon(value);
			case 'isPixel':
				icon.antialiasing = value != true && ClientPrefs.data.antialiasing;
			case 'size':
				icon.scale.copyFrom(value);
			case 'autoUpdate' | 'bopEvery' | 'bopAngle' | 'iconOffset':
			default:
				return false;
		}
		return true;
	}

	static function gameOverGet(screen:substates.GameOverSubstate, f:String):Dynamic
	{
		return switch (f)
		{
			case 'startDeathMusic':
				function(volume:Float = 1, force:Bool = false) @:privateAccess screen.coolStartDeath(volume);
			case 'resetCameraZoom':
				function() {
					var stage:VSStage = currentStageOf(PlayState.instance);
					if (stage != null)
						FlxG.camera.zoom = stage.camZoom;
				};
			case 'parentPlayState': PlayState.instance;
			case 'gameOverMusic': FlxG.sound.music;
			case 'isChartingMode': PlayState.chartingMode;
			case 'cameraFollowPoint': @:privateAccess screen.camFollow;
			case 'dispatchEvent': FluxVSliceModules.callEvent;
			default: UNHANDLED;
		}
	}

	/** scriptGet / scriptSet / scriptCall de Polymod en lo que tenga script (y en los escenarios de Psych). */
	static function scriptAccess(o:Dynamic, f:String):Dynamic
	{
		if (Std.isOfType(o, VSStage))
		{
			var stage:VSStage = cast o;
			switch (f)
			{
				case 'scriptGet':
					return function(name:String):Dynamic return stage.scriptVariable(name);
				case 'scriptSet':
					return function(name:String, value:Dynamic):Dynamic return stage.setScriptVariable(name, value);
				default:
			}
		}
		else if (!Std.isOfType(o, rulescript.scriptedClass.RuleScriptedClass) && !Std.isOfType(o, VSScripted) && !Std.isOfType(o, Character))
			return null;
		return switch (f)
		{
			case 'scriptGet': function(name:String):Dynamic return VSScriptAccess.get(o, name);
			case 'scriptSet': function(name:String, value:Dynamic):Dynamic return VSScriptAccess.set(o, name, value);
			default:
				Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic
					return args.length > 0 ? VSScriptAccess.call(o, args[0], args.length > 1 ? args[1] : null) : null);
		}
	}

	/** Devuelve true si escribió el valor. */
	public static function setField(o:Dynamic, f:String, value:Dynamic):Bool
	{
		if (o == null)
			return false;

		if (f == 'zIndex' && Std.isOfType(o, FlxBasic))
		{
			setZIndex(cast o, Std.int(value));
			return true;
		}
		if (Std.isOfType(o, PlayState))
			return playStateSet(cast o, f, value);
		if (Std.isOfType(o, Note))
			return noteSet(cast o, f, value);
		if (Std.isOfType(o, StrumNote))
			return strumSet(cast o, f, value);
		if (Std.isOfType(o, Character))
			return characterSet(cast o, f, value);
		if (Std.isOfType(o, VSTallies))
		{
			(o : VSTallies).setValue(f, value);
			return true;
		}
		if (Std.isOfType(o, objects.HealthIcon))
			return iconSet(cast o, f, value);
		if (Std.isOfType(o, VSHealthBarBG) && !BAR_BG_FIELDS.contains(f))
		{
			Reflect.setProperty((o : VSHealthBarBG).sprite, f, value);
			return true;
		}
		return false;
	}

	// ----- PlayState -----

	static function checkGame(game:PlayState):Void
	{
		if (cachedGame == game)
			return;
		cachedGame = game;
		healthBarBG = null;
		playerStrumline = new VSStrumline(game, true);
		opponentStrumline = new VSStrumline(game, false);
		stage = VSStage.forGame(game);
		lastStageIndex = -1;
		voices = new VSVoices(game);
		song = VSSong.forGame(game);
		chart = null;
		songEvents = null;
	}

	/** El PlayState.currentStage de V-Slice de este PlayState. */
	public static function currentStageOf(game:PlayState):VSStage
	{
		checkGame(game);
		return stage;
	}

	/** El PlayState.currentSong de V-Slice de este PlayState. */
	public static function currentSongOf(game:PlayState):VSSong
	{
		checkGame(game);
		return song;
	}

	/** Recuerda qué personaje es (bf, dad o gf) para characterType / name. */
	public static function setCharacterRole(character:Character, role:String):Void
	{
		if (Std.isOfType(character, VSBaseCharacter))
		{
			var scripted:VSBaseCharacter = cast character;
			scripted.characterType = role;
			if (role != 'other')
				scripted.name = role;
			return;
		}
		var extra:Dynamic = extraOf(character);
		extra.characterType = role;
		extra.name = role;
	}

	static function extraOf(character:Character):Dynamic
	{
		var extra:Dynamic = characterExtras.get(character);
		if (extra == null)
		{
			extra = {};
			characterExtras.set(character, extra);
		}
		return extra;
	}

	/**
	 * PlayState.songEvents de V-Slice: los eventos del chart, con los mismos nombres y
	 * valores que llegan a onSongEvent (los que Flux convierte, como ChangeCharacter,
	 * ya tienen el nombre de Psych y no se hacen dos veces).
	 */
	static function buildSongEvents():Array<VSSongEventData>
	{
		var list:Array<VSSongEventData> = [];
		var events:Array<Dynamic> = PlayState.SONG != null ? PlayState.SONG.events : null;
		if (events == null)
			return list;
		for (event in events)
		{
			var entry:Array<Dynamic> = event;
			if (entry == null || entry.length < 2 || !Std.isOfType(entry[1], Array))
				continue;
			var time:Float = entry[0];
			for (sub in (entry[1] : Array<Dynamic>))
			{
				var data:Array<Dynamic> = sub;
				if (data == null || data.length == 0)
					continue;
				var value1:String = data.length > 1 && data[1] != null ? Std.string(data[1]) : '';
				var value2:String = data.length > 2 && data[2] != null ? Std.string(data[2]) : '';
				var eventData:VSSongEventData = new VSSongEventData(time, Std.string(data[0]), FluxVSliceModules.eventValue(value1, value2));
				eventData.value1 = value1;
				eventData.value2 = value2;
				list.push(eventData);
			}
		}
		haxe.ds.ArraySort.sort(list, function(a, b) return a.time < b.time ? -1 : (a.time > b.time ? 1 : 0));
		return list;
	}

	/** Los personajes que agregaron los scripts (addCharacter) bailan como los de Psych. */
	public static function beatHit(game:PlayState, beat:Int):Void
	{
		if (game != null && cachedGame == game && stage != null)
			stage.beatHit(beat);
	}

	/** PlayState.add / insert / remove de V-Slice: también aceptan el escenario (currentStage). */
	static function stageAwareAdd(game:PlayState):Dynamic
	{
		return function(object:Dynamic):Dynamic {
			if (Std.isOfType(object, VSStage))
			{
				(object : VSStage).attachTo(game, lastStageIndex);
				return object;
			}
			return game.add(object);
		};
	}

	static function stageAwareInsert(game:PlayState):Dynamic
	{
		return function(position:Int, object:Dynamic):Dynamic {
			if (Std.isOfType(object, VSStage))
			{
				(object : VSStage).attachTo(game, position);
				return object;
			}
			return game.insert(position, object);
		};
	}

	static function stageAwareRemove(game:PlayState):Dynamic
	{
		return Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic {
			var object:Dynamic = args.length > 0 ? args[0] : null;
			var splice:Bool = args.length > 1 && args[1] == true;
			if (Std.isOfType(object, VSStage))
			{
				var index:Int = (object : VSStage).detachFrom(game);
				if (index >= 0)
					lastStageIndex = index;
				return object;
			}
			return game.remove(object, splice);
		});
	}

	static function playStateGet(game:PlayState, f:String):Dynamic
	{
		switch (f)
		{
			case 'playerStrumline':
				checkGame(game);
				return playerStrumline;
			case 'opponentStrumline':
				checkGame(game);
				return opponentStrumline;
			case 'currentStage':
				#if FLUX_DAVE_SCRIPTS
				// en un escenario de Dave Engine: su Stage (add, getProp...)
				if (flux.dave.FluxDaveStage.current != null && flux.dave.FluxDaveStage.current.script != null)
					return flux.dave.FluxDaveStage.current.script;
				#end
				checkGame(game);
				return stage;
			#if FLUX_DAVE_SCRIPTS
			case 'gfOverride':
				return flux.dave.FluxDaveStage.gfOverride;
			case 'elapsedTime':
				return flux.dave.FluxDaveStage.elapsedTime;
			case 'healthBarOverride':
				return null;
			#end
			case 'currentChart':
				checkGame(game);
				if (chart == null)
					chart = song.getDifficulty();
				return chart;
			case 'add':
				checkGame(game);
				return stageAwareAdd(game);
			case 'insert':
				checkGame(game);
				return stageAwareInsert(game);
			case 'remove':
				checkGame(game);
				return stageAwareRemove(game);
			case 'resetCameraZoom':
				checkGame(game);
				return function() {
					if (stage != null)
						game.defaultCamZoom = stage.camZoom;
					FlxG.camera.zoom = game.defaultCamZoom;
					#if FLUX_VSLICE
					flux.vslice.FluxVSliceEvents.stageChanged();
					#end
				};
			case 'vocals':
				checkGame(game);
				return voices;
			case 'currentSong':
				checkGame(game);
				return song;
			case 'songEvents':
				checkGame(game);
				if (songEvents == null)
					songEvents = buildSongEvents();
				return songEvents;
			case 'isGamePaused':
				return game.paused;
			case 'isInCutscene':
				return game.inCutscene;
			case 'isBotPlayMode':
				return game.cpuControlled || !game.fluxValidScore;
			case 'isPracticeMode':
				return game.practiceMode;
			case 'isPlayerDying':
				return game.isDead;
			case 'isInCountdown': // desde que empieza la cuenta regresiva (antes, durante una escena o una conversación, no)
				return @:privateAccess game.startedCountdown;
			case 'isMinimalMode' | 'needsReset' | 'disableKeys' | 'isSubState' | 'shouldSubstatePause' | 'isGameOverState':
				return false;
			case 'isChartingMode':
				return PlayState.chartingMode;
			case 'mayPauseGame':
				return game.canPause;
			case 'deathCounter':
				return PlayState.deathCounter;
			case 'startTimestamp':
				return PlayState.startOnTime;
			case 'currentStageId':
				return VSStage.currentId();
			case 'currentInstrumental':
				var info:Dynamic = VSSong.vsliceInfo();
				return info != null && info.instrumental != null ? info.instrumental : '';

			// ----- cámara -----
			case 'cameraFollowPoint':
				return game.camFollow;
			case 'currentCameraZoom':
				return game.defaultCamZoom;
			case 'stageZoom':
				return flux.vslice.FluxVSliceEvents.stageZoomOf(game);
			case 'defaultHUDCameraZoom':
				return 1.0;
			case 'cameraBopIntensity':
				return 1 + 0.015 * game.camZoomingMult;
			case 'hudCameraZoomIntensity':
				return 0.03 * game.camZoomingMult;
			case 'cameraBopMultiplier':
				return 1.0;
			case 'cameraZoomRate':
				return game.camZoomingFrequency > 0 ? game.camZoomingFrequency : (game.camZooming ? 4 : 0);
			case 'cameraZoomRateOffset':
				return 0;
			case 'tweenCameraToPosition':
				return Reflect.makeVarArgs(function(args:Array<Dynamic>) {
					FluxVSliceCamera.moveTo(game, num(args, 0), num(args, 1), num(args, 2), args.length > 3 ? args[3] : null);
					return null;
				});
			case 'tweenCameraToFollowPoint':
				return Reflect.makeVarArgs(function(args:Array<Dynamic>) {
					FluxVSliceCamera.moveTo(game, game.camFollow.x, game.camFollow.y, num(args, 0), args.length > 1 ? args[1] : null);
					return null;
				});
			case 'tweenCameraZoom':
				// (zoom, segundos, directo, ease): si no es directo, se multiplica por el zoom del escenario
				return Reflect.makeVarArgs(function(args:Array<Dynamic>) {
					var stageZoom:Float = flux.vslice.FluxVSliceEvents.stageZoomOf(game);
					var direct:Bool = args.length > 2 && args[2] == true;
					FluxVSliceCamera.zoomTo(game, num(args, 0, 1) * (direct ? 1 : stageZoom), num(args, 1), args.length > 3 ? args[3] : null);
					return null;
				});
			case 'cancelCameraFollowTween':
				return function() FluxVSliceCamera.cancelFollow(game);
			case 'cancelCameraZoomTween':
				return function() FluxVSliceCamera.cancelZoom();
			case 'cancelAllCameraTweens':
				return function() {
					FluxVSliceCamera.cancelFollow(game);
					FluxVSliceCamera.cancelZoom();
				};
			case 'resetCamera':
				return Reflect.makeVarArgs(function(args:Array<Dynamic>) {
					FluxVSliceCamera.resetCamera(game, args.length < 1 || args[0] != false, args.length < 2 || args[1] != false, args.length < 3 || args[2] != false);
					return null;
				});

			// ----- lo que Psych no tiene -----
			case 'togglePauseButton':
				return Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic return null);
			case 'pauseButton' | 'pauseCircle' | 'hitbox' | 'subtitles' | 'camCutouts' | 'camSubtitles' | 'justUnpaused' | 'cameraFollowTween' | 'cameraZoomTween':
				return null;
			case 'debugUnbindCameraZoom' | 'isExitingViaPauseMenu' | 'isPlaytestResults' | 'mirrorSongData' | 'criticalFailure':
				return false;
			case 'inputPressQueue' | 'inputReleaseQueue' | 'scrollSpeedTweens':
				return [];
			case 'camPause' | 'camTransition':
				return game.camOther;

			// ----- el HUD -----
			case 'healthBarBG':
				checkGame(game);
				if (healthBarBG == null && game.healthBar != null)
					healthBarBG = new VSHealthBarBG(game.healthBar);
				return healthBarBG;
			case 'scoreText':
				return game.scoreTxt;
			case 'healthLerp':
				return game.health;
			case 'noteStyle':
				return VSNoteStyleInfo.ofSong();
			case 'currentSongLengthMs':
				return game.songLength;
			case 'isSongEnd':
				return game.endingSong;
			case 'previousDifficulty':
				return Paths.formatToSongPath(Difficulty.getString());

			// ----- velocidad de las notas -----
			case 'tweenScrollSpeed':
				return Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic {
					var ease:Dynamic = args.length > 2 ? args[2] : null;
					var rows:Array<Dynamic> = args.length > 3 && Std.isOfType(args[3], Array) ? args[3] : ['playerStrumline', 'opponentStrumline'];
					for (row in rows)
						FluxVSliceScroll.tween(game, row != 'opponentStrumline', num(args, 0, 1), num(args, 1) / game.playbackRate, ease);
					return null;
				});
			case 'cancelScrollSpeedTweens':
				return function() {
					FluxVSliceScroll.cancel(game, true);
					FluxVSliceScroll.cancel(game, false);
				};
			case 'ghostNoteMiss':
				return Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic {
					game.noteMissPress(Std.int(num(args, 0)));
					return null;
				});
			case 'startConversation':
				return function(id:String) FluxVSliceModules.startConversation(game, id);
			case 'currentConversation':
				return FluxVSliceModules.conversation;
			case 'currentDifficulty':
				checkGame(game);
				return song.getDifficulty().difficulty;
			case 'currentVariation':
				checkGame(game);
				return song.variation;
			case 'camCutscene':
				return game.camOther;
			case 'dispatchEvent':
				return function(event:Dynamic) FluxVSliceModules.callEvent(event);
			case 'applyScore':
				// Psych ya sumó el puntaje cuando se pegó la nota
				return Reflect.makeVarArgs(function(args:Array<Dynamic>) return null);
			case 'comboPopUps':
				if (popUps == null)
					popUps = new VSPopUpStuff();
				return popUps;
			case 'instrumentalVolume':
				return FlxG.sound.music != null ? FlxG.sound.music.volume : 1;
			case 'playerVocalsVolume':
				return game.vocals.volume;
			case 'opponentVocalsVolume':
				return game.opponentVocals.volume;
			case 'pauseMusic':
				return function() {
					if (FlxG.sound.music != null)
						FlxG.sound.music.pause();
					game.vocals.pause();
					game.opponentVocals.pause();
				};
			case 'exit':
				return function() exitToMenu(game);
			case 'popUpScore':
				return Reflect.makeVarArgs(function(args:Array<Dynamic>) {
					if (args.length > 0 && Std.isOfType(args[0], Note))
						@:privateAccess game.popUpScore(args[0]);
					return null;
				});
			default:
		}
		return UNHANDLED;
	}

	static var popUps:VSPopUpStuff;

	/** PlayState.exit() de V-Slice: lo mismo que "Exit to menu" del menú de pausa. */
	static function exitToMenu(game:PlayState):Void
	{
		#if DISCORD_ALLOWED
		backend.Discord.DiscordClient.resetClientID();
		#end
		PlayState.deathCounter = 0;
		PlayState.seenCutscene = false;
		game.canResync = false;
		backend.Mods.loadTopMod();
		if (PlayState.isStoryMode)
			backend.MusicBeatState.switchState(new states.StoryMenuState());
		else
			backend.MusicBeatState.switchState(new states.FreeplayState());
		FlxG.sound.playMusic(Paths.music('freakyMenu'));
		PlayState.changedDifficulty = false;
		PlayState.chartingMode = false;
		FlxG.camera.followLerp = 0;
	}

	// ----- Barra de vida -----

	/** La healthBar de V-Slice es una FlxBar; la de Psych es una Bar. */
	static function barGet(bar:objects.Bar, f:String):Dynamic
	{
		switch (f)
		{
			case 'createFilledBar' | 'createColoredEmptyBar' | 'createColoredFilledBar':
				// createFilledBar(colorVacío, colorLleno): en V-Slice el vacío es el lado del oponente
				return Reflect.makeVarArgs(function(args:Array<Dynamic>) {
					var left:Null<Int> = f != 'createColoredFilledBar' && args.length > 0 ? args[0] : null;
					var right:Null<Int> = f == 'createFilledBar' && args.length > 1 ? args[1] : (f == 'createColoredFilledBar' && args.length > 0 ? args[0] : null);
					setBarColors(bar, left, right);
					return bar;
				});
			default:
		}
		return UNHANDLED;
	}

	/** Los colores por defecto de V-Slice (rojo y verde) quedan como los de los personajes, como en Psych. */
	static function setBarColors(bar:objects.Bar, left:Null<Int>, right:Null<Int>):Void
	{
		var game:PlayState = PlayState.instance;
		if (game != null && bar == game.healthBar)
		{
			if (left != null && left == VSConstants.COLOR_HEALTH_BAR_RED && game.dad != null)
				left = flixel.util.FlxColor.fromRGB(game.dad.healthColorArray[0], game.dad.healthColorArray[1], game.dad.healthColorArray[2]);
			if (right != null && right == VSConstants.COLOR_HEALTH_BAR_GREEN && game.boyfriend != null)
				right = flixel.util.FlxColor.fromRGB(game.boyfriend.healthColorArray[0], game.boyfriend.healthColorArray[1], game.boyfriend.healthColorArray[2]);
		}
		bar.setColors(left, right);
	}

	static function playStateSet(game:PlayState, f:String, value:Dynamic):Bool
	{
		switch (f)
		{
			case 'isBotPlayMode':
				// en V-Slice esto evita que se guarde el puntaje
				if (value == true)
					game.fluxValidScore = false;
				return true;
			case 'isPracticeMode':
				game.practiceMode = value == true;
				return true;
			case 'currentConversation':
				FluxVSliceModules.conversation = value;
				return true;
			case 'isInCutscene':
				game.inCutscene = value == true;
				return true;
			case 'isGamePaused':
				game.paused = value == true;
				return true;
			case 'instrumentalVolume':
				if (FlxG.sound.music != null)
					FlxG.sound.music.volume = value;
				return true;
			case 'playerVocalsVolume':
				game.vocals.volume = value;
				return true;
			case 'opponentVocalsVolume':
				game.opponentVocals.volume = value;
				return true;
			case 'isInCountdown':
				if (value == true)
					FluxVSliceModules.startWithoutCountdown(game);
				return true;
			case 'isMinimalMode' | 'needsReset' | 'disableKeys' | 'shouldSubstatePause' | 'justUnpaused' | 'cameraBopMultiplier'
				| 'defaultHUDCameraZoom' | 'cameraZoomRateOffset' | 'debugUnbindCameraZoom' | 'healthLerp' | 'noteStyle' | 'cameraFollowTween'
				| 'cameraZoomTween' | 'scrollSpeedTweens':
				return true;
			case 'scoreText':
				game.scoreTxt = value;
				return true;
			case 'mayPauseGame':
				game.canPause = value == true;
				return true;
			case 'deathCounter':
				PlayState.deathCounter = Std.int(value);
				return true;
			case 'cameraFollowPoint':
				game.camFollow = value;
				return true;
			case 'currentCameraZoom':
				flux.vslice.FluxVSliceEvents.stageZoomOf(game); // antes de cambiarlo
				game.defaultCamZoom = value;
				return true;
			case 'cameraBopIntensity':
				game.camZoomingMult = Math.max(0, ((value : Float) - 1) / 0.015);
				return true;
			case 'hudCameraZoomIntensity':
				return true;
			case 'cameraZoomRate':
				game.camZoomingFrequency = Std.int(value) <= 0 ? 0 : value;
				if (Std.int(value) <= 0)
					game.camZoomingMult = 0;
				return true;
			#if FLUX_DAVE_SCRIPTS
			case 'gfOverride':
				// Dave Engine: la GF que pide el escenario (se cambia después de crear al jugador)
				flux.dave.FluxDaveStage.gfOverride = value != null ? Std.string(value) : null;
				return true;
			case 'healthBarOverride':
				return true;
			#end
			case 'currentStage':
				// para cambiar de escenario: PlayState.instance.currentStage = StageRegistry.instance.fetchEntry(id)
				checkGame(game);
				if (value == null || Std.isOfType(value, VSStage))
				{
					stage = value;
					if (stage != null)
						stage.makeCurrent(game);
				}
				return true;
			default:
		}
		return false;
	}

	static function num(args:Array<Dynamic>, index:Int, fallback:Float = 0):Float
		return args.length > index && args[index] != null ? args[index] : fallback;

	// ----- Notas -----

	/** El tipo de la nota con su nombre de V-Slice (en una canción de V-Slice, "Alt Animation" es "alt"). */
	public static function kindOf(note:Note):String
		return VSSong.vsliceInfo() != null ? flux.vslice.FluxVSlice.vsliceKind(note.noteType) : note.noteType;

	static function noteGet(note:Note, f:String):Dynamic
	{
		switch (f)
		{
			case 'noteData':
				return new VSNoteData(note);
			case 'hasBeenHit':
				return note.wasGoodHit;
			case 'hasMissed' | 'handledMiss':
				return note.tooLate || note.missed;
			case 'mayHit':
				return note.canBeHit;
			case 'tooEarly':
				return !note.canBeHit && note.strumTime > Conductor.songPosition;
			case 'kind' | 'noteKind':
				return kindOf(note);
			case 'scoreable':
				return !note.ignoreNote && !note.hitCausesMiss;
			case 'holdNoteSprite':
				return null;
			case 'isHoldNote':
				return note.isSustainNote;
			case 'direction':
				return flux.keys.FluxKeys.dir4(note.noteData); // con multi-keys: la dirección del carril
			case 'length':
				return note.sustainLength;
			case 'lowPriority':
				return false;
			case 'shader':
				return spriteShader(note);
			default:
		}
		return UNHANDLED;
	}

	static function noteSet(note:Note, f:String, value:Dynamic):Bool
	{
		switch (f)
		{
			case 'shader':
				return setSpriteShader(note, value);
			case 'hasBeenHit':
				note.wasGoodHit = value == true;
				return true;
			case 'hasMissed' | 'handledMiss':
				note.tooLate = value == true;
				return true;
			case 'mayHit':
				note.canBeHit = value == true;
				return true;
			case 'kind' | 'noteKind':
				note.noteType = value;
				return true;
			case 'scoreable':
				note.ignoreNote = value != true;
				return true;
			case 'holdNoteSprite' | 'lowPriority' | 'tooEarly':
				return true;
			default:
		}
		return false;
	}

	// ----- Receptores -----

	static function strumGet(strum:StrumNote, f:String):Dynamic
	{
		switch (f)
		{
			case 'direction':
				return flux.keys.FluxKeys.dir4(@:privateAccess strum.noteData); // en Psych `direction` es el ángulo del scroll
			case 'shader':
				return spriteShader(strum);
			default:
		}
		return UNHANDLED;
	}

	static function strumSet(strum:StrumNote, f:String, value:Dynamic):Bool
	{
		if (f == 'shader')
			return setSpriteShader(strum, value);
		return false;
	}

	/** En V-Slice las notas no tienen el shader RGB de Psych: se ve el HSVShader que les puso un script (o null). */
	static function spriteShader(sprite:flixel.FlxSprite):Dynamic
	{
		var hsv:VSHSVShader = VSHSVShader.of(sprite);
		if (hsv != null)
			return hsv;
		return VSHSVShader.hasPsychShader(sprite) ? null : UNHANDLED;
	}

	/** Un HSVShader en una nota de Psych le cambia los colores; cualquier otro shader se pone normal. */
	static function setSpriteShader(sprite:flixel.FlxSprite, value:Dynamic):Bool
	{
		if (Std.isOfType(value, VSHSVShader) && VSHSVShader.paint(sprite, cast value))
			return true;
		VSHSVShader.unpaint(sprite);
		return false;
	}

	// ----- Personajes -----

	static var SING_ANIMS:Array<String> = ['singLEFT', 'singDOWN', 'singUP', 'singRIGHT'];

	/** Donde mira la cámara con cada personaje sin script: el punto y dónde estaba el personaje cuando se calculó. */
	static var focusPoints:ObjectMap<Character, {point:FlxPoint, x:Float, y:Float}> = new ObjectMap<Character, {point:FlxPoint, x:Float, y:Float}>();

	/**
	 * El cameraFocusPoint del personaje, o null si se usan las cuentas de siempre (uno sin script al
	 * que ningún script le pidió su cameraFocusPoint).
	 */
	public static function focusPoint(character:Character, role:String):FlxPoint
	{
		if (Std.isOfType(character, VSBaseCharacter))
		{
			return (cast character : VSBaseCharacter).cameraFocusPoint;
		}
		return focusPoints.exists(character) ? followedFocus(character) : null;
	}

	static function followedFocus(character:Character):FlxPoint
	{
		var data = focusPoints.get(character);
		if (data == null)
		{
			var game:PlayState = PlayState.instance;
			var point:FlxPoint = game != null ? FluxVSliceCamera.psychFocus(game, character, roleInGame(character)) : character.getMidpoint();
			data = {point: point, x: character.x, y: character.y};
			focusPoints.set(character, data);
		}
		// se mueve con el personaje
		data.point.x += character.x - data.x;
		data.point.y += character.y - data.y;
		data.x = character.x;
		data.y = character.y;
		return data.point;
	}

	static function characterGet(character:Character, f:String):Dynamic
	{
		if (Std.isOfType(character, VSBaseCharacter)) // con script: ya tiene los campos de V-Slice
			return f == 'animOffsets' ? character.vsliceCurrentOffsets : UNHANDLED;
		#if FLUX_DAVE_SCRIPTS
		if (character.daveScript != null) // personaje de Dave Engine: skins, danceTypes, isDanceAnimation()...
		{
			var value:Dynamic = flux.dave.DaveCharacters.getField(character, f, UNHANDLED);
			if (value != UNHANDLED)
				return value;
		}
		#end
		switch (f)
		{
			case 'characterId' | 'characterName':
				return character.curCharacter;
			case 'singTimeSteps':
				return character.singDuration;
			case 'isSinging':
				return function() return isSinging(character);
			case 'getCurrentAnimation':
				return function() return character.getAnimationName();
			case 'playAnimation':
				// (nombre, reiniciar, ignorarOtras, alRevés)
				return Reflect.makeVarArgs(function(args:Array<Dynamic>) {
					var name:String = correctName(character, args.length > 0 && args[0] != null ? Std.string(args[0]) : null);
					if (name == null)
						return null;
					character.playAnim(name, args.length > 1 && args[1] == true, args.length > 3 && args[3] == true);
					if (args.length > 2 && args[2] == true && character.getAnimationName() == name)
					{
						character.canPlayOtherAnims = false;
						character.specialAnim = !name.startsWith('sing'); // que Psych no la cambie por la de espera
					}
					return null;
				});
			case 'playSingAnimation':
				return Reflect.makeVarArgs(function(args:Array<Dynamic>) {
					var dir:Int = args.length > 0 ? Std.int(args[0]) % 4 : 0;
					var miss:Bool = args.length > 1 && args[1] == true;
					var suffix:String = args.length > 2 && args[2] != null ? Std.string(args[2]) : '';
					if (suffix.length > 0 && !suffix.startsWith('-'))
						suffix = '-$suffix';
					character.playAnim(SING_ANIMS[dir] + (miss ? 'miss' : '') + suffix, true);
					character.holdTimer = 0;
					return null;
				});
			case 'playComboAnimation':
				return function(combo:Int) {
					var anim:String = 'combo$combo';
					if (character.hasAnimation(anim))
					{
						character.playAnim(anim, true);
						character.specialAnim = true;
					}
				};
			case 'playComboDropAnimation':
				return function(combo:Int) {
					if (!flux.vslice.FluxVSliceCharacters.onComboBreak(character, combo) && character.hasAnimation('sad'))
					{
						character.playAnim('sad', true);
						character.specialAnim = true;
					}
				};
			case 'comboNoteCounts' | 'dropNoteCounts':
				return flux.vslice.FluxVSliceCharacters.comboCounts(character, f == 'comboNoteCounts' ? 'combo' : 'drop');
			case 'isAnimationFinished':
				return function() return character.isAnimationFinished();
			case '_data':
				// los datos de V-Slice (data/characters/<id>.json); null si es un personaje de Psych
				return character.vsliceData;
			case 'getDataFlipX':
				return function() return character.vsliceData != null ? character.vsliceData.flipX == true : character.originalFlipX;
			case 'initHealthIcon':
				// el ícono de la barra de vida (Psych tiene uno por lado)
				return function(isOpponent:Bool) {
					var game:PlayState = PlayState.instance;
					if (game == null)
						return;
					var icon = isOpponent ? game.iconP2 : game.iconP1;
					if (icon != null)
						icon.changeIcon(character.healthIcon);
					game.reloadHealthBarColors();
				};
			case 'resetCharacter':
				return Reflect.makeVarArgs(function(args:Array<Dynamic>) {
					character.dance();
					character.holdTimer = 0;
					return null;
				});
			case 'getBaseScale':
				return function() return character.jsonScale;
			case 'characterOrigin':
				// el centro de abajo del personaje, relativo a su x/y
				return new flixel.math.FlxPoint(character.width / 2, character.height);
			case 'feetPosition':
				return new flixel.math.FlxPoint(character.x + character.width / 2, character.y + character.height);
			case 'originalPosition':
				var original:Dynamic = extraOf(character).originalPosition;
				return original != null ? original : new flixel.math.FlxPoint(character.x, character.y);
			case 'cameraFocusPoint':
				return followedFocus(character); // el script lo puede mover: la cámara usa este mismo punto
			case 'characterType':
				var extra:Dynamic = characterExtras.get(character);
				return extra != null && extra.characterType != null ? extra.characterType : roleInGame(character);
			case 'name':
				var extra:Dynamic = characterExtras.get(character);
				return extra != null && extra.name != null ? extra.name : roleInGame(character);
			case 'debug':
				return character.debugMode;
			case 'globalOffsets':
				#if FLUX_VSLICE
				return character.vsliceGlobalOffsets;
				#else
				return [0, 0];
				#end
			case 'shouldBop':
				return !character.skipDance;
			case 'danceEvery':
				return character.danceEveryNumBeats;
			case 'getHealthIconId':
				return function() return character.healthIcon;
			case 'getDeathCameraOffsets' | 'getDeathCameraZoom' | 'getDeathPreTransitionDelay' | 'getDeathQuote':
				var death:Dynamic = character.vsliceData != null ? character.vsliceData.death : null;
				var value:Dynamic = switch (f)
				{
					case 'getDeathCameraOffsets': death != null && death.cameraOffsets != null ? death.cameraOffsets : [0.0, 0.0];
					case 'getDeathCameraZoom': death != null && death.cameraZoom != null ? death.cameraZoom : 1.0;
					case 'getDeathPreTransitionDelay': death != null && death.preTransitionDelay != null ? death.preTransitionDelay : 0.0;
					default: null;
				}
				return function() return value;
			case 'isDead':
				return PlayState.instance != null && PlayState.instance.isDead;
			case 'currentStage':
				return PlayState.instance != null ? currentStageOf(PlayState.instance) : null;
			case 'isPixel':
				return !character.antialiasing;
			case 'cornerPosition':
				return new flixel.math.FlxPoint(character.x, character.y);
			case 'resetPosition':
				return function() {
					var original:Dynamic = extraOf(character).originalPosition;
					if (original != null)
						character.setPosition(original.x, original.y);
				};
			case 'resetCameraFocusPoint':
				return function() focusPoints.remove(character);
			case 'isHoldingNote' | 'justPressedNote':
				return Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic {
					var controls = backend.Controls.instance;
					return f == 'isHoldingNote' ? controls.NOTE_LEFT || controls.NOTE_DOWN || controls.NOTE_UP || controls.NOTE_RIGHT
						: controls.NOTE_LEFT_P || controls.NOTE_DOWN_P || controls.NOTE_UP_P || controls.NOTE_RIGHT_P;
				});
			case 'setAnimationOffsets':
				return function(name:String, xOffset:Float, yOffset:Float) character.addOffset(name, xOffset, yOffset);
			case 'animationOffsets':
				return character.animOffsets;
			case 'forceAnimationForDuration':
				return function(name:String, duration:Float) {
					character.playAnim(name, true);
					character.specialAnim = true;
					new flixel.util.FlxTimer().start(duration, function(_) if (character.getAnimationName() == name) character.specialAnim = false);
				};
			case 'setScale':
				return function(scale:Float) {
					#if FLUX_VSLICE
					flux.vslice.FluxVSliceCharacters.setScale(character, scale);
					#else
					character.scale.set(scale, scale);
					character.updateHitbox();
					#end
				};
			default:
		}
		return UNHANDLED;
	}

	static function characterSet(character:Character, f:String, value:Dynamic):Bool
	{
		if (Std.isOfType(character, VSBaseCharacter))
		{
			if (f != 'animOffsets')
				return false;
			@:privateAccess character.setVSliceOffsets(value);
			return true;
		}
		#if FLUX_DAVE_SCRIPTS
		if (character.daveScript != null && flux.dave.DaveCharacters.setField(character, f, value))
			return true;
		#end
		switch (f)
		{
			case 'singTimeSteps':
				character.singDuration = value;
				return true;
			case 'debug':
				character.debugMode = value == true;
				return true;
			case 'name' | 'characterType' | 'originalPosition':
				Reflect.setField(extraOf(character), f, value);
				return true;
			case 'shouldBop':
				character.skipDance = value != true;
				return true;
			case 'danceEvery':
				var every:Float = value;
				character.skipDance = every <= 0;
				if (every > 0)
					character.danceEveryNumBeats = Std.int(Math.max(1, Math.round(every)));
				return true;
			default:
		}
		return false;
	}

	/** bf, dad o gf si el personaje es uno de los del PlayState; si no, "other". */
	static function roleInGame(character:Character):String
	{
		var game:PlayState = PlayState.instance;
		if (game != null)
		{
			if (character == game.boyfriend)
				return 'bf';
			if (character == game.dad)
				return 'dad';
			if (character == game.gf)
				return 'gf';
		}
		return 'other';
	}

	/** Si no existe, prueba sin el sufijo ("singLEFT-alt" -> "singLEFT"), como en V-Slice. Null si no hay ninguna. */
	static function correctName(character:Character, name:String):String
	{
		while (name != null && !character.hasAnimation(name))
		{
			var dash:Int = name.lastIndexOf('-');
			name = dash > 0 ? name.substring(0, dash) : null;
		}
		return name;
	}

	static function isSinging(character:Character):Bool
	{
		var anim:String = character.getAnimationName();
		return anim != null && anim.startsWith('sing') && !anim.endsWith('miss');
	}

	// ----- zIndex -----

	public static function setZIndex(object:FlxBasic, value:Int):Void
	{
		zIndexes.set(object, value);
		if (flux.vslice.FluxVSliceStage.current != null) // escenario de V-Slice: también para su refresh()
			flux.vslice.FluxVSliceStage.current.setZIndex(object, value);
	}

	public static function getZIndex(object:FlxBasic):Int
	{
		var stage = flux.vslice.FluxVSliceStage.current;
		if (stage != null && stage.hasZIndex(object))
			return stage.zIndexOf(object);
		if (zIndexes.exists(object))
			return zIndexes.get(object);
		if (PlayState.instance != null && Std.isOfType(object, Character))
			return switch (roleInGame(cast object)) // en un escenario de Psych: los de los escenarios del juego en V-Slice
			{
				case 'gf': 100;
				case 'dad': 200;
				case 'bf': 300;
				default: 0;
			}
		return 0;
	}

	/** V-Slice ordena los objetos por zIndex con refresh(); el orden entre iguales se mantiene. */
	public static function sortByZIndex(group:Dynamic):Void
	{
		if (Std.isOfType(group, flixel.group.FlxSpriteGroup.FlxTypedSpriteGroup))
			group = (cast group : flixel.group.FlxSpriteGroup).group;
		if (group == null || !Std.isOfType(group, FlxTypedGroup))
			return;
		if (Std.isOfType(group, PlayState))
		{
			sortGame(cast group);
			return;
		}
		var typed:FlxTypedGroup<FlxBasic> = cast group;
		// sort() de Flixel ordena el arreglo real (y es estable)
		typed.sort(function(order:Int, a:FlxBasic, b:FlxBasic):Int {
			var za:Int = a != null ? getZIndex(a) : 0;
			var zb:Int = b != null ? getZIndex(b) : 0;
			return za - zb;
		});
	}

	/** Si se dibuja en el HUD (o en otra cámara) y no en el escenario. */
	public static function isHud(game:PlayState, object:FlxBasic):Bool
	{
		if (object == game.uiGroup || object == game.noteGroup || object == game.comboGroup)
			return true;
		var camera:flixel.FlxCamera = object.cameras != null && object.cameras.length > 0 ? object.cameras[0] : null;
		return camera != null && camera != FlxG.camera;
	}

	/**
	 * PlayState.refresh() de V-Slice: ordena por zIndex. Lo del escenario y lo del HUD se ordenan por
	 * separado, y lo que no tiene zIndex (los props de Psych, lo de Lua...) se queda al lado de lo que
	 * tenía antes: así un prop con zIndex 150 queda entre la GF (100) y el oponente (200), como en V-Slice.
	 */
	static function sortGame(game:PlayState):Void
	{
		for (hud in [false, true])
		{
			var slots:Array<Int> = [];
			var entries:Array<{object:FlxBasic, z:Int}> = [];
			var reached:Int = 0; // el zIndex de lo último que está en su lugar
			for (i in 0...game.members.length)
			{
				var member:FlxBasic = game.members[i];
				if (member == null || isHud(game, member) != hud)
					continue;
				var fixed:Null<Int> = fixedZIndex(game, member);
				if (fixed != null && fixed > reached)
					reached = fixed;
				slots.push(i);
				entries.push({object: member, z: fixed != null ? fixed : (hasZIndex(member) ? getZIndex(member) : reached)});
			}
			haxe.ds.ArraySort.sort(entries, function(a, b) return a.z - b.z);
			for (i in 0...slots.length)
				game.members[slots[i]] = entries[i].object;
		}
	}

	/** El zIndex que tienen en V-Slice los grupos del PlayState y los props del escenario (null: no es uno de esos). */
	static function fixedZIndex(game:PlayState, object:FlxBasic):Null<Int>
	{
		var stage = flux.vslice.FluxVSliceStage.current;
		var known:Bool = stage != null && stage.hasZIndex(object);
		if (object == game.gfGroup)
			return known ? stage.zIndexOf(object) : 100;
		if (object == game.dadGroup)
			return known ? stage.zIndexOf(object) : 200;
		if (object == game.boyfriendGroup)
			return known ? stage.zIndexOf(object) : 300;
		if (object == game.comboGroup || object == game.uiGroup)
			return 800;
		if (object == game.noteGroup)
			return 1000;
		return (stage != null && stage.props.contains(cast object)) ? stage.zIndexOf(object) : null;
	}

	static function hasZIndex(object:FlxBasic):Bool
	{
		var stage = flux.vslice.FluxVSliceStage.current;
		return zIndexes.exists(object) || (stage != null && stage.hasZIndex(object));
	}

	// ----- animation.onFinish / onFrameChange -----

	static var animationSignals:ObjectMap<FlxAnimationController, Map<String, VSAnimationSignal>> = new ObjectMap<FlxAnimationController,
		Map<String, VSAnimationSignal>>();

	/** Una señal como las de Flixel 5.9+ que usa finishCallback / callback de Flixel 5.6. */
	static function animationSignal(controller:FlxAnimationController, kind:String):VSAnimationSignal
	{
		var signals:Map<String, VSAnimationSignal> = animationSignals.get(controller);
		if (signals == null)
		{
			signals = new Map<String, VSAnimationSignal>();
			animationSignals.set(controller, signals);
		}
		var signal:VSAnimationSignal = signals.get(kind);
		if (signal != null)
			return signal;
		signal = new VSAnimationSignal();
		signals.set(kind, signal);
		switch (kind)
		{
			case 'onFinish':
				var previous:String->Void = controller.finishCallback;
				controller.finishCallback = function(name:String) {
					if (previous != null)
						previous(name);
					signal.dispatch([name]);
				};
			case 'onFrameChange':
				var previous:(String, Int, Int) -> Void = controller.callback;
				controller.callback = function(name:String, frameNumber:Int, frameIndex:Int) {
					if (previous != null)
						previous(name, frameNumber, frameIndex);
					signal.dispatch([name, frameNumber, frameIndex]);
				};
			default: // onLoop: Flixel 5.6 no avisa cuando una animación vuelve a empezar
		}
		return signal;
	}

	/** Borra las señales de un sprite (al cambiar de personaje). */
	public static function clearAnimationSignals(controller:FlxAnimationController):Void
	{
		if (controller != null)
			animationSignals.remove(controller);
	}

	/** Se llama al cambiar de estado para no guardar objetos viejos. */
	public static function clear():Void
	{
		animationSignals = new ObjectMap<FlxAnimationController, Map<String, VSAnimationSignal>>();
		zIndexes = new ObjectMap<FlxBasic, Int>();
		characterExtras = new ObjectMap<Character, Dynamic>();
		focusPoints = new ObjectMap<Character, {point:FlxPoint, x:Float, y:Float}>();
		FluxVSliceCamera.reset();
		cachedGame = null;
		playerStrumline = opponentStrumline = null;
		stage = null;
		lastStageIndex = -1;
		voices = null;
		song = null;
		chart = null;
		songEvents = null;
	}

	/** Nombre legible de un valor para los mensajes de error. */
	public static function describe(o:Dynamic):String
	{
		if (o == null)
			return 'null';
		var cls = Type.getClass(o);
		if (cls != null)
			return Type.getClassName(cls);
		if (Std.isOfType(o, Class))
			return Type.getClassName(cast o);
		return Std.string(Type.typeof(o));
	}
}

private class VSliceUnhandled
{
	public function new() {}
}

/** animation.onFinish / onFrameChange de Flixel 5.9+ para los scripts: add, addOnce, remove, removeAll. */
@:keep
class VSAnimationSignal
{
	var listeners:Array<Dynamic> = [];
	var once:Array<Dynamic> = [];

	public function new() {}

	public function add(listener:Dynamic):Void
	{
		if (listener != null && !listeners.contains(listener))
			listeners.push(listener);
	}

	public function addOnce(listener:Dynamic):Void
	{
		add(listener);
		if (listener != null && !once.contains(listener))
			once.push(listener);
	}

	public function remove(listener:Dynamic):Void
	{
		listeners.remove(listener);
		once.remove(listener);
	}

	public function removeAll():Void
	{
		listeners = [];
		once = [];
	}

	public function has(listener:Dynamic):Bool
		return listeners.contains(listener);

	public function dispatch(args:Array<Dynamic>):Void
	{
		for (listener in listeners.copy())
		{
			if (once.remove(listener))
				listeners.remove(listener);
			Reflect.callMethod(null, listener, args);
		}
	}
}
#end
