package flux3drtx.render;

/**
 * Cuánto trabaja la placa de video.
 */
class RtxQuality
{
  /**
   * A qué tamaño se dibuja la escena, comparado con el de la imagen final.
   */
  public var scale:Float = 1;

  /**
   * El tamaño del mapa de sombras del sol (sin rayos).
   */
  public var shadowSize:Int = 2048;

  /**
   * Los rincones más oscuros (sin rayos).
   */
  public var corners:Bool = true;

  /**
   * Los reflejos con lo que ya se ve en la imagen (sin rayos).
   */
  public var screenReflections:Bool = true;

  /**
   * El reflejo del piso (`RtxWorld.mirror`), y a qué tamaño (sin rayos).
   */
  public var mirror:Float = 0.5;

  public var glow:Bool = true;

  /**
   * Suavizar los bordes.
   */
  public var smooth:Bool = true;

  /**
   * Los rayos: luz que rebota, reflejos y sombras calculados de verdad.
   */
  public var rays:Bool = false;

  /**
   * A qué tamaño se calculan los rayos.
   */
  public var rayScale:Float = 0.5;

  /**
   * Hasta qué aspereza se trazan los reflejos.
   */
  public var rayRoughness:Float = 0.6;

  /**
   * Hasta dónde llegan los rayos.
   */
  public var rayLength:Float = 100;

  /**
   * Cuántos cuadros se juntan para sacar el ruido, y cuántas pasadas alisan lo que queda.
   */
  public var memory:Int = 24;

  public var filter:Int = 4;

  /**
   * El tamaño de las imágenes que ven los rayos.
   */
  public var rayTextures:Int = 256;

  /**
   * Dibuja todo de una sola vez, sin guardar antes de qué está hecho cada punto. Es mucho más liviano cuando casi toda la imagen está vacía
   * (las notas en 3D), pero no tiene reflejos, rincones oscuros ni rayos. Solo para escenas transparentes.
   */
  public var direct:Bool = false;

  public function new() {}

  /**
   * La de las notas en 3D: `low`, `medium` o `high`.
   */
  public static function forNotes(name:String):RtxQuality
  {
    var quality:RtxQuality = new RtxQuality();
    quality.direct = true;
    quality.shadowSize = 0;
    quality.mirror = 0;
    quality.corners = quality.screenReflections = false;
    switch (name == null ? '' : name.toLowerCase())
    {
      case 'low' | 'baja':
        quality.scale = 0.75;
        quality.glow = false;
      case 'medium' | 'media':
        quality.scale = 1;
      default:
        quality.scale = 1.5;
    }
    return quality;
  }

  /**
   * `low`, `medium`, `high`, `rtx` o `ultra`.
   */
  public static function named(name:String):RtxQuality
  {
    var quality:RtxQuality = new RtxQuality();
    switch (name == null ? '' : name.toLowerCase())
    {
      case 'low' | 'baja':
        quality.scale = 0.6;
        quality.shadowSize = 1024;
        quality.corners = quality.screenReflections = quality.glow = false;
        quality.mirror = 0.4;
      case 'medium' | 'media':
        quality.scale = 0.8;
        quality.shadowSize = 1024;
        quality.corners = quality.screenReflections = false;
      case 'rtx':
        quality.rays = true;
      case 'ultra':
        quality.rays = true;
        quality.rayScale = 1;
        quality.rayTextures = 512;
        quality.memory = 32;
      default:
    }
    return quality;
  }
}
