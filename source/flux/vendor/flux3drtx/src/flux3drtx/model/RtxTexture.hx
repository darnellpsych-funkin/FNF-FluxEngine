package flux3drtx.model;

import flux3drtx.gl.Gl;
import flux3drtx.gl.RtxGpu;
import flux3drtx.texture.RtxBlocks;
import flux3drtx.texture.RtxImage;
import haxe.io.Bytes;

/**
 * Una textura en la placa de video.
 */
class RtxTexture
{
  public var width(default, null):Int;
  public var height(default, null):Int;

  /**
   * Si los colores vienen con decimales (una imagen HDR).
   */
  public var hdr(default, null):Bool = false;

  public var texture(default, null):GlTexture;

  /**
   * Si la imagen es de otro (un sprite del juego): no se borra con esta.
   */
  public var borrowed(default, null):Bool = false;

  /**
   * Cambia cuando cambia la imagen, para que los rayos la lean otra vez.
   */
  public var version(default, null):Int = 0;

  public function new(texture:GlTexture, width:Int, height:Int, borrowed:Bool = false)
  {
    this.texture = texture;
    this.width = width;
    this.height = height;
    this.borrowed = borrowed;
  }

  /**
   * Los formatos comprimidos que la placa entiende sola: el nombre de la extensión de WebGL y el de OpenGL.
   */
  static function supports(format:RtxBlockFormat):Bool
  {
    var names:Array<String> = switch (format)
    {
      case BC1 | BC2 | BC3: ['WEBGL_compressed_texture_s3tc', 'EXT_texture_compression_s3tc'];
      case BC4 | BC4_SIGNED | BC5 | BC5_SIGNED: ['EXT_texture_compression_rgtc', 'ARB_texture_compression_rgtc'];
      case BC6H | BC6H_SIGNED | BC7: ['EXT_texture_compression_bptc', 'ARB_texture_compression_bptc'];
      case PVRTC_2BPP | PVRTC_4BPP: ['WEBGL_compressed_texture_pvrtc', 'IMG_texture_compression_pvrtc'];
      default:
        format.isAstc ? ['WEBGL_compressed_texture_astc', 'KHR_texture_compression_astc_ldr'] : ['WEBGL_compressed_texture_etc', 'ARB_ES3_compatibility'];
    };
    for (name in names)
    {
      if (extensions.exists(name)) return true;
      if (RtxGpu.gl.getExtension(name) != null)
      {
        extensions.set(name, true);
        return true;
      }
    }
    return false;
  }

  static var extensions:Map<String, Bool> = new Map();

  /**
   * Sube una imagen. Si está comprimida y la placa la entiende, va comprimida (ocupa entre 4 y 8 veces menos).
   * @param repeat Si se repite cuando un modelo se pasa de los bordes.
   */
  public static function from(image:RtxImage, repeat:Bool = true, smooth:Bool = true):RtxTexture
  {
    var result:RtxTexture = null;
    RtxGpu.apart(function() result = make(image, repeat, smooth));
    return result;
  }

  static function make(image:RtxImage, repeat:Bool, smooth:Bool):RtxTexture
  {
    var gl:GlContext = RtxGpu.gl;
    var texture:GlTexture = gl.createTexture();
    gl.activeTexture(Gl.TEXTURE0);
    gl.bindTexture(Gl.TEXTURE_2D, texture);
    var result:RtxTexture = new RtxTexture(texture, image.width, image.height);
    var blocks:Null<RtxBlocks> = image.blocks;
    var fits:Bool = image.width <= RtxGpu.maxTextureSize && image.height <= RtxGpu.maxTextureSize;
    var mips:Bool = smooth;
    // (sin todos los tamaños más chicos no sirve mandarla comprimida: de lejos se vería mal)
    var whole:Bool = !smooth || image.mipmaps.length >= Math.floor(Math.log(Math.max(image.width, image.height)) / Math.log(2));
    if (blocks != null && fits && whole && image.width % 4 == 0 && image.height % 4 == 0 && supports(blocks.format))
    {
      var levels:Array<RtxImage> = [image].concat(smooth ? image.mipmaps : []);
      for (i in 0...levels.length)
      {
        var level:RtxBlocks = levels[i].blocks;
        gl.compressedTexImage2D(Gl.TEXTURE_2D, i, level.format, levels[i].width, levels[i].height, 0, RtxGpu.view(level.data.sub(level.offset, level.length)));
      }
      gl.texParameteri(Gl.TEXTURE_2D, 0x813D, levels.length - 1);
      result.hdr = blocks.format.isHdr;
    }
    else
    {
      var size:RtxImage = fits ? image : smaller(image);
      result.hdr = size.hdr;
      RtxGpu.upload(size.width, size.height, size.hdr ? Gl.RGBA16F : Gl.RGBA8, size.hdr ? size.floats : size.pixels);
      if (mips) gl.generateMipmap(Gl.TEXTURE_2D);
    }
    var wrap:Int = repeat ? Gl.REPEAT : Gl.CLAMP_TO_EDGE;
    gl.texParameteri(Gl.TEXTURE_2D, Gl.TEXTURE_MIN_FILTER, mips ? Gl.LINEAR_MIPMAP_LINEAR : Gl.NEAREST);
    gl.texParameteri(Gl.TEXTURE_2D, Gl.TEXTURE_MAG_FILTER, smooth ? Gl.LINEAR : Gl.NEAREST);
    gl.texParameteri(Gl.TEXTURE_2D, Gl.TEXTURE_WRAP_S, wrap);
    gl.texParameteri(Gl.TEXTURE_2D, Gl.TEXTURE_WRAP_T, wrap);
    return result;
  }

  /**
   * Una imagen que no entra en la placa, a la mitad las veces que haga falta.
   */
  static function smaller(image:RtxImage):RtxImage
  {
    var width:Int = image.width;
    var height:Int = image.height;
    var data:Bytes = image.pixels;
    while (width > RtxGpu.maxTextureSize || height > RtxGpu.maxTextureSize)
    {
      var w:Int = width >> 1;
      var h:Int = height >> 1;
      var next:Bytes = Bytes.alloc(w * h * 4);
      for (y in 0...h)
      {
        for (x in 0...w)
        {
          for (c in 0...4)
          {
            var at:Int = (y * 2 * width + x * 2) * 4 + c;
            next.set((y * w + x) * 4 + c, (data.get(at) + data.get(at + 4) + data.get(at + width * 4) + data.get(at + width * 4 + 4)) >> 2);
          }
        }
      }
      width = w;
      height = h;
      data = next;
    }
    return new RtxImage(width, height, data, image.format);
  }

  static var plainWhite:Null<RtxTexture> = null;
  static var plainBlack:Null<RtxTexture> = null;
  static var plainNormal:Null<RtxTexture> = null;

  /**
   * Un punto blanco: lo que se usa cuando un material no tiene imagen.
   */
  public static function white():RtxTexture
  {
    if (plainWhite == null) plainWhite = plain(255, 255, 255);
    return plainWhite;
  }

  public static function black():RtxTexture
  {
    if (plainBlack == null) plainBlack = plain(0, 0, 0);
    return plainBlack;
  }

  public static function flat():RtxTexture
  {
    if (plainNormal == null) plainNormal = plain(128, 128, 255);
    return plainNormal;
  }

  static function plain(red:Int, green:Int, blue:Int):RtxTexture
  {
    var data:Bytes = Bytes.alloc(4);
    data.set(0, red);
    data.set(1, green);
    data.set(2, blue);
    data.set(3, 255);
    var result:RtxTexture = null;
    RtxGpu.apart(function() result = new RtxTexture(RtxGpu.texture(1, 1, Gl.RGBA8, data), 1, 1));
    return result;
  }

  public function changed():Void
    version++;

  public function dispose():Void
  {
    var old:GlTexture = texture;
    if (!borrowed && old != null) RtxGpu.apart(function() RtxGpu.gl.deleteTexture(old));
    texture = null;
  }
}
