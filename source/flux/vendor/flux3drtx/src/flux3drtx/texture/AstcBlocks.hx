package flux3drtx.texture;

import haxe.io.Bytes;

/**
 * Los bloques ASTC (celulares y consolas), de cualquier tamaño, de 4x4 a 12x12. Los colores HDR de ASTC no se leen: quedan en
 * violeta, como hacen las placas de video que no los tienen.
 */
class AstcBlocks
{
  // Cuántos valores distintos entran, y con qué se escriben: (bits, 3 si usa trits, 5 si usa quints)
  static final RANGES:Array<Array<Int>> = [
    [1, 0], [0, 3], [2, 0], [0, 5], [1, 3], [3, 0], [1, 5], [2, 3], [4, 0], [2, 5], [3, 3], [5, 0], [3, 5], [4, 3], [6, 0], [4, 5], [5, 3], [7, 0],
    [5, 5], [6, 3], [8, 0]
  ];

  // Para pasar los valores con trits y quints a 0-255
  static final TRIT_C:Array<Int> = [0, 204, 93, 44, 22, 11, 5];
  static final QUINT_C:Array<Int> = [0, 113, 54, 26, 13, 6];

  static final VALUES:Array<Int> = [for (i in 0...64) 0];
  static final COLORS:Array<Int> = [for (i in 0...32) 0];
  static final WEIGHTS:Array<Int> = [for (i in 0...130) 0];
  static final ENDS:Array<Int> = [for (i in 0...32) 0];
  static final MODES:Array<Int> = [0, 0, 0, 0];
  static final BLOCK:Bytes = Bytes.alloc(16);
  static final REVERSED:Bytes = Bytes.alloc(16);

  static inline function clamp(value:Int):Int
    return value < 0 ? 0 : (value > 255 ? 255 : value);

  /**
   * `count` bits (hasta 24) desde el bit `at`.
   */
  static function bits(data:Bytes, at:Int, count:Int):Int
  {
    var value:Int = 0;
    var got:Int = 0;
    while (got < count)
    {
      var place:Int = (at + got) >> 3;
      var from:Int = (at + got) & 7;
      var take:Int = 8 - from;
      if (take > count - got) take = count - got;
      if (place < 16) value |= ((data.get(place) >> from) & ((1 << take) - 1)) << got;
      got += take;
    }
    return value;
  }

  static inline function sizeOf(range:Int, count:Int):Int
  {
    var kind:Int = RANGES[range][1];
    return count * RANGES[range][0] + (kind == 3 ? Std.int((8 * count + 4) / 5) : (kind == 5 ? Std.int((7 * count + 2) / 3) : 0));
  }

  static function bad(out:Bytes, count:Int):Void
  {
    for (i in 0...count)
    {
      out.set(i * 4, 255);
      out.set(i * 4 + 1, 0);
      out.set(i * 4 + 2, 255);
      out.set(i * 4 + 3, 255);
    }
  }

  public static function decode(src:Bytes, at:Int, out:Bytes, blockWidth:Int, blockHeight:Int):Void
  {
    var texels:Int = blockWidth * blockHeight;
    BLOCK.blit(0, src, at, 16);
    var mode:Int = bits(BLOCK, 0, 11);

    if ((mode & 0x1FF) == 0x1FC)
    {
      // Un bloque de un solo color (16 bits por canal). Con el bit 9 es HDR.
      if ((mode & 0x200) != 0 || bits(BLOCK, 10, 2) != 3) return bad(out, texels);
      var left:Int = bits(BLOCK, 12, 13);
      var right:Int = bits(BLOCK, 25, 13);
      var top:Int = bits(BLOCK, 38, 13);
      var bottom:Int = bits(BLOCK, 51, 13);
      if ((left & right & top & bottom) != 0x1FFF && (left >= right || top >= bottom)) return bad(out, texels);
      for (i in 0...texels)
      {
        for (c in 0...4) out.set(i * 4 + c, BLOCK.get(9 + c * 2));
      }
      return;
    }

    // La grilla de pesos
    var gridWidth:Int = 0;
    var gridHeight:Int = 0;
    var dual:Bool = false;
    var high:Bool = false;
    var range:Int;
    if ((mode & 3) != 0)
    {
      range = ((mode >> 4) & 1) | ((mode & 3) << 1);
      var a:Int = (mode >> 5) & 3;
      var b:Int = (mode >> 7) & 3;
      switch ((mode >> 2) & 3)
      {
        case 0:
          gridWidth = b + 4;
          gridHeight = a + 2;
        case 1:
          gridWidth = b + 8;
          gridHeight = a + 2;
        case 2:
          gridWidth = a + 2;
          gridHeight = b + 8;
        default:
          if ((b & 2) != 0)
          {
            gridWidth = (b & 1) + 2;
            gridHeight = a + 2;
          }
          else
          {
            gridWidth = a + 2;
            gridHeight = (b & 1) + 6;
          }
      }
      high = (mode & 0x200) != 0;
      dual = (mode & 0x400) != 0;
    }
    else
    {
      if ((mode & 15) == 0) return bad(out, texels);
      range = ((mode >> 4) & 1) | (((mode >> 2) & 3) << 1);
      var a:Int = (mode >> 5) & 3;
      high = (mode & 0x200) != 0;
      dual = (mode & 0x400) != 0;
      switch ((mode >> 7) & 3)
      {
        case 0:
          gridWidth = 12;
          gridHeight = a + 2;
        case 1:
          gridWidth = a + 2;
          gridHeight = 12;
        case 2:
          gridWidth = a + 6;
          gridHeight = ((mode >> 9) & 3) + 6;
          high = dual = false;
        default:
          if (a > 1) return bad(out, texels);
          gridWidth = a == 0 ? 6 : 10;
          gridHeight = a == 0 ? 10 : 6;
      }
    }
    if (range < 2 || gridWidth > blockWidth || gridHeight > blockHeight) return bad(out, texels);
    var weightRange:Int = range - 2 + (high ? 6 : 0);
    var weightCount:Int = gridWidth * gridHeight * (dual ? 2 : 1);
    var weightBits:Int = sizeOf(weightRange, weightCount);
    if (weightCount > 64 || weightBits < 24 || weightBits > 96) return bad(out, texels);

    // Las zonas y cómo se escriben sus colores
    var parts:Int = bits(BLOCK, 11, 2) + 1;
    if (dual && parts == 4) return bad(out, texels);
    var seed:Int = 0;
    var colorStart:Int = 17;
    var extra:Int = 0;
    if (parts == 1) MODES[0] = bits(BLOCK, 13, 4);
    else
    {
      seed = bits(BLOCK, 13, 10);
      colorStart = 29;
      var packed:Int = bits(BLOCK, 23, 6);
      if ((packed & 3) == 0)
      {
        for (i in 0...parts) MODES[i] = packed >> 2;
      }
      else
      {
        extra = 3 * parts - 4;
        packed |= bits(BLOCK, 128 - weightBits - extra, extra) << 6;
        var base:Int = (packed & 3) - 1;
        for (i in 0...parts) MODES[i] = ((base + ((packed >> (2 + i)) & 1)) << 2) | ((packed >> (2 + parts + i * 2)) & 3);
      }
    }
    var end:Int = 128 - weightBits - extra;
    var other:Int = -1; // el canal que usa los otros pesos
    if (dual)
    {
      end -= 2;
      other = bits(BLOCK, end, 2);
    }
    var colorCount:Int = 0;
    for (i in 0...parts) colorCount += ((MODES[i] >> 2) + 1) * 2;
    var room:Int = end - colorStart;
    if (colorCount > 18 || room < Std.int((13 * colorCount + 4) / 5)) return bad(out, texels);
    var colorRange:Int = 20;
    while (colorRange > 4 && sizeOf(colorRange, colorCount) > room) colorRange--;

    unpack(BLOCK, colorStart, colorRange, colorCount);
    for (i in 0...colorCount) COLORS[i] = color(VALUES[i], colorRange);
    var from:Int = 0;
    for (i in 0...parts)
    {
      if (!endpoints(MODES[i], from, i * 8))
      {
        // (una zona HDR: queda en violeta)
        setEnd(i * 8, 255, 0, 255, 255);
        setEnd(i * 8 + 4, 255, 0, 255, 255);
      }
      from += ((MODES[i] >> 2) + 1) * 2;
    }

    // Los pesos están al revés, desde el final del bloque.
    for (i in 0...16) REVERSED.set(i, reverse(BLOCK.get(15 - i)));
    unpack(REVERSED, 0, weightRange, weightCount);
    for (i in 0...weightCount) WEIGHTS[i] = weight(VALUES[i], weightRange);
    for (i in weightCount...WEIGHTS.length) WEIGHTS[i] = 0;

    var stepX:Int = Std.int((1024 + (blockWidth >> 1)) / (blockWidth - 1));
    var stepY:Int = Std.int((1024 + (blockHeight >> 1)) / (blockHeight - 1));
    var planes:Int = dual ? 2 : 1;
    var small:Bool = texels < 31;
    for (y in 0...blockHeight)
    {
      var gridY:Int = (stepY * y * (gridHeight - 1) + 32) >> 6;
      for (x in 0...blockWidth)
      {
        var gridX:Int = (stepX * x * (gridWidth - 1) + 32) >> 6;
        var fx:Int = gridX & 15;
        var fy:Int = gridY & 15;
        var first:Int = (gridX >> 4) + (gridY >> 4) * gridWidth;
        var w11:Int = (fx * fy + 8) >> 4;
        var w10:Int = fy - w11;
        var w01:Int = fx - w11;
        var w00:Int = 16 - fx - fy + w11;
        var part:Int = parts == 1 ? 0 : partOf(seed, x, y, parts, small);
        var to:Int = (y * blockWidth + x) * 4;
        for (c in 0...4)
        {
          var plane:Int = c == other ? 1 : 0;
          // (afuera de la grilla el peso de esa esquina es 0, así que no importa qué se lea)
          var weight:Int = (WEIGHTS[first * planes + plane] * w00 + WEIGHTS[(first + 1) * planes + plane] * w01
            + WEIGHTS[(first + gridWidth) * planes + plane] * w10 + WEIGHTS[(first + gridWidth + 1) * planes + plane] * w11 + 8) >> 4;
          var low:Int = ENDS[part * 8 + c];
          var top:Int = ENDS[part * 8 + 4 + c];
          low = (low << 8) | (c == 3 ? low : 128);
          top = (top << 8) | (c == 3 ? top : 128);
          out.set(to + c, ((low * (64 - weight) + top * weight + 32) >> 6) >> 8);
        }
      }
    }
  }

  static function reverse(value:Int):Int
  {
    value = ((value >> 4) & 15) | ((value & 15) << 4);
    value = ((value >> 2) & 0x33) | ((value & 0x33) << 2);
    return ((value >> 1) & 0x55) | ((value & 0x55) << 1);
  }

  /**
   * Lee una lista de valores. Con trits (de a cinco) o quints (de a tres), cada valor queda como `parte << 8 | bits`.
   */
  static function unpack(data:Bytes, at:Int, range:Int, count:Int):Void
  {
    var size:Int = RANGES[range][0];
    var kind:Int = RANGES[range][1];
    if (kind == 0)
    {
      for (i in 0...count) VALUES[i] = bits(data, at + i * size, size);
      return;
    }
    var end:Int = at + sizeOf(range, count);
    var group:Int = kind == 3 ? 5 : 3;
    var i:Int = 0;
    while (i < count)
    {
      var packed:Int = 0;
      var shift:Int = 0;
      for (k in 0...group)
      {
        var low:Int = at < end ? bits(data, at, size) : 0;
        at += size;
        var take:Int = kind == 3 ? (k == 0 || k == 1 || k == 3 ? 2 : 1) : (k == 0 ? 3 : 2);
        for (b in 0...take)
        {
          if (at < end) packed |= bits(data, at, 1) << shift;
          at++;
          shift++;
        }
        VALUES[i + k] = low;
      }
      if (kind == 3) trits(packed, i);
      else quints(packed, i);
      i += group;
    }
  }

  static inline function add(to:Int, part:Int):Void
    VALUES[to] |= part << 8;

  static function trits(t:Int, to:Int):Void
  {
    var c:Int;
    var t3:Int;
    var t4:Int;
    if (((t >> 2) & 7) == 7)
    {
      c = ((t >> 5) << 2) | (t & 3);
      t3 = t4 = 2;
    }
    else
    {
      c = t & 31;
      if (((t >> 5) & 3) == 3)
      {
        t4 = 2;
        t3 = t >> 7;
      }
      else
      {
        t4 = t >> 7;
        t3 = (t >> 5) & 3;
      }
    }
    var t0:Int;
    var t1:Int;
    var t2:Int;
    if ((c & 3) == 3)
    {
      t2 = 2;
      t1 = (c >> 4) & 1;
      var bit:Int = (c >> 3) & 1;
      t0 = (bit << 1) | (((c >> 2) & 1) & (1 - bit));
    }
    else if (((c >> 2) & 3) == 3)
    {
      t2 = 2;
      t1 = 2;
      t0 = c & 3;
    }
    else
    {
      t2 = (c >> 4) & 1;
      t1 = (c >> 2) & 3;
      var bit:Int = (c >> 1) & 1;
      t0 = (bit << 1) | ((c & 1) & (1 - bit));
    }
    add(to, t0);
    add(to + 1, t1);
    add(to + 2, t2);
    add(to + 3, t3);
    add(to + 4, t4);
  }

  static function quints(q:Int, to:Int):Void
  {
    var q0:Int;
    var q1:Int;
    var q2:Int;
    if (((q >> 1) & 3) == 3 && ((q >> 5) & 3) == 0)
    {
      var bit:Int = q & 1;
      q2 = (bit << 2) | ((((q >> 4) & 1) & (1 - bit)) << 1) | (((q >> 3) & 1) & (1 - bit));
      q0 = q1 = 4;
    }
    else
    {
      var c:Int;
      if (((q >> 1) & 3) == 3)
      {
        q2 = 4;
        c = (((q >> 3) & 3) << 3) | ((~(q >> 5) & 3) << 1) | (q & 1);
      }
      else
      {
        q2 = (q >> 5) & 3;
        c = q & 31;
      }
      if ((c & 7) == 5)
      {
        q1 = 4;
        q0 = (c >> 3) & 3;
      }
      else
      {
        q1 = (c >> 3) & 3;
        q0 = c & 7;
      }
    }
    add(to, q0);
    add(to + 1, q1);
    add(to + 2, q2);
  }

  /**
   * Un valor de color, de 0 a 255.
   */
  static function color(value:Int, range:Int):Int
  {
    var size:Int = RANGES[range][0];
    var kind:Int = RANGES[range][1];
    if (kind == 0)
    {
      var result:Int = value << (8 - size);
      var filled:Int = size;
      while (filled < 8)
      {
        result |= result >> filled;
        filled *= 2;
      }
      return result & 255;
    }
    var part:Int = value >> 8;
    var low:Int = value & 255;
    var a:Int = (low & 1) != 0 ? 0x1FF : 0;
    var x:Int = low >> 1; // los demás bits
    var b:Int = 0;
    if (kind == 3)
    {
      b = switch (size)
      {
        case 2: x * 0x116; // b000b0bb0
        case 3: (x << 7) | (x << 2) | x; // cb000cbcb
        case 4: (x << 6) | x; // dcb000dcb
        case 5: (x << 5) | (x >> 2); // edcb000ed
        case 6: (x << 4) | (x >> 4); // fedcb000f
        default: 0;
      };
    }
    else
    {
      b = switch (size)
      {
        case 2: x * 0x10C; // b0000bb00
        case 3: (x << 7) | (x << 1) | (x >> 1); // cb0000cbc
        case 4: (x << 6) | (x >> 1); // dcb0000dc
        case 5: (x << 5) | (x >> 3); // edcb0000e
        default: 0;
      };
    }
    var t:Int = (part * (kind == 3 ? TRIT_C[size] : QUINT_C[size]) + b) ^ a;
    return (a & 0x80) | (t >> 2);
  }

  /**
   * Un peso, de 0 a 64.
   */
  static function weight(value:Int, range:Int):Int
  {
    var size:Int = RANGES[range][0];
    var kind:Int = RANGES[range][1];
    var part:Int = value >> 8;
    var low:Int = value & 255;
    var result:Int;
    if (kind == 0)
    {
      result = switch (size)
      {
        case 1: low * 63;
        case 2: low | (low << 2) | (low << 4);
        case 3: low | (low << 3);
        case 4: (low << 2) | (low >> 2);
        default: (low << 1) | (low >> 4);
      };
    }
    else if (size == 0)
    {
      result = kind == 3 ? [0, 32, 63][part] : [0, 16, 32, 47, 63][part];
    }
    else
    {
      var a:Int = (low & 1) != 0 ? 0x7F : 0;
      var x:Int = low >> 1;
      var b:Int = 0;
      var c:Int;
      if (kind == 3)
      {
        c = size == 1 ? 50 : (size == 2 ? 23 : 11);
        if (size == 2) b = x * 0x45; // b000b0b
        if (size == 3) b = (x << 5) | x; // cb000cb
      }
      else
      {
        c = size == 1 ? 28 : 13;
        if (size == 2) b = x * 0x42; // b0000b0
      }
      var t:Int = (part * c + b) ^ a;
      result = (a & 0x20) | (t >> 2);
    }
    return result > 32 ? result + 1 : result;
  }

  static inline function setEnd(at:Int, red:Int, green:Int, blue:Int, alpha:Int):Void
  {
    ENDS[at] = clamp(red);
    ENDS[at + 1] = clamp(green);
    ENDS[at + 2] = clamp(blue);
    ENDS[at + 3] = clamp(alpha);
  }

  static inline function setBlue(at:Int, red:Int, green:Int, blue:Int, alpha:Int):Void
    setEnd(at, (red + blue) >> 1, (green + blue) >> 1, blue, alpha);

  /**
   * Los dos colores de una zona. `false` si son HDR.
   */
  static function endpoints(mode:Int, from:Int, to:Int):Bool
  {
    var v0:Int = COLORS[from];
    var v1:Int = COLORS[from + 1];
    var v2:Int = COLORS[from + 2];
    var v3:Int = COLORS[from + 3];
    var v4:Int = COLORS[from + 4];
    var v5:Int = COLORS[from + 5];
    var v6:Int = COLORS[from + 6];
    var v7:Int = COLORS[from + 7];
    switch (mode)
    {
      case 0: // gris
        setEnd(to, v0, v0, v0, 255);
        setEnd(to + 4, v1, v1, v1, 255);
      case 1: // gris y diferencia
        var low:Int = (v0 >> 2) | (v1 & 0xC0);
        var top:Int = low + (v1 & 0x3F);
        setEnd(to, low, low, low, 255);
        setEnd(to + 4, top, top, top, 255);
      case 4: // gris y transparencia
        setEnd(to, v0, v0, v0, v2);
        setEnd(to + 4, v1, v1, v1, v3);
      case 5:
        v0 = moved(v1, v0);
        v1 = signedPart(v1);
        v2 = moved(v3, v2);
        v3 = signedPart(v3);
        setEnd(to, v0, v0, v0, v2);
        setEnd(to + 4, v0 + v1, v0 + v1, v0 + v1, v2 + v3);
      case 6 | 10: // un color y cuánto se oscurece
        setEnd(to, (v0 * v3) >> 8, (v1 * v3) >> 8, (v2 * v3) >> 8, mode == 10 ? v4 : 255);
        setEnd(to + 4, v0, v1, v2, mode == 10 ? v5 : 255);
      case 8 | 12: // los dos colores
        var alpha0:Int = mode == 12 ? v6 : 255;
        var alpha1:Int = mode == 12 ? v7 : 255;
        if (v1 + v3 + v5 >= v0 + v2 + v4)
        {
          setEnd(to, v0, v2, v4, alpha0);
          setEnd(to + 4, v1, v3, v5, alpha1);
        }
        else
        {
          setBlue(to, v1, v3, v5, alpha1);
          setBlue(to + 4, v0, v2, v4, alpha0);
        }
      case 9 | 13: // un color y la diferencia
        v0 = moved(v1, v0);
        v1 = signedPart(v1);
        v2 = moved(v3, v2);
        v3 = signedPart(v3);
        v4 = moved(v5, v4);
        v5 = signedPart(v5);
        var alpha0:Int = 255;
        var alpha1:Int = 255;
        if (mode == 13)
        {
          alpha0 = moved(v7, v6);
          alpha1 = alpha0 + signedPart(v7);
        }
        if (v1 + v3 + v5 >= 0)
        {
          setEnd(to, v0, v2, v4, alpha0);
          setEnd(to + 4, v0 + v1, v2 + v3, v4 + v5, alpha1);
        }
        else
        {
          setBlue(to, v0 + v1, v2 + v3, v4 + v5, alpha1);
          setBlue(to + 4, v0, v2, v4, alpha0);
        }
      default:
        return false;
    }
    return true;
  }

  static inline function moved(a:Int, b:Int):Int
    return (b >> 1) | (a & 0x80);

  static inline function signedPart(a:Int):Int
  {
    var value:Int = (a >> 1) & 0x3F;
    return (value & 0x20) != 0 ? value - 0x40 : value;
  }

  static function partOf(seed:Int, x:Int, y:Int, count:Int, small:Bool):Int
  {
    if (small)
    {
      x <<= 1;
      y <<= 1;
    }
    seed += (count - 1) * 1024;
    var n:Int = seed;
    n ^= n >>> 15;
    n = (n - (n << 17)) | 0;
    n = (n + (n << 7)) | 0;
    n = (n + (n << 4)) | 0;
    n ^= n >>> 5;
    n = (n + (n << 16)) | 0;
    n ^= n >>> 7;
    n ^= n >>> 3;
    n ^= n << 6;
    n ^= n >>> 17;

    var shift1:Int;
    var shift2:Int;
    if ((seed & 1) != 0)
    {
      shift1 = (seed & 2) != 0 ? 4 : 5;
      shift2 = count == 3 ? 6 : 5;
    }
    else
    {
      shift1 = count == 3 ? 6 : 5;
      shift2 = (seed & 2) != 0 ? 4 : 5;
    }
    inline function factor(from:Int, shift:Int):Int
    {
      var value:Int = (n >>> from) & 15;
      return (value * value) >> shift;
    }
    var a:Int = (factor(0, shift1) * x + factor(4, shift2) * y + (n >>> 14)) & 63;
    var b:Int = (factor(8, shift1) * x + factor(12, shift2) * y + (n >>> 10)) & 63;
    var c:Int = count < 3 ? 0 : (factor(16, shift1) * x + factor(20, shift2) * y + (n >>> 6)) & 63;
    var d:Int = count < 4 ? 0 : (factor(24, shift1) * x + factor(28, shift2) * y + (n >>> 2)) & 63;
    if (a >= b && a >= c && a >= d) return 0;
    if (b >= c && b >= d) return 1;
    return c >= d ? 2 : 3;
  }
}
