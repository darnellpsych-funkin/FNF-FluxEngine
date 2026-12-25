package flux3drtx.scene;

import flux3drtx.model.RtxTexture;

/**
 * Una escena entera: lo que hay adentro, la cámara, el sol, el cielo, la niebla y cómo queda la imagen al final.
 */
class RtxWorld
{
  /**
   * Todo lo que hay en la escena cuelga de acá.
   */
  public var root(default, null):RtxNode = new RtxNode('escena');

  public var camera:RtxCamera = new RtxCamera('camara');
  public var sun(default, null):RtxSun = new RtxSun();
  public var sky(default, null):RtxSky = new RtxSky();
  public var fog(default, null):RtxFog = new RtxFog();
  public var look(default, null):RtxLook = new RtxLook();

  /**
   * Una luz pareja que llega a todos lados, además de la del cielo.
   */
  public var ambientRed:Float = 0;

  public var ambientGreen:Float = 0;
  public var ambientBlue:Float = 0;

  /**
   * Un piso que refleja como un espejo aunque no haya rayos (agua, un piso mojado). Es la altura del piso, o `null`.
   */
  public var mirror:Null<Float> = null;

  /**
   * Cuánto se ondula lo que se ve en `mirror`.
   */
  public var ripple:Float = 0.03;

  /**
   * Si donde no hay nada la imagen queda transparente, para dibujar cosas en 3D arriba de un juego en 2D. (El cielo igual ilumina.)
   */
  public var transparent:Bool = false;

  public function new()
  {
    camera.setPosition(0, 1.5, 5);
  }

  public function add<T:RtxNode>(child:T):T
    return root.add(child);

  public function remove(child:RtxNode):Bool
    return child.parent != null && child.parent.remove(child);

  public function setAmbient(color:Int, power:Float = 1):Void
  {
    ambientRed = ((color >> 16) & 255) / 255 * power;
    ambientGreen = ((color >> 8) & 255) / 255 * power;
    ambientBlue = (color & 255) / 255 * power;
  }
}

class RtxSun
{
  public var red:Float = 1;
  public var green:Float = 0.96;
  public var blue:Float = 0.9;

  /**
   * Con 0 no hay sol (de noche).
   */
  public var power:Float = 2;

  /**
   * A qué altura está, en grados: 0 es el horizonte y 90 arriba de todo.
   */
  public var height:Float = 50;

  /**
   * De qué lado viene: 0 es de atrás de la cámara, 90 de la derecha.
   */
  public var side:Float = 35;

  public var shadow:Bool = true;

  /**
   * Cuán borrosa es su sombra. El sol de verdad es 0.005; con uno más grande parece un día nublado.
   */
  public var softness:Float = 0.02;

  /**
   * Sin rayos, la sombra se calcula en un cuadrado de este tamaño alrededor de `aimX`, `aimY`, `aimZ`.
   */
  public var area:Float = 24;

  public var aimX:Float = 0;
  public var aimY:Float = 0;
  public var aimZ:Float = 0;

  public function new() {}

  public function setColor(color:Int):Void
  {
    red = ((color >> 16) & 255) / 255;
    green = ((color >> 8) & 255) / 255;
    blue = (color & 255) / 255;
  }
}

class RtxSky
{
  /**
   * Los colores de arriba, del horizonte y de abajo.
   */
  public var top:Int = 0x5B8FD6;

  public var horizon:Int = 0xBFD4E6;
  public var bottom:Int = 0x5A5F66;

  /**
   * Una imagen panorámica, el doble de ancha que de alta.
   */
  public var texture:Null<RtxTexture> = null;

  /**
   * Cuánto gira la imagen, en grados.
   */
  public var angle:Float = 0;

  /**
   * Cuánta luz da.
   */
  public var power:Float = 1;

  public function new() {}

  public function setColors(top:Int, horizon:Int, bottom:Int, power:Float = 1):Void
  {
    this.top = top;
    this.horizon = horizon;
    this.bottom = bottom;
    this.power = power;
    texture = null;
  }
}

class RtxFog
{
  /**
   * De 0 (no hay) a 1.
   */
  public var amount:Float = 0;

  public var color:Int = 0x9AA4AE;
  public var start:Float = 5;
  public var end:Float = 60;

  /**
   * Hasta qué altura es pareja, y cuánto baja más arriba (con 0 no baja).
   */
  public var height:Float = 0;

  public var falloff:Float = 0;

  public function new() {}
}

/**
 * El arreglo final de la imagen, como el de una foto.
 */
class RtxLook
{
  /**
   * Cuánta luz entra: más alto, más clara la imagen.
   */
  public var exposure:Float = 1;

  /**
   * El resplandor de lo que brilla, y desde cuánta luz empieza.
   */
  public var glow:Float = 0.6;

  public var glowFrom:Float = 1;

  public var saturation:Float = 1;
  public var contrast:Float = 1;
  public var tint:Int = 0xFFFFFF;

  /**
   * Cuánto se oscurecen los bordes.
   */
  public var vignette:Float = 0;

  /**
   * El grano, como el de una película.
   */
  public var grain:Float = 0;

  /**
   * Si los colores quedan como se eligieron. Con `false`, parecen más de película.
   */
  public var keepColors:Bool = true;

  public function new() {}
}
