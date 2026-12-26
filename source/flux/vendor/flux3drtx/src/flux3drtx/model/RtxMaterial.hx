package flux3drtx.model;

/**
 * De qué está hecho algo: su color, cuánto brilla, si es de metal, si emite luz.
 */
class RtxMaterial
{
  public var name:String = '';

  /**
   * El color, de 0 a 1, como se elige en cualquier programa de dibujo. Se multiplica por la imagen.
   */
  public var red:Float = 1;

  public var green:Float = 1;
  public var blue:Float = 1;
  public var alpha:Float = 1;

  public var texture:Null<RtxTexture> = null;

  /**
   * El relieve de la superficie (un `normal map`).
   */
  public var normalMap:Null<RtxTexture> = null;

  public var normalStrength:Float = 1;

  /**
   * La aspereza en el verde y el metal en el azul, como en los `.gltf`.
   */
  public var surfaceMap:Null<RtxTexture> = null;

  /**
   * Qué partes emiten luz.
   */
  public var lightMap:Null<RtxTexture> = null;

  /**
   * De 0 (un espejo, un piso mojado) a 1 (tiza).
   */
  public var roughness:Float = 0.8;

  /**
   * 1 si es de metal.
   */
  public var metal:Float = 0;

  /**
   * El color de la luz que emite, y cuánta.
   */
  public var lightRed:Float = 1;

  public var lightGreen:Float = 1;
  public var lightBlue:Float = 1;
  public var light:Float = 0;

  /**
   * Si se ve siempre con sus colores, sin que le importe la luz de la escena (un dibujo, un cartel).
   */
  public var flat:Bool = false;

  /**
   * Cómo se mezcla con lo de atrás.
   */
  public var blend:RtxBlend = NONE;

  /**
   * Lo que tenga menos transparencia que esto no se dibuja (rejas, hojas).
   */
  public var alphaCut:Float = 0;

  public var doubleSided:Bool = false;

  /**
   * Si es medio transparente, que se vea solo lo de adelante de todo, y no lo que tiene atrás o adentro el mismo objeto (un fantasma).
   */
  public var oneLayer:Bool = false;

  /**
   * Si los colores de la imagen ya vienen multiplicados por su transparencia, como las de Flixel.
   */
  public var premultiplied:Bool = false;

  /**
   * Cuántas veces se repite la imagen, y cuánto se corre.
   */
  public var repeatX:Float = 1;

  public var repeatY:Float = 1;
  public var offsetX:Float = 0;
  public var offsetY:Float = 0;

  public function new(?name:String)
  {
    if (name != null) this.name = name;
  }

  /**
   * Un color como `0xFF8040`.
   */
  public function setColor(color:Int, alpha:Float = 1):RtxMaterial
  {
    red = ((color >> 16) & 255) / 255;
    green = ((color >> 8) & 255) / 255;
    blue = (color & 255) / 255;
    this.alpha = alpha;
    return this;
  }

  public function setLight(color:Int, power:Float = 1):RtxMaterial
  {
    lightRed = ((color >> 16) & 255) / 255;
    lightGreen = ((color >> 8) & 255) / 255;
    lightBlue = (color & 255) / 255;
    light = power;
    return this;
  }

  public function copy():RtxMaterial
  {
    var other:RtxMaterial = new RtxMaterial(name);
    for (field in Type.getInstanceFields(RtxMaterial))
    {
      var value:Dynamic = Reflect.field(this, field);
      if (!Reflect.isFunction(value)) Reflect.setField(other, field, value);
    }
    return other;
  }

  /**
   * Los colores se eligen como se ven en la pantalla, pero la luz se calcula con los de verdad.
   */
  public static inline function linear(value:Float):Float
    return value <= 0 ? 0 : Math.pow(value, 2.2);
}

enum abstract RtxBlend(String) from String to String
{
  /**
   * No es transparente.
   */
  var NONE = 'none';

  /**
   * Deja ver lo de atrás (un vidrio, humo).
   */
  var MIX = 'mix';

  /**
   * Suma su luz (fuego, chispas, un brillo).
   */
  var ADD = 'add';
}
