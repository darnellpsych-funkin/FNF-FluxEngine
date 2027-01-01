package flux.vslice.api;

#if FLUX_VSLICE_SCRIPTS
import flixel.FlxSprite;
import flixel.addons.text.FlxTypeText;
import flixel.group.FlxSpriteGroup;
import flixel.sound.FlxSound;
import flixel.text.FlxText;
import flixel.tweens.FlxEase;
import flixel.tweens.FlxTween;
import flixel.util.FlxColor;
import flux.vslice.api.ScriptEvent;
import flux.vslice.api.VSliceApi;
import flux.vslice.modules.FluxVSliceModules;
import flux.vslice.modules.FluxVSliceModules.VSliceClassInfo;
import flux.vslice.modules.FluxScriptedDialogue;
import flux.vslice.modules.VSliceAdapter;
import rulescript.RuleScriptInterp;
import states.PlayState;

using StringTools;

/** Un objeto de V-Slice que puede venir de un .hxc: su archivo y su intérprete. Los pone FluxVSliceModules. */
interface IVSliceScripted
{
	public var scriptInfo:VSliceClassInfo;
	public var scriptInterp:RuleScriptInterp;
}

/**
 * Flux Engine: las conversaciones de V-Slice (`data/dialogue/conversations/<id>.json`), con sus cajas de texto
 * (`data/dialogue/boxes/<id>.json`) y los personajes que hablan (`data/dialogue/speakers/<id>.json`).
 *
 * Las empieza un script con `PlayState.instance.startConversation('id')`, como en V-Slice. Mientras corre, los módulos y las
 * propias clases (`extends Conversation`, `DialogueBox` o `Speaker`) reciben onDialogueStart, onDialogueLine,
 * onDialogueCompleteLine, onDialogueSkip y onDialogueEnd. Enter, espacio o un clic siguen, y Esc la salta entera.
 *
 * Sigue el orden y los lugares del Conversation.hx de V-Slice (The Funkin' Crew, Apache 2.0).
 */
@:keep
class VSConversation extends FlxSpriteGroup implements IVSliceScripted
{
	public static inline var START:String = 'start';
	public static inline var OPENING:String = 'opening';
	public static inline var SPEAKING:String = 'speaking';
	public static inline var IDLE:String = 'idle';
	public static inline var ENDING:String = 'ending';

	public var scriptInfo:VSliceClassInfo;
	public var scriptInterp:RuleScriptInterp;

	public var id(default, null):String;
	public var _data:Dynamic;
	public var state:String = START;
	public var completeCallback:Void->Void = null;

	public var currentDialogueEntry:Int = 0;
	public var currentDialogueLine:Int = 0;
	public var currentDialogueEntryCount(get, never):Int;
	public var currentDialogueLineCount(get, never):Int;
	public var currentDialogueEntryData(get, never):Dynamic;
	public var currentDialogueLineString(get, never):String;

	public var music:FlxSound = null;
	public var backdrop:FlxSprite = null;
	public var currentSpeaker:VSSpeaker = null;
	public var currentDialogueBox:VSDialogueBox = null;
	public var outroTween:FlxTween = null;

	public function new(id:String, ?params:Dynamic)
	{
		super();
		this.id = id;
		_data = VSDialogues.read('conversations', id);
		if (_data == null)
			_data = {dialogue: []};
		scrollFactor.set();
	}

	function get_currentDialogueEntryCount():Int
		return Std.isOfType(_data.dialogue, Array) ? (_data.dialogue : Array<Dynamic>).length : 0;

	function get_currentDialogueEntryData():Dynamic
		return currentDialogueEntry < 0 || currentDialogueEntry >= currentDialogueEntryCount ? null : (_data.dialogue : Array<Dynamic>)[currentDialogueEntry];

	function get_currentDialogueLineCount():Int
	{
		var entry:Dynamic = currentDialogueEntryData;
		return entry != null && Std.isOfType(entry.text, Array) ? (entry.text : Array<Dynamic>).length : (entry != null && entry.text != null ? 1 : 0);
	}

	function get_currentDialogueLineString():String
	{
		var entry:Dynamic = currentDialogueEntryData;
		if (entry == null || entry.text == null)
			return '';
		var line:Dynamic = Std.isOfType(entry.text, Array) ? (entry.text : Array<Dynamic>)[currentDialogueLine] : entry.text;
		return line != null ? Std.string(line) : '';
	}

	// ------------------------------------------------------------- lo que llaman los scripts

	public function startConversation():Void
		dispatchEvent(new DialogueScriptEvent(ScriptEventType.DIALOGUE_START, this, true));

	/** Termina de escribir la línea o pasa a la siguiente. */
	public function advanceConversation():Void
	{
		switch (state)
		{
			case START:
				startConversation();
			case OPENING | SPEAKING:
				dispatchEvent(new DialogueScriptEvent(ScriptEventType.DIALOGUE_COMPLETE_LINE, this, true));
			case IDLE:
				dispatchEvent(new DialogueScriptEvent(ScriptEventType.DIALOGUE_LINE, this, true));
			case ENDING:
				endOutro();
			default:
		}
	}

	/** Salta todo lo que falta. */
	public function skipConversation():Void
		dispatchEvent(new DialogueScriptEvent(ScriptEventType.DIALOGUE_SKIP, this, true));

	public function resetConversation():Void
	{
		clearParts();
		currentDialogueEntry = currentDialogueLine = 0;
		state = START;
		startConversation();
	}

	public function dispatchEvent(event:ScriptEvent):Void
		FluxVSliceModules.callEvent(event);

	public function refresh():Void
		VSliceAdapter.sortByZIndex(this);

	public function pauseMusic():Void
		if (music != null) music.pause();

	public function resumeMusic():Void
		if (music != null) music.resume();

	public function startOutro():Void
	{
		var fade:Float = VSDialogues.number(_data.outro != null && _data.outro.type == 'fade' ? (_data.outro.fadeTime != null ? _data.outro.fadeTime : 1) : 0, 0);
		if (fade <= 0)
		{
			endOutro();
			return;
		}
		outroTween = FlxTween.tween(this, {alpha: 0}, fade, {onComplete: function(_) endOutro(), ease: VSDialogues.stepped(8)});
		if (music != null)
			FlxTween.tween(music, {volume: 0}, fade);
	}

	public function endOutro():Void
		FluxVSliceModules.dispatchTo(this, new ScriptEvent(ScriptEventType.DESTROY));

	// ------------------------------------------------------------- lo que se ve y se oye

	function setupMusic():Void
	{
		var info:Dynamic = _data.music;
		if (info == null || info.asset == null || Std.string(info.asset).length == 0)
			return;
		var sound:Dynamic = VSPaths.music(Std.string(info.asset));
		if (sound == null)
			return;
		var fade:Float = VSDialogues.number(info.fadeTime, 0);
		music = FlxG.sound.load(sound, fade > 0 ? 0 : 1, true);
		music.play();
		if (fade > 0)
			FlxTween.tween(music, {volume: VSDialogues.number(info.volume, 1)}, fade);
	}

	function setupBackdrop():Void
	{
		if (backdrop != null)
		{
			remove(backdrop, true);
			backdrop.destroy();
			backdrop = null;
		}
		var info:Dynamic = _data.backdrop;
		if (info == null || info.color == null)
			return;
		var color:Null<FlxColor> = FlxColor.fromString(Std.string(info.color));
		backdrop = new FlxSprite();
		backdrop.makeGraphic(1, 1, FlxColor.WHITE);
		backdrop.setGraphicSize(FlxG.width, FlxG.height);
		backdrop.updateHitbox();
		backdrop.color = color != null ? color : FlxColor.BLACK;
		var target:Float = color != null ? color.alphaFloat : 1;
		var fade:Float = VSDialogues.number(info.fadeTime, 0);
		backdrop.alpha = target;
		VSliceAdapter.setZIndex(backdrop, 10);
		add(backdrop);
		if (fade > 0)
		{
			backdrop.alpha = 0;
			FlxTween.tween(backdrop, {alpha: target}, fade, {ease: VSDialogues.stepped(10)});
		}
		refresh();
	}

	function showCurrentSpeaker():Void
	{
		var entry:Dynamic = currentDialogueEntryData;
		var next:String = entry != null && entry.speaker != null ? Std.string(entry.speaker) : '';
		if (currentSpeaker != null && currentSpeaker.alive && next == currentSpeaker.id)
			return;
		if (currentSpeaker != null)
		{
			remove(currentSpeaker, true);
			currentSpeaker.kill();
			currentSpeaker = null;
		}
		var speaker:VSSpeaker = VSDialogues.speaker(next);
		if (speaker == null)
			return;
		if (!speaker.alive)
			speaker.revive();
		FluxVSliceModules.dispatchTo(speaker, new ScriptEvent(ScriptEventType.CREATE, true));
		currentSpeaker = speaker;
		VSliceAdapter.setZIndex(speaker, 200);
		add(speaker);
		refresh();
	}

	function playSpeakerAnimation():Void
	{
		var entry:Dynamic = currentDialogueEntryData;
		if (currentSpeaker != null && entry != null && entry.speakerAnimation != null)
			currentSpeaker.playAnimation(Std.string(entry.speakerAnimation));
	}

	function showCurrentDialogueBox():Void
	{
		var entry:Dynamic = currentDialogueEntryData;
		var next:String = entry != null && entry.box != null ? Std.string(entry.box) : '';
		if (currentDialogueBox != null && currentDialogueBox.alive && next == currentDialogueBox.id)
			return;
		if (currentDialogueBox != null)
		{
			remove(currentDialogueBox, true);
			currentDialogueBox.kill();
			currentDialogueBox = null;
		}
		var box:VSDialogueBox = VSDialogues.box(next);
		if (box == null)
			return;
		if (!box.alive)
			box.revive();
		FluxVSliceModules.dispatchTo(box, new ScriptEvent(ScriptEventType.CREATE, true));
		currentDialogueBox = box;
		VSliceAdapter.setZIndex(box, 300);
		box.typingCompleteCallback = onTypingComplete;
		add(box);
		refresh();
	}

	function playDialogueBoxAnimation():Void
	{
		var entry:Dynamic = currentDialogueEntryData;
		if (currentDialogueBox != null && entry != null && entry.boxAnimation != null)
			currentDialogueBox.playAnimation(Std.string(entry.boxAnimation));
	}

	/** Lo que una línea puede cambiar de la caja (V-Slice 0.9): sus sonidos y qué tan rápido escribe. */
	function applyEntry():Void
	{
		var entry:Dynamic = currentDialogueEntryData;
		if (entry == null)
			return;
		if (Std.isOfType(entry.sounds, Array))
			currentDialogueBox.setTypingSounds(entry.sounds, VSDialogues.number(entry.typingVolume, 0.6));
		if (entry.sounds != null && entry.speed != null) // (antes de la 0.9 el "speed" de una línea no hacía nada)
			currentDialogueBox.speed = 1 / Math.max(0.01, VSDialogues.number(entry.speed, 1));
	}

	function onTypingComplete():Void
	{
		if (state == ENDING)
			return;
		state = IDLE;
		// (0.9) una línea que pasa sola a la siguiente
		var entry:Dynamic = currentDialogueEntryData;
		if (entry != null && entry.autoAdvance == true && currentDialogueLine >= VSDialogues.number(entry.autoAdvanceFromLine, 0))
			advanceConversation();
	}

	function clearParts():Void
	{
		if (outroTween != null)
			outroTween.cancel();
		outroTween = null;
		if (music != null)
		{
			FlxTween.cancelTweensOf(music);
			music.stop();
			FlxG.sound.list.remove(music, true);
			music.destroy();
			music = null;
		}
		for (part in ([currentSpeaker, currentDialogueBox] : Array<FlxSprite>))
			if (part != null)
			{
				remove(part, true);
				part.kill();
			}
		currentSpeaker = null;
		currentDialogueBox = null;
		if (backdrop != null)
		{
			FlxTween.cancelTweensOf(backdrop);
			remove(backdrop, true);
			backdrop.destroy();
			backdrop = null;
		}
	}

	// ------------------------------------------------------------- eventos (mismos nombres que en V-Slice)

	public function onCreate(event:ScriptEvent):Void
	{
		currentDialogueEntry = currentDialogueLine = 0;
		state = START;
		dispatchEvent(new DialogueScriptEvent(ScriptEventType.DIALOGUE_START, this, false));
	}

	public function onDialogueStart(event:DialogueScriptEvent):Void
	{
		propagateEvent(event);
		setupMusic();
		setupBackdrop();
		state = OPENING;
		showCurrentDialogueBox();
		playDialogueBoxAnimation();
	}

	public function onDialogueLine(event:DialogueScriptEvent):Void
	{
		propagateEvent(event);
		if (event.eventCanceled)
			return;
		currentDialogueLine++;
		if (currentDialogueLine < currentDialogueLineCount)
		{
			state = SPEAKING;
			if (currentDialogueBox != null)
				currentDialogueBox.appendText(currentDialogueLineString);
			return;
		}
		currentDialogueLine = 0;
		currentDialogueEntry++;
		if (currentDialogueEntry >= currentDialogueEntryCount)
			dispatchEvent(new DialogueScriptEvent(ScriptEventType.DIALOGUE_END, this, false));
		else if (state == IDLE)
		{
			showCurrentDialogueBox();
			playDialogueBoxAnimation();
			state = OPENING;
		}
	}

	public function onDialogueCompleteLine(event:DialogueScriptEvent):Void
	{
		propagateEvent(event);
		if (!event.eventCanceled && currentDialogueBox != null)
			currentDialogueBox.skip();
	}

	public function onDialogueSkip(event:DialogueScriptEvent):Void
	{
		propagateEvent(event);
		if (!event.eventCanceled)
			dispatchEvent(new DialogueScriptEvent(ScriptEventType.DIALOGUE_END, this, false));
	}

	public function onDialogueEnd(event:DialogueScriptEvent):Void
	{
		propagateEvent(event);
		state = ENDING;
	}

	public function onUpdate(event:UpdateScriptEvent):Void
	{
		propagateEvent(event);
		if (event.eventCanceled)
			return;
		if (state == OPENING)
		{
			// (en V-Slice el texto empieza apenas aparece la caja, aunque su animación siga)
			state = SPEAKING;
			showCurrentSpeaker();
			playSpeakerAnimation();
			if (currentDialogueBox != null)
			{
				applyEntry();
				currentDialogueBox.setText(currentDialogueLineString);
			}
			else
				state = IDLE; // sin caja no hay nada que escribir: se pasa con un botón
		}
		else if (state == ENDING && outroTween == null)
			startOutro();
	}

	public function onDestroy(event:ScriptEvent):Void
	{
		propagateEvent(event);
		clearParts();
		clear();
		var done:Void->Void = completeCallback;
		completeCallback = null;
		if (done != null)
			done();
	}

	public function onScriptEvent(event:ScriptEvent):Void
		propagateEvent(event);

	function propagateEvent(event:ScriptEvent):Void
	{
		if (currentDialogueBox != null && currentDialogueBox.exists)
			FluxVSliceModules.dispatchTo(currentDialogueBox, event);
		if (currentSpeaker != null && currentSpeaker.exists)
			FluxVSliceModules.dispatchTo(currentSpeaker, event);
	}

	override function revive():Void
	{
		super.revive();
		alpha = 1;
		visible = true;
	}

	override function update(elapsed:Float):Void
	{
		super.update(elapsed);
		if (this != FluxVSliceModules.conversation || PlayState.instance == null || PlayState.instance.subState != null)
			return;
		// el mismo Enter que eligió la canción no pasa la primera línea
		if (wait > 0)
		{
			wait -= elapsed;
			return;
		}
		var controls:Controls = Controls.instance;
		if (controls.BACK)
			skipConversation();
		else if (controls.ACCEPT || FlxG.mouse.justPressed)
			advanceConversation();
	}

	var wait:Float = 0.2;

	override function destroy():Void
	{
		clearParts();
		super.destroy();
	}
}

/** El personaje que habla (V-Slice: funkin.play.cutscene.dialogue.Speaker). */
@:keep
class VSSpeaker extends FlxSprite implements IVSliceScripted
{
	public var scriptInfo:VSliceClassInfo;
	public var scriptInterp:RuleScriptInterp;

	public var id(default, null):String;
	public var _data:Dynamic;
	public var speakerName(get, never):String;
	public var animOffsets(default, set):Array<Float> = [0, 0];
	public var globalOffsets(default, set):Array<Float> = [0, 0];

	var originalPosition:Array<Float> = [0, 0];

	public function new(id:String, ?params:Dynamic)
	{
		super();
		this.id = id;
		_data = VSDialogues.read('speakers', id);
		if (_data == null)
			_data = {};
		scrollFactor.set();
	}

	function get_speakerName():String
		return _data.name != null ? Std.string(_data.name) : 'UNKNOWN';

	function set_animOffsets(value:Array<Float>):Array<Float>
	{
		animOffsets = value != null ? value : [0, 0];
		place();
		return animOffsets;
	}

	function set_globalOffsets(value:Array<Float>):Array<Float>
	{
		globalOffsets = value != null ? value : [0, 0];
		place();
		return globalOffsets;
	}

	function place():Void
	{
		if (originalPosition == null || globalOffsets == null || animOffsets == null)
			return; // (todavía se está creando)
		setPosition(originalPosition[0] + globalOffsets[0] + animOffsets[0], originalPosition[1] + globalOffsets[1] + animOffsets[1]);
	}

	function load():Void
	{
		alpha = 1;
		var atlas:Dynamic = _data.assetPath != null ? VSPaths.getSparrowAtlas(Std.string(_data.assetPath)) : null;
		if (atlas != null)
			frames = atlas;
		antialiasing = ClientPrefs.data.antialiasing && _data.isPixel != true;
		flipX = _data.flipX == true;
		flipY = _data.flipY == true;
		// V-Slice la centra antes de agrandarla, y el offset se suma a eso
		scale.set(1, 1);
		updateHitbox();
		screenCenter();
		originalPosition = [x, y];
		globalOffsets = VSDialogues.point(_data.offsets);
		setScale(VSDialogues.number(_data.scale, 1));
		VSDialogues.addAnimations(this, _data.animations);
	}

	public function setScale(value:Null<Float>):Void
	{
		scale.set(value != null ? value : 1, value != null ? value : 1);
		updateHitbox();
	}

	public function playAnimation(name:String, restart:Bool = false):Void
	{
		var found:String = VSDialogues.findAnimation(this, name);
		if (found == null)
			return;
		animation.play(found, restart);
		animOffsets = VSDialogues.offsetsOf(_data.animations, found);
	}

	public function hasAnimation(id:String):Bool
		return animation.exists(id);

	public function getCurrentAnimation():String
		return animation.curAnim != null ? animation.curAnim.name : '';

	override function revive():Void
	{
		super.revive();
		visible = true;
		load();
	}

	public function onCreate(event:ScriptEvent):Void
		load();

	public function onDestroy(event:ScriptEvent):Void {}

	public function onScriptEvent(event:ScriptEvent):Void {}

	public function onUpdate(event:UpdateScriptEvent):Void {}

	public function onDialogueStart(event:DialogueScriptEvent):Void {}

	public function onDialogueCompleteLine(event:DialogueScriptEvent):Void {}

	public function onDialogueLine(event:DialogueScriptEvent):Void {}

	public function onDialogueSkip(event:DialogueScriptEvent):Void {}

	public function onDialogueEnd(event:DialogueScriptEvent):Void {}
}

/** La caja con el texto (V-Slice: funkin.play.cutscene.dialogue.DialogueBox). */
@:keep
class VSDialogueBox extends FlxSpriteGroup implements IVSliceScripted
{
	public var scriptInfo:VSliceClassInfo;
	public var scriptInterp:RuleScriptInterp;

	public var id(default, null):String;
	public var _data:Dynamic;
	public var dialogueBoxName(get, never):String;
	public var boxSprite:FlxSprite = null;
	public var textDisplay:FlxTypeText = null;
	public var typingCompleteCallback:Void->Void = null;
	public var animOffsets(default, set):Array<Float> = [0, 0];
	public var globalOffsets(default, set):Array<Float> = [0, 0];

	/** Más grande, más lento (1 es lo normal). */
	public var speed(default, set):Float = 1;

	public var text(get, set):String;

	public function new(id:String, ?params:Dynamic)
	{
		super();
		this.id = id;
		_data = VSDialogues.read('boxes', id);
		if (_data == null)
			_data = {};
		scrollFactor.set();
	}

	function get_dialogueBoxName():String
		return _data.name != null ? Std.string(_data.name) : 'UNKNOWN';

	function set_animOffsets(value:Array<Float>):Array<Float>
	{
		animOffsets = value != null ? value : [0, 0];
		place();
		return animOffsets;
	}

	function set_globalOffsets(value:Array<Float>):Array<Float>
	{
		globalOffsets = value != null ? value : [0, 0];
		place();
		return globalOffsets;
	}

	function place():Void
	{
		if (globalOffsets == null || animOffsets == null)
			return; // (todavía se está creando)
		// V-Slice la centra cuando todavía está vacía: los offsets se cuentan desde el centro de la pantalla
		setPosition(FlxG.width / 2 + globalOffsets[0] + animOffsets[0], FlxG.height / 2 + globalOffsets[1] + animOffsets[1]);
	}

	function set_speed(value:Float):Float
	{
		speed = value;
		if (textDisplay != null)
			textDisplay.delay = value * 0.05;
		return value;
	}

	function get_text():String
		return textDisplay != null ? textDisplay.text : '';

	function set_text(value:String):String
	{
		setText(value);
		return value;
	}

	function load():Void
	{
		clearBox();
		alpha = 1;
		animOffsets = [0, 0];
		globalOffsets = VSDialogues.point(_data.offsets);

		boxSprite = new FlxSprite();
		var atlas:Dynamic = _data.assetPath != null ? VSPaths.getSparrowAtlas(Std.string(_data.assetPath)) : null;
		if (atlas != null)
		{
			boxSprite.frames = atlas;
			VSDialogues.addAnimations(boxSprite, _data.animations);
		}
		else
			boxSprite.visible = false;
		boxSprite.antialiasing = ClientPrefs.data.antialiasing && _data.isPixel != true;
		boxSprite.flipX = _data.flipX == true;
		boxSprite.flipY = _data.flipY == true;
		setScale(VSDialogues.number(_data.scale, 1));
		add(boxSprite);

		var info:Dynamic = _data.text != null ? _data.text : {};
		textDisplay = new FlxTypeText(0, 0, Std.int(VSDialogues.number(info.width, 300)), '', 32);
		var shadow:Null<FlxColor> = info.shadowColor != null ? FlxColor.fromString(Std.string(info.shadowColor)) : null;
		var color:Null<FlxColor> = info.color != null ? FlxColor.fromString(Std.string(info.color)) : null;
		textDisplay.setFormat(VSFonts.find(info.fontFamily != null ? Std.string(info.fontFamily) : null), Std.int(VSDialogues.number(info.size, 32)),
			color != null ? color : FlxColor.BLACK, LEFT, shadow != null ? SHADOW : NONE, shadow != null ? shadow : FlxColor.TRANSPARENT);
		textDisplay.borderSize = VSDialogues.number(info.shadowWidth, 2);
		textDisplay.antialiasing = ClientPrefs.data.antialiasing && _data.isPixel != true;
		textDisplay.completeCallback = onTypingComplete;
		textDisplay.delay = speed * 0.05;
		var click:Dynamic = VSDialogues.typingSound();
		if (click != null)
			textDisplay.sounds = [FlxG.sound.load(click, 0.6)];
		var offsets:Array<Float> = VSDialogues.point(info.offsets);
		textDisplay.setPosition(offsets[0], offsets[1]);
		add(textDisplay);
	}

	function clearBox():Void
	{
		for (part in ([boxSprite, textDisplay] : Array<FlxSprite>))
			if (part != null)
			{
				remove(part, true);
				part.destroy();
			}
		boxSprite = null;
		textDisplay = null;
	}

	public function setScale(value:Null<Float>):Void
	{
		if (boxSprite == null)
			return;
		boxSprite.scale.set(value != null ? value : 1, value != null ? value : 1);
		boxSprite.updateHitbox();
	}

	public function setText(newText:String, ?sounds:Array<Dynamic>, volume:Float = 0.6):Void
	{
		if (sounds != null)
			setTypingSounds(sounds, volume);
		type('', newText);
	}

	/** Sigue en la misma caja, después de lo que ya dice. */
	public function appendText(newText:String, ?sounds:Array<Dynamic>, volume:Float = 0.6):Void
	{
		if (sounds != null)
			setTypingSounds(sounds, volume);
		if (textDisplay != null)
			type(textDisplay.text, newText);
	}

	/** Los sonidos de las letras (se elige uno cada vez). */
	public function setTypingSounds(paths:Array<Dynamic>, volume:Float = 0.6):Void
	{
		if (textDisplay == null)
			return;
		var list:Array<FlxSound> = [];
		for (path in paths)
		{
			var sound:Dynamic = path != null && Std.string(path).length > 0 ? VSPaths.sound(Std.string(path)) : null;
			if (sound != null)
				list.push(FlxG.sound.load(sound, volume));
		}
		textDisplay.sounds = list;
	}

	function type(prefix:String, newText:String):Void
	{
		if (textDisplay == null)
			return;
		textDisplay.prefix = prefix;
		textDisplay.resetText(newText);
		if (newText == null || newText.length == 0)
		{
			textDisplay.text = prefix;
			onTypingComplete(); // (FlxTypeText no avisa si no tiene nada que escribir)
			return;
		}
		textDisplay.start(null, true);
	}

	public function skip():Void
		if (textDisplay != null) textDisplay.skip();

	function onTypingComplete():Void
		if (typingCompleteCallback != null) typingCompleteCallback();

	public function playAnimation(name:String, restart:Bool = false, reversed:Bool = false):Void
	{
		var found:String = boxSprite != null ? VSDialogues.findAnimation(boxSprite, name) : null;
		if (found == null)
			return;
		boxSprite.animation.play(found, restart, reversed);
		animOffsets = VSDialogues.offsetsOf(_data.animations, found);
	}

	public function hasAnimation(id:String):Bool
		return boxSprite != null && boxSprite.animation.exists(id);

	public function getCurrentAnimation():String
		return boxSprite != null && boxSprite.animation.curAnim != null ? boxSprite.animation.curAnim.name : '';

	public function isAnimationFinished():Bool
		return boxSprite == null || boxSprite.animation.curAnim == null || boxSprite.animation.curAnim.finished;

	override function kill():Void
	{
		super.kill();
		clearBox();
	}

	override function revive():Void
	{
		super.revive();
		visible = true;
		alpha = 1;
	}

	public function onCreate(event:ScriptEvent):Void
		load();

	public function onDestroy(event:ScriptEvent):Void {}

	public function onScriptEvent(event:ScriptEvent):Void {}

	public function onUpdate(event:UpdateScriptEvent):Void {}

	public function onDialogueStart(event:DialogueScriptEvent):Void {}

	public function onDialogueCompleteLine(event:DialogueScriptEvent):Void {}

	public function onDialogueLine(event:DialogueScriptEvent):Void {}

	public function onDialogueSkip(event:DialogueScriptEvent):Void {}

	public function onDialogueEnd(event:DialogueScriptEvent):Void {}
}

/** Las conversaciones, cajas y personajes de los mods, con su script si lo tienen. Cada uno es el mismo objeto toda la partida. */
class VSDialogues
{
	static var made:Map<String, FlxSprite> = new Map();

	/** Con la partida se van (sus sprites ya se destruyeron). */
	public static function clear():Void
		made.clear();

	public static function read(folder:String, id:String):Dynamic
	{
		if (id == null || id.length == 0)
			return null;
		var key:String = 'data/dialogue/$folder/$id.json';
		return FluxVSliceMerge.apply(key, FluxVSliceModules.withModFallback(() -> FluxVSliceAssets.readJson(FluxVSliceAssets.findData(key))));
	}

	public static function conversation(id:String):VSConversation
		return cast get('conversations', id, (name, args) -> new FluxScriptedConversation(name, args), () -> new VSConversation(id));

	public static function speaker(id:String):VSSpeaker
		return cast get('speakers', id, (name, args) -> new FluxScriptedSpeaker(name, args), () -> new VSSpeaker(id));

	public static function box(id:String):VSDialogueBox
		return cast get('boxes', id, (name, args) -> new FluxScriptedDialogueBox(name, args), () -> new VSDialogueBox(id));

	static function get(folder:String, id:String, scripted:String->Array<Dynamic>->FlxSprite, plain:Void->FlxSprite):FlxSprite
	{
		if (id == null || id.length == 0)
			return null;
		var key:String = '$folder/$id';
		if (made.exists(key))
			return made.get(key);
		var result:FlxSprite = null;
		var info:VSliceClassInfo = FluxVSliceModules.dialogueClass(folder, id);
		if (info != null)
			result = FluxVSliceModules.createFrom(info, () -> scripted(info.name, [id]));
		if (result == null)
		{
			if (read(folder, id) == null)
			{
				trace('[Flux V-Slice] No está data/dialogue/$folder/$id.json');
				return null;
			}
			result = plain();
		}
		made.set(key, result);
		return result;
	}

	/** El sonido de cada letra: el `pixelText` del mod o el del juego (que en Flux está con los de la semana 6). */
	public static function typingSound():Dynamic
	{
		if (Paths.fileExists('sounds/pixelText.${Paths.SOUND_EXT}', SOUND))
			return VSPaths.sound('pixelText');
		return Paths.returnSound('sounds/pixelText', 'week6', false, false);
	}

	public static function number(value:Dynamic, fallback:Float):Float
	{
		if (value == null)
			return fallback;
		var parsed:Float = Std.parseFloat(Std.string(value));
		return Math.isNaN(parsed) ? fallback : parsed;
	}

	public static function point(value:Dynamic):Array<Float>
		return Std.isOfType(value, Array) ? [number((value : Array<Dynamic>)[0], 0), number((value : Array<Dynamic>)[1], 0)] : [0, 0];

	/** El ease "por pasos" de las pantallas viejas. */
	public static function stepped(steps:Int):Float->Float
		return t -> Math.floor(t * steps) / steps;

	public static function addAnimations(sprite:FlxSprite, list:Dynamic):Void
	{
		if (!Std.isOfType(list, Array) || sprite.frames == null)
			return;
		for (anim in (list : Array<Dynamic>))
		{
			if (anim == null || anim.name == null || anim.prefix == null)
				continue;
			var rate:Float = number(anim.frameRate, 24);
			var indices:Array<Int> = Std.isOfType(anim.frameIndices, Array) ? [for (index in (anim.frameIndices : Array<Dynamic>)) Std.int(index)] : [];
			if (indices.length > 0)
				sprite.animation.addByIndices(anim.name, anim.prefix, indices, '', rate, anim.looped == true, anim.flipX == true, anim.flipY == true);
			else
				sprite.animation.addByPrefix(anim.name, anim.prefix, rate, anim.looped == true, anim.flipX == true, anim.flipY == true);
		}
	}

	/** Si no está "enojado-fuerte", prueba "enojado" y al final "idle". */
	public static function findAnimation(sprite:FlxSprite, name:String):String
	{
		while (name != null)
		{
			if (sprite.animation.exists(name))
				return name;
			var dash:Int = name.lastIndexOf('-');
			name = dash > 0 ? name.substr(0, dash) : (name == 'idle' ? null : 'idle');
		}
		return null;
	}

	public static function offsetsOf(list:Dynamic, name:String):Array<Float>
	{
		if (Std.isOfType(list, Array))
			for (anim in (list : Array<Dynamic>))
				if (anim != null && anim.name == name)
					return point(anim.offsets);
		return [0, 0];
	}
}

/** Las letras de un mod de V-Slice: se piden por su archivo o por el nombre que tienen adentro ("Pixel Arial 11 Bold"). */
@:keep
class VSFonts
{
	static var byName:Map<String, String> = new Map();

	public static function find(name:String):String
	{
		if (name == null || name.length == 0)
			return Paths.font('vcr.ttf');
		#if sys
		var file:String = name.startsWith('assets/fonts/') ? name.substr('assets/fonts/'.length) : name;
		if (file.startsWith('assets/'))
			file = file.substr('assets/'.length); // "assets/ui/fonts/vcr.ttf" (0.9)
		for (option in [file, '$file.ttf', '$file.otf'])
		{
			var path:String = FluxVSliceModules.withModFallback(function():Dynamic {
				var found:String = Paths.modFolders('fonts/$option');
				return FileSystem.exists(found) && !FileSystem.isDirectory(found) ? found : null;
			});
			if (path != null)
				return path;
			if (FileSystem.exists('assets/fonts/$option'))
				return 'assets/fonts/$option';
			if (option.startsWith('ui/fonts/') && FileSystem.exists('assets/fonts/' + option.substr('ui/fonts/'.length)))
				return 'assets/fonts/' + option.substr('ui/fonts/'.length);
		}
		if (openfl.text.Font.enumerateFonts(false).length > 0)
			for (font in openfl.text.Font.enumerateFonts(false))
				if (font.fontName == name)
					return name; // ya la tiene el juego

		// el nombre de adentro del archivo
		var key:String = '${Mods.currentModDirectory}|$name';
		if (!byName.exists(key))
		{
			byName.set(key, null);
			var folders:Array<String> = [for (mod in FluxVSliceModules.enabledMods) Paths.mods('$mod/fonts')];
			if (Mods.currentModDirectory != null && Mods.currentModDirectory.length > 0)
				folders.unshift(Paths.mods('${Mods.currentModDirectory}/fonts'));
			folders.push('assets/fonts');
			for (folder in folders)
			{
				if (!FileSystem.exists(folder) || !FileSystem.isDirectory(folder))
					continue;
				for (entry in FileSystem.readDirectory(folder))
					if (entry.toLowerCase().endsWith('.ttf') || entry.toLowerCase().endsWith('.otf'))
					{
						var font:openfl.text.Font = null;
						try
						{
							font = openfl.text.Font.fromFile('$folder/$entry');
						}
						catch (e:Dynamic) {}
						if (font != null && font.fontName == name && byName.get(key) == null)
							byName.set(key, '$folder/$entry');
					}
			}
		}
		if (byName.get(key) != null)
			return byName.get(key);
		#end
		return Paths.font('vcr.ttf');
	}
}

/** ConversationRegistry, DialogueBoxRegistry y SpeakerRegistry de V-Slice. */
@:keep
class VSDialogueRegistry
{
	public static var conversations:VSDialogueRegistry = new VSDialogueRegistry('conversations', VSDialogues.conversation);
	public static var boxes:VSDialogueRegistry = new VSDialogueRegistry('boxes', VSDialogues.box);
	public static var speakers:VSDialogueRegistry = new VSDialogueRegistry('speakers', VSDialogues.speaker);

	var folder:String;
	var fetch:String->Dynamic;

	public function new(folder:String, fetch:String->Dynamic)
	{
		this.folder = folder;
		this.fetch = fetch;
	}

	public function fetchEntry(id:String):Dynamic
		return fetch(id);

	public function hasEntry(id:String):Bool
		return VSDialogues.read(folder, id) != null;

	public function parseEntryData(id:String):Dynamic
		return VSDialogues.read(folder, id);

	public function listEntryIds():Array<String>
	{
		var list:Array<String> = [];
		#if MODS_ALLOWED
		for (mod in FluxVSliceModules.enabledMods)
			for (id in FluxVSliceLayout.listIds(Paths.mods('$mod/'), 'data/dialogue/$folder/'))
				if (!list.contains(id))
					list.push(id);
		#end
		return list;
	}
}

@:keep
class VSConversationRegistry
{
	public static var instance(get, never):VSDialogueRegistry;

	static function get_instance():VSDialogueRegistry
		return VSDialogueRegistry.conversations;
}

@:keep
class VSDialogueBoxRegistry
{
	public static var instance(get, never):VSDialogueRegistry;

	static function get_instance():VSDialogueRegistry
		return VSDialogueRegistry.boxes;
}

@:keep
class VSSpeakerRegistry
{
	public static var instance(get, never):VSDialogueRegistry;

	static function get_instance():VSDialogueRegistry
		return VSDialogueRegistry.speakers;
}
#end
