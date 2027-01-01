package flux.foxlite.away;

#if FEATURE_FOXLITE
import flixel.graphics.FlxGraphic;
import flixel.util.FlxColor;
import flux.foxlite.away.Objects.LightBase;
import foxlite.FoxShader;
import foxlite.material.FoxBlendMode;
import foxlite.material.FoxMaterial;
import foxlite.material.FoxTriangleFace;
import foxlite.renderer.FoxRenderer;
import foxlite.texture.FoxMipFilter;
import foxlite.texture.FoxTexture;
import foxlite.texture.FoxTextureFilter;
import foxlite.texture.FoxWrapMode;
import openfl.display.BitmapData;

/**
 * Flux: cómo se ve un `Mesh` (ver `FluxAway3D`). Como en Away3D, las luces solo le llegan si tiene un `lightPicker`:
 * si no, se ve con sus colores tal cual.
 */
@:keep
class MaterialBase
{
  /**
   * El material de FoxLite.
   */
  public var fox(default, null):FoxMaterial;

  public var name:String = '';
  public var extra:Dynamic = null;
  public var assetType(get, never):String;
  public var lightPicker(default, set):Null<StaticLightPicker> = null;
  public var alpha(default, set):Float = 1;
  public var alphaBlending(default, set):Bool = false;
  public var alphaThreshold(default, set):Float = 0;
  public var bothSides(default, set):Bool = false;
  public var blendMode(default, set):Dynamic = null;
  public var smooth(default, set):Bool = true;
  public var repeat(default, set):Bool = false;
  public var specular(default, set):Float = 1;
  public var gloss(default, set):Float = 50;
  public var ambient:Float = 1;
  public var ambientColor:Int = 0xFFFFFF;
  public var specularColor:Int = 0xFFFFFF;
  public var mipmap:Bool = true;
  public var alphaPremultiplied:Bool = true;

  var tint:FlxColor = FlxColor.WHITE;
  var image:Null<FoxTexture> = null;

  function new()
  {
    fox = FoxMaterial.createBasic(flags());
    fox.culling = FoxTriangleFace.BACK;
    refresh();
  }

  function flags():Array<String>
  {
    var list:Array<String> = ['FOG'];
    if (lightPicker == null) list.push('UNSHADED');
    if (image == null) list.push('SOLID');
    return list;
  }

  /**
   * Pasa todo al material de FoxLite.
   */
  function refresh():Void
  {
    fox.shader = FoxShader.fromAsset(FoxShader.BASIC, flags());
    if (image != null) fox.textures.set('bitmap', image);
    // (Las imágenes vienen con el color ya multiplicado por la transparencia.)
    var share:Float = image == null ? 1 : alpha;
    fox.setColor(FlxColor.fromRGBFloat(tint.redFloat * share, tint.greenFloat * share, tint.blueFloat * share, alpha));
    fox.blendMode = switch (Std.string(blendMode).toLowerCase())
    {
      case 'add' | '0': FoxBlendMode.ADD;
      case 'multiply' | '9': FoxBlendMode.MULTIPLY;
      default: (alpha < 1 || alphaBlending) ? (image == null ? FoxBlendMode.MIX : FoxBlendMode.PREMULTIPLIED_ALPHA) : FoxBlendMode.NONE;
    };
    FoxRenderer.mustRebuildDrawGroups = true;
  }

  /**
   * Los efectos de Away3D (`FogMethod`, `EnvMapMethod`...) no están.
   */
  public function addMethod(method:Dynamic):Void
    Flux3D.onError('addMethod: los efectos de los materiales de Away3D no están en SKEngine.');

  public function removeMethod(method:Dynamic):Void {}

  public function dispose():Void {}

  function get_assetType():String
    return 'material';

  function set_lightPicker(value:Null<StaticLightPicker>):Null<StaticLightPicker>
  {
    lightPicker = value;
    refresh();
    return value;
  }

  function set_alpha(value:Float):Float
  {
    alpha = value;
    refresh();
    return value;
  }

  function set_alphaBlending(value:Bool):Bool
  {
    alphaBlending = value;
    refresh();
    return value;
  }

  function set_alphaThreshold(value:Float):Float
    return alphaThreshold = fox.alphaScissor = value;

  function set_bothSides(value:Bool):Bool
  {
    fox.culling = value ? FoxTriangleFace.NONE : FoxTriangleFace.BACK;
    return bothSides = value;
  }

  function set_blendMode(value:Dynamic):Dynamic
  {
    blendMode = value;
    refresh();
    return value;
  }

  function set_smooth(value:Bool):Bool
  {
    smooth = value;
    filterImage();
    return value;
  }

  function set_repeat(value:Bool):Bool
  {
    repeat = value;
    filterImage();
    return value;
  }

  function set_specular(value:Float):Float
  {
    var level:Float = Math.max(0, value) * 0.5;
    fox.setSpecularLevels(level, level, level);
    return specular = value;
  }

  function set_gloss(value:Float):Float
  {
    fox.setRoughness(Math.max(0.05, Math.min(1, 1 - value / 100)));
    return gloss = value;
  }

  function filterImage():Void
  {
    if (image == null) return;
    image.filter = smooth ? FoxTextureFilter.LINEAR : FoxTextureFilter.NEAREST;
    image.wrapMode = repeat ? FoxWrapMode.REPEAT : FoxWrapMode.CLAMP;
  }
}

/**
 * Los materiales que trae un modelo.
 */
@:keep
class LoadedMaterial extends MaterialBase
{
  var parts:Array<{material:FoxMaterial, flags:Array<String>, blendMode:FoxBlendMode}>;

  public function new(materials:Array<FoxMaterial>)
  {
    parts = [
      for (material in materials)
        {
          material: material,
          flags: material.shader == null ? ['FOG'] : material.shader.shaderDefines.filter(flag -> flag != 'UNSHADED'),
          blendMode: material.blendMode
        }
    ];
    super();
  }

  override function refresh():Void
  {
    for (part in parts)
    {
      part.material.shader = FoxShader.fromAsset(FoxShader.BASIC, lightPicker == null ? part.flags.concat(['UNSHADED']) : part.flags);
      part.material.setAlpha(alpha);
      part.material.blendMode = alpha < 1 && part.blendMode == FoxBlendMode.NONE ? FoxBlendMode.MIX : part.blendMode;
    }
    FoxRenderer.mustRebuildDrawGroups = true;
  }

  override function set_bothSides(value:Bool):Bool
  {
    for (part in parts)
      part.material.culling = value ? FoxTriangleFace.NONE : FoxTriangleFace.BACK;
    return bothSides = value;
  }

  override function set_alphaThreshold(value:Float):Float
  {
    for (part in parts)
      part.material.alphaScissor = value;
    return alphaThreshold = value;
  }
}

/**
 * De un color.
 */
@:keep
class ColorMaterial extends MaterialBase
{
  public var color(get, set):Int;

  public function new(color:Int = 0xCCCCCC, alpha:Float = 1)
  {
    super();
    this.color = color;
    this.alpha = alpha;
  }

  function get_color():Int
    return tint.rgb;

  function set_color(value:Int):Int
  {
    tint = 0xFF000000 | value;
    refresh();
    return value;
  }
}

/**
 * Con una imagen.
 */
@:keep
class TextureMaterial extends MaterialBase
{
  public var texture(default, set):Null<BitmapTexture> = null;
  public var animateUVs:Bool = false;

  public function new(?texture:Dynamic, smooth:Bool = true, repeat:Bool = false, mipmap:Bool = true, ?anisotropy:Dynamic)
  {
    super();
    @:bypassAccessor this.smooth = smooth;
    @:bypassAccessor this.repeat = repeat;
    this.texture = Cast.bitmapTexture(texture);
  }

  function set_texture(value:Null<BitmapTexture>):Null<BitmapTexture>
  {
    texture = value;
    image = value == null ? null : value.fox;
    filterImage();
    refresh();
    return value;
  }
}

/**
 * Las luces que le llegan a un material. (En FoxLite, a un material con luces le llegan todas las de la escena.)
 */
@:keep
class StaticLightPicker
{
  public var lights:Array<LightBase>;
  public var name:String = '';

  public function new(lights:Array<LightBase>)
    this.lights = lights;

  public function dispose():Void {}
}

/**
 * Una imagen para un material.
 */
@:keep
class BitmapTexture
{
  public var fox(default, null):FoxTexture;
  public var bitmapData(default, set):BitmapData;
  public var width(get, never):Int;
  public var height(get, never):Int;
  public var name:String = '';

  public function new(bitmapData:BitmapData, generateMipmaps:Bool = true)
    this.bitmapData = bitmapData;

  /**
   * (La imagen puede ser de Flixel: no se borra.)
   */
  public function dispose():Void {}

  public function invalidateContent():Void
    bitmapData.getTexture(FoxRenderer.getContext());

  function set_bitmapData(value:BitmapData):BitmapData
  {
    if (fox == null) fox = FoxTexture.wrap(value);
    else
      fox.take(value);
    fox.mipFilter = FoxMipFilter.MIPNONE;
    return bitmapData = value;
  }

  function get_width():Int
    return bitmapData.width;

  function get_height():Int
    return bitmapData.height;
}

/**
 * Las seis imágenes de un `SkyBox`: derecha, izquierda, arriba, abajo, adelante y atrás.
 */
@:keep
class BitmapCubeTexture
{
  public var sides(default, null):Array<BitmapTexture>;

  public function new(posX:Dynamic, negX:Dynamic, posY:Dynamic, negY:Dynamic, posZ:Dynamic, negZ:Dynamic)
    sides = [for (side in [posX, negX, posY, negY, posZ, negZ]) Cast.bitmapTexture(side)];

  public function dispose():Void {}
}

/**
 * Las imágenes, vengan como vengan: un `BitmapData`, un `FlxGraphic` o el nombre de un archivo.
 */
@:keep
class Cast
{
  public static function bitmapTexture(data:Dynamic):Null<BitmapTexture>
  {
    if (data == null || Std.isOfType(data, BitmapTexture)) return data;
    var bitmap:Null<BitmapData> = bitmapData(data);
    return bitmap == null ? null : new BitmapTexture(bitmap);
  }

  public static function bitmapData(data:Dynamic):Null<BitmapData>
  {
    if (data == null || Std.isOfType(data, BitmapData)) return data;
    if (Std.isOfType(data, FlxGraphic)) return (data : FlxGraphic).bitmap;
    if (Std.isOfType(data, String)) return FluxAway3D.findImage(data);
    var inside:Dynamic = Reflect.getProperty(data, 'bitmapData');
    return Std.isOfType(inside, BitmapData) ? inside : null;
  }
}
#end
