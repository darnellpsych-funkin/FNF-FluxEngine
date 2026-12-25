package flux3drtx.texture;

import haxe.io.Bytes;
import haxe.io.BytesInput;

/**
 * Descomprime datos zlib (los de `.ktx2`, `.tif` y `.exr`).
 */
class Inflate
{
  public static function zlib(data:Bytes, at:Int, length:Int):Bytes
    return haxe.zip.InflateImpl.run(new BytesInput(data, at, length));
}
