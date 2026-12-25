package flux3drtx.scene;

import haxe.ds.Vector;

/**
 * Una animación de un modelo: cómo se mueve cada parte.
 */
class RtxAnimation
{
  public var name:String;

  /**
   * Cuánto dura, en segundos.
   */
  public var length:Float = 0;

  public var tracks:Array<RtxTrack> = [];

  public function new(name:String)
    this.name = name;
}

enum abstract RtxTrackKind(Int)
{
  var MOVE = 0;
  var TURN = 1;
  var SCALE = 2;
  var SHAPES = 3;
}

enum abstract RtxTrackStyle(Int)
{
  var LINEAR = 0;
  var STEP = 1;
  var CURVE = 2;
}

/**
 * Cómo cambia una sola cosa de una parte del modelo.
 */
class RtxTrack
{
  /**
   * El número de la parte en `RtxActor.parts`.
   */
  public var part:Int;

  public var kind:RtxTrackKind;
  public var style:RtxTrackStyle;
  public var times:Vector<Float>;

  /**
   * Los valores de cada momento, uno atrás del otro. (Con `CURVE` van de a tres: entrada, valor y salida.)
   */
  public var values:Vector<Float>;

  /**
   * Cuántos números tiene cada valor.
   */
  public var size:Int;

  var at:Int = 0;

  public function new(part:Int, kind:RtxTrackKind, style:RtxTrackStyle, times:Vector<Float>, values:Vector<Float>, size:Int)
  {
    this.part = part;
    this.kind = kind;
    this.style = style;
    this.times = times;
    this.values = values;
    this.size = size;
  }

  /**
   * Escribe en `out` el valor que tiene en ese momento.
   */
  public function sample(time:Float, out:Vector<Float>, to:Int):Void
  {
    var last:Int = times.length - 1;
    var stride:Int = style == CURVE ? size * 3 : size;
    var middle:Int = style == CURVE ? size : 0;
    if (last < 0) return;
    if (time <= times[0] || last == 0)
    {
      for (c in 0...size) out[to + c] = values[middle + c];
      return;
    }
    if (time >= times[last])
    {
      for (c in 0...size) out[to + c] = values[last * stride + middle + c];
      return;
    }
    // (casi siempre es el mismo lugar que la vez anterior, o el que sigue)
    if (at >= last || times[at] > time) at = 0;
    while (at < last - 1 && times[at + 1] <= time) at++;
    var from:Int = at * stride;
    var next:Int = from + stride;
    if (style == STEP)
    {
      for (c in 0...size) out[to + c] = values[from + c];
      return;
    }
    var span:Float = times[at + 1] - times[at];
    var t:Float = span <= 0 ? 0 : (time - times[at]) / span;
    if (style == CURVE)
    {
      var t2:Float = t * t;
      var t3:Float = t2 * t;
      for (c in 0...size)
      {
        out[to + c] = (2 * t3 - 3 * t2 + 1) * values[from + size + c] + span * (t3 - 2 * t2 + t) * values[from + size * 2 + c]
          + (-2 * t3 + 3 * t2) * values[next + size + c] + span * (t3 - t2) * values[next + c];
      }
      if (kind == TURN) normalize(out, to);
    }
    else if (kind == TURN) turn(values, from, values, next, t, out, to);
    else
      for (c in 0...size) out[to + c] = values[from + c] + (values[next + c] - values[from + c]) * t;
  }

  static function normalize(q:Vector<Float>, at:Int):Void
  {
    var length:Float = Math.sqrt(q[at] * q[at] + q[at + 1] * q[at + 1] + q[at + 2] * q[at + 2] + q[at + 3] * q[at + 3]);
    if (length == 0) return;
    for (c in 0...4) q[at + c] /= length;
  }

  /**
   * De un giro a otro, por el camino más corto.
   */
  public static function turn(a:Vector<Float>, i:Int, b:Vector<Float>, j:Int, t:Float, out:Vector<Float>, to:Int):Void
  {
    var dot:Float = a[i] * b[j] + a[i + 1] * b[j + 1] + a[i + 2] * b[j + 2] + a[i + 3] * b[j + 3];
    var sign:Float = dot < 0 ? -1 : 1;
    dot *= sign;
    var u:Float = 1 - t;
    var v:Float = t;
    if (dot < 0.9995)
    {
      var angle:Float = Math.acos(dot);
      var s:Float = Math.sin(angle);
      u = Math.sin(u * angle) / s;
      v = Math.sin(t * angle) / s;
    }
    v *= sign;
    for (c in 0...4) out[to + c] = a[i + c] * u + b[j + c] * v;
    normalize(out, to);
  }
}
