package flux3drtx.notes;

import flux3drtx.model.RtxMesh;
import flux3drtx.model.RtxMeshBuilder;
import flux3drtx.model.RtxOutline;

/**
 * Las formas de las notas en 3D: la flecha, el círculo... Miden 1 de alto y apuntan para arriba.
 */
class RtxNoteShapes
{
  static final made:Map<String, RtxMesh> = new Map();

  /**
   * En cuántas partes se divide cada esquina redondeada.
   */
  static inline final STEPS:Int = 5;

  /**
   * Las formas que hay.
   */
  public static final NAMES:Array<String> = ['arrow', 'circle', 'square', 'diamond', 'star'];

  /**
   * Las esquinas de una forma, sin redondear, y cuánto se redondean.
   */
  static function corners(shape:String):{points:Array<Array<Float>>, radius:Float}
  {
    return switch (shape)
    {
      case 'circle':
        {points: [for (i in 0...24) [Math.cos(i * Math.PI / 12) * 0.43, Math.sin(i * Math.PI / 12) * 0.43]], radius: 0.4};
      case 'square':
        {points: [[-0.38, 0.38], [-0.38, -0.38], [0.38, -0.38], [0.38, 0.38]], radius: 0.1};
      case 'diamond':
        {points: [[0, 0.48], [-0.48, 0], [0, -0.48], [0.48, 0]], radius: 0.1};
      case 'star':
        {
          points: [
            for (i in 0...10)
            {
              var far:Float = i % 2 == 0 ? 0.5 : 0.24;
              var a:Float = Math.PI * (0.5 + i / 5);
              [Math.cos(a) * far, Math.sin(a) * far - 0.02];
            }
          ],
          radius: 0.06
        };
      default:
        {points: [[0, 0.46], [-0.47, 0.0], [-0.3, -0.17], [-0.155, -0.03], [-0.155, -0.44], [0.155, -0.44], [0.155, -0.03], [0.3, -0.17], [0.47, 0.0]], radius: 0.065};
    };
  }

  /**
   * El contorno redondeado, más grande o más chico que el original.
   */
  public static function outline(shape:String, grow:Float = 0):Array<Array<Float>>
  {
    var base = corners(shape);
    var turns:Array<Array<Float>> = base.points;
    var count:Int = turns.length;
    var radius:Array<Float> = [];
    for (i in 0...count)
    {
      var a:Array<Float> = turns[(i + count - 1) % count];
      var p:Array<Float> = turns[i];
      var b:Array<Float> = turns[(i + 1) % count];
      var bends:Float = (p[0] - a[0]) * (b[1] - p[1]) - (p[1] - a[1]) * (b[0] - p[0]);
      // (una esquina para afuera se abre cuando la forma crece, y una para adentro se cierra)
      radius.push(Math.max(base.radius + (bends > 0 ? grow : -grow), 0.012));
    }
    return RtxOutline.round(grow == 0 ? turns : RtxOutline.moved(turns, grow), base.radius, STEPS, radius);
  }

  /**
   * Una nota: el cuerpo de color, con los bordes redondeados y el centro más claro, y un borde oscuro.
   */
  public static function note(shape:String, body:Int, light:Int, dark:Int):RtxMesh
  {
    var key:String = 'note $shape $body $light $dark';
    var mesh:Null<RtxMesh> = made.get(key);
    if (mesh != null) return mesh;
    var builder:RtxMeshBuilder = new RtxMeshBuilder(1500, 7500);
    body |= 0xFF << 24;
    dark |= 0xFF << 24;
    // el borde oscuro
    var plate:Array<RtxRing> = [];
    round(plate, shape, 0.055, 0.05, -0.05, 0.022, dark, 3);
    builder.stack(plate);
    // el cuerpo, igual de los dos lados
    var inner:Int = mix(body, light, 0.45);
    var rings:Array<RtxRing> = [ring(shape, -0.062, 0.135, 1, inner), ring(shape, -0.05, 0.135, 1, body)];
    round(rings, shape, 0, 0.135, -0.135, 0.05, body, 4);
    rings.push(ring(shape, -0.05, -0.135, -1, body));
    rings.push(ring(shape, -0.062, -0.135, -1, inner));
    builder.stack(rings);
    mesh = builder.build();
    made.set(key, mesh);
    return mesh;
  }

  /**
   * El marco donde caen las notas. Es de un solo color, que se cambia con el del material.
   */
  public static function frame(shape:String):RtxMesh
  {
    var key:String = 'frame $shape';
    var mesh:Null<RtxMesh> = made.get(key);
    if (mesh != null) return mesh;
    var builder:RtxMeshBuilder = new RtxMeshBuilder(1500, 6000);
    var rings:Array<RtxRing> = [];
    // da toda la vuelta: por adelante de adentro para afuera, y por atrás de afuera para adentro
    var outer:Float = 0.06;
    var inner:Float = -0.032;
    var middle:Float = (outer + inner) / 2;
    var half:Float = (outer - inner) / 2;
    var steps:Int = 14;
    for (i in 0...steps + 1)
    {
      var a:Float = Math.PI * (1 - 2 * i / steps); // empieza por adentro
      rings.push(ring(shape, middle + Math.cos(a) * half, Math.sin(a) * 0.062, Math.sin(a), -1));
    }
    tube(builder, rings);
    mesh = builder.build();
    made.set(key, mesh);
    return mesh;
  }

  /**
   * El fondo del marco, que se prende al tocar una nota.
   */
  public static function button(shape:String):RtxMesh
  {
    var key:String = 'button $shape';
    var mesh:Null<RtxMesh> = made.get(key);
    if (mesh != null) return mesh;
    var builder:RtxMeshBuilder = new RtxMeshBuilder(600, 2400);
    var rings:Array<RtxRing> = [];
    round(rings, shape, 0, 0.012, -0.03, 0.01, -1, 2);
    builder.stack(rings);
    mesh = builder.build();
    made.set(key, mesh);
    return mesh;
  }

  static function ring(shape:String, grow:Float, z:Float, nz:Float, color:Int):RtxRing
    return new RtxRing([outline(shape, grow)], z, nz, color);

  /**
   * Una pared con los bordes redondeados, de adelante para atrás.
   */
  static function round(into:Array<RtxRing>, shape:String, grow:Float, front:Float, back:Float, radius:Float, color:Int, steps:Int):Void
  {
    for (side in 0...2)
    {
      for (i in 0...steps + 1)
      {
        var a:Float = Math.PI / 2 * (side == 0 ? 1 - i / steps : i / steps);
        var up:Float = Math.sin(a);
        var out:Float = Math.cos(a);
        var z:Float = side == 0 ? front - radius + up * radius : back + radius - up * radius;
        into.push(ring(shape, grow - radius + out * radius, z, side == 0 ? up : -up, color));
      }
    }
  }

  /**
   * Un marco: los contornos dan la vuelta y el último es el primero. Las normales salen de cada contorno, porque a la mitad miran para adentro.
   */
  static function tube(builder:RtxMeshBuilder, rings:Array<RtxRing>):Void
  {
    var facing:Array<Array<Float>> = RtxOutline.normals(rings[rings.length >> 1].loops[0]);
    var count:Int = facing.length;
    var before:Int = -1;
    for (i in 0...rings.length)
    {
      var ring:RtxRing = rings[i];
      var a:Float = Math.PI * (1 - 2 * i / (rings.length - 1));
      var start:Int = builder.vertexCount;
      for (k in 0...count)
      {
        var p:Array<Float> = ring.loops[0][k];
        builder.vertex(p[0], p[1], ring.z, facing[k][0] * Math.cos(a), facing[k][1] * Math.cos(a), Math.sin(a), ring.u(p[0]), ring.v(p[1]), ring.color);
      }
      if (before >= 0)
      {
        for (k in 0...count)
        {
          var next:Int = (k + 1) % count;
          builder.quad(before + k, start + k, start + next, before + next);
        }
      }
      before = start;
    }
  }

  /**
   * Un color entre dos.
   */
  public static function mix(a:Int, b:Int, amount:Float):Int
  {
    var out:Int = 0xFF << 24;
    for (shift in [0, 8, 16])
    {
      var from:Int = (a >> shift) & 255;
      var to:Int = (b >> shift) & 255;
      out |= Std.int(from + (to - from) * amount + 0.5) << shift;
    }
    return out;
  }
}
