package flux3drtx.flixel;

import flixel.FlxG;
import flixel.graphics.frames.FlxFrame;
import flixel.math.FlxMatrix;
import flux3drtx.gl.RtxGpu;
import flux3drtx.texture.RtxImage;
import haxe.io.Bytes;
import openfl.display.BitmapData;

/**
 * Saca la imagen de un cuadro de un sprite, para hacer algo con ella (como las notas recortadas en 3D).
 */
class RtxPicture
{
  static final MATRIX:FlxMatrix = new FlxMatrix();

  /**
   * El cuadro entero, como lo dibujaría el juego: sin girar y con el espacio vacío que le hayan recortado. `null` si no se puede leer.
   */
  public static function ofFrame(frame:Null<FlxFrame>):Null<RtxImage>
  {
    if (frame == null || frame.parent == null || frame.parent.bitmap == null) return null;
    var x:Int = Math.round(frame.frame.x);
    var y:Int = Math.round(frame.frame.y);
    var w:Int = Math.round(frame.frame.width);
    var h:Int = Math.round(frame.frame.height);
    if (w < 1 || h < 1) return null;
    var part:Null<Bytes> = ofBitmap(frame.parent.bitmap, x, y, w, h);
    if (part == null) return null;
    var width:Int = Math.round(frame.sourceSize.x);
    var height:Int = Math.round(frame.sourceSize.y);
    if (width < 1) width = w;
    if (height < 1) height = h;
    frame.prepareMatrix(MATRIX);
    if (MATRIX.a == 1 && MATRIX.b == 0 && MATRIX.c == 0 && MATRIX.d == 1 && width == w && height == h && Math.round(MATRIX.tx) == 0 && Math.round(MATRIX.ty) == 0)
    {
      return new RtxImage(w, h, part, 'juego');
    }
    // (adentro de la imagen grande puede estar girado, y sin sus bordes vacíos)
    var data:Bytes = Bytes.alloc(width * height * 4);
    for (py in 0...h)
    {
      for (px in 0...w)
      {
        var tx:Int = Math.floor(MATRIX.a * (px + 0.5) + MATRIX.c * (py + 0.5) + MATRIX.tx);
        var ty:Int = Math.floor(MATRIX.b * (px + 0.5) + MATRIX.d * (py + 0.5) + MATRIX.ty);
        if (tx < 0 || ty < 0 || tx >= width || ty >= height) continue;
        data.setInt32((ty * width + tx) * 4, part.getInt32((py * w + px) * 4));
      }
    }
    return new RtxImage(width, height, data, 'juego');
  }

  /**
   * Un pedazo de una imagen del juego, con los colores sin multiplicar por la transparencia.
   */
  static function ofBitmap(bitmap:BitmapData, x:Int, y:Int, width:Int, height:Int):Null<Bytes>
  {
    var data:Null<Bytes> = null;
    if (bitmap.readable && bitmap.image != null && bitmap.image.buffer != null)
    {
      data = Bytes.alloc(width * height * 4);
      var at:Int = 0;
      for (py in y...y + height)
      {
        for (px in x...x + width)
        {
          var color:Int = bitmap.getPixel32(px, py);
          data.set(at, (color >> 16) & 255);
          data.set(at + 1, (color >> 8) & 255);
          data.set(at + 2, color & 255);
          data.set(at + 3, color >>> 24);
          at += 4;
        }
      }
      return data;
    }
    // está solo en la placa de video
    if (FlxG.stage == null || FlxG.stage.context3D == null) return null;
    var texture = bitmap.getTexture(FlxG.stage.context3D);
    if (texture == null) return null;
    data = RtxGpu.read(@:privateAccess texture.__textureID, x, y, width, height);
    if (data == null) return null;
    var i:Int = 0;
    while (i < data.length)
    {
      var alpha:Int = data.get(i + 3);
      if (alpha > 0 && alpha < 255)
      {
        for (c in 0...3) data.set(i + c, Std.int(Math.min(255, data.get(i + c) * 255 / alpha)));
      }
      i += 4;
    }
    return data;
  }
}
