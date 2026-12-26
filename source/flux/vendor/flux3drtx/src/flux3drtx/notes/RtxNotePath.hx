package flux3drtx.notes;

/**
 * Por dónde pasan las notas cuando las mueve un modchart. Hay uno por cada librería que se puede leer.
 */
class RtxNotePath
{
  /**
   * Qué se está preguntando: un receptor, una nota o un punto de la cola de una nota larga.
   */
  public static inline final RECEPTOR:Int = 0;

  public static inline final NOTE:Int = 1;
  public static inline final HOLD:Int = 2;

  /**
   * A qué milisegundo empieza la nota larga por la que se pregunta.
   */
  public var holdStart:Float = 0;

  public function new() {}

  /**
   * Si ahora mismo hay un modchart que mueve las notas. Si no, quedan donde las pone el juego.
   */
  public function active():Bool
    return false;

  /**
   * Muestra o esconde las notas que dibuja la librería por su cuenta.
   */
  public function showOriginals(on:Bool):Void {}

  /**
   * Cuántas veces se dibujan todas las notas (los `playfields`).
   */
  public function copies():Int
    return 1;

  /**
   * Dónde está algo.
   * @param out Donde se escribe. Ya viene limpio.
   * @param copy De qué copia de las notas.
   * @param player 0 es el oponente y 1 el jugador.
   * @param time A qué milisegundo de la canción se toca (el de ahora, para un receptor).
   * @param distance Cuántos milisegundos faltan.
   * @param kind `RECEPTOR`, `NOTE` o `HOLD`.
   */
  public function locate(out:RtxNotePlace, copy:Int, player:Int, lane:Int, time:Float, distance:Float, kind:Int):Void {}
}
