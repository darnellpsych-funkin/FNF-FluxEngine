package flux3drtx.model;

import flux3drtx.math.RtxMat4;
import flux3drtx.scene.RtxNode;
import haxe.ds.Vector;
import haxe.io.Bytes;

/**
 * Lo que cambia la forma de un modelo: los huesos, y las caras que se mezclan (`shape keys`).
 *
 * Se calcula en el procesador, así los rayos también ven el modelo como está ahora.
 */
class RtxDeform
{
  /**
   * Los huesos, y las matrices que los devuelven a la pose del principio.
   */
  public var joints:Array<RtxNode> = [];

  public var bind:Array<RtxMat4> = [];

  /**
   * Cuatro huesos por vértice, y cuánto lo mueve cada uno.
   */
  public var jointOf:Null<Vector<Int>> = null;

  public var weightOf:Null<Vector<Float>> = null;

  /**
   * Cuánto se mueve cada vértice (y su normal) en cada forma, y cuánto se usa ahora de cada una.
   */
  public var shapes:Array<Vector<Float>> = [];

  public var shapeNormals:Array<Null<Vector<Float>>> = [];
  public var shapeNames:Array<String> = [];
  public var weights:Array<Float> = [];

  var rest:Vector<Float>;
  var count:Int;
  var last:Vector<Float>;
  var lastWeights:Array<Float> = [];
  var first:Bool = true;
  final inverse:RtxMat4 = new RtxMat4();
  final matrix:RtxMat4 = new RtxMat4();
  var palette:Vector<Float>;

  public function new(mesh:RtxMesh)
  {
    count = mesh.vertexCount;
    rest = new Vector<Float>(count * 6);
    for (i in 0...count) for (c in 0...6) rest[i * 6 + c] = mesh.vertices.getFloat(i * RtxMesh.STRIDE + c * 4);
  }

  /**
   * Para otro modelo igual, con otros huesos.
   */
  public function copy(joints:Array<RtxNode>, mesh:RtxMesh):RtxDeform
  {
    var other:RtxDeform = new RtxDeform(mesh);
    other.rest = rest;
    other.joints = joints;
    other.bind = bind;
    other.jointOf = jointOf;
    other.weightOf = weightOf;
    other.shapes = shapes;
    other.shapeNormals = shapeNormals;
    other.shapeNames = shapeNames;
    other.weights = weights.copy();
    return other;
  }

  /**
   * Acomoda los vértices de `mesh` si algún hueso o alguna forma cambió.
   */
  public function update(mesh:RtxMesh, world:RtxMat4):Bool
  {
    var changed:Bool = first;
    var bones:Int = jointOf == null ? 0 : joints.length;
    if (bones > 0)
    {
      if (palette == null || palette.length != bones * 12)
      {
        palette = new Vector<Float>(bones * 12);
        last = new Vector<Float>(bones * 12);
        for (i in 0...last.length) last[i] = 1e30;
      }
      inverse.invert(world);
      for (i in 0...bones)
      {
        matrix.multiply(joints[i].world, bind[i]);
        matrix.multiply(inverse, matrix);
        var m:Vector<Float> = matrix.m;
        for (c in 0...4) for (r in 0...3) palette[i * 12 + c * 3 + r] = m[c * 4 + r];
      }
      for (i in 0...palette.length)
      {
        var d:Float = palette[i] - last[i];
        if (d > 1e-6 || d < -1e-6)
        {
          changed = true;
          last[i] = palette[i];
        }
      }
    }
    for (i in 0...shapes.length)
    {
      if (lastWeights[i] != weights[i])
      {
        changed = true;
        lastWeights[i] = weights[i];
      }
    }
    if (!changed) return false;
    first = false;
    move(mesh, bones > 0);
    mesh.changed();
    return true;
  }

  function move(mesh:RtxMesh, skinned:Bool):Void
  {
    var out:Bytes = mesh.vertices;
    var used:Array<Int> = [for (i in 0...shapes.length) if (Math.abs(weights[i]) > 0.0005) i];
    var from:Vector<Float> = rest;
    var pal:Vector<Float> = palette;
    for (i in 0...count)
    {
      var at:Int = i * 6;
      var x:Float = from[at];
      var y:Float = from[at + 1];
      var z:Float = from[at + 2];
      var nx:Float = from[at + 3];
      var ny:Float = from[at + 4];
      var nz:Float = from[at + 5];
      for (k in used)
      {
        var amount:Float = weights[k];
        var shape:Vector<Float> = shapes[k];
        x += shape[i * 3] * amount;
        y += shape[i * 3 + 1] * amount;
        z += shape[i * 3 + 2] * amount;
        var normals:Null<Vector<Float>> = shapeNormals[k];
        if (normals != null)
        {
          nx += normals[i * 3] * amount;
          ny += normals[i * 3 + 1] * amount;
          nz += normals[i * 3 + 2] * amount;
        }
      }
      if (skinned)
      {
        var x2:Float = 0;
        var y2:Float = 0;
        var z2:Float = 0;
        var a:Float = 0;
        var b:Float = 0;
        var c:Float = 0;
        for (k in 0...4)
        {
          var weight:Float = weightOf[i * 4 + k];
          if (weight == 0) continue;
          var p:Int = jointOf[i * 4 + k] * 12;
          x2 += (pal[p] * x + pal[p + 3] * y + pal[p + 6] * z + pal[p + 9]) * weight;
          y2 += (pal[p + 1] * x + pal[p + 4] * y + pal[p + 7] * z + pal[p + 10]) * weight;
          z2 += (pal[p + 2] * x + pal[p + 5] * y + pal[p + 8] * z + pal[p + 11]) * weight;
          a += (pal[p] * nx + pal[p + 3] * ny + pal[p + 6] * nz) * weight;
          b += (pal[p + 1] * nx + pal[p + 4] * ny + pal[p + 7] * nz) * weight;
          c += (pal[p + 2] * nx + pal[p + 5] * ny + pal[p + 8] * nz) * weight;
        }
        x = x2;
        y = y2;
        z = z2;
        nx = a;
        ny = b;
        nz = c;
      }
      var to:Int = i * RtxMesh.STRIDE;
      out.setFloat(to, x);
      out.setFloat(to + 4, y);
      out.setFloat(to + 8, z);
      out.setFloat(to + 12, nx);
      out.setFloat(to + 16, ny);
      out.setFloat(to + 20, nz);
    }
  }
}
