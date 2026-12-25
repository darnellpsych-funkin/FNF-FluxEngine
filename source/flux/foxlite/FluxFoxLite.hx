package flux.foxlite;

#if FEATURE_FOXLITE
import foxlite.FoxLayer;
import foxlite.FoxLog;
import foxlite.loaders.FoxLoaderUtil;
import foxlite.renderer.FoxRenderer;
import flux.scripting.FluxHxsPreset;

/**
 * Flux: FoxLite, el motor 3D para HaxeFlixel de dwdvIl (https://github.com/dwdvIl/foxlite, MIT;
 * `source/flux/vendor/foxlite`), en los scripts de los mods.
 *
 * Las clases son las de FoxLite (`import foxlite.FoxScene`), y los modelos, texturas y shaders se buscan en
 * el mod como todo lo demás: `models/casa.glb`, `images/pasto.png`, `shaders/agua.frag`.
 */
class FluxFoxLite
{
  /**
   * Si se puede dibujar en 3D (la placa de video tiene lo que hace falta).
   */
  public static var available(default, null):Bool = false;

  /**
   * Dónde salen los avisos de FoxLite (un modelo que no está, un shader con un error...).
   */
  public static var onWarning:Null<String->Void> = null;

  /**
   * Otro lugar donde buscar un archivo que no está en el mod actual (en los engines de Psych, el mod de V-Slice al que
   * pertenece el módulo). Lo conecta cada engine.
   */
  public static var findMore:Null<String->Null<String>> = null;

  /**
   * La carpeta de la semana que se está jugando (`weekend1`), o `null`: ahí también hay imágenes. Lo conecta cada engine.
   */
  public static dynamic function levelFolder():Null<String>
    return null;

  static var ready:Bool = false;

  static var pathsReady:Bool = false;

  /**
   * Las clases de FoxLite que sirven en un script, por su nombre corto.
   */
  static final NAMES:Map<String, String> = [
    for (path in [
      'foxlite.FoxCache', 'foxlite.FoxCamera', 'foxlite.FoxInstancedModel', 'foxlite.FoxLayer', 'foxlite.FoxModel', 'foxlite.FoxObject',
      'foxlite.FoxOfflineScene', 'foxlite.FoxScene', 'foxlite.FoxShader', 'foxlite.animation.FoxAnimation', 'foxlite.animation.FoxAnimationBlender',
      'foxlite.animation.FoxAnimationLinker', 'foxlite.animation.FoxAnimationPlayer', 'foxlite.animation.FoxAnimationTrack',
      'foxlite.animation.FoxCallbackTrack', 'foxlite.animation.FoxEaseType', 'foxlite.animation.FoxLerp', 'foxlite.animation.FoxTrackType',
      'foxlite.color.FoxColorUtil', 'foxlite.environment.FoxEnvironment', 'foxlite.extras.FlxFox3DSprite', 'foxlite.extras.FoxFPSCamera',
      'foxlite.extras.FoxOrbitCamera', 'foxlite.flixel.FoxDirectionalSound', 'foxlite.flixel.FoxFlxSprite', 'foxlite.flixel.FoxRenderMetrics',
      'foxlite.funkin.FoxFunkinSprite', 'foxlite.group.FoxGroup', 'foxlite.group.FoxObjectGroup', 'foxlite.instancing.FoxInstanceData',
      'foxlite.instancing.FoxInstanceUpdateMode', 'foxlite.lights.FoxAreaLight', 'foxlite.lights.FoxAreaLightShape',
      'foxlite.lights.FoxDirectionalLight', 'foxlite.lights.FoxLightData', 'foxlite.lights.FoxPointLight', 'foxlite.lights.FoxSpotLight',
      'foxlite.loaders.FoxGLTFLoader', 'foxlite.loaders.FoxJSONLoader', 'foxlite.loaders.FoxLoaderUtil', 'foxlite.loaders.FoxMTLLoader',
      'foxlite.loaders.FoxOBJLoader', 'foxlite.material.FoxBlendMode', 'foxlite.material.FoxDepthCompareMode', 'foxlite.material.FoxMaterial',
      'foxlite.material.FoxTriangleFace', 'foxlite.math.EulerOrder', 'foxlite.math.FoxMathUtil', 'foxlite.mesh.FoxCubeMesh',
      'foxlite.mesh.FoxLineMesh', 'foxlite.mesh.FoxMesh', 'foxlite.mesh.FoxQuadFace', 'foxlite.mesh.FoxQuadMesh',
      'foxlite.mesh.buffer.FoxVertexBufferType', 'foxlite.post.FoxPostProcess', 'foxlite.renderer.FoxRenderPass', 'foxlite.renderer.FoxRenderer',
      'foxlite.skin.FoxArmature', 'foxlite.sky.FoxPanoramaSky', 'foxlite.stencil.FoxStencilAction', 'foxlite.stencil.FoxStencilActionType',
      'foxlite.texture.FoxCubemapSide', 'foxlite.texture.FoxFramebuffer', 'foxlite.texture.FoxMipFilter', 'foxlite.texture.FoxTexture',
      'foxlite.texture.FoxTextureFilter', 'foxlite.texture.FoxWrapMode'
    ])
      path.split('.').pop() => path
  ];

  /**
   * Prepara FoxLite (una sola vez). Tiene que haber una ventana.
   */
  public static function init():Bool
  {
    if (ready) return available;
    ready = true;
    setPaths();

    try
    {
      FoxRenderer.initLibs();
      available = true;
    }
    catch (e:Dynamic)
    {
      trace('[FoxLite] No se puede dibujar en 3D: $e');
    }
    return available;
  }

  /**
   * De dónde saca FoxLite los archivos. (También cuando la prepara un script con `FoxRenderer.initLibs()`.)
   */
  public static function setPaths():Void
  {
    if (pathsReady) return;
    pathsReady = true;
    Flux3DHooks.setup();

    FoxLoaderUtil.filePath = findFile;
    FoxLoaderUtil.jsonPath = (name) -> findFile('data/$name.json');
    FoxLoaderUtil.imagePath = (name) -> findFile('images/$name.png');
    FoxLoaderUtil.shaderVert = (name) -> findFile('shaders/$name.vert');
    FoxLoaderUtil.shaderFrag = (name) -> findFile('shaders/$name.frag');
    FoxLog.onWarning = (origin, message) -> if (onWarning != null) onWarning('$origin: $message');
  }

  /**
   * La ruta de un archivo: en los mods, o en los archivos del juego.
   */
  static function findFile(name:String):String
  {
    if (name.indexOf('/') > 0 && FoxAssets.exists(name)) return name; // ya es una ruta (`Paths.obj(...)`)
    var found:Null<String> = FluxHxsPreset.findFile(name);
    if (found == null && findMore != null) found = findMore(name);
    if (found != null) return found;
    var level:Null<String> = levelFolder();
    var roots:Array<String> = ['assets/', 'assets/shared/'];
    if (level != null && level != 'shared') roots.unshift('assets/$level/');
    for (root in roots)
    {
      if (FoxAssets.exists(root + name)) return root + name;
    }
    return 'assets/$name';
  }

  /**
   * Una clase de FoxLite por su nombre (`foxlite.FoxScene`, o solo `FoxScene`), o `null`. Con la primera, queda lista para
   * usar (no hace falta `FoxRenderer.initLibs()`).
   */
  public static function resolve(path:Null<String>):Dynamic
  {
    if (path == null) return null;
    if (path == 'ParallaxSprite' || path == 'parallaxlt.ParallaxSprite') return flux.vendor.parallaxlt.ParallaxSprite;
    var full:Null<String> = path.startsWith('foxlite.') ? path : NAMES.get(path);
    if (full == null) return FluxAway3D.resolve(path);
    var found:Dynamic = full == 'foxlite.FoxLayer' ? LAYER : FoxConstants.ALL.get(full);
    // (Aparte: con `??` quedaba con el tipo de `resolveClass`, y en el juego compilado las constantes se perdían.)
    if (found == null) found = Type.resolveClass(full);
    if (found != null) init();
    return found;
  }

  /**
   * `FoxLayer` (un abstract con funciones) para los scripts.
   */
  static final LAYER:Dynamic = {
    ALL: FoxLayer.ALL,
    get: function(layers:Array<Int>):Int return FoxLayer.get(layers),
    layer: function(layer:Int):Int return FoxLayer.layer(layer),
    fromRadix2String: function(layers:String):Int return FoxLayer.fromRadix2String(layers),
    add: function(a:Int, b:Int):Int return FoxLayer.add(a, b),
    remove: function(a:Int, b:Int):Int return FoxLayer.remove(a, b),
    check: function(a:Int, b:Int):Bool return FoxLayer.check(a, b)
  };
}
#end
