package flux.vslice.api;

#if FLUX_VSLICE_SCRIPTS
import flixel.FlxCamera;
import flixel.FlxObject;
import flixel.FlxSprite;
import flixel.addons.display.FlxRuntimeShader;
import flixel.addons.effects.FlxTrail;
import flixel.graphics.FlxGraphic;
import flixel.graphics.frames.FlxFrame;
import flixel.group.FlxSpriteGroup.FlxTypedSpriteGroup;
import flixel.math.FlxAngle;
import flixel.math.FlxMath;
import flixel.math.FlxPoint;
import flixel.sound.FlxSound;
import flixel.system.FlxAssets.FlxShader;
import flixel.util.FlxColor;
import flixel.util.FlxTimer;
import openfl.display.BitmapData;
import openfl.filters.ColorMatrixFilter;
#if funkin.vis
import funkin.vis.dsp.SpectralAnalyzer;
#end

using StringTools;

/**
 * Efectos, sombreadores y sprites de V-Slice que usan sus scripts y que Psych no tiene.
 *
 * Los que dicen "de V-Slice" salen de su código fuente (https://github.com/FunkinCrew/Funkin, licencia Apache 2.0),
 * adaptados a Flux. Los demás son de Flux, con las mismas funciones para que el script no note la diferencia.
 */
class VSliceGraphics
{
	/** `Paths.image('x')` es una ruta en V-Slice y una imagen en Flux: de cualquiera de las dos, sus píxeles. */
	public static function bitmapOf(value:Dynamic):BitmapData
	{
		if (Std.isOfType(value, String))
			value = VSliceApi.VSPaths.image(value);
		if (Std.isOfType(value, FlxGraphic))
			return (cast value : FlxGraphic).bitmap;
		return Std.isOfType(value, BitmapData) ? cast value : null;
	}
}

/**
 * DropShadowShader, de V-Slice: el borde de luz de los personajes (el color, el ángulo y la distancia de la luz), con
 * los cuatro ajustes de color. El "Adjust Color" es de Rozebud (ThatRozebudDude).
 */
@:keep
class VSDropShadowShader extends FlxShader
{
	public var color(default, set):FlxColor;

	/** De dónde viene la luz: 0 derecha, 90 arriba, 180 izquierda, 270 abajo. */
	public var angle(default, set):Float;

	/** El tamaño, en píxeles de la imagen. */
	public var distance(default, set):Float;

	public var strength(default, set):Float;

	/** Lo que es más oscuro que esto (los contornos) no se ilumina. */
	public var threshold(default, set):Float;

	public var antialiasAmt(default, set):Float;

	/** Con una segunda imagen (su canal azul) se puede dar otro `threshold` a una parte del dibujo. */
	public var useAltMask(default, set):Bool;

	public var altMaskImage(default, set):BitmapData;
	public var maskThreshold(default, set):Float;

	/** El sprite que lo usa: de ahí sale el cuadro que se está viendo. */
	public var attachedSprite(default, set):FlxSprite;

	public var baseHue(default, set):Float;
	public var baseSaturation(default, set):Float;
	public var baseBrightness(default, set):Float;
	public var baseContrast(default, set):Float;

	public function setAdjustColor(b:Float, h:Float, c:Float, s:Float):Void
	{
		baseBrightness = b;
		baseHue = h;
		baseContrast = c;
		baseSaturation = s;
	}

	function set_baseHue(val:Float):Float
	{
		hue.value = [val];
		return baseHue = val;
	}

	function set_baseSaturation(val:Float):Float
	{
		saturation.value = [val];
		return baseSaturation = val;
	}

	function set_baseBrightness(val:Float):Float
	{
		brightness.value = [val];
		return baseBrightness = val;
	}

	function set_baseContrast(val:Float):Float
	{
		contrast.value = [val];
		return baseContrast = val;
	}

	function set_threshold(val:Float):Float
	{
		thr.value = [val];
		return threshold = val;
	}

	function set_antialiasAmt(val:Float):Float
	{
		AA_STAGES.value = [val];
		return antialiasAmt = val;
	}

	function set_color(col:FlxColor):FlxColor
	{
		dropColor.value = [col.red / 255, col.green / 255, col.blue / 255];
		return color = col;
	}

	function set_angle(val:Float):Float
	{
		ang.value = [val * FlxAngle.TO_RAD];
		return angle = val;
	}

	function set_distance(val:Float):Float
	{
		dist.value = [val];
		return distance = val;
	}

	function set_strength(val:Float):Float
	{
		str.value = [val];
		return strength = val;
	}

	function set_attachedSprite(spr:FlxSprite):FlxSprite
	{
		attachedSprite = spr;
		if (spr == null)
			return spr;
		updateFrameInfo(spr.frame);
		#if FLUX_ANIMATE
		// un atlas de Animate son muchas piezas: para que la luz vaya en el borde de todo el dibujo, primero se juntan
		if (Std.isOfType(spr, animate.FlxAnimate))
		{
			var atlas:animate.FlxAnimate = cast spr;
			if (atlas.isAnimate && !atlas.useRenderTexture)
				atlas.useRenderTexture = true;
		}
		#end
		return spr;
	}

	public function loadAltMask(path:Dynamic):Void
		altMaskImage = VSliceGraphics.bitmapOf(path);

	public function onAttachedFrame(name:String, frameNum:Int, frameIndex:Int):Void
	{
		if (attachedSprite != null)
			updateFrameInfo(attachedSprite.frame);
	}

	/** El rectángulo del cuadro en la imagen (y su giro), para no tomar el borde del cuadro de al lado. */
	public function updateFrameInfo(frame:FlxFrame):Void
	{
		// un atlas de Animate se dibuja primero en una imagen propia, y la ocupa entera
		var whole:Bool = frame == null || frame.uv == null;
		#if FLUX_ANIMATE
		if (Std.isOfType(attachedSprite, animate.FlxAnimate) && (cast attachedSprite : animate.FlxAnimate).isAnimate)
			whole = true;
		#end
		// en Flixel 5 el ancho y el alto de `uv` son en realidad el borde derecho y el de abajo
		uFrameBounds.value = whole ? [0, 0, 1, 1] : [frame.uv.x, frame.uv.y, frame.uv.width, frame.uv.height];
		angOffset.value = [whole ? 0 : frame.angle * FlxAngle.TO_RAD];
	}

	function set_altMaskImage(bitmapData:BitmapData):BitmapData
	{
		altMask.input = bitmapData;
		return altMaskImage = bitmapData;
	}

	function set_maskThreshold(val:Float):Float
	{
		thr2.value = [val];
		return maskThreshold = val;
	}

	function set_useAltMask(val:Bool):Bool
	{
		useMask.value = [val];
		return useAltMask = val;
	}

	@:glFragmentSource('
		#pragma header

		uniform vec4 uFrameBounds;

		uniform float ang;
		uniform float dist;
		uniform float str;
		uniform float thr;
		uniform float angOffset;

		uniform sampler2D altMask;
		uniform bool useMask;
		uniform float thr2;

		uniform vec3 dropColor;

		uniform float hue;
		uniform float saturation;
		uniform float brightness;
		uniform float contrast;

		uniform float AA_STAGES;

		const vec3 grayscaleValues = vec3(0.3098039215686275, 0.607843137254902, 0.0823529411764706);
		const float e = 2.718281828459045;

		vec3 applyHueRotate(vec3 aColor, float aHue)
		{
			float angle = radians(aHue);
			mat3 m1 = mat3(0.213, 0.213, 0.213, 0.715, 0.715, 0.715, 0.072, 0.072, 0.072);
			mat3 m2 = mat3(0.787, -0.213, -0.213, -0.715, 0.285, -0.715, -0.072, -0.072, 0.928);
			mat3 m3 = mat3(-0.213, 0.143, -0.787, -0.715, 0.140, 0.715, 0.928, -0.283, 0.072);
			mat3 m = m1 + cos(angle) * m2 + sin(angle) * m3;
			return m * aColor;
		}

		vec3 applySaturation(vec3 aColor, float value)
		{
			if (value > 0.0) { value = value * 3.0; }
			value = (1.0 + (value / 100.0));
			vec3 grayscale = vec3(dot(aColor, grayscaleValues));
			return clamp(mix(grayscale, aColor, value), 0.0, 1.0);
		}

		vec3 applyContrast(vec3 aColor, float value)
		{
			value = (1.0 + (value / 100.0));
			if (value > 1.0)
			{
				value = (((0.00852259 * pow(e, 4.76454 * (value - 1.0))) * 1.01) - 0.0086078159) * 10.0;
				value += 1.0;
			}
			return clamp((aColor - 0.25) * value + 0.25, 0.0, 1.0);
		}

		vec3 applyHSBCEffect(vec3 color)
		{
			color = color + ((brightness) / 255.0);
			color = applyHueRotate(color, hue);
			color = applyContrast(color, contrast);
			color = applySaturation(color, saturation);
			return color;
		}

		vec2 hash22(vec2 p)
		{
			vec3 p3 = fract(vec3(p.xyx) * vec3(.1031, .1030, .0973));
			p3 += dot(p3, p3.yzx + 33.33);
			return fract((p3.xx + p3.yz) * p3.zy);
		}

		float intensityPass(vec2 fragCoord, float curThreshold, bool masked)
		{
			vec4 col = texture2D(bitmap, fragCoord);

			float maskIntensity = 0.0;
			if (masked == true)
				maskIntensity = mix(0.0, 1.0, texture2D(altMask, fragCoord).b);

			if (col.a == 0.0)
				return 0.0;

			float intensity = dot(col.rgb, vec3(0.3098, 0.6078, 0.0823));
			intensity = maskIntensity > 0.0 ? float(intensity > thr2) : float(intensity > thr);
			return intensity;
		}

		// sin suavizar, el corte del umbral deja bordes muy duros
		float antialias(vec2 fragCoord, float curThreshold, bool masked)
		{
			if (AA_STAGES == 0.0)
				return intensityPass(fragCoord, curThreshold, masked);

			const int MAX_AA = 8;

			float AA_TOTAL_PASSES = AA_STAGES * AA_STAGES + 1.0;
			const float AA_JITTER = 0.5;

			float color = intensityPass(fragCoord, curThreshold, masked);
			for (int i = 0; i < MAX_AA * MAX_AA; i++)
			{
				int x = i / MAX_AA;
				int y = i - (MAX_AA * int(i / MAX_AA));

				if (float(x) >= AA_STAGES || float(y) >= AA_STAGES)
					continue;

				vec2 offset = AA_JITTER * (2.0 * hash22(vec2(float(x), float(y))) - 1.0) / openfl_TextureSize.xy;
				color += intensityPass(fragCoord + offset, curThreshold, masked);
			}
			return color / AA_TOTAL_PASSES;
		}

		vec3 createDropShadow(vec3 col, float curThreshold, bool masked)
		{
			// en lo oscuro (los contornos) no hay luz
			float intensity = antialias(openfl_TextureCoordv, curThreshold, masked);

			vec2 imageRatio = vec2(1.0 / openfl_TextureSize.x, 1.0 / openfl_TextureSize.y);

			// el píxel que está en la dirección y a la distancia de la luz
			vec2 checkedPixel = vec2(openfl_TextureCoordv.x + (dist * cos(ang + angOffset) * imageRatio.x),
				openfl_TextureCoordv.y - (dist * sin(ang + angOffset) * imageRatio.y));

			float dropShadowAmount = 0.0;
			if (checkedPixel.x > uFrameBounds.x && checkedPixel.y > uFrameBounds.y && checkedPixel.x < uFrameBounds.z && checkedPixel.y < uFrameBounds.w)
				dropShadowAmount = texture2D(bitmap, checkedPixel).a;

			col.rgb += dropColor.rgb * ((1.0 - (dropShadowAmount * str)) * intensity);
			return col;
		}

		void main()
		{
			vec4 col = texture2D(bitmap, openfl_TextureCoordv);
			vec3 unpremultipliedColor = col.a > 0.0 ? col.rgb / col.a : col.rgb;
			vec3 outColor = applyHSBCEffect(unpremultipliedColor);
			outColor = createDropShadow(outColor, thr, useMask);
			gl_FragColor = vec4(outColor.rgb * col.a, col.a);
		}
	')
	public function new()
	{
		super();

		uFrameBounds.value = [0, 0, 1, 1];
		angle = 0;
		strength = 1;
		distance = 15;
		threshold = 0.1;
		color = FlxColor.WHITE;

		baseHue = 0;
		baseSaturation = 0;
		baseBrightness = 0;
		baseContrast = 0;

		antialiasAmt = 2;
		maskThreshold = 0;
		useAltMask = false;

		angOffset.value = [0];
	}
}

/** TextureSwap, de V-Slice: cambia de a poco el dibujo por el de otra imagen igual (con `amount`, de 0 a 1). */
@:keep
class VSTextureSwap extends FlxShader
{
	public var swappedImage(default, set):BitmapData;
	public var amount(default, set):Float;

	public function loadSwapImage(path:Dynamic):Void
		swappedImage = VSliceGraphics.bitmapOf(path);

	function set_swappedImage(bitmapData:BitmapData):BitmapData
	{
		image.input = bitmapData;
		return swappedImage = bitmapData;
	}

	function set_amount(val:Float):Float
	{
		fadeAmount.value = [val];
		return amount = val;
	}

	@:glFragmentSource('
		#pragma header

		uniform sampler2D image;
		uniform float fadeAmount;

		void main()
		{
			vec4 tex = flixel_texture2D(bitmap, openfl_TextureCoordv);
			vec4 tex2 = flixel_texture2D(image, openfl_TextureCoordv);
			gl_FragColor = mix(tex, vec4(tex2.rgb, tex.a), fadeAmount);
		}
	')
	public function new()
	{
		super();
		this.amount = 1;
	}
}

/** Los nombres de WiggleEffectType, en el orden del sombreador. */
@:keep
class VSWiggleEffectType
{
	public static var DREAMY(default, never):String = 'DREAMY';
	public static var WAVY(default, never):String = 'WAVY';
	public static var HEAT_WAVE_HORIZONTAL(default, never):String = 'HEAT_WAVE_HORIZONTAL';
	public static var HEAT_WAVE_VERTICAL(default, never):String = 'HEAT_WAVE_VERTICAL';
	public static var FLAG(default, never):String = 'FLAG';

	public static var ORDER(default, never):Array<String> = ['DREAMY', 'WAVY', 'HEAT_WAVE_HORIZONTAL', 'HEAT_WAVE_VERTICAL', 'FLAG'];
}

/** WiggleEffectRuntime: `new WiggleEffectRuntime(velocidad, frecuencia, altura, tipo)` y `update(elapsed)` en cada cuadro. */
@:keep
class VSWiggleEffectRuntime extends FlxRuntimeShader
{
	public var effectType(default, set):Dynamic;
	public var waveSpeed(default, set):Float;
	public var waveFrequency(default, set):Float;
	public var waveAmplitude(default, set):Float;

	var time(default, set):Float = 0;

	public function new(speed:Float, freq:Float, amplitude:Float, ?effect:Dynamic)
	{
		super('
			#pragma header
			uniform float uTime;
			uniform float uSpeed;
			uniform float uFrequency;
			uniform float uWaveAmplitude;
			uniform int effectType;

			void main()
			{
				vec2 uv = openfl_TextureCoordv;
				float t = uTime * uSpeed;
				vec2 wave = vec2(0.0, 0.0);
				if (effectType == 0) wave.x = sin(uv.y * uFrequency + t);
				else if (effectType == 1) wave.y = sin(uv.x * uFrequency + t);
				else if (effectType == 2) wave.x = sin(uv.x * uFrequency + t);
				else if (effectType == 3) wave.y = sin(uv.y * uFrequency + t);
				else wave = vec2(sin(uv.x * uFrequency + 5.0 * uv.y + t), sin(uv.y * uFrequency + 10.0 * uv.x + t));
				gl_FragColor = flixel_texture2D(bitmap, uv + wave * uWaveAmplitude);
			}
		');
		waveSpeed = speed;
		waveFrequency = freq;
		waveAmplitude = amplitude;
		effectType = effect != null ? effect : VSWiggleEffectType.DREAMY;
		time = 0;
	}

	public function update(elapsed:Float):Void
		time += elapsed;

	function set_effectType(v:Dynamic):Dynamic
	{
		setInt('effectType', Std.int(Math.max(0, VSWiggleEffectType.ORDER.indexOf(Std.string(v)))));
		return effectType = v;
	}

	function set_waveSpeed(v:Float):Float
	{
		setFloat('uSpeed', v);
		return waveSpeed = v;
	}

	function set_waveFrequency(v:Float):Float
	{
		setFloat('uFrequency', v);
		return waveFrequency = v;
	}

	function set_waveAmplitude(v:Float):Float
	{
		setFloat('uWaveAmplitude', v);
		return waveAmplitude = v;
	}

	function set_time(v:Float):Float
	{
		setFloat('uTime', v);
		return time = v;
	}
}

/** GaussianBlurShader: desenfoca el dibujo (`setAmount`). */
@:keep
class VSGaussianBlurShader extends FlxRuntimeShader
{
	public var amount:Float = 1;

	public function new(amount:Float = 1.0)
	{
		super('
			#pragma header
			uniform float _amount;

			void main()
			{
				vec2 pixel = _amount / openfl_TextureSize.xy;
				vec4 sum = flixel_texture2D(bitmap, openfl_TextureCoordv) * 0.25;
				sum += flixel_texture2D(bitmap, openfl_TextureCoordv + vec2(pixel.x, 0.0)) * 0.125;
				sum += flixel_texture2D(bitmap, openfl_TextureCoordv - vec2(pixel.x, 0.0)) * 0.125;
				sum += flixel_texture2D(bitmap, openfl_TextureCoordv + vec2(0.0, pixel.y)) * 0.125;
				sum += flixel_texture2D(bitmap, openfl_TextureCoordv - vec2(0.0, pixel.y)) * 0.125;
				sum += flixel_texture2D(bitmap, openfl_TextureCoordv + pixel) * 0.0625;
				sum += flixel_texture2D(bitmap, openfl_TextureCoordv - pixel) * 0.0625;
				sum += flixel_texture2D(bitmap, openfl_TextureCoordv + vec2(pixel.x, -pixel.y)) * 0.0625;
				sum += flixel_texture2D(bitmap, openfl_TextureCoordv + vec2(-pixel.x, pixel.y)) * 0.0625;
				gl_FragColor = sum;
			}
		');
		setAmount(amount);
	}

	public function setAmount(value:Float):Void
	{
		amount = value;
		setFloat('_amount', value);
	}
}

/** RetroCameraFade, de V-Slice: los fundidos por pasos de la semana 6. */
@:keep
class VSRetroCameraFade
{
	public static function fadeWhite(camera:FlxCamera, camSteps:Int = 5, time:Float = 1):Void
		run(camera, camSteps, time, 1, true, camSteps + 1);

	public static function fadeFromWhite(camera:FlxCamera, camSteps:Int = 5, time:Float = 1):Void
		run(camera, camSteps, time, 1, false, camSteps);

	public static function fadeToBlack(camera:FlxCamera, camSteps:Int = 5, time:Float = 1):Void
		run(camera, camSteps, time, -1, true, camSteps);

	public static function fadeBlack(camera:FlxCamera, camSteps:Int = 5, time:Float = 1):Void
		run(camera, camSteps, time, -1, false, camSteps + 1);

	/** `light`: 1 hacia el blanco, -1 hacia el negro. `out`: va hacia ese color (o viene de él). */
	static function run(camera:FlxCamera, total:Int, time:Float, light:Float, out:Bool, loops:Int):Void
	{
		if (camera == null || total <= 0)
			return;
		var step:Int = out ? 0 : total;
		if (!out)
			paint(camera, light);
		new FlxTimer().start(time / total, function(_) {
			paint(camera, light * step / total);
			step += out ? 1 : -1;
		}, loops);
	}

	static function paint(camera:FlxCamera, amount:Float):Void
	{
		if (camera.flashSprite == null)
			return; // la cámara ya no está
		var add:Float = amount * 255;
		camera.filters = [
			new ColorMatrixFilter([1, 0, 0, 0, add, 0, 1, 0, 0, add, 0, 0, 1, 0, add, 0, 0, 0, 1, 0])
		];
	}
}

/** Sequence, de V-Slice: una lista de `{time: segundos, callback: función}`. */
@:keep
class VSSequence
{
	public var running(get, set):Bool;
	public var completed(get, never):Bool;

	var timers:Array<FlxTimer> = [];
	var _running:Bool = false;

	public function new(events:Array<Dynamic>, mult:Float = 1, start:Bool = true)
	{
		if (events == null || events.length == 0)
			return;
		for (event in events)
		{
			var callback:Dynamic = event.callback;
			timers.push(new FlxTimer().start((event.time : Float) * Math.max(0, mult), function(timer:FlxTimer) {
				timers.remove(timer);
				if (callback != null)
					Reflect.callMethod(null, callback, []);
			}));
		}
		running = start;
	}

	function get_completed():Bool
		return timers.length == 0;

	function get_running():Bool
		return !completed && _running;

	function set_running(value:Bool):Bool
	{
		if (completed)
			return false;
		for (timer in timers)
			timer.active = value;
		return _running = value;
	}

	public function destroy():Void
	{
		for (timer in timers)
			timer.cancel();
		timers = [];
	}
}

/** FunkTrail, de V-Slice: la estela de un personaje, que tiene en cuenta los offsets de sus animaciones. */
@:keep
class VSFunkTrail extends FlxTrail
{
	public var frameOffset(default, null):FlxPoint = FlxPoint.get();

	override public function update(elapsed:Float):Void
	{
		var saves:Bool = _counter + 1 >= delay && _trailLength >= 1; // en este cuadro guarda una posición
		super.update(elapsed);
		if (!saves || _recentPositions.length == 0 || !Std.isOfType(target, flux.vslice.VSliceProp))
			return; // en Psych los offsets de un personaje van en `offset`, que FlxTrail ya copia
		var prop:flux.vslice.VSliceProp = cast target;
		frameOffset.set(prop.currentOffsets[0] * prop.scale.x, prop.currentOffsets[1] * prop.scale.y);
		_recentPositions[0].subtract(frameOffset.x, frameOffset.y);
		if (members[0] != null)
			members[0].setPosition(_recentPositions[0].x, _recentPositions[0].y);
	}
}

/** IntervalShake, de V-Slice: hace temblar un sprite cada cierto tiempo, cada vez menos. */
@:keep
class VSIntervalShake
{
	static var shaking:Map<FlxObject, FlxTimer> = new Map<FlxObject, FlxTimer>();
	static var places:Map<FlxObject, Array<Float>> = new Map<FlxObject, Array<Float>>();

	public static function shake(object:FlxObject, duration:Float = 1, interval:Float = 0.04, startIntensity:Float = 0, endIntensity:Float = 0,
			?ease:Dynamic, ?onComplete:Dynamic, ?onProgress:Dynamic):Void
	{
		if (object == null || isShaking(object))
			return;
		if (interval <= 0)
			interval = Math.max(FlxG.elapsed, 0.001);
		var elapsed:Float = 0;
		places.set(object, [object.x, object.y]);
		shaking.set(object, new FlxTimer().start(interval, function(timer:FlxTimer) {
			var place:Array<Float> = places.get(object);
			if (place == null)
				return;
			elapsed += interval;
			var scale:Float = duration > 0 ? elapsed / duration : 0;
			if (ease != null)
				scale = 1 - (Reflect.callMethod(null, ease, [scale]) : Float);
			var amount:Float = FlxMath.lerp(endIntensity, startIntensity, scale) * object.width;
			object.x = place[0] + FlxG.random.float(-amount, amount);
			object.y = place[1] + FlxG.random.float(-amount, amount);
			if (onProgress != null)
				Reflect.callMethod(null, onProgress, [timer]);
			if (timer.loops > 0 && timer.loopsLeft == 0)
			{
				stopShaking(object);
				if (onComplete != null)
					Reflect.callMethod(null, onComplete, [timer]);
			}
		}, duration > 0 ? Std.int(duration / interval) : 0));
	}

	public static function isShaking(object:FlxObject):Bool
		return shaking.exists(object);

	public static function stopShaking(object:FlxObject):Void
	{
		var timer:FlxTimer = shaking.get(object);
		if (timer == null)
			return;
		timer.cancel();
		var place:Array<Float> = places.get(object);
		object.setPosition(place[0], place[1]);
		shaking.remove(object);
		places.remove(object);
	}
}

/**
 * ABotVis, de V-Slice: las siete barras de la pantalla de A-Bot, que siguen la música.
 *
 * Mide el sonido con funkin.vis si está en la compilación; si no, las barras se quedan abajo.
 */
@:keep
class VSABotVis extends FlxTypedSpriteGroup<FlxSprite>
{
	static inline var BAR_COUNT:Int = 7;

	public var snd:FlxSound = null;

	#if funkin.vis
	var analyzer:SpectralAnalyzer = null;
	var levels:Array<Bar> = [];
	#end

	public function new(?snd:FlxSound, pixel:Bool = false)
	{
		super();
		this.snd = snd;

		// lo que hay entre una barra y la siguiente
		var stepX:Array<Float> = pixel ? [0, 42, 48, 54, 60, 36, 42] : [0, 59, 56, 66, 54, 52, 51];
		var stepY:Array<Float> = pixel ? [0, -12, -6, 0, 0, 6, 12] : [0, -8, -3.5, -0.4, 0.5, 4.7, 7];
		var bars = VSliceApi.VSPaths.getSparrowAtlas(pixel ? 'characters/abotPixel/aBotVizPixel' : 'characters/abot/aBotViz');
		if (bars == null)
			return;
		var barX:Float = 0;
		var barY:Float = 0;
		for (i in 0...BAR_COUNT)
		{
			barX += stepX[i];
			barY += stepY[i];
			var bar:FlxSprite = new FlxSprite(barX, barY);
			bar.frames = bars;
			bar.antialiasing = !pixel && ClientPrefs.data.antialiasing;
			if (pixel)
				bar.scale.set(6, 6);
			bar.animation.addByPrefix('VIZ', 'viz${i + 1}0', 0);
			bar.animation.play('VIZ', false, false, 1);
			add(bar);
		}
	}

	public function initAnalyzer():Void
	{
		#if funkin.vis
		analyzer = null;
		@:privateAccess
		if (snd == null || snd._channel == null || snd._channel.__audioSource == null)
			return;
		@:privateAccess
		analyzer = new SpectralAnalyzer(snd._channel.__audioSource, BAR_COUNT, 0.1, 40);
		analyzer.minDb = -65;
		analyzer.maxDb = -25;
		analyzer.maxFreq = 22000;
		analyzer.minFreq = 10;
		#if sys analyzer.fftN = 256; #end
		#end
	}

	public function dumpSound():Void
	{
		snd = null;
		#if funkin.vis analyzer = null; #end
	}

	override function draw():Void
	{
		super.draw();
		#if funkin.vis
		if (analyzer != null)
			levels = analyzer.getLevels(levels);
		#end
		var silent:Bool = FlxG.sound.volume == 0 || FlxG.sound.muted;
		for (i in 0...group.members.length)
		{
			var bar:FlxSprite = group.members[i];
			if (bar == null || bar.animation.curAnim == null)
				continue;
			var level:Float = 0;
			#if funkin.vis
			if (analyzer != null && i < levels.length)
				level = levels[i].value;
			#end
			var frame:Int = silent ? 0 : Math.round(level * 6);
			bar.visible = frame > 0; // en silencio no se ve
			bar.animation.curAnim.curFrame = 5 - Std.int(FlxMath.bound(frame - 1, 0, 5)); // el primer dibujo es la barra más alta
		}
	}
}

#if FLUX_ANIMATE
/** El parlante A-Bot de Nene. En V-Slice es un script del juego base; acá usa el dibujo que ya tiene Psych. */
@:keep
class VSABotAtlasSprite extends VSFunkinSprite
{
	public function new(x:Float = 0, y:Float = 0, ?path:String)
	{
		super(x, y);
		loadTextureAtlas(path != null ? path : 'characters/abot/abotSystem', 'shared');
		anim.play('');
		anim.finish();
	}
}

/**
 * FlxAtlasSprite, de los V-Slice anteriores al 0.8.5: `new FlxAtlasSprite(x, y, Paths.animateAtlas('carpeta', 'shared'))`.
 * Ahora es un FunkinSprite más, con las funciones de antes.
 */
@:keep
class VSFlxAtlasSprite extends VSFunkinSprite
{
	public var onAnimationFrame(default, null):flixel.util.FlxSignal.FlxTypedSignal<String->Int->Void> = new flixel.util.FlxSignal.FlxTypedSignal<String->Int->Void>();
	public var onAnimationComplete(default, null):flixel.util.FlxSignal.FlxTypedSignal<String->Void> = new flixel.util.FlxSignal.FlxTypedSignal<String->Void>();
	public var currentAnimation(get, never):String;

	var ignoring:Bool = false;
	var playing:String = '';

	public function new(x:Float = 0, y:Float = 0, ?path:String, ?settings:Dynamic)
	{
		super(x, y);
		if (path != null)
			loadTextureAtlas(path, null, settings);
		animation.callback = function(name:String, frame:Int, index:Int) onAnimationFrame.dispatch(playing, frame);
		animation.finishCallback = function(name:String) {
			ignoring = false;
			onAnimationComplete.dispatch(playing);
		};
	}

	function get_currentAnimation():String
		return playing;

	override public function getCurrentAnimation():String
		return playing;

	public function playAnimation(id:String, restart:Bool = false, ignoreOther:Bool = false, loop:Bool = false, startFrame:Int = 0):Void
	{
		if (ignoring && !ignoreOther && id != playing)
			return;
		if (id == null || id.length == 0)
			id = getDefaultSymbol();
		if (!hasAnimation(id))
		{
			trace('[V-Slice] El atlas no tiene la animación "$id"');
			return;
		}
		playing = id;
		ignoring = ignoreOther;
		anim.play(id, restart, false, startFrame);
		if (animation.curAnim != null)
			animation.curAnim.looped = loop;
	}

	public function isLoopComplete():Bool
		return animation.finished;

	public function stopAnimation():Void
		anim.pause();

	public function cleanupAnimation(name:String):Void
		ignoring = false;
}
#end
#end
