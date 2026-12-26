package flux3drtx.flixel;

import flixel.FlxCamera;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.util.FlxColor;
import flux3drtx.gl.RtxGpu;
import flux3drtx.model.RtxMaterial;
import flux3drtx.model.RtxMesh;
import flux3drtx.model.RtxShapes;
import flux3drtx.model.RtxTexture;
import flux3drtx.scene.RtxActor;
import flux3drtx.scene.RtxCamera;
import flux3drtx.scene.RtxLight;
import flux3drtx.scene.RtxModel;
import flux3drtx.scene.RtxNode;
import flux3drtx.scene.RtxWorld;

/**
 * Las funciones del motor para los scripts, para usarlo sin conocer sus clases (sobre todo desde Lua):
 *
 *   makeRTXScene('escena', 'high')
 *   makeRTXShape('piso', 'escena', 'floor', 20, 20)
 *   makeRTXModel('casa', 'escena', 'casa', 0, 0, -3)
 *   addRTXLight('lampara', 'escena', 'point', 'FF8040', 5, 0, 2, 0)
 *   addRTXScene('escena', false)
 *
 * Cada cosa queda como variable con su nombre, así que también sirven las funciones de siempre del engine: `setProperty('casa.angleY', 45)`,
 * `doTweenX('t', 'casa', 3, 1)`... En los demás lenguajes devuelven el objeto, y donde dice un nombre también se puede pasar el objeto.
 */
class RtxFunctions
{
  static final own:Map<String, Dynamic> = [];

  /**
   * Las variables de los scripts (donde quedan los sprites de Lua). Lo conecta cada engine.
   */
  public static dynamic function variables():Map<String, Dynamic>
    return own;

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
   * Agrega la escena al juego: adelante de todo, o atrás de los personajes. Lo conecta cada engine.
   */
  public static dynamic function addScene(scene:RtxScene, front:Bool):Void
    FlxG.state.add(scene);

  /**
   * La calidad que eligió el jugador (`auto` si no eligió). Lo conecta cada engine.
   */
  public static dynamic function preferredQuality():String
    return 'auto';

  /**
   * Por qué un sprite no se puede poner en una escena, o `null` si se puede. Lo conecta cada engine.
   */
  public static dynamic function spriteProblem(sprite:FlxSprite):Null<String>
    return null;

  /**
   * El que lee las notas del juego, o `null` si ahora no hay una canción. Lo conecta cada engine que no sea como Psych.
   */
  public static dynamic function makeReader():Null<RtxNoteReader>
  {
    if (RtxPsychNotes.currentGame() == null) return null;
    var reader:RtxNoteReader = new RtxPsychNotes();
    #if flux3drtx_funkinmodchart
    reader.paths.push(new RtxFunkinModchart());
    #end
    return reader;
  }

  /**
   * Pone las notas en 3D en el HUD, en el lugar de las de siempre. Lo conecta cada engine que no sea como Psych.
   */
  public static dynamic function addNotes(notes:RtxNotes):Void
  {
    var game:Dynamic = RtxPsychNotes.currentGame();
    var hud:Null<FlxCamera> = Reflect.field(game, 'camHUD');
    if (hud != null) notes.cameras = [hud];
    var group:Dynamic = Reflect.field(game, 'noteGroup');
    if (group == null) group = Reflect.field(game, 'notes');
    var at:Int = FlxG.state.members.indexOf(group);
    if (at < 0) FlxG.state.add(notes);
    else FlxG.state.insert(at + 1, notes);
  }

  /**
   * Todas las funciones, por su nombre.
   */
  public static function functions():Map<String, Dynamic>
  {
    return [
      'makeRTXScene' => makeScene,
      'addRTXScene' => addSceneTo,
      'setRTXQuality' => setQuality,
      'getRTXInfo' => getInfo,
      'canTraceRTX' => canTrace,
      'setRTXCamera' => setCamera,
      'setRTXCameraTarget' => setCameraTarget,
      'followRTXCamera' => followCamera,
      'setRTXSun' => setSun,
      'setRTXSky' => setSky,
      'setRTXAmbient' => setAmbient,
      'setRTXFog' => setFog,
      'setRTXMirror' => setMirror,
      'setRTXLook' => setLook,
      'makeRTXModel' => makeModel,
      'makeRTXShape' => makeShape,
      'makeRTXSprite' => makeSprite,
      'reflectRTXSprite' => reflectSprite,
      'makeRTXGroup' => makeGroup,
      'addRTXLight' => addLight,
      'setRTXPosition' => setPosition,
      'setRTXAngle' => setAngle,
      'setRTXScale' => setScale,
      'setRTXMaterial' => setMaterial,
      'getRTXPart' => getPart,
      'getRTXParts' => getParts,
      'playRTXAnimation' => playAnimation,
      'stopRTXAnimation' => stopAnimation,
      'getRTXAnimations' => getAnimations,
      'setRTXMorph' => setMorph,
      'removeRTXObject' => removeObject,
      'makeRTXNotes' => makeNotes,
      'setRTXNotes' => setNotes,
      'removeRTXNotes' => removeNotes
    ];
  }

  //
  // La escena
  //

  /**
   * Crea una escena. Se agrega al juego con `addRTXScene`, o como cualquier sprite.
   * @param quality `low`, `medium`, `high`, `rtx`, `ultra` o `auto`.
   * @param width El tamaño con el que se dibuja (siempre ocupa toda la pantalla).
   */
  public static function makeScene(tag:String, ?quality:String, ?width:Int, ?height:Int):Null<RtxScene>
  {
    if (!RtxScene.start())
    {
      onError('makeRTXScene: este dispositivo no puede dibujar escenas en 3D (hace falta OpenGL 3.0 o más).');
      return null;
    }
    var old:Dynamic = tag == null ? null : variables().get(tag);
    if (Std.isOfType(old, RtxScene)) (old : RtxScene).destroy();
    RtxGpu.warn = function(message) onError('[RTX] $message');
    var scene:RtxScene = new RtxScene(quality == null || quality == '' ? preferredQuality() : quality, width == null ? 0 : width, height == null ? 0 : height);
    if (!scene.isWorking())
    {
      scene.destroy();
      return null;
    }
    if (tag != null) variables().set(tag, scene);
    return scene;
  }

  public static function addSceneTo(scene:Dynamic, ?front:Bool = false):Bool
  {
    var target:Null<RtxScene> = sceneOf('addRTXScene', scene);
    if (target == null) return false;
    addScene(target, front == true);
    return true;
  }

  public static function setQuality(scene:Dynamic, quality:String):Bool
  {
    var target:Null<RtxScene> = sceneOf('setRTXQuality', scene);
    if (target == null) return false;
    target.quality = quality;
    return true;
  }

  /**
   * La placa de video y si puede con los rayos.
   */
  public static function getInfo():String
    return RtxScene.start() ? '${RtxGpu.name}, GLSL ${RtxGpu.glsl}, ${RtxGpu.canTrace ? 'con rayos' : 'sin rayos'}' : 'sin 3D';

  /**
   * Si la placa puede con los rayos (OpenGL 3.3 o más).
   */
  public static function canTrace():Bool
    return RtxScene.start() && RtxGpu.canTrace;

  /**
   * Pone la cámara. Lo que no se pasa queda como estaba. Mira para el lado de las Z negativas.
   */
  public static function setCamera(scene:Dynamic, ?x:Float, ?y:Float, ?z:Float, ?angleX:Float, ?angleY:Float, ?angleZ:Float, ?fov:Float):Bool
  {
    var target:Null<RtxScene> = sceneOf('setRTXCamera', scene);
    if (target == null) return false;
    place(target.view, x, y, z);
    turn(target.view, angleX, angleY, angleZ);
    if (fov != null) target.view.fov = fov;
    return true;
  }

  public static function setCameraTarget(scene:Dynamic, x:Float, y:Float, z:Float):Bool
  {
    var target:Null<RtxScene> = sceneOf('setRTXCameraTarget', scene);
    if (target == null) return false;
    target.view.lookAt(x, y, z);
    return true;
  }

  /**
   * Hace que la escena copie la cámara del juego: los personajes quedan parados en ella. Con `null`, deja de copiarla.
   * @param x El punto del juego donde está el centro de la escena, a la altura de los pies.
   * @param scale Cuántos píxeles son un metro.
   * @param distance A cuántos metros de los personajes está la cámara.
   * @param height Cuánto más arriba se paran los ojos.
   */
  public static function followCamera(scene:Dynamic, ?x:Float, ?y:Float, ?scale:Float = 100, ?distance:Float = 10, ?height:Float = 0, ?camera:FlxCamera):Bool
  {
    var target:Null<RtxScene> = sceneOf('followRTXCamera', scene);
    if (target == null) return false;
    if (x == null) target.follow(null);
    else
      target.follow(camera == null ? FlxG.camera : camera, x, y == null ? 0 : y, or(scale, 100), or(distance, 10), or(height, 0));
    return true;
  }

  /**
   * El sol.
   * @param power Cuánta luz da: 0 es de noche.
   * @param height A qué altura está, en grados (90 es el mediodía).
   * @param side De qué lado viene: 0 es de atrás de la cámara, 90 de la derecha, -90 de la izquierda.
   * @param softness Cuán borrosa es su sombra.
   */
  public static function setSun(scene:Dynamic, ?color:Dynamic, ?power:Float, ?height:Float, ?side:Float, ?softness:Float, ?shadow:Bool):Bool
  {
    var target:Null<RtxScene> = sceneOf('setRTXSun', scene);
    if (target == null) return false;
    var sun:RtxSun = target.world.sun;
    var paint:Null<FlxColor> = colorOf(color);
    if (paint != null) sun.setColor(paint & 0xFFFFFF);
    if (power != null) sun.power = power;
    if (height != null) sun.height = height;
    if (side != null) sun.side = side;
    if (softness != null) sun.softness = softness;
    if (shadow != null) sun.shadow = shadow;
    return true;
  }

  /**
   * El cielo: tres colores (arriba, horizonte y abajo), uno solo, o una imagen panorámica. Sin nada, la escena queda transparente, para
   * verse arriba del juego.
   */
  public static function setSky(scene:Dynamic, ?top:Dynamic, ?horizon:Dynamic, ?bottom:Dynamic, ?power:Float):Bool
  {
    var target:Null<RtxScene> = sceneOf('setRTXSky', scene);
    if (target == null) return false;
    target.world.transparent = top == null;
    var sky:RtxSky = target.world.sky;
    if (power != null) sky.power = power;
    if (top == null) return true;
    var first:Null<FlxColor> = colorOf(top);
    if (first != null)
    {
      var second:Null<FlxColor> = colorOf(horizon);
      var third:Null<FlxColor> = colorOf(bottom);
      sky.setColors(first & 0xFFFFFF, (second == null ? first : second) & 0xFFFFFF, (third == null ? (second == null ? first : second) : third) & 0xFFFFFF, sky.power);
      return true;
    }
    var texture:Null<RtxTexture> = textureOf('setRTXSky', target, top);
    if (texture == null) return false;
    sky.texture = texture;
    return true;
  }

  /**
   * Una luz pareja que le llega a todo.
   */
  public static function setAmbient(scene:Dynamic, color:Dynamic, ?power:Float = 1):Bool
  {
    var target:Null<RtxScene> = sceneOf('setRTXAmbient', scene);
    if (target == null) return false;
    var paint:Null<FlxColor> = colorOf(color);
    target.world.setAmbient(paint == null ? 0 : paint & 0xFFFFFF, or(power, 1));
    return true;
  }

  /**
   * Niebla: empieza a `start` metros y a `end` tapa `amount` de lo que hay atrás. Sin color, la saca.
   */
  public static function setFog(scene:Dynamic, ?color:Dynamic, ?start:Float = 5, ?end:Float = 40, ?amount:Float = 1):Bool
  {
    var target:Null<RtxScene> = sceneOf('setRTXFog', scene);
    if (target == null) return false;
    var paint:Null<FlxColor> = colorOf(color);
    var fog:RtxFog = target.world.fog;
    fog.amount = paint == null ? 0 : or(amount, 1);
    if (paint != null) fog.color = paint & 0xFFFFFF;
    fog.start = or(start, 5);
    fog.end = or(end, 40);
    return true;
  }

  /**
   * Un piso que refleja como un espejo (agua, un piso mojado) aunque no haya rayos: a qué altura está y cuánto se ondula.
   */
  public static function setMirror(scene:Dynamic, ?height:Float, ?ripple:Float = 0.03):Bool
  {
    var target:Null<RtxScene> = sceneOf('setRTXMirror', scene);
    if (target == null) return false;
    target.world.mirror = height;
    target.world.ripple = or(ripple, 0.03);
    return true;
  }

  /**
   * El arreglo final de la imagen: `exposure`, `glow`, `glowFrom`, `saturation`, `contrast`, `tint`, `vignette`, `grain` y `keepColors`.
   */
  public static function setLook(scene:Dynamic, options:Dynamic):Bool
  {
    var target:Null<RtxScene> = sceneOf('setRTXLook', scene);
    if (target == null) return false;
    var look:RtxLook = target.world.look;
    for (name in ['exposure', 'glow', 'glowFrom', 'saturation', 'contrast', 'vignette', 'grain', 'keepColors'])
    {
      var value:Dynamic = field(options, name);
      if (value != null) Reflect.setField(look, name, value);
    }
    var tint:Null<FlxColor> = colorOf(field(options, 'tint'));
    if (tint != null) look.tint = tint & 0xFFFFFF;
    return true;
  }

  //
  // Lo que va adentro
  //

  /**
   * Un modelo de la carpeta `models/` del mod: `.glb`, `.gltf`, `.obj`, `.stl`, `.ply` o `.md2`.
   */
  public static function makeModel(tag:String, scene:Dynamic, file:String, ?x:Float, ?y:Float, ?z:Float, ?scale:Float):Null<RtxActor>
  {
    var target:Null<RtxScene> = sceneOf('makeRTXModel', scene);
    if (target == null) return null;
    var actor:Null<RtxActor> = target.assets.model(file);
    if (actor == null)
    {
      onError('makeRTXModel: no está o no se pudo leer el modelo "$file" (va en la carpeta models del mod).');
      return null;
    }
    if (scale != null) actor.setScale(scale);
    return add(scene, target, tag, actor, x, y, z);
  }

  /**
   * Una forma: `box`, `floor` (un piso), `wall` (una pared), `sphere`, `cylinder`, `cone`, `torus` (una dona) o `arrow` (una flecha que
   * apunta para arriba).
   * @param width El ancho.
   * @param height El alto (de un piso, el largo).
   * @param depth Lo profundo que es una caja.
   * @param paint Un color o una imagen.
   * @param repeat Cuántas veces se repite la imagen.
   */
  public static function makeShape(tag:String, scene:Dynamic, shape:String, ?width:Float = 1, ?height:Float, ?depth:Float, ?paint:Dynamic, ?repeat:Float = 1):Null<RtxModel>
  {
    var target:Null<RtxScene> = sceneOf('makeRTXShape', scene);
    if (target == null) return null;
    var w:Float = or(width, 1);
    var h:Float = or(height, w);
    var mesh:Null<RtxMesh> = switch (shape == null ? 'box' : shape.toLowerCase())
    {
      case 'box' | 'cube': RtxShapes.box(w, h, or(depth, w));
      case 'floor' | 'plane': RtxShapes.floor(w, h);
      case 'wall' | 'quad': RtxShapes.wall(w, h);
      case 'sphere' | 'ball': RtxShapes.sphere(w);
      case 'cylinder': RtxShapes.cylinder(w, h);
      case 'cone': RtxShapes.cone(w, h);
      case 'torus' | 'ring': RtxShapes.torus(w, height == null ? w / 3 : h);
      case 'arrow': RtxShapes.arrow(w, h, or(depth, w / 4));
      default: null;
    };
    if (mesh == null)
    {
      onError('makeRTXShape: no existe la forma "$shape" (box, floor, wall, sphere, cylinder, cone, torus o arrow).');
      return null;
    }
    var model:RtxModel = new RtxModel(mesh);
    var color:Null<FlxColor> = colorOf(paint);
    if (color != null) tint(model.material, color);
    else if (paint != null) model.material.texture = textureOf('makeRTXShape', target, paint);
    model.material.repeatX = model.material.repeatY = or(repeat, 1);
    return add(scene, target, tag, model);
  }

  /**
   * Un sprite del juego parado en la escena (`'boyfriend'`, un sprite de Lua). Sigue siendo el mismo: hace sus animaciones.
   * @param size Cuánto mide de alto, en metros (sin nada, 1 cada 100 píxeles).
   * @param light Si le llega la luz de la escena. Si no, se ve con sus colores de siempre.
   */
  public static function makeSprite(tag:String, scene:Dynamic, sprite:Dynamic, ?size:Float, ?x:Float, ?y:Float, ?z:Float, ?light:Bool = false):Null<RtxSprite>
  {
    var target:Null<RtxScene> = sceneOf('makeRTXSprite', scene);
    var source:Null<FlxSprite> = target == null ? null : spriteOf('makeRTXSprite', sprite);
    if (source == null) return null;
    var tall:Float = source.frameHeight * Math.abs(source.scale.y);
    var made:RtxSprite = new RtxSprite(source, false, size == null || size <= 0 || tall <= 0 ? 0.01 : size / tall);
    made.material.flat = light != true;
    return add(scene, target, tag, made, x, y, z);
  }

  /**
   * Un personaje que el juego dibuja adelante de la escena: acá hace sombra y se refleja. La escena tiene que copiar la cámara
   * (`followRTXCamera`).
   * @param depth A cuántos metros del centro de la escena está (positivo es más cerca de la cámara).
   */
  public static function reflectSprite(tag:String, scene:Dynamic, sprite:Dynamic, ?depth:Float = 0):Null<RtxSprite>
  {
    var target:Null<RtxScene> = sceneOf('reflectRTXSprite', scene);
    var source:Null<FlxSprite> = target == null ? null : spriteOf('reflectRTXSprite', sprite);
    if (source == null) return null;
    var made:RtxSprite = new RtxSprite(source, true);
    made.depth = or(depth, 0);
    return add(target, target, tag, made);
  }

  /**
   * Un grupo vacío: lo que se crea con el nombre del grupo en vez del de la escena se mueve y gira con él.
   */
  public static function makeGroup(tag:String, scene:Dynamic, ?x:Float, ?y:Float, ?z:Float):Null<RtxNode>
  {
    var target:Null<RtxScene> = sceneOf('makeRTXGroup', scene);
    return target == null ? null : add(scene, target, tag, new RtxNode(tag), x, y, z);
  }

  /**
   * Una lámpara: `point` (alumbra para todos lados) o `spot` (un reflector, que alumbra para el lado de sus Z negativas).
   * @param power Cuánta luz da: con 1, a un metro ilumina como el sol.
   * @param range Hasta cuántos metros llega.
   * @param shadow Si hace sombra (con los rayos).
   */
  public static function addLight(tag:String, scene:Dynamic, type:String, ?color:Dynamic, ?power:Float = 5, ?x:Float, ?y:Float, ?z:Float, ?range:Float,
      ?shadow:Bool = false):Null<RtxLight>
  {
    var target:Null<RtxScene> = sceneOf('addRTXLight', scene);
    if (target == null) return null;
    var kind:String = type == null ? 'point' : type.toLowerCase();
    if (kind != 'point' && kind != 'spot')
    {
      onError('addRTXLight: no existe la luz "$type" (point o spot; el sol es setRTXSun).');
      return null;
    }
    var paint:Null<FlxColor> = colorOf(color);
    var light:RtxLight = new RtxLight(paint == null ? 0xFFFFFF : paint & 0xFFFFFF, or(power, 5), or(range, 12), tag);
    light.spot = kind == 'spot';
    light.shadow = shadow == true;
    return add(scene, target, tag, light, x, y, z);
  }

  //
  // Cambiar lo que ya está
  //

  public static function setPosition(object:Dynamic, ?x:Float, ?y:Float, ?z:Float):Bool
  {
    var target:Null<RtxNode> = objectOf('setRTXPosition', object);
    if (target == null) return false;
    place(target, x, y, z);
    return true;
  }

  /**
   * Los ángulos, en grados.
   */
  public static function setAngle(object:Dynamic, ?x:Float, ?y:Float, ?z:Float):Bool
  {
    var target:Null<RtxNode> = objectOf('setRTXAngle', object);
    if (target == null) return false;
    turn(target, x, y, z);
    return true;
  }

  /**
   * El tamaño. Con un solo número, crece parejo.
   */
  public static function setScale(object:Dynamic, x:Float, ?y:Float, ?z:Float):Bool
  {
    var target:Null<RtxNode> = objectOf('setRTXScale', object);
    if (target == null) return false;
    target.setScale(x, y, z);
    return true;
  }

  /**
   * De qué está hecho un objeto. Las opciones: `color`, `alpha`, `texture`, `roughness` (0 es un espejo, 1 tiza), `metal`, `light` (cuánta luz
   * emite), `lightColor`, `lightMap`, `normalMap`, `normalStrength`, `surfaceMap`, `flat` (sin luces), `blend` (`none`, `mix` o `add`),
   * `alphaCut`, `doubleSided`, `repeatX`, `repeatY`, `offsetX` y `offsetY`.
   * @param part Una sola parte de un modelo (su nombre o el de su material). Sin nada, todas.
   */
  public static function setMaterial(object:Dynamic, options:Dynamic, ?part:String):Bool
  {
    var target:Null<RtxNode> = objectOf('setRTXMaterial', object);
    if (target == null || options == null) return false;
    var scene:Null<RtxScene> = homeOf(target);
    var done:Array<RtxMaterial> = [];
    target.each(function(node) {
      if (!Std.isOfType(node, RtxModel)) return;
      var model:RtxModel = cast node;
      if (part != null && model.name != part && model.material.name != part) return;
      if (done.indexOf(model.material) >= 0) return;
      // (los modelos del mismo archivo comparten materiales: el que se cambia queda con uno propio)
      model.material = ownMaterial(target, model.material);
      done.push(model.material);
      apply(model.material, options, scene);
    });
    if (done.length == 0) onError('setRTXMaterial: "$object" no tiene una parte "$part".');
    return done.length > 0;
  }

  static final owners:haxe.ds.ObjectMap<RtxMaterial, RtxNode> = new haxe.ds.ObjectMap();

  static function ownMaterial(target:RtxNode, material:RtxMaterial):RtxMaterial
  {
    if (!Std.isOfType(target, RtxActor) || owners.get(material) == target) return material;
    var copy:RtxMaterial = material.copy();
    owners.set(copy, target);
    target.each(function(node) if (Std.isOfType(node, RtxModel) && (cast node : RtxModel).material == material) (cast node : RtxModel).material = copy);
    return copy;
  }

  static function apply(material:RtxMaterial, options:Dynamic, scene:Null<RtxScene>):Void
  {
    var color:Null<FlxColor> = colorOf(field(options, 'color'));
    if (color != null) tint(material, color);
    var light:Null<FlxColor> = colorOf(field(options, 'lightColor'));
    if (light != null)
    {
      material.setLight(light & 0xFFFFFF, material.light > 0 ? material.light : 1);
    }
    for (name in [
      'alpha', 'roughness', 'metal', 'light', 'normalStrength', 'flat', 'blend', 'alphaCut', 'doubleSided', 'repeatX', 'repeatY', 'offsetX', 'offsetY'
    ])
    {
      var value:Dynamic = field(options, name);
      if (value != null) Reflect.setField(material, name, value);
    }
    var repeat:Dynamic = field(options, 'repeat');
    if (repeat != null) material.repeatX = material.repeatY = repeat;
    if (material.alpha < 1 && material.blend == NONE && field(options, 'blend') == null) material.blend = MIX;
    if (scene == null) return;
    for (name in ['texture', 'normalMap', 'surfaceMap', 'lightMap'])
    {
      var value:Dynamic = field(options, name);
      if (value == null) continue;
      Reflect.setField(material, name, value == false || value == '' ? null : textureOf('setRTXMaterial', scene, value));
    }
  }

  /**
   * Una parte de un modelo por su nombre, para moverla sola. Queda como variable con el nombre `tag`.
   */
  public static function getPart(tag:String, object:Dynamic, name:String):Null<RtxNode>
  {
    var target:Null<RtxNode> = objectOf('getRTXPart', object);
    if (target == null) return null;
    var part:Null<RtxNode> = target.find(name);
    if (part == null) onError('getRTXPart: "$object" no tiene una parte "$name".');
    else if (tag != null && tag != '') variables().set(tag, part);
    return part;
  }

  /**
   * Los nombres de todas las partes de un modelo.
   */
  public static function getParts(object:Dynamic):Array<String>
  {
    var names:Array<String> = [];
    var target:Null<RtxNode> = objectOf('getRTXParts', object);
    if (target != null) target.each(function(node) if (node != target && node.name != '') names.push(node.name));
    return names;
  }

  //
  // Las animaciones
  //

  /**
   * @param blend En cuántos segundos pasa de la animación anterior a esta.
   */
  public static function playAnimation(object:Dynamic, name:String, ?loop:Bool = true, ?speed:Float = 1, ?blend:Float = 0.1):Bool
  {
    var target:Null<RtxActor> = actorOf('playRTXAnimation', object);
    if (target == null) return false;
    if (target.play(name, loop != false, or(speed, 1), or(blend, 0.1))) return true;
    onError('playRTXAnimation: "$object" no tiene la animación "$name" (tiene: ${target.names().join(', ')}).');
    return false;
  }

  public static function stopAnimation(object:Dynamic):Bool
  {
    var target:Null<RtxActor> = actorOf('stopRTXAnimation', object);
    if (target == null) return false;
    target.stop();
    return true;
  }

  public static function getAnimations(object:Dynamic):Array<String>
  {
    var target:Null<RtxActor> = actorOf('getRTXAnimations', object);
    return target == null ? [] : target.names();
  }

  /**
   * Cuánto se usa una forma de la cara o del cuerpo (`shape key` en Blender), de 0 a 1.
   */
  public static function setMorph(object:Dynamic, name:String, amount:Float):Bool
  {
    var target:Null<RtxActor> = actorOf('setRTXMorph', object);
    if (target == null) return false;
    if (target.setShape(name, amount)) return true;
    onError('setRTXMorph: "$object" no tiene la forma "$name".');
    return false;
  }

  public static function removeObject(object:Dynamic):Bool
  {
    var found:Dynamic = Std.isOfType(object, String) ? variables().get(object) : object;
    if (!Std.isOfType(found, RtxNode)) return false;
    var target:RtxNode = found;
    if (target.parent != null) target.parent.remove(target);
    for (name in [for (key in variables().keys()) key]) if (variables().get(name) == target) variables().remove(name);
    return true;
  }

  //
  // Las notas en 3D
  //

  /**
   * Las que están ahora en la canción.
   */
  public static var notes(default, null):Null<RtxNotes> = null;

  /**
   * Dibuja las notas de la canción en 3D, en el lugar de las de siempre. Siguen haciendo lo mismo: el juego las mueve, y los modcharts también.
   *
   * @param options `style`: `'arrows'` (flechas en 3D), `'skin'` (los dibujos de las notas, recortados en 3D) o `'model'` (con `model` y
   * `receptorModel`, de la carpeta `models/`). También `quality`, `thickness` (cuán gruesas son), `sparks`, `lamps`, `opponentSparks`,
   * `depth` (a cuántos píxeles están los ojos: con menos se nota más la profundidad), `tint` y `keep2D`.
   */
  public static function makeNotes(tag:String, ?options:Dynamic):Null<RtxNotes>
  {
    if (!RtxScene.start())
    {
      onError('makeRTXNotes: este dispositivo no puede dibujar en 3D (hace falta OpenGL 3.0 o más).');
      return null;
    }
    var reader:Null<RtxNoteReader> = makeReader();
    if (reader == null)
    {
      onError('makeRTXNotes: solo se puede usar en una canción.');
      return null;
    }
    if (notes != null) removeNotes(notes);
    RtxGpu.warn = function(message) onError('[RTX] $message');
    var quality:Dynamic = field(options, 'quality');
    var made:RtxNotes = new RtxNotes(reader, quality == null ? preferredQuality() : Std.string(quality));
    if (!made.isWorking())
    {
      made.destroy();
      return null;
    }
    notes = made;
    applyNotes(made, options);
    if (tag != null && tag != '') variables().set(tag, made);
    addNotes(made);
    made.start();
    return made;
  }

  /**
   * Cambia las opciones de las notas en 3D (las mismas de `makeRTXNotes`).
   */
  public static function setNotes(target:Dynamic, options:Dynamic):Bool
  {
    var found:Null<RtxNotes> = notesOf('setRTXNotes', target);
    if (found == null) return false;
    var quality:Dynamic = field(options, 'quality');
    if (quality != null) found.quality = Std.string(quality);
    applyNotes(found, options);
    return true;
  }

  /**
   * Vuelve a las notas de siempre.
   */
  public static function removeNotes(?target:Dynamic):Bool
  {
    var found:Null<RtxNotes> = target == null ? notes : notesOf('removeRTXNotes', target);
    if (found == null) return false;
    found.stop();
    FlxG.state.remove(found, true);
    for (name in [for (key in variables().keys()) key]) if (variables().get(name) == found) variables().remove(name);
    found.destroy();
    if (notes == found) notes = null;
    return true;
  }

  static function applyNotes(target:RtxNotes, options:Dynamic):Void
  {
    if (options == null) return;
    var reader:RtxNoteReader = target.reader;
    var style:Null<String> = field(options, 'style');
    var model:Null<String> = field(options, 'model');
    var other:Null<String> = field(options, 'receptorModel');
    if (model != null)
    {
      reader.noteModel = target.assets.model(model);
      if (reader.noteModel == null) onError('makeRTXNotes: no está o no se pudo leer el modelo "$model" (va en la carpeta models del mod).');
      else if (style == null) style = 'model';
      reader.forgetLooks();
    }
    if (other != null)
    {
      reader.receptorModel = target.assets.model(other);
      if (reader.receptorModel == null) onError('makeRTXNotes: no está o no se pudo leer el modelo "$other" (va en la carpeta models del mod).');
      reader.forgetLooks();
    }
    var tint:Dynamic = field(options, 'tint');
    if (tint != null)
    {
      reader.tintModels = tint == true;
      reader.forgetLooks();
    }
    if (style != null)
    {
      if (['arrows', 'skin', 'model'].indexOf(style) < 0) onError('makeRTXNotes: no existe el estilo "$style" (arrows, skin o model).');
      else target.setStyle(style);
    }
    var number:Dynamic = field(options, 'thickness');
    if (number != null) target.field.thickness = number;
    number = field(options, 'depth');
    if (number != null && number > 50) target.eyeDistance = number;
    number = field(options, 'opponentSparks');
    if (number != null) reader.opponentSparks = Std.isOfType(number, Bool) ? (number == true ? 0.45 : 0) : number;
    var on:Dynamic = field(options, 'sparks');
    if (on != null) target.field.sparks = on != false;
    on = field(options, 'lamps');
    if (on != null) target.field.lamps = on != false;
    on = field(options, 'keep2D');
    if (on != null) target.showOriginals(on == true);
  }

  static function notesOf(from:String, value:Dynamic):Null<RtxNotes>
  {
    var found:Dynamic = Std.isOfType(value, String) ? variables().get(value) : value;
    if (Std.isOfType(found, RtxNotes)) return found;
    onError('$from: no hay notas en 3D con el nombre "$value" (se crean con makeRTXNotes).');
    return null;
  }

  //
  // Ayudas
  //

  static inline function or(value:Null<Float>, normal:Float):Float
    return value == null ? normal : value;

  static function place(node:RtxNode, x:Null<Float>, y:Null<Float>, z:Null<Float>):Void
  {
    if (x != null) node.x = x;
    if (y != null) node.y = y;
    if (z != null) node.z = z;
  }

  static function turn(node:RtxNode, x:Null<Float>, y:Null<Float>, z:Null<Float>):Void
  {
    if (x != null) node.angleX = x;
    if (y != null) node.angleY = y;
    if (z != null) node.angleZ = z;
  }

  static function add<T:RtxNode>(where:Dynamic, scene:RtxScene, tag:String, node:T, ?x:Float, ?y:Float, ?z:Float):T
  {
    place(node, x, y, z);
    var parent:Dynamic = Std.isOfType(where, String) ? variables().get(where) : where;
    if (tag != null)
    {
      var old:Dynamic = variables().get(tag);
      if (Std.isOfType(old, RtxNode) && (old : RtxNode).parent != null) (old : RtxNode).parent.remove(old);
      node.name = tag;
      variables().set(tag, node);
    }
    (Std.isOfType(parent, RtxNode) ? (parent : RtxNode) : scene.world.root).add(node);
    return node;
  }

  static function tint(material:RtxMaterial, color:FlxColor):Void
  {
    material.setColor(color & 0xFFFFFF, color.alphaFloat);
    if (color.alpha < 255 && material.blend == NONE) material.blend = MIX;
  }

  /**
   * La escena con ese nombre, o donde está ese grupo.
   */
  static function sceneOf(from:String, value:Dynamic):Null<RtxScene>
  {
    var found:Dynamic = Std.isOfType(value, String) ? variables().get(value) : value;
    if (Std.isOfType(found, RtxScene)) return found;
    if (Std.isOfType(found, RtxNode))
    {
      var home:Null<RtxScene> = homeOf(found);
      if (home != null) return home;
    }
    onError('$from: no hay una escena "$value" (se crea con makeRTXScene).');
    return null;
  }

  static function homeOf(node:RtxNode):Null<RtxScene>
  {
    var root:RtxNode = node;
    while (root.parent != null) root = root.parent;
    for (value in variables()) if (Std.isOfType(value, RtxScene) && (value : RtxScene).world.root == root) return value;
    return null;
  }

  static function objectOf(from:String, value:Dynamic):Null<RtxNode>
  {
    var found:Dynamic = Std.isOfType(value, String) ? variables().get(value) : value;
    if (Std.isOfType(found, RtxNode)) return found;
    if (Std.isOfType(found, RtxNotes)) return (found : RtxNotes).field; // (mover o acostar todas las notas)
    onError('$from: no hay un objeto "$value" en 3D.');
    return null;
  }

  static function actorOf(from:String, value:Dynamic):Null<RtxActor>
  {
    var found:Null<RtxNode> = objectOf(from, value);
    if (found == null || Std.isOfType(found, RtxActor)) return cast found;
    onError('$from: "$value" no es un modelo de makeRTXModel.');
    return null;
  }

  static function spriteOf(from:String, value:Dynamic):Null<FlxSprite>
  {
    var found:Dynamic = Std.isOfType(value, String) ? findObject(value) : value;
    if (!Std.isOfType(found, FlxSprite))
    {
      onError('$from: no hay un sprite "$value".');
      return null;
    }
    var problem:Null<String> = spriteProblem(found);
    if (problem == null) return found;
    onError('$from: "$value" $problem');
    return null;
  }

  static function textureOf(from:String, scene:RtxScene, value:Dynamic):Null<RtxTexture>
  {
    if (Std.isOfType(value, RtxTexture)) return value;
    var texture:Null<RtxTexture> = scene.assets.texture(Std.string(value));
    if (texture == null) onError('$from: no está la imagen "$value" (va en la carpeta images).');
    return texture;
  }

  /**
   * Un color: `0xFF8040`, `'FF8040'`, `'#FF8040'`, `'80FF8040'` (con transparencia) o su nombre en inglés. `null` si no es un color.
   */
  static function colorOf(value:Dynamic):Null<FlxColor>
  {
    if (value == null) return null;
    if (Std.isOfType(value, Int) || Std.isOfType(value, Float))
    {
      var number:Int = Std.int(value);
      return (number >>> 24) == 0 ? 0xFF000000 | number : number;
    }
    var text:String = StringTools.trim(Std.string(value));
    if (~/^(#|0x)?([0-9a-f]{6}|[0-9a-f]{8})$/i.match(text))
    {
      text = ~/^(#|0x)/i.replace(text, '');
      return FlxColor.fromString('0x' + (text.length == 6 ? 'FF' : '') + text);
    }
    if (~/^[a-z]+$/i.match(text) && FlxColor.colorLookup.exists(text.toUpperCase())) return FlxColor.colorLookup.get(text.toUpperCase());
    return null;
  }

  /**
   * Un campo de una tabla de Lua, de un objeto o de un `Map`.
   */
  static function field(options:Dynamic, name:String):Dynamic
  {
    if (options == null) return null;
    if (Std.isOfType(options, haxe.Constraints.IMap)) return (options : haxe.Constraints.IMap<String, Dynamic>).get(name);
    return Reflect.field(options, name);
  }
}
