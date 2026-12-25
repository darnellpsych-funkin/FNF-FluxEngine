package flux3drtx.texture;

import haxe.io.Bytes;

/**
 * PVRTC, el de los iPhone y los celulares viejos con PowerVR. Cada bloque guarda dos colores que se mezclan con los de los bloques
 * vecinos, así que no se puede leer de a uno: se lee la imagen entera (con lados que sean potencias de dos).
 */
class PvrtcBlocks
{
  static final BLEND:Array<Int> = [0, 3, 5, 8];

  public static function decode(src:Bytes, at:Int, width:Int, height:Int, two:Bool):Null<Bytes>
  {
    if (!isPower(width) || !isPower(height)) return null;
    var wide:Int = two ? 8 : 4;
    var realWidth:Int = width;
    var realHeight:Int = height;
    width = width < wide * 2 ? wide * 2 : width;
    height = height < 8 ? 8 : height;
    var across:Int = Std.int(width / wide);
    var down:Int = height >> 2;

    // Los dos colores de cada bloque (cuatro números cada uno), y cuánto de cada uno lleva cada píxel
    var first:Bytes = Bytes.alloc(across * down * 4);
    var second:Bytes = Bytes.alloc(across * down * 4);
    var amount:Bytes = Bytes.alloc(width * height);
    for (blockY in 0...down)
    {
      for (blockX in 0...across)
      {
        var place:Int = at + twiddle(blockX, blockY, across, down) * 8;
        var colors:Int = src.getInt32(place + 4);
        colorA(colors & 0xFFFF, first, (blockY * across + blockX) * 4);
        colorB(colors >>> 16, second, (blockY * across + blockX) * 4);
        modulate(src.getInt32(place), (colors & 1) == 1, two, amount, blockX * wide + blockY * 4 * width, width);
      }
    }
    if (two) fillGaps(amount, width, height);

    var out:Bytes = Bytes.alloc(realWidth * realHeight * 4);
    for (y in 0...realHeight)
    {
      var fromY:Int = (y - 2 + height) % height;
      var top:Int = fromY >> 2;
      var bottom:Int = (top + 1) % down;
      var v:Int = fromY & 3;
      for (x in 0...realWidth)
      {
        var fromX:Int = (x - (wide >> 1) + width) % width;
        var left:Int = Std.int(fromX / wide);
        var right:Int = (left + 1) % across;
        var u:Int = fromX % wide;
        var p:Int = (top * across + left) * 4;
        var q:Int = (top * across + right) * 4;
        var r:Int = (bottom * across + left) * 4;
        var s:Int = (bottom * across + right) * 4;
        var part:Int = amount.get(y * width + x);
        var clear:Bool = part == 20; // (4 de 8, y transparente)
        if (clear) part = 4;
        var to:Int = (y * realWidth + x) * 4;
        for (c in 0...4)
        {
          var low:Int = mix(first, p + c, q + c, r + c, s + c, u, v, wide);
          var high:Int = mix(second, p + c, q + c, r + c, s + c, u, v, wide);
          if (c < 3)
          {
            low = two ? (low >> 7) + (low >> 2) : (low >> 6) + (low >> 1);
            high = two ? (high >> 7) + (high >> 2) : (high >> 6) + (high >> 1);
          }
          else
          {
            low = two ? (low >> 5) + (low >> 1) : (low >> 4) + low;
            high = two ? (high >> 5) + (high >> 1) : (high >> 4) + high;
          }
          out.set(to + c, (low * (8 - part) + high * part) >> 3);
        }
        if (clear) out.set(to + 3, 0);
      }
    }
    return out;
  }

  static inline function isPower(value:Int):Bool
    return value > 0 && (value & (value - 1)) == 0;

  static inline function mix(data:Bytes, p:Int, q:Int, r:Int, s:Int, u:Int, v:Int, wide:Int):Int
    return (data.get(p) * (wide - u) + data.get(q) * u) * (4 - v) + (data.get(r) * (wide - u) + data.get(s) * u) * v;

  /**
   * Los bloques están guardados en zigzag, mezclando los bits de `x` y de `y`.
   */
  static function twiddle(x:Int, y:Int, across:Int, down:Int):Int
  {
    var small:Int = across < down ? across : down;
    var result:Int = 0;
    var bit:Int = 0;
    var size:Int = 1;
    while (size < small)
    {
      if ((y & size) != 0) result |= 1 << (bit * 2);
      if ((x & size) != 0) result |= 1 << (bit * 2 + 1);
      size <<= 1;
      bit++;
    }
    return result | ((across > down ? x : y) >> bit) << (bit * 2);
  }

  static function colorA(value:Int, out:Bytes, to:Int):Void
  {
    if ((value & 0x8000) != 0)
    {
      out.set(to, (value >> 10) & 31);
      out.set(to + 1, (value >> 5) & 31);
      out.set(to + 2, (value & 0x1E) | ((value >> 4) & 1));
      out.set(to + 3, 15);
    }
    else
    {
      out.set(to, five((value >> 8) & 15));
      out.set(to + 1, five((value >> 4) & 15));
      out.set(to + 2, ((value & 14) << 1) | ((value & 14) >> 2));
      out.set(to + 3, (value >> 11) & 14);
    }
  }

  static function colorB(value:Int, out:Bytes, to:Int):Void
  {
    if ((value & 0x8000) != 0)
    {
      out.set(to, (value >> 10) & 31);
      out.set(to + 1, (value >> 5) & 31);
      out.set(to + 2, value & 31);
      out.set(to + 3, 15);
    }
    else
    {
      out.set(to, five((value >> 8) & 15));
      out.set(to + 1, five((value >> 4) & 15));
      out.set(to + 2, five(value & 15));
      out.set(to + 3, (value >> 11) & 14);
    }
  }

  static inline function five(value:Int):Int
    return (value << 1) | (value >> 3);

  static inline final EMPTY:Int = 255;
  static inline final EMPTY_H:Int = 254;
  static inline final EMPTY_V:Int = 253;

  static function modulate(bits:Int, special:Bool, two:Bool, out:Bytes, to:Int, width:Int):Void
  {
    if (!two)
    {
      for (i in 0...16)
      {
        var value:Int = (bits >>> (i * 2)) & 3;
        out.set(to + (i & 3) + (i >> 2) * width, special ? (value == 0 ? 0 : (value == 1 ? 4 : (value == 2 ? 20 : 8))) : BLEND[value]);
      }
      return;
    }
    if (!special)
    {
      for (i in 0...32) out.set(to + (i & 7) + (i >> 3) * width, ((bits >>> i) & 1) * 8);
      return;
    }
    // Solo viene uno de cada dos píxeles, como un tablero de damas: los otros salen de sus vecinos.
    var gap:Int = EMPTY;
    if ((bits & 1) != 0)
    {
      gap = (bits & (1 << 20)) != 0 ? EMPTY_V : EMPTY_H;
      if ((bits & (1 << 21)) != 0) bits |= 1 << 20;
      else bits &= ~(1 << 20);
    }
    if ((bits & 2) != 0) bits |= 1;
    else bits &= ~1;
    var next:Int = 0;
    for (y in 0...4)
    {
      for (x in 0...8)
      {
        if (((x ^ y) & 1) == 0)
        {
          out.set(to + x + y * width, BLEND[(bits >>> next) & 3]);
          next += 2;
        }
        else
          out.set(to + x + y * width, gap);
      }
    }
  }

  static function fillGaps(amount:Bytes, width:Int, height:Int):Void
  {
    var original:Bytes = amount.sub(0, amount.length);
    for (y in 0...height)
    {
      for (x in 0...width)
      {
        var kind:Int = original.get(y * width + x);
        if (kind < EMPTY_V) continue;
        var left:Int = original.get(y * width + (x + width - 1) % width);
        var right:Int = original.get(y * width + (x + 1) % width);
        var up:Int = original.get(((y + height - 1) % height) * width + x);
        var down:Int = original.get(((y + 1) % height) * width + x);
        var value:Int = switch (kind)
        {
          case EMPTY_H: (left + right + 1) >> 1;
          case EMPTY_V: (up + down + 1) >> 1;
          default: (left + right + up + down + 2) >> 2;
        };
        amount.set(y * width + x, value);
      }
    }
  }
}
