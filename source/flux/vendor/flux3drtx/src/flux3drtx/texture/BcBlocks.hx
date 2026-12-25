package flux3drtx.texture;

import haxe.io.Bytes;

/**
 * Los bloques de las tarjetas de PC: BC1 a BC5 (los DXT1, DXT3, DXT5 y ATI de siempre). Cada uno deja 4x4 píxeles RGBA en `out`.
 */
class BcBlocks
{
  static final R:Array<Int> = [0, 0, 0, 0];
  static final G:Array<Int> = [0, 0, 0, 0];
  static final B:Array<Int> = [0, 0, 0, 0];
  static final LEVELS:Array<Int> = [for (i in 0...8) 0];

  /**
   * @param punch Si el cuarto color puede ser transparente (en BC1; en BC2 y BC3 nunca).
   */
  public static function bc1(src:Bytes, at:Int, out:Bytes, punch:Bool):Void
  {
    var first:Int = src.getUInt16(at);
    var second:Int = src.getUInt16(at + 2);
    color565(first, 0);
    color565(second, 1);
    var clear:Bool = first <= second && punch;
    if (clear)
    {
      R[2] = (R[0] + R[1]) >> 1;
      G[2] = (G[0] + G[1]) >> 1;
      B[2] = (B[0] + B[1]) >> 1;
      R[3] = G[3] = B[3] = 0;
    }
    else
    {
      R[2] = Std.int((2 * R[0] + R[1]) / 3);
      G[2] = Std.int((2 * G[0] + G[1]) / 3);
      B[2] = Std.int((2 * B[0] + B[1]) / 3);
      R[3] = Std.int((R[0] + 2 * R[1]) / 3);
      G[3] = Std.int((G[0] + 2 * G[1]) / 3);
      B[3] = Std.int((B[0] + 2 * B[1]) / 3);
    }
    for (y in 0...4)
    {
      var row:Int = src.get(at + 4 + y);
      for (x in 0...4)
      {
        var which:Int = (row >> (x * 2)) & 3;
        var to:Int = (y * 4 + x) * 4;
        out.set(to, R[which]);
        out.set(to + 1, G[which]);
        out.set(to + 2, B[which]);
        out.set(to + 3, clear && which == 3 ? 0 : 255);
      }
    }
  }

  public static function bc2(src:Bytes, at:Int, out:Bytes):Void
  {
    bc1(src, at + 8, out, false);
    for (i in 0...16)
    {
      var pair:Int = src.get(at + (i >> 1));
      out.set(i * 4 + 3, ((i & 1) == 0 ? pair & 15 : pair >> 4) * 17);
    }
  }

  public static function bc3(src:Bytes, at:Int, out:Bytes):Void
  {
    bc1(src, at + 8, out, false);
    channel(src, at, out, 3, false);
  }

  /**
   * Un solo canal: queda en gris.
   */
  public static function bc4(src:Bytes, at:Int, out:Bytes, signed:Bool):Void
  {
    channel(src, at, out, 0, signed);
    for (i in 0...16)
    {
      var value:Int = out.get(i * 4);
      out.set(i * 4 + 1, value);
      out.set(i * 4 + 2, value);
      out.set(i * 4 + 3, 255);
    }
  }

  /**
   * Dos canales. Se usa para los mapas de relieve (`normal map`), así que el azul se calcula: es el largo que falta.
   */
  public static function bc5(src:Bytes, at:Int, out:Bytes, signed:Bool):Void
  {
    channel(src, at, out, 0, signed);
    channel(src, at + 8, out, 1, signed);
    normalBlue(out, 16);
  }

  public static function normalBlue(out:Bytes, count:Int):Void
  {
    for (i in 0...count)
    {
      var x:Float = out.get(i * 4) / 127.5 - 1;
      var y:Float = out.get(i * 4 + 1) / 127.5 - 1;
      var rest:Float = 1 - x * x - y * y;
      out.set(i * 4 + 2, Std.int((Math.sqrt(rest > 0 ? rest : 0) + 1) * 127.5 + 0.5));
      out.set(i * 4 + 3, 255);
    }
  }

  /**
   * El canal de BC3, BC4 y BC5: dos valores y ocho escalones entre ellos.
   */
  static function channel(src:Bytes, at:Int, out:Bytes, to:Int, signed:Bool):Void
  {
    var first:Int = src.get(at);
    var second:Int = src.get(at + 1);
    if (signed)
    {
      // de -127 a 127 (el -128 es lo mismo que -127) a 0 a 255
      first = first > 127 ? (first == 128 ? -127 : first - 256) : first;
      second = second > 127 ? (second == 128 ? -127 : second - 256) : second;
    }
    LEVELS[0] = first;
    LEVELS[1] = second;
    if (first > second)
    {
      for (i in 1...7) LEVELS[i + 1] = Std.int(((7 - i) * first + i * second) / 7);
    }
    else
    {
      for (i in 1...5) LEVELS[i + 1] = Std.int(((5 - i) * first + i * second) / 5);
      LEVELS[6] = signed ? -127 : 0;
      LEVELS[7] = signed ? 127 : 255;
    }
    if (signed)
    {
      for (i in 0...8) LEVELS[i] = Std.int((LEVELS[i] + 127) * 255 / 254 + 0.5);
    }

    // 48 bits: tres por píxel
    for (half in 0...2)
    {
      var bits:Int = src.get(at + 2 + half * 3) | (src.get(at + 3 + half * 3) << 8) | (src.get(at + 4 + half * 3) << 16);
      for (i in 0...8) out.set((half * 8 + i) * 4 + to, LEVELS[(bits >> (i * 3)) & 7]);
    }
  }

  static inline function color565(value:Int, to:Int):Void
  {
    var red:Int = (value >> 11) & 31;
    var green:Int = (value >> 5) & 63;
    var blue:Int = value & 31;
    R[to] = (red << 3) | (red >> 2);
    G[to] = (green << 2) | (green >> 4);
    B[to] = (blue << 3) | (blue >> 2);
  }
}
