package flux.vslice.api;

#if FLUX_VSLICE_SCRIPTS
import flixel.FlxSprite;
import flixel.util.FlxColor;
import flux.vslice.api.VSliceApi.VSPaths;

using StringTools;

/**
 * FunkinSprite de V-Slice (lo más usado en módulos): create, loadTexture,
 * loadSparrow, makeSolidColor... Las imágenes se buscan con VSPaths.
 */
@:keep
class VSFunkinSprite extends #if FLUX_ANIMATE animate.FlxAnimate #else FlxSprite #end
{
	public function new(x:Float = 0, y:Float = 0, ?graphic:Dynamic)
	{
		super(x, y);
		if (graphic != null)
		{
			// en V-Slice suele ser Paths.image('x'); en Flux eso ya es la imagen
			if (Std.isOfType(graphic, String))
				loadTexture(graphic);
			else
				loadGraphic(graphic);
		}
	}

	/** Precarga una imagen (en Psych las imágenes ya quedan guardadas al cargarlas). */
	public static function cacheTexture(key:Dynamic):Void
		flux.vslice.api.VSliceApi.VSFunkinMemory.cacheTexture(key);

	public static function cacheSparrow(key:Dynamic):Void
		flux.vslice.api.VSliceApi.VSFunkinMemory.cacheTexture(key);

	public static function cachePacker(key:Dynamic):Void
		flux.vslice.api.VSliceApi.VSFunkinMemory.cacheTexture(key);

	public static function isTextureCached(key:Dynamic):Bool
		return key != null;

	public static function create(x:Float = 0, y:Float = 0, ?key:String):VSFunkinSprite
	{
		var sprite:VSFunkinSprite = new VSFunkinSprite(x, y);
		if (key != null)
			sprite.loadTexture(key);
		return sprite;
	}

	public static function createSparrow(x:Float = 0, y:Float = 0, key:String):VSFunkinSprite
	{
		var sprite:VSFunkinSprite = new VSFunkinSprite(x, y);
		sprite.loadSparrow(key);
		return sprite;
	}

	public static function createPacker(x:Float = 0, y:Float = 0, key:String):VSFunkinSprite
	{
		var sprite:VSFunkinSprite = new VSFunkinSprite(x, y);
		sprite.loadPacker(key);
		return sprite;
	}

	public function loadTexture(key:String):VSFunkinSprite
	{
		var graphic:Dynamic = VSPaths.image(key);
		if (graphic != null)
			loadGraphic(graphic);
		return this;
	}

	public function loadSparrow(key:String):VSFunkinSprite
	{
		var atlas:Dynamic = VSPaths.getSparrowAtlas(key);
		if (atlas != null)
			frames = atlas;
		return this;
	}

	public function loadPacker(key:String):VSFunkinSprite
	{
		var atlas:Dynamic = VSPaths.getPackerAtlas(key);
		if (atlas != null)
			frames = atlas;
		return this;
	}

	public function makeSolidColor(width:Int, height:Int, color:FlxColor = FlxColor.WHITE):VSFunkinSprite
	{
		makeGraphic(1, 1, color);
		scale.set(width, height);
		updateHitbox();
		return this;
	}

	#if FLUX_ANIMATE
	// ----- Atlas de Adobe Animate (las mismas funciones del FunkinSprite de V-Slice, licencia Apache 2.0) -----

	public static function createTextureAtlas(x:Float = 0, y:Float = 0, key:String, ?assetLibrary:String, ?settings:Dynamic):VSFunkinSprite
		return new VSFunkinSprite(x, y).loadTextureAtlas(key, assetLibrary, settings);

	/** Carga el atlas de la carpeta `images/<key>/`. */
	public function loadTextureAtlas(key:String, ?assetLibrary:String, ?settings:Dynamic):VSFunkinSprite
	{
		applyStageMatrix = settings != null && settings.applyStageMatrix == true;
		useRenderTexture = settings != null && settings.useRenderTexture == true;
		var atlas:Dynamic = flux.vslice.modules.FluxVSliceModules.withModFallback(function():Dynamic
			return flux.vslice.FluxVSliceAtlas.load(key, assetLibrary, settings));
		if (atlas == null)
			throw 'No está el atlas "$key" (images/$key/Animation.json)';
		frames = atlas;
		return this;
	}

	/** Las etiquetas de la línea de tiempo principal. */
	public function getFrameLabelList():Array<String>
	{
		var labels:Array<String> = [];
		if (library != null)
			for (layer in library.timeline.layers)
				for (frame in layer.frames)
					if (frame.name.trim().length > 0)
						labels.push(frame.name.rtrim());
		return labels;
	}

	public function getFrameLabel(name:String, ?timeline:animate.internal.Timeline):animate.internal.Frame
	{
		if (library == null)
			return null;
		for (layer in (timeline != null ? timeline : this.timeline).layers)
			for (frame in layer.frames)
				if (frame.name == name)
					return frame;
		return null;
	}

	public function listAnimations():Array<String>
		return getFrameLabelList().concat(animation.getNameList());

	/** El símbolo principal del atlas. */
	public function getDefaultSymbol():String
		return library != null ? library.timeline.name : '';

	/** Las piezas del primer cuadro de un símbolo. */
	public function getSymbolElements(symbol:String):Array<animate.internal.elements.Element>
	{
		var item:animate.internal.SymbolItem = library != null ? library.getSymbol(symbol) : null;
		if (item == null)
			return [];
		var elements:Array<animate.internal.elements.Element> = item.timeline.getElementsAtIndex(0);
		return elements != null ? elements : [];
	}

	public function getFirstElement(symbol:String):animate.internal.elements.Element
		return getSymbolElements(symbol)[0];

	/** Cambia el dibujo de un símbolo por otra imagen (null: lo deja vacío). */
	public function replaceSymbolGraphic(symbol:String, ?graphic:Dynamic, adjustScale:Bool = true):Void
	{
		var image:flixel.graphics.FlxGraphic = graphic != null ? (Std.isOfType(graphic, String) ? VSPaths.image(graphic) : flixel.FlxG.bitmap.add(graphic)) : null;
		for (element in getSymbolElements(symbol))
			element.toAtlasInstance().replaceFrame(image != null ? image.imageFrame.frame : null, adjustScale);
	}

	public function scaleElement(element:animate.internal.elements.Element, scale:Float, positionOffset:Float = 0, scaleEverything:Bool = false):Void
	{
		var matrix = element.matrix;
		if (scaleEverything)
		{
			matrix.scale(scale, scale);
			return;
		}
		var pivot = element.parentFrame.convertToSymbol(0, 1).transformationPoint;
		matrix.a += scale;
		matrix.d += scale;
		matrix.tx -= pivot.x * scale + positionOffset;
		matrix.ty -= pivot.y * scale + positionOffset;
	}

	override function initVars()
	{
		super.initVars();
		anim = new VSAtlasController(this);
	}

	/** En un atlas también cuentan las etiquetas y los símbolos que nadie agregó: se agregan solos. */
	public function hasAnimation(id:String):Bool
	{
		if (id == null)
			return false;
		if (animation.exists(id))
			return true;
		if (library == null)
			return false;
		if (getFrameLabelList().contains(id))
			anim.addByFrameLabel(id, id, library.frameRate, false);
		else if (library.existsSymbol(id))
			anim.addBySymbol(id, id, library.frameRate, false);
		else
			return false;
		return true;
	}
	#else
	public function hasAnimation(id:String):Bool
		return animation.getByName(id) != null;
	#end

	public function getCurrentAnimation():String
		return animation.curAnim != null ? animation.curAnim.name : '';

	public function isAnimationFinished():Bool
		return animation.finished;
}

#if FLUX_ANIMATE
/** Como en V-Slice: `anim.play('')` es la línea de tiempo entera, y se puede poner cualquier etiqueta o símbolo. */
class VSAtlasController extends animate.FlxAnimateController
{
	override public function play(animName:String, force:Bool = false, reversed:Bool = false, frame:Int = 0):Void
	{
		var sprite:VSFunkinSprite = cast _sprite;
		if (sprite.library != null)
		{
			if (animName == null || animName.length == 0)
				animName = sprite.getDefaultSymbol();
			if (!sprite.hasAnimation(animName))
				return;
		}
		super.play(animName, force, reversed, frame);
	}
}
#end
#end
