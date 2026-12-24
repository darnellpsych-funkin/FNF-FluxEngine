package flux.foxlite.away;

#if FEATURE_FOXLITE
import flux.foxlite.away.Geometries.LoadedGeometry;
import flux.foxlite.away.Materials.LoadedMaterial;
import flux.foxlite.away.Objects;
import foxlite.FoxModel;
import foxlite.FoxObject;
import foxlite.material.FoxMaterial;

/**
 * Flux: los nombres de lo que puede traer un modelo (ver `FluxAway3D`).
 */
@:keep
class Asset3DType
{
  public static final MESH:String = 'mesh';
  public static final CONTAINER:String = 'container';
  public static final GEOMETRY:String = 'geometry';
  public static final MATERIAL:String = 'material';
  public static final TEXTURE:String = 'texture';
  public static final LIGHT:String = 'light';
  public static final CAMERA:String = 'camera';
  public static final SKYBOX:String = 'skybox';
}

/**
 * El aviso de que se cargó una parte de un modelo.
 */
@:keep
class Asset3DEvent
{
  public static final ASSET_COMPLETE:String = 'assetComplete';
  public static final MESH_COMPLETE:String = 'meshComplete';

  public var type:String;
  public var asset:ObjectContainer3D;
  public var target:Dynamic = null;

  public function new(type:String, asset:ObjectContainer3D)
  {
    this.type = type;
    this.asset = asset;
  }
}

/**
 * El aviso de que se cargó todo, o de que no se pudo.
 */
@:keep
class LoaderEvent
{
  public static final RESOURCE_COMPLETE:String = 'resourceComplete';
  public static final LOAD_ERROR:String = 'loadError';

  public var type:String;
  public var url:String;
  public var target:Dynamic = null;

  public function new(type:String, url:String)
  {
    this.type = type;
    this.url = url;
  }
}

/**
 * De dónde saca un modelo sus otros archivos. Acá los `.mtl` se buscan solos, al lado del modelo.
 */
@:keep
class AssetLoaderContext
{
  public function new(includeMaterials:Bool = true, ?dependencyBaseUrl:String) {}

  public function mapUrl(originalUrl:String, newUrl:String):Void {}

  public function mapUrlToData(originalUrl:String, data:Dynamic):Void {}
}

/**
 * Los lectores de Away3D (`new OBJParser()`): acá alcanza con el nombre del archivo.
 */
@:keep
class ModelParser
{
  public function new(?option:Dynamic) {}
}

/**
 * Carga un modelo y lo deja adentro suyo.
 */
@:keep
class Loader3D extends ObjectContainer3D
{
  var listeners:Map<String, Array<Dynamic->Void>> = [];

  public function new(useAsset3DLibrary:Bool = true, ?asset3DLibraryId:String)
    super();

  /**
   * @param request Un `URLRequest`, o la ruta del modelo.
   */
  public function load(request:Dynamic, ?context:Dynamic, ?ns:String, ?parser:Dynamic):Loader3D
  {
    var path:String = Std.isOfType(request, String) ? request : Reflect.getProperty(request, 'url');
    var found:Bool = read(path, function(mesh) {
      if (mesh.parent == null) addChild(mesh);
      tell(new Asset3DEvent(Asset3DEvent.ASSET_COMPLETE, mesh));
      tell(new Asset3DEvent(Asset3DEvent.MESH_COMPLETE, mesh));
    });
    tell(new LoaderEvent(found ? LoaderEvent.RESOURCE_COMPLETE : LoaderEvent.LOAD_ERROR, path));
    return this;
  }

  public function loadData(data:Dynamic, ?context:Dynamic, ?ns:String, ?parser:Dynamic):Loader3D
  {
    if (Std.isOfType(data, String) && !(data : String).contains('\n')) return load(data);
    Flux3D.onError('Loader3D.loadData: acá se carga con la ruta del modelo, no con sus datos: load(new URLRequest("models/casa.obj")).');
    return this;
  }

  /**
   * Conviene ponerlo antes de `load`: acá el modelo se carga en el momento.
   */
  public function addEventListener(type:String, listener:Dynamic->Void, ?useCapture:Bool, ?priority:Int, ?useWeakReference:Bool):Void
  {
    if (!listeners.exists(type)) listeners.set(type, []);
    listeners.get(type).push(listener);
  }

  public function removeEventListener(type:String, listener:Dynamic->Void, ?useCapture:Bool):Void
  {
    var list:Null<Array<Dynamic->Void>> = listeners.get(type);
    if (list != null) list.remove(listener);
  }

  function tell(event:Dynamic):Void
  {
    event.target = this;
    var list:Null<Array<Dynamic->Void>> = listeners.get(event.type);
    if (list == null) return;
    for (listener in list.copy())
      listener(event);
  }

  /**
   * Lee un modelo y avisa de cada una de sus partes.
   */
  public static function read(path:String, onMesh:Mesh->Void):Bool
  {
    var object:Null<FoxObject> = Flux3D.readModel('addModel', path);
    if (object == null) return false;
    if (Std.isOfType(object, FoxModel))
    {
      // Un .obj: cada parte es un Mesh, como en Away3D.
      for (mesh in (cast object : FoxModel).meshes)
      {
        if (mesh.bounds == null) continue;
        var part:Mesh = new Mesh(new LoadedGeometry([mesh]));
        part.material = new LoadedMaterial([mesh.material]);
        onMesh(part);
      }
    }
    else
      onMesh(new ModelMesh(object));
    return true;
  }
}

/**
 * Un modelo `.glb` o `.gltf` entero, con sus animaciones.
 */
@:keep
class ModelMesh extends Mesh
{
  public var root(default, null):FoxObject;

  public function new(root:FoxObject)
  {
    super();
    this.root = root;
    (cast node : foxlite.group.FoxObjectGroup).add(root);

    var materials:Array<FoxMaterial> = [];
    Flux3D.eachMesh(root, function(mesh) {
      if (mesh.material != null && !materials.contains(mesh.material)) materials.push(mesh.material);
    });
    material = new LoadedMaterial(materials);
  }

  override function paint():Void
  {
    super.paint();
    if (root != null && material != null && !Std.isOfType(material, LoadedMaterial)) Flux3D.eachMesh(root, (mesh) -> mesh.material = material.fox);
  }

  /**
   * (Esto no estaba en Away3D: las animaciones del modelo.)
   */
  public function play(name:String, loop:Bool = true, speed:Float = 1):Bool
    return Flux3D.playAnimation(root, name, loop, speed);
}
#end
