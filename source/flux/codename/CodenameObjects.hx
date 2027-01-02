package flux.codename;

#if FLUX_CODENAME_SCRIPTS
import flixel.text.FlxText;
import flux.codename.CodenamePaths.CodenameAssets;
import flux.safety.FluxSafeClasses;
import flux.scripting.FluxScript;
import objects.Character;
import objects.HealthIcon;

using StringTools;

/**
 * Flux Engine: las clases de Codename Engine para los scripts de sus mods (`FunkinSprite`, `CustomShader`, `Paths`, `CoolUtil`,
 * `Options`, `Conductor`...).
 */
class CodenameObjects
{
	/** Una clase por su nombre, sin el paquete; null si no la tenemos. */
	public static function resolve(name:String):Dynamic
	{
		return switch (name)
		{
			case 'PlayState': CodenameGame.current;
			case 'Paths': CodenamePaths;
			case 'Assets': CodenameAssets;
			case 'Conductor': CodenameConductor.instance;
			case 'Options': CodenameOptions.instance;
			case 'CoolUtil': CodenameCoolUtil;
			case 'FunkinSprite', 'FlxAnimate', 'XMLAtlas': CodenameSprite;
			case 'FunkinText': CodenameText;
			case 'CustomShader', 'FunkinShader': CodenameShader;
			case 'Character', 'Boyfriend': Character;
			case 'HealthIcon': HealthIcon;
			case 'Note': objects.Note;
			case 'Strum': objects.StrumNote;
			case 'Alphabet': objects.Alphabet;
			case 'FunkinSound': flixel.sound.FlxSound;
			case 'HudCamera', 'FlxCamera': FlxCamera;
			case 'RotatingSpriteGroup', 'FunkinSpriteGroup', 'FlxSpriteGroup': flixel.group.FlxSpriteGroup.FlxTypedSpriteGroup;
			case 'Flags': FLAGS;
			case 'Logs': CodenameLogs;
			case 'WindowUtils': CodenameWindow.instance;
			case 'FreeplayState': states.FreeplayState;
			case 'MainMenuState': states.MainMenuState;
			case 'StoryMenuState': states.StoryMenuState;
			case 'TitleState': states.TitleState;
			case 'MusicBeatState': backend.MusicBeatState;
			case 'MusicBeatSubstate': backend.MusicBeatSubstate;
			case 'OptionsMenu': options.OptionsState;
			default: null;
		}
	}

	static final FLAGS:Dynamic = {
		VERSION: '1.0.1', SOUND_EXT: 'ogg', VIDEO_EXT: 'mp4', IMAGE_EXT: 'png', DEFAULT_CHARACTER: 'bf', DEFAULT_GIRLFRIEND: 'gf', DEFAULT_OPPONENT: 'dad',
		DEFAULT_STAGE: 'stage', DEFAULT_CAM_ZOOM: 1.05, PIXEL_ART_SCALE: 6, DEFAULT_ICON_SPEED: 1, MAX_CAMERA_ZOOM_MULT: 1.35, customFlags: {}
	};

	/** Lo que Codename le pone a cada script (`Script.getDefaultVariables`), encima de lo de Psych. */
	public static function apply(script:CodenameScript):Void
	{
		for (name in ['PlayState', 'Paths', 'Assets', 'Conductor', 'Options', 'CoolUtil', 'FunkinSprite', 'FlxAnimate', 'FunkinText', 'CustomShader', 'FunkinShader',
			'Character', 'Boyfriend', 'HealthIcon', 'Note', 'Strum', 'HudCamera', 'Alphabet', 'Flags', 'Logs', 'WindowUtils', 'FlxSpriteGroup'])
			script.set(name, resolve(name));
		script.set('Xml', Xml);
		script.set('Sys', FluxSafeSys);
		script.set('FlxAssets', flixel.system.FlxAssets);
		script.set('FlxTypeText', flixel.addons.text.FlxTypeText);
		script.set('Application', lime.app.Application);
		script.set('window', lime.app.Application.current.window);
		script.set('engine', {name: 'Codename Engine', commit: 0, build: 2675, hash: ''});
		script.set('disableScript', function() script.active = false);
		script.set('__script__', script);
		script.set('trace', Reflect.makeVarArgs(function(values:Array<Dynamic>) CodenameLogs.trace(values.join(', '))));
		for (name in ['game', 'state']) script.set(name, CodenameGame.current);
		script.set('importScript', CodenameGame.current.importScript);
		// lo de Psych que acá significa otra cosa, o que taparía un campo del juego o del personaje
		for (name in ['this', 'tween', 'timer', 'wait', 'color', 'lerp', 'clamp', 'playSound', 'playMusic', 'addAnim', 'playAnim', 'screenCenter', 'add', 'insert',
			'remove', 'controls', 'scriptName', 'getProperty', 'setProperty', 'Controls'])
			script.unset(name);
		// (estas cambian el game over y la pausa por otros scripts: todavía no van)
		for (name in ['GameOverSubstate', 'PauseSubState', 'PauseSubstate']) script.set(name, {script: ''});
		// los objetos del escenario, por su nombre
		for (name => sprite in CodenameGame.current.stageSprites())
			if (script.get(name) == null) script.set(name, sprite);
	}

	/** `import` de una clase de Codename. null si no la tenemos (o si es solo un tipo). */
	public static function resolveImport(path:String):Dynamic
		return resolve(path.split('.').pop());

	/** `new Character(...)`, `new FlxSprite(...)`... null para crearlo como siempre. */
	public static function create(cls:Dynamic, name:String, args:Array<Dynamic>):Dynamic
	{
		if (cls == null) return null;
		if (cls == FlxSprite) return new CodenameSprite(CodenameData.num(args[0], 0), CodenameData.num(args[1], 0), args[2]);
		if (cls == Character)
		{
			var character:Character = Character.make(CodenameData.num(args[0], 0), CodenameData.num(args[1], 0), CodenameData.str(args[2], 'bf'), args[3] == true);
			CodenameSinger.of(character);
			CodenameScript.startCharacter(character);
			return character;
		}
		if (cls == HealthIcon) return new HealthIcon(CodenameData.str(args[0], 'face'), args[1] == true);
		if (cls == objects.Alphabet) return new objects.Alphabet(CodenameData.num(args[0], 0), CodenameData.num(args[1], 0), CodenameData.str(args[2], ''), args[3] != false);
		return null;
	}
}

/** `FunkinSprite`, y también los `FlxSprite` de los scripts de Codename: con sus animaciones, offsets y atlas de Animate. */
@:keep
class CodenameSprite extends #if FLUX_ANIMATE animate.FlxAnimate #else FlxSprite #end
{
	public var animOffsets:Map<String, FlxPoint> = new Map<String, FlxPoint>();
	public var extra:Map<String, Dynamic> = new Map<String, Dynamic>();
	public var name:String = null;

	/** `LOCK`: no la cambia el beat. */
	public var lastAnimContext:String = 'DANCE';

	/** `addAnim` con `animType: BEAT`, o `beatAnims` desde el script: las que toca en cada beat. */
	public var beatAnims:Array<Dynamic> = [];
	public var beatInterval:Int = 2;
	public var beatOffset:Int = 0;
	public var skipNegativeBeats:Bool = false;
	public var animEnabled:Bool = true;

	public function new(?x:Float, ?y:Float, ?graphic:Dynamic)
	{
		super(x == null ? 0 : x, y == null ? 0 : y);
		antialiasing = ClientPrefs.data.antialiasing;
		if (graphic == null) return;
		if (Std.isOfType(graphic, String)) loadSprite(graphic);
		else loadGraphic(graphic);
	}

	/** Una imagen con sus animaciones (`.xml`, `.txt`, `.json` o un atlas de Animate), o sin ellas. */
	public function loadSprite(path:String, ?_:Dynamic, ?_:Dynamic):CodenameSprite
	{
		var loaded = CodenamePaths.getFrames(path);
		if (loaded != null) frames = loaded;
		return this;
	}

	public function addAnim(name:String, prefix:String, ?frameRate:Null<Float>, ?looped:Null<Bool>, ?forced:Null<Bool>, ?indices:Array<Int>, ?x:Null<Float>,
			?y:Null<Float>, ?animType:Dynamic, ?label:Null<Bool>):Void
	{
		var fps:Float = frameRate == null ? 24 : frameRate;
		#if FLUX_ANIMATE
		if (library != null) CodenameCharacters.addAtlasAnimation(this, {anim: name, name: prefix, fps: fps, loop: looped == true, indices: indices, label: label == true});
		else
		#end
		if (indices != null && indices.length > 0) animation.addByIndices(name, prefix, indices, '', fps, looped == true);
		else animation.addByPrefix(name, prefix, fps, looped == true);
		if (x != null || y != null) addOffset(name, x, y);
	}

	public function addOffset(name:String, ?x:Null<Float>, ?y:Null<Float>):Void
		animOffsets.set(name, new FlxPoint(x == null ? 0 : x, y == null ? 0 : y));

	public function playAnim(name:String, ?force:Null<Bool>, ?context:String, ?reversed:Null<Bool>, ?frame:Null<Int>):Void
	{
		if (name == null || !animation.exists(name)) return;
		animation.play(name, force != false, reversed == true, frame == null ? 0 : frame);
		var point:FlxPoint = animOffsets.get(name);
		if (point != null) frameOffset.set(point.x, point.y);
		lastAnimContext = context == null ? 'NONE' : context;
	}

	/** Lo que se corre el dibujo sin mover el objeto. En este Flixel es parte de `offset`. */
	public var frameOffset(get, never):FlxPoint;

	var ownOffset:FlxPoint = null;

	function get_frameOffset():FlxPoint
	{
		if (ownOffset == null) ownOffset = CodenameNames.makeFrameOffset(this);
		return ownOffset;
	}

	public function getAnimName():String return animation.name;
	public function hasAnim(name:String):Bool return animation.exists(name);
	public function hasAnimation(name:String):Bool return animation.exists(name);
	public function isAnimFinished():Bool return animation.finished;
	public function removeAnim(name:String):Void animation.remove(name);
	public function stopAnim():Void animation.stop();
	public function stopAnimation():Void animation.stop();

	public function beatHit(beat:Int):Void
	{
		if (!animEnabled || lastAnimContext == 'LOCK' || beatAnims.length == 0 || beatInterval < 1 || (skipNegativeBeats && beat < 0)) return;
		if ((beat + beatOffset) % beatInterval != 0) return;
		var at:Int = Std.int((beat + beatOffset) / beatInterval) % beatAnims.length;
		var anim:Dynamic = beatAnims[at < 0 ? at + beatAnims.length : at];
		if (Std.isOfType(anim, String)) playAnim(anim);
		else if (anim != null && anim.name != null && anim.name != 'none') playAnim(anim.name, anim.forced);
		lastAnimContext = 'DANCE';
	}

	public function makeSolid(width:Float, height:Float, color:FlxColor = FlxColor.WHITE):CodenameSprite
	{
		CodenameCoolUtil.makeSolid(this, width, height, color);
		return this;
	}
}

/** `FunkinText`: un texto con la letra de siempre y borde negro. */
@:keep
class CodenameText extends FlxText
{
	public function new(?x:Float, ?y:Float, ?width:Float, ?text:String, ?size:Int, ?border:Bool)
	{
		super(x == null ? 0 : x, y == null ? 0 : y, width == null ? 0 : width, text, size == null ? 16 : size);
		setFormat(Paths.font('vcr.ttf'), size == null ? 16 : size, FlxColor.WHITE);
		if (border != false)
		{
			borderStyle = OUTLINE;
			borderSize = 1;
			borderColor = 0xFF000000;
		}
		antialiasing = ClientPrefs.data.antialiasing;
	}
}

/** `Conductor` de Codename. */
class CodenameConductor extends CodenameView
{
	public static final instance:CodenameConductor = new CodenameConductor();

	/** En qué paso va la canción (también en la cuenta regresiva, con números negativos). */
	public static function stepNow():Float
	{
		var change = Conductor.getBPMFromSeconds(Conductor.songPosition);
		return change.stepTime + (Conductor.songPosition - change.songTime) / change.stepCrochet;
	}

	public static function beatsPerMeasure():Float
		return CodenameGame.current == null ? 4 : CodenameData.num(CodenameGame.current.chart.meta.beatsPerMeasure, 4);

	override public function getMember(name:String):Dynamic
	{
		return switch (name)
		{
			case 'songPosition': Conductor.songPosition;
			case 'bpm': Conductor.bpm;
			case 'startingBPM': PlayState.SONG.bpm;
			case 'crochet': Conductor.crochet;
			case 'stepCrochet': Conductor.stepCrochet;
			case 'curStep': Math.floor(stepNow());
			case 'curBeat': Math.floor(stepNow() / 4);
			case 'curMeasure': Math.floor(stepNow() / 4 / beatsPerMeasure());
			case 'curStepFloat': stepNow();
			case 'curBeatFloat': stepNow() / 4;
			case 'curMeasureFloat': stepNow() / 4 / beatsPerMeasure();
			case 'beatsPerMeasure', 'beatsPerMesure': beatsPerMeasure();
			case 'stepsPerBeat': 4;
			case 'songOffset': 0.0;
			case 'bpmChangeMap': Conductor.bpmChangeMap;
			case 'getStepForTime': function(time:Float):Float return Conductor.getStep(time);
			case 'getTimeForStep': function(step:Float):Float {
					var change = Conductor.getBPMFromStep(step);
					return change.songTime + (step - change.stepTime) * change.stepCrochet;
				};
			default: null;
		}
	}

	override public function setMember(name:String, value:Dynamic):Bool
	{
		if (name == 'songPosition') Conductor.songPosition = value;
		else if (name == 'bpm') Conductor.bpm = value;
		return true;
	}
}

/** `Options` de Codename, con las opciones de Psych. */
class CodenameOptions extends CodenameView
{
	public static final instance:CodenameOptions = new CodenameOptions();

	var changed:Map<String, Dynamic> = new Map<String, Dynamic>();

	override public function getMember(name:String):Dynamic
	{
		if (changed.exists(name)) return changed.get(name);
		return switch (name)
		{
			case 'downscroll': ClientPrefs.data.downScroll;
			case 'ghostTapping': ClientPrefs.data.ghostTapping;
			case 'centeredFields': ClientPrefs.data.middleScroll;
			case 'flashingMenu', 'flashingLights': ClientPrefs.data.flashing;
			case 'camZoomOnBeat': ClientPrefs.data.camZooms;
			case 'framerate': ClientPrefs.data.framerate;
			case 'autoPause': ClientPrefs.data.autoPause;
			case 'antialiasing': ClientPrefs.data.antialiasing;
			case 'lowMemoryMode': ClientPrefs.data.lowQuality;
			case 'quality': ClientPrefs.data.lowQuality ? 0 : 1;
			case 'gameplayShaders': ClientPrefs.data.shaders;
			case 'splashesEnabled': ClientPrefs.data.noteSplashes;
			case 'hitWindow': Conductor.safeZoneOffset;
			case 'colorHealthBar', 'naughtyness', 'streamedMusic', 'streamedVocals': true;
			// (week6PixelPerfect hace zoom con un shader que no está en los mods)
			case 'week6PixelPerfect', 'devMode', 'betaUpdates', 'intensiveBlur', 'charterEnablePlaytestScripts', 'gpuOnlyBitmaps': false;
			case 'songOffset': 0.0;
			case 'volumeMusic', 'volumeSFX', 'volumeVocals': 1.0;
			default: null;
		}
	}

	/** Un script puede cambiar una opción para él: la del jugador queda como estaba. */
	override public function setMember(name:String, value:Dynamic):Bool
	{
		changed.set(name, value);
		return true;
	}

	public static function reset():Void
		instance.changed = new Map<String, Dynamic>();
}

/** `WindowUtils` de Codename: el título de la ventana (al salir de la canción vuelve a ser el de siempre). */
class CodenameWindow extends CodenameView
{
	public static final instance:CodenameWindow = new CodenameWindow();

	override public function getMember(name:String):Dynamic
	{
		return switch (name)
		{
			case 'title', 'winTitle', 'endTitle': lime.app.Application.current.window.title;
			case 'resetTitle', 'resetAffixes', 'updateTitle', 'resetClosing', 'init': function() flux.window.FluxWindowEvents.title('');
			default: '';
		}
	}

	override public function setMember(name:String, value:Dynamic):Bool
	{
		if (name == 'title' || name == 'winTitle' || name == 'endTitle') flux.window.FluxWindowEvents.title(Std.string(value));
		return true;
	}
}

/** `Logs` de Codename: a la consola. */
@:keep
class CodenameLogs
{
	static function write(text:Dynamic):Void haxe.Log.trace('[SK Codename] $text', null);

	public static function trace(text:Dynamic, ?_:Dynamic, ?_:Dynamic, ?_:Dynamic):Void write(text);
	public static function infos(text:Dynamic, ?_:Dynamic, ?_:Dynamic):Void write(text);
	public static function verbose(text:Dynamic, ?_:Dynamic, ?_:Dynamic):Void write(text);
	public static function success(text:Dynamic, ?_:Dynamic, ?_:Dynamic):Void write(text);
	public static function warn(text:Dynamic, ?_:Dynamic, ?_:Dynamic):Void write(text);
	public static function error(text:Dynamic, ?_:Dynamic, ?_:Dynamic):Void write(text);
}

/** `CoolUtil` de Codename Engine (Codename Crew, Apache 2.0). */
@:keep
class CodenameCoolUtil
{
	public static function getFPSRatio(ratio:Float):Float
		return FlxMath.bound(ratio * 60 * FlxG.elapsed, 0, 1);

	public static function fpsLerp(from:Float, to:Float, ratio:Float):Float
		return FlxMath.lerp(from, to, getFPSRatio(ratio));

	public static function coolLerp(from:Float, to:Float, ratio:Float):Float
		return fpsLerp(from, to, ratio);

	public static function lerpColor(from:Int, to:Int, ratio:Float):Int
		return FlxColor.interpolate(from, to, getFPSRatio(ratio));

	public static function bound(value:Float, min:Float, max:Float):Float
		return FlxMath.bound(value, min, max);

	public static function maxInt(a:Int, b:Int):Int return a > b ? a : b;
	public static function minInt(a:Int, b:Int):Int return a < b ? a : b;

	public static function quantize(value:Float, step:Float):Float
		return Math.fround(value * step) / step;

	public static function floorDecimal(value:Float, decimals:Int):Float
		return CoolUtil.floorDecimal(value, decimals);

	public static function numberArray(max:Int, ?min:Int):Array<Int>
		return [for (i in (min == null ? 0 : min)...max) i];

	public static function last(list:Array<Dynamic>):Dynamic
		return list[list.length - 1];

	public static function addZeros(text:String, count:Int):String
		return text.lpad('0', count);

	public static function addEndZeros(text:String, count:Int):String
		return text.rpad('0', count);

	public static function isNotNull(value:Dynamic):Bool return value != null;

	public static function getDefault(value:Dynamic, fallback:Dynamic):Dynamic
		return value != null ? value : fallback;

	public static function getColorFromDynamic(value:Dynamic):Null<Int>
		return value == null ? null : CodenameEvents.colorOf(value);

	public static function dominantColor(sprite:FlxSprite):Int
		return CoolUtil.dominantColor(sprite);

	public static function coolTextFile(path:String):Array<String>
	{
		var text:String = CodenameAssets.getText(path);
		if (text == null) return [];
		return [for (line in text.trim().split('\n')) if (line.trim().length > 0 && !line.trim().startsWith('#')) line.trim()];
	}

	public static function getFilename(path:String):String
		return new haxe.io.Path(path).file;

	public static function getSizeString(size:Float):String
		return flixel.util.FlxStringUtil.formatBytes(size);

	public static function playMenuSong(?_:Bool):Void
		FlxG.sound.playMusic(Paths.music('freakyMenu'), 0.7);

	public static function playMenuSFX(?kind:Dynamic, ?volume:Null<Float>):Void
		FlxG.sound.play(Paths.sound(switch (kind) { case 1, 'CONFIRM': 'confirmMenu'; case 2, 'CANCEL': 'cancelMenu'; default: 'scrollMenu'; }), volume == null ? 1 : volume);

	public static function openURL(url:String):Void
		CoolUtil.browserLoad(url);

	public static function flxeaseFromString(main:String, suffix:String):Float->Float
		return psychlua.LuaUtils.getTweenEaseByString(main + (suffix == null || main == 'linear' ? '' : suffix));

	public static function makeSolid(sprite:FlxSprite, width:Float, height:Float, ?color:Null<Int>):FlxSprite
	{
		sprite.makeGraphic(1, 1, FlxColor.WHITE);
		if (color != null) sprite.color = color;
		sprite.scale.set(width, height);
		sprite.updateHitbox();
		return sprite;
	}

	public static function setSpriteSize(sprite:FlxSprite, width:Float, height:Float):Void
	{
		sprite.scale.set(width / sprite.frameWidth, height / sprite.frameHeight);
		sprite.updateHitbox();
	}

	public static function setUnstretchedGraphicSize(sprite:FlxSprite, width:Int, height:Int, ?fill:Null<Bool>, ?maxScale:Null<Float>):Void
	{
		sprite.setGraphicSize(width, height);
		sprite.updateHitbox();
		var scale:Float = fill != false ? Math.max(sprite.scale.x, sprite.scale.y) : Math.min(sprite.scale.x, sprite.scale.y);
		if (maxScale != null && maxScale > 0 && scale > maxScale) scale = maxScale;
		sprite.scale.set(scale, scale);
	}

	public static function pushOnce(list:Array<Dynamic>, value:Dynamic):Void
		if (!list.contains(value)) list.push(value);
}
#end
