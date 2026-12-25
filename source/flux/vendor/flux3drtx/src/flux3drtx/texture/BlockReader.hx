package flux3drtx.texture;

import flux3drtx.texture.RtxBlocks.RtxBlockFormat;
import haxe.io.Bytes;

/**
 * Pasa una imagen de bloques comprimidos a píxeles.
 */
class BlockReader
{
  /**
   * @return La imagen, o `null` si faltan datos o el formato no se puede leer.
   */
  public static function read(format:RtxBlockFormat, data:Bytes, offset:Int, width:Int, height:Int):Null<RtxImage>
  {
    var size:Int = format.sizeOf(width, height);
    if (width <= 0 || height <= 0 || offset < 0 || offset + size > data.length) return null;
    var image:Null<RtxImage> = null;
    if (format == PVRTC_4BPP || format == PVRTC_2BPP)
    {
      var pixels:Null<Bytes> = PvrtcBlocks.decode(data, offset, width, height, format == PVRTC_2BPP);
      if (pixels != null) image = new RtxImage(width, height, pixels, format.toString());
    }
    else
      image = blocks(format, data, offset, width, height);
    if (image != null) image.blocks = {format: format, data: data, offset: offset, length: size};
    return image;
  }

  static function blocks(format:RtxBlockFormat, data:Bytes, at:Int, width:Int, height:Int):RtxImage
  {
    var blockWidth:Int = format.blockWidth;
    var blockHeight:Int = format.blockHeight;
    var step:Int = format.blockBytes;
    var pixelBytes:Int = format.isHdr ? 16 : 4;
    var block:Bytes = Bytes.alloc(blockWidth * blockHeight * pixelBytes);
    var out:Bytes = Bytes.alloc(width * height * pixelBytes);
    var y:Int = 0;
    while (y < height)
    {
      var rows:Int = height - y < blockHeight ? height - y : blockHeight;
      var x:Int = 0;
      while (x < width)
      {
        var columns:Int = width - x < blockWidth ? width - x : blockWidth;
        switch (format)
        {
          case BC1: BcBlocks.bc1(data, at, block, true);
          case BC2: BcBlocks.bc2(data, at, block);
          case BC3: BcBlocks.bc3(data, at, block);
          case BC4 | BC4_SIGNED: BcBlocks.bc4(data, at, block, format == BC4_SIGNED);
          case BC5 | BC5_SIGNED: BcBlocks.bc5(data, at, block, format == BC5_SIGNED);
          case BC6H | BC6H_SIGNED: BptcBlocks.bc6h(data, at, block, format == BC6H_SIGNED);
          case BC7: BptcBlocks.bc7(data, at, block);
          case ETC1: EtcBlocks.rgb(data, at, block, false, false);
          case ETC2_RGB: EtcBlocks.rgb(data, at, block, true, false);
          case ETC2_RGB_A1: EtcBlocks.rgb(data, at, block, true, true);
          case ETC2_RGBA:
            EtcBlocks.rgb(data, at + 8, block, true, false);
            EtcBlocks.alpha(data, at, block);
          case EAC_R11 | EAC_R11_SIGNED:
            EtcBlocks.eleven(data, at, block, 0, format == EAC_R11_SIGNED);
            for (i in 0...16)
            {
              block.set(i * 4 + 1, block.get(i * 4));
              block.set(i * 4 + 2, block.get(i * 4));
              block.set(i * 4 + 3, 255);
            }
          case EAC_RG11 | EAC_RG11_SIGNED:
            EtcBlocks.eleven(data, at, block, 0, format == EAC_RG11_SIGNED);
            EtcBlocks.eleven(data, at + 8, block, 1, format == EAC_RG11_SIGNED);
            BcBlocks.normalBlue(block, 16);
          default: AstcBlocks.decode(data, at, block, blockWidth, blockHeight);
        }
        for (row in 0...rows) out.blit(((y + row) * width + x) * pixelBytes, block, row * blockWidth * pixelBytes, columns * pixelBytes);
        at += step;
        x += blockWidth;
      }
      y += blockHeight;
    }
    return format.isHdr ? RtxImage.fromFloats(width, height, out, format.toString()) : new RtxImage(width, height, out, format.toString());
  }
}
