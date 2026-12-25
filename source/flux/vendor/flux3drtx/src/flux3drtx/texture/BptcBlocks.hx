package flux3drtx.texture;

import haxe.io.Bytes;

/**
 * BC7 y BC6H (en OpenGL se llaman BPTC): los de más calidad de las tarjetas de PC. BC6H es para imágenes HDR.
 */
class BptcBlocks
{
  // Qué zona le toca a cada píxel (dos bits por píxel, el primero abajo), con dos y con tres zonas
  static final ZONES2:Array<Int> = [
    0x50505050, 0x40404040, 0x54545454, 0x54505040, 0x50404000, 0x55545450, 0x55545040, 0x54504000, 0x50400000, 0x55555450, 0x55544000, 0x54400000,
    0x55555440, 0x55550000, 0x55555500, 0x55000000, 0x55150100, 0x00004054, 0x15010000, 0x00405054, 0x00004050, 0x15050100, 0x05010000, 0x40505054,
    0x00404050, 0x05010100, 0x14141414, 0x05141450, 0x01155440, 0x00555500, 0x15014054, 0x05414150, 0x44444444, 0x55005500, 0x11441144, 0x05055050,
    0x05500550, 0x11114444, 0x41144114, 0x44111144, 0x15055054, 0x01055040, 0x05041050, 0x05455150, 0x14414114, 0x50050550, 0x41411414, 0x00141400,
    0x00041504, 0x00105410, 0x10541000, 0x04150400, 0x50410514, 0x41051450, 0x05415014, 0x14054150, 0x41050514, 0x41505014, 0x40011554, 0x54150140,
    0x50505500, 0x00555050, 0x15151010, 0x54540404
  ];
  static final ZONES3:Array<Int> = [
    0xAA685050, 0x6A5A5040, 0x5A5A4200, 0x5450A0A8, 0xA5A50000, 0xA0A05050, 0x5555A0A0, 0x5A5A5050, 0xAA550000, 0xAA555500, 0xAAAA5500, 0x90909090,
    0x94949494, 0xA4A4A4A4, 0xA9A59450, 0x2A0A4250, 0xA5945040, 0x0A425054, 0xA5A5A500, 0x55A0A0A0, 0xA8A85454, 0x6A6A4040, 0xA4A45000, 0x1A1A0500,
    0x0050A4A4, 0xAAA59090, 0x14696914, 0x69691400, 0xA08585A0, 0xAA821414, 0x50A4A450, 0x6A5A0200, 0xA9A58000, 0x5090A0A8, 0xA8A09050, 0x24242424,
    0x00AA5500, 0x24924924, 0x24499224, 0x50A50A50, 0x500AA550, 0xAAAA4444, 0x66660000, 0xA5A0A5A0, 0x50A050A0, 0x69286928, 0x44AAAA44, 0x66666600,
    0xAA444444, 0x54A854A8, 0x95809580, 0x96969600, 0xA85454A8, 0x80959580, 0xAA141414, 0x96960000, 0xAAAA1414, 0xA05050A0, 0xA0A5A5A0, 0x96000000,
    0x40804080, 0xA9A8A9A8, 0xAAAAAA44, 0x2A4A5254
  ];

  // El píxel de cada zona que tiene un bit menos
  static final ANCHOR2:Array<Int> = [
    15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 2, 8, 2, 2, 8, 8, 15, 2, 8, 2, 2, 8, 8, 2, 2,
    15, 15, 6, 8, 2, 8, 15, 15, 2, 8, 2, 2, 2, 15, 15, 6, 6, 2, 6, 8, 15, 15, 2, 2, 15, 15, 15, 15, 15, 2, 2, 15
  ];
  static final ANCHOR3A:Array<Int> = [
    3, 3, 15, 15, 8, 3, 15, 15, 8, 8, 6, 6, 6, 5, 3, 3, 3, 3, 8, 15, 3, 3, 6, 10, 5, 8, 8, 6, 8, 5, 15, 15,
    8, 15, 3, 5, 6, 10, 8, 15, 15, 3, 15, 5, 15, 15, 15, 15, 3, 15, 5, 5, 5, 8, 5, 10, 5, 10, 8, 13, 15, 12, 3, 3
  ];
  static final ANCHOR3B:Array<Int> = [
    15, 8, 8, 3, 15, 15, 3, 8, 15, 15, 15, 15, 15, 15, 15, 8, 15, 8, 15, 3, 15, 8, 15, 8, 3, 15, 6, 10, 15, 15, 10, 8,
    15, 3, 15, 10, 10, 8, 9, 10, 6, 15, 8, 15, 3, 6, 6, 8, 15, 3, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 3, 15, 15, 8
  ];

  static final WEIGHTS2:Array<Int> = [0, 21, 43, 64];
  static final WEIGHTS3:Array<Int> = [0, 9, 18, 27, 37, 46, 55, 64];
  static final WEIGHTS4:Array<Int> = [0, 4, 9, 13, 17, 21, 26, 30, 34, 38, 43, 47, 51, 55, 60, 64];

  static inline function weights(bits:Int):Array<Int>
    return bits == 2 ? WEIGHTS2 : (bits == 3 ? WEIGHTS3 : WEIGHTS4);

  // Las ocho formas de BC7: zonas, bits de la división, de la rotación y del cambio de índices, bits de color y de transparencia,
  // bit P por punta, bit P por zona, y bits de los índices
  static final MODES:Array<Array<Int>> = [
    [3, 4, 0, 0, 4, 0, 1, 0, 3, 0], [2, 6, 0, 0, 6, 0, 0, 1, 3, 0], [3, 6, 0, 0, 5, 0, 0, 0, 2, 0], [2, 6, 0, 0, 7, 0, 1, 0, 2, 0],
    [1, 0, 2, 1, 5, 6, 0, 0, 2, 3], [1, 0, 2, 0, 7, 8, 0, 0, 2, 2], [1, 0, 0, 0, 7, 7, 1, 0, 4, 0], [2, 6, 0, 0, 5, 5, 1, 0, 2, 0]
  ];

  static final ENDS:Array<Int> = [for (i in 0...6 * 4) 0];
  static final INDEX:Array<Int> = [for (i in 0...16) 0];
  static final INDEX_A:Array<Int> = [for (i in 0...16) 0];

  static var source:Bytes;
  static var start:Int;
  static var position:Int;

  static function bits(count:Int):Int
  {
    var value:Int = 0;
    for (i in 0...count)
    {
      value |= ((source.get(start + (position >> 3)) >> (position & 7)) & 1) << i;
      position++;
    }
    return value;
  }

  static function zoneOf(zones:Int, division:Int, pixel:Int):Int
  {
    if (zones == 1) return 0;
    return ((zones == 2 ? ZONES2[division] : ZONES3[division]) >>> (pixel * 2)) & 3;
  }

  static function isAnchor(zones:Int, division:Int, pixel:Int):Bool
  {
    if (pixel == 0) return true;
    if (zones == 2) return pixel == ANCHOR2[division];
    return zones == 3 && (pixel == ANCHOR3A[division] || pixel == ANCHOR3B[division]);
  }

  public static function bc7(src:Bytes, at:Int, out:Bytes):Void
  {
    source = src;
    start = at;
    position = 0;
    var mode:Int = 0;
    while (mode < 8 && bits(1) == 0) mode++;
    if (mode == 8)
    {
      for (i in 0...64) out.set(i, 0); // (un bloque que no vale)
      return;
    }
    var info:Array<Int> = MODES[mode];
    var zones:Int = info[0];
    var division:Int = bits(info[1]);
    var rotation:Int = bits(info[2]);
    var swapped:Bool = bits(info[3]) == 1;
    var colorBits:Int = info[4];
    var alphaBits:Int = info[5];
    var ends:Int = zones * 2;

    for (c in 0...3)
    {
      for (e in 0...ends) ENDS[e * 4 + c] = bits(colorBits);
    }
    for (e in 0...ends) ENDS[e * 4 + 3] = alphaBits > 0 ? bits(alphaBits) : 255;

    if (info[6] == 1 || info[7] == 1)
    {
      var last:Int = 0;
      for (e in 0...ends)
      {
        if (info[6] == 1 || (e & 1) == 0) last = bits(1);
        for (c in 0...3) ENDS[e * 4 + c] = (ENDS[e * 4 + c] << 1) | last;
        if (alphaBits > 0) ENDS[e * 4 + 3] = (ENDS[e * 4 + 3] << 1) | last;
      }
      colorBits++;
      if (alphaBits > 0) alphaBits++;
    }
    for (e in 0...ends)
    {
      for (c in 0...3)
      {
        var value:Int = ENDS[e * 4 + c] << (8 - colorBits);
        ENDS[e * 4 + c] = value | (value >> colorBits);
      }
      if (alphaBits > 0)
      {
        var value:Int = ENDS[e * 4 + 3] << (8 - alphaBits);
        ENDS[e * 4 + 3] = value | (value >> alphaBits);
      }
    }

    var indexBits:Int = info[8];
    var otherBits:Int = info[9];
    for (i in 0...16) INDEX[i] = bits(isAnchor(zones, division, i) ? indexBits - 1 : indexBits);
    if (otherBits > 0)
    {
      for (i in 0...16) INDEX_A[i] = bits(i == 0 ? otherBits - 1 : otherBits);
    }

    for (i in 0...16)
    {
      var from:Int = zoneOf(zones, division, i) * 8;
      var color:Int = weights(indexBits)[INDEX[i]];
      var alpha:Int = color;
      if (otherBits > 0)
      {
        alpha = weights(otherBits)[INDEX_A[i]];
        if (swapped)
        {
          var keep:Int = color;
          color = alpha;
          alpha = keep;
        }
      }
      for (c in 0...4)
      {
        var weight:Int = c == 3 ? alpha : color;
        var to:Int = c;
        // La rotación cambia de lugar la transparencia con uno de los colores.
        if (rotation > 0)
        {
          if (c == 3) to = rotation - 1;
          else if (c == rotation - 1) to = 3;
        }
        out.set(i * 4 + to, ((64 - weight) * ENDS[from + c] + weight * ENDS[from + 4 + c] + 32) >> 6);
      }
    }
  }

  // Las catorce formas de BC6H, como en la documentación de Microsoft: qué bits de qué valor vienen en cada lugar.
  // (r0 es la primera punta de la primera zona, r1 la segunda, r2 y r3 las de la segunda zona. `r0:15-10` es al revés.)
  // Adelante: el número de la forma, si las otras puntas son diferencias, zonas, bits de la primera, y bits de las demás.
  static final FLOAT_MODES:Array<String> = [
    '0 1 2 10 5 5 5|g2:4 b2:4 b3:4 r0:0-9 g0:0-9 b0:0-9 r1:0-4 g3:4 g2:0-3 g1:0-4 b3:0 g3:0-3 b1:0-4 b3:1 b2:0-3 r2:0-4 b3:2 r3:0-4 b3:3',
    '1 1 2 7 6 6 6|g2:5 g3:4 g3:5 r0:0-6 b3:0 b3:1 b2:4 g0:0-6 b2:5 b3:2 g2:4 b0:0-6 b3:3 b3:5 b3:4 r1:0-5 g2:0-3 g1:0-5 g3:0-3 b1:0-5 b2:0-3 r2:0-5 r3:0-5',
    '2 1 2 11 5 4 4|r0:0-9 g0:0-9 b0:0-9 r1:0-4 r0:10 g2:0-3 g1:0-3 g0:10 b3:0 g3:0-3 b1:0-3 b0:10 b3:1 b2:0-3 r2:0-4 b3:2 r3:0-4 b3:3',
    '6 1 2 11 4 5 4|r0:0-9 g0:0-9 b0:0-9 r1:0-3 r0:10 g3:4 g2:0-3 g1:0-4 g0:10 g3:0-3 b1:0-3 b0:10 b3:1 b2:0-3 r2:0-3 b3:0 b3:2 r3:0-3 g2:4 b3:3',
    '10 1 2 11 4 4 5|r0:0-9 g0:0-9 b0:0-9 r1:0-3 r0:10 b2:4 g2:0-3 g1:0-3 g0:10 b3:0 g3:0-3 b1:0-4 b0:10 b2:0-3 r2:0-3 b3:1 b3:2 r3:0-3 b3:4 b3:3',
    '14 1 2 9 5 5 5|r0:0-8 b2:4 g0:0-8 g2:4 b0:0-8 b3:4 r1:0-4 g3:4 g2:0-3 g1:0-4 b3:0 g3:0-3 b1:0-4 b3:1 b2:0-3 r2:0-4 b3:2 r3:0-4 b3:3',
    '18 1 2 8 6 5 5|r0:0-7 g3:4 b2:4 g0:0-7 b3:2 g2:4 b0:0-7 b3:3 b3:4 r1:0-5 g2:0-3 g1:0-4 b3:0 g3:0-3 b1:0-4 b3:1 b2:0-3 r2:0-5 r3:0-5',
    '22 1 2 8 5 6 5|r0:0-7 b3:0 b2:4 g0:0-7 g2:5 g2:4 b0:0-7 g3:5 b3:4 r1:0-4 g3:4 g2:0-3 g1:0-5 g3:0-3 b1:0-4 b3:1 b2:0-3 r2:0-4 b3:2 r3:0-4 b3:3',
    '26 1 2 8 5 5 6|r0:0-7 b3:1 b2:4 g0:0-7 b2:5 g2:4 b0:0-7 b3:5 b3:4 r1:0-4 g3:4 g2:0-3 g1:0-4 b3:0 g3:0-3 b1:0-5 b2:0-3 r2:0-4 b3:2 r3:0-4 b3:3',
    '30 0 2 6 6 6 6|r0:0-5 g3:4 b3:0 b3:1 b2:4 g0:0-5 g2:5 b2:5 b3:2 g2:4 b0:0-5 g3:5 b3:3 b3:5 b3:4 r1:0-5 g2:0-3 g1:0-5 g3:0-3 b1:0-5 b2:0-3 r2:0-5 r3:0-5',
    '3 0 1 10 10 10 10|r0:0-9 g0:0-9 b0:0-9 r1:0-9 g1:0-9 b1:0-9',
    '7 1 1 11 9 9 9|r0:0-9 g0:0-9 b0:0-9 r1:0-8 r0:10 g1:0-8 g0:10 b1:0-8 b0:10',
    '11 1 1 12 8 8 8|r0:0-9 g0:0-9 b0:0-9 r1:0-7 r0:11-10 g1:0-7 g0:11-10 b1:0-7 b0:11-10',
    '15 1 1 16 4 4 4|r0:0-9 g0:0-9 b0:0-9 r1:0-3 r0:15-10 g1:0-3 g0:15-10 b1:0-3 b0:15-10'
  ];

  // Lo mismo, listo para usar: para cada forma, sus datos y una lista de (lugar en ENDS, bit)
  static var floatModes:Null<Array<Null<Array<Int>>>> = null;

  static function readFloatModes():Void
  {
    floatModes = [for (i in 0...32) null];
    for (line in FLOAT_MODES)
    {
      var parts:Array<String> = line.split('|');
      var head:Array<Int> = [for (word in parts[0].split(' ')) Std.parseInt(word)];
      var mode:Array<Int> = head.slice(1);
      for (word in parts[1].split(' '))
      {
        var place:Int = 'rgb'.indexOf(word.charAt(0)) + 4 * Std.parseInt(word.charAt(1));
        var range:Array<String> = word.substr(3).split('-');
        var from:Int = Std.parseInt(range[0]);
        var to:Int = range.length > 1 ? Std.parseInt(range[1]) : from;
        while (true)
        {
          mode.push(place);
          mode.push(from);
          if (from == to) break;
          from += to > from ? 1 : -1;
        }
      }
      floatModes[head[0]] = mode;
    }
  }

  static inline function extend(value:Int, count:Int):Int
    return (value << (32 - count)) >> (32 - count);

  /**
   * Deja 4x4 píxeles RGBA con decimales (32 bits por color).
   */
  public static function bc6h(src:Bytes, at:Int, out:Bytes, signed:Bool):Void
  {
    if (floatModes == null) readFloatModes();
    source = src;
    start = at;
    position = 0;
    var number:Int = bits(2);
    if (number > 1) number |= bits(3) << 2;
    var mode:Null<Array<Int>> = floatModes[number];
    if (mode == null)
    {
      for (i in 0...16)
      {
        for (c in 0...4) out.setFloat(i * 16 + c * 4, c == 3 ? 1 : 0);
      }
      return;
    }
    var transformed:Bool = mode[0] == 1;
    var zones:Int = mode[1];
    var precision:Int = mode[2];
    for (i in 0...16) ENDS[i] = 0;
    var next:Int = 6;
    while (next < mode.length)
    {
      ENDS[mode[next]] |= bits(1) << mode[next + 1];
      next += 2;
    }
    var division:Int = zones == 2 ? bits(5) : 0;
    var indexBits:Int = zones == 2 ? 3 : 4;
    for (i in 0...16) INDEX[i] = bits(isAnchor(zones, division, i) ? indexBits - 1 : indexBits);

    for (c in 0...3)
    {
      if (signed) ENDS[c] = extend(ENDS[c], precision);
      for (e in 1...zones * 2)
      {
        if (signed || transformed) ENDS[e * 4 + c] = extend(ENDS[e * 4 + c], mode[3 + c]);
        if (transformed)
        {
          var value:Int = (ENDS[c] + ENDS[e * 4 + c]) & ((1 << precision) - 1);
          ENDS[e * 4 + c] = signed ? extend(value, precision) : value;
        }
      }
      for (e in 0...zones * 2) ENDS[e * 4 + c] = signed ? unquantizeSigned(ENDS[e * 4 + c], precision) : unquantize(ENDS[e * 4 + c], precision);
    }

    for (i in 0...16)
    {
      var from:Int = zoneOf(zones, division, i) * 8;
      var weight:Int = weights(indexBits)[INDEX[i]];
      for (c in 0...3)
      {
        var value:Int = ((64 - weight) * ENDS[from + c] + weight * ENDS[from + 4 + c] + 32) >> 6;
        if (signed) value = value < 0 ? (((-value) * 31) >> 5) | 0x8000 : (value * 31) >> 5;
        else value = (value * 31) >> 6;
        out.setFloat(i * 16 + c * 4, halfToFloat(value));
      }
      out.setFloat(i * 16 + 12, 1);
    }
  }

  static function unquantize(value:Int, precision:Int):Int
  {
    if (precision >= 15 || value == 0) return value;
    if (value == (1 << precision) - 1) return 0xFFFF;
    return ((value << 15) + 0x4000) >> (precision - 1);
  }

  static function unquantizeSigned(value:Int, precision:Int):Int
  {
    if (precision >= 16 || value == 0) return value;
    var negative:Bool = value < 0;
    if (negative) value = -value;
    value = value >= (1 << (precision - 1)) - 1 ? 0x7FFF : ((value << 15) + 0x4000) >> (precision - 1);
    return negative ? -value : value;
  }

  /**
   * Un número con decimales de 16 bits.
   */
  public static function halfToFloat(half:Int):Float
  {
    var exponent:Int = (half >> 10) & 31;
    var rest:Int = half & 1023;
    var value:Float;
    if (exponent == 0) value = rest * 5.9604644775390625e-8;
    else if (exponent == 31) value = rest == 0 ? 65504 : 0; // (infinito: el número más grande que hay)
    else
    {
      value = 1 + rest / 1024;
      while (exponent > 15)
      {
        value *= 2;
        exponent--;
      }
      while (exponent < 15)
      {
        value *= 0.5;
        exponent++;
      }
    }
    return (half & 0x8000) != 0 ? -value : value;
  }
}
