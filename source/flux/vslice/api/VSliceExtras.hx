package flux.vslice.api;

#if FLUX_VSLICE_SCRIPTS
import backend.ClientPrefs;
import backend.Paths;
import flixel.FlxBasic;
import flixel.FlxCamera;
import flixel.FlxG;
import flixel.addons.display.FlxRuntimeShader;
import flixel.group.FlxSpriteGroup;
import flixel.math.FlxPoint;
import flixel.util.FlxSignal;
import flixel.util.FlxSort;
import flux.vslice.modules.VSliceAdapter;
import openfl.utils.AssetType;
import states.PlayState;
import states.stages.objects.SpraycanAtlasSprite;
import substates.GameOverSubstate;

using StringTools;

/*
 * Clases de V-Slice que usan los scripts de canciones, escenarios y personajes, hechas con lo que
 * tiene Psych. Los nombres de V-Slice de cada una están en flux.vslice.modules.VSliceTypes.
 */

/** Bopper: un prop que baila cada tantos beats (`new Bopper(1)`). */
@:keep
class VSBopper extends flux.vslice.VSliceProp
{
	public function new(danceEvery:Float = 0)
	{
		super();
		this.danceEvery = danceEvery;
	}
}

/**
 * CreditsDataHandler de V-Slice: un módulo puede sumar gente a los créditos del juego (CREDITS_DATA.entries). En Flux los
 * créditos de un mod de V-Slice salen de sus "contributors" (_polymod_meta.json, ver states.CreditsState); esto está para
 * que esos módulos no fallen.
 */
@:keep
class VSCreditsDataHandler
{
	public static var CREDITS_DATA:Dynamic = {entries: []};

	public static function fetchBackerEntries():Array<String>
		return [];
}

/** SortUtil: `grupo.sort(SortUtil.byZIndex, FlxSort.ASCENDING)`. */
@:keep
class VSSortUtil
{
	public static function byZIndex(order:Int, a:FlxBasic, b:FlxBasic):Int
		return (a == null || b == null) ? 0 : FlxSort.byValues(order, VSliceAdapter.getZIndex(a), VSliceAdapter.getZIndex(b));

	public static function byStrumtime(order:Int, a:Dynamic, b:Dynamic):Int
		return FlxSort.byValues(order, a.strumTime, b.strumTime);

	public static function noteDataByTime(order:Int, a:Dynamic, b:Dynamic):Int
		return FlxSort.byValues(order, a.time, b.time);

	public static function eventDataByTime(order:Int, a:Dynamic, b:Dynamic):Int
		return FlxSort.byValues(order, a.time, b.time);

	public static function alphabetically(a:String, b:String):Int
	{
		a = a.toUpperCase();
		b = b.toUpperCase();
		return a < b ? -1 : (a > b ? 1 : 0);
	}
}

/** MathUtil. */
@:keep
class VSMathUtil
{
	public static var E(default, never):Float = 2.71828182845904523536;

	public static function logBase(base:Float, value:Float):Float
		return Math.log(value) / Math.log(base);

	public static function exp2(x:Float):Float
		return Math.pow(2, x);

	/** El resto, siempre positivo. */
	public static function mod(a:Float, b:Float):Float
		return a - b * Math.ffloor(a / b);

	public static function fract(x:Float):Float
		return x - Math.ffloor(x);

	public static function lerp(base:Float, target:Float, alpha:Float):Float
		return alpha == 0 ? base : (alpha == 1 ? target : base + (target - base) * alpha);

	public static function snap(base:Float, target:Float, threshold:Float):Float
		return Math.abs(base - target) < threshold ? target : base;

	public static function cameraLerp(lerp:Float):Float
		return lerp * (FlxG.elapsed / (1 / 60));

	public static function coolLerp(base:Float, target:Float, ratio:Float):Float
		return base + cameraLerp(ratio) * (target - base);

	/** Se acerca a `target` sin depender de los FPS: a la mitad del camino cada `halfLife` segundos. */
	public static function smoothLerpDecay(base:Float, target:Float, deltaTime:Float, halfLife:Float):Float
	{
		if (deltaTime == 0 || base == target)
			return base;
		return target + (base - target) * exp2(-deltaTime / halfLife);
	}

	/** Igual, pero llegando casi del todo en `duration` segundos. */
	public static function smoothLerpPrecision(base:Float, target:Float, deltaTime:Float, duration:Float, precision:Float = 0.01):Float
	{
		if (deltaTime == 0 || base == target)
			return base;
		return target + (base - target) * Math.pow(precision, deltaTime / duration);
	}

	public static function smoothLerp(current:Float, target:Float, elapsed:Float, duration:Float, precision:Float = 0.01):Float
		return smoothLerpPrecision(current, target, elapsed, duration, precision);

	public static function gcd(m:Int, n:Int):Int
	{
		m = Std.int(Math.abs(m));
		n = Std.int(Math.abs(n));
		while (n != 0)
		{
			var rest:Int = m % n;
			m = n;
			n = rest;
		}
		return m;
	}

	public static function easeInOutCirc(x:Float):Float
		return x < 0.5 ? (1 - Math.sqrt(1 - Math.pow(2 * x, 2))) / 2 : (Math.sqrt(1 - Math.pow(-2 * x + 2, 2)) + 1) / 2;

	public static function easeInBack(x:Float, c:Float = 1.70158):Float
		return (1 + c) * x * x * x - c * x * x;

	public static function easeOutBack(x:Float, c:Float = 1.70158):Float
		return 1 + (c + 1) * Math.pow(x - 1, 3) + c * Math.pow(x - 1, 2);

	public static function easeInOutBack(x:Float, c:Float = 1.70158):Float
	{
		var k:Float = c * 1.525;
		return x < 0.5 ? (Math.pow(2 * x, 2) * ((k + 1) * 2 * x - k)) / 2 : (Math.pow(2 * x - 2, 2) * ((k + 1) * (x * 2 - 2) + k) + 2) / 2;
	}
}

/** HapticUtil: la vibración de los celulares. En la PC no hace nada. */
@:keep
class VSHapticUtil
{
	public static var hapticsAvailable(default, never):Bool = false;
	public static var defaultVibrationPreset(default, never):Dynamic = null;

	public static function vibrate(?period:Float, ?duration:Float, ?amplitude:Float, ?sharpness:Float, ?targetHapticsModes:Dynamic):Void {}

	public static function vibrateByPreset(?preset:Dynamic):Void {}

	public static function increasingVibrate(?startAmplitude:Float, ?targetAmplitude:Float, ?tweenDuration:Float):Void {}
}

/** TouchUtil: los toques en la pantalla. En la PC, el mouse. */
@:keep
class VSTouchUtil
{
	public static var pressed(get, never):Bool;

	static function get_pressed():Bool
		return FlxG.mouse.pressed;

	public static var justPressed(get, never):Bool;

	static function get_justPressed():Bool
		return FlxG.mouse.justPressed;

	public static var justReleased(get, never):Bool;

	static function get_justReleased():Bool
		return FlxG.mouse.justReleased;

	public static var released(get, never):Bool;

	static function get_released():Bool
		return !FlxG.mouse.pressed;

	public static var justMoved(get, never):Bool;

	static function get_justMoved():Bool
		return FlxG.mouse.justMoved;

	public static var touch(get, never):Dynamic;

	static function get_touch():Dynamic
		return FlxG.mouse;

	public static function overlaps(?object:FlxBasic, ?camera:FlxCamera):Bool
		return object != null && FlxG.mouse.overlaps(object, camera != null ? camera : object.camera);

	public static function overlapsComplex(?object:FlxBasic, ?camera:FlxCamera):Bool
		return overlaps(object, camera);

	public static function pressAction(?object:FlxBasic, ?camera:FlxCamera, useOverlapsComplex:Bool = true):Bool
		return justReleased && (object == null || overlaps(object, camera));
}

/** ControlsHandler (celulares): en la PC siempre hay teclado. */
@:keep
class VSControlsHandler
{
	public static var lastInputTouch(default, never):Bool = false;
	public static var hasExternalInputDevice(default, never):Bool = true;
	public static var usingExternalInputDevice(default, never):Bool = true;
}

/** FullScreenScaleMode (pantallas largas de los celulares): en la PC no hay nada que correr. */
@:keep
class VSFullScreenScaleMode
{
	public static var enabled:Bool = false;
	public static var gameCutoutSize(default, never):FlxPoint = new FlxPoint(0, 0);
	public static var gameNotchSize(default, never):FlxPoint = new FlxPoint(0, 0);
	public static var gameNotchPosition(default, never):FlxPoint = new FlxPoint(0, 0);
	public static var wideScale(default, never):FlxPoint = new FlxPoint(1, 1);
	public static var windowScale(default, never):FlxPoint = new FlxPoint(1, 1);
}

/** CutsceneType: qué pasa cuando termina el video. */
@:keep
class VSCutsceneType
{
	/** Empieza la cuenta regresiva. */
	public static var STARTING(default, never):String = 'STARTING';

	/** Nada: el video va con la canción. */
	public static var MIDSONG(default, never):String = 'MIDSONG';

	/** Termina la canción. */
	public static var ENDING(default, never):String = 'ENDING';
}

/** VideoCutscene.play(Paths.videos('intro'), CutsceneType.STARTING): el video lo muestra Psych (se puede saltar). */
@:keep
class VSVideoCutscene
{
	public static var onVideoStarted(default, never):FlxSignal = new FlxSignal();
	public static var onVideoPaused(default, never):FlxSignal = new FlxSignal();
	public static var onVideoResumed(default, never):FlxSignal = new FlxSignal();
	public static var onVideoRestarted(default, never):FlxSignal = new FlxSignal();
	public static var onVideoEnded(default, never):FlxSignal = new FlxSignal();

	public static function play(filePath:String, ?cutsceneType:String):Void
	{
		var game:PlayState = PlayState.instance;
		if (game == null || filePath == null)
			return;
		var video:Dynamic = game.startVideo(videoName(filePath), cutsceneType == VSCutsceneType.MIDSONG);
		if (video == null)
			return;
		#if VIDEOS_ALLOWED
		var sprite:objects.VideoSprite = video;
		var finish:Void->Void = sprite.finishCallback;
		var skip:Void->Void = sprite.onSkip;
		sprite.finishCallback = function() {
			onVideoEnded.dispatch();
			if (finish != null)
				finish();
		};
		sprite.onSkip = function() {
			onVideoEnded.dispatch();
			if (skip != null)
				skip();
		};
		#end
		onVideoStarted.dispatch();
	}

	/** "mods/MiMod/videos/intro.mp4" -> "intro" (lo que espera startVideo). */
	static function videoName(path:String):String
	{
		var name:String = path.split('\\').join('/');
		var cut:Int = name.lastIndexOf('videos/');
		if (cut >= 0)
			name = name.substr(cut + 'videos/'.length);
		else if (name.indexOf('/') >= 0)
			name = name.substr(name.lastIndexOf('/') + 1);
		for (ext in ['.mp4', '.webm', '.mkv', '.mov', '.avi'])
			if (name.toLowerCase().endsWith(ext))
				name = name.substr(0, name.length - ext.length);
		return name;
	}

	public static function isPlaying():Bool
		return PlayState.instance != null && PlayState.instance.videoCutscene != null;

	/** Termina ya el video, como si se hubiera acabado solo (así lo saltan los scripts). */
	public static function finishVideo(?transitionTime:Float):Void
	{
		#if VIDEOS_ALLOWED
		var video:objects.VideoSprite = current();
		if (video == null)
			return;
		var finish:Void->Void = video.onSkip != null ? video.onSkip : video.finishCallback;
		video.onSkip = null;
		video.finishCallback = null;
		if (finish != null)
			finish();
		video.videoSprite.bitmap.onEndReached.dispatch(); // lo saca de la pantalla
		#end
	}

	public static function destroyVideo():Void
	{
		#if VIDEOS_ALLOWED
		var video:objects.VideoSprite = current();
		if (video == null)
			return;
		PlayState.instance.videoCutscene = null;
		video.destroy();
		#end
	}

	public static function pauseVideo():Void
	{
		#if VIDEOS_ALLOWED
		if (current() != null)
			current().pause();
		onVideoPaused.dispatch();
		#end
	}

	public static function resumeVideo():Void
	{
		#if VIDEOS_ALLOWED
		if (current() != null)
			current().resume();
		onVideoResumed.dispatch();
		#end
	}

	public static function restartVideo():Void
	{
		#if VIDEOS_ALLOWED
		if (current() == null)
			return;
		current().videoSprite.bitmap.time = 0;
		current().resume();
		onVideoRestarted.dispatch();
		#end
	}

	public static function hideVideo():Void
		setVisible(false);

	public static function showVideo():Void
		setVisible(true);

	static function setVisible(value:Bool):Void
	{
		#if VIDEOS_ALLOWED
		if (current() != null)
			current().visible = value;
		#end
	}

	#if VIDEOS_ALLOWED
	static function current():objects.VideoSprite
		return PlayState.instance != null ? PlayState.instance.videoCutscene : null;
	#end
}

/** Countdown (la cuenta regresiva de la canción). */
@:keep
@:access(states.PlayState)
class VSCountdown
{
	public static var countdownStep(default, never):String = 'BEFORE';
	public static var graphicSuffix:String = '';

	/** El sufijo de los sonidos "3, 2, 1, Go" ("-pixel"). */
	public static var soundSuffix(get, set):String;

	static function get_soundSuffix():String
		return PlayState.instance != null ? PlayState.instance.introSoundsSuffix : '';

	static function set_soundSuffix(value:String):String
	{
		if (PlayState.instance != null)
			PlayState.instance.introSoundsSuffix = value;
		return value;
	}

	public static function performCountdown():Bool
		return PlayState.instance != null && PlayState.instance.startCountdown();

	public static function skipCountdown():Void
	{
		var game:PlayState = PlayState.instance;
		if (game == null || !game.startingSong)
			return;
		if (game.startTimer != null)
			game.startTimer.cancel();
		game.setSongTime(0);
	}

	public static function pauseCountdown():Void
		setTimer(false);

	public static function resumeCountdown():Void
		setTimer(true);

	public static function stopCountdown():Void
	{
		if (PlayState.instance != null && PlayState.instance.startTimer != null)
			PlayState.instance.startTimer.cancel();
	}

	public static function resetCountdown():Void {}

	public static function reset():Void {}

	static function setTimer(active:Bool):Void
	{
		if (PlayState.instance != null && PlayState.instance.startTimer != null)
			PlayState.instance.startTimer.active = active;
	}
}

/**
 * GameOverSubState: los scripts le ponen el final del nombre a la música y al sonido de la muerte
 * (`GameOverSubState.musicSuffix = '-pico'`). Se buscan donde los guarda V-Slice
 * (music/gameplay/gameover/) y, si no están, con los nombres de Psych.
 */
@:keep
class VSGameOverSubState
{
	public static var instance(get, never):Dynamic;

	static function get_instance():Dynamic
		return GameOverSubstate.instance;

	public static var animationSuffix:String = '';

	public static var musicSuffix(default, set):String = '';

	static function set_musicSuffix(value:String):String
	{
		if (value == null)
			value = '';
		GameOverSubstate.loopSoundName = findSound('music', 'gameOver$value', 'gameOver');
		GameOverSubstate.endSoundName = findSound('music', 'gameOverEnd$value', 'gameOverEnd');
		return musicSuffix = value;
	}

	public static var blueBallSuffix(default, set):String = '';

	static function set_blueBallSuffix(value:String):String
	{
		if (value == null)
			value = '';
		GameOverSubstate.deathSoundName = findSound('sounds', 'fnf_loss_sfx$value', 'fnf_loss_sfx');
		return blueBallSuffix = value;
	}

	static function findSound(folder:String, name:String, fallback:String):String
	{
		for (candidate in ['gameplay/gameover/$name', name, fallback])
			if (Paths.fileExists('$folder/$candidate.${Paths.SOUND_EXT}', folder == 'music' ? AssetType.MUSIC : AssetType.SOUND))
				return candidate;
		return fallback;
	}

	public static function playBlueBalledSFX():Void
		FlxG.sound.play(Paths.sound(GameOverSubstate.deathSoundName));

	/** Al empezar una partida Psych vuelve a los sonidos de siempre. */
	public static function reset():Void
	{
		animationSuffix = '';
		musicSuffix = '';
		blueBallSuffix = '';
		GameOverSubstate.resetVariables();
	}
}

/**
 * AdjustColorShader: cambia el tono (grados), la saturación, el brillo y el contraste (-100 a 100) de
 * un sprite. Lo usan los escenarios Erect para teñir a los personajes.
 */
@:keep
class VSAdjustColorShader extends FlxRuntimeShader
{
	public var hue(default, set):Float = 0;
	public var saturation(default, set):Float = 0;
	public var brightness(default, set):Float = 0;
	public var contrast(default, set):Float = 0;

	public function new()
	{
		super('
			#pragma header
			uniform float hue;
			uniform float saturation;
			uniform float brightness;
			uniform float contrast;

			void main()
			{
				vec4 texel = flixel_texture2D(bitmap, openfl_TextureCoordv);
				if (texel.a <= 0.0)
				{
					gl_FragColor = texel;
					return;
				}
				vec3 color = texel.rgb / texel.a;

				// tono: gira el color alrededor del eje gris
				float angle = radians(hue);
				vec3 axis = vec3(0.57735026919);
				color = color * cos(angle) + cross(axis, color) * sin(angle) + axis * dot(axis, color) * (1.0 - cos(angle));

				color += brightness / 255.0;
				color = (color - 0.25) * (1.0 + contrast / 100.0) + 0.25;

				float gray = dot(color, vec3(0.299, 0.587, 0.114));
				color = mix(vec3(gray), color, 1.0 + saturation / 100.0);

				gl_FragColor = vec4(clamp(color, 0.0, 1.0) * texel.a, texel.a);
			}
		');
		hue = 0;
		saturation = 0;
		brightness = 0;
		contrast = 0;
	}

	function set_hue(value:Float):Float
	{
		setFloat('hue', value);
		return hue = value;
	}

	function set_saturation(value:Float):Float
	{
		setFloat('saturation', value);
		return saturation = value;
	}

	function set_brightness(value:Float):Float
	{
		setFloat('brightness', value);
		return brightness = value;
	}

	function set_contrast(value:Float):Float
	{
		setFloat('contrast', value);
		return contrast = value;
	}
}

/**
 * SpraycanAtlasSprite: la lata de 2hot con los nombres y la posición de V-Slice, para los scripts de
 * canciones que la lanzan (en V-Slice es un script del juego base; acá, por dentro, es la de Psych).
 */
@:keep
class VSSpraycan extends FlxSpriteGroup
{
	/** Dónde queda el punto de giro de la lata, contando desde la posición que usan los scripts. */
	static inline var PIVOT_X:Float = 540;

	static inline var PIVOT_Y:Float = 310;

	public var STATE_ARCING(default, never):Int = 2;
	public var STATE_SHOT(default, never):Int = 3;
	public var STATE_IMPACTED(default, never):Int = 4;
	public var currentState:Int = 2;

	var can:SpraycanAtlasSprite;
	var playing:Bool = false;

	public function new(x:Float = 0, y:Float = 0)
	{
		super();
		can = new SpraycanAtlasSprite(PIVOT_X, PIVOT_Y);
		can.canAtlas.visible = can.canAtlas.active = true; // en V-Slice se ve desde que se crea
		can.playAnimation('Can Start');
		add(can);
		setPosition(x, y);
	}

	public function playCanStart():Void
		start(can.playCanStart);

	public function playCanShot():Void
		start(can.playCanShot);

	public function playHitPico():Void
		start(can.playHitPico);

	public function playHitExplosion():Void
		start(can.playHitExplosion);

	function start(action:Void->Void):Void
	{
		playing = true;
		action();
	}

	override public function update(elapsed:Float):Void
	{
		super.update(elapsed);
		// cuando termina todo, la lata se guarda (los scripts la vuelven a usar con revive)
		if (playing && !can.canAtlas.visible && !can.explosion.visible)
		{
			playing = false;
			kill();
		}
	}
}
#end
