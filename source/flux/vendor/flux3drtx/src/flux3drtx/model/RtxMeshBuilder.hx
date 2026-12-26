package flux3drtx.model;

import flux3drtx.math.RtxMat4;
import haxe.ds.Vector;
import haxe.io.Bytes;

/**
 * Arma un objeto de a un triángulo por vez. Sirve para hacer uno nuevo (`build`) o para cambiar uno en cada cuadro (`send`), como las colas
 * de las notas largas.
 */
class RtxMeshBuilder
{
  public var vertexCount(default, null):Int = 0;
  public var indexCount(default, null):Int = 0;

  var vertices:Bytes;
  var indices:Vector<Int>;
  var minX:Float;
  var minY:Float;
  var minZ:Float;
  var maxX:Float;
  var maxY:Float;
  var maxZ:Float;

  /**
   * Crece solo si hace falta más lugar.
   */
  public function new(vertices:Int = 256, indices:Int = 768)
  {
    this.vertices = Bytes.alloc(vertices * RtxMesh.STRIDE);
    this.indices = new Vector<Int>(indices);
    clear();
  }

  public function clear():Void
  {
    vertexCount = 0;
    indexCount = 0;
    minX = minY = minZ = 1e30;
    maxX = maxY = maxZ = -1e30;
  }

  /**
   * Agrega un vértice y devuelve su número.
   * @param color Con la transparencia adelante: `0xFFFF8040`.
   */
  public function vertex(x:Float, y:Float, z:Float, nx:Float, ny:Float, nz:Float, u:Float = 0, v:Float = 0, color:Int = -1):Int
  {
    var at:Int = vertexCount * RtxMesh.STRIDE;
    if (at + RtxMesh.STRIDE > vertices.length)
    {
      var bigger:Bytes = Bytes.alloc(vertices.length * 2);
      bigger.blit(0, vertices, 0, at);
      vertices = bigger;
    }
    vertices.setFloat(at, x);
    vertices.setFloat(at + 4, y);
    vertices.setFloat(at + 8, z);
    vertices.setFloat(at + 12, nx);
    vertices.setFloat(at + 16, ny);
    vertices.setFloat(at + 20, nz);
    vertices.setFloat(at + 24, u);
    vertices.setFloat(at + 28, v);
    vertices.set(at + 32, (color >> 16) & 255);
    vertices.set(at + 33, (color >> 8) & 255);
    vertices.set(at + 34, color & 255);
    vertices.set(at + 35, color >>> 24);
    if (x < minX) minX = x;
    if (y < minY) minY = y;
    if (z < minZ) minZ = z;
    if (x > maxX) maxX = x;
    if (y > maxY) maxY = y;
    if (z > maxZ) maxZ = z;
    return vertexCount++;
  }

  /**
   * Un triángulo. Se ve del lado donde sus puntos van al revés que las agujas del reloj.
   */
  public function triangle(a:Int, b:Int, c:Int):Void
  {
    if (indexCount + 3 > indices.length)
    {
      var bigger:Vector<Int> = new Vector<Int>(indices.length * 2);
      Vector.blit(indices, 0, bigger, 0, indexCount);
      indices = bigger;
    }
    indices[indexCount++] = a;
    indices[indexCount++] = b;
    indices[indexCount++] = c;
  }

  public inline function quad(a:Int, b:Int, c:Int, d:Int):Void
  {
    triangle(a, b, c);
    triangle(a, c, d);
  }

  /**
   * Una figura con grosor, hecha de contornos apilados: de cada uno al que sigue va una pared, y el primero y el último se tapan.
   *
   * @param rings De adelante para atrás. Todos con la misma cantidad de puntos.
   * @param holes Los agujeros de cada contorno, si tiene.
   */
  public function stack(rings:Array<RtxRing>, front:Bool = true, back:Bool = true):Void
  {
    var first:RtxRing = rings[0];
    var last:RtxRing = rings[rings.length - 1];
    for (part in 0...first.loops.length)
    {
      var facing:Array<Array<Float>> = RtxOutline.normals((rings.length > 2 ? rings[rings.length >> 1] : first).loops[part]);
      var count:Int = facing.length;
      var before:Int = -1;
      for (ring in rings)
      {
        var side:Float = Math.sqrt(Math.max(0, 1 - ring.nz * ring.nz));
        var start:Int = vertexCount;
        for (i in 0...count)
        {
          var p:Array<Float> = ring.loops[part][i];
          vertex(p[0], p[1], ring.z, facing[i][0] * side, facing[i][1] * side, ring.nz, ring.u(p[0]), ring.v(p[1]), ring.color);
        }
        if (before >= 0)
        {
          for (i in 0...count)
          {
            var next:Int = (i + 1) % count;
            quad(before + i, start + i, start + next, before + next);
          }
        }
        before = start;
      }
    }
    if (!front && !back) return;
    // (los triángulos salen del contorno del medio: uno achicado se puede cruzar un poquito en las esquinas)
    var middle:RtxRing = rings[rings.length >> 1];
    var list:Array<Int> = RtxOutline.fill(middle.loops[0], middle.loops.slice(1));
    if (front) cap(first, 1, list);
    if (back) cap(last, -1, list);
  }

  /**
   * Llena un contorno.
   * @param facing Para dónde mira: 1 para adelante y -1 para atrás.
   * @param list Los triángulos, si ya se sabe cuáles son (los de `RtxOutline.fill`).
   */
  public function cap(ring:RtxRing, facing:Float, ?list:Array<Int>):Void
  {
    var start:Int = vertexCount;
    for (loop in ring.loops) for (p in loop) vertex(p[0], p[1], ring.z, 0, 0, facing, ring.u(p[0]), ring.v(p[1]), ring.color);
    if (list == null) list = RtxOutline.fill(ring.loops[0], ring.loops.slice(1));
    var i:Int = 0;
    while (i + 2 < list.length)
    {
      if (facing > 0) triangle(start + list[i], start + list[i + 1], start + list[i + 2]);
      else triangle(start + list[i], start + list[i + 2], start + list[i + 1]);
      i += 3;
    }
  }

  /**
   * Agrega otro objeto entero, movido por una matriz y pintado de un color.
   */
  public function append(mesh:RtxMesh, matrix:RtxMat4, color:Int = -1):Void
  {
    var normal:RtxMat4 = new RtxMat4().normalOf(matrix);
    var from:Bytes = mesh.vertices;
    var start:Int = vertexCount;
    for (i in 0...mesh.vertexCount)
    {
      var at:Int = i * RtxMesh.STRIDE;
      var x:Float = from.getFloat(at);
      var y:Float = from.getFloat(at + 4);
      var z:Float = from.getFloat(at + 8);
      var nx:Float = from.getFloat(at + 12);
      var ny:Float = from.getFloat(at + 16);
      var nz:Float = from.getFloat(at + 20);
      var mixed:Int = 0;
      for (c in 0...4)
      {
        var shift:Int = c == 3 ? 24 : 16 - c * 8;
        mixed |= Std.int(from.get(at + 32 + c) * ((color >>> shift) & 255) / 255) << shift;
      }
      vertex(matrix.pointX(x, y, z), matrix.pointY(x, y, z), matrix.pointZ(x, y, z), normal.m[0] * nx + normal.m[4] * ny + normal.m[8] * nz,
        normal.m[1] * nx + normal.m[5] * ny + normal.m[9] * nz, normal.m[2] * nx + normal.m[6] * ny + normal.m[10] * nz, from.getFloat(at + 24),
        from.getFloat(at + 28), mixed);
    }
    var mirrored:Bool = matrix.determinant() < 0;
    var i:Int = 0;
    while (i + 2 < mesh.indexCount)
    {
      var a:Int = start + mesh.indices[i];
      var b:Int = start + mesh.indices[i + 1];
      var c:Int = start + mesh.indices[i + 2];
      if (mirrored) triangle(a, c, b);
      else triangle(a, b, c);
      i += 3;
    }
  }

  /**
   * Un objeto nuevo con todo lo que se agregó.
   */
  public function build():RtxMesh
  {
    var mesh:RtxMesh = RtxMesh.empty();
    var ownVertices:Bytes = Bytes.alloc(vertexCount * RtxMesh.STRIDE);
    ownVertices.blit(0, vertices, 0, ownVertices.length);
    var ownIndices:Vector<Int> = new Vector<Int>(indexCount);
    Vector.blit(indices, 0, ownIndices, 0, indexCount);
    put(mesh, ownVertices, ownIndices);
    return mesh;
  }

  /**
   * Cambia un objeto hecho con `RtxMesh.empty`. Usa los mismos datos, sin copiarlos: hay que llamarla de nuevo después de cada cambio.
   */
  public function send(mesh:RtxMesh):Void
    put(mesh, vertices, indices);

  function put(mesh:RtxMesh, vertices:Bytes, indices:Vector<Int>):Void
  {
    if (vertexCount == 0) mesh.load(vertices, 0, indices, 0, 0, 0, 0, 0, 0, 0);
    else
      mesh.load(vertices, vertexCount, indices, indexCount, minX, minY, minZ, maxX, maxY, maxZ);
  }
}

/**
 * Uno de los contornos de una figura con grosor (ver `RtxMeshBuilder.stack`).
 */
class RtxRing
{
  /**
   * El contorno de afuera, y después los agujeros.
   */
  public var loops:Array<Array<Array<Float>>>;

  public var z:Float;

  /**
   * Para dónde mira la superficie: 1 es para adelante, 0 para el costado y -1 para atrás.
   */
  public var nz:Float;

  public var color:Int;

  /**
   * Cómo se pasa de un punto a su lugar en la imagen: `u = x * scaleU + shiftU`.
   */
  public var scaleU:Float = 1;

  public var scaleV:Float = -1;
  public var shiftU:Float = 0.5;
  public var shiftV:Float = 0.5;

  public function new(loops:Array<Array<Array<Float>>>, z:Float, nz:Float, color:Int = -1)
  {
    this.loops = loops;
    this.z = z;
    this.nz = nz;
    this.color = color;
  }

  public inline function u(x:Float):Float
    return x * scaleU + shiftU;

  public inline function v(y:Float):Float
    return y * scaleV + shiftV;
}
