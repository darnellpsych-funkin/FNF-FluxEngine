package flux3drtx.render;

import haxe.ds.Vector;
import haxe.io.Bytes;

/**
 * Las cajas adentro de cajas con las que un rayo encuentra rápido a qué le pega: si no le pega a una caja, no hace falta mirar lo que tiene
 * adentro.
 *
 * Quedan en el orden en que se recorren, y cada una dice a cuál saltar si el rayo no le pega. Así el shader no necesita acordarse de nada.
 */
class RtxBvh
{
  static inline final BINS:Int = 12;

  /**
   * Ocho números por caja: mínimo y a cuál saltar; máximo y qué tiene (-1: otras cajas; si no, `primero * 8 + cuántos`).
   */
  public var nodes(default, null):Vector<Float>;

  public var nodeCount(default, null):Int = 0;

  /**
   * En qué orden quedaron las cosas.
   */
  public var order(default, null):Vector<Int>;

  var boxes:Vector<Float>;
  var leaf:Int;

  /**
   * @param boxes Seis números por cosa: el mínimo y el máximo de su caja.
   * @param leaf Cuántas cosas como mucho en la última caja (hasta 7).
   */
  public function new(boxes:Vector<Float>, count:Int, leaf:Int = 4)
  {
    this.boxes = boxes;
    this.leaf = leaf;
    order = new Vector<Int>(count);
    for (i in 0...count) order[i] = i;
    nodes = new Vector<Float>((count < 1 ? 1 : count * 2) * 8);
    if (count > 0) build(0, count, 0);
    this.boxes = null;
  }

  function build(from:Int, to:Int, depth:Int):Void
  {
    var node:Int = nodeCount++;
    var minX:Float = 1e30;
    var minY:Float = 1e30;
    var minZ:Float = 1e30;
    var maxX:Float = -1e30;
    var maxY:Float = -1e30;
    var maxZ:Float = -1e30;
    // y la de los centros, para elegir por dónde partirla
    var lowX:Float = 1e30;
    var lowY:Float = 1e30;
    var lowZ:Float = 1e30;
    var topX:Float = -1e30;
    var topY:Float = -1e30;
    var topZ:Float = -1e30;
    for (i in from...to)
    {
      var b:Int = order[i] * 6;
      var x0:Float = boxes[b];
      var y0:Float = boxes[b + 1];
      var z0:Float = boxes[b + 2];
      var x1:Float = boxes[b + 3];
      var y1:Float = boxes[b + 4];
      var z1:Float = boxes[b + 5];
      if (x0 < minX) minX = x0;
      if (y0 < minY) minY = y0;
      if (z0 < minZ) minZ = z0;
      if (x1 > maxX) maxX = x1;
      if (y1 > maxY) maxY = y1;
      if (z1 > maxZ) maxZ = z1;
      var cx:Float = x0 + x1;
      var cy:Float = y0 + y1;
      var cz:Float = z0 + z1;
      if (cx < lowX) lowX = cx;
      if (cy < lowY) lowY = cy;
      if (cz < lowZ) lowZ = cz;
      if (cx > topX) topX = cx;
      if (cy > topY) topY = cy;
      if (cz > topZ) topZ = cz;
    }
    var at:Int = node * 8;
    nodes[at] = minX;
    nodes[at + 1] = minY;
    nodes[at + 2] = minZ;
    nodes[at + 4] = maxX;
    nodes[at + 5] = maxY;
    nodes[at + 6] = maxZ;

    var count:Int = to - from;
    var middle:Int = -1;
    if (count > leaf || (count > 1 && leaf > 1 && depth < 40 && count > leaf))
    {
      var wideX:Float = topX - lowX;
      var wideY:Float = topY - lowY;
      var wideZ:Float = topZ - lowZ;
      var axis:Int = wideX >= wideY && wideX >= wideZ ? 0 : (wideY >= wideZ ? 1 : 2);
      var low:Float = axis == 0 ? lowX : (axis == 1 ? lowY : lowZ);
      var wide:Float = axis == 0 ? wideX : (axis == 1 ? wideY : wideZ);
      if (wide > 1e-9) middle = split(from, to, axis, low, wide);
      if (middle <= from || middle >= to) middle = (from + to) >> 1;
    }
    if (middle < 0)
    {
      nodes[at + 7] = from * 8 + count;
    }
    else
    {
      nodes[at + 7] = -1;
      build(from, middle, depth + 1);
      build(middle, to, depth + 1);
    }
    nodes[at + 3] = nodeCount;
  }

  /**
   * Elige por dónde partir una caja para que a los rayos les cueste lo menos posible, y acomoda las cosas a cada lado.
   */
  function split(from:Int, to:Int, axis:Int, low:Float, wide:Float):Int
  {
    var scale:Float = BINS * 0.9999 / wide;
    var counts:Vector<Int> = new Vector<Int>(BINS);
    var bounds:Vector<Float> = new Vector<Float>(BINS * 6);
    for (i in 0...BINS)
    {
      counts[i] = 0;
      for (c in 0...3)
      {
        bounds[i * 6 + c] = 1e30;
        bounds[i * 6 + 3 + c] = -1e30;
      }
    }
    for (i in from...to)
    {
      var b:Int = order[i] * 6;
      var bin:Int = Std.int((boxes[b + axis] + boxes[b + 3 + axis] - low) * scale);
      counts[bin]++;
      for (c in 0...3)
      {
        if (boxes[b + c] < bounds[bin * 6 + c]) bounds[bin * 6 + c] = boxes[b + c];
        if (boxes[b + 3 + c] > bounds[bin * 6 + 3 + c]) bounds[bin * 6 + 3 + c] = boxes[b + 3 + c];
      }
    }
    var right:Vector<Float> = new Vector<Float>(BINS);
    var box:Vector<Float> = new Vector<Float>(6);
    var total:Int = 0;
    empty(box);
    var i:Int = BINS - 1;
    while (i > 0)
    {
      grow(box, bounds, i);
      total += counts[i];
      right[i] = total == 0 ? 1e30 : area(box) * total;
      i--;
    }
    empty(box);
    total = 0;
    var best:Float = 1e30;
    var cut:Int = -1;
    for (k in 0...BINS - 1)
    {
      grow(box, bounds, k);
      total += counts[k];
      if (total == 0) continue;
      var cost:Float = area(box) * total + right[k + 1];
      if (cost < best)
      {
        best = cost;
        cut = k;
      }
    }
    if (cut < 0) return -1;
    var a:Int = from;
    var b:Int = to - 1;
    while (a <= b)
    {
      var item:Int = order[a];
      var bin:Int = Std.int((boxes[item * 6 + axis] + boxes[item * 6 + 3 + axis] - low) * scale);
      if (bin <= cut) a++;
      else
      {
        order[a] = order[b];
        order[b] = item;
        b--;
      }
    }
    return a;
  }

  static inline function empty(box:Vector<Float>):Void
  {
    for (c in 0...3)
    {
      box[c] = 1e30;
      box[c + 3] = -1e30;
    }
  }

  static inline function grow(box:Vector<Float>, bounds:Vector<Float>, bin:Int):Void
  {
    for (c in 0...3)
    {
      if (bounds[bin * 6 + c] < box[c]) box[c] = bounds[bin * 6 + c];
      if (bounds[bin * 6 + 3 + c] > box[c + 3]) box[c + 3] = bounds[bin * 6 + 3 + c];
    }
  }

  static inline function area(box:Vector<Float>):Float
  {
    var x:Float = box[3] - box[0];
    var y:Float = box[4] - box[1];
    var z:Float = box[5] - box[2];
    return x < 0 ? 0 : x * y + y * z + z * x;
  }

  /**
   * Escribe las cajas en `out`, desde la número `at`, con los triángulos corridos `first` lugares.
   */
  public function write(out:Bytes, at:Int, first:Int):Void
  {
    for (i in 0...nodeCount)
    {
      var from:Int = i * 8;
      var to:Int = (at + i) * 32;
      for (c in 0...8) out.setFloat(to + c * 4, nodes[from + c]);
      out.setFloat(to + 12, nodes[from + 3] + at);
      if (nodes[from + 7] >= 0) out.setFloat(to + 28, nodes[from + 7] + first * 8);
    }
  }
}
