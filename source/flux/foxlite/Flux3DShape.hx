package flux.foxlite;

#if FEATURE_FOXLITE
import foxlite.material.FoxMaterial;
import foxlite.mesh.FoxMesh;

/**
 * Flux: las formas que no trae FoxLite: esfera, cilindro, cono, dona y cápsula. Todas son un perfil que da una vuelta
 * alrededor del eje Y.
 */
class Flux3DShape extends FoxMesh
{
  /**
   * Las formas de `make3DShape`, con sus nombres.
   */
  public static final NAMES:Map<String, String> = [
    'sphere' => 'sphere', 'esfera' => 'sphere', 'ball' => 'sphere', 'pelota' => 'sphere',
    'cylinder' => 'cylinder', 'cilindro' => 'cylinder',
    'cone' => 'cone', 'cono' => 'cone',
    'torus' => 'torus', 'donut' => 'torus', 'dona' => 'torus',
    'capsule' => 'capsule', 'capsula' => 'capsule', 'cápsula' => 'capsule'
  ];

  public var kind(default, null):String;

  /**
   * @param kind Uno de `NAMES`.
   * @param width Cuánto mide de ancho (el diámetro).
   * @param height Cuánto mide de alto. En la dona, cuánto mide de grueso.
   * @param sides Cuántos lados tiene la vuelta.
   */
  public function new(kind:String, width:Float, height:Float, sides:Int, material:FoxMaterial)
  {
    super();
    this.kind = kind;
    this.material = material;
    sides = Std.int(Math.max(3, Math.min(128, sides)));
    var rings:Int = Std.int(Math.max(2, sides / 2));
    var radius:Float = width / 2;
    var half:Float = height / 2;

    // El perfil: distancia al eje, altura y hacia dónde mira (hacia afuera y hacia arriba).
    var profile:Array<Array<Float>> = [];
    switch (kind)
    {
      case 'cylinder':
        profile = [[0, -half, 0, -1], [radius, -half, 0, -1], [radius, -half, 1, 0], [radius, half, 1, 0], [radius, half, 0, 1], [0, half, 0, 1]];
      case 'cone':
        var slope:Float = Math.sqrt(radius * radius + height * height);
        var out:Float = slope > 0 ? height / slope : 1;
        var up:Float = slope > 0 ? radius / slope : 0;
        profile = [[0, -half, 0, -1], [radius, -half, 0, -1], [radius, -half, out, up], [0, half, out, up]];
      case 'torus':
        var thick:Float = Math.min(half, radius / 2);
        for (i in 0...rings * 2 + 1)
        {
          var angle:Float = -Math.PI + Math.PI * i / rings;
          profile.push([radius - thick + Math.cos(angle) * thick, Math.sin(angle) * thick, Math.cos(angle), Math.sin(angle)]);
        }
      case 'capsule':
        var body:Float = Math.max(0, half - radius);
        for (i in 0...rings + 1)
        {
          var angle:Float = -Math.PI / 2 + Math.PI * i / rings;
          var at:Float = Math.sin(angle);
          if (i * 2 == rings) profile.push([radius, -body, 1, 0]);
          profile.push([Math.cos(angle) * radius, at * radius + (i * 2 >= rings ? body : -body), Math.cos(angle), at]);
        }
      default:
        for (i in 0...rings + 1)
        {
          var angle:Float = -Math.PI / 2 + Math.PI * i / rings;
          profile.push([Math.cos(angle) * radius, Math.sin(angle) * half, Math.cos(angle), Math.sin(angle)]);
        }
    }
    build(profile, sides);
  }

  function build(profile:Array<Array<Float>>, sides:Int):Void
  {
    var vertices:Array<Float> = [];
    var uvs:Array<Float> = [];
    var normals:Array<Float> = [];
    var indices:Array<Int> = [];
    for (row => point in profile)
    {
      for (side in 0...sides + 1)
      {
        var angle:Float = Math.PI * 2 * side / sides;
        var sin:Float = Math.sin(angle);
        var cos:Float = Math.cos(angle);
        vertices.push(point[0] * sin);
        vertices.push(point[1]);
        vertices.push(point[0] * cos);
        normals.push(point[2] * sin);
        normals.push(point[3]);
        normals.push(point[2] * cos);
        uvs.push(side / sides);
        uvs.push(1 - row / (profile.length - 1));
      }
    }
    for (row in 0...profile.length - 1)
    {
      // (Donde el perfil cambia de dirección hay dos filas en el mismo lugar: entre ellas no hay nada.)
      if (profile[row][0] == profile[row + 1][0] && profile[row][1] == profile[row + 1][1]) continue;
      for (side in 0...sides)
      {
        var a:Int = row * (sides + 1) + side;
        var b:Int = a + sides + 1;
        for (index in [a, a + 1, b + 1, a, b + 1, b])
          indices.push(index);
      }
    }
    setArrays(vertices, uvs, indices, material, normals);
    calculateBounds(vertices);
  }
}
#end
