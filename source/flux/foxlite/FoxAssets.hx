package flux.foxlite;

#if FEATURE_FOXLITE
import haxe.io.Bytes;
import lime.app.Future;
import lime.graphics.Image;
import lime.utils.Assets;

/**
 * Flux: los archivos que lee FoxLite (modelos, texturas y shaders).
 *
 * FoxLite los pide con `lime.utils.Assets`, que solo conoce los del juego. Esta clase tiene las mismas funciones
 * y además lee los de los mods (`FluxFiles`), también los que están adentro de un `.zip`, y los shaders de
 * FoxLite, que vienen adentro del juego (`FoxShaderFiles`).
 */
class FoxAssets
{
  public static function exists(path:Null<String>):Bool
  {
    if (path == null) return false;
    return isFile(path) || Assets.exists(path) || FoxShaderFiles.exists(path);
  }

  static function isFile(path:String):Bool
  {
    // Lo de `assets/` lo puede reemplazar un mod de V-Slice: eso lo sabe `Assets`.
    if (path.startsWith('assets/') && Assets.exists(path)) return false;
    return FluxFiles.exists(path) && !FluxFiles.isDirectory(path);
  }

  public static function getText(path:String):Null<String>
  {
    if (isFile(path)) return FluxFiles.getContent(path);
    return Assets.exists(path) ? Assets.getText(path) : FoxShaderFiles.get(path);
  }

  public static function getBytes(path:String):Null<Bytes>
  {
    return isFile(path) ? FluxFiles.getBytes(path) : Assets.getBytes(path);
  }

  public static function getImage(path:String):Null<Image>
  {
    if (!isFile(path)) return Assets.getImage(path, false);
    var bytes:Null<Bytes> = FluxFiles.getBytes(path);
    return bytes == null ? null : Image.fromBytes(bytes);
  }

  /**
   * Las imágenes se leen en el momento, como las demás del juego: están listas para el primer cuadro.
   * (En el navegador, las que no se cargaron al principio llegan después.)
   */
  public static function loadImage(path:String, useCache:Bool = false):Future<Image>
  {
    #if html5
    if (!isFile(path) && !Assets.isLocal(path, IMAGE)) return Assets.loadImage(path, useCache);
    #end
    var image:Null<Image> = getImage(path);
    return image == null ? cast Future.withError('No se pudo leer $path') : Future.withValue(image);
  }

  public static function loadBytes(path:String):Future<Bytes>
  {
    return isFile(path) ? Future.withValue(getBytes(path)) : Assets.loadBytes(path);
  }

  /**
   * El nombre de un archivo en un `.gltf` (`mi%20textura.png` es `mi textura.png`).
   */
  public static function decodeUri(uri:String):String
  {
    return uri == null ? '' : uri.replace('+', '%2B').urlDecode();
  }
}
#end
