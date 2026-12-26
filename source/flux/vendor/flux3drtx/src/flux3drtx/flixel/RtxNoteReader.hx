package flux3drtx.flixel;

import flixel.FlxSprite;
import flixel.graphics.frames.FlxFrame;
import flux3drtx.notes.RtxCutout;
import flux3drtx.notes.RtxNoteField;
import flux3drtx.notes.RtxNoteLook;
import flux3drtx.notes.RtxNotePath;
import flux3drtx.notes.RtxNotePlace;
import flux3drtx.scene.RtxActor;
import flux3drtx.texture.RtxImage;

/**
 * El que lee las notas de un juego para que `RtxNotes` las dibuje en 3D. Hay uno para cada clase de engine.
 */
class RtxNoteReader
{
  /**
   * Cómo se ven: `arrows` (flechas hechas acá), `skin` (los dibujos del juego, recortados en 3D) o `model` (los modelos de `noteModel` y
   * `receptorModel`).
   */
  public var style:String = 'arrows';

  /**
   * Los modelos para `model`. Tienen que apuntar para arriba.
   */
  public var noteModel:Null<RtxActor> = null;

  public var receptorModel:Null<RtxActor> = null;

  /**
   * Si los modelos se pintan con el color de cada nota.
   */
  public var tintModels:Bool = true;

  /**
   * Los modcharts que se leen. Se usa el primero que esté moviendo las notas.
   */
  public var paths:Array<RtxNotePath> = [];

  /**
   * Cuántas chispas hacen las notas del oponente (0 es ninguna).
   */
  public var opponentSparks:Float = 0.45;

  final looks:Map<String, RtxNoteLook> = new Map();

  public function new() {}

  /**
   * Le pasa al dibujante las notas de este momento. Se llama una vez por cuadro.
   */
  public function read(field:RtxNoteField, elapsed:Float):Void {}

  /**
   * Muestra o esconde las notas en 2D.
   */
  public function showOriginals(on:Bool):Void {}

  /**
   * Arma antes de empezar todo lo que va a hacer falta, para que no se trabe en el medio de la canción.
   */
  public function prepare():Void {}

  /**
   * Vuelve a armar cómo se ve cada nota (después de cambiar `style` o los modelos).
   */
  public function forgetLooks():Void
  {
    for (look in looks) look.dispose();
    looks.clear();
  }

  public function dispose():Void
    forgetLooks();

  function currentPath():Null<RtxNotePath>
  {
    for (path in paths) if (path.active()) return path;
    return null;
  }

  /**
   * Los colores de siempre de cada flecha: el de la nota, el claro y el oscuro.
   */
  static final COLORS:Array<Array<Int>> = [
    [0xC24B99, 0xFFFFFF, 0x3C1F56], [0x00FFFF, 0xFFFFFF, 0x1542B7], [0x12FA05, 0xFFFFFF, 0x0A4447], [0xF9393F, 0xFFFFFF, 0x651038], [0xF5F5F5, 0xFFFFFF, 0x4A4A55]
  ];

  /**
   * Cómo se ve una nota (o un receptor) de estas características. La arma la primera vez.
   *
   * @param direction 0 izquierda, 1 abajo, 2 arriba, 3 derecha, y 4 un círculo.
   * @param colors El de la nota, el claro y el oscuro, o `null` si los colores ya están en el dibujo.
   * @param frame El cuadro del dibujo.
   * @param receptor Si es de un receptor.
   * @param special Si es una nota con su propio dibujo, que tiene que reconocerse: se recorta aunque las demás sean flechas.
   */
  function lookFor(direction:Int, colors:Null<Array<Int>>, frame:Null<FlxFrame>, size:Float, pixels:Bool, receptor:Bool, special:Bool):Null<RtxNoteLook>
  {
    var drawn:Bool = style == 'skin' || special;
    var shown:Array<Int> = colors == null ? COLORS[direction < 0 || direction > 4 ? 4 : direction] : colors;
    var key:String = drawn ? 'dibujo ${frame == null || frame.parent == null ? '' : frame.parent.key} ${frame == null ? '' : frame.name} ${colors == null ? '' : colors.join(' ')} $receptor' : '$style $direction ${shown.join(' ')} $size $receptor';
    var look:Null<RtxNoteLook> = looks.get(key);
    if (look != null || looks.exists(key)) return look;
    if (drawn)
    {
      var image:Null<RtxImage> = RtxPicture.ofFrame(frame);
      if (image != null)
      {
        // (los receptores están en gris: su color es solo el de su luz)
        if (colors != null && !receptor) image = RtxCutout.paint(image, colors[0], colors[1], colors[2]);
        look = RtxNoteLook.drawn(receptor ? null : image, receptor ? image : null, image.height, pixels, receptor || colors != null ? shown : null);
        if (receptor ? look.receptor == null : look.note == null) look = null;
      }
    }
    if (look == null && style == 'model' && noteModel != null)
    {
      look = RtxNoteLook.modeled(noteModel, receptorModel == null ? noteModel : receptorModel, direction > 3 ? 0 : RtxNoteLook.TURNS[direction], shown[0], shown[1], shown[2], tintModels);
      look.size = size;
    }
    if (look == null)
    {
      look = RtxNoteLook.shaped(direction > 3 ? 'circle' : 'arrow', direction > 3 ? 0 : RtxNoteLook.TURNS[direction], shown[0], shown[1], shown[2]);
      look.size = size;
    }
    looks.set(key, look);
    return look;
  }

  /**
   * Pone en `out` dónde está un sprite y cómo se ve.
   */
  static function placeSprite(out:RtxNotePlace, sprite:FlxSprite):Void
  {
    // el centro del dibujo, con la misma cuenta que hace Flixel
    var dx:Float = (sprite.frameWidth / 2 - sprite.origin.x) * sprite.scale.x;
    var dy:Float = (sprite.frameHeight / 2 - sprite.origin.y) * sprite.scale.y;
    if (sprite.angle != 0)
    {
      var c:Float = Math.cos(sprite.angle * Math.PI / 180);
      var s:Float = Math.sin(sprite.angle * Math.PI / 180);
      var turned:Float = dx * c - dy * s;
      dy = dx * s + dy * c;
      dx = turned;
    }
    out.x = sprite.x - sprite.offset.x + sprite.origin.x + dx;
    out.y = sprite.y - sprite.offset.y + sprite.origin.y + dy;
    out.angleZ = sprite.angle;
    out.scaleX = sprite.scale.x;
    out.scaleY = sprite.scale.y;
    out.alpha = sprite.alpha;
  }

  /**
   * Si un sprite se ve. (FunkinModchart esconde los que dibuja él, y se acuerda aparte de cómo estaban.)
   */
  static inline function isShown(sprite:FlxSprite):Bool
    return sprite.exists && #if flux3drtx_funkinmodchart sprite._fmVisible != false #else sprite.visible #end;
}
