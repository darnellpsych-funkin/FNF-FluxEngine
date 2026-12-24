package flux.foxlite;

import flixel.FlxCamera;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxSpriteGroup;
import flixel.math.FlxPoint;
import flixel.system.FlxAssets.FlxShader;

/**
 * Flux: gira un sprite en 3D con perspectiva, sin armar una escena: un personaje, un texto, un fondo...
 *
 * El sprite sigue siendo el mismo (sus animaciones, su lugar y su cámara no cambian): se dibuja con un shader que mueve
 * sus esquinas. Los ángulos y la profundidad van para el mismo lado que en las escenas de FoxLite, y se pueden animar:
 *
 *   tilt3D('giro', 'boyfriend')
 *   startTween('vuelta', 'giro', {angleY = 360}, 2, {ease = 'quadInOut'})
 *
 * La idea es de flixel-perspective (Blossomical, MIT: https://github.com/Blossomical/flixel-perspective) y de FlxPerspective
 * (TheZoroForce240, MIT: https://github.com/TheZoroForce240/FlxPerspective); el código es nuevo.
 */
class Flux3DTilt
{
  /**
   * Hacia arriba o abajo, en grados. (Para girarlo como siempre está `sprite.angle`.)
   */
  public var angleX:Float = 0;

  /**
   * Hacia los costados, en grados.
   */
  public var angleY:Float = 0;

  /**
   * Cuánto se acerca (o se aleja, si es menor que 0), en píxeles.
   */
  public var z:Float = 0;

  /**
   * A cuántos píxeles está el ojo: con menos, la perspectiva se nota más.
   */
  public var distance:Float = 1000;

  /**
   * Cuánto se oscurece al ponerse de costado (de 0 a 1).
   */
  public var shade:Float = 0;

  /**
   * Alrededor de qué punto gira, desde el centro del sprite.
   */
  public var pivotX:Float = 0;

  public var pivotY:Float = 0;

  public var sprite(default, null):FlxSprite;

  /**
   * Los que se dibujan: el sprite, o los que están adentro si es un grupo.
   */
  var shaders:Map<FlxSprite, Flux3DTiltShader> = [];

  static var all:Array<Flux3DTilt> = [];

  /**
   * El de ese sprite (lo crea la primera vez), o `null` si no se puede: `onError` dice por qué.
   */
  public static function of(sprite:FlxSprite, onError:String->Void):Null<Flux3DTilt>
  {
    for (tilt in all)
    {
      if (tilt.sprite == sprite) return tilt;
    }
    if (hasOther(sprite))
    {
      onError('ya usa otro shader. Se puede poner adentro de una escena con make3DSprite.');
      return null;
    }
    return new Flux3DTilt(sprite);
  }

  static function hasOther(sprite:FlxSprite):Bool
  {
    if (!Std.isOfType(sprite, FlxSpriteGroup)) return sprite.shader != null && !Std.isOfType(sprite.shader, Flux3DTiltShader);
    for (member in (cast sprite : FlxSpriteGroup).members)
    {
      if (member != null && hasOther(member)) return true;
    }
    return false;
  }

  function new(sprite:FlxSprite)
  {
    this.sprite = sprite;
    if (all.length == 0) FlxG.signals.preDraw.add(updateAll);
    all.push(this);
  }

  /**
   * Vuelve a dibujarse como siempre.
   */
  public function remove():Void
  {
    all.remove(this);
    if (all.length == 0) FlxG.signals.preDraw.remove(updateAll);
    for (member => shader in shaders)
    {
      if (member.shader == shader) member.shader = null;
    }
    shaders = [];
  }

  static function updateAll():Void
  {
    for (tilt in all.copy())
    {
      if (tilt.sprite.scrollFactor == null) tilt.remove(); // ya se destruyó
      else
        tilt.update();
    }
  }

  function update():Void
  {
    var center:FlxPoint = centerOf(sprite, cameraOf(sprite));
    center.add(pivotX, pivotY);
    each(sprite, center);
    center.put();
  }

  function each(target:FlxSprite, center:FlxPoint):Void
  {
    if (Std.isOfType(target, FlxSpriteGroup))
    {
      for (member in (cast target : FlxSpriteGroup).members)
      {
        if (member != null) each(member, center);
      }
      return;
    }
    var shader:Null<Flux3DTiltShader> = shaders.get(target);
    if (shader == null)
    {
      if (target.shader != null) return;
      shader = new Flux3DTiltShader();
      shaders.set(target, shader);
      target.shader = shader;
    }
    var rad:Float = Math.PI / 180;
    shader.tiltCenter.value = [center.x, center.y];
    shader.tiltAngle.value = [angleX * rad, angleY * rad];
    shader.tiltDepth.value = [z];
    shader.tiltDistance.value = [Math.max(1, distance)];
    shader.tiltShade.value = [Math.max(0, Math.min(1, shade))];
  }

  static function cameraOf(sprite:FlxSprite):FlxCamera
  {
    var cameras:Array<FlxCamera> = sprite.cameras;
    return cameras != null && cameras.length > 0 ? cameras[0] : FlxG.camera;
  }

  /**
   * El centro de lo que se ve, en la cámara (las mismas cuentas que `FlxSprite.drawComplex`).
   */
  static function centerOf(sprite:FlxSprite, camera:FlxCamera):FlxPoint
  {
    var at:FlxPoint = sprite.getScreenPosition(null, camera);
    if (Std.isOfType(sprite, FlxSpriteGroup)) return at.add(sprite.width / 2, sprite.height / 2);
    var x:Float = (sprite.frameWidth / 2 - sprite.origin.x) * sprite.scale.x;
    var y:Float = (sprite.frameHeight / 2 - sprite.origin.y) * sprite.scale.y;
    var angle:Float = sprite.angle * Math.PI / 180;
    var sin:Float = Math.sin(angle);
    var cos:Float = Math.cos(angle);
    return at.add(sprite.origin.x - sprite.offset.x + x * cos - y * sin, sprite.origin.y - sprite.offset.y + x * sin + y * cos);
  }
}

/**
 * Flux: el shader de `Flux3DTilt`. Mueve las esquinas; la imagen se dibuja igual que siempre (con su color y su transparencia).
 */
class Flux3DTiltShader extends FlxShader
{
  // (En el Flixel de Psych Engine, el shader de arriba no tiene sus partes separadas.)
  #if (flixel < "5.9.0")
  @:glVertexSource("
    #pragma header

    attribute float alpha;
    attribute vec4 colorMultiplier;
    attribute vec4 colorOffset;
    uniform bool hasColorTransform;

    uniform vec2 tiltCenter;
    uniform vec2 tiltAngle;
    uniform float tiltDepth;
    uniform float tiltDistance;
    uniform float tiltShade;
    varying float tiltLight;

    void main(void)
    {
      #pragma body

      openfl_Alphav = openfl_Alpha * alpha;

      if (hasColorTransform)
      {
        openfl_ColorOffsetv = colorOffset / 255.0;
        openfl_ColorMultiplierv = colorMultiplier;
      }

      vec2 tiltSin = sin(tiltAngle);
      vec2 tiltCos = cos(tiltAngle);
      vec2 tiltPoint = openfl_Position.xy - tiltCenter;
      vec3 tilted = vec3(tiltPoint.x, tiltPoint.y * tiltCos.x, -tiltPoint.y * tiltSin.x);
      tilted = vec3(tilted.x * tiltCos.y + tilted.z * tiltSin.y, tilted.y, tilted.z * tiltCos.y - tilted.x * tiltSin.y + tiltDepth);
      float tiltW = max(1.0 - tilted.z / tiltDistance, 0.02);
      tiltLight = 1.0 - tiltShade * (1.0 - abs(tiltCos.x * tiltCos.y));
      gl_Position = openfl_Matrix * vec4(tiltCenter * tiltW + tilted.xy, 0.0, tiltW);
    }
  ")
  @:glFragmentSource("
    #pragma header

    varying float tiltLight;

    void main(void)
    {
      vec4 color = flixel_texture2D(bitmap, openfl_TextureCoordv);
      gl_FragColor = vec4(color.rgb * tiltLight, color.a);
    }
  ")
  #else
  @:glVertexHeader("
    uniform vec2 tiltCenter;
    uniform vec2 tiltAngle;
    uniform float tiltDepth;
    uniform float tiltDistance;
    uniform float tiltShade;
    varying float tiltLight;
  ", true)
  @:glVertexBody("
    vec2 tiltSin = sin(tiltAngle);
    vec2 tiltCos = cos(tiltAngle);
    vec2 tiltPoint = openfl_Position.xy - tiltCenter;
    vec3 tilted = vec3(tiltPoint.x, tiltPoint.y * tiltCos.x, -tiltPoint.y * tiltSin.x);
    tilted = vec3(tilted.x * tiltCos.y + tilted.z * tiltSin.y, tilted.y, tilted.z * tiltCos.y - tilted.x * tiltSin.y + tiltDepth);
    float tiltW = max(1.0 - tilted.z / tiltDistance, 0.02);
    tiltLight = 1.0 - tiltShade * (1.0 - abs(tiltCos.x * tiltCos.y));
    gl_Position = openfl_Matrix * vec4(tiltCenter * tiltW + tilted.xy, 0.0, tiltW);
  ", true)
  @:glFragmentHeader("
    varying float tiltLight;
  ", true)
  @:glFragmentSource("
    #pragma header

    void main(void)
    {
      vec4 color = flixel_texture2D(bitmap, openfl_TextureCoordv);
      gl_FragColor = vec4(color.rgb * tiltLight, color.a);
    }
  ", true)
  #end
  public function new()
  {
    super();
  }
}
