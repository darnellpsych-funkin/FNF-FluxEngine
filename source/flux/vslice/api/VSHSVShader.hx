package flux.vslice.api;

#if FLUX_VSLICE_SCRIPTS
import flixel.FlxSprite;
import flixel.system.FlxAssets.FlxShader;
import flixel.util.FlxColor;
import haxe.ds.ObjectMap;
import objects.Note;
import objects.StrumNote;
import shaders.RGBPalette.RGBShaderReference;

/**
 * HSVShader de V-Slice (funkin.graphics.shaders.HSVShader): multiplica el tono, la
 * saturación y el brillo de cada pixel (1, 1, 1 = sin cambios; saturación 0 = gris).
 *
 * En un sprite cualquiera es un shader de verdad, como en V-Slice. Las notas y los
 * receptores de Psych se pintan con su shader RGB (tres colores): a esos no se les
 * cambia el shader, se les cambian los tres colores con el HSV (así sigue funcionando
 * todo lo de Psych, y se ve casi igual que pintar pixel por pixel).
 */
class VSHSVShader extends FlxShader
{
	@:glFragmentSource('
		#pragma header

		uniform float hueMult;
		uniform float satMult;
		uniform float valMult;

		vec3 rgb2hsv(vec3 c)
		{
			vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
			vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
			vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
			float d = q.x - min(q.w, q.y);
			float e = 1.0e-10;
			return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
		}

		vec3 hsv2rgb(vec3 c)
		{
			vec4 K = vec4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
			vec3 p = abs(fract(c.xxx + K.xyz) * 6.0 - K.www);
			return c.z * mix(K.xxx, clamp(p - K.xxx, 0.0, 1.0), c.y);
		}

		void main()
		{
			vec4 color = flixel_texture2D(bitmap, openfl_TextureCoordv);
			if (color.a <= 0.0)
			{
				gl_FragColor = color;
				return;
			}
			vec3 hsv = rgb2hsv(color.rgb / color.a);
			hsv.x *= hueMult;
			hsv.y *= satMult;
			hsv.z *= valMult;
			gl_FragColor = vec4(clamp(hsv2rgb(hsv), 0.0, 1.0) * color.a, color.a);
		}
	')
	public var hue(default, set):Float = 1;
	public var saturation(default, set):Float = 1;
	public var value(default, set):Float = 1;

	public function new(h:Float = 1, s:Float = 1, v:Float = 1)
	{
		super();
		hue = h;
		saturation = s;
		value = v;
	}

	function set_hue(v:Float):Float
	{
		hue = v;
		hueMult.value = [v];
		repaint();
		return v;
	}

	function set_saturation(v:Float):Float
	{
		saturation = v;
		satMult.value = [v];
		repaint();
		return v;
	}

	function set_value(v:Float):Float
	{
		value = v;
		valMult.value = [v];
		repaint();
		return v;
	}

	/** El color con este HSV (lo mismo que hace el shader con cada pixel). */
	public function transform(color:FlxColor):FlxColor
	{
		var h:Float = color.hue / 360 * hue;
		h -= Math.floor(h);
		var sat:Float = color.brightness > 0 ? color.saturation : 0; // el negro no tiene saturación (daba NaN)
		var s:Float = Math.min(Math.max(sat * saturation, 0), 1);
		var v:Float = Math.min(Math.max(color.brightness * value, 0), 1);
		return FlxColor.fromHSB(h * 360, s, v, color.alphaFloat);
	}

	// ----- Notas y receptores de Psych -----

	/** Lo que se pintó: el shader de cada nota o receptor y sus colores de antes. */
	static var painted:ObjectMap<FlxSprite, PaintedSprite> = new ObjectMap();
	static var paintCount:Int = 0;

	/** Para `nota.shader = hsv`: false si no usa el shader RGB de Psych (entonces va como shader normal). */
	public static function paint(target:FlxSprite, shader:VSHSVShader):Bool
	{
		var ref:RGBShaderReference = rgbOf(target);
		if (ref == null)
			return false;

		var info:PaintedSprite = painted.get(target);
		if (info == null)
		{
			info = {shader: shader, r: ref.r, g: ref.g, b: ref.b};
			painted.set(target, info);
			if (++paintCount % 200 == 0)
				forgetDestroyed();
		}
		info.shader = shader;
		apply(target, info);
		return true;
	}

	/** Un shader normal en vez del HSV: vuelven sus colores de antes. */
	public static function unpaint(target:FlxSprite):Void
	{
		var info:PaintedSprite = painted.get(target);
		if (info == null)
			return;
		painted.remove(target);
		var ref:RGBShaderReference = rgbOf(target);
		if (ref != null)
		{
			ref.r = info.r;
			ref.g = info.g;
			ref.b = info.b;
			ref.enabled = ref.enabled;
		}
	}

	/** El HSVShader que un script le puso a esta nota o receptor (o null). */
	public static function of(target:FlxSprite):VSHSVShader
	{
		var info:PaintedSprite = painted.get(target);
		return info != null ? info.shader : null;
	}

	/** Si el shader que tiene es el RGB de Psych (en V-Slice no tendría ninguno). */
	public static function hasPsychShader(target:FlxSprite):Bool
	{
		var ref:RGBShaderReference = target != null ? getRef(target) : null;
		return ref != null && ref.parent != null && target.shader == ref.parent.shader;
	}

	/** Las notas que ya se borraron no se guardan más. */
	public static function forgetDestroyed():Void
	{
		var dead:Array<FlxSprite> = [];
		for (sprite in painted.keys())
			if (!sprite.exists || sprite.frames == null)
				dead.push(sprite);
		for (sprite in dead)
			painted.remove(sprite);
	}

	function repaint():Void
	{
		for (sprite in painted.keys())
		{
			var info:PaintedSprite = painted.get(sprite);
			if (info.shader == this)
				apply(sprite, info);
		}
	}

	static function apply(target:FlxSprite, info:PaintedSprite):Void
	{
		var ref:RGBShaderReference = getRef(target);
		if (ref == null)
			return;
		ref.r = info.shader.transform(info.r);
		ref.g = info.shader.transform(info.g);
		ref.b = info.shader.transform(info.b);
		ref.enabled = ref.enabled; // cambiar un color le vuelve a poner el shader (un receptor en "static" va sin él)
	}

	/** El shader RGB de la nota o receptor, si lo está usando. */
	static function rgbOf(target:FlxSprite):RGBShaderReference
	{
		var ref:RGBShaderReference = getRef(target);
		if (ref == null)
			return null;
		if (Std.isOfType(target, StrumNote))
			return (cast target : StrumNote).useRGBShader ? ref : null; // en "static" se apaga solo
		return ref.enabled ? ref : null;
	}

	static function getRef(target:FlxSprite):RGBShaderReference
	{
		if (Std.isOfType(target, Note))
			return (cast target : Note).rgbShader;
		if (Std.isOfType(target, StrumNote))
			return (cast target : StrumNote).rgbShader;
		return null;
	}
}

typedef PaintedSprite =
{
	var shader:VSHSVShader;
	var r:FlxColor;
	var g:FlxColor;
	var b:FlxColor;
}
#end
