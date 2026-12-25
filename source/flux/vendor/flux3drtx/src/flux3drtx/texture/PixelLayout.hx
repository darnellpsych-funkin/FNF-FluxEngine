package flux3drtx.texture;

import haxe.io.Bytes;

/**
 * Cómo están escritos los píxeles sin comprimir de un archivo.
 */
class PixelLayout
{
  /**
   * Cuántos bits ocupa cada píxel.
   */
  public var bits(default, null):Int;

  var red:Int = 0;
  var green:Int = 0;
  var blue:Int = 0;
  var alpha:Int = 0;

  // Con decimales: cuántos canales, y si son de 16 bits (si no, de 32)
  var channels:Int = 0;
  var half:Bool = false;

  function new(bits:Int)
    this.bits = bits;

  /**
   * Un número por píxel, con cada canal en algunos de sus bits.
   */
  public static function masks(bits:Int, red:Int, green:Int, blue:Int, alpha:Int):PixelLayout
  {
    var layout:PixelLayout = new PixelLayout(bits);
    layout.red = red;
    layout.green = green;
    layout.blue = blue;
    layout.alpha = alpha;
    return layout;
  }

  public static function gray(bits:Int):PixelLayout
    return masks(bits, 0xFF, 0xFF, 0xFF, 0);

  public static function floating(channels:Int, half:Bool):PixelLayout
  {
    var layout:PixelLayout = new PixelLayout(channels * (half ? 16 : 32));
    layout.channels = channels;
    layout.half = half;
    return layout;
  }

  /**
   * Con los números de `glTexImage2D`.
   */
  public static function fromGl(format:Int, type:Int):Null<PixelLayout>
  {
    var channels:Int = switch (format)
    {
      case 0x1903 | 0x1906 | 0x1909: 1; // rojo, transparencia, gris
      case 0x8227 | 0x190A: 2; // rojo y verde, gris y transparencia
      case 0x1907 | 0x80E0: 3;
      case 0x1908 | 0x80E1: 4;
      default: return null;
    };
    switch (type)
    {
      case 0x1401: // un byte por canal
        return switch (format)
        {
          case 0x1903 | 0x1909: gray(8);
          case 0x1906: masks(8, 0, 0, 0, 0xFF);
          case 0x190A: masks(16, 0xFF, 0xFF, 0xFF, 0xFF00);
          case 0x8227: masks(16, 0xFF, 0xFF00, 0, 0);
          case 0x1907: masks(24, 0xFF, 0xFF00, 0xFF0000, 0);
          case 0x80E0: masks(24, 0xFF0000, 0xFF00, 0xFF, 0);
          case 0x1908: masks(32, 0xFF, 0xFF00, 0xFF0000, 0xFF000000);
          default: masks(32, 0xFF0000, 0xFF00, 0xFF, 0xFF000000);
        };
      case 0x8363:
        return masks(16, 0xF800, 0x7E0, 0x1F, 0);
      case 0x8033:
        return masks(16, 0xF000, 0xF00, 0xF0, 0xF);
      case 0x8034:
        return masks(16, 0xF800, 0x7C0, 0x3E, 1);
      case 0x140B | 0x8D61:
        return floating(channels, true);
      case 0x1406:
        return floating(channels, false);
      default:
        return null;
    }
  }

  public function rowSize(width:Int, align:Int):Int
  {
    var size:Int = (width * bits + 7) >> 3;
    return Std.int((size + align - 1) / align) * align;
  }

  public function read(data:Bytes, at:Int, width:Int, height:Int, align:Int):Null<RtxImage>
  {
    var row:Int = rowSize(width, align);
    if (at < 0 || at + row * (height - 1) + ((width * bits + 7) >> 3) > data.length) return null;
    if (channels > 0) return readFloats(data, at, width, height, row);

    var out:Bytes = Bytes.alloc(width * height * 4);
    var step:Int = bits >> 3;
    if (step < 1 || step > 4) return null;
    var parts:Array<ChannelBits> = [for (mask in [red, green, blue, alpha]) new ChannelBits(mask)];
    var isAlphaOnly:Bool = red == 0 && green == 0 && blue == 0;
    for (y in 0...height)
    {
      var from:Int = at + y * row;
      for (x in 0...width)
      {
        var value:Int = 0;
        for (b in 0...step) value |= data.get(from + b) << (b * 8);
        from += step;
        var to:Int = (y * width + x) * 4;
        for (c in 0...3) out.set(to + c, isAlphaOnly ? 255 : parts[c].read(value));
        out.set(to + 3, alpha == 0 ? 255 : parts[3].read(value));
      }
    }
    return new RtxImage(width, height, out, 'RGBA');
  }

  function readFloats(data:Bytes, at:Int, width:Int, height:Int, row:Int):RtxImage
  {
    var out:Bytes = Bytes.alloc(width * height * 16);
    var size:Int = half ? 2 : 4;
    for (y in 0...height)
    {
      var from:Int = at + y * row;
      for (x in 0...width)
      {
        var to:Int = (y * width + x) * 16;
        for (c in 0...4)
        {
          var value:Float = c == 3 ? 1 : 0;
          if (c < channels)
          {
            value = half ? BptcBlocks.halfToFloat(data.getUInt16(from)) : data.getFloat(from);
            from += size;
          }
          else if (channels == 1 && c < 3) value = out.getFloat(to); // (uno solo: gris)
          out.setFloat(to + c * 4, value);
        }
      }
    }
    return RtxImage.fromFloats(width, height, out, 'HDR');
  }
}

/**
 * Los bits de un canal.
 */
private class ChannelBits
{
  var mask:Int;
  var shift:Int = 0;
  var top:Int;

  public function new(mask:Int)
  {
    this.mask = mask;
    if (mask != 0)
    {
      while (((mask >>> shift) & 1) == 0) shift++;
    }
    top = mask >>> shift;
  }

  public inline function read(value:Int):Int
    return mask == 0 ? 0 : (top == 255 ? (value & mask) >>> shift : Std.int(((value & mask) >>> shift) * 255 / top + 0.5));
}
