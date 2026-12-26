package flux3drtx.flixel;

import flixel.FlxCamera;
import flixel.FlxG;
import flux3drtx.notes.RtxNoteField;
import flux3drtx.render.RtxQuality;

/**
 * Las notas del juego dibujadas en 3D. Es una capa que se pone en el HUD, en el lugar de las de siempre:
 *
 * ```haxe
 * var notas = new RtxNotes(new RtxPsychNotes());
 * notas.cameras = [camHUD];
 * insert(members.indexOf(noteGroup) + 1, notas);
 * notas.start();
 * ```
 *
 * El juego sigue moviendo sus notas como siempre (las teclas, los puntos y los scripts no cambian); esto solo las mira.
 */
class RtxNotes extends RtxScene
{
  public var field(default, null):RtxNoteField = new RtxNoteField();
  public var reader(default, null):RtxNoteReader;

  /**
   * A cuántos píxeles están los ojos: con menos se nota más la profundidad. FunkinModchart y Modcharting Tools usan 1000.
   */
  public var eyeDistance:Float = 1000;

  /**
   * Si se ven las notas en 2D además de estas.
   */
  public var keepOriginals(default, null):Bool = false;

  var started:Bool = false;
  var waiting:Float = 0;

  public function new(reader:RtxNoteReader, quality:String = 'auto', width:Int = 0, height:Int = 0)
  {
    super(quality, width, height);
    this.reader = reader;
    world.transparent = true;
    world.sky.setColors(0xE8EEFF, 0xFFFFFF, 0x6A7086, 0.5);
    world.sun.power = 1.15;
    world.sun.height = 48;
    world.sun.side = -38;
    world.sun.shadow = false;
    world.look.glow = 0.55;
    world.look.glowFrom = 1.2;
    world.add(field);
    autoAnimate = false;
  }

  override function qualityNamed(name:String):RtxQuality
    return RtxQuality.forNotes(name);

  /**
   * Empieza a dibujarlas, y esconde las de siempre.
   */
  public function start():Bool
  {
    if (!isWorking()) return false;
    started = true;
    reader.prepare();
    if (!keepOriginals) reader.showOriginals(false);
    return true;
  }

  /**
   * Vuelven las notas de siempre.
   */
  public function stop():Void
  {
    started = false;
    reader.showOriginals(true);
  }

  /**
   * Muestra también las notas en 2D, o las esconde.
   */
  public function showOriginals(on:Bool):Void
  {
    keepOriginals = on;
    if (started) reader.showOriginals(on);
  }

  /**
   * Cambia cómo se ven: `arrows`, `skin` o `model`.
   */
  public function setStyle(style:String):Void
  {
    if (reader.style == style) return;
    reader.style = style;
    reader.forgetLooks();
    if (started) reader.prepare();
  }

  override public function update(elapsed:Float):Void
  {
    super.update(elapsed);
    waiting += elapsed;
  }

  override public function draw():Void
  {
    if (!started || !isWorking() || !visible || alpha <= 0) return;
    var camera:FlxCamera = cameras != null && cameras.length > 0 ? cameras[0] : FlxG.camera;
    field.screenWidth = camera.width;
    field.screenHeight = camera.height;
    // la cámara mira derecho al centro de la pantalla: lo que está a 0 de profundidad queda justo donde lo pone el juego
    var zoom:Float = camera.zoom > 0.02 ? camera.zoom : 0.02;
    var away:Float = eyeDistance * field.pixelSize;
    view.setPosition(0, 0, away);
    view.setAngle(0, 0, 0);
    view.fov = 2 * Math.atan(camera.height * field.pixelSize / zoom / 2 / away) * 180 / Math.PI;
    view.near = away * 0.02;
    view.far = away * 12;
    view.place();
    field.place(world.root.world);
    field.lookFrom(view);
    field.begin();
    reader.read(field, waiting);
    field.end(waiting);
    waiting = 0;
    super.draw();
    if (!isWorking()) stop(); // (si la placa no pudo, vuelven las de siempre)
  }

  override public function destroy():Void
  {
    started = false;
    @:privateAccess if (RtxFunctions.notes == this) RtxFunctions.notes = null;
    if (reader != null) reader.dispose();
    super.destroy();
  }
}
