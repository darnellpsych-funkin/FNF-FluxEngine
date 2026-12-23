package flux.foxlite;

#if FEATURE_FOXLITE
import flixel.FlxSprite;
import flixel.util.FlxColor;
import foxlite.FoxModel;
import foxlite.FoxObject;
import foxlite.FoxShader;
import foxlite.animation.FoxAnimation;
import foxlite.animation.FoxAnimationPlayer;
import foxlite.group.FoxObjectGroup;
import foxlite.lights.FoxAreaLight;
import foxlite.lights.FoxBaseLight;
import foxlite.lights.FoxDirectionalLight;
import foxlite.lights.FoxPointLight;
import foxlite.lights.FoxSpotLight;
import foxlite.loaders.FoxGLTFLoader;
import foxlite.loaders.FoxLoaderUtil;
import foxlite.material.FoxBlendMode;
import foxlite.material.FoxMaterial;
import foxlite.material.FoxTriangleFace;
import foxlite.mesh.FoxCubeMesh;
import foxlite.mesh.FoxMesh;
import foxlite.mesh.FoxQuadFace;
import foxlite.mesh.FoxQuadMesh;
import foxlite.renderer.FoxRenderer;
import foxlite.sky.FoxPanoramaSky;
import foxlite.texture.FoxMipFilter;
import foxlite.texture.FoxTexture;
import foxlite.texture.FoxTextureFilter;
import foxlite.texture.FoxWrapMode;

/**
 * Flux: las funciones 3D de los scripts, para usar FoxLite sin conocer sus clases (sobre todo desde Lua):
 *
 *   make3DScene('escena')
 *   make3DPlane('piso', 'escena', 20, 20, 'pasto', 8)
 *   make3DModel('casa', 'escena', 'casa', 0, 0, -3)
 *   make3DSprite('bf3d', 'escena', 'boyfriend', 1)
 *   add3DLight('sol', 'escena', 'sun', 'FFFFFF', 1, -50, 30)
 *   addLuaSprite('escena', false)
 *
 * Cada cosa queda como variable con su nombre, así que también sirven las funciones de siempre:
 * `setProperty('casa.angleY', 45)`, `doTweenX('t', 'casa', 3, 1, 'quadOut')`, `startTween(...)`.
 *
 * En los demás lenguajes devuelven el objeto (`var casa = make3DModel(...)`), y donde dice el nombre de una escena, de un
 * objeto o de un sprite también se puede pasar el objeto.
 */
class Flux3D
{
  /**
   * Las variables de los scripts (donde quedan los sprites de Lua). Lo conecta cada engine.
   */
  public static dynamic function variables():Map<String, Dynamic>
    return fallback;

  static final fallback:Map<String, Dynamic> = [];

  /**
   * Un objeto del juego por su nombre (`boyfriend`, un sprite de Lua...). Lo conecta cada engine.
   */
  public static dynamic function findObject(name:String):Dynamic
    return variables().get(name);

  /**
   * Dónde salen los errores. Lo conecta cada engine.
   */
  public static dynamic function onError(message:String):Void
    trace(message);

  /**
   * Por qué un sprite no se puede poner en una escena, o `null` si se puede. Lo conecta cada engine.
   */
  public static dynamic function spriteProblem(sprite:FlxSprite):Null<String>
    return null;

  /**
   * Los materiales pueden tener niebla (ver `Flux3DScene`).
   */
  static final FLAGS:Array<String> = ['FOG'];

  /**
   * Todas las funciones, por su nombre.
   */
  public static function functions():Map<String, Dynamic>
  {
    return [
      'make3DScene' => makeScene,
      'make3DModel' => makeModel,
      'make3DCube' => makeCube,
      'make3DPlane' => makePlane,
      'make3DSprite' => makeSprite,
      'make3DGroup' => makeGroup,
      'add3DLight' => addLight,
      'set3DCamera' => setCamera,
      'set3DCameraTarget' => setCameraTarget,
      'set3DPosition' => setPosition,
      'set3DAngle' => setAngle,
      'set3DScale' => setScale,
      'set3DColor' => setColor,
      'set3DTexture' => setTexture,
      'set3DAmbient' => setAmbient,
      'set3DFog' => setFog,
      'set3DSky' => setSky,
      'play3DAnimation' => playAnimation,
      'stop3DAnimation' => stopAnimation,
      'get3DAnimations' => getAnimations,
      'remove3DObject' => removeObject
    ];
  }

  //
  // La escena
  //

  /**
   * Crea una escena 3D con su cámara. Se agrega al juego como un sprite (`addLuaSprite`, `add`).
   * @param width El tamaño con el que se dibuja (siempre ocupa toda la pantalla). Con 640x360 anda mejor en un celular.
   */
  public static function makeScene(tag:String, ?width:Int = 1280, ?height:Int = 720):Null<Flux3DScene>
  {
    if (!FluxFoxLite.init())
    {
      onError('make3DScene: este dispositivo no puede dibujar en 3D.');
      return null;
    }
    var old:Dynamic = variables().get(tag);
    if (Std.isOfType(old, Flux3DScene)) (old : Flux3DScene).destroy();
    var scene:Flux3DScene = new Flux3DScene(Std.int(Math.max(1, width ?? 1280)), Std.int(Math.max(1, height ?? 720)));
    variables().set(tag, scene);
    return scene;
  }

  /**
   * Pone la cámara. Lo que no se pasa queda como estaba. Mira para el lado de las Z negativas.
   */
  public static function setCamera(scene:Dynamic, ?x:Float, ?y:Float, ?z:Float, ?angleX:Float, ?angleY:Float, ?angleZ:Float, ?fov:Float):Bool
  {
    var target:Null<Flux3DScene> = sceneOf('set3DCamera', scene);
    if (target == null) return false;
    place(target.view, x, y, z);
    turn(target.view, angleX, angleY, angleZ);
    if (fov != null) target.view.fov = fov;
    return true;
  }

  /**
   * Hace que la cámara mire a un punto.
   */
  public static function setCameraTarget(scene:Dynamic, x:Float, y:Float, z:Float):Bool
  {
    var target:Null<Flux3DScene> = sceneOf('set3DCameraTarget', scene);
    if (target == null) return false;
    var dx:Float = x - target.view.x;
    var dy:Float = y - target.view.y;
    var dz:Float = z - target.view.z;
    target.view.setRotation(Math.atan2(dy, Math.sqrt(dx * dx + dz * dz)), Math.atan2(-dx, -dz), 0);
    return true;
  }

  /**
   * La luz que le llega a todo (blanco: cada cosa con su color tal cual).
   */
  public static function setAmbient(scene:Dynamic, color:Dynamic):Bool
  {
    var target:Null<Flux3DScene> = sceneOf('set3DAmbient', scene);
    if (target == null) return false;
    target.environment.ambientLight = colorOf(color) ?? FlxColor.WHITE;
    target.ambientChosen = true;
    return true;
  }

  /**
   * Niebla: empieza a `start` de la cámara y tapa todo a `end`. Sin color, la saca.
   */
  public static function setFog(scene:Dynamic, ?color:Dynamic, ?start:Float = 1, ?end:Float = 20):Bool
  {
    var target:Null<Flux3DScene> = sceneOf('set3DFog', scene);
    if (target == null) return false;
    var fog:Null<FlxColor> = colorOf(color);
    target.environment.fogStart = fog == null ? 1000000 : (start ?? 1);
    target.environment.fogEnd = fog == null ? 1000001 : (end ?? 20);
    if (fog != null) target.environment.fogColor = fog;
    return true;
  }

  /**
   * El cielo: un color, o una imagen panorámica (el doble de ancha que de alta).
   */
  public static function setSky(scene:Dynamic, sky:Dynamic):Bool
  {
    var target:Null<Flux3DScene> = sceneOf('set3DSky', scene);
    if (target == null) return false;
    if (target.sky != null)
    {
      target.remove(target.sky);
      target.sky = null;
    }
    var color:Null<FlxColor> = colorOf(sky);
    if (color != null || sky == null)
    {
      target.view.bgColor = color ?? FlxColor.TRANSPARENT;
      return true;
    }
    var texture:Null<FoxTexture> = textureOf('set3DSky', Std.string(sky));
    if (texture == null) return false;
    texture.wrapMode = FoxWrapMode.REPEAT_U_CLAMP_V;
    texture.mipFilter = FoxMipFilter.MIPNONE; // (Si no, se ve una línea donde se juntan los bordes de la imagen.)
    texture.filter = FoxTextureFilter.LINEAR;
    target.sky = new FoxPanoramaSky(null, texture);
    target.insert(0, target.sky);
    return true;
  }

  //
  // Lo que va adentro
  //

  /**
   * Un modelo `.glb`, `.gltf` u `.obj` de la carpeta `models/` del mod.
   */
  public static function makeModel(tag:String, scene:Dynamic, file:String, ?x:Float = 0, ?y:Float = 0, ?z:Float = 0, ?scale:Float = 1):Null<FoxObject>
  {
    var target:Null<Flux3DScene> = sceneOf('make3DModel', scene);
    if (target == null) return null;
    var path:Null<String> = findModel(file);
    if (path == null)
    {
      onError('make3DModel: no está el modelo "$file" (.glb, .gltf u .obj, en la carpeta models del mod).');
      return null;
    }

    var object:Null<FoxObject> = null;
    try
    {
      object = path.toLowerCase().endsWith('.obj') ? loadObj(path) : loadGltf(path);
    }
    catch (e:Dynamic)
    {
      onError('make3DModel: no se pudo leer "$path": $e');
      return null;
    }
    if (object == null)
    {
      onError('make3DModel: no se pudo leer "$path".');
      return null;
    }
    object.setScale(scale ?? 1, scale ?? 1, scale ?? 1);
    return addTo(target, tag, object, x, y, z);
  }

  static function findModel(file:Null<String>):Null<String>
  {
    if (file == null || file.length == 0) return null;
    var extensions:Array<String> = ~/\.(glb|gltf|obj)$/i.match(file) ? [''] : ['.glb', '.gltf', '.obj'];
    for (name in [file, 'models/$file'])
    {
      for (extension in extensions)
      {
        if (FoxAssets.exists(FoxLoaderUtil.filePath(name + extension))) return name + extension;
      }
    }
    return null;
  }

  static function loadGltf(path:String):Null<FoxObject>
  {
    var data = path.toLowerCase().endsWith('.glb') ? FoxGLTFLoader.loadBinary(path, FLAGS.copy()) : FoxGLTFLoader.load(path, FLAGS.copy());
    if (data == null || data.scenes == null || data.scenes.length == 0) return null;
    var model:FoxObjectGroup = data.scenes[0];
    ownMaterials(model, []);

    // Las animaciones, también: si no, el `loop` de una le cambia a todas las copias.
    var player:Null<FoxAnimationPlayer> = model.animation;
    if (player != null)
    {
      for (name in animationNames(player))
      {
        var animation:FoxAnimation = player.library.get(name);
        var own:FoxAnimation = new FoxAnimation(name, animation.duration);
        own.tracks = animation.tracks;
        player.library.set(name, own);
      }
    }
    return model;
  }

  /**
   * FoxLite guarda los archivos ya leídos, y todos los modelos del mismo archivo usan las mismas mallas y materiales.
   * Acá cada modelo queda con los suyos (los datos de la placa de video se siguen compartiendo), para poder cambiar uno solo.
   */
  static function ownMaterials(object:FoxObject, copies:Array<{from:FoxMaterial, to:FoxMaterial}>):Void
  {
    if (Std.isOfType(object, FoxModel))
    {
      var model:FoxModel = cast object;
      model.meshes = [
        for (mesh in model.meshes)
        {
          var own:FoxMesh = mesh.copy();
          own.material = ownMaterial(mesh.material, copies);
          own;
        }
      ];
    }
    if (Std.isOfType(object, FoxObjectGroup))
    {
      for (member in (cast object : FoxObjectGroup).members)
      {
        if (member != null) ownMaterials(member, copies);
      }
    }
  }

  static function ownMaterial(material:Null<FoxMaterial>, copies:Array<{from:FoxMaterial, to:FoxMaterial}>):FoxMaterial
  {
    for (copy in copies)
    {
      if (copy.from == material) return copy.to;
    }
    // Un modelo sin material se ve blanco, y no con la imagen de "falta esto".
    var own:FoxMaterial = (material == null || material == FoxRenderer.MISSING_MATERIAL) ? materialOf('', null) : material.copy();
    copies.push({from: material, to: own});
    return own;
  }

  static function loadObj(path:String):Null<FoxObject>
  {
    var model:FoxModel = new FoxModel();
    if (model.loadOBJ(path, FLAGS.copy()) == null) return null;
    ownMaterials(model, []);
    return model;
  }

  /**
   * Una caja, de un color o con una imagen.
   */
  public static function makeCube(tag:String, scene:Dynamic, ?width:Float = 1, ?height:Float = 1, ?depth:Float = 1, ?paint:Dynamic, ?repeat:Float = 1):Null<FoxObject>
  {
    var target:Null<Flux3DScene> = sceneOf('make3DCube', scene);
    if (target == null) return null;
    var model:FoxModel = new FoxModel();
    model.addMesh(new FoxCubeMesh(width ?? 1, height ?? 1, depth ?? 1, materialOf('make3DCube', paint, repeat)));
    return addTo(target, tag, model);
  }

  /**
   * Un cuadrado plano, de un color o con una imagen. `facing`: para dónde mira (`'y'` es un piso, `'z'` y `'x'` son paredes).
   */
  public static function makePlane(tag:String, scene:Dynamic, ?width:Float = 10, ?height:Float = 10, ?paint:Dynamic, ?repeat:Float = 1,
      ?facing:String = 'y'):Null<FoxObject>
  {
    var target:Null<Flux3DScene> = sceneOf('make3DPlane', scene);
    if (target == null) return null;
    var model:FoxModel = new FoxModel();
    var material:FoxMaterial = materialOf('make3DPlane', paint, repeat);
    material.culling = FoxTriangleFace.NONE;
    var face:FoxQuadFace = switch ((facing ?? 'y').toLowerCase())
    {
      case 'x': FoxQuadFace.X;
      case 'z': FoxQuadFace.Z;
      default: FoxQuadFace.Y;
    };
    model.addMesh(new FoxQuadMesh(width ?? 10, height ?? 10, material, face));
    return addTo(target, tag, model);
  }

  /**
   * Un sprite 2D adentro de la escena: un personaje (`'boyfriend'`) o un sprite de un script. Sigue siendo el mismo: hace las
   * mismas animaciones (tiene que estar en el juego, aunque sea con `visible` en `false`).
   * @param size Cuánto mide de alto en la escena (sin nada: 1 cada 100 píxeles).
   * @param light Si le llegan las luces de la escena. Con `false` se ve con sus colores de siempre.
   */
  public static function makeSprite(tag:String, scene:Dynamic, sprite:Dynamic, ?size:Float, ?x:Float = 0, ?y:Float = 0, ?z:Float = 0,
      ?light:Bool = true):Null<FoxObject>
  {
    var target:Null<Flux3DScene> = sceneOf('make3DSprite', scene);
    if (target == null) return null;
    var object:Dynamic = Std.isOfType(sprite, String) ? findObject(sprite) : sprite;
    if (!Std.isOfType(object, FlxSprite))
    {
      onError('make3DSprite: no hay un sprite "$sprite".');
      return null;
    }
    var source:FlxSprite = object;
    var problem:Null<String> = spriteProblem(source);
    if (problem != null)
    {
      onError('make3DSprite: "$sprite" $problem');
      return null;
    }
    var tall:Float = source.frameHeight * Math.abs(source.scale.y);
    var pixelSize:Float = (size == null || size <= 0 || tall <= 0) ? 0.01 : size / tall;
    return addTo(target, tag, new Flux3DSprite(source, pixelSize, light == false ? FLAGS.concat(['UNSHADED']) : FLAGS), x, y, z);
  }

  /**
   * Un grupo vacío: lo que se crea con el nombre del grupo en vez del de la escena se mueve y gira con él.
   */
  public static function makeGroup(tag:String, scene:Dynamic, ?x:Float = 0, ?y:Float = 0, ?z:Float = 0):Null<FoxObject>
  {
    var target:Null<Flux3DScene> = sceneOf('make3DGroup', scene);
    return target == null ? null : addTo(target, tag, new Flux3DGroup(target), x, y, z);
  }

  /**
   * Una luz. `type`: `'sun'` (pareja, desde lejos: los tres números son sus ángulos), `'point'` (un foco), `'spot'` (un reflector)
   * o `'area'`.
   */
  public static function addLight(tag:String, scene:Dynamic, type:String, ?color:Dynamic, ?energy:Float = 1, ?x:Float, ?y:Float, ?z:Float,
      ?shadow:Bool = false):Null<FoxObject>
  {
    var target:Null<Flux3DScene> = sceneOf('add3DLight', scene);
    if (target == null) return null;
    var paint:FlxColor = colorOf(color) ?? FlxColor.WHITE;
    var power:Float = energy ?? 1;
    var light:Null<FoxBaseLight> = switch ((type ?? 'sun').toLowerCase())
    {
      case 'sun' | 'directional': new FoxDirectionalLight(0, 0, 0, paint, power, shadow == true, 30);
      case 'point': new FoxPointLight(0, 0, 0, paint, power);
      case 'spot': new FoxSpotLight(0, 0, 0, paint, power, 15, 1, 45, shadow == true);
      case 'area': new FoxAreaLight(0, 0, 0, paint, power);
      default: null;
    };
    if (light == null)
    {
      onError('add3DLight: no existe la luz "$type" (sun, point, spot o area).');
      return null;
    }
    // Con la luz de ambiente en blanco no se notan las demás luces: baja sola con la primera.
    if (!target.ambientChosen)
    {
      target.ambientChosen = true;
      target.environment.ambientLight = 0xFF666666;
    }
    if (Std.isOfType(light, FoxDirectionalLight))
    {
      turn(light, x ?? -50, y ?? 30, z ?? 0);
      return addTo(target, tag, light);
    }
    return addTo(target, tag, light, x ?? 0, y ?? 3, z ?? 0);
  }

  //
  // Cambiar lo que ya está
  //

  public static function setPosition(object:Dynamic, ?x:Float, ?y:Float, ?z:Float):Bool
  {
    var target:Null<FoxObject> = objectOf('set3DPosition', object);
    if (target == null) return false;
    place(target, x, y, z);
    return true;
  }

  /**
   * Los ángulos, en grados.
   */
  public static function setAngle(object:Dynamic, ?x:Float, ?y:Float, ?z:Float):Bool
  {
    var target:Null<FoxObject> = objectOf('set3DAngle', object);
    if (target == null) return false;
    turn(target, x, y, z);
    return true;
  }

  /**
   * El tamaño. Con un solo número, crece parejo.
   */
  public static function setScale(object:Dynamic, x:Float, ?y:Float, ?z:Float):Bool
  {
    var target:Null<FoxObject> = objectOf('set3DScale', object);
    if (target == null) return false;
    target.setScale(x, y ?? x, z ?? x);
    return true;
  }

  /**
   * Tiñe un objeto (o el color de una luz). Los ocho números (`80FF0000`) sirven para hacerlo transparente.
   */
  public static function setColor(object:Dynamic, color:Dynamic):Bool
  {
    var target:Null<FoxObject> = objectOf('set3DColor', object);
    if (target == null) return false;
    var paint:FlxColor = colorOf(color) ?? FlxColor.WHITE;
    if (Std.isOfType(target, FoxBaseLight))
    {
      (cast target : FoxBaseLight).colorHex = paint;
      return true;
    }
    eachMaterial(target, function(material:FoxMaterial) {
      material.setColor(paint);
      if (paint.alpha < 255 && material.blendMode == FoxBlendMode.NONE) material.blendMode = FoxBlendMode.MIX;
    });
    return true;
  }

  public static function setTexture(object:Dynamic, image:String, ?repeat:Float = 1):Bool
  {
    var target:Null<FoxObject> = objectOf('set3DTexture', object);
    if (target == null) return false;
    var texture:Null<FoxTexture> = textureOf('set3DTexture', image);
    if (texture == null) return false;
    eachMaterial(target, function(material:FoxMaterial) {
      material.textures.set('bitmap', texture);
      material.setParam('uvScale', [repeat ?? 1, repeat ?? 1]);
      // (El material de un color no lee imágenes: se cambia su shader por uno que sí.)
      if (material.shader != null && material.shader.shaderDefines.contains('SOLID')) material.shader = FoxShader.fromAsset(FoxShader.BASIC, FLAGS);
    });
    return true;
  }

  public static function removeObject(tag:String):Bool
  {
    var object:Dynamic = variables().get(tag);
    if (!Std.isOfType(object, FoxObject)) return false;
    var target:FoxObject = object;
    if (Std.isOfType(target.parent, FoxObjectGroup)) (cast target.parent : FoxObjectGroup).remove(target, true);
    else
      target.scene?.remove(target);
    target.destroy();
    variables().remove(tag);
    return true;
  }

  //
  // Animaciones de los modelos
  //

  /**
   * Una animación del modelo (sin nombre, la primera).
   */
  public static function playAnimation(object:Dynamic, ?name:String, ?loop:Bool = false, ?speed:Float = 1, ?reversed:Bool = false):Bool
  {
    var target:Null<FoxObject> = objectOf('play3DAnimation', object);
    if (target == null) return false;
    var player:Null<FoxAnimationPlayer> = target.animation;
    if (player == null)
    {
      onError('play3DAnimation: ese modelo no tiene animaciones.');
      return false;
    }
    if (name == null || name.length == 0) name = animationNames(player)[0];
    var animation = name == null ? null : player.getAnimation(name);
    if (animation == null)
    {
      onError('play3DAnimation: no existe la animación "$name". Tiene: ${animationNames(player).join(', ')}');
      return false;
    }
    animation.loop = loop == true;
    player.timeScale = speed ?? 1;
    player.play(name, null, reversed == true);
    return true;
  }

  public static function stopAnimation(object:Dynamic):Bool
  {
    var target:Null<FoxObject> = objectOf('stop3DAnimation', object);
    target?.animation?.stop();
    return target != null;
  }

  public static function getAnimations(object:Dynamic):Array<String>
  {
    var player:Null<FoxAnimationPlayer> = objectOf('get3DAnimations', object)?.animation;
    return player == null ? [] : animationNames(player);
  }

  static function animationNames(player:FoxAnimationPlayer):Array<String>
  {
    var names:Array<String> = [for (name in player.library.keys()) name];
    names.sort(Reflect.compare);
    return names;
  }

  //
  // Ayudas
  //

  static function sceneOf(from:String, scene:Dynamic):Null<Flux3DScene>
  {
    var found:Dynamic = Std.isOfType(scene, String) ? variables().get(scene) : scene;
    parentGroup = null;
    if (Std.isOfType(found, Flux3DGroup))
    {
      parentGroup = found;
      return parentGroup.home;
    }
    if (Std.isOfType(found, Flux3DScene)) return found;
    onError('$from: no hay una escena 3D "$scene" (se crea con make3DScene).');
    return null;
  }

  /**
   * El grupo donde va lo que se está creando (cuando en vez de la escena se pasó un grupo).
   */
  static var parentGroup:Null<Flux3DGroup> = null;

  static function objectOf(from:String, object:Dynamic):Null<FoxObject>
  {
    var found:Dynamic = Std.isOfType(object, String) ? variables().get(object) : object;
    if (Std.isOfType(found, FoxObject)) return found;
    onError('$from: no hay un objeto 3D "$object".');
    return null;
  }

  static function addTo(scene:Flux3DScene, tag:String, object:FoxObject, ?x:Float, ?y:Float, ?z:Float):FoxObject
  {
    var group:Null<Flux3DGroup> = parentGroup;
    removeObject(tag);
    place(object, x, y, z);
    if (group != null) group.add(object);
    else
      scene.add(object);
    variables().set(tag, object);
    return object;
  }

  static function place(object:FoxObject, ?x:Float, ?y:Float, ?z:Float):Void
  {
    if (x != null) object.x = x;
    if (y != null) object.y = y;
    if (z != null) object.z = z;
  }

  static function turn(object:FoxObject, ?x:Float, ?y:Float, ?z:Float):Void
  {
    if (x != null) object.angleX = x;
    if (y != null) object.angleY = y;
    if (z != null) object.angleZ = z;
  }

  static function eachMaterial(object:FoxObject, func:FoxMaterial->Void):Void
  {
    if (Std.isOfType(object, FoxModel))
    {
      for (mesh in (cast object : FoxModel).meshes)
      {
        if (mesh?.material != null) func(mesh.material);
      }
    }
    if (Std.isOfType(object, FoxObjectGroup))
    {
      for (member in (cast object : FoxObjectGroup).members)
      {
        if (member != null) eachMaterial(member, func);
      }
    }
  }

  /**
   * El material de una caja o un piso: un color, una imagen, o blanco.
   */
  static function materialOf(from:String, paint:Dynamic, ?repeat:Float):FoxMaterial
  {
    // (`facade` puede ser un color o una imagen: si está la imagen, es la imagen.)
    var isImage:Bool = Std.isOfType(paint, String) && FoxAssets.exists(FoxLoaderUtil.imagePath(paint));
    var color:Null<FlxColor> = isImage ? null : colorOf(paint);
    var texture:Null<FoxTexture> = (color != null || paint == null) ? null : textureOf(from, Std.string(paint));
    if (texture == null)
    {
      var solid:FoxMaterial = FoxMaterial.createBasic(FLAGS.concat(['SOLID']));
      var tint:FlxColor = color ?? FlxColor.WHITE;
      solid.setColor(tint);
      if (tint.alpha < 255) solid.blendMode = FoxBlendMode.MIX;
      return solid;
    }
    var material:FoxMaterial = FoxMaterial.createBasic(FLAGS, ['bitmap' => texture]);
    material.setParam('uvScale', [repeat ?? 1, repeat ?? 1]);
    material.blendMode = FoxBlendMode.PREMULTIPLIED_ALPHA;
    material.alphaScissor = 0.05;
    return material;
  }

  static function textureOf(from:String, image:String):Null<FoxTexture>
  {
    var path:String = FoxLoaderUtil.imagePath(image);
    if (!FoxAssets.exists(path))
    {
      onError('$from: no está la imagen "$image".');
      return null;
    }
    var texture:Null<FoxTexture> = FoxTexture.fromImageRaw(path, true);
    if (texture == null) return null;
    texture.wrapMode = FoxWrapMode.REPEAT;
    texture.mipFilter = FoxMipFilter.MIPLINEAR;
    texture.filter = FoxTextureFilter.ANISOTROPIC4X;
    return texture;
  }

  /**
   * Un color (`'FF0000'`, `'#FF0000'`, `'0xFFFF0000'` o un número), o `null` si no es un color.
   */
  static function colorOf(value:Dynamic):Null<FlxColor>
  {
    if (value == null) return null;
    if (Std.isOfType(value, Int) || Std.isOfType(value, Float))
    {
      var number:FlxColor = Std.int(value);
      return number.alpha == 0 ? 0xFF000000 | (number : Int) : number;
    }
    var text:String = Std.string(value).trim();
    if (!~/^(#|0x)?([0-9a-f]{6}|[0-9a-f]{8})$/i.match(text)) return null;
    return FlxColor.fromString(text.startsWith('0x') || text.startsWith('0X') || text.startsWith('#') ? text : '#$text');
  }
}

/**
 * Flux: el grupo de `make3DGroup`, que sabe en qué escena está.
 */
class Flux3DGroup extends FoxObjectGroup
{
  public var home(default, null):Flux3DScene;

  public function new(home:Flux3DScene)
  {
    super();
    this.home = home;
    name = 'Flux3DGroup';
  }
}
#end
