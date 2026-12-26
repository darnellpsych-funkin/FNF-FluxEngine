package flux3drtx.flixel;

#if flux3drtx_funkinmodchart
import flixel.FlxG;
import flux3drtx.notes.RtxNotePath;
import flux3drtx.notes.RtxNotePlace;
import modchart.Manager;
import modchart.backend.core.ArrowData;
import modchart.backend.core.ModifierOutput;
import modchart.backend.core.VisualParameters;
import modchart.backend.math.Vector3;
import modchart.backend.standalone.Adapter;
import modchart.engine.PlayField;

/**
 * Los modcharts de FunkinModchart (de TheoDev), y los de Modcharting Tools si el engine los pasa por ahí (como FluxModChart).
 *
 * Se compila con `-D flux3drtx_funkinmodchart`, en los engines que tienen esa librería.
 */
class RtxFunkinModchart extends RtxNotePath
{
  static function manager():Null<Manager>
  {
    var found:Null<Manager> = Manager.instance;
    return found != null && found.exists && Adapter.instance != null && found.playfields.length > 0 ? found : null;
  }

  override public function active():Bool
    return manager() != null;

  override public function copies():Int
    return manager().playfields.length;

  override public function showOriginals(on:Bool):Void
  {
    var found:Null<Manager> = manager();
    if (found != null) found.visible = on;
  }

  final base:Vector3 = new Vector3();

  override public function locate(out:RtxNotePlace, copy:Int, player:Int, lane:Int, time:Float, distance:Float, kind:Int):Void
  {
    var field:PlayField = manager().playfields[copy];
    var x:Float = Adapter.instance.getDefaultReceptorX(lane, player) + Manager.ARROW_SIZEDIV2;
    var y:Float = Adapter.instance.getDefaultReceptorY(lane, player) + Manager.ARROW_SIZEDIV2;
    // (las mismas cuentas que hace la librería antes de dibujar cada cosa)
    var shift:Float = FlxG.height * 0.25 * field.getPercent('centered2', player);
    if (kind == RtxNotePath.HOLD)
    {
      var long:Float = field.getPercent('longHolds', player) - field.getPercent('shortHolds', player) + 1;
      if (long != 1)
      {
        time = holdStart + (time - holdStart) * long;
        distance = time - Adapter.instance.getSongPosition();
      }
      time += shift;
    }
    distance += shift;
    if (kind == RtxNotePath.RECEPTOR) time += shift;
    var data:ArrowData = {
      hitTime: time,
      distance: distance,
      lane: lane,
      player: player,
      isTapArrow: kind != RtxNotePath.RECEPTOR
    };
    base.setTo(x, y, 0);
    var output:ModifierOutput = field.modifiers.getPath(base, data);
    var looks:VisualParameters = output.visuals;
    // La posición ya viene achatada por la perspectiva: se vuelve para atrás. (Los ojos están a 1000 píxeles.)
    var depth:Float = output.pos.z;
    out.alpha = looks.alpha;
    if (!(depth > 0.02))
    {
      out.alpha = 0;
      return;
    }
    var middleX:Float = FlxG.width / 2;
    var middleY:Float = FlxG.height / 2;
    var flatX:Float = output.pos.x;
    var flatY:Float = output.pos.y;
    out.angleX = looks.angleX;
    out.angleY = kind == RtxNotePath.HOLD ? looks.angleY * field.getPercent('dizzyHolds', player) : looks.angleY;
    out.angleZ = looks.angleZ;
    out.scaleX = looks.scaleX;
    out.scaleY = looks.scaleY;
    out.skewX = looks.skewX;
    out.skewY = looks.skewY;
    if (looks.glow > 0)
    {
      out.glow = looks.glow > 1 ? 1 : looks.glow;
      out.glowColor = (part(looks.glowR) << 16) | (part(looks.glowG) << 8) | part(looks.glowB);
    }
    var orient:Float = kind == RtxNotePath.HOLD ? 0 : field.getPercent('orient', player);
    if (orient != 0)
    {
      base.setTo(x, y, 0);
      var next:ModifierOutput = field.modifiers.getPath(base, data, 1, false, true);
      var angle:Float = -90 + Math.atan2(next.pos.y - flatY, next.pos.x - flatX) * 180 / Math.PI;
      out.angleZ += ((angle + 180) % 360 + 360) % 360 * orient - 180 * orient;
    }
    // el `PlayField` entero también se puede mover, girar y agrandar
    if (field.x != 0 || field.y != 0 || field.angle != 0 || field.scale.x != 1 || field.scale.y != 1)
    {
      var px:Float = (flatX - field.origin.x) * field.scale.x;
      var py:Float = (flatY - field.origin.y) * field.scale.y;
      var c:Float = Math.cos(field.angle * Math.PI / 180);
      var s:Float = Math.sin(field.angle * Math.PI / 180);
      flatX = px * c - py * s + field.origin.x - field.offset.x + field.x;
      flatY = px * s + py * c + field.origin.y - field.offset.y + field.y;
      out.angleZ += field.angle;
      out.scaleX *= field.scale.x;
      out.scaleY *= field.scale.y;
    }
    out.x = (flatX - middleX) * depth + middleX;
    out.y = (flatY - middleY) * depth + middleY;
    out.z = (1 - depth) * 1000;
  }

  static inline function part(value:Float):Int
    return value <= 0 ? 0 : (value >= 1 ? 255 : Std.int(value * 255));
}
#end
