package flux.foxlite;

#if FEATURE_FOXLITE
import foxlite.FoxModel;
import foxlite.FoxObject;
import foxlite.group.FoxObjectGroup;
import foxlite.physics.FoxPhysicsWorldBase;

/**
 * Flux: física simple para las escenas 3D: gravedad, un piso, y cajas y pelotas que chocan, rebotan y se frenan.
 *
 * No necesita ninguna librería, así que anda en todos lados (también en el celular). La idea de ponerle física a FoxLite es de
 * FoxPhysX (ZSolarDev, MIT: https://github.com/ZSolarDev/FoxPhysX), que usa PhysX y es mucho más completo, pero solo para Windows.
 *
 * Las cajas no se inclinan al chocar: chocan siempre derechas, aunque se las vea giradas.
 */
class Flux3DPhysics extends FoxPhysicsWorldBase
{
  /**
   * Cuánto acelera la caída, en unidades por segundo al cuadrado.
   */
  public var gravity:Float = 9.8;

  /**
   * La altura del piso, que no termina nunca. Con `null` no hay.
   */
  public var floor:Null<Float> = 0;

  public var bodies:Array<Flux3DBody> = [];

  /**
   * Cuando chocan dos (el segundo es `null` si es el piso).
   */
  public var onHit:(a:Flux3DBody, b:Null<Flux3DBody>, speed:Float) -> Void = null;

  static inline var STEP:Float = 1 / 120;

  var pending:Float = 0;

  public function new()
  {
    super();
  }

  public function bodyOf(object:FoxObject):Null<Flux3DBody>
  {
    for (body in bodies)
    {
      if (body.object == object) return body;
    }
    return null;
  }

  public function remove(body:Flux3DBody):Void
  {
    bodies.remove(body);
  }

  override public function update(dt:Float):Void
  {
    // (Después de un tirón no se recupera todo: iría cada vez más lento.)
    pending = Math.min(pending + dt, 0.1);
    bodies = bodies.filter(body -> !body.object.__destroyed);
    if (pending < STEP) return;
    for (body in bodies)
      body.grounded = false;
    while (pending >= STEP)
    {
      pending -= STEP;
      physicsStep(STEP);
    }
    if (onPhysicsUpdate != null) onPhysicsUpdate(dt);
  }

  override public function physicsStep(dt:Float):Void
  {
    for (body in bodies)
      body.move(dt, gravity);
    var count:Int = bodies.length;
    for (i in 0...count)
    {
      var a:Flux3DBody = bodies[i];
      for (j in i + 1...count)
        collide(a, bodies[j]);
      if (floor != null && a.mass > 0) hitFloor(a);
    }
  }

  function hitFloor(body:Flux3DBody):Void
  {
    var depth:Float = floor - (body.centerY() - body.halfY);
    if (depth <= 0) return;
    if (body.solid) body.object.y += depth;
    contact(body, null, 0, 1, 0);
  }

  // (Para no crear un objeto por cada choque.)
  var nx:Float = 0;
  var ny:Float = 0;
  var nz:Float = 0;
  var depth:Float = 0;

  function collide(a:Flux3DBody, b:Flux3DBody):Void
  {
    if (a.mass <= 0 && b.mass <= 0) return;
    if (!touching(a, b)) return;
    if (a.solid && b.solid)
    {
      var total:Float = a.inverse() + b.inverse();
      a.shift(nx * depth * a.inverse() / total, ny * depth * a.inverse() / total, nz * depth * a.inverse() / total);
      b.shift(-nx * depth * b.inverse() / total, -ny * depth * b.inverse() / total, -nz * depth * b.inverse() / total);
    }
    contact(a, b, nx, ny, nz);
  }

  /**
   * Si se tocan. Deja en `nx`, `ny`, `nz` para dónde hay que correr a `a`, y en `depth` cuánto.
   */
  function touching(a:Flux3DBody, b:Flux3DBody):Bool
  {
    var dx:Float = a.centerX() - b.centerX();
    var dy:Float = a.centerY() - b.centerY();
    var dz:Float = a.centerZ() - b.centerZ();
    if (Math.abs(dx) >= a.halfX + b.halfX || Math.abs(dy) >= a.halfY + b.halfY || Math.abs(dz) >= a.halfZ + b.halfZ) return false;

    if (a.round || b.round)
    {
      // Del punto de la caja que está más cerca de la pelota; entre dos pelotas, de un centro al otro.
      var x:Float = dx;
      var y:Float = dy;
      var z:Float = dz;
      var reach:Float = a.halfX + b.halfX;
      if (!a.round || !b.round)
      {
        var box:Flux3DBody = a.round ? b : a;
        x -= clamp(dx, box.halfX);
        y -= clamp(dy, box.halfY);
        z -= clamp(dz, box.halfZ);
        reach = a.round ? a.halfX : b.halfX;
      }
      var distance:Float = Math.sqrt(x * x + y * y + z * z);
      if (distance >= reach) return false;
      if (distance > 0.0001)
      {
        nx = x / distance;
        ny = y / distance;
        nz = z / distance;
        depth = reach - distance;
        return true;
      }
      // (El centro de la pelota quedó adentro: sale por el lado más cercano, como una caja.)
    }

    var overX:Float = a.halfX + b.halfX - Math.abs(dx);
    var overY:Float = a.halfY + b.halfY - Math.abs(dy);
    var overZ:Float = a.halfZ + b.halfZ - Math.abs(dz);
    nx = ny = nz = 0;
    if (overY <= overX && overY <= overZ)
    {
      ny = dy < 0 ? -1 : 1;
      depth = overY;
    }
    else if (overX <= overZ)
    {
      nx = dx < 0 ? -1 : 1;
      depth = overX;
    }
    else
    {
      nz = dz < 0 ? -1 : 1;
      depth = overZ;
    }
    return true;
  }

  static function clamp(value:Float, half:Float):Float
    return value < -half ? -half : (value > half ? half : value);

  /**
   * Rebota y frena. El vector va de `b` (o el piso) a `a`.
   */
  function contact(a:Flux3DBody, b:Null<Flux3DBody>, x:Float, y:Float, z:Float):Void
  {
    if (y > 0.5) a.grounded = true;
    if (y < -0.5 && b != null) b.grounded = true;

    var rx:Float = a.vx - (b == null ? 0 : b.vx);
    var ry:Float = a.vy - (b == null ? 0 : b.vy);
    var rz:Float = a.vz - (b == null ? 0 : b.vz);
    var speed:Float = -(rx * x + ry * y + rz * z); // cuánto se acercan
    var solid:Bool = a.solid && (b == null || b.solid);
    var strong:Bool = speed > 0.6;
    if (solid && speed > 0)
    {
      var inverse:Float = a.inverse() + (b == null ? 0 : b.inverse());
      // Los golpes muy suaves no rebotan: si no, nada se queda quieto.
      var bounce:Float = strong ? Math.max(a.bounce, b == null ? a.bounce : b.bounce) : 0;
      var push:Float = speed * (1 + bounce) / inverse;
      a.nudge(x * push, y * push, z * push);
      if (b != null) b.nudge(-x * push, -y * push, -z * push);

      // Lo que se mueve de costado se frena con el roce.
      var sx:Float = rx + x * speed;
      var sy:Float = ry + y * speed;
      var sz:Float = rz + z * speed;
      var slide:Float = Math.sqrt(sx * sx + sy * sy + sz * sz);
      if (slide > 0.0001)
      {
        var grip:Float = Math.sqrt(a.friction * (b == null ? a.friction : b.friction));
        // Una pelota rueda: casi no se frena.
        if (a.round || (b != null && b.round)) grip *= 0.05;
        var stop:Float = Math.min(grip * push, slide / inverse) / slide;
        a.nudge(-sx * stop, -sy * stop, -sz * stop);
        if (b != null) b.nudge(sx * stop, sy * stop, sz * stop);
      }
    }
    if (strong || !solid) tell(a, b, speed);
  }

  /**
   * Los que se están tocando ya avisaron: se avisa otra vez cuando se separan y vuelven a tocarse.
   */
  function tell(a:Flux3DBody, b:Null<Flux3DBody>, speed:Float):Void
  {
    if (a.wasTouching(b)) return;
    if (a.onHit != null) a.onHit(b);
    if (b != null && b.onHit != null) b.onHit(a);
    if (onHit != null) onHit(a, b, speed);
  }
}

/**
 * Flux: un objeto 3D con física.
 */
class Flux3DBody
{
  public var object(default, null):FoxObject;

  /**
   * El nombre con el que se creó.
   */
  public var tag:String = '';

  /**
   * Su velocidad, en unidades por segundo.
   */
  public var vx:Float = 0;

  public var vy:Float = 0;
  public var vz:Float = 0;

  /**
   * Cuánto gira, en grados por segundo.
   */
  public var spinX:Float = 0;

  public var spinY:Float = 0;
  public var spinZ:Float = 0;

  /**
   * Cuánto pesa. Con 0 no lo mueve nada: una pared, una plataforma.
   */
  public var mass:Float = 1;

  /**
   * Cuánto rebota, de 0 (nada) a 1 (vuelve igual de rápido).
   */
  public var bounce:Float = 0.3;

  /**
   * Cuánto lo frena el roce.
   */
  public var friction:Float = 0.6;

  /**
   * Cuánto le afecta la gravedad: con 0 flota.
   */
  public var weight:Float = 1;

  /**
   * Con `false` no frena a los demás, pero avisa cuando lo tocan (una zona, una moneda).
   */
  public var solid:Bool = true;

  /**
   * Si está apoyado en algo.
   */
  public var grounded:Bool = false;

  /**
   * Si es una pelota. Si no, es una caja.
   */
  public var round:Bool = false;

  /**
   * La mitad de lo que mide.
   */
  public var halfX:Float = 0.5;

  public var halfY:Float = 0.5;
  public var halfZ:Float = 0.5;

  /**
   * Dónde está su centro, desde la posición del objeto (un personaje la suele tener en los pies).
   */
  public var offsetX:Float = 0;

  public var offsetY:Float = 0;
  public var offsetZ:Float = 0;

  /**
   * Cuando choca con otro (`null` es el piso).
   */
  public var onHit:Null<Flux3DBody>->Void = null;

  var last:Array<{other:Null<Flux3DBody>, time:Float}> = [];
  var time:Float = 0;

  public function new(object:FoxObject)
  {
    this.object = object;
    var box:Array<Float> = [1e9, 1e9, 1e9, -1e9, -1e9, -1e9];
    measure(object, box, 0, 0, 0, 1, 1, 1, true);
    if (box[0] > box[3]) return; // no tiene mallas
    halfX = Math.max(0.01, (box[3] - box[0]) / 2);
    halfY = Math.max(0.01, (box[4] - box[1]) / 2);
    halfZ = Math.max(0.01, (box[5] - box[2]) / 2);
    offsetX = (box[3] + box[0]) / 2;
    offsetY = (box[4] + box[1]) / 2;
    offsetZ = (box[5] + box[2]) / 2;
  }

  /**
   * Lo que miden sus mallas, sin contar cuánto está girado.
   */
  static function measure(object:FoxObject, box:Array<Float>, x:Float, y:Float, z:Float, sx:Float, sy:Float, sz:Float, first:Bool):Void
  {
    if (!first)
    {
      x += object.x * sx;
      y += object.y * sy;
      z += object.z * sz;
    }
    sx *= object.scale.x;
    sy *= object.scale.y;
    sz *= object.scale.z;
    if (Std.isOfType(object, FoxModel))
    {
      for (mesh in (cast object : FoxModel).meshes)
      {
        if (mesh == null || mesh.bounds == null) continue;
        var center = mesh.bounds.center;
        var size = mesh.bounds.extents;
        var at:Array<Float> = [
          x + (center.x - size.x) * sx, x + (center.x + size.x) * sx, y + (center.y - size.y) * sy,
          y + (center.y + size.y) * sy, z + (center.z - size.z) * sz, z + (center.z + size.z) * sz
        ];
        for (axis in 0...3)
        {
          box[axis] = Math.min(box[axis], Math.min(at[axis * 2], at[axis * 2 + 1]));
          box[axis + 3] = Math.max(box[axis + 3], Math.max(at[axis * 2], at[axis * 2 + 1]));
        }
      }
    }
    if (Std.isOfType(object, FoxObjectGroup))
    {
      for (member in (cast object : FoxObjectGroup).members)
      {
        if (member != null) measure(member, box, x, y, z, sx, sy, sz, false);
      }
    }
  }

  /**
   * Una pelota de ese radio (sin nada: la que entra en lo que mide).
   */
  public function makeRound(?radius:Float):Void
  {
    round = true;
    halfX = halfY = halfZ = (radius != null && radius > 0) ? radius : Math.max(halfX, Math.max(halfY, halfZ));
  }

  /**
   * Un empujón: con más peso, lo mueve menos.
   */
  public function push(x:Float = 0, y:Float = 0, z:Float = 0):Void
  {
    nudge(x, y, z);
  }

  public function setVelocity(x:Float = 0, y:Float = 0, z:Float = 0):Void
  {
    vx = x;
    vy = y;
    vz = z;
  }

  public inline function inverse():Float
    return mass > 0 ? 1 / mass : 0;

  @:allow(flux.foxlite.Flux3DPhysics)
  function nudge(x:Float, y:Float, z:Float):Void
  {
    var by:Float = inverse();
    vx += x * by;
    vy += y * by;
    vz += z * by;
  }

  @:allow(flux.foxlite.Flux3DPhysics)
  function shift(x:Float, y:Float, z:Float):Void
  {
    object.x += x;
    object.y += y;
    object.z += z;
  }

  public inline function centerX():Float
    return object.x + offsetX;

  public inline function centerY():Float
    return object.y + offsetY;

  public inline function centerZ():Float
    return object.z + offsetZ;

  @:allow(flux.foxlite.Flux3DPhysics)
  function move(dt:Float, gravity:Float):Void
  {
    time += dt;
    // Uno con masa 0 también se puede mover solo, con su velocidad (una plataforma).
    if (mass > 0) vy -= gravity * weight * dt;
    if (vx != 0) object.x += vx * dt;
    if (vy != 0) object.y += vy * dt;
    if (vz != 0) object.z += vz * dt;
    var rad:Float = 180 / Math.PI * dt;
    if (round && grounded && mass > 0)
    {
      // Rueda hacia donde va.
      object.angleX = object.angleX + vz / halfX * rad;
      object.angleZ = object.angleZ - vx / halfX * rad;
    }
    if (spinX != 0) object.angleX = object.angleX + spinX * dt;
    if (spinY != 0) object.angleY = object.angleY + spinY * dt;
    if (spinZ != 0) object.angleZ = object.angleZ + spinZ * dt;
  }

  @:allow(flux.foxlite.Flux3DPhysics)
  function wasTouching(other:Null<Flux3DBody>):Bool
  {
    for (item in last)
    {
      if (item.other != other) continue;
      var recent:Bool = time - item.time < 0.1;
      item.time = time;
      return recent;
    }
    last.push({other: other, time: time});
    return false;
  }
}
#end
