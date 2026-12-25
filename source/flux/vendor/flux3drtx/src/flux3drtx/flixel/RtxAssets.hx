package flux3drtx.flixel;

import flux3drtx.files.RtxModels;
import flux3drtx.gl.RtxGpu;
import flux3drtx.model.RtxTexture;
import flux3drtx.scene.RtxActor;
import flux3drtx.texture.RtxImage;
import flux3drtx.texture.RtxTextures;
import haxe.io.Bytes;

/**
 * Las imágenes y los modelos de una escena: cada archivo se lee una sola vez, y se borran con la escena.
 */
class RtxAssets
{
  /**
   * Lo que tiene adentro un archivo del juego o de un mod (`images/pared.png`), o `null`. Lo conecta cada engine.
   */
  public static dynamic function readFile(path:String):Null<Bytes>
  {
    if (openfl.utils.Assets.exists('assets/$path')) return openfl.utils.Assets.getBytes('assets/$path');
    return openfl.utils.Assets.exists(path) ? openfl.utils.Assets.getBytes(path) : null;
  }

  /**
   * Una imagen que ya leyó el juego, si no se pudo leer el archivo. Lo conecta cada engine (hace falta en el navegador).
   */
  public static dynamic function readImage(name:String):Null<openfl.display.BitmapData>
    return null;

  /**
   * En qué orden se buscan las terminaciones de una imagen sin terminación. (Las comprimidas primero: ocupan menos.)
   */
  static final PICTURES:Array<String> = [
    'png', 'jpg', 'astc', 'dds', 'ktx2', 'ktx', 'pvr', 'tga', 'webp', 'bmp', 'qoi', 'hdr', 'psd', 'gif', 'tif', 'jpeg'
  ];

  var textures:Map<String, Null<RtxTexture>> = new Map();
  var models:Map<String, Null<RtxActor>> = new Map();

  public function new() {}

  /**
   * Una imagen de `images/`, con o sin su terminación.
   */
  public function texture(name:String, repeat:Bool = true, smooth:Bool = true):Null<RtxTexture>
  {
    var key:String = '$name $repeat $smooth';
    if (textures.exists(key)) return textures.get(key);
    var image:Null<RtxImage> = picture(name);
    var made:Null<RtxTexture> = image == null ? null : RtxTexture.from(image, repeat, smooth);
    textures.set(key, made);
    return made;
  }

  public static function picture(name:String):Null<RtxImage>
  {
    var dot:Int = name.lastIndexOf('.');
    var known:Bool = dot > name.lastIndexOf('/') && dot > 0 && (PICTURES.indexOf(name.substr(dot + 1).toLowerCase()) >= 0 || RtxTextures.isKnown(name));
    for (extension in (known ? [''] : [for (end in PICTURES) '.$end']))
    {
      for (path in ['images/$name$extension', '$name$extension'])
      {
        var data:Null<Bytes> = readFile(path);
        if (data == null) continue;
        var image:Null<RtxImage> = RtxTextures.read(data, path);
        if (image != null) return image;
      }
    }
    var bitmap:Null<openfl.display.BitmapData> = readImage(known ? name.substr(0, dot) : name);
    return bitmap == null || bitmap.image == null ? null : RtxScene.fromLime(bitmap.image);
  }

  /**
   * Un modelo de `models/`, con o sin su terminación. Cada vez que se pide es uno nuevo, sin leer el archivo otra vez.
   */
  public function model(name:String):Null<RtxActor>
  {
    if (!models.exists(name)) models.set(name, open(name));
    var first:Null<RtxActor> = models.get(name);
    return first == null ? null : first.clone();
  }

  static function open(name:String):Null<RtxActor>
  {
    var known:EReg = new EReg('\\.(' + RtxModels.EXTENSIONS.join('|') + ')$', 'i');
    for (extension in (known.match(name) ? [''] : [for (end in RtxModels.EXTENSIONS) '.$end']))
    {
      for (path in ['models/$name$extension', '$name$extension'])
      {
        var data:Null<Bytes> = readFile(path);
        if (data == null) continue;
        var folder:String = path.substr(0, path.lastIndexOf('/') + 1);
        var actor:Null<RtxActor> = null;
        // (lo que nombra el modelo está al lado, o con las imágenes del juego)
        RtxGpu.apart(function() actor = RtxModels.read(data, path, function(file) {
          var beside:Null<Bytes> = readFile(folder + file);
          return beside == null ? readFile('images/$file') : beside;
        }));
        return actor;
      }
    }
    return null;
  }

  public function dispose():Void
  {
    for (texture in textures) if (texture != null) texture.dispose();
    for (model in models)
    {
      if (model == null) continue;
      for (part in model.models())
      {
        part.mesh.dispose();
        for (texture in [part.material.texture, part.material.normalMap, part.material.surfaceMap, part.material.lightMap])
        {
          if (texture != null) texture.dispose();
        }
      }
    }
    textures.clear();
    models.clear();
  }
}
