package flux.foxlite;

#if FEATURE_FOXLITE
import flux.foxlite.away.Flx3D;
import flux.foxlite.away.Geometries;
import flux.foxlite.away.Loaders;
import flux.foxlite.away.Materials;
import flux.foxlite.away.Objects;
import flux.foxlite.away.Views;
import foxlite.loaders.FoxLoaderUtil;
import openfl.display.BitmapData;

/**
 * Flux: los scripts de Flx3D, el 3D de Codename Engine y T-Bar Engine (de lunarcleint y Ne_Eo,
 * https://github.com/lunarcleint/3D-HaxeFlixel, MIT), que usan las clases de Away3D (https://github.com/openfl/away3d, Apache 2.0).
 *
 * Away3D no está acá: las clases que más se usan están hechas de nuevo encima de FoxLite (`flux/foxlite/away`), con los mismos
 * nombres, medidas y valores. Así también andan en un celular, y no hay que instalar nada.
 */
class FluxAway3D
{
  static final NAMES:Map<String, Dynamic> = [
    'Flx3DView' => Flx3DView, 'FlxView3D' => FlxView3D, 'Flx3DCamera' => Flx3DCamera, 'Flx3DUtil' => Flx3DUtil,
    'ObjectContainer3D' => ObjectContainer3D, 'Scene3D' => Scene3D, 'Mesh' => Mesh, 'Sprite3D' => Sprite3D, 'SkyBox' => SkyBox,
    'Camera3D' => Camera3D, 'PerspectiveLens' => PerspectiveLens, 'OrthographicLens' => OrthographicLens, 'View3D' => View3D,
    'DirectionalLight' => DirectionalLight, 'PointLight' => PointLight, 'StaticLightPicker' => StaticLightPicker,
    'ColorMaterial' => ColorMaterial, 'ColorMultiPassMaterial' => ColorMaterial, 'TextureMaterial' => TextureMaterial,
    'TextureMultiPassMaterial' => TextureMaterial, 'BitmapTexture' => BitmapTexture, 'BitmapCubeTexture' => BitmapCubeTexture, 'Cast' => Cast,
    'Geometry' => Geometry, 'CubeGeometry' => CubeGeometry, 'PlaneGeometry' => PlaneGeometry, 'SphereGeometry' => SphereGeometry,
    'CylinderGeometry' => CylinderGeometry, 'ConeGeometry' => ConeGeometry, 'TorusGeometry' => TorusGeometry, 'CapsuleGeometry' => CapsuleGeometry,
    'RegularPolygonGeometry' => RegularPolygonGeometry, 'Loader3D' => Loader3D, 'AssetLoaderContext' => AssetLoaderContext,
    'Asset3DType' => Asset3DType, 'Asset3DEvent' => Asset3DEvent, 'LoaderEvent' => LoaderEvent, 'OBJParser' => ModelParser,
    'DAEParser' => ModelParser, 'AWDParser' => ModelParser, 'MD2Parser' => ModelParser, 'MD5MeshParser' => ModelParser, 'Max3DSParser' => ModelParser
  ];

  /**
   * Una clase de Flx3D o de Away3D (`flx3d.Flx3DView`, `away3d.entities.Mesh`), o `null`.
   */
  public static function resolve(path:String):Dynamic
  {
    var name:String = path.substr(path.lastIndexOf('.') + 1);
    if (!~/^(flixel\.)?(flx3d|away3d)\./i.match(path) && !name.startsWith('Flx3D') && name != 'FlxView3D') return null;
    var found:Dynamic = NAMES.get(name);
    if (found == null) Flux3D.onError('"$path" no está en SKEngine: el 3D de Flx3D y Away3D anda encima de FoxLite, y esa parte falta.');
    return found;
  }

  /**
   * Una imagen por su nombre o su ruta.
   */
  public static function findImage(name:String):Null<BitmapData>
  {
    var graphic:Dynamic = FlxG.bitmap.get(name) ?? Flux3D.imageOf(name);
    if (Std.isOfType(graphic, flixel.graphics.FlxGraphic)) return (graphic : flixel.graphics.FlxGraphic).bitmap;
    var paths:Array<String> = [name, FoxLoaderUtil.filePath(name), FoxLoaderUtil.imagePath(name)];
    if (Std.isOfType(graphic, String)) paths.unshift(graphic);
    for (path in paths)
    {
      if (!FoxAssets.exists(path)) continue;
      var image:Null<lime.graphics.Image> = FoxAssets.getImage(path);
      if (image != null) return FlxG.bitmap.add(BitmapData.fromImage(image), false, path)?.bitmap;
    }
    Flux3D.onError('No está la imagen "$name".');
    return null;
  }
}
#end
