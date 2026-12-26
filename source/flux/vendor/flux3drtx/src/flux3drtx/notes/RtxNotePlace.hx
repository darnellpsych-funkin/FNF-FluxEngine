package flux3drtx.notes;

/**
 * Dónde está una nota y cómo se ve. Lo llenan los lectores de modcharts.
 *
 * Todo está en las medidas del juego: píxeles, con `y` para abajo, y los ángulos en grados. `z` es para el lado del jugador: a los 1000 la
 * nota llega a los ojos.
 */
class RtxNotePlace
{
  public var x:Float = 0;
  public var y:Float = 0;
  public var z:Float = 0;

  /**
   * Para arriba o para abajo.
   */
  public var angleX:Float = 0;

  /**
   * Para los costados.
   */
  public var angleY:Float = 0;

  /**
   * Como las agujas del reloj.
   */
  public var angleZ:Float = 0;

  public var scaleX:Float = 1;
  public var scaleY:Float = 1;
  public var skewX:Float = 0;
  public var skewY:Float = 0;
  public var alpha:Float = 1;

  /**
   * Cuánto se tapa de un solo color, como con el modificador `stealth`.
   */
  public var glow:Float = 0;

  public var glowColor:Int = 0xFFFFFF;

  public function new() {}

  /**
   * La vuelve a dejar como nueva.
   */
  public function reset(x:Float = 0, y:Float = 0, z:Float = 0):RtxNotePlace
  {
    this.x = x;
    this.y = y;
    this.z = z;
    angleX = angleY = angleZ = 0;
    scaleX = scaleY = 1;
    skewX = skewY = 0;
    alpha = 1;
    glow = 0;
    glowColor = 0xFFFFFF;
    return this;
  }

  public function copyFrom(other:RtxNotePlace):RtxNotePlace
  {
    x = other.x;
    y = other.y;
    z = other.z;
    angleX = other.angleX;
    angleY = other.angleY;
    angleZ = other.angleZ;
    scaleX = other.scaleX;
    scaleY = other.scaleY;
    skewX = other.skewX;
    skewY = other.skewY;
    alpha = other.alpha;
    glow = other.glow;
    glowColor = other.glowColor;
    return this;
  }
}
