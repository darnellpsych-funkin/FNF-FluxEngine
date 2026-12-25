package flux3drtx.texture;

import haxe.io.Bytes;

/**
 * Una imagen ya leída.
 *
 * Los píxeles están en `pixels` (RGBA, 8 bits por color, de arriba para abajo). Las imágenes HDR (`.hdr`, `.exr`, BC6H) los tienen
 * con decimales en `floats` (RGBA, 32 bits por color), y `pixels` sale de ahí la primera vez que se pide.
 */
class RtxImage
{
  public var width(default, null):Int;
  public var height(default, null):Int;

  /**
   * De qué formato venía: `DDS BC7`, `ASTC 6x6`, `TGA`...
   */
  public var format:String;

  public var pixels(get, never):Bytes;

  /**
   * Los colores con decimales de una imagen HDR, o `null`.
   */
  public var floats(default, null):Null<Bytes>;

  public var hdr(get, never):Bool;

  /**
   * Las versiones más chicas que traía el archivo, de la más grande a la más chica (sin contar esta).
   */
  public var mipmaps:Array<RtxImage> = [];

  /**
   * Los seis lados de un cielo (`cubemap`): +X, -X, +Y, -Y, +Z, -Z. El primero es esta misma imagen.
   */
  public var faces:Null<Array<RtxImage>> = null;

  /**
   * Los datos comprimidos tal como estaban en el archivo, para mandarlos derecho a una placa de video que los entienda.
   */
  public var blocks:Null<RtxBlocks> = null;

  /**
   * Cuánta luz se le da a una imagen HDR al pasarla a `pixels`.
   */
  public var exposure:Float = 1;

  var __pixels:Null<Bytes>;

  public function new(width:Int, height:Int, ?pixels:Bytes, format:String = 'RGBA')
  {
    this.width = width;
    this.height = height;
    this.format = format;
    __pixels = pixels;
  }

  public static function fromFloats(width:Int, height:Int, floats:Bytes, format:String = 'HDR'):RtxImage
  {
    var image:RtxImage = new RtxImage(width, height, null, format);
    image.floats = floats;
    return image;
  }

  /**
   * Si algún píxel deja ver lo que hay atrás.
   */
  public function hasAlpha():Bool
  {
    if (hdr) return false;
    var data:Bytes = pixels;
    var at:Int = 3;
    while (at < data.length)
    {
      if (data.get(at) < 255) return true;
      at += 4;
    }
    return false;
  }

  /**
   * Da vuelta la imagen de arriba para abajo (los archivos de OpenGL suelen empezar por abajo).
   */
  public function flip():RtxImage
  {
    if (floats != null) flipRows(floats, width * 16, height);
    if (__pixels != null) flipRows(__pixels, width * 4, height);
    for (small in mipmaps) small.flip();
    blocks = null; // (ya no es la misma imagen)
    return this;
  }

  static function flipRows(data:Bytes, stride:Int, rows:Int):Void
  {
    var line:Bytes = Bytes.alloc(stride);
    for (y in 0...rows >> 1)
    {
      var other:Int = (rows - 1 - y) * stride;
      line.blit(0, data, y * stride, stride);
      data.blit(y * stride, data, other, stride);
      data.blit(other, line, 0, stride);
    }
  }

  function get_hdr():Bool
    return floats != null;

  function get_pixels():Bytes
  {
    if (__pixels == null && floats != null)
    {
      // Los colores muy fuertes no se cortan: se van acercando al blanco.
      var data:Bytes = Bytes.alloc(width * height * 4);
      for (i in 0...width * height)
      {
        for (c in 0...3)
        {
          var value:Float = floats.getFloat(i * 16 + c * 4) * exposure;
          if (!(value > 0)) value = 0;
          value = value * (1 + value / 16) / (1 + value);
          data.set(i * 4 + c, Std.int(Math.min(255, Math.pow(value, 1 / 2.2) * 255 + 0.5)));
        }
        data.set(i * 4 + 3, 255);
      }
      __pixels = data;
    }
    return __pixels;
  }

  public function toString():String
    return '$format ${width}x$height' + (faces != null ? ' (cubo)' : '') + (mipmaps.length > 0 ? ' (+${mipmaps.length} mipmaps)' : '');
}
