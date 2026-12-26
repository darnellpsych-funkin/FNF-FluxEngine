package flux3drtx.model;

import flux3drtx.gl.Gl;
import flux3drtx.gl.RtxGpu;
import haxe.ds.Vector;
import haxe.io.Bytes;

/**
 * Los triángulos de un objeto.
 */
class RtxMesh
{
  /**
   * Cuántos bytes ocupa un vértice: lugar (3 números), normal (3), lugar en la imagen (2) y color (4 bytes).
   */
  public static inline final STRIDE:Int = 36;

  public var vertexCount(default, null):Int;
  public var indexCount(default, null):Int;

  /**
   * Los vértices, uno atrás del otro.
   */
  public var vertices(default, null):Bytes;

  public var indices(default, null):Vector<Int>;

  /**
   * La caja que lo contiene.
   */
  public var minX(default, null):Float = 0;

  public var minY(default, null):Float = 0;
  public var minZ(default, null):Float = 0;
  public var maxX(default, null):Float = 0;
  public var maxY(default, null):Float = 0;
  public var maxZ(default, null):Float = 0;

  /**
   * Cambia cuando cambia la forma, para que los rayos la lean otra vez.
   */
  public var version(default, null):Int = 0;

  var array:Null<GlVertexArray> = null;
  var buffer:GlBuffer;
  var indexBuffer:GlBuffer;
  var wide:Bool = false;
  var dirty:Bool = false;
  var dirtyIndices:Bool = false;

  /**
   * @param normals Si faltan, se calculan de los triángulos.
   * @param colors Rojo, verde, azul y transparencia de cada vértice, de 0 a 1.
   */
  public function new(positions:Array<Float>, indices:Array<Int>, ?normals:Array<Float>, ?uvs:Array<Float>, ?colors:Array<Float>)
  {
    vertexCount = Std.int(positions.length / 3);
    indexCount = indices.length;
    this.indices = Vector.fromArrayCopy(indices);
    vertices = Bytes.alloc(vertexCount * STRIDE);
    if (normals == null || normals.length < positions.length) normals = normalsOf(positions, indices);
    for (i in 0...vertexCount)
    {
      var at:Int = i * STRIDE;
      for (c in 0...3)
      {
        vertices.setFloat(at + c * 4, positions[i * 3 + c]);
        vertices.setFloat(at + 12 + c * 4, normals[i * 3 + c]);
      }
      vertices.setFloat(at + 24, uvs == null ? 0 : uvs[i * 2]);
      vertices.setFloat(at + 28, uvs == null ? 0 : uvs[i * 2 + 1]);
      for (c in 0...4)
      {
        var value:Float = colors == null ? 1 : colors[i * 4 + c];
        vertices.set(at + 32 + c, value <= 0 ? 0 : (value >= 1 ? 255 : Std.int(value * 255 + 0.5)));
      }
    }
    measure();
  }

  /**
   * Las normales suaves: cada vértice mira para donde miran sus triángulos.
   */
  public static function normalsOf(positions:Array<Float>, indices:Array<Int>):Array<Float>
  {
    var normals:Array<Float> = [for (i in 0...positions.length) 0.0];
    var i:Int = 0;
    while (i + 2 < indices.length)
    {
      var a:Int = indices[i] * 3;
      var b:Int = indices[i + 1] * 3;
      var c:Int = indices[i + 2] * 3;
      var ux:Float = positions[b] - positions[a];
      var uy:Float = positions[b + 1] - positions[a + 1];
      var uz:Float = positions[b + 2] - positions[a + 2];
      var vx:Float = positions[c] - positions[a];
      var vy:Float = positions[c + 1] - positions[a + 1];
      var vz:Float = positions[c + 2] - positions[a + 2];
      var nx:Float = uy * vz - uz * vy;
      var ny:Float = uz * vx - ux * vz;
      var nz:Float = ux * vy - uy * vx;
      for (at in [a, b, c])
      {
        normals[at] += nx;
        normals[at + 1] += ny;
        normals[at + 2] += nz;
      }
      i += 3;
    }
    i = 0;
    while (i < normals.length)
    {
      var length:Float = Math.sqrt(normals[i] * normals[i] + normals[i + 1] * normals[i + 1] + normals[i + 2] * normals[i + 2]);
      if (length > 0)
      {
        normals[i] /= length;
        normals[i + 1] /= length;
        normals[i + 2] /= length;
      }
      else
        normals[i + 1] = 1;
      i += 3;
    }
    return normals;
  }

  /**
   * Uno sin nada adentro, para llenarlo con `RtxMeshBuilder`.
   */
  public static function empty():RtxMesh
    return new RtxMesh([], []);

  /**
   * Cambia todos los triángulos. Se usan los datos que se le pasan, sin copiarlos.
   */
  @:allow(flux3drtx.model.RtxMeshBuilder)
  function load(vertices:Bytes, vertexCount:Int, indices:Vector<Int>, indexCount:Int, minX:Float, minY:Float, minZ:Float, maxX:Float, maxY:Float,
      maxZ:Float):Void
  {
    this.vertices = vertices;
    this.vertexCount = vertexCount;
    this.indices = indices;
    this.indexCount = indexCount;
    this.minX = minX;
    this.minY = minY;
    this.minZ = minZ;
    this.maxX = maxX;
    this.maxY = maxY;
    this.maxZ = maxZ;
    dirty = dirtyIndices = true;
    version++;
  }

  /**
   * Otra igual, que se puede cambiar sin tocar esta.
   */
  public function copy():RtxMesh
  {
    var other:RtxMesh = new RtxMesh([], []);
    other.vertexCount = vertexCount;
    other.indexCount = indexCount;
    other.indices = indices;
    other.vertices = Bytes.alloc(vertices.length);
    other.vertices.blit(0, vertices, 0, vertices.length);
    other.measure();
    return other;
  }

  /**
   * La misma forma, pero con cada triángulo plano, como una piedra tallada o un juego viejo.
   */
  public function faceted():RtxMesh
  {
    var positions:Array<Float> = [];
    var uvs:Array<Float> = [];
    var colors:Array<Float> = [];
    for (i in 0...indexCount)
    {
      var at:Int = indices[i] * STRIDE;
      for (c in 0...3) positions.push(vertices.getFloat(at + c * 4));
      for (c in 0...2) uvs.push(vertices.getFloat(at + 24 + c * 4));
      for (c in 0...4) colors.push(vertices.get(at + 32 + c) / 255);
    }
    return new RtxMesh(positions, [for (i in 0...indexCount) i], null, uvs, colors);
  }

  function measure():Void
  {
    minX = minY = minZ = 1e30;
    maxX = maxY = maxZ = -1e30;
    for (i in 0...vertexCount)
    {
      var x:Float = vertices.getFloat(i * STRIDE);
      var y:Float = vertices.getFloat(i * STRIDE + 4);
      var z:Float = vertices.getFloat(i * STRIDE + 8);
      if (x < minX) minX = x;
      if (y < minY) minY = y;
      if (z < minZ) minZ = z;
      if (x > maxX) maxX = x;
      if (y > maxY) maxY = y;
      if (z > maxZ) maxZ = z;
    }
    if (vertexCount == 0) minX = minY = minZ = maxX = maxY = maxZ = 0;
  }

  /**
   * Hay que llamarla después de cambiar `vertices` a mano.
   */
  public function changed():Void
  {
    dirty = true;
    version++;
    measure();
  }

  public function draw():Void
  {
    var gl:GlContext = RtxGpu.gl;
    if (indexCount == 0) return;
    if (array == null)
    {
      array = gl.createVertexArray();
      gl.bindVertexArray(array);
      buffer = RtxGpu.buffer(Gl.ARRAY_BUFFER, vertices, Gl.DYNAMIC_DRAW, vertexCount * STRIDE);
      gl.enableVertexAttribArray(0);
      gl.vertexAttribPointer(0, 3, Gl.FLOAT, false, STRIDE, 0);
      gl.enableVertexAttribArray(1);
      gl.vertexAttribPointer(1, 3, Gl.FLOAT, false, STRIDE, 12);
      gl.enableVertexAttribArray(2);
      gl.vertexAttribPointer(2, 2, Gl.FLOAT, false, STRIDE, 24);
      gl.enableVertexAttribArray(3);
      gl.vertexAttribPointer(3, 4, Gl.UNSIGNED_BYTE, true, STRIDE, 32);
      indexBuffer = RtxGpu.buffer(Gl.ELEMENT_ARRAY_BUFFER, packIndices());
      dirty = dirtyIndices = false;
    }
    else
      gl.bindVertexArray(array);
    if (dirty)
    {
      gl.bindBuffer(Gl.ARRAY_BUFFER, buffer);
      gl.bufferData(Gl.ARRAY_BUFFER, RtxGpu.view(vertices, false, vertexCount * STRIDE), Gl.DYNAMIC_DRAW);
      dirty = false;
    }
    if (dirtyIndices)
    {
      gl.bindBuffer(Gl.ELEMENT_ARRAY_BUFFER, indexBuffer);
      gl.bufferData(Gl.ELEMENT_ARRAY_BUFFER, RtxGpu.view(packIndices()), Gl.DYNAMIC_DRAW);
      dirtyIndices = false;
    }
    gl.drawElements(Gl.TRIANGLES, indexCount, wide ? Gl.UNSIGNED_INT : Gl.UNSIGNED_SHORT, 0);
  }

  function packIndices():Bytes
  {
    wide = vertexCount > 65535;
    var data:Bytes = Bytes.alloc(indexCount * (wide ? 4 : 2));
    for (i in 0...indexCount)
    {
      if (wide) data.setInt32(i * 4, indices[i]);
      else data.setUInt16(i * 2, indices[i]);
    }
    return data;
  }

  public function dispose():Void
  {
    if (array == null) return;
    RtxGpu.apart(function() {
      var gl:GlContext = RtxGpu.gl;
      gl.deleteVertexArray(array);
      gl.deleteBuffer(buffer);
      gl.deleteBuffer(indexBuffer);
    });
    array = null;
  }
}
