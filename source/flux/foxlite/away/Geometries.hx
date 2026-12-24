package flux.foxlite.away;

#if FEATURE_FOXLITE
import flux.foxlite.away.Objects.Mesh;
import foxlite.mesh.FoxMesh;

/**
 * Flux: la forma de un `Mesh`. Las medidas, los lados y cómo se pone la imagen son los de Away3D (ver `FluxAway3D`).
 */
@:keep
class Geometry
{
  /**
   * Los que tienen esta forma: si cambia, se arman de nuevo.
   */
  public var users(default, null):Array<Mesh> = [];

  var scaleU:Float = 1;
  var scaleV:Float = 1;
  var size:Float = 1;

  // Lo que se está armando.
  var vertices:Array<Float>;
  var normals:Array<Float>;
  var uvs:Array<Float>;
  var indices:Array<Int>;

  public function new() {}

  /**
   * Cuántas veces se repite la imagen (el material tiene que tener `repeat`).
   */
  public function scaleUV(u:Float = 1, v:Float = 1):Void
  {
    scaleU = u;
    scaleV = v;
    changed();
  }

  public function scale(value:Float):Void
  {
    size *= value;
    changed();
  }

  public function clone():Geometry
    return this;

  public function dispose():Void {}

  function changed():Void
  {
    for (mesh in users)
      mesh.rebuild();
  }

  /**
   * Las mallas, sin material.
   */
  public function build():Array<FoxMesh>
  {
    vertices = [];
    normals = [];
    uvs = [];
    indices = [];
    draw();
    if (indices.length == 0) return [];
    var mesh:FoxMesh = new FoxMesh();
    mesh.setArrays(vertices, uvs, indices, null, normals, null, null, null, vertices.length / 3 > 65535);
    mesh.calculateBounds(vertices);
    return [mesh];
  }

  /**
   * Agrega las superficies con `surface`.
   */
  function draw():Void {}

  /**
   * Una superficie, como una tela de `columns` x `rows` cuadrados.
   * @param at Dónde va cada punto de la tela (de 0 a 1): `[x, y, z, normal x, normal y, normal z, u, v]`.
   */
  function surface(columns:Int, rows:Int, at:(Float, Float) -> Array<Float>):Void
  {
    var first:Int = Std.int(vertices.length / 3);
    for (row in 0...rows + 1)
    {
      for (column in 0...columns + 1)
      {
        var point:Array<Float> = at(column / columns, row / rows);
        vertices.push(point[0] * size);
        vertices.push(point[1] * size);
        vertices.push(-point[2] * size);
        normals.push(point[3]);
        normals.push(point[4]);
        normals.push(-point[5]);
        uvs.push(point[6] * scaleU);
        uvs.push(point[7] * scaleV);
      }
    }
    for (row in 0...rows)
    {
      for (column in 0...columns)
      {
        var a:Int = first + row * (columns + 1) + column;
        var c:Int = a + columns + 1;
        triangle(a, c, c + 1);
        triangle(a, c + 1, a + 1);
      }
    }
  }

  /**
   * Un triángulo, para el lado que mira su normal.
   */
  function triangle(a:Int, b:Int, c:Int):Void
  {
    inline function at(index:Int, axis:Int):Float
      return vertices[index * 3 + axis];
    var x1:Float = at(b, 0) - at(a, 0);
    var y1:Float = at(b, 1) - at(a, 1);
    var z1:Float = at(b, 2) - at(a, 2);
    var x2:Float = at(c, 0) - at(a, 0);
    var y2:Float = at(c, 1) - at(a, 1);
    var z2:Float = at(c, 2) - at(a, 2);
    var x:Float = y1 * z2 - z1 * y2;
    var y:Float = z1 * x2 - x1 * z2;
    var z:Float = x1 * y2 - y1 * x2;
    if (x * x + y * y + z * z < 1e-12) return; // las puntas de una esfera: no tiene superficie
    var facing:Float = 0;
    for (index in [a, b, c])
      facing += x * normals[index * 3] + y * normals[index * 3 + 1] + z * normals[index * 3 + 2];
    indices.push(a);
    indices.push(facing >= 0 ? b : c);
    indices.push(facing >= 0 ? c : b);
  }

  /**
   * Un círculo plano (las tapas).
   */
  function disc(radius:Float, y:Float, up:Float, columns:Int, flip:Bool):Void
  {
    surface(columns, 1, function(u, v) {
      var cos:Float = Math.cos(u * Math.PI * 2) * v;
      var sin:Float = Math.sin(u * Math.PI * 2) * v;
      return stand(radius * cos, y, radius * sin, 0, up, 0, 0.5 + 0.5 * (flip ? -cos : cos), 0.5 + 0.5 * sin);
    });
  }

  /**
   * Con `yUp` en `false`, las formas están acostadas.
   */
  var yUp:Bool = true;

  function stand(x:Float, y:Float, z:Float, nx:Float, ny:Float, nz:Float, u:Float, v:Float):Array<Float>
    return yUp ? [x, y, z, nx, ny, nz, u, v] : [x, z, -y, nx, nz, -ny, u, v];
}

/**
 * La forma de un modelo de un archivo.
 */
class LoadedGeometry extends Geometry
{
  var meshes:Array<FoxMesh>;

  public function new(meshes:Array<FoxMesh>)
  {
    super();
    this.meshes = meshes;
  }

  override public function build():Array<FoxMesh>
  {
    return [
      for (index => mesh in meshes)
        users.length > 1 ? mesh.copy() : mesh
    ];
  }
}

@:keep
class CubeGeometry extends Geometry
{
  public var width(default, set):Float;
  public var height(default, set):Float;
  public var depth(default, set):Float;

  /**
   * Con `true`, la imagen tiene los seis lados, en dos filas: abajo, arriba y atrás; izquierda, adelante y derecha.
   */
  public var tile6(default, set):Bool;

  public function new(width:Float = 100, height:Float = 100, depth:Float = 100, segmentsW:Int = 1, segmentsH:Int = 1, segmentsD:Int = 1, tile6:Bool = true)
  {
    super();
    @:bypassAccessor this.width = width;
    @:bypassAccessor this.height = height;
    @:bypassAccessor this.depth = depth;
    @:bypassAccessor this.tile6 = tile6;
  }

  override function draw():Void
  {
    var w:Float = width / 2;
    var h:Float = height / 2;
    var d:Float = depth / 2;
    // adelante, atrás, arriba, abajo, izquierda y derecha
    side(1, 1, (u, v) -> [w * (u * 2 - 1), h * (1 - v * 2), -d, 0, 0, -1, u, v]);
    side(2, 0, (u, v) -> [w * (1 - u * 2), h * (1 - v * 2), d, 0, 0, 1, u, v]);
    side(1, 0, (u, v) -> [w * (u * 2 - 1), h, d * (1 - v * 2), 0, 1, 0, u, v]);
    side(0, 0, (u, v) -> [w * (u * 2 - 1), -h, d * (v * 2 - 1), 0, -1, 0, u, v]);
    side(0, 1, (u, v) -> [-w, h * (1 - v * 2), d * (1 - u * 2), -1, 0, 0, u, v]);
    side(2, 1, (u, v) -> [w, h * (1 - v * 2), d * (u * 2 - 1), 1, 0, 0, u, v]);
  }

  function side(column:Int, row:Int, at:(Float, Float) -> Array<Float>):Void
  {
    surface(1, 1, function(u, v) {
      var point:Array<Float> = at(u, v);
      if (tile6)
      {
        point[6] = (column + u) / 3;
        point[7] = (row + v) / 2;
      }
      return point;
    });
  }

  function set_width(value:Float):Float
  {
    width = value;
    changed();
    return value;
  }

  function set_height(value:Float):Float
  {
    height = value;
    changed();
    return value;
  }

  function set_depth(value:Float):Float
  {
    depth = value;
    changed();
    return value;
  }

  function set_tile6(value:Bool):Bool
  {
    tile6 = value;
    changed();
    return value;
  }
}

@:keep
class PlaneGeometry extends Geometry
{
  public var width(default, set):Float;
  public var height(default, set):Float;

  var doubleSided:Bool;

  public function new(width:Float = 100, height:Float = 100, segmentsW:Int = 1, segmentsH:Int = 1, yUp:Bool = true, doubleSided:Bool = false)
  {
    super();
    this.yUp = yUp;
    this.doubleSided = doubleSided;
    @:bypassAccessor this.width = width;
    @:bypassAccessor this.height = height;
  }

  override function draw():Void
  {
    for (side in (doubleSided ? [1, -1] : [1]))
    {
      surface(1, 1, function(u, v) {
        var x:Float = (u - 0.5) * width;
        var y:Float = (0.5 - v) * height;
        return yUp ? [x, 0, y, 0, side, 0, u, v] : [x, y, 0, 0, 0, -side, u, v];
      });
    }
  }

  function set_width(value:Float):Float
  {
    width = value;
    changed();
    return value;
  }

  function set_height(value:Float):Float
  {
    height = value;
    changed();
    return value;
  }
}

@:keep
class SphereGeometry extends Geometry
{
  public var radius(default, set):Float;

  var columns:Int;
  var rows:Int;

  public function new(radius:Float = 50, segmentsW:Int = 16, segmentsH:Int = 12, yUp:Bool = true)
  {
    super();
    this.yUp = yUp;
    columns = Std.int(Math.max(3, segmentsW));
    rows = Std.int(Math.max(2, segmentsH));
    @:bypassAccessor this.radius = radius;
  }

  override function draw():Void
  {
    surface(columns, rows, function(u, v) {
      var ring:Float = Math.sin(v * Math.PI);
      var x:Float = ring * Math.cos(u * Math.PI * 2);
      var y:Float = Math.cos(v * Math.PI);
      var z:Float = ring * Math.sin(u * Math.PI * 2);
      return stand(x * radius, y * radius, z * radius, x, y, z, u, v);
    });
  }

  function set_radius(value:Float):Float
  {
    radius = value;
    changed();
    return value;
  }
}

@:keep
class CylinderGeometry extends Geometry
{
  public var topRadius(default, set):Float;
  public var bottomRadius(default, set):Float;
  public var height(default, set):Float;

  var columns:Int;
  var topClosed:Bool;
  var bottomClosed:Bool;
  var surfaceClosed:Bool;

  public function new(topRadius:Float = 50, bottomRadius:Float = 50, height:Float = 100, segmentsW:Int = 16, segmentsH:Int = 1, topClosed:Bool = true,
      bottomClosed:Bool = true, surfaceClosed:Bool = true, yUp:Bool = true)
  {
    super();
    this.yUp = yUp;
    this.topClosed = topClosed;
    this.bottomClosed = bottomClosed;
    this.surfaceClosed = surfaceClosed;
    columns = Std.int(Math.max(3, segmentsW));
    @:bypassAccessor this.topRadius = topRadius;
    @:bypassAccessor this.bottomRadius = bottomRadius;
    @:bypassAccessor this.height = height;
  }

  override function draw():Void
  {
    if (topClosed && topRadius > 0) disc(topRadius, height / 2, 1, columns, true);
    if (bottomClosed && bottomRadius > 0) disc(bottomRadius, -height / 2, -1, columns, false);
    if (!surfaceClosed) return;
    var slope:Float = bottomRadius - topRadius;
    var length:Float = Math.sqrt(slope * slope + height * height);
    var out:Float = length > 0 ? height / length : 1;
    var up:Float = length > 0 ? slope / length : 0;
    surface(columns, 1, function(u, v) {
      var radius:Float = topRadius + slope * v;
      var cos:Float = Math.cos(u * Math.PI * 2);
      var sin:Float = Math.sin(u * Math.PI * 2);
      return stand(radius * cos, height * (0.5 - v), radius * sin, out * cos, up, out * sin, u, v);
    });
  }

  function set_topRadius(value:Float):Float
  {
    topRadius = value;
    changed();
    return value;
  }

  function set_bottomRadius(value:Float):Float
  {
    bottomRadius = value;
    changed();
    return value;
  }

  function set_height(value:Float):Float
  {
    height = value;
    changed();
    return value;
  }
}

@:keep
class ConeGeometry extends CylinderGeometry
{
  public function new(radius:Float = 50, height:Float = 100, segmentsW:Int = 16, segmentsH:Int = 1, closed:Bool = true, yUp:Bool = true)
    super(0, radius, height, segmentsW, segmentsH, false, closed, true, yUp);
}

@:keep
class RegularPolygonGeometry extends CylinderGeometry
{
  public function new(radius:Float = 100, sides:Int = 16, yUp:Bool = true)
    super(radius, 0, 0, sides, 1, true, false, false, yUp);
}

@:keep
class TorusGeometry extends Geometry
{
  var radius:Float;
  var tube:Float;
  var columns:Int;
  var rows:Int;

  public function new(radius:Float = 50, tubeRadius:Float = 50, segmentsR:Int = 16, segmentsT:Int = 8, yUp:Bool = true)
  {
    super();
    this.yUp = yUp;
    this.radius = radius;
    tube = tubeRadius;
    columns = Std.int(Math.max(3, segmentsR));
    rows = Std.int(Math.max(3, segmentsT));
  }

  override function draw():Void
  {
    surface(columns, rows, function(u, v) {
      var out:Float = Math.cos(v * Math.PI * 2);
      var up:Float = Math.sin(v * Math.PI * 2);
      var cos:Float = Math.cos(u * Math.PI * 2);
      var sin:Float = Math.sin(u * Math.PI * 2);
      var ring:Float = radius + tube * out;
      return stand(ring * cos, tube * up, ring * sin, out * cos, up, out * sin, u, v);
    });
  }
}

@:keep
class CapsuleGeometry extends Geometry
{
  var radius:Float;
  var height:Float;
  var columns:Int;
  var rows:Int;

  public function new(radius:Float = 50, height:Float = 100, segmentsW:Int = 16, segmentsH:Int = 15, yUp:Bool = true)
  {
    super();
    this.yUp = yUp;
    this.radius = radius;
    this.height = height;
    columns = Std.int(Math.max(3, segmentsW));
    rows = Std.int(Math.max(3, segmentsH)) | 1; // impar: la fila del medio es el costado
  }

  override function draw():Void
  {
    surface(columns, rows, function(u, v) {
      var up:Float = Math.cos(v * Math.PI);
      var ring:Float = Math.sin(v * Math.PI);
      var cos:Float = Math.cos(u * Math.PI * 2);
      var sin:Float = Math.sin(u * Math.PI * 2);
      return stand(radius * ring * cos, radius * up + (v < 0.5 ? height / 2 : -height / 2), radius * ring * sin, ring * cos, up, ring * sin, u, v);
    });
  }
}

/**
 * Un lado del cielo, visto desde adentro: derecha, izquierda, arriba, abajo, adelante y atrás.
 */
class SkyGeometry extends Geometry
{
  var side:Int;

  public function new(side:Int)
  {
    super();
    this.side = side;
  }

  override function draw():Void
  {
    surface(1, 1, function(u, v) {
      var a:Float = u * 2 - 1;
      var b:Float = 1 - v * 2;
      return switch (side)
      {
        case 0: [1, b, -a, -1, 0, 0, u, v];
        case 1: [-1, b, a, 1, 0, 0, u, v];
        case 2: [a, 1, -b, 0, -1, 0, u, v];
        case 3: [a, -1, b, 0, 1, 0, u, v];
        case 4: [a, b, 1, 0, 0, -1, u, v];
        default: [-a, b, -1, 0, 0, 1, u, v];
      };
    });
  }
}
#end
