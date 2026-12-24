package flux.foxlite;

#if FEATURE_FOXLITE
import flixel.FlxSprite;
import flixel.math.FlxPoint;
import flixel.text.FlxText;
import foxlite.FoxCamera;
import foxlite.FoxModel;
import foxlite.material.FoxBlendMode;
import foxlite.material.FoxMaterial;
import foxlite.material.FoxTriangleFace;
import foxlite.mesh.FoxQuadFace;
import foxlite.mesh.FoxQuadMesh;
import foxlite.mesh.buffer.FoxVertexBufferType;
import foxlite.polyfill.TypedArray;
import foxlite.renderer.FoxRenderer;
import foxlite.texture.FoxTexture;
import lime.graphics.opengl.GL;
import lime.utils.Float32Array;
import openfl.display.BitmapData;

/**
 * Flux: un sprite 2D (un personaje, un sprite de Lua...) parado en una escena 3D (`make3DSprite`).
 *
 * Es como el `FoxFlxSprite` de FoxLite (de donde sale la idea), y además:
 * - Respeta los offsets, la escala y el `flipX` del sprite: un personaje no salta de lugar al cambiar de pose.
 * - Sirve para los atlas de Adobe Animate (los personajes del juego base).
 * - `x`, `y`, `z` es el punto del piso donde está parado (el medio de abajo del sprite).
 */
class Flux3DSprite extends FoxModel
{
  /**
   * Cuánto corre a un sprite la animación que está haciendo. Los engines que no usan `offset` lo cambian.
   */
  public static dynamic function animationOffset(sprite:FlxSprite, result:FlxPoint):Void
  {
    result.copyFrom(sprite.offset);
  }

  /**
   * El sprite que se dibuja (sigue siendo el mismo: sus animaciones se ven en la escena).
   */
  public var sprite(default, null):FlxSprite;

  /**
   * Cuánto mide un píxel del sprite en la escena.
   */
  public var pixelSize:Float;

  public var material(default, null):FoxMaterial;

  var texture:FoxTexture;
  var lastBitmap:Null<BitmapData> = null;
  var verticesRaw:Float32Array = TypedArray.Float32Array([for (i in 0...12) 0.0]);
  var uvsRaw:Float32Array = TypedArray.Float32Array([for (i in 0...8) 0.0]);
  var offsetPoint:FlxPoint = FlxPoint.get();

  /**
   * El offset del sprite cuando se creó: de ahí se cuentan los de cada animación.
   */
  var baseOffsetX:Float;

  var baseOffsetY:Float;

  /**
   * El tamaño con el que se creó, para que los pies queden siempre en el piso.
   */
  var baseWidth:Float;

  var baseHeight:Float;

  /**
   * Lo que se dibujó la última vez (el cuadro, el offset, la escala...): el cuadrado se rehace solo si algo cambió.
   */
  var lastKey:String = '';

  public function new(target:FlxSprite, pixelSize:Float = 0.01, ?shaderFlags:Array<String>)
  {
    super();
    bitmapOf(target);
    name = 'Flux3DSprite';
    sprite = target;
    this.pixelSize = pixelSize;
    animationOffset(target, offsetPoint);
    baseOffsetX = offsetPoint.x;
    baseOffsetY = offsetPoint.y;
    baseWidth = target.frameWidth;
    baseHeight = target.frameHeight;

    texture = FoxTexture.wrap(bitmapOf(target));
    material = FoxMaterial.createBasic(shaderFlags, ['bitmap' => texture]);
    // Se ve de los dos lados. La luz lo ilumina más parejo que a un modelo: es un dibujo plano, que mira siempre para adelante.
    material.culling = FoxTriangleFace.NONE;
    material.shadowCulling = FoxTriangleFace.NONE;
    material.setScattering(0.5);
    // Las imágenes de Flixel vienen con el color ya multiplicado por la transparencia.
    material.blendMode = FoxBlendMode.PREMULTIPLIED_ALPHA;
    material.alphaScissor = 0.05;
    addMesh(new FoxQuadMesh(1, 1, material, FoxQuadFace.Z, GL.DYNAMIC_DRAW));
  }

  static function bitmapOf(sprite:FlxSprite):BitmapData
  {
    // (Un texto se dibuja recién cuando hace falta.)
    var text:Null<FlxText> = Std.downcast(sprite, FlxText);
    if (text != null) @:privateAccess text.regenGraphic();
    return sprite.frame?.parent?.bitmap ?? sprite.pixels;
  }

  override public function draw(camera:FoxCamera):Void
  {
    refresh();
    super.draw(camera);
  }

  function refresh():Void
  {
    if (sprite == null || sprite.scale == null || meshes == null || meshes[0] == null) return;
    animationOffset(sprite, offsetPoint);
    #if FLUX_FLIXEL_ANIMATE
    var atlas:Null<animate.FlxAnimate> = Std.downcast(sprite, animate.FlxAnimate);
    if (atlas != null && atlas.isAnimate)
    {
      refreshAtlas(atlas);
      return;
    }
    #end
    refreshFrame();
  }

  /**
   * Acomoda el cuadrado.
   * @param x Dónde empieza el dibujo adentro del cuadro completo, en píxeles.
   * @param fullWidth El ancho del cuadro completo (para dar vuelta con `flipX`).
   */
  function place(x:Float, y:Float, width:Float, height:Float, fullWidth:Float, fullHeight:Float):Void
  {
    var scaleX:Float = Math.abs(sprite.scale.x);
    var scaleY:Float = Math.abs(sprite.scale.y);
    if (sprite.flipX) x = fullWidth - x - width;
    if (sprite.flipY) y = fullHeight - y - height;
    var left:Float = (x - baseWidth / 2) * scaleX - (offsetPoint.x - baseOffsetX);
    var top:Float = (y - baseHeight) * scaleY - (offsetPoint.y - baseOffsetY);
    var right:Float = left + width * scaleX;
    var bottom:Float = top + height * scaleY;

    verticesRaw[0] = verticesRaw[9] = left * pixelSize;
    verticesRaw[3] = verticesRaw[6] = right * pixelSize;
    verticesRaw[1] = verticesRaw[4] = -top * pixelSize;
    verticesRaw[7] = verticesRaw[10] = -bottom * pixelSize;
    meshes[0].updateBufferRaw(FoxVertexBufferType.VERTICES, verticesRaw);
    meshes[0].calculateBounds(verticesRaw);
    buildMeshBoundsCache();
  }

  /**
   * Las esquinas de la imagen, en el orden del cuadrado: arriba a la izquierda, arriba a la derecha, abajo a la
   * derecha y abajo a la izquierda.
   */
  function setCorners(corners:Array<Float>):Void
  {
    var order:Array<Int> = [0, 1, 2, 3];
    if (sprite.flipX) order = [order[1], order[0], order[3], order[2]];
    if (sprite.flipY) order = [order[3], order[2], order[1], order[0]];
    for (i in 0...4)
    {
      uvsRaw[i * 2] = corners[order[i] * 2];
      uvsRaw[i * 2 + 1] = corners[order[i] * 2 + 1];
    }
    meshes[0].updateBufferRaw(FoxVertexBufferType.UVS, uvsRaw);
  }

  function keyOf(frame:String):String
  {
    return '$frame|${offsetPoint.x}|${offsetPoint.y}|${sprite.scale.x}|${sprite.scale.y}|${sprite.flipX}|${sprite.flipY}|$pixelSize';
  }

  function refreshFrame():Void
  {
    var bitmap:Null<BitmapData> = bitmapOf(sprite);
    if (bitmap == null) return;
    if (Std.isOfType(sprite, FlxText))
    {
      // Si el texto cambió, la imagen se sube otra vez y sigue centrado.
      bitmap.getTexture(FoxRenderer.getContext());
      baseWidth = sprite.frameWidth;
      baseHeight = sprite.frameHeight;
    }
    if (lastBitmap != bitmap)
    {
      texture.take(bitmap);
      lastBitmap = bitmap;
      lastKey = '';
    }

    var frame = sprite.frame;
    var rect = frame?.frame;
    if (rect == null) return;
    var key:String = keyOf('${rect.x},${rect.y},${rect.width},${rect.height},${frame.offset.x},${frame.offset.y}');
    if (key == lastKey) return;
    lastKey = key;

    var rotated:Bool = (frame.angle : Int) == -90;
    place(frame.offset.x, frame.offset.y, rotated ? rect.height : rect.width, rotated ? rect.width : rect.height, frame.sourceSize.x, frame.sourceSize.y);
    var left:Float = rect.x / bitmap.width;
    var top:Float = rect.y / bitmap.height;
    var right:Float = (rect.x + rect.width) / bitmap.width;
    var bottom:Float = (rect.y + rect.height) / bitmap.height;
    // (Los cuadros girados del atlas están acostados en la imagen.)
    setCorners(rotated ? [right, top, right, bottom, left, bottom, left, top] : [left, top, right, top, right, bottom, left, bottom]);
  }

  #if FLUX_FLIXEL_ANIMATE
  var atlasTexture:Null<animate.internal.RenderTexture> = null;

  /**
   * Dibuja el cuadro del atlas de Animate en una textura.
   */
  @:access(animate.internal.Timeline)
  function refreshAtlas(atlas:animate.FlxAnimate):Void
  {
    var frame:Int = atlas.animation.frameIndex;
    var key:String = keyOf('${atlas.timeline.name},$frame');
    if (key == lastKey) return;
    lastKey = key;

    atlas.timeline.currentFrame = frame;
    var bounds = atlas.timeline._bounds;
    var width:Int = Math.ceil(bounds.width);
    var height:Int = Math.ceil(bounds.height);
    if (width <= 0 || height <= 0) return;
    if (atlasTexture == null) atlasTexture = new animate.internal.RenderTexture(width, height);
    atlasTexture.antialiasing = atlas.antialiasing;
    atlasTexture.init(width, height);
    atlasTexture.drawToCamera(function(camera, matrix) {
      matrix.translate(-bounds.x, -bounds.y);
      atlas.timeline.draw(camera, matrix, null, null, atlas.antialiasing, null);
    });
    atlasTexture.render();
    texture.take(atlasTexture.graphic.bitmap);
    place(0, 0, width, height, width, height);
    setCorners([0, 0, 1, 0, 1, 1, 0, 1]);
  }
  #end

  override public function destroy():Void
  {
    super.destroy();
    sprite = null;
    texture = null; // (La imagen es del sprite: no se borra.)
    offsetPoint?.put();
    offsetPoint = null;
    #if FLUX_FLIXEL_ANIMATE
    atlasTexture?.destroy();
    atlasTexture = null;
    #end
  }
}
#end
