package flux3drtx.files;

import flux3drtx.gl.RtxGpu;
import flux3drtx.scene.RtxActor;
import haxe.io.Bytes;

/**
 * Lee un modelo de cualquiera de los formatos que conoce el motor.
 */
class RtxModels
{
  public static final EXTENSIONS:Array<String> = ['glb', 'gltf', 'obj', 'stl', 'ply', 'md2'];

  /**
   * @param name El nombre del archivo: hace falta para los `.obj` y los `.stl`, que no dicen qué son.
   * @param files Cómo se piden los archivos que están al lado (las texturas, el `.mtl`, el `.bin`): recibe el nombre y devuelve lo que
   * tiene adentro, o `null`.
   * @return El modelo, o `null` si no se pudo leer (y sale el aviso).
   */
  public static function read(data:Null<Bytes>, name:String, ?files:String->Null<Bytes>):Null<RtxActor>
  {
    if (files == null) files = function(_) return null;
    if (data == null || data.length < 4)
    {
      RtxGpu.warn('No se encontró el modelo "$name".');
      return null;
    }
    try
    {
      var actor:RtxActor = null;
      if (data.getInt32(0) == 0x46546C67) actor = new GltfFile(files).binary(data);
      else if (data.getInt32(0) == 0x32504449) actor = Md2File.read(data, files, name);
      else
      {
        switch (name.substr(name.lastIndexOf('.') + 1).toLowerCase())
        {
          case 'gltf' | 'glb':
            actor = new GltfFile(files).text(data.toString());
          case 'obj':
            actor = ObjFile.read(data.toString(), files);
          case 'stl':
            actor = StlFile.read(data);
          case 'ply':
            actor = PlyFile.read(data);
          default:
            RtxGpu.warn('"$name" no es de un formato de modelo conocido (${EXTENSIONS.join(', ')}).');
        }
      }
      if (actor != null && actor.name == '') actor.name = shortName(name);
      return actor;
    }
    catch (e:Dynamic)
    {
      RtxGpu.warn('No se pudo leer el modelo "$name": $e');
    }
    return null;
  }

  static function shortName(name:String):String
  {
    name = name.substr(Std.int(Math.max(name.lastIndexOf('/'), name.lastIndexOf('\\'))) + 1);
    var dot:Int = name.lastIndexOf('.');
    return dot > 0 ? name.substr(0, dot) : name;
  }

  /**
   * Busca una imagen que un modelo nombra: con su camino, sola, y con otra terminación (el `.png` puede estar guardado como `.dds`).
   */
  @:allow(flux3drtx.files)
  static function image(name:String, files:String->Null<Bytes>):Null<flux3drtx.texture.RtxImage>
  {
    name = StringTools.replace(StringTools.trim(name), '\\', '/');
    if (name == '') return null;
    var alone:String = name.substr(name.lastIndexOf('/') + 1);
    var dot:Int = alone.lastIndexOf('.');
    var base:String = dot > 0 ? alone.substr(0, dot) : alone;
    var tries:Array<String> = [name, alone];
    for (other in ['png', 'jpg', 'dds', 'astc', 'ktx2', 'ktx', 'tga', 'webp', 'bmp']) tries.push('$base.$other');
    for (option in tries)
    {
      var data:Null<Bytes> = files(option);
      if (data == null) continue;
      var found = flux3drtx.texture.RtxTextures.read(data, option);
      if (found != null) return found;
    }
    RtxGpu.warn('Al modelo le falta la imagen "$name".');
    return null;
  }
}
