package flux.vslice.api;

#if FLUX_VSLICE_SCRIPTS
import backend.Conductor;
import backend.Controls;
import flixel.FlxG;
import flixel.math.FlxPoint;
import flixel.util.FlxTimer;
import flux.vslice.api.ScriptEvent;
import flux.vslice.modules.FluxVSliceModules;
import flux.vslice.modules.FluxVSliceModules.VSliceClassInfo;
import objects.Character;
import objects.Note;
import rulescript.RuleScriptInterp;
import states.PlayState;

using StringTools;

/**
 * Un personaje de V-Slice con script: `class X extends SparrowCharacter` (o MultiSparrowCharacter,
 * PackerCharacter, AnimateAtlasCharacter, BaseCharacter...) en un .hxc.
 *
 * Es el personaje de Psych de siempre (está en su grupo, tiene su ícono, la cámara lo sigue...), pero
 * se mueve solo, como en V-Slice: recibe los eventos de la canción y ahí canta (onNoteHit), falla
 * (onNoteMiss), baila (onStepHit) y vuelve a la pose de espera (onUpdate). Así el script puede cambiar
 * cualquiera de esas funciones y llamar a la original con `super`.
 *
 * Los personajes de V-Slice sin script siguen siendo los de Psych (objects.Character) y VSliceAdapter
 * les traduce los nombres.
 */
@:keep
class VSBaseCharacter extends Character
{
	static var SING_DIRECTIONS:Array<String> = ['LEFT', 'DOWN', 'UP', 'RIGHT'];

	/** Si el personaje que se está creando es el jugador (lo pone Character.make). */
	public static var pendingPlayer:Bool = false;

	/** De qué mod y archivo viene el script. */
	public var scriptInfo:VSliceClassInfo;

	/** El intérprete del script. Lo pone FluxVSliceModules antes de crear el personaje. */
	public var scriptInterp:RuleScriptInterp;

	/** false mientras corre el constructor de Psych: el script todavía no recibe nada. */
	var ready:Bool;

	public var characterId(default, null):String;
	public var characterName(default, null):String;

	/** Su lugar en el escenario: bf, dad, gf u other. */
	public var characterType:String;

	public var name:String;
	public var isDead:Bool;
	public var debug:Bool;

	/** El Stage del personaje (en V-Slice, el del editor de animaciones; si no, el de la canción). */
	public var currentStage:Dynamic;

	public var curNoteKind:Dynamic;
	public var comboNoteCounts:Array<Int>;
	public var dropNoteCounts:Array<Int>;

	/** El JSON del personaje. */
	public var _data:Dynamic;

	/** Cuántos pasos dura la pose de cantar. */
	public var singTimeSteps:Float;

	/** Cada cuántos beats baila (0 = nunca). */
	public var danceEvery:Float;

	public var shouldAlternate:Null<Bool>;
	public var shouldBop:Bool;
	public var isPixel:Bool;
	public var hasDanced:Bool;

	public var originalPosition:FlxPoint;

	/** Donde mira la cámara cuando le toca cantar. Se mueve con el personaje. */
	public var cameraFocusPoint:FlxPoint;

	var forceAnimationTimer:FlxTimer;

	public function new(id:String, ?renderType:Dynamic)
	{
		// lo que llama el constructor de Psych (dance, playAnim...) no pasa por el script todavía
		if (scriptInterp != null)
			scriptInterp.isSuperCall = true;
		super(0, 0, id, pendingPlayer);

		selfAnimated = true;
		characterId = id;
		characterType = 'other';
		isDead = false;
		debug = false;
		comboNoteCounts = [];
		dropNoteCounts = [];
		_data = vsliceData;
		characterName = (_data != null && _data.name != null) ? Std.string(_data.name) : id;
		name = characterName;
		singTimeSteps = (_data != null && _data.singTime != null) ? _data.singTime : 8.0;
		danceEvery = dataDanceEvery();
		shouldAlternate = null;
		shouldBop = false;
		isPixel = _data != null && _data.isPixel == true;
		hasDanced = false;
		canPlayOtherAnims = true;
		ignoreExclusionPref = ['sing'];
		originalPosition = new FlxPoint(x, y);
		cameraFocusPoint = new FlxPoint();
		forceAnimationTimer = new FlxTimer();
		currentStage = PlayState.instance != null ? FluxVSliceModules.currentStage() : null;

		// así `animation.onFinish.add(...)` de los scripts también funciona (VSliceAdapter encadena los suyos)
		animation.callback = function(name:String, frameNumber:Int, frameIndex:Int) if (exists) onAnimationFrame(name, frameNumber, frameIndex);
		animation.finishCallback = function(name:String) if (exists) onAnimationFinished(name);

		ready = true;
		if (scriptInterp != null)
			scriptInterp.isSuperCall = false;
	}

	/** Ver VSScripted.unsuper. */
	inline function unsuper():Void
	{
		if (scriptInterp != null)
			scriptInterp.isSuperCall = false;
	}

	function dataDanceEvery():Float
		return (_data != null && _data.danceEvery != null) ? _data.danceEvery : 1.0;

	// ----- lo que usa Psych -----

	/** Psych y los scripts de Lua ponen las animaciones con esta: pasa por playAnimation, que el script puede cambiar. */
	override public function playAnim(AnimName:String, Force:Bool = false, Reversed:Bool = false, Frame:Int = 0):Void
	{
		if (ready != true)
		{
			super.playAnim(AnimName, Force, Reversed, Frame);
			return;
		}
		unsuper();
		playAnimation(AnimName, Force, false, Reversed);
		if (Frame > 0 && !isAnimationNull())
			vsliceSeek(Frame);
	}

	override public function hasAnimation(anim:String):Bool
		return super.hasAnimation(anim) || (animation != null && animation.exists(anim));

	// ----- posición y cámara -----

	override function set_x(value:Float):Float
	{
		if (cameraFocusPoint != null)
			cameraFocusPoint.x += value - x;
		return super.set_x(value);
	}

	override function set_y(value:Float):Float
	{
		if (cameraFocusPoint != null)
			cameraFocusPoint.y += value - y;
		return super.set_y(value);
	}

	/** El centro de abajo del personaje, relativo a su x/y. */
	public var characterOrigin(get, never):FlxPoint;

	function get_characterOrigin():FlxPoint
		return new FlxPoint(width / 2, height);

	public var cornerPosition(get, set):FlxPoint;

	function get_cornerPosition():FlxPoint
		return new FlxPoint(x, y);

	function set_cornerPosition(value:FlxPoint):FlxPoint
	{
		x = value.x;
		y = value.y;
		return value;
	}

	public var feetPosition(get, never):FlxPoint;

	function get_feetPosition():FlxPoint
		return new FlxPoint(x + width / 2, y + height);

	/** Los "offsets" del JSON del personaje. */
	public var globalOffsets(get, set):Array<Float>;

	function get_globalOffsets():Array<Float>
		return vsliceGlobalOffsets;

	function set_globalOffsets(value:Array<Float>):Array<Float>
		return vsliceGlobalOffsets = value != null ? value : [0, 0];

	/** Los offsets de cada animación (en Psych, `animOffsets` es otra cosa). */
	public var animationOffsets(get, never):Map<String, Array<Float>>;

	function get_animationOffsets():Map<String, Array<Float>>
		return vsliceAnimOffsets;

	public function setAnimationOffsets(name:String, xOffset:Float, yOffset:Float):Void
		vsliceAnimOffsets.set(name, [xOffset, yOffset]);

	function applyAnimationOffsets(name:String):Void
	{
		var offsets:Array<Float> = vsliceAnimOffsets.get(name);
		setVSliceOffsets(offsets != null ? offsets : [0, 0]);
	}

	public function resetPosition():Void
	{
		x = originalPosition.x;
		y = originalPosition.y;
	}

	public function resetCameraFocusPoint():Void
	{
		var offsets:Array<Float> = characterCameraOffsets;
		cameraFocusPoint.set(originalPosition.x + width / 2 + offsets[0], originalPosition.y + height / 2 + offsets[1]);
	}

	public var characterCameraOffsets(get, never):Array<Float>;

	function get_characterCameraOffsets():Array<Float>
		return pair(_data != null ? _data.cameraOffsets : null);

	public function getBaseScale():Float
		return (_data != null && _data.scale != null) ? _data.scale : 1.0;

	public function setScale(scale:Null<Float>):Void
	{
		unsuper();
		FluxVSliceCharacters.setScale(this, scale != null ? scale : 1.0);
	}

	/** El personaje como al empezar la canción: en su lugar y bailando. */
	public function resetCharacter(resetCamera:Bool = true):Void
	{
		unsuper();
		resetPosition();
		danceEvery = dataDanceEvery();
		dance(true);
		updateHitbox();
		refreshVSliceOffsets();
		if (resetCamera)
			resetCameraFocusPoint();
	}

	// ----- datos -----

	public function getDataFlipX():Bool
		return _data != null && _data.flipX == true;

	public function getHealthIconId():String
		return healthIcon;

	/** El ícono de la barra de vida (Psych tiene uno por lado). */
	public function initHealthIcon(isOpponent:Bool):Void
	{
		var game:PlayState = PlayState.instance;
		if (game == null)
			return;
		var icon = isOpponent ? game.iconP2 : game.iconP1;
		if (icon == null)
			return; // todavía no hay barra de vida: Psych le pone el ícono al crearla
		icon.changeIcon(healthIcon);
		game.reloadHealthBarColors();
	}

	public function getDeathCameraOffsets():Array<Float>
		return pair(_data != null && _data.death != null ? _data.death.cameraOffsets : null);

	public function getDeathCameraZoom():Float
		return (_data != null && _data.death != null && _data.death.cameraZoom != null) ? _data.death.cameraZoom : 1.0;

	public function getDeathPreTransitionDelay():Float
		return (_data != null && _data.death != null && _data.death.preTransitionDelay != null) ? _data.death.preTransitionDelay : 0.0;

	/** Un sonido para cuando el jugador muere (V-Slice lo pone en el game over). */
	public function getDeathQuote():Null<String>
		return null;

	static function pair(value:Dynamic):Array<Float>
	{
		if (value == null || !Std.isOfType(value, Array))
			return [0, 0];
		var list:Array<Dynamic> = value;
		return [list.length > 0 && list[0] != null ? list[0] : 0, list.length > 1 && list[1] != null ? list[1] : 0];
	}

	// ----- animaciones -----

	public function getCurrentAnimation():String
	{
		var current:String = getAnimationName();
		return current != null ? current : '';
	}

	/** Si no existe, prueba sin el sufijo ("singLEFT-alt" -> "singLEFT"). */
	function correctAnimationName(name:String, ?fallback:String):String
	{
		if (name == null)
			return null;
		if (hasAnimation(name))
			return name;
		var dash:Int = name.lastIndexOf('-');
		if (dash > 0)
			return correctAnimationName(name.substring(0, dash), fallback);
		return (fallback != null && fallback != name) ? correctAnimationName(fallback) : null;
	}

	public function playAnimation(name:String, restart:Bool = false, ignoreOther:Bool = false, reversed:Bool = false):Void
	{
		unsuper();
		if (name == null)
			return;
		if (!canPlayOtherAnims && !canInterrupt(name, restart))
			return; // se está haciendo una animación que no se corta

		var correctName:String = correctAnimationName(name);
		if (correctName == null)
			return;
		vslicePlay(correctName, restart, reversed);
		if (ignoreOther)
			canPlayOtherAnims = false;
		applyAnimationOffsets(correctName);
	}

	/** Pone la animación y no deja que otra la corte durante `duration` segundos. */
	public function forceAnimationForDuration(name:String, duration:Float):Void
	{
		unsuper();
		var correctName:String = correctAnimationName(name);
		if (correctName == null)
			return;
		vslicePlay(correctName, false, false);
		applyAnimationOffsets(correctName);
		canPlayOtherAnims = false;
		forceAnimationTimer.start(duration, function(_) canPlayOtherAnims = true, 1);
	}

	/** Cambió el cuadro de la animación. */
	public function onAnimationFrame(name:String = '', frameNumber:Int = -1, frameIndex:Int = -1):Void {}

	public function onAnimationFinished(animationName:String):Void
	{
		unsuper();
		canPlayOtherAnims = true;
		if (animationName == null)
			return;
		if ((animationName.endsWith('-end') && !animationName.startsWith('idle') && !animationName.startsWith('dance'))
			|| animationName.startsWith('combo') || animationName.startsWith('drop'))
			dance(true);
	}

	public function isSinging():Bool
	{
		var current:String = getCurrentAnimation();
		return current.startsWith('sing') && !current.endsWith('-end');
	}

	function update_shouldAlternate():Void
		shouldAlternate = hasAnimation('danceLeft');

	override public function dance(force:Bool = false):Void
	{
		if (ready != true)
		{
			super.dance(force);
			return;
		}
		unsuper();
		if (isDead || stunned)
			return;
		if (!force)
		{
			if (isSinging())
				return;
			// una animación especial no se corta para bailar
			var current:String = getCurrentAnimation();
			if (!current.startsWith('dance') && !current.startsWith('idle') && !isAnimationFinished())
				return;
		}

		if (shouldAlternate == null)
			update_shouldAlternate();
		if (shouldAlternate == true)
		{
			playAnimation((hasDanced ? 'danceRight' : 'danceLeft') + idleSuffix, force);
			hasDanced = !hasDanced;
		}
		else
			playAnimation('idle' + idleSuffix, force);
	}

	public function playSingAnimation(dir:Int, miss:Bool = false, ?suffix:String = ''):Void
	{
		unsuper();
		var ending:String = (suffix != null && suffix.length > 0) ? (suffix.startsWith('-') ? suffix : '-$suffix') : '';
		playAnimation('sing' + SING_DIRECTIONS[dir & 3] + (miss ? 'miss' : '') + ending, true);
	}

	function playComboAnimation(comboCount:Int):Void
	{
		unsuper();
		var anim:String = 'combo$comboCount';
		if (hasAnimation(anim))
			playAnimation(anim, true, true);
	}

	/** Si se corta un combo largo ("drop50" con 50 notas o más; la más alta que alcance). */
	function playComboDropAnimation(comboCount:Int):Void
	{
		unsuper();
		var anim:String = null;
		for (count in dropNoteCounts)
			if (comboCount >= count)
				anim = 'drop$count';
		if (anim != null)
			playAnimation(anim, true, true);
	}

	function findCountAnimations(prefix:String):Array<Int>
	{
		var result:Array<Int> = [];
		for (anim in vsliceAnimationNames())
			if (anim.startsWith(prefix))
			{
				var count:Null<Int> = Std.parseInt(anim.substring(prefix.length));
				if (count != null)
					result.push(count);
			}
		result.sort((a, b) -> a - b);
		return result;
	}

	/** Si el jugador acaba de tocar una flecha. */
	function justPressedNote(player:Int = 1):Bool
		return Controls.instance.NOTE_LEFT_P || Controls.instance.NOTE_DOWN_P || Controls.instance.NOTE_UP_P || Controls.instance.NOTE_RIGHT_P;

	/** Si el jugador tiene apretada una flecha. */
	function isHoldingNote(player:Int = 1):Bool
		return Controls.instance.NOTE_LEFT || Controls.instance.NOTE_DOWN || Controls.instance.NOTE_UP || Controls.instance.NOTE_RIGHT;

	// ----- eventos de la canción -----

	/** Se llama con TODOS los eventos, antes de la función específica. */
	public function onScriptEvent(event:ScriptEvent):Void {}

	public function onCreate(event:ScriptEvent):Void
	{
		unsuper();
		dance(true);
		updateHitbox();
		refreshVSliceOffsets();
		originalPosition.set(x, y);
		resetCameraFocusPoint();
		comboNoteCounts = findCountAnimations('combo');
		dropNoteCounts = findCountAnimations('drop');
	}

	/** Ya está en el escenario. */
	public function onAdd(event:ScriptEvent):Void {}

	public function onDestroy(event:ScriptEvent):Void
		characterType = 'other';

	public function onUpdate(event:UpdateScriptEvent):Void
	{
		unsuper();
		var player:Bool = characterType == 'bf';
		if (player && justPressedNote())
			holdTimer = 0;
		if (isDead)
			return;

		// "singLEFT-hold" sigue sola después de "singLEFT" (el fuego del encendedor de Darnell, los ojos de los padres...)
		var current:String = getCurrentAnimation();
		if (isAnimationFinished() && !current.endsWith('-hold') && hasAnimation(current + '-hold'))
		{
			playAnimation(current + '-hold');
			current = getCurrentAnimation();
		}

		if (!isSinging())
		{
			holdTimer = 0;
			return;
		}

		holdTimer += event.elapsed;
		var singTime:Float = singTimeSteps * Conductor.stepCrochet / 1000;
		if (current.endsWith('miss'))
			singTime *= 2;
		if (holdTimer > singTime && !(player && isHoldingNote()))
		{
			holdTimer = 0;
			if (current.endsWith('-hold'))
				current = current.substring(0, current.length - '-hold'.length);
			if (hasAnimation(current + '-end'))
				playAnimation(current + '-end');
			else
				dance(true);
		}
	}

	public function onStepHit(event:SongTimeScriptEvent):Void
	{
		unsuper();
		if (danceEvery > 0 && (event.step % (danceEvery * 4)) == 0)
			dance(shouldBop);
	}

	public function onBeatHit(event:SongTimeScriptEvent):Void {}

	/** Si esta nota le toca a este personaje (en Psych hay notas que canta la GF). */
	function singsNote(note:Note):Bool
	{
		if (note == null)
			return false;
		if (note.gfNote)
			return characterType == 'gf';
		return note.mustPress ? characterType == 'bf' : characterType == 'dad';
	}

	public function onNoteHit(event:HitNoteScriptEvent):Void
	{
		unsuper();
		if (event.eventCanceled)
			return;
		var note:Note = event.note;
		if (note == null)
			return;
		curNoteKind = NoteKind.VSNoteKindManager.getNoteKind(note.noteType);
		if (singsNote(note))
		{
			if (!note.noAnimation)
			{
				playSingAnimation(flux.keys.FluxKeys.dir4(note.noteData), false, note.animSuffix);
				holdTimer = 0;
			}
		}
		else if (characterType == 'gf' && note.mustPress)
		{
			if (event.judgement == 'sick' || event.judgement == 'good')
				playComboAnimation(event.comboCount);
			else
				playComboDropAnimation(event.comboCount);
		}
	}

	public function onNoteMiss(event:NoteScriptEvent):Void
	{
		unsuper();
		if (event.eventCanceled)
			return;
		var note:Note = event.note;
		if (note == null)
			return;
		if (singsNote(note))
		{
			if (!note.noMissAnimation)
				playSingAnimation(flux.keys.FluxKeys.dir4(note.noteData), true);
		}
		else if (characterType == 'gf' && note.mustPress)
			playComboDropAnimation(event.comboCount);
	}

	public function onNoteHoldDrop(event:HoldNoteScriptEvent):Void
	{
		unsuper();
		if (event.eventCanceled)
			return;
		var note:Note = event.holdNote;
		if (singsNote(note))
			playSingAnimation(flux.keys.FluxKeys.dir4(note.noteData), true);
		else if (characterType == 'gf' && note != null && note.mustPress && event.isComboBreak)
			playComboDropAnimation(event.comboCount);
	}

	/** Solo V-Slice 0.9: mientras se mantiene una nota larga. */
	public function onNoteHoldHit(event:HoldNoteScriptEvent):Void {}

	public function onNoteGhostMiss(event:GhostMissNoteScriptEvent):Void
	{
		unsuper();
		if (!event.eventCanceled && event.playAnim && characterType == 'bf')
			playSingAnimation(event.dir, true);
	}

	public function onNoteIncoming(event:NoteScriptEvent):Void {}

	public function onSongLoaded(event:SongLoadScriptEvent):Void {}

	public function onSongStart(event:ScriptEvent):Void {}

	public function onSongEnd(event:ScriptEvent):Void {}

	public function onSongRetry(event:SongRetryEvent):Void {}

	public function onSongEvent(event:SongEventScriptEvent):Void {}

	public function onGameOver(event:ScriptEvent):Void {}

	public function onPause(event:PauseScriptEvent):Void {}

	public function onResume(event:ScriptEvent):Void {}

	public function onCountdownStart(event:CountdownScriptEvent):Void {}

	public function onCountdownStep(event:CountdownScriptEvent):Void {}

	public function onCountdownEnd(event:CountdownScriptEvent):Void {}

	/** Solo V-Slice 0.9: los eventos que inventan otros scripts. */
	public function onCustomEvent(event:Dynamic):Void {}

	override public function destroy():Void
	{
		if (forceAnimationTimer != null)
			forceAnimationTimer.cancel();
		super.destroy();
	}
}
#end
