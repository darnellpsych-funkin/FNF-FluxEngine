package flux.graphics;

import openfl.Lib;
import openfl.display.Bitmap;
import openfl.display.BitmapData;
import openfl.display.DisplayObject;
import openfl.display.IBitmapDrawable;
import openfl.display.OpenGLRenderer;
import openfl.display.Stage;
import openfl.display3D.Context3DClearMask;
import openfl.filters.ShaderFilter;
import openfl.geom.ColorTransform;
import openfl.geom.Matrix;

/**
 * SKEngine: SK Options > Optimización > Gráficos, la resolución con la que se dibuja el juego y la de los shaders de las cámaras.
 *
 * - **Resolución de dibujo**: todo el juego se dibuja en una imagen más chica y al final se agranda al tamaño de la ventana.
 * - **Calidad de los shaders**: solo se achica lo que pasa por un shader (las cámaras con efectos); lo demás queda nítido.
 *
 * La llama OpenFL al dibujar (ver FluxRenderMacro), así que acá no se nombra ninguna clase del juego: FluxShaderQuality pone los valores.
 *
 * La idea es de Uli Engine de xUsoCarrusoX3 (https://github.com/xUsoCarrusoX3/Uli-engine, Apache 2.0: "Render Resolution" y
 * "Shader Quality"). Allá se cambió una copia de OpenFL; acá se hizo de nuevo, sumándolo al compilar la versión que haya instalada.
 */
@:access(openfl.display.Bitmap)
@:access(openfl.display.BitmapData)
@:access(openfl.display.DisplayObject)
@:access(openfl.display.DisplayObjectRenderer)
@:access(openfl.display.OpenGLRenderer)
@:access(openfl.display.Stage)
@:access(openfl.display3D.Context3D)
class FluxRenderQuality
{
	/** El alto en píxeles con el que se dibuja el juego (0 = el de la ventana). */
	public static var gameHeight:Int = 0;

	/** El alto en píxeles de lo que pasa por un shader (0 = el de la ventana). */
	public static var shaderHeight:Int = 0;

	/** Si se dibujó algo con un shader desde la última vez que se miró. */
	public static var usedShaders:Bool = false;

	/** El juego entero: un efecto puesto sobre todo (como el filtro de daltonismo) no se achica. */
	public static var wholeGame:DisplayObject = null;

	/**
	 * Cuántos píxeles de dibujo lleva cada píxel de algo con filtros. OpenFL ya sabe dibujar los filtros a otra escala
	 * (la usa en las pantallas de alta densidad): solo hay que darle una más chica.
	 */
	public static function filterRatio(object:DisplayObject, ratio:Float):Float
	{
		if (object == null || object.__filters == null || object == wholeGame) return ratio;
		var shader:Bool = false;
		for (filter in object.__filters)
			if (Std.isOfType(filter, ShaderFilter))
			{
				shader = true;
				break;
			}
		if (!shader) return ratio;
		usedShaders = true;
		if (shaderHeight <= 0 || object.stage == null) return ratio;
		var height:Float = object.stage.stageHeight * ratio;
		return height > shaderHeight ? ratio * shaderHeight / height : ratio;
	}

	/** La escala de la ventana: con esta se recortan las cámaras, aunque lo que se dibuja vaya a otra. */
	public static function clipRatio(renderer:OpenGLRenderer):Float
	{
		var stage:Stage = renderer.__stage != null ? renderer.__stage : Lib.current.stage;
		return stage != null && stage.__renderer != null ? stage.__renderer.__pixelRatio : renderer.__pixelRatio;
	}

	static var target:BitmapData = null;
	static var small:OpenGLRenderer = null;
	static var screen:Bitmap = null;
	static var failed:Bool = false;

	/**
	 * Dibuja el juego en chico y devuelve esa imagen, lista para dibujarla del tamaño de la ventana. Si no hace falta (o la placa
	 * no puede), devuelve lo mismo que recibió y se dibuja como siempre.
	 */
	public static function shrink(renderer:OpenGLRenderer, object:IBitmapDrawable):IBitmapDrawable
	{
		if (renderer.__defaultRenderTarget != null) return object;
		var width:Int = renderer.__displayWidth;
		var height:Int = renderer.__displayHeight;
		if (failed || gameHeight <= 0 || width <= 0 || height <= gameHeight || renderer.__worldTransform == null)
		{
			if (target != null) dispose();
			return object;
		}

		var context = renderer.__context3D;
		var scale:Float = gameHeight / height;
		var smallWidth:Int = Std.int(Math.max(1, Math.round(width * scale)));
		if (target == null || target.width != smallWidth || target.height != gameHeight || !target.__isValid || target.__textureContext != context.__context)
		{
			dispose();
			try target = BitmapData.fromTexture(context.createRectangleTexture(smallWidth, gameHeight, BGRA, true)) catch (e:Dynamic) target = null;
			if (target == null)
			{
				failed = true;
				return object;
			}
			small = new OpenGLRenderer(context, target);
			small.__worldTransform = new Matrix();
			small.__worldColorTransform = new ColorTransform();
			screen = new Bitmap(target, null, true);
			screen.__renderable = true;
			screen.__worldAlpha = 1;
		}

		var scaleX:Float = smallWidth / width;
		small.__stage = renderer.__stage;
		small.__allowSmoothing = renderer.__allowSmoothing;
		small.__pixelRatio = renderer.__pixelRatio * scale;
		small.__upscaled = true;
		small.__setRenderTarget(target);
		small.__worldTransform.copyFrom(renderer.__worldTransform);
		small.__worldTransform.translate(-renderer.__offsetX, -renderer.__offsetY);
		small.__worldTransform.scale(scaleX, scale);
		small.__copyShader(renderer);

		var color:Array<Float> = renderer.__stage != null ? renderer.__stage.__colorSplit : [0, 0, 0];
		context.setScissorRectangle(null);
		context.setRenderToTexture(target.getTexture(context), true);
		context.clear(color[0], color[1], color[2], 1, 0, 0, Context3DClearMask.COLOR);
		target.__drawGL(object, small);
		context.setRenderToBackBuffer();

		// del tamaño de la ventana, deshaciendo lo que el dibujo de siempre le va a sumar
		var matrix:Matrix = screen.__renderTransform;
		matrix.setTo(1 / scaleX, 0, 0, 1 / scale, renderer.__offsetX, renderer.__offsetY);
		var undo:Matrix = renderer.__worldTransform.clone();
		undo.invert();
		matrix.concat(undo);
		return screen;
	}

	static function dispose():Void
	{
		if (target != null) target.dispose();
		target = null;
		small = null;
		screen = null;
	}
}
