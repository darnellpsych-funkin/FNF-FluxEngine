package flux3drtx.texture;

import flux3drtx.texture.RtxBlocks.RtxBlockFormat;
import haxe.io.Bytes;

/**
 * Los archivos que guardan texturas para la placa de video: `.dds`, `.ktx`, `.ktx2`, `.pvr`, `.pkm`, `.astc` y `.vtf`.
 */
class ContainerFiles
{
  //
  // DDS (DirectX)
  //

  public static function dds(data:Bytes):Null<RtxImage>
  {
    if (data.length < 128 || data.getInt32(0) != 0x20534444) return null;
    var height:Int = data.getInt32(12);
    var width:Int = data.getInt32(16);
    var levels:Int = (data.getInt32(8) & 0x20000) != 0 ? data.getInt32(28) : 1;
    var flags:Int = data.getInt32(80);
    var code:String = data.getString(84, 4);
    var at:Int = 128;
    var faces:Int = (data.getInt32(112) & 0x200) != 0 ? 6 : 1;
    var format:Null<RtxBlockFormat> = null;
    var pixel:Null<PixelLayout> = null;

    if ((flags & 4) != 0)
    {
      switch (code)
      {
        case 'DXT1': format = BC1;
        case 'DXT2' | 'DXT3': format = BC2;
        case 'DXT4' | 'DXT5' | 'RXGB': format = BC3;
        case 'ATI1' | 'BC4U': format = BC4;
        case 'BC4S': format = BC4_SIGNED;
        case 'ATI2' | 'BC5U': format = BC5;
        case 'BC5S': format = BC5_SIGNED;
        case 'ETC1' | 'ETC ': format = ETC1;
        case 'ETC2': format = ETC2_RGB;
        case 'DX10':
          if (data.length < 148) return null;
          var dxgi:Int = data.getInt32(128);
          if ((data.getInt32(136) & 4) != 0) faces = 6;
          at = 148;
          switch (dxgi)
          {
            case 70 | 71 | 72: format = BC1;
            case 73 | 74 | 75: format = BC2;
            case 76 | 77 | 78: format = BC3;
            case 79 | 80: format = BC4;
            case 81: format = BC4_SIGNED;
            case 82 | 83: format = BC5;
            case 84: format = BC5_SIGNED;
            case 94 | 95: format = BC6H;
            case 96: format = BC6H_SIGNED;
            case 97 | 98 | 99: format = BC7;
            case 27 | 28 | 29: pixel = PixelLayout.masks(32, 0xFF, 0xFF00, 0xFF0000, 0xFF000000);
            case 87 | 90 | 91: pixel = PixelLayout.masks(32, 0xFF0000, 0xFF00, 0xFF, 0xFF000000);
            case 88 | 92 | 93: pixel = PixelLayout.masks(32, 0xFF0000, 0xFF00, 0xFF, 0);
            case 85: pixel = PixelLayout.masks(16, 0xF800, 0x7E0, 0x1F, 0);
            case 86: pixel = PixelLayout.masks(16, 0x7C00, 0x3E0, 0x1F, 0x8000);
            case 115: pixel = PixelLayout.masks(16, 0xF00, 0xF0, 0xF, 0xF000);
            case 24: pixel = PixelLayout.masks(32, 0x3FF, 0xFFC00, 0x3FF00000, 0xC0000000);
            case 61: pixel = PixelLayout.gray(8);
            case 49: pixel = PixelLayout.masks(16, 0xFF, 0xFF00, 0, 0);
            case 65: pixel = PixelLayout.masks(8, 0, 0, 0, 0xFF);
            case 10: pixel = PixelLayout.floating(4, true);
            case 2: pixel = PixelLayout.floating(4, false);
            case 6: pixel = PixelLayout.floating(3, false);
            case 54: pixel = PixelLayout.floating(1, true);
            case 41: pixel = PixelLayout.floating(1, false);
            // (de Android: los ASTC adentro de un DDS)
            case 134 | 135: format = ASTC_4x4;
            case 138 | 139: format = ASTC_5x4;
            case 142 | 143: format = ASTC_5x5;
            case 146 | 147: format = ASTC_6x5;
            case 150 | 151: format = ASTC_6x6;
            case 154 | 155: format = ASTC_8x5;
            case 158 | 159: format = ASTC_8x6;
            case 162 | 163: format = ASTC_8x8;
            case 166 | 167: format = ASTC_10x5;
            case 170 | 171: format = ASTC_10x6;
            case 174 | 175: format = ASTC_10x8;
            case 178 | 179: format = ASTC_10x10;
            case 182 | 183: format = ASTC_12x10;
            case 186 | 187: format = ASTC_12x12;
            default: return null;
          }
        default:
          // (los números de Direct3D 9 para los que tienen decimales)
          switch (data.getInt32(84))
          {
            case 111: pixel = PixelLayout.floating(1, true);
            case 113: pixel = PixelLayout.floating(4, true);
            case 114: pixel = PixelLayout.floating(1, false);
            case 116: pixel = PixelLayout.floating(4, false);
            default: return null;
          }
      }
    }
    else
    {
      var bits:Int = data.getInt32(88);
      var alpha:Int = (flags & 1) != 0 || (flags & 2) != 0 ? data.getInt32(104) : 0;
      if ((flags & 0x20000) != 0) pixel = PixelLayout.masks(bits, data.getInt32(92), data.getInt32(92), data.getInt32(92), alpha);
      else if ((flags & 2) != 0) pixel = PixelLayout.masks(bits, 0, 0, 0, alpha);
      else if ((flags & 0x20) != 0) return paletted(data, at, width, height);
      else pixel = PixelLayout.masks(bits, data.getInt32(92), data.getInt32(96), data.getInt32(100), alpha);
    }
    return images('DDS', data, at, width, height, levels, faces, format, pixel, 1, false);
  }

  static function paletted(data:Bytes, at:Int, width:Int, height:Int):Null<RtxImage>
  {
    if (at + 1024 + width * height > data.length) return null;
    var out:Bytes = Bytes.alloc(width * height * 4);
    for (i in 0...width * height) out.setInt32(i * 4, data.getInt32(at + data.get(at + 1024 + i) * 4));
    return new RtxImage(width, height, out, 'DDS paleta');
  }

  /**
   * Las imágenes de un archivo: cada lado del cubo con sus versiones más chicas (así van en `.dds`), o cada tamaño con sus lados
   * (`byLevel`, así van en `.ktx`).
   */
  static function images(name:String, data:Bytes, at:Int, width:Int, height:Int, levels:Int, faces:Int, format:Null<RtxBlockFormat>,
      pixel:Null<PixelLayout>, align:Int, byLevel:Bool, sizeBefore:Bool = false):Null<RtxImage>
  {
    if (width <= 0 || height <= 0 || width > 32768 || height > 32768 || (format == null && pixel == null)) return null;
    if (levels < 1 || levels > 16) levels = 1;
    if (faces != 6) faces = 1;
    var sides:Array<Null<RtxImage>> = [for (i in 0...faces) null];
    for (i in 0...levels * faces)
    {
      var level:Int = byLevel ? Std.int(i / faces) : i % levels;
      var face:Int = byLevel ? i % faces : Std.int(i / levels);
      var w:Int = width >> level;
      var h:Int = height >> level;
      if (w < 1) w = 1;
      if (h < 1) h = 1;
      if (sizeBefore && face == 0) at += 4;
      var size:Int = format != null ? format.sizeOf(w, h) : pixel.rowSize(w, align) * h;
      var image:Null<RtxImage> = format != null ? BlockReader.read(format, data, at, w, h) : pixel.read(data, at, w, h, align);
      if (image == null) break;
      image.format = '$name ${image.format}';
      if (sides[face] == null) sides[face] = image;
      else sides[face].mipmaps.push(image);
      at += size;
      if (sizeBefore) at = (at + 3) & ~3;
    }
    var first:Null<RtxImage> = sides[0];
    if (first != null && faces == 6 && sides.indexOf(null) < 0) first.faces = [for (side in sides) side];
    return first;
  }

  //
  // KTX (OpenGL)
  //

  public static function ktx(data:Bytes):Null<RtxImage>
  {
    if (data.length < 64 || data.getInt32(0) != 0x58544BAB || data.getInt32(4) != 0xBB313120) return null;
    if (data.getInt32(12) != 0x04030201) return null; // (los que están al revés son de consolas muy viejas)
    var type:Int = data.getInt32(16);
    var layout:Int = data.getInt32(24);
    var internal:Int = data.getInt32(28);
    var width:Int = data.getInt32(36);
    var height:Int = data.getInt32(40);
    var faces:Int = data.getInt32(52);
    var levels:Int = data.getInt32(56);
    var at:Int = 64 + data.getInt32(60);
    var format:Null<RtxBlockFormat> = type == 0 ? fromGl(internal) : null;
    var pixel:Null<PixelLayout> = type == 0 ? null : PixelLayout.fromGl(layout, type);
    return images('KTX', data, at, width, height < 1 ? 1 : height, levels, faces, format, pixel, 4, true, true);
  }

  static function fromGl(code:Int):Null<RtxBlockFormat>
  {
    if (code >= 0x93B0 && code <= 0x93BD) return code;
    if (code >= 0x93D0 && code <= 0x93DD) return code - 0x20;
    return switch (code)
    {
      case 0x83F0 | 0x83F1 | 0x8C4C | 0x8C4D: BC1;
      case 0x83F2 | 0x8C4E: BC2;
      case 0x83F3 | 0x8C4F: BC3;
      case 0x8DBB: BC4;
      case 0x8DBC: BC4_SIGNED;
      case 0x8DBD: BC5;
      case 0x8DBE: BC5_SIGNED;
      case 0x8E8C | 0x8E8D: BC7;
      case 0x8E8E: BC6H_SIGNED;
      case 0x8E8F: BC6H;
      case 0x8D64: ETC1;
      case 0x9274 | 0x9275: ETC2_RGB;
      case 0x9276 | 0x9277: ETC2_RGB_A1;
      case 0x9278 | 0x9279: ETC2_RGBA;
      case 0x9270: EAC_R11;
      case 0x9271: EAC_R11_SIGNED;
      case 0x9272: EAC_RG11;
      case 0x9273: EAC_RG11_SIGNED;
      case 0x8C00 | 0x8C02 | 0x8A55 | 0x8A57: PVRTC_4BPP;
      case 0x8C01 | 0x8C03 | 0x8A54 | 0x8A56: PVRTC_2BPP;
      default: null;
    };
  }

  //
  // KTX2 (Vulkan)
  //

  public static function ktx2(data:Bytes):Null<RtxImage>
  {
    if (data.length < 80 || data.getInt32(0) != 0x58544BAB || data.getInt32(4) != 0xBB303220) return null;
    var vulkan:Int = data.getInt32(12);
    var width:Int = data.getInt32(20);
    var height:Int = data.getInt32(24);
    var faces:Int = data.getInt32(36);
    var levels:Int = data.getInt32(40);
    var packed:Int = data.getInt32(44);
    if (levels < 1) levels = 1;
    if (height < 1) height = 1;
    if (packed != 0 && packed != 3) return null; // (Basis y Zstandard todavía no)
    var format:Null<RtxBlockFormat> = null;
    var pixel:Null<PixelLayout> = null;
    if (vulkan >= 157 && vulkan <= 184) format = 0x93B0 + ((vulkan - 157) >> 1);
    else
    {
      switch (vulkan)
      {
        case 131 | 132 | 133 | 134: format = BC1;
        case 135 | 136: format = BC2;
        case 137 | 138: format = BC3;
        case 139: format = BC4;
        case 140: format = BC4_SIGNED;
        case 141: format = BC5;
        case 142: format = BC5_SIGNED;
        case 143: format = BC6H;
        case 144: format = BC6H_SIGNED;
        case 145 | 146: format = BC7;
        case 147 | 148: format = ETC2_RGB;
        case 149 | 150: format = ETC2_RGB_A1;
        case 151 | 152: format = ETC2_RGBA;
        case 153: format = EAC_R11;
        case 154: format = EAC_R11_SIGNED;
        case 155: format = EAC_RG11;
        case 156: format = EAC_RG11_SIGNED;
        case 9 | 15: pixel = PixelLayout.gray(8);
        case 16 | 22: pixel = PixelLayout.masks(16, 0xFF, 0xFF00, 0, 0);
        case 23 | 29: pixel = PixelLayout.masks(24, 0xFF, 0xFF00, 0xFF0000, 0);
        case 30 | 36: pixel = PixelLayout.masks(24, 0xFF0000, 0xFF00, 0xFF, 0);
        case 37 | 43: pixel = PixelLayout.masks(32, 0xFF, 0xFF00, 0xFF0000, 0xFF000000);
        case 44 | 50: pixel = PixelLayout.masks(32, 0xFF0000, 0xFF00, 0xFF, 0xFF000000);
        case 97: pixel = PixelLayout.floating(4, true);
        case 109: pixel = PixelLayout.floating(4, false);
        default: return null;
      }
    }
    if (faces != 6) faces = 1;
    var sides:Array<Null<RtxImage>> = [for (i in 0...faces) null];
    for (level in 0...levels)
    {
      var index:Int = 80 + level * 24;
      if (index + 24 > data.length) break;
      var at:Int = data.getInt32(index);
      var source:Bytes = data;
      if (packed == 3)
      {
        try source = Inflate.zlib(data, at, data.getInt32(index + 8))
        catch (e:Dynamic) break;
        at = 0;
      }
      var w:Int = width >> level;
      var h:Int = height >> level;
      if (w < 1) w = 1;
      if (h < 1) h = 1;
      var size:Int = format != null ? format.sizeOf(w, h) : pixel.rowSize(w, 1) * h;
      for (face in 0...faces)
      {
        var image:Null<RtxImage> = format != null ? BlockReader.read(format, source, at, w, h) : pixel.read(source, at, w, h, 1);
        if (image == null) break;
        image.format = 'KTX2 ${image.format}';
        if (sides[face] == null) sides[face] = image;
        else sides[face].mipmaps.push(image);
        at += size;
      }
    }
    if (sides[0] != null && faces == 6 && sides.indexOf(null) < 0) sides[0].faces = [for (side in sides) side];
    return sides[0];
  }

  //
  // PVR (PowerVR, la versión 3)
  //

  public static function pvr(data:Bytes):Null<RtxImage>
  {
    if (data.length < 52 || data.getInt32(0) != 0x03525650) return null;
    var low:Int = data.getInt32(8);
    var high:Int = data.getInt32(12);
    var height:Int = data.getInt32(24);
    var width:Int = data.getInt32(28);
    var faces:Int = data.getInt32(40);
    var levels:Int = data.getInt32(44);
    var at:Int = 52 + data.getInt32(48);
    var format:Null<RtxBlockFormat> = null;
    var pixel:Null<PixelLayout> = null;
    if (high == 0)
    {
      if (low >= 27 && low <= 40) format = 0x93B0 + low - 27;
      else
      {
        switch (low)
        {
          case 0 | 1: format = PVRTC_2BPP;
          case 2 | 3: format = PVRTC_4BPP;
          case 6: format = ETC1;
          case 7: format = BC1;
          case 8 | 9: format = BC2;
          case 10 | 11: format = BC3;
          case 12: format = BC4;
          case 13: format = BC5;
          case 14: format = BC6H;
          case 15: format = BC7;
          case 22: format = ETC2_RGB;
          case 23: format = ETC2_RGBA;
          case 24: format = ETC2_RGB_A1;
          case 25: format = EAC_R11;
          case 26: format = EAC_RG11;
          default: return null;
        }
      }
    }
    else
    {
      // Los canales van escritos con letras (`rgba`) y con sus bits (8, 8, 8, 8), del más bajo al más alto. En los de menos de 8
      // bits por color, el primero es el más alto.
      var letters:String = data.getString(8, 4).toLowerCase();
      var bits:Array<Int> = [for (i in 0...4) data.get(12 + i)];
      var total:Int = bits[0] + bits[1] + bits[2] + bits[3];
      if (bits[0] == 16 || bits[0] == 32)
      {
        if (letters.substr(0, 3) != 'rgb') return null;
        pixel = PixelLayout.floating(bits[3] > 0 ? 4 : 3, bits[0] == 16);
      }
      else
      {
        var masks:Map<String, Int> = ['r' => 0, 'g' => 0, 'b' => 0, 'a' => 0, 'l' => 0, 'i' => 0, 'x' => 0];
        var shift:Int = bits[0] < 8 ? total : 0;
        for (i in 0...4)
        {
          if (bits[i] == 0) continue;
          if (bits[0] < 8) shift -= bits[i];
          masks.set(letters.charAt(i), ((1 << bits[i]) - 1) << shift);
          if (bits[0] >= 8) shift += bits[i];
        }
        if (masks['l'] != 0 || masks['i'] != 0)
        {
          var light:Int = masks['l'] != 0 ? masks['l'] : masks['i'];
          pixel = PixelLayout.masks(total, light, light, light, masks['i'] != 0 ? light : masks['a']);
        }
        else
          pixel = PixelLayout.masks(total, masks['r'], masks['g'], masks['b'], masks['a']);
      }
    }
    return images('PVR', data, at, width, height, levels, faces, format, pixel, 1, true);
  }

  //
  // PKM (ETC suelto) y ASTC suelto
  //

  public static function pkm(data:Bytes):Null<RtxImage>
  {
    if (data.length < 16 || data.getString(0, 4) != 'PKM ') return null;
    var format:RtxBlockFormat = switch (data.get(7))
    {
      case 0: ETC1;
      case 1: ETC2_RGB;
      case 3: ETC2_RGBA;
      case 4: ETC2_RGB_A1;
      case 5: EAC_R11;
      case 6: EAC_RG11;
      case 7: EAC_R11_SIGNED;
      case 8: EAC_RG11_SIGNED;
      default: return null;
    };
    var image:Null<RtxImage> = BlockReader.read(format, data, 16, (data.get(12) << 8) | data.get(13), (data.get(14) << 8) | data.get(15));
    if (image != null) image.format = 'PKM ${image.format}';
    return image;
  }

  public static function astc(data:Bytes):Null<RtxImage>
  {
    if (data.length < 32 || data.getInt32(0) != 0x5CA1AB13) return null;
    var format:Null<RtxBlockFormat> = data.get(6) > 1 ? null : RtxBlockFormat.astc(data.get(4), data.get(5));
    if (format == null) return null; // (los de tres dimensiones no son para imágenes)
    var width:Int = data.get(7) | (data.get(8) << 8) | (data.get(9) << 16);
    var height:Int = data.get(10) | (data.get(11) << 8) | (data.get(12) << 16);
    return BlockReader.read(format, data, 16, width, height);
  }

  //
  // VTF (Source: Garry's Mod, Half-Life 2...)
  //

  public static function vtf(data:Bytes):Null<RtxImage>
  {
    if (data.length < 64 || data.getInt32(0) != 0x00465456) return null;
    var minor:Int = data.getInt32(8);
    var header:Int = data.getInt32(12);
    var width:Int = data.getUInt16(16);
    var height:Int = data.getUInt16(18);
    var frames:Int = data.getUInt16(24);
    var code:Int = data.getInt32(52);
    var levels:Int = data.get(56);
    var format:Null<RtxBlockFormat> = switch (code)
    {
      case 13 | 20: BC1;
      case 14: BC2;
      case 15: BC3;
      default: null;
    };
    var pixel:Null<PixelLayout> = switch (code)
    {
      case 0: PixelLayout.masks(32, 0xFF, 0xFF00, 0xFF0000, 0xFF000000);
      case 1: PixelLayout.masks(32, 0xFF000000, 0xFF0000, 0xFF00, 0xFF);
      case 2: PixelLayout.masks(24, 0xFF, 0xFF00, 0xFF0000, 0);
      case 3: PixelLayout.masks(24, 0xFF0000, 0xFF00, 0xFF, 0);
      case 4: PixelLayout.masks(16, 0x1F, 0x7E0, 0xF800, 0);
      case 5: PixelLayout.gray(8);
      case 6: PixelLayout.masks(16, 0xFF, 0xFF, 0xFF, 0xFF00);
      case 8: PixelLayout.masks(8, 0, 0, 0, 0xFF);
      case 11: PixelLayout.masks(32, 0xFF00, 0xFF0000, 0xFF000000, 0xFF);
      case 12: PixelLayout.masks(32, 0xFF0000, 0xFF00, 0xFF, 0xFF000000);
      case 16: PixelLayout.masks(32, 0xFF0000, 0xFF00, 0xFF, 0);
      case 17: PixelLayout.masks(16, 0xF800, 0x7E0, 0x1F, 0);
      case 24: PixelLayout.floating(4, true);
      default: null;
    };
    if (format == null && pixel == null) return null;

    // Los tamaños van del más chico al más grande, y antes hay una miniatura.
    var at:Int = header;
    var place:Int = -1;
    if (minor >= 3)
    {
      for (i in 0...data.getInt32(68))
      {
        if ((data.getInt32(80 + i * 8) & 0xFFFFFF) == 0x30) place = data.getInt32(84 + i * 8);
      }
    }
    if (place >= 0) at = place;
    else if (data.getInt32(57) != -1) at += BC1.sizeOf(data.get(61), data.get(62));
    var faces:Int = (data.getInt32(20) & 0x4000) != 0 ? 6 : 1;
    if (levels < 1) levels = 1;
    var smaller:Array<RtxImage> = [];
    var image:Null<RtxImage> = null;
    var level:Int = levels - 1;
    while (level >= 0)
    {
      var w:Int = width >> level;
      var h:Int = height >> level;
      if (w < 1) w = 1;
      if (h < 1) h = 1;
      image = format != null ? BlockReader.read(format, data, at, w, h) : pixel.read(data, at, w, h, 1);
      if (image == null) return null;
      image.format = 'VTF ${image.format}';
      if (level > 0) smaller.unshift(image);
      at += (format != null ? format.sizeOf(w, h) : pixel.rowSize(w, 1) * h) * (frames > 1 ? frames : 1) * faces;
      level--;
    }
    if (image != null) image.mipmaps = smaller;
    return image;
  }
}
