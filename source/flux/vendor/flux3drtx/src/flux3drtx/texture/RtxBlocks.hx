package flux3drtx.texture;

import haxe.io.Bytes;

/**
 * Los bloques comprimidos de una textura, como estaban en el archivo.
 */
typedef RtxBlocks =
{
  var format:RtxBlockFormat;
  var data:Bytes;
  var offset:Int;
  var length:Int;
}

/**
 * Las formas de comprimir una textura que entiende el motor. El número es el que usa OpenGL.
 */
enum abstract RtxBlockFormat(Int) from Int to Int
{
  var BC1 = 0x83F1;
  var BC2 = 0x83F2;
  var BC3 = 0x83F3;
  var BC4 = 0x8DBB;
  var BC4_SIGNED = 0x8DBC;
  var BC5 = 0x8DBD;
  var BC5_SIGNED = 0x8DBE;
  var BC6H = 0x8E8F;
  var BC6H_SIGNED = 0x8E8E;
  var BC7 = 0x8E8C;
  var ETC1 = 0x8D64;
  var ETC2_RGB = 0x9274;
  var ETC2_RGB_A1 = 0x9276;
  var ETC2_RGBA = 0x9278;
  var EAC_R11 = 0x9270;
  var EAC_R11_SIGNED = 0x9271;
  var EAC_RG11 = 0x9272;
  var EAC_RG11_SIGNED = 0x9273;
  var PVRTC_4BPP = 0x8C02;
  var PVRTC_2BPP = 0x8C03;
  var ASTC_4x4 = 0x93B0;
  var ASTC_5x4 = 0x93B1;
  var ASTC_5x5 = 0x93B2;
  var ASTC_6x5 = 0x93B3;
  var ASTC_6x6 = 0x93B4;
  var ASTC_8x5 = 0x93B5;
  var ASTC_8x6 = 0x93B6;
  var ASTC_8x8 = 0x93B7;
  var ASTC_10x5 = 0x93B8;
  var ASTC_10x6 = 0x93B9;
  var ASTC_10x8 = 0x93BA;
  var ASTC_10x10 = 0x93BB;
  var ASTC_12x10 = 0x93BC;
  var ASTC_12x12 = 0x93BD;

  static final ASTC_SIZES:Array<Int> = [4, 4, 5, 4, 5, 5, 6, 5, 6, 6, 8, 5, 8, 6, 8, 8, 10, 5, 10, 6, 10, 8, 10, 10, 12, 10, 12, 12];

  public var blockWidth(get, never):Int;
  public var blockHeight(get, never):Int;

  /**
   * Cuántos bytes ocupa un bloque.
   */
  public var blockBytes(get, never):Int;

  public var isAstc(get, never):Bool;
  public var isHdr(get, never):Bool;

  inline function get_isAstc():Bool
    return this >= 0x93B0 && this <= 0x93BD;

  inline function get_isHdr():Bool
    return this == 0x8E8F || this == 0x8E8E;

  function get_blockWidth():Int
    return isAstc ? ASTC_SIZES[(this - 0x93B0) * 2] : (this == 0x8C03 ? 8 : 4);

  function get_blockHeight():Int
    return isAstc ? ASTC_SIZES[(this - 0x93B0) * 2 + 1] : 4;

  function get_blockBytes():Int
  {
    return switch ((this : RtxBlockFormat))
    {
      case BC1 | BC4 | BC4_SIGNED | ETC1 | ETC2_RGB | ETC2_RGB_A1 | EAC_R11 | EAC_R11_SIGNED | PVRTC_4BPP | PVRTC_2BPP: 8;
      default: 16;
    };
  }

  /**
   * Cuántos bytes ocupa una imagen de este tamaño.
   */
  public function sizeOf(width:Int, height:Int):Int
  {
    var across:Int = Std.int((width + blockWidth - 1) / blockWidth);
    var down:Int = Std.int((height + blockHeight - 1) / blockHeight);
    if (this == 0x8C02 || this == 0x8C03)
    {
      // (PVRTC siempre tiene por lo menos 2x2 bloques)
      if (across < 2) across = 2;
      if (down < 2) down = 2;
    }
    return across * down * blockBytes;
  }

  public static function astc(blockWidth:Int, blockHeight:Int):Null<RtxBlockFormat>
  {
    for (i in 0...ASTC_SIZES.length >> 1)
    {
      if (ASTC_SIZES[i * 2] == blockWidth && ASTC_SIZES[i * 2 + 1] == blockHeight) return 0x93B0 + i;
    }
    return null;
  }

  public function toString():String
  {
    if (isAstc) return 'ASTC ${blockWidth}x$blockHeight';
    return switch ((this : RtxBlockFormat))
    {
      case BC1: 'BC1';
      case BC2: 'BC2';
      case BC3: 'BC3';
      case BC4 | BC4_SIGNED: 'BC4';
      case BC5 | BC5_SIGNED: 'BC5';
      case BC6H | BC6H_SIGNED: 'BC6H';
      case BC7: 'BC7';
      case ETC1: 'ETC1';
      case ETC2_RGB: 'ETC2';
      case ETC2_RGB_A1: 'ETC2 A1';
      case ETC2_RGBA: 'ETC2 RGBA';
      case EAC_R11 | EAC_R11_SIGNED: 'EAC R11';
      case EAC_RG11 | EAC_RG11_SIGNED: 'EAC RG11';
      case PVRTC_4BPP: 'PVRTC 4bpp';
      case PVRTC_2BPP: 'PVRTC 2bpp';
      default: '0x' + StringTools.hex(this);
    };
  }
}
