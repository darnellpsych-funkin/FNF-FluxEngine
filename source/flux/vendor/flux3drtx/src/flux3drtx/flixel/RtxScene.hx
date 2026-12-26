package flux3drtx.flixel;

import flixel.FlxCamera;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.graphics.FlxGraphic;
import flux3drtx.gl.Gl;
import flux3drtx.gl.RtxGpu;
import flux3drtx.gl.RtxTarget;
import flux3drtx.render.RtxQuality;
import flux3drtx.render.RtxRenderer;
import flux3drtx.scene.RtxActor;
import flux3drtx.scene.RtxCamera;
import flux3drtx.scene.RtxNode;
import flux3drtx.scene.RtxWorld;
import flux3drtx.texture.RtxImage;
import flux3drtx.texture.RtxTextures;
import haxe.io.Bytes;
import openfl.display.BitmapData;
import openfl.display3D.Context3DTextureFormat;
import openfl.display3D.textures.RectangleTexture;

/**
 * Una escena en 3D que se usa como cualquier sprite de Flixel: se agrega con `add`, y tiene `alpha`, `cameras`, `shader`...
 *
 * ```haxe
 * var escena = new RtxScene('high');
 * escena.world.add(new RtxModel(RtxShapes.sphere(), new RtxMaterial().setColor(0xFF4040)));
 * add(escena);
 * ```
 */
class RtxScene extends FlxSprite
{
  public var world(default, null):RtxWorld = new RtxWorld();
  public var renderer(default, null):Null<RtxRenderer> = null;

  /**
   * Las imágenes y los modelos que usa.
   */
  public var assets(default, null):RtxAssets = new RtxAssets();

  /**
   * Los ojos de la escena.
   */
  public var view(get, never):RtxCamera;

  /**
   * `low`, `medium`, `high`, `rtx`, `ultra`, o `auto` para que la elija según la placa de video.
   */
  public var quality(default, set):String = '';

  /**
   * Si ocupa toda la pantalla aunque la cámara del juego se mueva. Con `false` es un sprite común.
   */
  public var fitScreen:Bool = true;

  /**
   * Si las animaciones de los modelos avanzan solas.
   */
  public var autoAnimate:Bool = true;

  /**
   * Lo que se hace si la placa de video no puede dibujar la escena (y deja de verse).
   */
  public var onProblem:Null<String->Void> = null;

  /**
   * Lo que se hace justo antes de dibujar.
   */
  public var onBeforeDraw:Null<Void->Void> = null;

  /**
   * Si los rayos andan en esta escena.
   */
  public var traced(get, never):Bool;

  // Cómo se copia la cámara del juego
  var followed:Null<FlxCamera> = null;
  var followX:Float = 0;
  var followY:Float = 0;
  var followScale:Float = 100;
  var followDistance:Float = 10;
  var followHeight:Float = 0;
  var followDolly:Float = 0;

  var texture:Null<RectangleTexture> = null;
  var target:Null<RtxTarget> = null;
  var broken:Bool = false;

  /**
   * Prepara la placa de video. Si devuelve `false`, no puede con escenas en 3D.
   */
  public static function start():Bool
  {
    if (RtxGpu.gl != null) return RtxGpu.ready;
    if (FlxG.stage == null || FlxG.stage.context3D == null) return false;
    var context:Dynamic = lime.graphics.opengl.GL.context;
    if (context == null) return false;
    if (RtxTextures.others == null) RtxTextures.others = readPicture;
    RtxGpu.save2D = true;
    return RtxGpu.start(cast context);
  }

  /**
   * Los `.png`, `.jpg` y los otros que lee Lime.
   */
  static function readPicture(data:Bytes):Null<RtxImage>
  {
    #if (js && html5)
    return null; // (en el navegador se leen con espera)
    #else
    var image:lime.graphics.Image = lime.graphics.Image.fromBytes(data);
    if (image == null || image.buffer == null) return null;
    return fromLime(image, 'PNG/JPG');
    #end
  }

  /**
   * Una imagen de Lime (o de un `BitmapData`) para el motor.
   */
  public static function fromLime(image:lime.graphics.Image, format:String = 'imagen'):RtxImage
  {
    var copy:lime.graphics.Image = image.clone();
    copy.premultiplied = false;
    copy.format = lime.graphics.PixelFormat.RGBA32;
    var stride:Int = copy.buffer.stride;
    var from:Bytes = copy.data.toBytes();
    var out:Bytes = Bytes.alloc(copy.width * copy.height * 4);
    for (y in 0...copy.height) out.blit(y * copy.width * 4, from, y * stride, copy.width * 4);
    return new RtxImage(copy.width, copy.height, out, format);
  }

  /**
   * @param width El tamaño de la imagen. Con 640x360 anda mejor en un celular; siempre ocupa toda la pantalla.
   */
  public function new(quality:String = 'auto', width:Int = 0, height:Int = 0)
  {
    super();
    if (width < 1) width = FlxG.width;
    if (height < 1) height = FlxG.height;
    scrollFactor.set();
    antialiasing = true;
    if (!start())
    {
      fail('esta placa de video no puede con escenas en 3D (hace falta OpenGL 3.0 o más)');
      return;
    }
    texture = FlxG.stage.context3D.createRectangleTexture(width, height, Context3DTextureFormat.BGRA, true);
    var bitmap:BitmapData = BitmapData.fromTexture(texture);
    var image:FlxGraphic = FlxGraphic.fromBitmapData(bitmap, false, null, false);
    image.persist = true;
    loadGraphic(image);
    RtxGpu.apart(function() {
      target = RtxTarget.around(@:privateAccess texture.__textureID, width, height);
      if (target.complete) target.clear();
    });
    renderer = new RtxRenderer(qualityNamed(quality = pick(quality)));
    @:bypassAccessor this.quality = quality;
    if (!target.complete || !renderer.working) fail('la placa de video (${RtxGpu.name}) no aceptó la escena');
  }

  /**
   * La calidad para esta placa, si se deja en automático.
   */
  static function pick(name:String):String
  {
    if (name != null && name != '' && name.toLowerCase() != 'auto') return name;
    if (RtxGpu.es) return 'low';
    // (las que tienen OpenGL 3.1 o menos son de antes de 2012)
    return RtxGpu.glsl < 330 ? 'medium' : 'high';
  }

  function qualityNamed(name:String):RtxQuality
    return RtxQuality.named(name);

  function set_quality(value:String):String
  {
    value = pick(value);
    if (renderer != null && value != quality) renderer.setQuality(qualityNamed(value));
    return quality = value;
  }

  inline function get_view():RtxCamera
    return world.camera;

  function get_traced():Bool
    return renderer != null && renderer.traced;

  function fail(why:String):Void
  {
    broken = true;
    RtxGpu.warn(why);
    if (onProblem != null) onProblem(why);
  }

  /**
   * Si se puede ver.
   */
  public function isWorking():Bool
    return !broken;

  /**
   * Copia los movimientos de la cámara del juego, para que los personajes en 2D queden parados en la escena: su piso es el de la
   * escena, y lo que está atrás se mueve menos porque está más lejos.
   *
   * @param x El punto del juego que es el centro de la escena, a la altura de los pies de los personajes.
   * @param scale Cuántos píxeles son un metro.
   * @param distance A cuántos metros de los personajes está la cámara: más cerca, más se nota la profundidad.
   * @param height Cuánto más arriba se paran los ojos, en metros: así se ve más piso.
   * @param dolly De 0 a 1, cuánto se acerca la cámara al hacer zoom (con 0, el zoom es como el de una lente).
   */
  public function follow(camera:Null<FlxCamera>, x:Float = 0, y:Float = 0, scale:Float = 100, distance:Float = 10, height:Float = 0, dolly:Float = 0.5):Void
  {
    followed = camera;
    followX = x;
    followY = y;
    followScale = scale <= 0 ? 100 : scale;
    followDistance = distance <= 0.1 ? 0.1 : distance;
    followHeight = height;
    followDolly = dolly;
    if (camera != null) copyCamera();
  }

  /**
   * De un punto del juego a uno de la escena.
   */
  public inline function sceneX(x:Float):Float
    return (x - followX) / followScale;

  public inline function sceneY(y:Float):Float
    return (followY - y) / followScale;

  function copyCamera():Void
  {
    var zoom:Float = followed.zoom > 0.02 ? followed.zoom : 0.02;
    var tall:Float = followed.height / zoom / followScale;
    var wide:Float = followed.width / zoom / followScale;
    var x:Float = sceneX(followed.scroll.x + followed.width / 2);
    var y:Float = sceneY(followed.scroll.y + followed.height / 2);
    var away:Float = followDistance * Math.pow(zoom, -followDolly);
    view.setPosition(x, y + followHeight, away);
    view.setAngle(0, 0, 0);
    view.fov = 2 * Math.atan(tall / 2 / away) * 180 / Math.PI;
    view.shiftX = 0;
    view.shiftY = followHeight / tall;
    // (la imagen tiene la forma de la cámara del juego)
    if (wide <= 0) view.shiftX = 0;
  }

  override public function update(elapsed:Float):Void
  {
    super.update(elapsed);
    if (autoAnimate) animate(world.root, elapsed);
  }

  static function animate(node:RtxNode, elapsed:Float):Void
  {
    if (Std.isOfType(node, RtxActor)) (cast node : RtxActor).update(elapsed);
    for (child in node.children) animate(child, elapsed);
  }

  override public function draw():Void
  {
    if (broken || renderer == null || !visible || alpha <= 0) return;
    if (followed != null) copyCamera();
    if (onBeforeDraw != null) onBeforeDraw();
    each(world.root);
    RtxGpu.save();
    var done:Bool = false;
    var error:String = null;
    try
    {
      done = renderer.render(world, target.width, target.height, target, true);
    }
    catch (e:Dynamic)
    {
      error = Std.string(e);
    }
    RtxGpu.restore();
    if (!done)
    {
      fail(error == null ? 'la placa de video (${RtxGpu.name}) no pudo dibujar la escena' : 'la escena dio un error: $error');
      return;
    }
    if (fitScreen) fit();
    super.draw();
  }

  /**
   * Los dibujos en 2D que están adentro de la escena se acomodan justo antes.
   */
  function each(node:RtxNode):Void
  {
    if (Std.isOfType(node, RtxSprite)) (cast node : RtxSprite).refresh(this);
    for (child in node.children) if (child.visible) each(child);
  }

  function fit():Void
  {
    var camera:FlxCamera = cameras != null && cameras.length > 0 ? cameras[0] : FlxG.camera;
    var zoom:Float = camera.zoom > 0 ? camera.zoom : 1;
    scale.set(camera.width / frameWidth / zoom, camera.height / frameHeight / zoom);
    offset.set();
    origin.set(frameWidth / 2, frameHeight / 2);
    setPosition((camera.width - frameWidth) / 2, (camera.height - frameHeight) / 2);
  }

  override public function destroy():Void
  {
    if (renderer != null) renderer.dispose();
    if (target != null) RtxGpu.apart(target.dispose);
    renderer = null;
    target = null;
    assets.dispose();
    followed = null;
    onBeforeDraw = null;
    onProblem = null;
    var image:Null<FlxGraphic> = graphic;
    super.destroy();
    if (image != null)
    {
      image.persist = false;
      image.destroy();
    }
    if (texture != null) texture.dispose();
    texture = null;
  }
}
