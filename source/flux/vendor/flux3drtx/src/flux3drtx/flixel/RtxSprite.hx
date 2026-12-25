package flux3drtx.flixel;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.graphics.frames.FlxFrame;
import flixel.math.FlxMatrix;
import flixel.math.FlxPoint;
import flixel.text.FlxText;
import flux3drtx.gl.Gl;
import flux3drtx.gl.RtxGpu;
import flux3drtx.model.RtxMaterial;
import flux3drtx.model.RtxMesh;
import flux3drtx.model.RtxTexture;
import flux3drtx.scene.RtxModel;
import openfl.display.BitmapData;

/**
 * Un sprite del juego (un personaje, un objeto) adentro de la escena en 3D. Sigue siendo el mismo sprite: sus animaciones se ven acá.
 *
 * Hay dos formas de usarlo:
 * - **Parado en la escena** (`new RtxSprite(sprite)`): `x`, `y`, `z` es el punto del piso donde apoya los pies.
 * - **Reflejado** (`new RtxSprite(sprite, true)`): el juego lo sigue dibujando adelante de la escena, y acá solo hace sombra y se refleja.
 *   Queda en su lugar solo, si la escena copia la cámara del juego (`RtxScene.follow`).
 */
class RtxSprite extends RtxModel
{
  public var sprite(default, null):FlxSprite;

  /**
   * Cuánto mide un píxel en la escena.
   */
  public var pixelSize:Float;

  /**
   * A qué distancia de los personajes está, cuando es solo un reflejo.
   */
  public var depth:Float = 0;

  /**
   * Si el juego lo dibuja, y acá solo hace sombra y se refleja.
   */
  public var mirrored(default, null):Bool;

  /**
   * Cuánto corre al sprite la animación que está haciendo. Los engines que no usan `offset` lo cambian.
   */
  public static dynamic function animationOffset(sprite:FlxSprite, result:FlxPoint):Void
    result.copyFrom(sprite.offset);

  static final MATRIX:FlxMatrix = new FlxMatrix();

  var picture:Null<RtxTexture> = null;
  var bitmap:Null<BitmapData> = null;
  final shift:FlxPoint = new FlxPoint();
  var baseX:Float = 0;
  var baseY:Float = 0;
  var baseWidth:Float;
  var baseHeight:Float;
  var last:Array<Float> = [];

  public function new(sprite:FlxSprite, mirrored:Bool = false, pixelSize:Float = 0.01)
  {
    super(new RtxMesh([0, 1, 0, 1, 1, 0, 1, 0, 0, 0, 0, 0], [0, 2, 1, 0, 3, 2], [0, 0, 1, 0, 0, 1, 0, 0, 1, 0, 0, 1], [0, 0, 1, 0, 1, 1, 0, 1]));
    this.sprite = sprite;
    this.mirrored = mirrored;
    this.pixelSize = pixelSize;
    onlyReflected = mirrored;
    isSprite = true;
    animationOffset(sprite, shift);
    baseX = shift.x;
    baseY = shift.y;
    baseWidth = sprite.frameWidth;
    baseHeight = sprite.frameHeight;
    material.flat = true;
    material.doubleSided = true;
    material.premultiplied = true;
    material.alphaCut = 0.5;
    material.roughness = 0.9;
  }

  /**
   * Pasa a los triángulos el cuadro que está mostrando el sprite. Lo llama la escena antes de dibujar.
   */
  @:allow(flux3drtx.flixel)
  function refresh(scene:RtxScene):Void
  {
    if (sprite == null || sprite.scale == null)
    {
      visible = false; // (el juego ya lo borró)
      return;
    }
    if (Std.isOfType(sprite, FlxText)) @:privateAccess (cast sprite : FlxText).regenGraphic();
    var frame:Null<FlxFrame> = sprite.frame;
    var image:Null<BitmapData> = frame == null || frame.parent == null ? null : frame.parent.bitmap;
    if (image == null) return;
    if (image != bitmap || (picture != null && Std.isOfType(sprite, FlxText)))
    {
      bitmap = image;
      take(image);
    }
    material.alpha = mirrored ? (sprite.visible ? sprite.alpha : 0) : sprite.alpha;
    var color:Int = sprite.color;
    material.red = ((color >> 16) & 255) / 255;
    material.green = ((color >> 8) & 255) / 255;
    material.blue = (color & 255) / 255;

    // La misma cuenta que hace Flixel para dibujarlo
    var flipX:Bool = sprite.flipX;
    var flipY:Bool = sprite.flipY;
    if (sprite.animation != null && sprite.animation.curAnim != null)
    {
      if (sprite.animation.curAnim.flipX) flipX = !flipX;
      if (sprite.animation.curAnim.flipY) flipY = !flipY;
    }
    frame.prepareMatrix(MATRIX, FlxFrameAngle.ANGLE_0, flipX, flipY);
    MATRIX.translate(-sprite.origin.x, -sprite.origin.y);
    MATRIX.scale(sprite.scale.x, sprite.scale.y);
    if (sprite.angle != 0) MATRIX.rotate(sprite.angle * Math.PI / 180);
    MATRIX.translate(sprite.origin.x, sprite.origin.y);
    animationOffset(sprite, shift);
    var scale:Float = pixelSize;
    if (mirrored)
    {
      MATRIX.translate(sprite.x - shift.x, sprite.y - shift.y);
      setPosition(scene.sceneX(0), scene.sceneY(0), depth);
      scale = scene.sceneX(1) - scene.sceneX(0);
    }
    else
    {
      // desde los pies: el medio de abajo del sprite
      MATRIX.translate(baseX - shift.x - baseWidth / 2, baseY - shift.y - baseHeight);
    }

    var w:Float = frame.frame.width;
    var h:Float = frame.frame.height;
    var tw:Float = image.width;
    var th:Float = image.height;
    var now:Array<Float> = [
      MATRIX.a, MATRIX.b, MATRIX.c, MATRIX.d, MATRIX.tx, MATRIX.ty, scale, frame.frame.x, frame.frame.y, w, h, tw, th
    ];
    var same:Bool = last.length == now.length;
    if (same) for (i in 0...now.length) if (now[i] != last[i]) same = false;
    if (same) return;
    last = now;
    for (i in 0...4)
    {
      var px:Float = i == 1 || i == 2 ? w : 0;
      var py:Float = i >= 2 ? h : 0;
      var at:Int = i * RtxMesh.STRIDE;
      mesh.vertices.setFloat(at, (MATRIX.a * px + MATRIX.c * py + MATRIX.tx) * scale);
      mesh.vertices.setFloat(at + 4, -(MATRIX.b * px + MATRIX.d * py + MATRIX.ty) * scale);
      mesh.vertices.setFloat(at + 24, (frame.frame.x + px) / tw);
      mesh.vertices.setFloat(at + 28, (frame.frame.y + py) / th);
    }
    mesh.changed();
  }

  /**
   * La imagen del sprite ya está en la placa de video: se usa esa misma.
   */
  function take(image:BitmapData):Void
  {
    var texture = image.getTexture(FlxG.stage.context3D);
    if (texture == null) return;
    picture = new RtxTexture(@:privateAccess texture.__textureID, image.width, image.height, true);
    material.texture = picture;
    // (una imagen que el juego todavía no dibujó no dice cómo se lee, y se vería negra)
    RtxGpu.apart(function() {
      RtxGpu.gl.activeTexture(Gl.TEXTURE0);
      RtxGpu.gl.bindTexture(Gl.TEXTURE_2D, picture.texture);
      var filter:Int = RtxGpu.gl.getTexParameter(Gl.TEXTURE_2D, Gl.TEXTURE_MIN_FILTER);
      if (filter == Gl.NEAREST || filter == Gl.LINEAR) return;
      RtxGpu.gl.texParameteri(Gl.TEXTURE_2D, Gl.TEXTURE_MIN_FILTER, Gl.LINEAR);
      RtxGpu.gl.texParameteri(Gl.TEXTURE_2D, Gl.TEXTURE_MAG_FILTER, Gl.LINEAR);
      RtxGpu.gl.texParameteri(Gl.TEXTURE_2D, Gl.TEXTURE_WRAP_S, Gl.CLAMP_TO_EDGE);
      RtxGpu.gl.texParameteri(Gl.TEXTURE_2D, Gl.TEXTURE_WRAP_T, Gl.CLAMP_TO_EDGE);
    });
  }
}
