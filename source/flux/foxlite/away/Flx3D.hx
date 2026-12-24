package flux.foxlite.away;

#if FEATURE_FOXLITE
import flixel.FlxCamera;
import flux.foxlite.away.Loaders;
import flux.foxlite.away.Materials;
import flux.foxlite.away.Objects;
import flux.foxlite.away.Views;
import foxlite.FoxScene;

/**
 * Flux: el `FlxView3D` de Ne_Eo y lunarcleint: un sprite donde se ve una escena 3D (ver `FluxAway3D`).
 */
@:keep
class FlxView3D extends FoxScene
{
  public var view:View3D;

  /**
   * Con `false`, queda congelado en lo último que se dibujó.
   */
  public var dirty3D:Bool = true;

  public function new(x:Float = 0, y:Float = 0, width:Int = -1, height:Int = -1)
  {
    if (!Flx3DUtil.is3DAvailable()) throw 'Flx3DView: este dispositivo no puede dibujar en 3D.';
    super(width == -1 ? FlxG.width : width, height == -1 ? FlxG.height : height);
    this.x = x;
    this.y = y;
    environment.fogStart = 1000000;
    environment.fogEnd = 1000001;
    view = new View3D(this);
    view.backgroundAlpha = 0;
    Flx3DUtil.used++;
  }

  public function addChild(child:ObjectContainer3D):ObjectContainer3D
    return view.scene.addChild(child);

  override public function draw():Void
  {
    for (camera in foxCameras)
      camera.visible = dirty3D;
    if (dirty3D) view.prepare();
    super.draw();
  }

  override public function destroy():Void
  {
    if (view != null) Flx3DUtil.used--;
    view = null;
    super.destroy();
  }

  public static function dispose(object:Dynamic):Dynamic
    return Flx3DUtil.dispose(object);
}

/**
 * Con `addModel`, para cargar modelos.
 */
@:keep
class Flx3DView extends FlxView3D
{
  public var meshes(default, null):Array<Mesh> = [];

  public function new(x:Float = 0, y:Float = 0, width:Int = -1, height:Int = -1)
    super(x, y, width, height);

  /**
   * Carga un modelo (`.obj`, `.glb` o `.gltf`) y lo agrega a la escena.
   * @param callback Se llama por cada parte, con el `Mesh` en `event.asset`.
   * @param texture La imagen que lleva (`Paths.image(...)`).
   */
  public function addModel(path:String, ?callback:Asset3DEvent->Void, ?texture:Dynamic, smoothTexture:Bool = true):Void
    Flx3DUtil.addModel(view, meshes, path, callback, texture, smoothTexture);
}

/**
 * Una cámara con una escena 3D atrás de lo que muestra.
 */
@:keep
class Flx3DCamera extends FlxCamera
{
  public var view(get, never):View3D;
  public var meshes(default, null):Array<Mesh> = [];

  var sprite:FlxView3D;

  public function new(x:Int = 0, y:Int = 0, width:Int = 0, height:Int = 0, zoom:Float = 1)
  {
    super(x, y, width, height, zoom);
    sprite = new FlxView3D(0, 0, this.width, this.height);
    sprite.scrollFactor.set();
    sprite.cameras = [this];
    FlxG.state.insert(0, sprite);
  }

  public function addChild(child:ObjectContainer3D):ObjectContainer3D
    return view.scene.addChild(child);

  public function addModel(path:String, ?callback:Asset3DEvent->Void, ?texture:Dynamic, smoothTexture:Bool = true):Void
    Flx3DUtil.addModel(view, meshes, path, callback, texture, smoothTexture);

  function get_view():View3D
    return sprite.view;
}

/**
 * Las ayudas de Flx3D.
 */
@:keep
class Flx3DUtil
{
  /**
   * Cuántas escenas hay ahora.
   */
  @:allow(flux.foxlite.away)
  static var used:Int = 0;

  public static function is3DAvailable():Bool
    return FluxFoxLite.init();

  /**
   * (Acá no hay un máximo de escenas.)
   */
  public static function getTotal3D():Int
    return used + 4;

  public static function getUsed3D():Int
    return used;

  public static function dispose(object:Dynamic):Dynamic
  {
    if (object != null) object.dispose();
    return null;
  }

  @:allow(flux.foxlite.away)
  static function addModel(view:View3D, meshes:Array<Mesh>, path:String, callback:Null<Asset3DEvent->Void>, texture:Dynamic, smooth:Bool):Void
  {
    var material:Null<TextureMaterial> = texture == null ? null : new TextureMaterial(texture, smooth);
    Loader3D.read(path, function(mesh) {
      if (material != null) mesh.material = material;
      meshes.push(mesh);
      view.scene.addChild(mesh);
      if (callback != null) callback(new Asset3DEvent(Asset3DEvent.ASSET_COMPLETE, mesh));
    });
  }
}
#end
