package flux3drtx.notes;

import flux3drtx.math.RtxMat4;
import flux3drtx.model.RtxMaterial;
import flux3drtx.model.RtxMesh;
import flux3drtx.model.RtxMeshBuilder;
import flux3drtx.scene.RtxCamera;
import flux3drtx.scene.RtxLight;
import flux3drtx.scene.RtxModel;
import flux3drtx.scene.RtxNode;
import haxe.ds.Vector;

/**
 * Las notas en 3D. En cada cuadro se le dice dónde está cada una, y él arma los objetos:
 *
 * ```haxe
 * field.begin();
 * field.receptor(look, place, 0, 0);
 * field.note(look, place);
 * field.end(elapsed);
 * ```
 *
 * Los lugares van en píxeles del juego. Es un grupo de la escena como cualquier otro: se puede mover, girar (`angleX = -50` lo acuesta como
 * una pista) o poner adentro de un escenario.
 */
class RtxNoteField extends RtxNode
{
  /**
   * El tamaño de la pantalla del juego. El centro de la pantalla es el centro del grupo.
   */
  public var screenWidth:Float = 1280;

  public var screenHeight:Float = 720;

  /**
   * Cuántos metros mide un píxel.
   */
  public var pixelSize:Float = 0.01;

  /**
   * Cuán gruesas son las notas (1 es lo normal).
   */
  public var thickness:Float = 1;

  /**
   * Las chispas al acertar.
   */
  public var sparks:Bool = true;

  /**
   * Si los receptores alumbran lo que tienen cerca al acertar.
   */
  public var lamps:Bool = true;

  /**
   * Desde dónde se miran, en las medidas del grupo (ver `lookFrom`).
   */
  public var eyeX(default, null):Float = 0;

  public var eyeY(default, null):Float = 0;
  public var eyeZ(default, null):Float = 10;

  /**
   * Cuántos receptores se dibujaron, y cuántas notas y colas.
   */
  public var receptors(default, null):Int = 0;

  public var notes(default, null):Int = 0;
  public var holds(default, null):Int = 0;

  final pool:Array<RtxNoteModel> = [];
  var used:Int = 0;
  final lights:Array<RtxLight> = [];
  var usedLights:Int = 0;

  final solidTrails:RtxNoteTrails;
  final ghostTrails:RtxNoteTrails;
  final flares:RtxNoteSparks;

  public function new(?name:String)
  {
    super(name == null ? 'notas' : name);
    solidTrails = add(new RtxNoteTrails(false));
    ghostTrails = add(new RtxNoteTrails(true));
    flares = add(new RtxNoteSparks());
  }

  /**
   * De un punto del juego a uno del grupo.
   */
  public inline function fieldX(x:Float):Float
    return (x - screenWidth / 2) * pixelSize;

  public inline function fieldY(y:Float):Float
    return (screenHeight / 2 - y) * pixelSize;

  static final BACK:RtxMat4 = new RtxMat4();

  /**
   * Le dice dónde están los ojos, para que lo que va atrás de otra cosa no se corra de su lugar por la perspectiva.
   */
  public function lookFrom(camera:RtxCamera):Void
  {
    var eye:Vector<Float> = camera.world.m;
    BACK.invert(world);
    eyeX = BACK.pointX(eye[12], eye[13], eye[14]);
    eyeY = BACK.pointY(eye[12], eye[13], eye[14]);
    eyeZ = BACK.pointZ(eye[12], eye[13], eye[14]);
  }

  /**
   * Empieza un cuadro nuevo.
   */
  public function begin():Void
  {
    used = usedLights = 0;
    receptors = notes = holds = 0;
    solidTrails.begin();
    ghostTrails.begin();
  }

  /**
   * Un receptor (la flecha gris donde caen las notas).
   * @param pressed Cuán apretado está, de 0 a 1.
   * @param lit Cuán prendido está por una nota recién acertada, de 0 a 1.
   */
  public function receptor(look:RtxNoteLook, place:RtxNotePlace, pressed:Float = 0, lit:Float = 0):Void
  {
    if (place.alpha <= 0.004 || look.receptor == null) return;
    receptors++;
    var own:Bool = look.receptorTexture == null;
    var tall:Float = look.size * Math.abs(place.scaleY);
    var sink:Float = (pressed * 0.08 - lit * 0.05) * tall;
    var grow:Float = 1 - pressed * 0.04 + lit * 0.06;
    var model:RtxNoteModel = take(look.receptor, look.receptorTexture);
    put(model, look, place, -sink, grow);
    var material:RtxMaterial = model.material;
    var tint:Float = Math.min(1, pressed * 0.65 + lit);
    material.setColor(RtxNoteShapes.mix(own ? look.metal : 0xFFFFFF, look.color, own ? tint : tint * 0.6) & 0xFFFFFF, place.alpha);
    material.roughness = own ? 0.3 : 0.45;
    material.metal = own ? 0.55 * (1 - tint) : 0;
    material.setLight(look.color, look.shine * 0.4 + pressed * 0.2 + lit * (own ? 0.9 : 0.45));
    finish(material, place);
    if (look.button != null)
    {
      var button:RtxNoteModel = take(look.button, null);
      put(button, look, place, -sink, grow);
      material = button.material;
      material.setColor(RtxNoteShapes.mix(0x14181C, look.color, pressed * 0.35 + lit * 0.4) & 0xFFFFFF, place.alpha);
      material.roughness = 0.35;
      material.metal = 0;
      material.setLight(look.color, pressed * 0.3 + lit * 1.5);
      finish(material, place);
    }
    if (lamps && lit > 0.03 && usedLights < 8)
    {
      var lamp:RtxLight = usedLights < lights.length ? lights[usedLights] : null;
      if (lamp == null) lights.push(lamp = add(new RtxLight(0xFFFFFF, 1, 4)));
      usedLights++;
      lamp.visible = true;
      lamp.setColor(look.color);
      lamp.power = lit * 2.4 * place.alpha;
      lamp.range = 4.5;
      lamp.setPosition(fieldX(place.x), fieldY(place.y), (place.z + tall * 0.7) * pixelSize);
    }
  }

  /**
   * Una nota.
   */
  public function note(look:RtxNoteLook, place:RtxNotePlace):Void
  {
    if (place.alpha <= 0.004 || look.note == null) return;
    notes++;
    var model:RtxNoteModel = take(look.note, look.noteTexture);
    put(model, look, place, 0, 1);
    var material:RtxMaterial = model.material;
    material.setColor(0xFFFFFF, place.alpha);
    material.roughness = look.roughness;
    material.metal = 0;
    material.setLight(look.color, look.shine);
    finish(material, place);
  }

  /**
   * La cola de una nota larga, o cualquier línea que siga un camino.
   * @param path Por dónde pasa. La transparencia y el ancho salen de cada punto (`alpha`, `scaleX`), y `angleY` la tuerce.
   * @param count Cuántos puntos de la lista se usan.
   * @param width Cuántos píxeles mide de ancho.
   * @param active Cuánto se prende, porque alguien la está manteniendo.
   */
  public function hold(look:RtxNoteLook, path:Array<RtxNotePlace>, count:Int, width:Float, active:Float = 0):Void
  {
    if (count < 2) return;
    var lowest:Float = 1;
    var highest:Float = 0;
    for (i in 0...count)
    {
      if (path[i].alpha < lowest) lowest = path[i].alpha;
      if (path[i].alpha > highest) highest = path[i].alpha;
    }
    if (highest <= 0.004) return;
    holds++;
    (lowest > 0.99 ? solidTrails : ghostTrails).trail(this, look, path, count, width, active);
  }

  /**
   * Las chispas de una nota acertada.
   * @param power 1 es un `sick`.
   */
  public function hit(look:RtxNoteLook, place:RtxNotePlace, power:Float = 1):Void
  {
    if (sparks) flares.burst(fieldX(place.x), fieldY(place.y), place.z * pixelSize, look.color, look.size * pixelSize * place.scaleX, power * place.alpha);
  }

  /**
   * Las chispitas de una nota larga mientras se mantiene. Hay que llamarla en cada cuadro.
   */
  public function grind(look:RtxNoteLook, place:RtxNotePlace, elapsed:Float):Void
  {
    if (sparks) flares.grind(fieldX(place.x), fieldY(place.y), place.z * pixelSize, look.color, look.size * pixelSize * place.scaleX, elapsed);
  }

  /**
   * Termina el cuadro: esconde lo que sobró y mueve las chispas.
   */
  public function end(elapsed:Float):Void
  {
    for (i in used...pool.length) pool[i].visible = false;
    for (i in usedLights...lights.length) lights[i].visible = false;
    solidTrails.end();
    ghostTrails.end();
    flares.advance(elapsed);
  }

  /**
   * Saca las chispas que quedaron (al empezar de nuevo una canción).
   */
  public function calm():Void
    flares.calm();

  function take(mesh:RtxMesh, texture:Null<flux3drtx.model.RtxTexture>):RtxNoteModel
  {
    var model:RtxNoteModel = used < pool.length ? pool[used] : null;
    if (model == null)
    {
      model = add(new RtxNoteModel());
      pool.push(model);
    }
    used++;
    model.visible = true;
    model.mesh = mesh;
    model.material.texture = texture;
    return model;
  }

  function put(model:RtxNoteModel, look:RtxNoteLook, place:RtxNotePlace, forward:Float, grow:Float):Void
  {
    var size:Float = look.size * pixelSize * grow;
    model.set(fieldX(place.x), fieldY(place.y), (place.z + forward) * pixelSize, place, look.turn, size, size * thickness);
  }

  function finish(material:RtxMaterial, place:RtxNotePlace):Void
  {
    material.blend = place.alpha < 0.99 ? MIX : NONE;
    if (place.glow <= 0) return;
    // (se tapa de un solo color: el suyo se apaga y ese se prende)
    var glow:Float = place.glow > 1 ? 1 : place.glow;
    material.red *= 1 - glow;
    material.green *= 1 - glow;
    material.blue *= 1 - glow;
    if (glow > 0.5) material.setLight(place.glowColor, glow * 0.9);
  }
}

/**
 * Una nota o un receptor.
 */
class RtxNoteModel extends RtxModel
{
  final local:RtxMat4 = new RtxMat4();

  public function new()
  {
    super();
    shadow = false;
    material.oneLayer = true;
  }

  public function set(x:Float, y:Float, z:Float, place:RtxNotePlace, turn:Float, size:Float, depth:Float):Void
  {
    // El giro: primero el de la forma, después Z, Y y X (como en NotITG y FunkinModchart, con la Y para el otro lado)
    var m:Vector<Float> = local.m;
    var a:Float = -place.angleX * Math.PI / 180;
    var b:Float = place.angleY * Math.PI / 180;
    var c:Float = -(place.angleZ + turn) * Math.PI / 180;
    var cx:Float = Math.cos(a);
    var sx:Float = Math.sin(a);
    var cy:Float = Math.cos(b);
    var sy:Float = Math.sin(b);
    var cz:Float = Math.cos(c);
    var sz:Float = Math.sin(c);
    m[0] = cy * cz * size;
    m[1] = (cx * sz + sx * sy * cz) * size;
    m[2] = (sx * sz - cx * sy * cz) * size;
    m[4] = -cy * sz * size;
    m[5] = (cx * cz - sx * sy * sz) * size;
    m[6] = (sx * cz + cx * sy * sz) * size;
    m[8] = sy * depth;
    m[9] = -sx * cy * depth;
    m[10] = cx * cy * depth;
    var skewX:Float = place.skewX == 0 ? 0 : -Math.tan(place.skewX * Math.PI / 180);
    var skewY:Float = place.skewY == 0 ? 0 : -Math.tan(place.skewY * Math.PI / 180);
    var deep:Float = Math.sqrt(Math.abs(place.scaleX * place.scaleY));
    for (i in 0...3)
    {
      var px:Float = m[i * 4];
      var py:Float = m[i * 4 + 1];
      m[i * 4] = (px + skewX * py) * place.scaleX;
      m[i * 4 + 1] = (py + skewY * px) * place.scaleY;
      m[i * 4 + 2] *= deep;
    }
    m[12] = x;
    m[13] = y;
    m[14] = z;
    this.x = x;
    this.y = y;
    this.z = z;
  }

  override public function place(?from:RtxMat4):Void
  {
    if (from == null) world.copyFrom(local);
    else
      world.multiply(from, local);
  }
}

/**
 * Las colas de las notas largas: todas juntas en un solo objeto, que se arma de nuevo en cada cuadro.
 */
class RtxNoteTrails extends RtxModel
{
  /**
   * El corte de una cola: de un borde al otro por adelante, y vuelve por atrás. De cada punto: dónde está (de -1 a 1), su altura, para dónde
   * mira y de qué color es (0 oscuro, 1 el de la nota, 2 más claro).
   */
  static final SECTION:Array<Array<Float>> = [
    [-1, 0, -1, 0, 0], [-0.92, 0.55, -0.75, 0.66, 0], [-0.78, 0.8, -0.35, 0.94, 0], [-0.74, 0.8, -0.5, 0.87, 1], [-0.45, 1.15, -0.25, 0.97, 1],
    [0, 1.25, 0, 1, 2], [0.45, 1.15, 0.25, 0.97, 1], [0.74, 0.8, 0.5, 0.87, 1], [0.78, 0.8, 0.35, 0.94, 0], [0.92, 0.55, 0.75, 0.66, 0], [1, 0, 1, 0, 0],
    [0.7, -0.6, 0.4, -0.92, 0], [-0.7, -0.6, -0.4, -0.92, 0]
  ];

  final builder:RtxMeshBuilder = new RtxMeshBuilder(2048, 8192);

  // los puntos de la cola que se está armando: x, y, z, ancho, transparencia, torcido, brillo y su color
  var line:Array<Float> = [];
  var count:Int = 0;

  // Cuánto más atrás van
  var under:Float = 0;

  static inline final FIELDS:Int = 8;

  public function new(ghost:Bool)
  {
    super(RtxMesh.empty());
    name = ghost ? 'colas transparentes' : 'colas';
    shadow = false;
    material.roughness = 0.35;
    material.oneLayer = ghost;
    material.blend = ghost ? MIX : NONE;
    material.setLight(0xFFFFFF, 0);
  }

  public function begin():Void
    builder.clear();

  public function end():Void
  {
    visible = builder.indexCount > 0;
    if (visible) builder.send(mesh);
  }

  function push(field:RtxNoteField, x:Float, y:Float, z:Float, width:Float, alpha:Float, twist:Float, glow:Float, color:Int):Void
  {
    // un poco más atrás que las notas, derecho para donde se mira: así pasa por abajo del receptor y se ve en el mismo lugar
    var dx:Float = x - field.eyeX;
    var dy:Float = y - field.eyeY;
    var dz:Float = z - field.eyeZ;
    var far:Float = Math.sqrt(dx * dx + dy * dy + dz * dz);
    if (far > 0.001)
    {
      far = under / far;
      x += dx * far;
      y += dy * far;
      z += dz * far;
      width *= 1 + far;
    }
    var at:Int = count++ * FIELDS;
    line[at] = x;
    line[at + 1] = y;
    line[at + 2] = z;
    line[at + 3] = width;
    line[at + 4] = alpha;
    line[at + 5] = twist;
    line[at + 6] = glow;
    line[at + 7] = color;
  }

  public function trail(field:RtxNoteField, look:RtxNoteLook, path:Array<RtxNotePlace>, points:Int, width:Float, active:Float):Void
  {
    var pixel:Float = field.pixelSize;
    under = width * 0.45 * pixel;
    count = 0;
    // cuánto mide
    var total:Float = 0;
    for (i in 1...points) total += distance(path[i - 1], path[i]);
    if (total < 0.5) return;
    var half:Float = width / 2;
    // el final es redondo: los últimos píxeles se van afinando
    var tip:Float = Math.min(half * Math.abs(path[points - 1].scaleX), total * 0.5);
    var gone:Float = 0;
    for (i in 0...points)
    {
      var p:RtxNotePlace = path[i];
      if (i > 0)
      {
        var before:RtxNotePlace = path[i - 1];
        var step:Float = distance(before, p);
        if (step < 0.01 && i < points - 1) continue;
        // (los pedazos donde se afina necesitan más puntos)
        var from:Float = total - gone;
        var to:Float = from - step;
        if (to < tip)
        {
          for (k in 0...6)
          {
            var left:Float = tip * (1 - Math.sin(k / 5 * Math.PI / 2));
            if (left >= from || left <= to || step <= 0) continue;
            var t:Float = (from - left) / step;
            between(field, before, p, t, half * round(left, tip), pixel);
          }
        }
        gone += step;
      }
      var left:Float = total - gone;
      push(field, field.fieldX(p.x), field.fieldY(p.y), p.z * pixel, half * Math.abs(p.scaleX) * (left < tip ? round(left, tip) : 1) * pixel, p.alpha, p.angleY, p.glow, p.glowColor);
    }
    if (count < 2) return;
    draw(look, active, half * pixel * 0.42 * field.thickness);
  }

  static inline function distance(a:RtxNotePlace, b:RtxNotePlace):Float
    return Math.sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y) + (a.z - b.z) * (a.z - b.z));

  static inline function round(left:Float, tip:Float):Float
    return tip <= 0 ? 0 : Math.sqrt(Math.max(0, 1 - (1 - left / tip) * (1 - left / tip)));

  function between(field:RtxNoteField, a:RtxNotePlace, b:RtxNotePlace, t:Float, width:Float, pixel:Float):Void
  {
    push(field, field.fieldX(a.x + (b.x - a.x) * t), field.fieldY(a.y + (b.y - a.y) * t), (a.z + (b.z - a.z) * t) * pixel,
      width * Math.abs(a.scaleX + (b.scaleX - a.scaleX) * t) * pixel, a.alpha + (b.alpha - a.alpha) * t, a.angleY + (b.angleY - a.angleY) * t,
      a.glow + (b.glow - a.glow) * t, a.glowColor);
  }

  function draw(look:RtxNoteLook, active:Float, high:Float):Void
  {
    var sides:Int = SECTION.length;
    var before:Int = -1;
    var body:Int = RtxNoteShapes.mix(look.color, look.light, active * 0.45);
    var colors:Array<Int> = [look.dark, body, RtxNoteShapes.mix(body, look.light, 0.35)];
    // para dónde va el camino, y su costado
    var sx:Float = 1;
    var sy:Float = 0;
    var sz:Float = 0;
    for (i in 0...count)
    {
      var at:Int = i * FIELDS;
      var a:Int = (i == 0 ? i : i - 1) * FIELDS;
      var b:Int = (i == count - 1 ? i : i + 1) * FIELDS;
      var dx:Float = line[b] - line[a];
      var dy:Float = line[b + 1] - line[a + 1];
      var dz:Float = line[b + 2] - line[a + 2];
      var length:Float = Math.sqrt(dx * dx + dy * dy + dz * dz);
      if (length > 1e-9)
      {
        dx /= length;
        dy /= length;
        dz /= length;
      }
      // el costado es perpendicular al camino y a la mirada. (Si el camino viene derecho a los ojos, queda el de antes.)
      var flat:Float = Math.sqrt(dx * dx + dy * dy);
      if (flat > 0.05)
      {
        var nx:Float = -dy / flat;
        var ny:Float = dx / flat;
        // (que no se dé vuelta de golpe)
        if (nx * sx + ny * sy < 0)
        {
          nx = -nx;
          ny = -ny;
        }
        sx = nx;
        sy = ny;
        sz = 0;
      }
      // para arriba de la cola: perpendicular a los dos
      var ux:Float = sy * dz - sz * dy;
      var uy:Float = sz * dx - sx * dz;
      var uz:Float = sx * dy - sy * dx;
      if (uz < 0)
      {
        ux = -ux;
        uy = -uy;
        uz = -uz;
      }
      var wx:Float = sx;
      var wy:Float = sy;
      var wz:Float = sz;
      var twist:Float = line[at + 5];
      if (twist != 0)
      {
        var c:Float = Math.cos(twist * Math.PI / 180);
        var s:Float = Math.sin(twist * Math.PI / 180);
        wx = sx * c + ux * s;
        wy = sy * c + uy * s;
        wz = sz * c + uz * s;
        ux = ux * c - sx * s;
        uy = uy * c - sy * s;
        uz = uz * c - sz * s;
      }
      var wide:Float = line[at + 3];
      var tall:Float = Math.min(high, Math.max(wide * 0.6, 0.002));
      var alpha:Int = Std.int(Math.max(0, Math.min(1, line[at + 4])) * 255) << 24;
      var glow:Float = Math.min(1, line[at + 6]);
      var start:Int = builder.vertexCount;
      for (point in SECTION)
      {
        var side:Float = point[0] * wide;
        var up:Float = point[1] * tall;
        var color:Int = colors[Std.int(point[4])];
        if (glow > 0) color = RtxNoteShapes.mix(color, Std.int(line[at + 7]), glow);
        builder.vertex(line[at] + wx * side + ux * up, line[at + 1] + wy * side + uy * up, line[at + 2] + wz * side + uz * up,
          wx * point[2] + ux * point[3], wy * point[2] + uy * point[3], wz * point[2] + uz * point[3], 0, 0, (color & 0xFFFFFF) | alpha);
      }
      if (before >= 0)
      {
        // (de qué lado quedan los triángulos depende de para dónde va el camino)
        var turned:Bool = (wx * dy - wy * dx) * (uz) + (wy * dz - wz * dy) * ux + (wz * dx - wx * dz) * uy > 0;
        for (k in 0...sides)
        {
          var next:Int = (k + 1) % sides;
          if (turned) builder.quad(before + k, before + next, start + next, start + k);
          else builder.quad(before + k, start + k, start + next, before + next);
        }
      }
      before = start;
    }
  }
}

/**
 * Las chispas: puntos de luz que salen volando, y un anillo que se abre.
 */
class RtxNoteSparks extends RtxModel
{
  static inline final MAX:Int = 220;

  final builder:RtxMeshBuilder = new RtxMeshBuilder(2048, 6144);
  final list:Array<Spark> = [];
  var seed:Int = 12345;
  var pending:Float = 0;

  public function new()
  {
    super(RtxMesh.empty());
    name = 'chispas';
    shadow = false;
    layer = 1;
    material.flat = true;
    material.blend = ADD;
    material.doubleSided = true;
    material.red = material.green = material.blue = 1.35;
    visible = false;
  }

  function random():Float
  {
    seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF;
    return ((seed >> 8) & 0xFFFF) / 0xFFFF;
  }

  function make(kind:Int, x:Float, y:Float, z:Float, color:Int, size:Float, life:Float):Spark
  {
    var spark:Spark = null;
    if (list.length >= MAX) spark = list.shift(); // (la más vieja)
    if (spark == null) spark = new Spark();
    list.push(spark);
    spark.kind = kind;
    spark.x = x;
    spark.y = y;
    spark.z = z;
    spark.vx = spark.vy = spark.vz = 0;
    spark.color = color;
    spark.size = size;
    spark.life = spark.total = life;
    return spark;
  }

  public function burst(x:Float, y:Float, z:Float, color:Int, size:Float, power:Float):Void
  {
    if (power <= 0.05) return;
    make(1, x, y, z + size * 0.12, color, size * (0.8 + 0.35 * power), 0.3);
    make(2, x, y, z + size * 0.2, color, size * 0.85 * power, 0.16);
    var count:Int = Std.int(6 + 12 * power);
    for (i in 0...count)
    {
      var a:Float = (i + random()) / count * Math.PI * 2;
      var fast:Float = size * (2.2 + 4.2 * random()) * (0.6 + 0.4 * power);
      var spark:Spark = make(0, x + Math.cos(a) * size * 0.46, y + Math.sin(a) * size * 0.46, z + size * 0.15, RtxNoteShapes.mix(color, 0xFFFFFF, random() * 0.6),
        size * (0.04 + 0.045 * random()), 0.26 + 0.3 * random());
      spark.vx = Math.cos(a) * fast;
      spark.vy = Math.sin(a) * fast + size;
      spark.vz = size * (random() * 3 - 0.5);
    }
  }

  public function grind(x:Float, y:Float, z:Float, color:Int, size:Float, elapsed:Float):Void
  {
    pending += elapsed * 45;
    while (pending >= 1)
    {
      pending--;
      var a:Float = random() * Math.PI * 2;
      var fast:Float = size * (1.6 + 3.2 * random());
      var spark:Spark = make(0, x + Math.cos(a) * size * 0.15, y + Math.sin(a) * size * 0.15, z + size * 0.15, RtxNoteShapes.mix(color, 0xFFFFFF, 0.3 + random() * 0.5),
        size * (0.035 + 0.035 * random()), 0.2 + 0.2 * random());
      spark.vx = Math.cos(a) * fast;
      spark.vy = Math.sin(a) * fast + size * 0.8;
      spark.vz = size * random() * 2;
    }
  }

  public function calm():Void
  {
    list.resize(0);
    visible = false;
  }

  public function advance(elapsed:Float):Void
  {
    var i:Int = 0;
    while (i < list.length)
    {
      var spark:Spark = list[i];
      spark.life -= elapsed;
      if (spark.life <= 0)
      {
        list.splice(i, 1);
        continue;
      }
      spark.x += spark.vx * elapsed;
      spark.y += spark.vy * elapsed;
      spark.z += spark.vz * elapsed;
      if (spark.kind == 0)
      {
        var slow:Float = Math.exp(-3.2 * elapsed);
        spark.vx *= slow;
        spark.vy = spark.vy * slow - spark.size * 95 * elapsed;
        spark.vz *= slow;
      }
      i++;
    }
    visible = list.length > 0;
    if (!visible) return;
    builder.clear();
    for (spark in list)
    {
      var left:Float = spark.life / spark.total;
      switch (spark.kind)
      {
        case 1: ring(spark, 1 - left);
        case 2: glow(spark, left);
        default: streak(spark, left);
      }
    }
    builder.send(mesh);
  }

  inline function point(x:Float, y:Float, z:Float, color:Int, power:Float):Int
    return builder.vertex(x, y, z, 0, 0, 1, 0, 0, (color & 0xFFFFFF) | (Std.int(Math.max(0, Math.min(1, power)) * 255) << 24));

  /**
   * Una chispa: una gota de luz estirada para el lado donde va.
   */
  function streak(spark:Spark, left:Float):Void
  {
    var speed:Float = Math.sqrt(spark.vx * spark.vx + spark.vy * spark.vy);
    var dx:Float = speed > 1e-6 ? spark.vx / speed : 0;
    var dy:Float = speed > 1e-6 ? spark.vy / speed : 1;
    var wide:Float = spark.size * (0.35 + 0.65 * left);
    var tail:Float = wide * 1.4 + speed * 0.075;
    var power:Float = Math.min(1, left * 1.8);
    var front:Int = point(spark.x + dx * wide, spark.y + dy * wide, spark.z, spark.color, power * 0.4);
    var a:Int = point(spark.x - dy * wide * 0.6, spark.y + dx * wide * 0.6, spark.z, spark.color, power * 0.5);
    var b:Int = point(spark.x + dy * wide * 0.6, spark.y - dx * wide * 0.6, spark.z, spark.color, power * 0.5);
    var middle:Int = point(spark.x, spark.y, spark.z, 0xFFFFFF, power);
    var back:Int = point(spark.x - dx * tail, spark.y - dy * tail, spark.z - spark.vz * 0.03, spark.color, 0);
    builder.triangle(front, a, middle);
    builder.triangle(front, middle, b);
    builder.triangle(a, back, middle);
    builder.triangle(b, middle, back);
  }

  function ring(spark:Spark, done:Float):Void
  {
    var open:Float = 1 - (1 - done) * (1 - done);
    var radius:Float = spark.size * (0.5 + 0.6 * open);
    var wide:Float = spark.size * 0.13 * (1 - done) + 0.004;
    var power:Float = (1 - done) * (1 - done) * 0.7;
    var start:Int = builder.vertexCount;
    for (i in 0...28)
    {
      var a:Float = i / 28 * Math.PI * 2;
      var c:Float = Math.cos(a);
      var s:Float = Math.sin(a);
      point(spark.x + c * (radius - wide), spark.y + s * (radius - wide), spark.z, spark.color, 0);
      point(spark.x + c * radius, spark.y + s * radius, spark.z, spark.color, power);
      point(spark.x + c * (radius + wide * 0.5), spark.y + s * (radius + wide * 0.5), spark.z, spark.color, 0);
      var next:Int = start + (i + 1) % 28 * 3;
      var at:Int = start + i * 3;
      builder.quad(at, at + 1, next + 1, next);
      builder.quad(at + 1, at + 2, next + 2, next + 1);
    }
  }

  function glow(spark:Spark, left:Float):Void
  {
    var radius:Float = spark.size * (0.7 + 0.3 * (1 - left));
    var middle:Int = point(spark.x, spark.y, spark.z, RtxNoteShapes.mix(spark.color, 0xFFFFFF, 0.35), left * left * 0.38);
    for (i in 0...20)
    {
      var a:Float = i / 20 * Math.PI * 2;
      point(spark.x + Math.cos(a) * radius, spark.y + Math.sin(a) * radius, spark.z, spark.color, 0);
      builder.triangle(middle, middle + 1 + i, middle + 1 + (i + 1) % 20);
    }
  }
}

private class Spark
{
  public var kind:Int = 0;
  public var x:Float = 0;
  public var y:Float = 0;
  public var z:Float = 0;
  public var vx:Float = 0;
  public var vy:Float = 0;
  public var vz:Float = 0;
  public var color:Int = 0;
  public var size:Float = 0;
  public var life:Float = 0;
  public var total:Float = 1;

  public function new() {}
}
