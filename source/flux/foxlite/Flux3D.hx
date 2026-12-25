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
import flux.vendor.parallaxlt.ParallaxSprite;
import foxlite.renderer.FoxRenderer;
import foxlite.sky.FoxPanoramaSky;
import foxlite.texture.FoxMipFilter;
import foxlite.texture.FoxTexture;
import foxlite.texture.FoxTextureFilter;
import foxlite.texture.FoxWrapMode;
import flux.foxlite.Flux3DPhysics.Flux3DBody;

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
   * Agrega la escena al juego: adelante de todo, o atrás de los personajes. Lo conecta cada engine.
   */
  public static dynamic function addScene(scene:FlxSprite, front:Bool):Void
    FlxG.state.add(scene);

  /**
   * Una imagen de los mods o del juego (`images/<nombre>.png`), o `null`. Lo conecta cada engine.
   */
  public static dynamic function imageOf(name:String):Dynamic
    return null;

  /**
   * Llama a una función de todos los scripts de la canción. Lo conecta cada engine.
   */
  public static dynamic function callScripts(name:String, args:Array<Dynamic>):Void {}

  /**
   * Los materiales pueden tener niebla (ver `Flux3DScene`).
   */
  static final FLAGS:Array<String> = ['FOG'];

  /**
   * Todas las funciones, por su nombre.
   */
  public static function functions():Map<String, Dynamic>
  {
    var all:Map<String, Dynamic> = own();
    #if FLUX3DRTX_ALLOWED
    for (name => func in flux.rtx.FluxRtx.functions()) all.set(name, func); // makeRTXScene, makeRTXModel...
    #end
    return all;
  }

  static function own():Map<String, Dynamic>
  {
    return [
      'make3DScene' => makeScene,
      'add3DScene' => addSceneTo,
      'make3DModel' => makeModel,
      'make3DCube' => makeCube,
      'make3DPlane' => makePlane,
      'make3DShape' => makeShape,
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
      'remove3DObject' => removeObject,
      'add3DPhysics' => addPhysics,
      'add3DBody' => addBody,
      'set3DVelocity' => setVelocity,
      'push3D' => push,
      'is3DGrounded' => isGrounded,
      'tilt3D' => tilt,
      'makeParallaxSprite' => makeParallax,
      'setParallax' => setParallax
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
    var old:Dynamic = tag == null ? null : variables().get(tag);
    if (Std.isOfType(old, Flux3DScene)) (old : Flux3DScene).destroy();
    var scene:Flux3DScene = new Flux3DScene(Std.int(Math.max(1, width ?? 1280)), Std.int(Math.max(1, height ?? 720)));
    if (!scene.renderTargets.get('default').complete)
    {
      onError('make3DScene: la placa de video (${FoxRenderer.glDeviceName}) no aceptó una escena de ${scene.frameWidth}x${scene.frameHeight}.');
      scene.destroy();
      return null;
    }
    if (tag != null) variables().set(tag, scene);
    return scene;
  }

  /**
   * Agrega la escena al juego (es lo mismo que `addLuaSprite`, pero también sirve en los menús).
   */
  public static function addSceneTo(scene:Dynamic, ?front:Bool = false):Bool
  {
    var target:Null<Flux3DScene> = sceneOf('add3DScene', scene);
    if (target == null) return false;
    addScene(target, front == true);
    return true;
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
    var object:Null<FoxObject> = readModel('make3DModel', file);
    if (object == null) return null;
    object.setScale(scale ?? 1, scale ?? 1, scale ?? 1);
    return addTo(target, tag, object, x, y, z);
  }

  /**
   * Lee un modelo sin agregarlo a ninguna escena. Si no se puede, avisa y devuelve `null`.
   */
  @:allow(flux.foxlite)
  static function readModel(from:String, file:String):Null<FoxObject>
  {
    var other:EReg = ~/\.(dae|awd|fbx|3ds|md2|md5|md5mesh|blend|stl)$/i;
    if (file != null && other.match(file))
    {
      onError('$from: los modelos .${other.matched(1)} no se pueden leer. Con Blender se pasa a .glb: "$file".');
      return null;
    }
    var path:Null<String> = findModel(file);
    if (path == null)
    {
      onError('$from: no está el modelo "$file" (.glb, .gltf u .obj, en la carpeta models del mod).');
      return null;
    }

    var object:Null<FoxObject> = null;
    try
    {
      object = path.toLowerCase().endsWith('.obj') ? loadObj(path) : loadGltf(path);
    }
    catch (e:Dynamic)
    {
      onError('$from: no se pudo leer "$path": $e');
      return null;
    }
    if (object == null) onError('$from: no se pudo leer "$path".');
    return object;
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
   * Una forma: `'sphere'`, `'cylinder'`, `'cone'`, `'torus'` (una dona) o `'capsule'`. De un color o con una imagen.
   * @param height Cuánto mide de alto (sin nada, lo mismo que de ancho; la dona, un tercio).
   * @param sides Cuántos lados tiene: con pocos se ve cuadrada, como en los juegos viejos.
   */
  public static function makeShape(tag:String, scene:Dynamic, shape:String, ?width:Float = 1, ?height:Float, ?paint:Dynamic, ?repeat:Float = 1,
      ?sides:Int = 24):Null<FoxObject>
  {
    var target:Null<Flux3DScene> = sceneOf('make3DShape', scene);
    if (target == null) return null;
    var kind:Null<String> = Flux3DShape.NAMES.get((shape ?? 'sphere').toLowerCase());
    if (kind == null)
    {
      onError('make3DShape: no existe la forma "$shape" (sphere, cylinder, cone, torus o capsule).');
      return null;
    }
    var wide:Float = width ?? 1;
    var tall:Float = height ?? switch (kind)
    {
      case 'torus': wide / 3;
      case 'capsule': wide * 2;
      default: wide;
    };
    var model:FoxModel = new FoxModel();
    model.addMesh(new Flux3DShape(kind, wide, tall, sides ?? 24, materialOf('make3DShape', paint, repeat)));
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
    if (Std.isOfType(source, flixel.text.FlxText)) @:privateAccess (cast source : flixel.text.FlxText).regenGraphic();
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
    var sprite:Null<FlxSprite> = spriteOf(object);
    if (sprite != null) // un sprite que no está en una escena: solo la profundidad es de 3D
    {
      if (x != null) sprite.x = x;
      if (y != null) sprite.y = y;
      var effect:Null<Flux3DTilt> = tiltOf('set3DPosition', object, sprite);
      if (effect != null && z != null) effect.z = z;
      return effect != null;
    }
    var target:Null<FoxObject> = objectOf('set3DPosition', object);
    if (target == null) return false;
    place(target, x, y, z);
    return true;
  }

  /**
   * Los ángulos, en grados. También gira en 3D un sprite común (`'boyfriend'`), sin escena.
   */
  public static function setAngle(object:Dynamic, ?x:Float, ?y:Float, ?z:Float):Bool
  {
    var sprite:Null<FlxSprite> = spriteOf(object);
    if (sprite != null)
    {
      var effect:Null<Flux3DTilt> = tiltOf('set3DAngle', object, sprite);
      if (effect == null) return false;
      if (x != null) effect.angleX = x;
      if (y != null) effect.angleY = y;
      if (z != null) sprite.angle = z;
      return true;
    }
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

  public static function removeObject(object:Dynamic):Bool
  {
    var found:Dynamic = Std.isOfType(object, String) ? variables().get(object) : object;
    if (!Std.isOfType(found, FoxObject)) return false;
    var target:FoxObject = found;
    if (Std.isOfType(target.parent, FoxObjectGroup)) (cast target.parent : FoxObjectGroup).remove(target, true);
    else
      target.scene?.remove(target);
    target.destroy();
    for (name => value in variables().copy())
    {
      if (value == target) variables().remove(name);
    }
    return true;
  }

  //
  // Sprites en 3D sin escena
  //

  /**
   * Gira un sprite del juego en 3D con perspectiva (un personaje, un texto, un fondo). Queda como variable con su nombre, así
   * que se puede animar: `startTween('t', 'giro', {angleY = 360}, 2, {})`. También tiene `z`, `distance`, `shade`, `pivotX` y `pivotY`.
   */
  public static function tilt(tag:String, sprite:Dynamic, ?angleX:Float, ?angleY:Float, ?z:Float):Null<Flux3DTilt>
  {
    var target:Null<FlxSprite> = spriteOf(sprite);
    if (target == null)
    {
      onError('tilt3D: no hay un sprite "$sprite".');
      return null;
    }
    var effect:Null<Flux3DTilt> = tiltOf('tilt3D', sprite, target);
    if (effect == null) return null;
    if (angleX != null) effect.angleX = angleX;
    if (angleY != null) effect.angleY = angleY;
    if (z != null) effect.z = z;
    if (tag != null && tag.length > 0) variables().set(tag, effect);
    return effect;
  }

  static function tiltOf(from:String, name:Dynamic, sprite:FlxSprite):Null<Flux3DTilt>
    return Flux3DTilt.of(sprite, (problem) -> onError('$from: "$name" $problem'));

  /**
   * Un sprite del juego (que no es una escena), o `null`.
   */
  static function spriteOf(object:Dynamic):Null<FlxSprite>
  {
    if (Std.isOfType(object, String))
    {
      var saved:Dynamic = variables().get(object);
      object = saved != null ? saved : findObject(object);
    }
    return Std.isOfType(object, FlxSprite) && !Std.isOfType(object, Flux3DScene) ? object : null;
  }

  /**
   * Un sprite de parallaxLT (It'z Miles): un piso, un techo o una pared que se deforma con la cámara y parece 3D.
   * Se agrega como los demás (`addLuaSprite`) y se ajusta con `setParallax`.
   */
  public static function makeParallax(tag:String, image:String, ?x:Float = 0, ?y:Float = 0):Null<ParallaxSprite>
  {
    var graphic:Dynamic = imageOf(image);
    if (graphic == null)
    {
      onError('makeParallaxSprite: no está la imagen "$image".');
      return null;
    }
    var old:Dynamic = tag == null ? null : variables().get(tag);
    if (Std.isOfType(old, ParallaxSprite)) (old : ParallaxSprite).destroy();
    var sprite:ParallaxSprite = new ParallaxSprite(x ?? 0, y ?? 0, graphic);
    sprite.antialiasing = true;
    sprite.fixate();
    if (tag != null) variables().set(tag, sprite);
    return sprite;
  }

  /**
   * Cómo se deforma: el punto de la cámara donde se ve derecho y el `scrollFactor` de sus dos bordes (el de atrás y el de adelante).
   * @param direction `'horizontal'` (pisos y techos) o `'vertical'` (paredes).
   */
  public static function setParallax(sprite:Dynamic, ?anchorX:Float = 0, ?anchorY:Float = 0, ?backX:Float = 1, ?backY:Float = 1, ?frontX:Float = 1.1,
      ?frontY:Float = 1.1, ?direction:String = 'horizontal'):Bool
  {
    var target:Null<FlxSprite> = spriteOf(sprite);
    if (!Std.isOfType(target, ParallaxSprite))
    {
      onError('setParallax: no hay un sprite de makeParallaxSprite "$sprite".');
      return false;
    }
    (cast target : ParallaxSprite).fixate(Std.int(anchorX ?? 0), Std.int(anchorY ?? 0), backX ?? 1, backY ?? 1, frontX ?? 1.1, frontY ?? 1.1,
      direction ?? 'horizontal');
    return true;
  }

  //
  // Física
  //

  /**
   * Le pone física a una escena: gravedad y un piso (con `false`, sin piso). Después, `add3DBody` a cada cosa que se mueve o choca.
   */
  public static function addPhysics(scene:Dynamic, ?gravity:Float, ?floor:Dynamic):Null<Flux3DPhysics>
  {
    var target:Null<Flux3DScene> = sceneOf('add3DPhysics', scene);
    return target == null ? null : physicsOf(target, gravity, floor);
  }

  static function physicsOf(scene:Flux3DScene, ?gravity:Float, ?floor:Dynamic):Flux3DPhysics
  {
    var world:Flux3DPhysics = Std.isOfType(scene.physicsWorld, Flux3DPhysics) ? cast scene.physicsWorld : new Flux3DPhysics();
    if (scene.physicsWorld != world)
    {
      scene.physicsWorld = world;
      world.onHit = (a, b, speed) -> callScripts('on3DHit', [a.tag, b == null ? 'floor' : b.tag, speed]);
    }
    if (gravity != null) world.gravity = gravity;
    if (Std.isOfType(floor, Bool)) world.floor = floor == true ? 0 : null; // (0 y false no son lo mismo)
    else if (floor != null) world.floor = floor;
    return world;
  }

  /**
   * Un objeto con física. Su tamaño sale de sus mallas.
   * @param mass Cuánto pesa; con 0 no lo mueve nada (una pared).
   * @param shape `'box'` o `'sphere'`. Sin nada, una pelota si se hizo con `make3DShape(..., 'sphere')`.
   */
  public static function addBody(object:Dynamic, ?mass:Float = 1, ?bounce:Float, ?shape:String):Null<Flux3DBody>
  {
    var target:Null<FoxObject> = objectOf('add3DBody', object);
    if (target == null) return null;
    var scene:Null<Flux3DScene> = homeOf(target);
    if (scene == null)
    {
      onError('add3DBody: "$object" tiene que estar suelto en la escena, no adentro de un grupo.');
      return null;
    }
    var world:Flux3DPhysics = physicsOf(scene);
    var body:Null<Flux3DBody> = world.bodyOf(target);
    if (body == null)
    {
      body = new Flux3DBody(target);
      world.bodies.push(body);
      for (name => value in variables())
      {
        if (value == target) body.tag = name;
      }
      if (shape == null && isBall(target)) shape = 'sphere';
    }
    if (mass != null) body.mass = mass;
    if (bounce != null) body.bounce = bounce;
    if (shape != null && Flux3DShape.NAMES.get(shape.toLowerCase()) == 'sphere') body.makeRound();
    return body;
  }

  static function isBall(object:FoxObject):Bool
  {
    if (!Std.isOfType(object, FoxModel)) return false;
    var meshes:Array<FoxMesh> = (cast object : FoxModel).meshes;
    return meshes.length == 1 && Std.isOfType(meshes[0], Flux3DShape) && (cast meshes[0] : Flux3DShape).kind == 'sphere';
  }

  static function homeOf(object:FoxObject):Null<Flux3DScene>
    return object.parent == null && Std.isOfType(object.scene, Flux3DScene) ? cast object.scene : null;

  static function bodyOf(from:String, object:Dynamic):Null<Flux3DBody>
  {
    if (Std.isOfType(object, Flux3DBody)) return object;
    var target:Null<FoxObject> = objectOf(from, object);
    var world:Null<Flux3DPhysics> = target == null ? null : Std.downcast(homeOf(target)?.physicsWorld, Flux3DPhysics);
    var body:Null<Flux3DBody> = world?.bodyOf(target);
    if (target != null && body == null) onError('$from: "$object" no tiene física (se le pone con add3DBody).');
    return body;
  }

  /**
   * La velocidad, en unidades por segundo. Lo que no se pasa queda como estaba.
   */
  public static function setVelocity(object:Dynamic, ?x:Float, ?y:Float, ?z:Float):Bool
  {
    var body:Null<Flux3DBody> = bodyOf('set3DVelocity', object);
    if (body == null) return false;
    if (x != null) body.vx = x;
    if (y != null) body.vy = y;
    if (z != null) body.vz = z;
    return true;
  }

  /**
   * Un empujón (`push3D('pelota', 0, 6)` la hace saltar).
   */
  public static function push(object:Dynamic, ?x:Float = 0, ?y:Float = 0, ?z:Float = 0):Bool
  {
    var body:Null<Flux3DBody> = bodyOf('push3D', object);
    body?.push(x ?? 0, y ?? 0, z ?? 0);
    return body != null;
  }

  public static function isGrounded(object:Dynamic):Bool
    return bodyOf('is3DGrounded', object)?.grounded == true;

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

  /**
   * @param tag Con qué nombre queda guardado. Los lenguajes que usan los objetos directo pueden no ponerle ninguno.
   */
  static function addTo(scene:Flux3DScene, tag:Null<String>, object:FoxObject, ?x:Float, ?y:Float, ?z:Float):FoxObject
  {
    var group:Null<Flux3DGroup> = parentGroup;
    if (tag != null) removeObject(tag);
    place(object, x, y, z);
    if (group != null) group.add(object);
    else
      scene.add(object);
    if (tag != null) variables().set(tag, object);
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
    eachMesh(object, function(mesh) {
      if (mesh.material != null) func(mesh.material);
    });
  }

  @:allow(flux.foxlite)
  static function eachMesh(object:FoxObject, func:FoxMesh->Void):Void
  {
    if (Std.isOfType(object, FoxModel))
    {
      for (mesh in (cast object : FoxModel).meshes)
      {
        if (mesh != null) func(mesh);
      }
    }
    if (Std.isOfType(object, FoxObjectGroup))
    {
      for (member in (cast object : FoxObjectGroup).members)
      {
        if (member != null) eachMesh(member, func);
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
