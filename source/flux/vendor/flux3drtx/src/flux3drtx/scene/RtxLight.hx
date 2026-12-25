package flux3drtx.scene;

/**
 * Una lámpara. Alumbra para todos lados, o para el lado de sus Z negativas si es un reflector (`spot`).
 */
class RtxLight extends RtxNode
{
  public var spot:Bool = false;

  /**
   * El color, de 0 a 1.
   */
  public var red:Float = 1;

  public var green:Float = 1;
  public var blue:Float = 1;

  /**
   * Cuánta luz da: con 1, a un metro ilumina como el sol.
   */
  public var power:Float = 5;

  /**
   * Hasta dónde llega.
   */
  public var range:Float = 12;

  /**
   * Cuánto se abre un reflector, en grados, y qué parte del borde se difumina (de 0 a 1).
   */
  public var angle:Float = 45;

  public var softEdge:Float = 0.4;

  /**
   * Cuánto mide la lámpara: una más grande hace sombras más borrosas.
   */
  public var size:Float = 0.12;

  /**
   * Si hace sombras. Solo con los rayos, y hasta tres lámparas.
   */
  public var shadow:Bool = false;

  @:allow(flux3drtx) var away:Float = 0;

  public function new(?color:Int, power:Float = 5, range:Float = 12, ?name:String)
  {
    super(name);
    if (color != null) setColor(color);
    this.power = power;
    this.range = range;
  }

  public function setColor(color:Int):Void
  {
    red = ((color >> 16) & 255) / 255;
    green = ((color >> 8) & 255) / 255;
    blue = (color & 255) / 255;
  }
}
