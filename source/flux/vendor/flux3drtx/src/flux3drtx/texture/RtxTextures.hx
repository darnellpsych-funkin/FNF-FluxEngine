package flux3drtx.texture;

import haxe.io.Bytes;

/**
 * Lee una imagen de cualquiera de los formatos que conoce el motor. El formato se reconoce por lo que dice adentro el archivo: el
 * nombre solo hace falta para los `.tga`, que no lo dicen.
 */
class RtxTextures
{
  /**
   * Las terminaciones de los archivos que se pueden leer (los `.png` y `.jpg` los lee el juego).
   */
  public static final EXTENSIONS:Array<String> = [
    'astc', 'dds', 'ktx', 'ktx2', 'pvr', 'pkm', 'vtf', 'tga', 'bmp', 'qoi', 'psd', 'hdr', 'gif', 'ico', 'cur', 'tif', 'tiff', 'pcx', 'ppm', 'pgm',
    'pbm', 'pam', 'pfm', 'sgi', 'rgb', 'rgba', 'bw'
  ];

  /**
   * Para los formatos que el motor no lee solo (`.jpg`, `.webp`): recibe el archivo y devuelve la imagen. Con Lime ya está puesto.
   */
  public static var others:Null<Bytes->Null<RtxImage>> = null;

  /**
   * @param name El nombre del archivo, si se sabe.
   * @return La imagen, o `null` si no es de un formato conocido o está rota.
   */
  public static function read(data:Null<Bytes>, ?name:String):Null<RtxImage>
  {
    if (data == null || data.length < 8) return null;
    try
    {
      var a:Int = data.get(0);
      var b:Int = data.get(1);
      switch (data.getInt32(0))
      {
        case 0x20534444:
          return ContainerFiles.dds(data);
        case 0x58544BAB:
          return data.getInt32(4) == 0xBB303220 ? ContainerFiles.ktx2(data) : ContainerFiles.ktx(data);
        case 0x03525650:
          return ContainerFiles.pvr(data);
        case 0x204D4B50:
          return ContainerFiles.pkm(data);
        case 0x5CA1AB13:
          return ContainerFiles.astc(data);
        case 0x00465456:
          return ContainerFiles.vtf(data);
        case 0x66696F71:
          return PictureFiles.qoi(data);
        case 0x53504238:
          return PictureFiles.psd(data);
      }
      if (a == 0x89 && b == 0x50)
      {
        var fast:Null<RtxImage> = others == null ? null : others(data);
        return fast == null ? PngFile.read(data) : fast;
      }
      if (others != null && ((a == 0xFF && b == 0xD8) || (a == 0x52 && b == 0x49))) return others(data);
      if (a == 0x42 && b == 0x4D) return PictureFiles.bmp(data);
      if (a == 0x47 && b == 0x49) return PictureFiles.gif(data);
      if (a == 0x23 && b == 0x3F) return PictureFiles.hdr(data);
      if ((a == 0x49 && b == 0x49) || (a == 0x4D && b == 0x4D)) return PictureFiles.tiff(data);
      if (a == 1 && b == 0xDA) return PictureFiles.sgi(data);
      if (a == 0x50 && b > 0x30) return PictureFiles.pnm(data);
      var extension:String = name == null ? '' : name.substr(name.lastIndexOf('.') + 1).toLowerCase();
      if (extension == 'ico' || extension == 'cur') return PictureFiles.ico(data);
      if (a == 10 && b <= 5 && extension != 'tga') return PictureFiles.pcx(data);
      if (extension == 'tga' || extension == '') return PictureFiles.tga(data);
    }
    catch (e:Dynamic)
    {
      trace('[Flux3DRTX] No se pudo leer ${name == null ? 'la imagen' : '"$name"'}: $e');
    }
    return null;
  }

  /**
   * Si un archivo es de los que se leen acá, por su nombre.
   */
  public static function isKnown(name:String):Bool
    return EXTENSIONS.indexOf(name.substr(name.lastIndexOf('.') + 1).toLowerCase()) >= 0;
}
