package flux3drtx.texture;

import haxe.io.Bytes;
import haxe.io.BytesBuffer;

/**
 * Los archivos de imágenes de siempre: `.tga`, `.bmp`, `.qoi`, `.pcx`, `.ppm` (y `.pgm`, `.pbm`, `.pam`, `.pfm`), `.psd`, `.gif`,
 * `.ico`, `.sgi`, `.tif` y `.hdr`. (Los `.png` y `.jpg` los lee el juego.)
 */
class PictureFiles
{
  //
  // TGA
  //

  public static function tga(data:Bytes):Null<RtxImage>
  {
    if (data.length < 18) return null;
    var idLength:Int = data.get(0);
    var hasPalette:Bool = data.get(1) == 1;
    var type:Int = data.get(2);
    var paletteStart:Int = data.getUInt16(3);
    var paletteCount:Int = data.getUInt16(5);
    var paletteBits:Int = data.get(7);
    var width:Int = data.getUInt16(12);
    var height:Int = data.getUInt16(14);
    var bits:Int = data.get(16);
    var flags:Int = data.get(17);
    var kind:Int = type & 7;
    if (data.get(1) > 1 || width == 0 || height == 0 || (kind != 1 && kind != 2 && kind != 3) || type > 11) return null;
    if (bits != 8 && bits != 15 && bits != 16 && bits != 24 && bits != 32) return null;

    var at:Int = 18 + idLength;
    var palette:Int = at;
    var paletteStep:Int = (paletteBits + 7) >> 3;
    if (hasPalette) at += paletteCount * paletteStep;
    var step:Int = (bits + 7) >> 3;
    var out:Bytes = Bytes.alloc(width * height * 4);
    var alphaBits:Int = flags & 15;
    var count:Int = width * height;
    var i:Int = 0;
    var packed:Bool = type >= 9;
    while (i < count)
    {
      var run:Int = count;
      var repeat:Bool = false;
      if (packed)
      {
        if (at >= data.length) break;
        var head:Int = data.get(at++);
        run = (head & 127) + 1;
        repeat = head > 127;
      }
      for (k in 0...run)
      {
        if (i >= count) break;
        if (at + step > data.length) break;
        var x:Int = i % width;
        var y:Int = Std.int(i / width);
        if ((flags & 0x20) == 0) y = height - 1 - y;
        if ((flags & 0x10) != 0) x = width - 1 - x;
        var to:Int = (y * width + x) * 4;
        if (kind == 1)
        {
          var index:Int = (step == 1 ? data.get(at) : data.getUInt16(at)) - paletteStart;
          tgaPixel(data, palette + index * paletteStep, paletteBits, paletteBits == 32, out, to);
        }
        else if (kind == 3)
        {
          var value:Int = data.get(at);
          out.set(to, value);
          out.set(to + 1, value);
          out.set(to + 2, value);
          out.set(to + 3, step == 2 ? data.get(at + 1) : 255);
        }
        else
          tgaPixel(data, at, bits, bits == 32 || alphaBits > 0, out, to);
        i++;
        if (!repeat) at += step;
      }
      if (repeat) at += step;
      if (at >= data.length && i < count) break;
    }
    if (kind == 2 && bits == 32 && alphaBits == 0) fixEmptyAlpha(out);
    return new RtxImage(width, height, out, 'TGA');
  }

  static function tgaPixel(data:Bytes, at:Int, bits:Int, alpha:Bool, out:Bytes, to:Int):Void
  {
    if (at < 0 || at + ((bits + 7) >> 3) > data.length) return;
    if (bits <= 16)
    {
      var value:Int = data.getUInt16(at);
      out.set(to, five((value >> 10) & 31));
      out.set(to + 1, five((value >> 5) & 31));
      out.set(to + 2, five(value & 31));
      out.set(to + 3, alpha && bits == 16 && (value & 0x8000) == 0 ? 0 : 255);
      return;
    }
    out.set(to, data.get(at + 2));
    out.set(to + 1, data.get(at + 1));
    out.set(to + 2, data.get(at));
    out.set(to + 3, alpha && bits == 32 ? data.get(at + 3) : 255);
  }

  static inline function five(value:Int):Int
    return (value << 3) | (value >> 2);

  /**
   * Hay programas que dejan la transparencia en cero sin querer: si está toda en cero, la imagen es opaca.
   */
  static function fixEmptyAlpha(out:Bytes):Void
  {
    var at:Int = 3;
    while (at < out.length)
    {
      if (out.get(at) != 0) return;
      at += 4;
    }
    at = 3;
    while (at < out.length)
    {
      out.set(at, 255);
      at += 4;
    }
  }

  //
  // BMP
  //

  public static function bmp(data:Bytes):Null<RtxImage>
  {
    if (data.length < 30 || data.get(0) != 0x42 || data.get(1) != 0x4D) return null;
    return dib(data, 14, data.getInt32(10), false);
  }

  /**
   * @param icon En un `.ico` el alto viene por dos, y después de los colores hay una máscara.
   */
  static function dib(data:Bytes, head:Int, start:Int, icon:Bool):Null<RtxImage>
  {
    var size:Int = data.getInt32(head);
    var old:Bool = size == 12;
    var width:Int = old ? data.getUInt16(head + 4) : data.getInt32(head + 4);
    var height:Int = old ? data.getUInt16(head + 6) : data.getInt32(head + 8);
    var bits:Int = data.getUInt16(head + (old ? 10 : 14));
    var packing:Int = old ? 0 : data.getInt32(head + 16);
    var used:Int = old ? 0 : data.getInt32(head + 32);
    var down:Bool = height < 0;
    if (down) height = -height;
    if (icon) height >>= 1;
    if (width <= 0 || height <= 0 || width > 32768 || height > 32768) return null;

    var red:Int = 0xFF0000;
    var green:Int = 0xFF00;
    var blue:Int = 0xFF;
    var alpha:Int = bits == 32 ? 0xFF000000 : 0;
    var palette:Int = head + size;
    if (bits == 16)
    {
      red = 0x7C00;
      green = 0x3E0;
      blue = 0x1F;
    }
    if (packing == 3 || packing == 6)
    {
      red = data.getInt32(head + 40);
      green = data.getInt32(head + 44);
      blue = data.getInt32(head + 48);
      alpha = size >= 56 || packing == 6 ? data.getInt32(head + 52) : 0;
      if (size == 40) palette += packing == 6 ? 16 : 12;
    }
    var colorStep:Int = old ? 3 : 4;
    if (start == 0) start = palette + (bits <= 8 ? (used > 0 ? used : 1 << bits) * colorStep : 0);

    var out:Bytes = Bytes.alloc(width * height * 4);
    if (packing == 1 || packing == 2)
    {
      if (!runLength(data, start, width, height, packing == 2, palette, out)) return null;
    }
    else
    {
      var row:Int = ((width * bits + 31) >> 5) << 2;
      if (start + row * height > data.length + 3) return null;
      var layout:Null<PixelLayout> = bits > 8 ? PixelLayout.masks(bits, red, green, blue, alpha) : null;
      var image:Null<RtxImage> = layout == null ? null : layout.read(data, start, width, height, 4);
      if (layout != null && image == null) return null;
      for (y in 0...height)
      {
        var to:Int = (down ? y : height - 1 - y) * width * 4;
        if (image != null)
        {
          out.blit(to, image.pixels, y * width * 4, width * 4);
          continue;
        }
        for (x in 0...width)
        {
          var bit:Int = x * bits;
          var index:Int = (data.get(start + y * row + (bit >> 3)) >> (8 - bits - (bit & 7))) & ((1 << bits) - 1);
          paletteColor(data, palette + index * colorStep, out, to + x * 4);
        }
      }
      if (bits == 32) fixEmptyAlpha(out);
      if (icon && bits < 32)
      {
        // La máscara: un bit por píxel, y con 1 es transparente
        var mask:Int = start + row * height;
        var maskRow:Int = ((width + 31) >> 5) << 2;
        for (y in 0...height)
        {
          for (x in 0...width)
          {
            var place:Int = mask + (height - 1 - y) * maskRow + (x >> 3);
            if (place < data.length && ((data.get(place) >> (7 - (x & 7))) & 1) == 1) out.set((y * width + x) * 4 + 3, 0);
          }
        }
      }
    }
    return new RtxImage(width, height, out, 'BMP');
  }

  static inline function paletteColor(data:Bytes, at:Int, out:Bytes, to:Int):Void
  {
    if (at + 3 <= data.length)
    {
      out.set(to, data.get(at + 2));
      out.set(to + 1, data.get(at + 1));
      out.set(to + 2, data.get(at));
    }
    out.set(to + 3, 255);
  }

  static function runLength(data:Bytes, at:Int, width:Int, height:Int, nibbles:Bool, palette:Int, out:Bytes):Bool
  {
    for (i in 0...width * height) paletteColor(data, palette, out, i * 4);
    var x:Int = 0;
    var y:Int = 0;
    inline function put(index:Int):Void
    {
      if (x < width && y < height) paletteColor(data, palette + index * 4, out, ((height - 1 - y) * width + x) * 4);
      x++;
    }
    while (at + 1 < data.length && y < height)
    {
      var count:Int = data.get(at);
      var value:Int = data.get(at + 1);
      at += 2;
      if (count > 0)
      {
        for (i in 0...count) put(nibbles ? ((i & 1) == 0 ? value >> 4 : value & 15) : value);
      }
      else if (value == 0)
      {
        x = 0;
        y++;
      }
      else if (value == 1) return true;
      else if (value == 2)
      {
        if (at + 2 > data.length) return true;
        x += data.get(at);
        y += data.get(at + 1);
        at += 2;
      }
      else
      {
        var bytes:Int = nibbles ? (value + 1) >> 1 : value;
        if (at + bytes > data.length) return true;
        for (i in 0...value)
        {
          var piece:Int = data.get(at + (nibbles ? i >> 1 : i));
          put(nibbles ? ((i & 1) == 0 ? piece >> 4 : piece & 15) : piece);
        }
        at += bytes + (bytes & 1);
      }
    }
    return true;
  }

  /**
   * El dibujo más grande de un `.ico` o `.cur`. Los que tienen un `.png` adentro devuelven `null` (y `pngInside` dice dónde está).
   */
  public static function ico(data:Bytes):Null<RtxImage>
  {
    var entry:Int = biggestIcon(data);
    if (entry < 0) return null;
    var at:Int = data.getInt32(entry + 12);
    if (at + 40 > data.length || data.get(at) == 0x89) return null;
    var image:Null<RtxImage> = dib(data, at, 0, true);
    if (image != null) image.format = 'ICO';
    return image;
  }

  static function biggestIcon(data:Bytes):Int
  {
    if (data.length < 22 || data.getUInt16(0) != 0 || data.getUInt16(2) < 1 || data.getUInt16(2) > 2) return -1;
    var best:Int = -1;
    var size:Int = 0;
    for (i in 0...data.getUInt16(4))
    {
      var entry:Int = 6 + i * 16;
      if (entry + 16 > data.length) break;
      var width:Int = data.get(entry) == 0 ? 256 : data.get(entry);
      if (width * 100 + data.getUInt16(entry + 6) > size)
      {
        size = width * 100 + data.getUInt16(entry + 6);
        best = entry;
      }
    }
    return best;
  }

  /**
   * El `.png` que hay adentro de un `.ico`, o `null`.
   */
  public static function pngInside(data:Bytes):Null<Bytes>
  {
    var entry:Int = biggestIcon(data);
    if (entry < 0) return null;
    var at:Int = data.getInt32(entry + 12);
    var length:Int = data.getInt32(entry + 8);
    return at + length <= data.length && data.get(at) == 0x89 ? data.sub(at, length) : null;
  }

  //
  // QOI
  //

  public static function qoi(data:Bytes):Null<RtxImage>
  {
    if (data.length < 22 || data.getString(0, 4) != 'qoif') return null;
    var width:Int = big32(data, 4);
    var height:Int = big32(data, 8);
    if (width <= 0 || height <= 0 || width > 32768 || height > 32768) return null;
    var out:Bytes = Bytes.alloc(width * height * 4);
    var seen:Bytes = Bytes.alloc(64 * 4);
    var r:Int = 0;
    var g:Int = 0;
    var b:Int = 0;
    var a:Int = 255;
    var at:Int = 14;
    var run:Int = 0;
    var end:Int = data.length - 8;
    for (i in 0...width * height)
    {
      if (run > 0) run--;
      else if (at < end)
      {
        var code:Int = data.get(at++);
        if (code == 254)
        {
          r = data.get(at++);
          g = data.get(at++);
          b = data.get(at++);
        }
        else if (code == 255)
        {
          r = data.get(at++);
          g = data.get(at++);
          b = data.get(at++);
          a = data.get(at++);
        }
        else
        {
          switch (code >> 6)
          {
            case 0:
              r = seen.get(code * 4);
              g = seen.get(code * 4 + 1);
              b = seen.get(code * 4 + 2);
              a = seen.get(code * 4 + 3);
            case 1:
              r = (r + ((code >> 4) & 3) - 2) & 255;
              g = (g + ((code >> 2) & 3) - 2) & 255;
              b = (b + (code & 3) - 2) & 255;
            case 2:
              var next:Int = data.get(at++);
              var dg:Int = (code & 63) - 32;
              r = (r + dg - 8 + (next >> 4)) & 255;
              g = (g + dg) & 255;
              b = (b + dg - 8 + (next & 15)) & 255;
            default:
              run = code & 63;
          }
        }
        var place:Int = ((r * 3 + g * 5 + b * 7 + a * 11) & 63) * 4;
        seen.set(place, r);
        seen.set(place + 1, g);
        seen.set(place + 2, b);
        seen.set(place + 3, a);
      }
      out.set(i * 4, r);
      out.set(i * 4 + 1, g);
      out.set(i * 4 + 2, b);
      out.set(i * 4 + 3, a);
    }
    return new RtxImage(width, height, out, 'QOI');
  }

  static inline function big32(data:Bytes, at:Int):Int
    return (data.get(at) << 24) | (data.get(at + 1) << 16) | (data.get(at + 2) << 8) | data.get(at + 3);

  static inline function big16(data:Bytes, at:Int):Int
    return (data.get(at) << 8) | data.get(at + 1);

  //
  // PCX
  //

  public static function pcx(data:Bytes):Null<RtxImage>
  {
    if (data.length < 129 || data.get(0) != 10 || data.get(1) > 5 || data.get(2) > 1) return null;
    var bits:Int = data.get(3);
    var width:Int = data.getUInt16(8) - data.getUInt16(4) + 1;
    var height:Int = data.getUInt16(10) - data.getUInt16(6) + 1;
    var planes:Int = data.get(65);
    var row:Int = data.getUInt16(66);
    if (width <= 0 || height <= 0 || planes == 0 || planes > 4 || (bits != 1 && bits != 2 && bits != 4 && bits != 8)) return null;
    var lines:Bytes = Bytes.alloc(row * planes * height);
    var at:Int = 128;
    var i:Int = 0;
    while (i < lines.length && at < data.length)
    {
      var value:Int = data.get(at++);
      var count:Int = 1;
      if (data.get(2) == 1 && value >= 192)
      {
        count = value & 63;
        value = at < data.length ? data.get(at++) : 0;
      }
      while (count-- > 0 && i < lines.length) lines.set(i++, value);
    }
    var out:Bytes = Bytes.alloc(width * height * 4);
    var palette:Int = bits == 8 && data.length > 769 ? data.length - 768 : 16;
    for (y in 0...height)
    {
      for (x in 0...width)
      {
        var from:Int = y * row * planes;
        var to:Int = (y * width + x) * 4;
        out.set(to + 3, 255);
        if (bits == 8 && planes >= 3)
        {
          for (c in 0...planes) out.set(to + c, lines.get(from + c * row + x));
          continue;
        }
        var index:Int = 0;
        for (p in 0...planes)
        {
          var bit:Int = x * bits;
          index |= ((lines.get(from + p * row + (bit >> 3)) >> (8 - bits - (bit & 7))) & ((1 << bits) - 1)) << (p * bits);
        }
        if (bits == 1 && planes == 1)
        {
          for (c in 0...3) out.set(to + c, index * 255);
        }
        else
        {
          for (c in 0...3) out.set(to + c, data.get(palette + index * 3 + c));
        }
      }
    }
    return new RtxImage(width, height, out, 'PCX');
  }

  //
  // PPM, PGM, PBM, PAM y PFM
  //

  public static function pnm(data:Bytes):Null<RtxImage>
  {
    if (data.length < 8 || data.get(0) != 'P'.code) return null;
    var kind:String = String.fromCharCode(data.get(1));
    if ('1234567Ff'.indexOf(kind) < 0) return null;
    var at:Int = 2;
    function word():String
    {
      while (at < data.length)
      {
        var code:Int = data.get(at);
        if (code == '#'.code)
        {
          while (at < data.length && data.get(at) != 10) at++;
        }
        else if (code > 32) break;
        at++;
      }
      var from:Int = at;
      while (at < data.length && data.get(at) > 32) at++;
      return data.getString(from, at - from);
    }
    function number():Int
    {
      var value:Null<Int> = Std.parseInt(word());
      return value == null ? 0 : value;
    }
    var width:Int = 0;
    var height:Int = 0;
    var top:Int = 1;
    var channels:Int = 1;
    var scale:Float = 0;
    if (kind == '7')
    {
      while (at < data.length)
      {
        switch (word())
        {
          case 'WIDTH': width = number();
          case 'HEIGHT': height = number();
          case 'DEPTH': channels = number();
          case 'MAXVAL': top = number();
          case 'TUPLTYPE': word();
          case 'ENDHDR' | '': break;
        }
      }
    }
    else
    {
      width = number();
      height = number();
      if (kind == 'F' || kind == 'f') scale = Std.parseFloat(word());
      else if (kind != '1' && kind != '4') top = number();
      if (kind == '3' || kind == '6' || kind == 'F') channels = 3;
    }
    if (width <= 0 || height <= 0 || width > 32768 || height > 32768 || top < 1 || channels < 1 || channels > 4) return null;
    at++; // (un solo espacio, y ya empiezan los datos)

    if (scale != 0)
    {
      var floats:Bytes = Bytes.alloc(width * height * 16);
      if (at + width * height * channels * 4 > data.length) return null;
      var swap:Bytes = Bytes.alloc(4);
      for (y in 0...height)
      {
        for (x in 0...width)
        {
          var to:Int = ((height - 1 - y) * width + x) * 16;
          for (c in 0...3)
          {
            var from:Int = at + ((y * width + x) * channels + (channels == 3 ? c : 0)) * 4;
            for (b in 0...4) swap.set(b, data.get(from + (scale < 0 ? b : 3 - b)));
            floats.setFloat(to + c * 4, swap.getFloat(0));
          }
          floats.setFloat(to + 12, 1);
        }
      }
      return RtxImage.fromFloats(width, height, floats, 'PFM');
    }

    var out:Bytes = Bytes.alloc(width * height * 4);
    var text:Bool = kind == '1' || kind == '2' || kind == '3';
    if (text) at--;
    var wide:Int = top > 255 ? 2 : 1;
    for (y in 0...height)
    {
      for (x in 0...width)
      {
        var to:Int = (y * width + x) * 4;
        out.set(to + 3, 255);
        for (c in 0...channels)
        {
          var value:Int = 0;
          if (kind == '4')
          {
            var place:Int = at + y * ((width + 7) >> 3) + (x >> 3);
            value = place < data.length ? 1 - ((data.get(place) >> (7 - (x & 7))) & 1) : 0;
          }
          else if (kind == '1')
          {
            while (at < data.length && data.get(at) != '0'.code && data.get(at) != '1'.code) at++;
            value = at < data.length ? '1'.code - data.get(at++) : 0;
          }
          else if (text) value = number();
          else if (at + wide <= data.length)
          {
            value = wide == 2 ? big16(data, at) : data.get(at);
            at += wide;
          }
          value = top == 255 ? value : Std.int(value * 255 / top + 0.5);
          var isAlpha:Bool = c == 3 || (channels == 2 && c == 1);
          if (isAlpha) out.set(to + 3, value);
          else
          {
            out.set(to + c, value);
            if (channels < 3)
            {
              out.set(to + 1, value);
              out.set(to + 2, value);
            }
          }
        }
      }
    }
    return new RtxImage(width, height, out, 'PNM');
  }

  //
  // PSD (la imagen entera, como se ve en Photoshop)
  //

  public static function psd(data:Bytes):Null<RtxImage>
  {
    if (data.length < 40 || data.getString(0, 4) != '8BPS' || big16(data, 4) != 1) return null;
    var channels:Int = big16(data, 12);
    var height:Int = big32(data, 14);
    var width:Int = big32(data, 18);
    var depth:Int = big16(data, 22);
    var mode:Int = big16(data, 24); // 1 gris, 2 con paleta, 3 RGB, 4 CMYK
    if (depth != 8 && depth != 16) return null;
    if (mode != 1 && mode != 2 && mode != 3 && mode != 4) return null;
    var at:Int = 26;
    var palette:Int = at + 4;
    at += 4 + big32(data, at); // colores
    at += 4 + big32(data, at); // recursos
    at += 4 + big32(data, at); // capas
    if (at + 2 > data.length) return null;
    var packing:Int = big16(data, at);
    at += 2;
    if (packing > 1) return null;
    var wide:Int = depth >> 3;
    var row:Int = width * wide;
    var count:Int = channels > 5 ? 5 : channels;
    var planes:Bytes = Bytes.alloc(row * height * count);
    if (packing == 0)
    {
      if (at + planes.length > data.length) return null;
      planes.blit(0, data, at, planes.length);
    }
    else
    {
      var sizes:Int = at;
      at += channels * height * 2;
      for (i in 0...count * height)
      {
        var end:Int = at + big16(data, sizes + i * 2);
        unpackBits(data, at, end, planes, i * row, row);
        at = end;
      }
    }
    var out:Bytes = Bytes.alloc(width * height * 4);
    var colors:Int = mode == 3 ? 3 : (mode == 4 ? 4 : 1);
    inline function plane(c:Int, i:Int):Int
      return planes.get((c * width * height + i) * wide);
    for (i in 0...width * height)
    {
      var to:Int = i * 4;
      out.set(to + 3, channels > colors ? plane(colors, i) : 255);
      switch (mode)
      {
        case 2:
          for (c in 0...3) out.set(to + c, data.get(palette + c * 256 + plane(0, i)));
        case 4:
          var black:Int = plane(3, i); // (guardados al revés: 255 es nada de tinta)
          for (c in 0...3) out.set(to + c, Std.int(plane(c, i) * black / 255 + 0.5));
        default:
          for (c in 0...3) out.set(to + c, plane(mode == 3 ? c : 0, i));
      }
    }
    // Photoshop mezcla los colores con blanco donde hay transparencia: se saca esa mezcla. (Otros programas no lo hacen, y se nota
    // porque hay colores más oscuros de lo que se puede con esa mezcla.)
    var blended:Bool = channels > colors && mode != 2;
    for (i in 0...width * height)
    {
      if (!blended) break;
      var alpha:Int = out.get(i * 4 + 3);
      if (alpha == 0 || alpha == 255) continue;
      for (c in 0...3)
      {
        if (out.get(i * 4 + c) + 1 < 255 - alpha) blended = false;
      }
    }
    if (blended)
    {
      for (i in 0...width * height)
      {
        var alpha:Int = out.get(i * 4 + 3);
        if (alpha == 0 || alpha == 255) continue;
        for (c in 0...3)
        {
          var value:Float = (out.get(i * 4 + c) - (255 - alpha)) * 255 / alpha;
          out.set(i * 4 + c, value < 0 ? 0 : (value > 255 ? 255 : Std.int(value + 0.5)));
        }
      }
    }
    return new RtxImage(width, height, out, 'PSD');
  }

  static function unpackBits(data:Bytes, at:Int, end:Int, out:Bytes, to:Int, length:Int):Void
  {
    var stop:Int = to + length;
    if (end > data.length) end = data.length;
    while (at < end && to < stop)
    {
      var head:Int = data.get(at++);
      if (head < 128)
      {
        for (i in 0...head + 1)
        {
          if (at < end && to < stop) out.set(to++, data.get(at++));
        }
      }
      else if (head > 128)
      {
        var value:Int = at < end ? data.get(at++) : 0;
        for (i in 0...257 - head)
        {
          if (to < stop) out.set(to++, value);
        }
      }
    }
  }

  //
  // GIF (el primer cuadro)
  //

  public static function gif(data:Bytes):Null<RtxImage>
  {
    if (data.length < 14 || data.getString(0, 3) != 'GIF') return null;
    var width:Int = data.getUInt16(6);
    var height:Int = data.getUInt16(8);
    var flags:Int = data.get(10);
    var at:Int = 13;
    var palette:Int = -1;
    if ((flags & 0x80) != 0)
    {
      palette = at;
      at += 3 << ((flags & 7) + 1);
    }
    var clear:Int = -1;
    var out:Bytes = Bytes.alloc(width * height * 4);
    while (at < data.length)
    {
      var kind:Int = data.get(at++);
      if (kind == 0x21)
      {
        if (data.get(at) == 0xF9 && (data.get(at + 2) & 1) == 1) clear = data.get(at + 5);
        at++;
        while (at < data.length && data.get(at) != 0) at += data.get(at) + 1;
        at++;
      }
      else if (kind == 0x2C)
      {
        var left:Int = data.getUInt16(at);
        var top:Int = data.getUInt16(at + 2);
        var w:Int = data.getUInt16(at + 4);
        var h:Int = data.getUInt16(at + 6);
        var local:Int = data.get(at + 8);
        at += 9;
        if ((local & 0x80) != 0)
        {
          palette = at;
          at += 3 << ((local & 7) + 1);
        }
        if (palette < 0) return null;
        var indices:Null<Bytes> = gifPixels(data, at, w * h);
        if (indices == null) return null;
        var rows:Array<Int> = [for (y in 0...h) y];
        if ((local & 0x40) != 0)
        {
          // (los entrelazados traen primero una fila de cada ocho)
          rows = [];
          for (pass in [[0, 8], [4, 8], [2, 4], [1, 2]])
          {
            var y:Int = pass[0];
            while (y < h)
            {
              rows.push(y);
              y += pass[1];
            }
          }
        }
        for (i in 0...h)
        {
          for (x in 0...w)
          {
            var px:Int = left + x;
            var py:Int = top + rows[i];
            var index:Int = indices.get(i * w + x);
            if (px >= width || py >= height || index == clear) continue;
            var to:Int = (py * width + px) * 4;
            for (c in 0...3) out.set(to + c, data.get(palette + index * 3 + c));
            out.set(to + 3, 255);
          }
        }
        return new RtxImage(width, height, out, 'GIF');
      }
      else
        break;
    }
    return null;
  }

  static function gifPixels(data:Bytes, at:Int, count:Int):Null<Bytes>
  {
    var size:Int = data.get(at++);
    if (size < 1 || size > 11) return null;
    var packed:BytesBuffer = new BytesBuffer();
    while (at < data.length && data.get(at) != 0)
    {
      var length:Int = data.get(at++);
      if (at + length > data.length) length = data.length - at;
      packed.addBytes(data, at, length);
      at += length;
    }
    var source:Bytes = packed.getBytes();
    var out:Bytes = Bytes.alloc(count);
    lzw(source, 0, source.length, size + 1, 1 << size, (1 << size) + 1, false, out);
    return out;
  }

  /**
   * LZW, el de los `.gif` (`high` en `false`: los bits empiezan por abajo) y los `.tif` (por arriba, y crece un código antes).
   */
  static function lzw(data:Bytes, at:Int, end:Int, start:Int, clear:Int, stop:Int, high:Bool, out:Bytes):Int
  {
    var before:Array<Int> = [for (i in 0...4097) -1];
    var last:Bytes = Bytes.alloc(4097);
    var length:Array<Int> = [for (i in 0...4097) 1];
    for (i in 0...clear) last.set(i, i & 255);
    var size:Int = start;
    var next:Int = stop + 1;
    var old:Int = -1;
    var to:Int = 0;
    var hold:Int = 0;
    var held:Int = 0;
    var early:Int = high ? 1 : 0;
    while (to < out.length)
    {
      while (held < size)
      {
        if (at >= end) return to;
        if (high) hold = (hold << 8) | data.get(at++);
        else hold |= data.get(at++) << held;
        held += 8;
      }
      var code:Int;
      if (high)
      {
        code = (hold >>> (held - size)) & ((1 << size) - 1);
        held -= size;
        hold &= (1 << held) - 1;
      }
      else
      {
        code = hold & ((1 << size) - 1);
        hold >>>= size;
        held -= size;
      }
      if (code == clear)
      {
        size = start;
        next = stop + 1;
        old = -1;
        continue;
      }
      if (code == stop) return to;
      if (code > next || (code == next && old < 0)) return to; // (está roto)
      var from:Int = code < next ? code : old;
      var total:Int = length[from] + (code < next ? 0 : 1);
      var place:Int = to + total - 1;
      if (code >= next) place--; // (el último es igual al primero, que todavía no se sabe)
      var walk:Int = from;
      var first:Int = 0;
      while (walk >= 0)
      {
        first = last.get(walk);
        if (place < out.length) out.set(place, first);
        place--;
        walk = before[walk];
      }
      if (code >= next && to + total - 1 < out.length) out.set(to + total - 1, first);
      to += total;
      if (old >= 0 && next < 4096)
      {
        before[next] = old;
        last.set(next, first);
        length[next] = length[old] + 1;
        next++;
        if (next + early == 1 << size && size < 12) size++;
      }
      old = code;
    }
    return to;
  }

  //
  // SGI (.sgi, .rgb, .rgba, .bw)
  //

  public static function sgi(data:Bytes):Null<RtxImage>
  {
    if (data.length < 512 || big16(data, 0) != 474) return null;
    var packed:Bool = data.get(2) == 1;
    var wide:Int = data.get(3);
    var width:Int = big16(data, 6);
    var height:Int = big16(data, 8);
    var channels:Int = big16(data, 4) < 3 ? 1 : big16(data, 10);
    if (wide != 1 || width == 0 || height == 0 || channels < 1) return null;
    if (channels > 4) channels = 4;
    var out:Bytes = Bytes.alloc(width * height * 4);
    var line:Bytes = Bytes.alloc(width);
    for (c in 0...channels)
    {
      for (y in 0...height)
      {
        if (packed)
        {
          var at:Int = big32(data, 512 + (c * height + y) * 4);
          var x:Int = 0;
          while (x < width && at < data.length)
          {
            var head:Int = data.get(at++);
            var count:Int = head & 127;
            if (count == 0) break;
            if (head > 127)
            {
              while (count-- > 0 && x < width && at < data.length) line.set(x++, data.get(at++));
            }
            else
            {
              var value:Int = at < data.length ? data.get(at++) : 0;
              while (count-- > 0 && x < width) line.set(x++, value);
            }
          }
        }
        else
        {
          var from:Int = 512 + (c * height + y) * width;
          if (from + width > data.length) return null;
          line.blit(0, data, from, width);
        }
        for (x in 0...width)
        {
          var to:Int = ((height - 1 - y) * width + x) * 4;
          var value:Int = line.get(x);
          var isAlpha:Bool = c == 3 || (channels == 2 && c == 1);
          if (isAlpha) out.set(to + 3, value);
          else
          {
            out.set(to + c, value);
            if (channels < 3)
            {
              out.set(to + 1, value);
              out.set(to + 2, value);
            }
          }
          if (c == 0 && (channels == 1 || channels == 3)) out.set(to + 3, 255);
        }
      }
    }
    return new RtxImage(width, height, out, 'SGI');
  }

  //
  // TIFF
  //

  public static function tiff(data:Bytes):Null<RtxImage>
  {
    if (data.length < 16) return null;
    var little:Bool = data.get(0) == 0x49 && data.get(1) == 0x49;
    if (!little && !(data.get(0) == 0x4D && data.get(1) == 0x4D)) return null;
    inline function u16(at:Int):Int
      return little ? data.getUInt16(at) : big16(data, at);
    inline function u32(at:Int):Int
      return little ? data.getInt32(at) : big32(data, at);
    if (u16(2) != 42) return null;
    var tags:Map<Int, Array<Int>> = new Map();
    var at:Int = u32(4);
    if (at <= 0 || at + 2 > data.length) return null;
    for (i in 0...u16(at))
    {
      var entry:Int = at + 2 + i * 12;
      if (entry + 12 > data.length) break;
      var type:Int = u16(entry + 2);
      var count:Int = u32(entry + 4);
      var size:Int = type == 3 ? 2 : (type == 4 ? 4 : 1);
      if ((type != 1 && type != 3 && type != 4) || count < 1) continue;
      var from:Int = count * size <= 4 ? entry + 8 : u32(entry + 8);
      if (from < 0 || from + count * size > data.length) continue;
      tags.set(u16(entry), [for (k in 0...count) size == 2 ? u16(from + k * 2) : (size == 4 ? u32(from + k * 4) : data.get(from + k))]);
    }
    function tag(id:Int, other:Int):Int
      return tags.exists(id) ? tags.get(id)[0] : other;
    var width:Int = tag(256, 0);
    var height:Int = tag(257, 0);
    var bits:Int = tag(258, 1);
    var packing:Int = tag(259, 1);
    var kind:Int = tag(262, 1); // 0 blanco es cero, 1 negro es cero, 2 RGB, 3 con paleta
    var samples:Int = tag(277, 1);
    var predictor:Int = tag(317, 1);
    var separate:Bool = tag(284, 1) == 2;
    if (width <= 0 || height <= 0 || width > 32768 || height > 32768 || kind > 3) return null;
    if ((bits != 1 && bits != 4 && bits != 8 && bits != 16) || (separate && samples > 1)) return null;
    var tiled:Bool = tags.exists(322);
    var pieceWidth:Int = tiled ? tag(322, width) : width;
    var pieceHeight:Int = tiled ? tag(323, height) : tag(278, height);
    if (pieceHeight <= 0 || pieceHeight > height && !tiled) pieceHeight = height;
    var offsets:Null<Array<Int>> = tags.get(tiled ? 324 : 273);
    var sizes:Null<Array<Int>> = tags.get(tiled ? 325 : 279);
    if (offsets == null) return null;
    var across:Int = Std.int((width + pieceWidth - 1) / pieceWidth);
    var row:Int = (pieceWidth * samples * bits + 7) >> 3;
    var step:Int = bits >> 3;
    var palette:Null<Array<Int>> = tags.get(320);
    var extra:Int = tag(338, 0);
    var out:Bytes = Bytes.alloc(width * height * 4);
    for (index in 0...offsets.length)
    {
      var from:Int = offsets[index];
      var length:Int = sizes != null && index < sizes.length ? sizes[index] : data.length - from;
      if (from < 0 || from + length > data.length) length = data.length - from;
      if (length <= 0) continue;
      var piece:Bytes = Bytes.alloc(row * pieceHeight);
      switch (packing)
      {
        case 1: piece.blit(0, data, from, length < piece.length ? length : piece.length);
        case 5: lzw(data, from, from + length, 9, 256, 257, true, piece);
        case 8 | 32946:
          try
          {
            var open:Bytes = Inflate.zlib(data, from, length);
            piece.blit(0, open, 0, open.length < piece.length ? open.length : piece.length);
          }
          catch (e:Dynamic) return null;
        case 32773: unpackBits(data, from, from + length, piece, 0, piece.length);
        default: return null;
      }
      var left:Int = (index % across) * pieceWidth;
      var top:Int = Std.int(index / across) * pieceHeight;
      for (y in 0...pieceHeight)
      {
        if (top + y >= height) break;
        var line:Int = y * row;
        if (predictor == 2 && bits == 8)
        {
          for (i in samples...pieceWidth * samples) piece.set(line + i, (piece.get(line + i) + piece.get(line + i - samples)) & 255);
        }
        for (x in 0...pieceWidth)
        {
          if (left + x >= width) break;
          var to:Int = ((top + y) * width + left + x) * 4;
          inline function sample(c:Int):Int
          {
            var spot:Int = x * samples + c;
            return bits == 8 ? piece.get(line + spot) : (bits == 16 ? piece.get(line + spot * 2 + (little ? 1 : 0)) : (piece.get(line
              + ((spot * bits) >> 3)) >> (8 - bits - ((spot * bits) & 7))) & ((1 << bits) - 1));
          }
          var first:Int = sample(0);
          var colors:Int = kind == 2 ? 3 : 1;
          if (kind == 3 && palette != null)
          {
            var total:Int = Std.int(palette.length / 3);
            for (c in 0...3) out.set(to + c, palette[c * total + first] >> 8);
          }
          else if (kind == 2)
          {
            for (c in 0...3) out.set(to + c, sample(c));
          }
          else
          {
            if (bits < 8) first = Std.int(first * 255 / ((1 << bits) - 1));
            if (kind == 0) first = 255 - first;
            for (c in 0...3) out.set(to + c, first);
          }
          var alpha:Int = samples > colors ? sample(colors) : 255;
          out.set(to + 3, alpha);
          if (extra == 1 && samples > colors && alpha > 0 && alpha < 255)
          {
            // (los colores venían multiplicados por la transparencia)
            for (c in 0...3)
            {
              var value:Int = Std.int(out.get(to + c) * 255 / alpha + 0.5);
              out.set(to + c, value > 255 ? 255 : value);
            }
          }
        }
      }
    }
    return new RtxImage(width, height, out, 'TIFF');
  }

  //
  // HDR (Radiance)
  //

  public static function hdr(data:Bytes):Null<RtxImage>
  {
    if (data.length < 20 || data.get(0) != '#'.code || data.get(1) != '?'.code) return null;
    var at:Int = 0;
    function line():String
    {
      var from:Int = at;
      while (at < data.length && data.get(at) != 10) at++;
      at++;
      return data.getString(from, at - 1 - from);
    }
    while (at < data.length)
    {
      if (StringTools.trim(line()) == '') break;
    }
    var words:Array<String> = StringTools.trim(line()).split(' ');
    if (words.length < 4 || words[0].charAt(1) != 'Y') return null; // (los acostados casi no existen)
    var height:Null<Int> = Std.parseInt(words[1]);
    var width:Null<Int> = Std.parseInt(words[3]);
    if (width == null || height == null || width <= 0 || height <= 0 || width > 32768 || height > 32768) return null;
    var out:Bytes = Bytes.alloc(width * height * 16);
    var row:Bytes = Bytes.alloc(width * 4);
    for (y in 0...height)
    {
      if (at + 4 > data.length) return null;
      if (width >= 8 && width < 32768 && data.get(at) == 2 && data.get(at + 1) == 2 && data.get(at + 2) < 128)
      {
        at += 4;
        for (c in 0...4)
        {
          var x:Int = 0;
          while (x < width && at < data.length)
          {
            var count:Int = data.get(at++);
            if (count > 128)
            {
              count -= 128;
              var value:Int = at < data.length ? data.get(at++) : 0;
              while (count-- > 0 && x < width) row.set(x++ * 4 + c, value);
            }
            else
            {
              while (count-- > 0 && x < width && at < data.length) row.set(x++ * 4 + c, data.get(at++));
            }
          }
        }
      }
      else
      {
        // Sin comprimir, o con el sistema viejo de repeticiones (1, 1, 1, cuántas)
        var x:Int = 0;
        var shift:Int = 0;
        while (x < width && at + 4 <= data.length)
        {
          if (data.get(at) == 1 && data.get(at + 1) == 1 && data.get(at + 2) == 1 && x > 0)
          {
            for (i in 0...data.get(at + 3) << shift)
            {
              if (x >= width) break;
              row.blit(x * 4, row, (x - 1) * 4, 4);
              x++;
            }
            shift += 8;
          }
          else
          {
            row.blit(x * 4, data, at, 4);
            x++;
            shift = 0;
          }
          at += 4;
        }
      }
      var to:Int = (words[0].charAt(0) == '-' ? y : height - 1 - y) * width * 16;
      for (x in 0...width)
      {
        var exponent:Int = row.get(x * 4 + 3);
        var scale:Float = exponent == 0 ? 0 : Math.pow(2, exponent - 136);
        for (c in 0...3) out.setFloat(to + x * 16 + c * 4, row.get(x * 4 + c) * scale);
        out.setFloat(to + x * 16 + 12, 1);
      }
    }
    return RtxImage.fromFloats(width, height, out, 'HDR');
  }
}
