package flux3drtx.scene;

import flux3drtx.model.RtxDeform;
import flux3drtx.scene.RtxAnimation;
import haxe.ds.Vector;

/**
 * Un modelo que viene de un archivo: todas sus partes, sus huesos y sus animaciones.
 */
class RtxActor extends RtxNode
{
  /**
   * Las animaciones que trae.
   */
  public var animations:Array<RtxAnimation> = [];

  /**
   * Las partes, en el orden del archivo.
   */
  public var parts:Array<RtxNode> = [];

  /**
   * Las cámaras y las luces que trae (las que se ponen en Blender).
   */
  public var cameras:Array<RtxCamera> = [];

  public var lights:Array<RtxLight> = [];

  /**
   * La animación que está haciendo.
   */
  public var animation(default, null):Null<RtxAnimation> = null;

  /**
   * En qué segundo de la animación va.
   */
  public var time:Float = 0;

  public var speed:Float = 1;
  public var loop:Bool = true;
  public var paused:Bool = false;

  /**
   * Si ya terminó la animación (cuando no se repite).
   */
  public var finished(default, null):Bool = false;

  /**
   * Lo que se hace cuando termina.
   */
  public var onFinish:Null<String->Void> = null;

  // Diez números por parte: lugar, giro y tamaño. La del principio, la de ahora y la de la animación anterior
  var rest:Null<Vector<Float>> = null;
  var pose:Vector<Float>;
  var other:Vector<Float>;
  var before:Null<RtxAnimation> = null;
  var beforeTime:Float = 0;
  var fade:Float = 0;
  var fadeLength:Float = 0;
  var dirty:Bool = false;
  final shapeValues:Vector<Float> = new Vector<Float>(256);

  /**
   * Los nombres de las animaciones.
   */
  public function names():Array<String>
    return [for (animation in animations) animation.name];

  public function has(name:String):Bool
    return get(name) != null;

  function get(name:String):Null<RtxAnimation>
  {
    for (animation in animations) if (animation.name == name) return animation;
    // (Blender a veces les agrega el nombre del esqueleto adelante)
    for (animation in animations) if (StringTools.endsWith(animation.name, '|' + name)) return animation;
    return null;
  }

  /**
   * Empieza una animación.
   * @param blend En cuántos segundos pasa de la anterior a esta.
   * @return `false` si no la tiene.
   */
  public function play(name:String, loop:Bool = true, speed:Float = 1, blend:Float = 0.1):Bool
  {
    var next:Null<RtxAnimation> = get(name);
    if (next == null) return false;
    if (blend > 0 && animation != null)
    {
      before = animation;
      beforeTime = time;
      fade = fadeLength = blend;
    }
    else
      before = null;
    animation = next;
    this.loop = loop;
    this.speed = speed;
    time = speed < 0 ? next.length : 0;
    finished = false;
    paused = false;
    dirty = true;
    return true;
  }

  /**
   * Vuelve a la pose del principio.
   */
  public function stop():Void
  {
    animation = before = null;
    if (rest != null) put(rest);
  }

  /**
   * Avanza la animación.
   */
  public function update(elapsed:Float):Void
  {
    if (animation == null || (paused && !dirty)) return;
    if (!paused) time += elapsed * speed;
    var ended:Bool = false;
    if (animation.length <= 0) time = 0;
    else if (loop) time = time - Math.floor(time / animation.length) * animation.length;
    else if (time >= animation.length || time < 0)
    {
      time = time < 0 ? 0 : animation.length;
      ended = !finished;
      finished = true;
    }
    if (finished && !ended && !dirty && before == null) return;
    dirty = false;
    remember();
    Vector.blit(rest, 0, pose, 0, rest.length);
    apply(animation, time, pose, true);
    if (before != null)
    {
      fade -= elapsed;
      if (fade <= 0) before = null;
      else
      {
        Vector.blit(rest, 0, other, 0, rest.length);
        apply(before, beforeTime, other, false);
        var t:Float = 1 - fade / fadeLength;
        t = t * t * (3 - 2 * t);
        for (i in 0...parts.length)
        {
          var at:Int = i * 10;
          for (c in 0...3)
          {
            pose[at + c] = other[at + c] + (pose[at + c] - other[at + c]) * t;
            pose[at + 7 + c] = other[at + 7 + c] + (pose[at + 7 + c] - other[at + 7 + c]) * t;
          }
          RtxTrack.turn(other, at + 3, pose, at + 3, t, pose, at + 3);
        }
      }
    }
    put(pose);
    if (ended && onFinish != null) onFinish(animation.name);
  }

  function remember():Void
  {
    if (rest != null) return;
    rest = new Vector<Float>(parts.length * 10);
    pose = new Vector<Float>(parts.length * 10);
    other = new Vector<Float>(parts.length * 10);
    for (i in 0...parts.length)
    {
      var part:RtxNode = parts[i];
      var at:Int = i * 10;
      rest[at] = part.x;
      rest[at + 1] = part.y;
      rest[at + 2] = part.z;
      rest[at + 3] = part.turnX;
      rest[at + 4] = part.turnY;
      rest[at + 5] = part.turnZ;
      rest[at + 6] = part.turnW;
      rest[at + 7] = part.scaleX;
      rest[at + 8] = part.scaleY;
      rest[at + 9] = part.scaleZ;
    }
  }

  function apply(animation:RtxAnimation, time:Float, out:Vector<Float>, shapes:Bool):Void
  {
    for (track in animation.tracks)
    {
      switch (track.kind)
      {
        case MOVE:
          track.sample(time, out, track.part * 10);
        case TURN:
          track.sample(time, out, track.part * 10 + 3);
        case SCALE:
          track.sample(time, out, track.part * 10 + 7);
        case SHAPES:
          if (!shapes || track.size > shapeValues.length) continue;
          track.sample(time, shapeValues, 0);
          setShapes(parts[track.part], track.size);
      }
    }
  }

  function setShapes(part:RtxNode, count:Int):Void
  {
    // (un objeto con varios materiales son varios modelos adentro de la misma parte)
    var list:Array<RtxNode> = [part].concat(part.children);
    for (node in list)
    {
      if (!Std.isOfType(node, RtxModel)) continue;
      var deform:Null<RtxDeform> = (cast node : RtxModel).deform;
      if (deform == null) continue;
      for (i in 0...count) if (i < deform.weights.length) deform.weights[i] = shapeValues[i];
    }
  }

  function put(from:Vector<Float>):Void
  {
    for (i in 0...parts.length)
    {
      var part:RtxNode = parts[i];
      var at:Int = i * 10;
      part.x = from[at];
      part.y = from[at + 1];
      part.z = from[at + 2];
      part.turnX = from[at + 3];
      part.turnY = from[at + 4];
      part.turnZ = from[at + 5];
      part.turnW = from[at + 6];
      part.scaleX = from[at + 7];
      part.scaleY = from[at + 8];
      part.scaleZ = from[at + 9];
    }
  }

  /**
   * Cuánto se usa una de las formas de la cara o del cuerpo (`shape key`), de 0 a 1.
   */
  public function setShape(name:String, amount:Float):Bool
  {
    var found:Bool = false;
    each(function(node) {
      if (!Std.isOfType(node, RtxModel)) return;
      var deform:Null<RtxDeform> = (cast node : RtxModel).deform;
      if (deform == null) return;
      var index:Int = deform.shapeNames.indexOf(name);
      if (index < 0) return;
      deform.weights[index] = amount;
      found = true;
    });
    return found;
  }

  /**
   * Todos los modelos que tiene adentro.
   */
  public function models():Array<RtxModel>
  {
    var list:Array<RtxModel> = [];
    each(function(node) if (Std.isOfType(node, RtxModel)) list.push(cast node));
    return list;
  }

  /**
   * Otro igual, sin leer el archivo de nuevo.
   */
  public function clone():RtxActor
  {
    var twin:RtxActor = new RtxActor(name);
    var pairs:haxe.ds.ObjectMap<RtxNode, RtxNode> = new haxe.ds.ObjectMap();
    pairs.set(this, twin);
    twin.animations = animations;
    copyInto(this, twin, pairs);
    twin.parts = [for (part in parts) pairs.get(part)];
    twin.cameras = [for (camera in cameras) cast pairs.get(camera)];
    twin.lights = [for (light in lights) cast pairs.get(light)];
    // los huesos del nuevo son los suyos
    for (node in pairs.keys())
    {
      if (!Std.isOfType(node, RtxModel)) continue;
      var from:RtxModel = cast node;
      if (from.deform == null) continue;
      var to:RtxModel = cast pairs.get(node);
      to.mesh = from.mesh.copy();
      to.deform = from.deform.copy([for (joint in from.deform.joints) pairs.get(joint)], to.mesh);
    }
    return twin;
  }

  static function copyInto(from:RtxNode, to:RtxNode, pairs:haxe.ds.ObjectMap<RtxNode, RtxNode>):Void
  {
    to.setPosition(from.x, from.y, from.z);
    to.setAngle(from.angleX, from.angleY, from.angleZ);
    to.setScale(from.scaleX, from.scaleY, from.scaleZ);
    to.turnX = from.turnX;
    to.turnY = from.turnY;
    to.turnZ = from.turnZ;
    to.turnW = from.turnW;
    to.visible = from.visible;
    for (child in from.children)
    {
      var twin:RtxNode;
      if (Std.isOfType(child, RtxModel))
      {
        var model:RtxModel = cast child;
        var copy:RtxModel = new RtxModel(model.mesh, model.material, model.name);
        copy.shadow = model.shadow;
        copy.layer = model.layer;
        twin = copy;
      }
      else if (Std.isOfType(child, RtxLight))
      {
        var light:RtxLight = cast child;
        var copy:RtxLight = new RtxLight(null, light.power, light.range, light.name);
        copy.red = light.red;
        copy.green = light.green;
        copy.blue = light.blue;
        copy.spot = light.spot;
        copy.angle = light.angle;
        copy.softEdge = light.softEdge;
        copy.size = light.size;
        copy.shadow = light.shadow;
        twin = copy;
      }
      else if (Std.isOfType(child, RtxCamera))
      {
        var camera:RtxCamera = cast child;
        var copy:RtxCamera = new RtxCamera(camera.name);
        copy.fov = camera.fov;
        copy.near = camera.near;
        copy.far = camera.far;
        twin = copy;
      }
      else
        twin = new RtxNode(child.name);
      pairs.set(child, twin);
      to.add(twin);
      copyInto(child, twin, pairs);
    }
  }
}
