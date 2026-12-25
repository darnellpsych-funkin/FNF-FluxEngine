package flux3drtx.texture;

import haxe.ds.Vector;
import haxe.io.Bytes;
import haxe.io.BytesBuffer;

/**
 * Los `.png`, para cuando no los lee el juego (una imagen adentro de un modelo, por ejemplo).
 */
class PngFile
{
  public static function read(data:Bytes):RtxImage
  {
    var width:Int = 0;
    var height:Int = 0;
    var depth:Int = 8;
    var kind:Int = 6;
    var interlaced:Bool = false;
    var palette:Null<Bytes> = null;
    var clear:Null<Bytes> = null;
    var packed:BytesBuffer = new BytesBuffer();
    var at:Int = 8;
    while (at + 8 <= data.length)
    {
      var length:Int = big(data, at);
      if (length < 0 || at + 12 + length > data.length) break;
      switch (data.getString(at + 4, 4))
      {
        case 'IHDR':
          width = big(data, at + 8);
          height = big(data, at + 12);
          depth = data.get(at + 16);
          kind = data.get(at + 17);
          interlaced = data.get(at + 20) == 1;
        case 'PLTE':
          palette = data.sub(at + 8, length);
        case 'tRNS':
          clear = data.sub(at + 8, length);
        case 'IDAT':
          packed.addBytes(data, at + 8, length);
        case 'IEND':
          break;
      }
      at += 12 + length;
    }
    if (width < 1 || height < 1 || width > 16384 || height > 16384) throw 'el .png está mal';
    var bytes:Bytes = packed.getBytes();
    var raw:Bytes = Inflate.zlib(bytes, 0, bytes.length);
    var out:Bytes = Bytes.alloc(width * height * 4);
    var channels:Int = [1, 0, 3, 1, 2, 0, 4][kind];
    var from:Int = 0;
    // un .png entrelazado son siete imágenes, cada una con algunos de los puntos
    var passes:Array<Array<Int>> = interlaced ? [
      [0, 0, 8, 8], [4, 0, 8, 8], [0, 4, 4, 8], [2, 0, 4, 4], [0, 2, 2, 4], [1, 0, 2, 2], [0, 1, 1, 2]
    ] : [[0, 0, 1, 1]];
    for (pass in passes)
    {
      var w:Int = Std.int((width - pass[0] + pass[2] - 1) / pass[2]);
      var h:Int = Std.int((height - pass[1] + pass[3] - 1) / pass[3]);
      if (w <= 0 || h <= 0) continue;
      from = unpack(raw, from, w, h, depth, channels, kind, palette, clear, out, width, pass);
    }
    return new RtxImage(width, height, out, 'PNG');
  }

  static inline function big(data:Bytes, at:Int):Int
    return (data.get(at) << 24) | (data.get(at + 1) << 16) | (data.get(at + 2) << 8) | data.get(at + 3);

  static function unpack(raw:Bytes, from:Int, w:Int, h:Int, depth:Int, channels:Int, kind:Int, palette:Null<Bytes>, clear:Null<Bytes>, out:Bytes,
      width:Int, pass:Array<Int>):Int
  {
    var stride:Int = (w * channels * depth + 7) >> 3;
    var step:Int = (channels * depth + 7) >> 3;
    var before:Int = -1;
    var values:Vector<Int> = new Vector<Int>(4);
    var scale:Int = depth < 8 && kind != 3 ? Std.int(255 / ((1 << depth) - 1)) : 1;
    for (y in 0...h)
    {
      var filter:Int = raw.get(from);
      var line:Int = from + 1;
      for (i in 0...stride)
      {
        var a:Int = i >= step ? raw.get(line + i - step) : 0;
        var b:Int = before >= 0 ? raw.get(before + i) : 0;
        var value:Int = raw.get(line + i);
        switch (filter)
        {
          case 1:
            value += a;
          case 2:
            value += b;
          case 3:
            value += (a + b) >> 1;
          case 4:
            var c:Int = i >= step && before >= 0 ? raw.get(before + i - step) : 0;
            var p:Int = a + b - c;
            var pa:Int = p > a ? p - a : a - p;
            var pb:Int = p > b ? p - b : b - p;
            var pc:Int = p > c ? p - c : c - p;
            value += pa <= pb && pa <= pc ? a : (pb <= pc ? b : c);
        }
        raw.set(line + i, value & 255);
      }
      for (x in 0...w)
      {
        for (c in 0...channels)
        {
          values[c] = switch (depth)
          {
            case 8: raw.get(line + x * channels + c);
            case 16: raw.get(line + (x * channels + c) * 2);
            default: (raw.get(line + ((x * depth) >> 3)) >> (8 - depth - ((x * depth) & 7))) & ((1 << depth) - 1);
          };
        }
        var to:Int = ((pass[1] + y * pass[3]) * width + pass[0] + x * pass[2]) * 4;
        var alpha:Int = 255;
        switch (kind)
        {
          case 3:
            var index:Int = values[0];
            if (palette != null && index * 3 + 2 < palette.length)
            {
              out.set(to, palette.get(index * 3));
              out.set(to + 1, palette.get(index * 3 + 1));
              out.set(to + 2, palette.get(index * 3 + 2));
            }
            if (clear != null && index < clear.length) alpha = clear.get(index);
          case 0 | 4:
            var gray:Int = values[0] * scale;
            out.set(to, gray);
            out.set(to + 1, gray);
            out.set(to + 2, gray);
            if (kind == 4) alpha = values[1];
            else if (clear != null && clear.length > 1 && (depth == 16 ? clear.get(0) : clear.get(1)) == values[0]) alpha = 0;
          default:
            for (c in 0...3) out.set(to + c, values[c]);
            if (kind == 6) alpha = values[3];
            else if (clear != null && clear.length > 5)
            {
              var side:Int = depth == 16 ? 0 : 1;
              if (clear.get(side) == values[0] && clear.get(2 + side) == values[1] && clear.get(4 + side) == values[2]) alpha = 0;
            }
        }
        out.set(to + 3, alpha);
      }
      before = line;
      from = line + stride;
    }
    return from;
  }
}
