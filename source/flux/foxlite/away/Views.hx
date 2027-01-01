package flux.foxlite.away;

#if FEATURE_FOXLITE
import flixel.util.FlxColor;
import flux.foxlite.away.Materials.BitmapTexture;
import flux.foxlite.away.Objects;
import foxlite.FoxCamera;
import foxlite.FoxObject;
import foxlite.FoxScene;
import foxlite.group.FoxObjectGroup;
import openfl.geom.Vector3D;

/**
 * Flux: la cámara de un `View3D` (ver `FluxAway3D`). Mira para adelante (las Z que crecen).
 */
@:keep
class Camera3D extends ObjectContainer3D
{
  public var fox(get, never):FoxCamera;
  public var lens(default, set):LensBase;

  public function new(?lens:LensBase)
  {
    super();
    z = -1000;
    this.lens = lens ?? new PerspectiveLens();
  }

  override function makeNode():FoxObject
    return new FoxCamera();

  // Lo que se le agrega se mueve con ella: está en la escena, pero acomodado según la cámara.

  override function attach(child:ObjectContainer3D):Void
  {
    child.node.parent = node;
    if (scene != null) (cast scene.node : FoxObjectGroup).add(child.node);
  }

  override function detach(child:ObjectContainer3D):Void
  {
    if (scene != null) (cast scene.node : FoxObjectGroup).remove(child.node);
  }

  override function enter(target:Null<Scene3D>):Void
  {
    if (scene != target)
    {
      for (child in children)
        detach(child);
      scene = target;
      for (child in children)
        attach(child);
    }
    super.enter(target);
  }

  function set_lens(value:LensBase):LensBase
  {
    lens = value;
    value.camera = fox;
    value.refresh();
    return value;
  }

  function get_fox():FoxCamera
    return cast node;

  override function get_assetType():String
    return 'camera';
}

/**
 * Cómo ve la cámara.
 */
@:keep
class LensBase
{
  @:allow(flux.foxlite.away)
  var camera:Null<FoxCamera> = null;

  public var near(default, set):Float = 20;
  public var far(default, set):Float = 3000;

  function new() {}

  @:allow(flux.foxlite.away)
  function refresh():Void
  {
    if (camera == null) return;
    camera.near = near;
    camera.far = far;
  }

  function set_near(value:Float):Float
  {
    near = value;
    refresh();
    return value;
  }

  function set_far(value:Float):Float
  {
    far = value;
    refresh();
    return value;
  }
}

/**
 * Lo que está lejos se ve más chico.
 */
@:keep
class PerspectiveLens extends LensBase
{
  public var fieldOfView(default, set):Float;

  public function new(fieldOfView:Float = 60, coordinateSystem:Int = 0)
  {
    super();
    @:bypassAccessor this.fieldOfView = fieldOfView;
  }

  override function refresh():Void
  {
    super.refresh();
    if (camera == null) return;
    camera.orthogonal = false;
    camera.fov = fieldOfView;
  }

  function set_fieldOfView(value:Float):Float
  {
    fieldOfView = value;
    refresh();
    return value;
  }
}

/**
 * Todo se ve del mismo tamaño, esté cerca o lejos.
 */
@:keep
class OrthographicLens extends LensBase
{
  public var projectionHeight(default, set):Float;

  public function new(projectionHeight:Float = 500)
  {
    super();
    @:bypassAccessor this.projectionHeight = projectionHeight;
  }

  override function refresh():Void
  {
    super.refresh();
    if (camera == null) return;
    camera.orthogonal = true;
    var view:Null<FoxScene> = camera.scene;
    camera.fov = projectionHeight * (view == null ? 16 / 9 : view.__width / view.__height); // (en FoxLite es el ancho)
  }

  function set_projectionHeight(value:Float):Float
  {
    projectionHeight = value;
    refresh();
    return value;
  }
}

/**
 * Lo que se ve de una escena desde una cámara.
 */
@:keep
class View3D
{
  public var scene(default, set):Scene3D;
  public var camera(default, set):Camera3D;
  public var backgroundColor(default, set):Int = 0;
  public var backgroundAlpha(default, set):Float = 1;
  public var background(default, set):Null<BitmapTexture> = null;
  public var antiAlias:Int = 0;
  public var width(get, set):Float;
  public var height(get, set):Float;
  public var visible(get, set):Bool;

  /**
   * El sprite donde se dibuja.
   */
  var owner:FoxScene;

  @:allow(flux.foxlite.away)
  function new(owner:FoxScene)
  {
    this.owner = owner;
    scene = new Scene3D();
    camera = new Camera3D();
  }

  /**
   * (Se dibuja solo, con los demás sprites.)
   */
  public function render():Void {}

  public function dispose():Void {}

  /**
   * En qué lugar de la imagen se ve un punto de la escena.
   */
  public function project(point:Vector3D):Vector3D
  {
    var at:Vector3D = camera.fox.getScreenPoint(new Vector3D(point.x, point.y, -point.z, 1));
    return new Vector3D((at.x + 1) / 2 * width, (1 - at.y) / 2 * height, at.z);
  }

  /**
   * Acomoda lo que depende de la cámara y las luces, antes de dibujar.
   */
  @:allow(flux.foxlite.away)
  function prepare():Void
  {
    var red:Float = 0;
    var green:Float = 0;
    var blue:Float = 0;
    for (light in scene.lights)
    {
      var color:FlxColor = light.ambientColor;
      red += light.ambient * color.redFloat;
      green += light.ambient * color.greenFloat;
      blue += light.ambient * color.blueFloat;
    }
    owner.environment.ambientLight = FlxColor.fromRGBFloat(Math.min(1, red), Math.min(1, green), Math.min(1, blue));

    for (item in scene.followers)
    {
      if (Std.isOfType(item, SkyBox))
      {
        item.position = camera.position;
        item.scaleX = item.scaleY = item.scaleZ = camera.lens.far * 0.5;
      }
      else
        item.eulers = camera.eulers;
    }
  }

  function set_scene(value:Scene3D):Scene3D
  {
    if (scene != null)
    {
      owner.remove(scene.node, false);
      if (camera != null) @:privateAccess camera.enter(null);
    }
    scene = value;
    owner.add(value.node);
    if (camera != null) @:privateAccess camera.enter(value);
    return value;
  }

  function set_camera(value:Camera3D):Camera3D
  {
    if (camera != null)
    {
      owner.foxCameras.remove(camera.fox);
      @:privateAccess camera.enter(null);
    }
    camera = value;
    owner.foxCameras.push(value.fox);
    value.fox.scene = owner;
    @:privateAccess value.lens.refresh();
    @:privateAccess value.enter(scene);
    paintBackground();
    return value;
  }

  function paintBackground():Void
  {
    if (camera == null) return;
    var color:FlxColor = backgroundColor;
    camera.fox.bgColor = FlxColor.fromRGBFloat(color.redFloat * backgroundAlpha, color.greenFloat * backgroundAlpha, color.blueFloat * backgroundAlpha,
      backgroundAlpha);
  }

  function set_backgroundColor(value:Int):Int
  {
    backgroundColor = value;
    paintBackground();
    return value;
  }

  function set_backgroundAlpha(value:Float):Float
  {
    backgroundAlpha = value;
    paintBackground();
    return value;
  }

  function set_background(value:Null<BitmapTexture>):Null<BitmapTexture>
  {
    if (value != null) Flux3D.onError('View3D.background: no está en SKEngine. Pon un sprite con la imagen atrás del Flx3DView.');
    return background = value;
  }

  function get_width():Float
    return owner.__width;

  function set_width(value:Float):Float
  {
    owner.setupBuffers(Std.int(Math.max(1, value)), Std.int(owner.__height));
    camera.fox.__updateProjection = true;
    return value;
  }

  function get_height():Float
    return owner.__height;

  function set_height(value:Float):Float
  {
    owner.setupBuffers(Std.int(owner.__width), Std.int(Math.max(1, value)));
    camera.fox.__updateProjection = true;
    return value;
  }

  function get_visible():Bool
    return owner.visible;

  function set_visible(value:Bool):Bool
    return owner.visible = value;
}
#end
