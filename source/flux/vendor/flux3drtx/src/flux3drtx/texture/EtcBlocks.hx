package flux3drtx.texture;

import haxe.io.Bytes;

/**
 * Los bloques de los celulares con Android: ETC1, ETC2 y EAC. Cada uno deja 4x4 píxeles RGBA en `out`.
 */
class EtcBlocks
{
  static final SMALL:Array<Int> = [2, 5, 9, 13, 18, 24, 33, 47];
  static final LARGE:Array<Int> = [8, 17, 29, 42, 60, 80, 106, 183];
  static final DISTANCE:Array<Int> = [3, 6, 11, 16, 23, 32, 41, 64];
  static final EAC:Array<Array<Int>> = [
    [-3, -6, -9, -15, 2, 5, 8, 14], [-3, -7, -10, -13, 2, 6, 9, 12], [-2, -5, -8, -13, 1, 4, 7, 12], [-2, -4, -6, -13, 1, 3, 5, 12],
    [-3, -6, -8, -12, 2, 5, 7, 11], [-3, -7, -9, -11, 2, 6, 8, 10], [-4, -7, -8, -11, 3, 6, 7, 10], [-3, -5, -8, -11, 2, 4, 7, 10],
    [-2, -6, -8, -10, 1, 5, 7, 9], [-2, -5, -8, -10, 1, 4, 7, 9], [-2, -4, -8, -10, 1, 3, 7, 9], [-2, -5, -7, -10, 1, 4, 6, 9],
    [-3, -4, -7, -10, 2, 3, 6, 9], [-1, -2, -3, -10, 0, 1, 2, 9], [-4, -6, -8, -9, 3, 5, 7, 8], [-3, -5, -7, -9, 2, 4, 6, 8]
  ];

  static final PAINT:Array<Int> = [for (i in 0...16) 0];

  static inline function clamp(value:Int):Int
    return value < 0 ? 0 : (value > 255 ? 255 : value);

  /**
   * @param etc2 Si puede usar las formas nuevas de ETC2 (T, H y plana). ETC1 no las tiene.
   * @param punch El formato RGB con transparencia de un solo bit.
   */
  public static function rgb(src:Bytes, at:Int, out:Bytes, etc2:Bool, punch:Bool):Void
  {
    var b0:Int = src.get(at);
    var b1:Int = src.get(at + 1);
    var b2:Int = src.get(at + 2);
    var b3:Int = src.get(at + 3);
    var differential:Bool = (b3 & 2) != 0;
    var opaque:Bool = !punch || differential;
    var r1:Int, g1:Int, b1c:Int, r2:Int, g2:Int, b2c:Int;

    if (!differential && !punch)
    {
      r1 = (b0 >> 4) * 17;
      r2 = (b0 & 15) * 17;
      g1 = (b1 >> 4) * 17;
      g2 = (b1 & 15) * 17;
      b1c = (b2 >> 4) * 17;
      b2c = (b2 & 15) * 17;
    }
    else
    {
      var red:Int = b0 >> 3;
      var green:Int = b1 >> 3;
      var blue:Int = b2 >> 3;
      var red2:Int = red + difference(b0);
      var green2:Int = green + difference(b1);
      var blue2:Int = blue + difference(b2);
      if (etc2)
      {
        // Un color que se pasa quiere decir que el bloque es de otra forma.
        if (red2 < 0 || red2 > 31) return modeT(src, at, out, opaque);
        if (green2 < 0 || green2 > 31) return modeH(src, at, out, opaque);
        if (blue2 < 0 || blue2 > 31) return planar(src, at, out);
      }
      r1 = (red << 3) | (red >> 2);
      g1 = (green << 3) | (green >> 2);
      b1c = (blue << 3) | (blue >> 2);
      red2 &= 31;
      green2 &= 31;
      blue2 &= 31;
      r2 = (red2 << 3) | (red2 >> 2);
      g2 = (green2 << 3) | (green2 >> 2);
      b2c = (blue2 << 3) | (blue2 >> 2);
    }

    var table1:Int = b3 >> 5;
    var table2:Int = (b3 >> 2) & 7;
    var flipped:Bool = (b3 & 1) != 0;
    var high:Int = (src.get(at + 4) << 8) | src.get(at + 5);
    var low:Int = (src.get(at + 6) << 8) | src.get(at + 7);
    for (i in 0...16)
    {
      var x:Int = i >> 2;
      var y:Int = i & 3;
      var second:Bool = (flipped ? y : x) >= 2;
      var table:Int = second ? table2 : table1;
      var index:Int = (((high >> i) & 1) << 1) | ((low >> i) & 1);
      var to:Int = (y * 4 + x) * 4;
      if (!opaque && index == 2)
      {
        put(out, to, 0, 0, 0, 0);
        continue;
      }
      var change:Int = (index & 1) == 1 ? LARGE[table] : (opaque ? SMALL[table] : 0);
      if (index >= 2) change = -change;
      if (second) put(out, to, r2 + change, g2 + change, b2c + change, 255);
      else put(out, to, r1 + change, g1 + change, b1c + change, 255);
    }
  }

  static inline function difference(value:Int):Int
    return (value & 4) != 0 ? (value & 7) - 8 : value & 7;

  static inline function put(out:Bytes, to:Int, red:Int, green:Int, blue:Int, alpha:Int):Void
  {
    out.set(to, clamp(red));
    out.set(to + 1, clamp(green));
    out.set(to + 2, clamp(blue));
    out.set(to + 3, alpha);
  }

  static function paint(to:Int, red:Int, green:Int, blue:Int, change:Int):Void
  {
    PAINT[to * 4] = red * 17 + change;
    PAINT[to * 4 + 1] = green * 17 + change;
    PAINT[to * 4 + 2] = blue * 17 + change;
  }

  static function modeT(src:Bytes, at:Int, out:Bytes, opaque:Bool):Void
  {
    var b0:Int = src.get(at);
    var b1:Int = src.get(at + 1);
    var b2:Int = src.get(at + 2);
    var b3:Int = src.get(at + 3);
    var distance:Int = DISTANCE[((b3 >> 1) & 6) | (b3 & 1)];
    paint(0, ((b0 >> 1) & 12) | (b0 & 3), b1 >> 4, b1 & 15, 0);
    paint(1, b2 >> 4, b2 & 15, b3 >> 4, distance);
    paint(2, b2 >> 4, b2 & 15, b3 >> 4, 0);
    paint(3, b2 >> 4, b2 & 15, b3 >> 4, -distance);
    painted(src, at, out, opaque);
  }

  static function modeH(src:Bytes, at:Int, out:Bytes, opaque:Bool):Void
  {
    var b0:Int = src.get(at);
    var b1:Int = src.get(at + 1);
    var b2:Int = src.get(at + 2);
    var b3:Int = src.get(at + 3);
    var red1:Int = (b0 >> 3) & 15;
    var green1:Int = ((b0 & 7) << 1) | ((b1 >> 4) & 1);
    var blue1:Int = (b1 & 8) | ((b1 & 3) << 1) | (b2 >> 7);
    var red2:Int = (b2 >> 3) & 15;
    var green2:Int = ((b2 & 7) << 1) | (b3 >> 7);
    var blue2:Int = (b3 >> 3) & 15;
    var which:Int = (b3 & 4) | ((b3 & 1) << 1);
    if (((red1 << 8) | (green1 << 4) | blue1) >= ((red2 << 8) | (green2 << 4) | blue2)) which |= 1;
    var distance:Int = DISTANCE[which];
    paint(0, red1, green1, blue1, distance);
    paint(1, red1, green1, blue1, -distance);
    paint(2, red2, green2, blue2, distance);
    paint(3, red2, green2, blue2, -distance);
    painted(src, at, out, opaque);
  }

  static function painted(src:Bytes, at:Int, out:Bytes, opaque:Bool):Void
  {
    var high:Int = (src.get(at + 4) << 8) | src.get(at + 5);
    var low:Int = (src.get(at + 6) << 8) | src.get(at + 7);
    for (i in 0...16)
    {
      var index:Int = (((high >> i) & 1) << 1) | ((low >> i) & 1);
      var to:Int = ((i & 3) * 4 + (i >> 2)) * 4;
      if (!opaque && index == 2) put(out, to, 0, 0, 0, 0);
      else put(out, to, PAINT[index * 4], PAINT[index * 4 + 1], PAINT[index * 4 + 2], 255);
    }
  }

  static function planar(src:Bytes, at:Int, out:Bytes):Void
  {
    var b0:Int = src.get(at);
    var b1:Int = src.get(at + 1);
    var b2:Int = src.get(at + 2);
    var b3:Int = src.get(at + 3);
    var b4:Int = src.get(at + 4);
    var b5:Int = src.get(at + 5);
    var b6:Int = src.get(at + 6);
    var b7:Int = src.get(at + 7);
    var ro:Int = six((b0 >> 1) & 63);
    var go:Int = seven(((b0 & 1) << 6) | ((b1 >> 1) & 63));
    var bo:Int = six(((b1 & 1) << 5) | (b2 & 0x18) | ((b2 & 3) << 1) | (b3 >> 7));
    var rh:Int = six(((b3 >> 1) & 0x3E) | (b3 & 1));
    var gh:Int = seven((b4 >> 1) & 127);
    var bh:Int = six(((b4 & 1) << 5) | (b5 >> 3));
    var rv:Int = six(((b5 & 7) << 3) | (b6 >> 5));
    var gv:Int = seven(((b6 & 31) << 2) | (b7 >> 6));
    var bv:Int = six(b7 & 63);
    for (y in 0...4)
    {
      for (x in 0...4)
      {
        put(out, (y * 4 + x) * 4, (x * (rh - ro) + y * (rv - ro) + 4 * ro + 2) >> 2, (x * (gh - go) + y * (gv - go) + 4 * go + 2) >> 2,
          (x * (bh - bo) + y * (bv - bo) + 4 * bo + 2) >> 2, 255);
      }
    }
  }

  static inline function six(value:Int):Int
    return (value << 2) | (value >> 4);

  static inline function seven(value:Int):Int
    return (value << 1) | (value >> 6);

  /**
   * La transparencia de ETC2 RGBA.
   */
  public static function alpha(src:Bytes, at:Int, out:Bytes):Void
  {
    var base:Int = src.get(at);
    var times:Int = src.get(at + 1) >> 4;
    var table:Array<Int> = EAC[src.get(at + 1) & 15];
    for (i in 0...16) out.set(((i & 3) * 4 + (i >> 2)) * 4 + 3, clamp(base + table[eacIndex(src, at, i)] * times));
  }

  /**
   * EAC de 11 bits: un canal (`to`: 0 rojo, 1 verde), que acá queda en 8 bits.
   */
  public static function eleven(src:Bytes, at:Int, out:Bytes, to:Int, signed:Bool):Void
  {
    var base:Int = src.get(at);
    var times:Int = src.get(at + 1) >> 4;
    var table:Array<Int> = EAC[src.get(at + 1) & 15];
    if (signed && base > 127) base = base == 128 ? -127 : base - 256;
    for (i in 0...16)
    {
      var change:Int = table[eacIndex(src, at, i)] * (times == 0 ? 1 : times * 8);
      var value:Int;
      if (signed)
      {
        value = base * 8 + change;
        if (value < -1023) value = -1023;
        if (value > 1023) value = 1023;
        value = Std.int((value + 1023) * 255 / 2046 + 0.5);
      }
      else
      {
        value = base * 8 + 4 + change;
        if (value < 0) value = 0;
        if (value > 2047) value = 2047;
        value = Std.int(value * 255 / 2047 + 0.5);
      }
      out.set(((i & 3) * 4 + (i >> 2)) * 4 + to, value);
    }
  }

  static inline function eacIndex(src:Bytes, at:Int, pixel:Int):Int
  {
    // 48 bits, tres por píxel, con el primero arriba de todo
    var bit:Int = 16 + pixel * 3;
    var place:Int = at + (bit >> 3);
    var pair:Int = (src.get(place) << 8) | ((bit >> 3) < 7 ? src.get(place + 1) : 0);
    return (pair >> (13 - (bit & 7))) & 7;
  }
}
