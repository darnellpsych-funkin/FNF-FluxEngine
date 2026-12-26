package flux3drtx.notes;

import flux3drtx.model.RtxMesh;
import flux3drtx.model.RtxMeshBuilder;
import flux3drtx.model.RtxOutline;
import flux3drtx.texture.RtxImage;
import haxe.io.Bytes;

/**
 * Convierte un dibujo en un objeto con grosor, como si se recortara de una tabla: así, cualquier nota dibujada en 2D pasa a 3D.
 */
class RtxCutout
{
  /**
   * El objeto mide 1 de alto (lo que mide la imagen entera), y su centro es el de la imagen.
   *
   * @param depth Cuán grueso es.
   * @param pixels Si es un dibujo de pixeles: los bordes quedan cuadrados.
   * @return `null` si la imagen es toda transparente.
   */
  public static function make(image:RtxImage, depth:Float = 0.24, pixels:Bool = false):Null<RtxMesh>
  {
    var width:Int = image.width;
    var height:Int = image.height;
    var data:Bytes = image.pixels;
    var loops:Array<Array<Array<Float>>> = RtxOutline.trace(width, height, function(x, y) return data.get((y * width + x) * 4 + 3) / 255, pixels);
    var outside:Array<Array<Array<Float>>> = [];
    var inside:Array<Array<Array<Float>>> = [];
    var small:Float = pixels ? 0.5 : width * height * 0.0008;
    for (loop in loops)
    {
      var area:Float = RtxOutline.area(loop);
      if (Math.abs(area) < small) continue;
      var simple:Array<Array<Float>> = RtxOutline.simplify(loop, pixels ? 0.01 : Math.max(0.35, height / 400));
      if (simple.length < 3) continue;
      (area > 0 ? outside : inside).push(simple);
    }
    if (outside.length == 0) return null;
    var builder:RtxMeshBuilder = new RtxMeshBuilder(1024, 4096);
    var bevel:Float = pixels ? 0 : Math.min(height * 0.018, 3.5);
    var half:Float = depth / 2;
    for (outer in outside)
    {
      var parts:Array<Array<Array<Float>>> = [outer];
      for (hole in inside) if (contains(outer, hole[0])) parts.push(hole);
      function ring(inset:Float, z:Float, nz:Float, shade:Int):RtxRing
      {
        var ring:RtxRing = new RtxRing([
          for (part in parts)
          {
            var moved:Array<Array<Float>> = inset == 0 ? part : RtxOutline.moved(part, -inset);
            [for (p in moved) [(p[0] - width / 2) / height, (p[1] + height / 2) / height]];
          }
        ], z, nz, (0xFF << 24) | (shade << 16) | (shade << 8) | shade);
        ring.scaleU = height / width; // (la imagen puede no ser cuadrada)
        return ring;
      }
      if (pixels)
      {
        builder.stack([ring(0, half, 0, 190), ring(0, -half, 0, 190)], false, false);
        builder.cap(ring(0, half, 1, 255), 1);
        builder.cap(ring(0, -half, -1, 255), -1);
        continue;
      }
      var edge:Float = bevel / height;
      builder.stack([
        ring(bevel, half, 1, 255), ring(bevel * 0.35, half - edge * 0.35, 0.72, 235), ring(0, half - edge, 0.1, 205), ring(0, 0, 0, 205),
        ring(0, -half + edge, -0.1, 205), ring(bevel * 0.35, -half + edge * 0.35, -0.72, 235), ring(bevel, -half, -1, 255)
      ]);
    }
    return builder.build();
  }

  /**
   * Si un punto está adentro de un contorno.
   */
  static function contains(loop:Array<Array<Float>>, p:Array<Float>):Bool
  {
    var inside:Bool = false;
    var j:Int = loop.length - 1;
    for (i in 0...loop.length)
    {
      var a:Array<Float> = loop[i];
      var b:Array<Float> = loop[j];
      if ((a[1] > p[1]) != (b[1] > p[1]) && p[0] < (b[0] - a[0]) * (p[1] - a[1]) / (b[1] - a[1]) + a[0]) inside = !inside;
      j = i;
    }
    return inside;
  }

  /**
   * La imagen con los colores del borde repetidos para afuera: así las paredes no agarran el color de lo transparente.
   */
  public static function bleed(image:RtxImage, times:Int = 4):RtxImage
  {
    var width:Int = image.width;
    var height:Int = image.height;
    var data:Bytes = Bytes.alloc(width * height * 4);
    data.blit(0, image.pixels, 0, data.length);
    var known:Bytes = Bytes.alloc(width * height);
    for (i in 0...width * height) known.set(i, data.get(i * 4 + 3) > 200 ? 1 : 0);
    for (time in 0...times)
    {
      var next:Bytes = Bytes.alloc(known.length);
      next.blit(0, known, 0, known.length);
      for (y in 0...height)
      {
        for (x in 0...width)
        {
          var i:Int = y * width + x;
          if (known.get(i) != 0) continue;
          var red:Int = 0;
          var green:Int = 0;
          var blue:Int = 0;
          var count:Int = 0;
          for (side in 0...4)
          {
            var ox:Int = x + (side == 0 ? 1 : (side == 1 ? -1 : 0));
            var oy:Int = y + (side == 2 ? 1 : (side == 3 ? -1 : 0));
            if (ox < 0 || oy < 0 || ox >= width || oy >= height || known.get(oy * width + ox) == 0) continue;
            var at:Int = (oy * width + ox) * 4;
            red += data.get(at);
            green += data.get(at + 1);
            blue += data.get(at + 2);
            count++;
          }
          if (count == 0) continue;
          data.set(i * 4, Std.int(red / count));
          data.set(i * 4 + 1, Std.int(green / count));
          data.set(i * 4 + 2, Std.int(blue / count));
          next.set(i, 1);
        }
      }
      known = next;
    }
    // (la forma ya la da el contorno: adentro no hace falta la transparencia)
    for (i in 0...width * height) data.set(i * 4 + 3, 255);
    return new RtxImage(width, height, data, image.format);
  }

  /**
   * Pinta una imagen con tres colores, como hacen las notas de Psych Engine: donde es roja va el primero, donde es verde el segundo y donde
   * es azul el tercero.
   */
  public static function paint(image:RtxImage, red:Int, green:Int, blue:Int):RtxImage
  {
    var from:Bytes = image.pixels;
    var data:Bytes = Bytes.alloc(from.length);
    var i:Int = 0;
    while (i < from.length)
    {
      var r:Int = from.get(i);
      var g:Int = from.get(i + 1);
      var b:Int = from.get(i + 2);
      for (c in 0...3)
      {
        var shift:Int = 16 - c * 8;
        var value:Int = Std.int((r * ((red >> shift) & 255) + g * ((green >> shift) & 255) + b * ((blue >> shift) & 255)) / 255);
        data.set(i + c, value > 255 ? 255 : value);
      }
      data.set(i + 3, from.get(i + 3));
      i += 4;
    }
    return new RtxImage(image.width, image.height, data, image.format);
  }

  /**
   * El color que más se nota en un dibujo: el de sus partes con más color.
   */
  public static function mainColor(image:RtxImage):Int
  {
    var data:Bytes = image.pixels;
    var sums:Array<Float> = [0, 0, 0, 0];
    var i:Int = 0;
    while (i < data.length)
    {
      if (data.get(i + 3) > 200)
      {
        var r:Int = data.get(i);
        var g:Int = data.get(i + 1);
        var b:Int = data.get(i + 2);
        var high:Float = Math.max(r, Math.max(g, b));
        var low:Float = Math.min(r, Math.min(g, b));
        var weight:Float = high <= 0 ? 0 : (high - low) / high * high / 255 + 0.002;
        sums[0] += r * weight;
        sums[1] += g * weight;
        sums[2] += b * weight;
        sums[3] += weight;
      }
      i += 4;
    }
    if (sums[3] <= 0) return 0xFFFFFF;
    return (Std.int(sums[0] / sums[3]) << 16) | (Std.int(sums[1] / sums[3]) << 8) | Std.int(sums[2] / sums[3]);
  }
}
