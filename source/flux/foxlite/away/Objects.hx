package flux.foxlite.away;

#if FEATURE_FOXLITE
import flux.foxlite.away.Geometries;
import flux.foxlite.away.Materials;
import foxlite.FoxModel;
import foxlite.FoxObject;
import foxlite.culling.BoundingBox;
import foxlite.group.FoxObjectGroup;
import foxlite.lights.FoxBaseLight;
import foxlite.lights.FoxDirectionalLight;
import foxlite.lights.FoxPointLight;
import foxlite.math.EulerOrder;
import foxlite.mesh.FoxMesh;
import foxlite.renderer.FoxRenderer;
import openfl.geom.Vector3D;

/**
 * Flux: algo de una escena de Away3D (ver `FluxAway3D`), encima de FoxLite.
 *
 * En Away3D las Z van para adelante, y en FoxLite para atrás: acá se da vuelta la Z, y con ella los giros en X y en Y.
 */
@:keep
class ObjectContainer3D
{
  static inline final RAD:Float = 0.017453292519943295;

  /**
   * Lo que se dibuja de verdad.
   */
  public var node(default, null):FoxObject;

  public var name:String = '';
  public var extra:Dynamic = null;
  public var mouseEnabled:Bool = false;
  public var parent(default, null):Null<ObjectContainer3D> = null;
  public var scene(default, null):Null<Scene3D> = null;
  public var children(default, null):Array<ObjectContainer3D> = [];
  public var assetType(get, never):String;
  public var numChildren(get, never):Int;
  public var visible(get, set):Bool;

  public var x(get, set):Float;
  public var y(get, set):Float;
  public var z(get, set):Float;
  public var rotationX(get, set):Float;
  public var rotationY(get, set):Float;
  public var rotationZ(get, set):Float;
  public var scaleX(get, set):Float;
  public var scaleY(get, set):Float;
  public var scaleZ(get, set):Float;
  public var position(get, set):Vector3D;
  public var eulers(get, set):Vector3D;
  public var scenePosition(get, never):Vector3D;
  public var forwardVector(get, never):Vector3D;
  public var backVector(get, never):Vector3D;
  public var rightVector(get, never):Vector3D;
  public var leftVector(get, never):Vector3D;
  public var upVector(get, never):Vector3D;
  public var downVector(get, never):Vector3D;
  public var minX(get, never):Float;
  public var maxX(get, never):Float;
  public var minY(get, never):Float;
  public var maxY(get, never):Float;
  public var minZ(get, never):Float;
  public var maxZ(get, never):Float;

  public function new()
  {
    node = makeNode();
    node.rotationOrder = EulerOrder.XYZ;
  }

  function makeNode():FoxObject
    return new FoxObjectGroup();

  //
  // Lo que tiene adentro
  //

  public function addChild(child:ObjectContainer3D):ObjectContainer3D
  {
    if (child == null || child == this) return child;
    child.leave();
    children.push(child);
    child.parent = this;
    attach(child);
    child.enter(scene);
    return child;
  }

  public function addChildren(list:Array<ObjectContainer3D>):Void
  {
    for (child in list)
      addChild(child);
  }

  public function removeChild(child:ObjectContainer3D):Void
  {
    if (child != null && children.contains(child)) child.leave();
  }

  public function removeChildAt(index:Int):Void
    removeChild(children[index]);

  public function getChildAt(index:Int):ObjectContainer3D
    return children[index];

  public function contains(child:ObjectContainer3D):Bool
    return children.contains(child);

  function attach(child:ObjectContainer3D):Void
    (cast node : FoxObjectGroup).add(child.node);

  function detach(child:ObjectContainer3D):Void
    (cast node : FoxObjectGroup).remove(child.node);

  /**
   * Lo saca de donde está.
   */
  function leave():Void
  {
    if (parent != null)
    {
      parent.children.remove(this);
      parent.detach(this);
      parent = null;
    }
    node.parent = null;
    enter(null);
  }

  /**
   * Entra a una escena (o sale, con `null`), con todo lo que tiene adentro.
   */
  function enter(target:Null<Scene3D>):Void
  {
    scene = target;
    for (child in children)
      child.enter(target);
  }

  //
  // Moverlo
  //

  public function moveTo(x:Float, y:Float, z:Float):Void
  {
    this.x = x;
    this.y = y;
    this.z = z;
  }

  public function rotateTo(x:Float, y:Float, z:Float):Void
  {
    rotationX = x;
    rotationY = y;
    rotationZ = z;
  }

  public function scale(value:Float):Void
  {
    scaleX *= value;
    scaleY *= value;
    scaleZ *= value;
  }

  public function moveForward(distance:Float):Void
    translateLocal(new Vector3D(0, 0, 1), distance);

  public function moveBackward(distance:Float):Void
    translateLocal(new Vector3D(0, 0, 1), -distance);

  public function moveRight(distance:Float):Void
    translateLocal(new Vector3D(1, 0, 0), distance);

  public function moveLeft(distance:Float):Void
    translateLocal(new Vector3D(1, 0, 0), -distance);

  public function moveUp(distance:Float):Void
    translateLocal(new Vector3D(0, 1, 0), distance);

  public function moveDown(distance:Float):Void
    translateLocal(new Vector3D(0, 1, 0), -distance);

  public function translate(axis:Vector3D, distance:Float):Void
  {
    var length:Float = axis.length;
    if (length > 0) moveTo(x + axis.x * distance / length, y + axis.y * distance / length, z + axis.z * distance / length);
  }

  public function translateLocal(axis:Vector3D, distance:Float):Void
    translate(toOutside(axis), distance);

  public function pitch(angle:Float):Void
    rotate(new Vector3D(1, 0, 0), angle);

  public function yaw(angle:Float):Void
    rotate(new Vector3D(0, 1, 0), angle);

  public function roll(angle:Float):Void
    rotate(new Vector3D(0, 0, 1), angle);

  /**
   * Gira alrededor de uno de sus propios ejes.
   */
  public function rotate(axis:Vector3D, angle:Float):Void
  {
    var length:Float = axis.length;
    if (length == 0) return;
    var ax:Float = axis.x / length;
    var ay:Float = axis.y / length;
    var az:Float = axis.z / length;
    var sin:Float = Math.sin(angle * RAD);
    var cos:Float = Math.cos(angle * RAD);
    // Dónde quedan sus ejes después de girar.
    function turned(v:Vector3D):Vector3D
    {
      var dot:Float = (ax * v.x + ay * v.y + az * v.z) * (1 - cos);
      return toOutside(new Vector3D(v.x * cos + (ay * v.z - az * v.y) * sin + ax * dot, v.y * cos + (az * v.x - ax * v.z) * sin + ay * dot,
        v.z * cos + (ax * v.y - ay * v.x) * sin + az * dot));
    }
    var right:Vector3D = turned(new Vector3D(1, 0, 0));
    var up:Vector3D = turned(new Vector3D(0, 1, 0));
    var front:Vector3D = turned(new Vector3D(0, 0, 1));
    rotationY = Math.asin(Math.max(-1, Math.min(1, -right.z))) / RAD;
    if (Math.abs(right.z) < 0.99999)
    {
      rotationX = Math.atan2(up.z, front.z) / RAD;
      rotationZ = Math.atan2(right.y, right.x) / RAD;
    }
    else
    {
      rotationX = Math.atan2(-front.y, up.y) / RAD;
      rotationZ = 0;
    }
  }

  /**
   * Gira para mirar a un punto.
   */
  public function lookAt(target:Vector3D, ?upAxis:Vector3D):Void
    face(target.x - x, target.y - y, target.z - z);

  function face(dx:Float, dy:Float, dz:Float):Void
  {
    if (dx == 0 && dy == 0 && dz == 0) return;
    rotationX = -Math.atan2(dy, Math.sqrt(dx * dx + dz * dz)) / RAD;
    rotationY = Math.atan2(dx, dz) / RAD;
    rotationZ = 0;
  }

  /**
   * Una dirección de adentro del objeto, vista desde afuera (primero gira en X, después en Y y después en Z).
   */
  function toOutside(v:Vector3D):Vector3D
  {
    var sin:Float = Math.sin(rotationX * RAD);
    var cos:Float = Math.cos(rotationX * RAD);
    var y1:Float = v.y * cos - v.z * sin;
    var z1:Float = v.y * sin + v.z * cos;
    sin = Math.sin(rotationY * RAD);
    cos = Math.cos(rotationY * RAD);
    var x2:Float = v.x * cos + z1 * sin;
    var z2:Float = z1 * cos - v.x * sin;
    sin = Math.sin(rotationZ * RAD);
    cos = Math.cos(rotationZ * RAD);
    return new Vector3D(x2 * cos - y1 * sin, x2 * sin + y1 * cos, z2);
  }

  //
  // Copiarlo y sacarlo
  //

  public function clone():ObjectContainer3D
    return copyTo(new ObjectContainer3D());

  function copyTo<T:ObjectContainer3D>(copy:T):T
  {
    copy.name = name;
    copy.position = position;
    copy.eulers = eulers;
    copy.scaleX = scaleX;
    copy.scaleY = scaleY;
    copy.scaleZ = scaleZ;
    copy.visible = visible;
    for (child in children)
      copy.addChild(child.clone());
    return copy;
  }

  public function dispose():Void
    leave();

  public function disposeWithChildren():Void
  {
    for (child in children.copy())
      child.disposeWithChildren();
    dispose();
  }

  /**
   * El tamaño de lo que tiene adentro (sin contar lo que está girado).
   */
  function addBounds(box:Bounds):Void
  {
    for (child in children)
    {
      var inside:Bounds = new Bounds();
      child.addBounds(inside);
      if (inside.empty) continue;
      box.add(child.x + inside.minX * child.scaleX, child.y + inside.minY * child.scaleY, child.z + inside.minZ * child.scaleZ);
      box.add(child.x + inside.maxX * child.scaleX, child.y + inside.maxY * child.scaleY, child.z + inside.maxZ * child.scaleZ);
    }
  }

  function bounds():Bounds
  {
    var box:Bounds = new Bounds();
    addBounds(box);
    return box;
  }

  function get_minX():Float
    return bounds().minX;

  function get_maxX():Float
    return bounds().maxX;

  function get_minY():Float
    return bounds().minY;

  function get_maxY():Float
    return bounds().maxY;

  function get_minZ():Float
    return bounds().minZ;

  function get_maxZ():Float
    return bounds().maxZ;

  function get_assetType():String
    return 'container';

  function get_numChildren():Int
    return children.length;

  function get_visible():Bool
    return node.visible;

  function set_visible(value:Bool):Bool
    return node.visible = value;

  function get_x():Float
    return node.x;

  function set_x(value:Float):Float
    return node.x = value;

  function get_y():Float
    return node.y;

  function set_y(value:Float):Float
    return node.y = value;

  function get_z():Float
    return -node.z;

  function set_z(value:Float):Float
  {
    node.z = -value;
    return value;
  }

  function get_rotationX():Float
    return -node.angleX;

  function set_rotationX(value:Float):Float
  {
    node.angleX = -value;
    return value;
  }

  function get_rotationY():Float
    return -node.angleY;

  function set_rotationY(value:Float):Float
  {
    node.angleY = -value;
    return value;
  }

  function get_rotationZ():Float
    return node.angleZ;

  function set_rotationZ(value:Float):Float
    return node.angleZ = value;

  function get_scaleX():Float
    return node.scale.x;

  function set_scaleX(value:Float):Float
    return node.scale.x = value;

  function get_scaleY():Float
    return node.scale.y;

  function set_scaleY(value:Float):Float
    return node.scale.y = value;

  function get_scaleZ():Float
    return node.scale.z;

  function set_scaleZ(value:Float):Float
    return node.scale.z = value;

  function get_position():Vector3D
    return new Vector3D(x, y, z);

  function set_position(value:Vector3D):Vector3D
  {
    moveTo(value.x, value.y, value.z);
    return value;
  }

  function get_eulers():Vector3D
    return new Vector3D(rotationX, rotationY, rotationZ);

  function set_eulers(value:Vector3D):Vector3D
  {
    rotateTo(value.x, value.y, value.z);
    return value;
  }

  function get_scenePosition():Vector3D
  {
    var at:Vector3D = node.globalPosition;
    return new Vector3D(at.x, at.y, -at.z);
  }

  function get_forwardVector():Vector3D
    return toOutside(new Vector3D(0, 0, 1));

  function get_backVector():Vector3D
    return toOutside(new Vector3D(0, 0, -1));

  function get_rightVector():Vector3D
    return toOutside(new Vector3D(1, 0, 0));

  function get_leftVector():Vector3D
    return toOutside(new Vector3D(-1, 0, 0));

  function get_upVector():Vector3D
    return toOutside(new Vector3D(0, 1, 0));

  function get_downVector():Vector3D
    return toOutside(new Vector3D(0, -1, 0));
}

/**
 * Una caja que crece hasta tapar todos sus puntos.
 */
private class Bounds
{
  public var empty:Bool = true;
  public var minX:Float = 0;
  public var minY:Float = 0;
  public var minZ:Float = 0;
  public var maxX:Float = 0;
  public var maxY:Float = 0;
  public var maxZ:Float = 0;

  public function new() {}

  public function add(x:Float, y:Float, z:Float):Void
  {
    minX = empty || x < minX ? x : minX;
    minY = empty || y < minY ? y : minY;
    minZ = empty || z < minZ ? z : minZ;
    maxX = empty || x > maxX ? x : maxX;
    maxY = empty || y > maxY ? y : maxY;
    maxZ = empty || z > maxZ ? z : maxZ;
    empty = false;
  }
}

/**
 * La escena: lo que se ve en un `View3D`.
 */
@:keep
class Scene3D extends ObjectContainer3D
{
  /**
   * Las luces que hay, estén donde estén.
   */
  public var lights(default, null):Array<LightBase> = [];

  /**
   * Lo que se acomoda solo en cada cuadro (los `Sprite3D` y el cielo).
   */
  public var followers(default, null):Array<ObjectContainer3D> = [];

  public function new()
  {
    super();
    scene = this;
  }

  override function get_assetType():String
    return 'scene';
}

/**
 * Un objeto con forma y material.
 */
@:keep
class Mesh extends ObjectContainer3D
{
  public var model(default, null):FoxModel;
  public var geometry(default, set):Geometry = null;
  public var material(default, set):MaterialBase = null;
  public var castsShadows:Bool = false;
  public var animator:Dynamic = null;

  /**
   * Las mallas de FoxLite. (En Away3D, `subMeshes` tiene además el material de cada parte.)
   */
  public var subMeshes(get, never):Array<FoxMesh>;

  public function new(?geometry:Geometry, ?material:MaterialBase)
  {
    super();
    model = new FoxModel();
    (cast node : FoxObjectGroup).add(model);
    this.material = material;
    this.geometry = geometry;
  }

  /**
   * Arma de nuevo las mallas (cambió la forma).
   */
  public function rebuild():Void
  {
    var meshes:Array<FoxMesh> = geometry == null ? [] : geometry.build();
    model.meshes = meshes;
    paint();
  }

  function paint():Void
  {
    if (Std.isOfType(material, LoadedMaterial)) return; // las mallas ya tienen el suyo
    for (mesh in model.meshes)
    {
      if (material != null) mesh.material = material.fox;
      else if (mesh.material == null) mesh.material = new ColorMaterial(0xCCCCCC).fox;
    }
    FoxRenderer.mustRebuildDrawGroups = true;
  }

  function set_geometry(value:Geometry):Geometry
  {
    if (geometry != null) geometry.users.remove(this);
    geometry = value;
    if (value != null) value.users.push(this);
    rebuild();
    return value;
  }

  function set_material(value:MaterialBase):MaterialBase
  {
    material = value;
    paint();
    return value;
  }

  override public function clone():ObjectContainer3D
    return copyTo(new Mesh(geometry, material));

  override function addBounds(box:Bounds):Void
  {
    super.addBounds(box);
    for (mesh in model.meshes)
    {
      var size:BoundingBox = mesh.bounds;
      if (size == null) continue;
      box.add(size.center.x - size.extents.x, size.center.y - size.extents.y, -size.center.z - size.extents.z);
      box.add(size.center.x + size.extents.x, size.center.y + size.extents.y, -size.center.z + size.extents.z);
    }
  }

  function get_subMeshes():Array<FoxMesh>
    return model.meshes;

  override function get_assetType():String
    return 'mesh';
}

/**
 * Un dibujo plano que siempre mira a la cámara.
 */
@:keep
class Sprite3D extends Mesh
{
  public function new(material:MaterialBase, width:Float, height:Float)
    super(new PlaneGeometry(width, height, 1, 1, false), material);

  override function enter(target:Null<Scene3D>):Void
  {
    if (scene != null) scene.followers.remove(this);
    super.enter(target);
    if (target != null) target.followers.push(this);
  }
}

/**
 * El cielo: una caja enorme alrededor de la cámara, con una imagen en cada lado.
 */
@:keep
class SkyBox extends ObjectContainer3D
{
  public function new(cube:BitmapCubeTexture)
  {
    super();
    for (side in 0...6)
    {
      var face:Mesh = new Mesh(new SkyGeometry(side), new TextureMaterial(cube.sides[side]));
      face.material.bothSides = true;
      face.material.fox.depthWrite = false;
      face.material.fox.renderPriority = -100;
      addChild(face);
    }
  }

  override function enter(target:Null<Scene3D>):Void
  {
    if (scene != null) scene.followers.remove(this);
    super.enter(target);
    if (target != null) target.followers.push(this);
  }

  override function get_assetType():String
    return 'skybox';
}

/**
 * Lo que tienen en común las luces. Solo le llegan a los materiales con `lightPicker`.
 */
@:keep
class LightBase extends ObjectContainer3D
{
  public var light(default, null):FoxBaseLight;
  public var color(default, set):Int = 0xFFFFFF;
  public var diffuse(default, set):Float = 1;
  public var specular:Float = 1;
  public var ambient:Float = 0;
  public var ambientColor:Int = 0xFFFFFF;
  public var castsShadows:Bool = false;

  function new(light:FoxBaseLight)
  {
    super();
    this.light = light;
    (cast node : FoxObjectGroup).add(light);
  }

  override function enter(target:Null<Scene3D>):Void
  {
    if (scene != null) scene.lights.remove(this);
    super.enter(target);
    if (target != null) target.lights.push(this);
  }

  function set_color(value:Int):Int
  {
    light.colorHex = 0xFF000000 | value;
    return color = value;
  }

  function set_diffuse(value:Float):Float
    return diffuse = light.energy = value;

  override function get_assetType():String
    return 'light';
}

/**
 * El sol: le llega igual a todo.
 */
@:keep
class DirectionalLight extends LightBase
{
  public var direction(get, set):Vector3D;
  public var sceneDirection(get, never):Vector3D;

  public function new(x:Float = 0, y:Float = -1, z:Float = 1)
  {
    super(new FoxDirectionalLight());
    face(x, y, z);
  }

  function get_direction():Vector3D
    return forwardVector;

  function set_direction(value:Vector3D):Vector3D
  {
    face(value.x, value.y, value.z);
    return value;
  }

  function get_sceneDirection():Vector3D
    return forwardVector;
}

/**
 * Un foco.
 */
@:keep
class PointLight extends LightBase
{
  /**
   * Hasta dónde llega con toda la fuerza.
   */
  public var radius(default, set):Float = 90000;

  /**
   * Hasta dónde llega.
   */
  public var fallOff(default, set):Float = 100000;

  public function new()
  {
    super(new FoxPointLight());
    updateRange();
  }

  function updateRange():Void
  {
    var point:FoxPointLight = cast light;
    point.range = Math.max(1, fallOff);
    point.attenuation = Math.max(0.05, Math.min(1, 1 - radius / Math.max(1, fallOff)));
  }

  function set_radius(value:Float):Float
  {
    radius = value;
    updateRange();
    return value;
  }

  function set_fallOff(value:Float):Float
  {
    fallOff = value;
    updateRange();
    return value;
  }
}
#end
