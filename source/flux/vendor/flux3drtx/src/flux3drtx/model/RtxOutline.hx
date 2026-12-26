package flux3drtx.model;

/**
 * El contorno de una figura plana: una lista de puntos `[x, y]`. Acá se redondea, se achica, se llena de triángulos o se saca de un dibujo.
 *
 * Los contornos de afuera van para el lado contrario a las agujas del reloj (con `y` para arriba), y los agujeros para el otro lado.
 */
class RtxOutline
{
  /**
   * El área: positiva si va para el lado contrario a las agujas del reloj.
   */
  public static function area(points:Array<Array<Float>>):Float
  {
    var sum:Float = 0;
    for (i in 0...points.length)
    {
      var a:Array<Float> = points[i];
      var b:Array<Float> = points[(i + 1) % points.length];
      sum += a[0] * b[1] - b[0] * a[1];
    }
    return sum / 2;
  }

  /**
   * El mismo contorno, para el lado que se pida.
   */
  public static function facing(points:Array<Array<Float>>, outside:Bool = true):Array<Array<Float>>
  {
    if ((area(points) > 0) == outside) return points;
    var other:Array<Array<Float>> = points.copy();
    other.reverse();
    return other;
  }

  /**
   * Redondea las esquinas.
   * @param radius Cuánto, en las mismas medidas que los puntos. Con una lista, uno para cada esquina.
   * @param steps En cuántas partes se divide cada curva.
   */
  public static function round(points:Array<Array<Float>>, radius:Float, steps:Int = 4, ?each:Array<Float>):Array<Array<Float>>
  {
    var out:Array<Array<Float>> = [];
    var count:Int = points.length;
    for (i in 0...count)
    {
      var a:Array<Float> = points[(i + count - 1) % count];
      var p:Array<Float> = points[i];
      var b:Array<Float> = points[(i + 1) % count];
      var r:Float = each != null && i < each.length ? each[i] : radius;
      var ax:Float = a[0] - p[0];
      var ay:Float = a[1] - p[1];
      var bx:Float = b[0] - p[0];
      var by:Float = b[1] - p[1];
      var la:Float = Math.sqrt(ax * ax + ay * ay);
      var lb:Float = Math.sqrt(bx * bx + by * by);
      if (la < 1e-9 || lb < 1e-9) continue;
      var cos:Float = (ax * bx + ay * by) / la / lb;
      if (r <= 0 || cos < -0.999)
      {
        out.push([p[0], p[1]]);
        continue;
      }
      // hasta dónde llega la curva en cada lado
      var half:Float = Math.acos(cos > 1 ? 1 : cos) / 2;
      var reach:Float = Math.min(r / Math.tan(half), Math.min(la, lb) * 0.49);
      var x0:Float = p[0] + ax / la * reach;
      var y0:Float = p[1] + ay / la * reach;
      var x1:Float = p[0] + bx / lb * reach;
      var y1:Float = p[1] + by / lb * reach;
      for (k in 0...steps + 1)
      {
        var t:Float = k / steps;
        var u:Float = 1 - t;
        // (un arco de círculo: una curva con el punto del medio más o menos pesado)
        var w:Float = Math.sin(half);
        var d:Float = u * u + 2 * u * t * w + t * t;
        out.push([(u * u * x0 + 2 * u * t * w * p[0] + t * t * x1) / d, (u * u * y0 + 2 * u * t * w * p[1] + t * t * y1) / d]);
      }
    }
    return out;
  }

  /**
   * Para dónde mira cada punto del contorno (para afuera de la figura). El tercer número es cuánto hay que moverlo para que sus dos lados
   * se corran lo mismo.
   */
  public static function normals(points:Array<Array<Float>>):Array<Array<Float>>
  {
    var count:Int = points.length;
    var sides:Array<Array<Float>> = [];
    for (i in 0...count)
    {
      var a:Array<Float> = points[i];
      var b:Array<Float> = points[(i + 1) % count];
      var dx:Float = b[0] - a[0];
      var dy:Float = b[1] - a[1];
      var length:Float = Math.sqrt(dx * dx + dy * dy);
      sides.push(length < 1e-9 ? [0, 0] : [dy / length, -dx / length]);
    }
    var out:Array<Array<Float>> = [];
    for (i in 0...count)
    {
      var a:Array<Float> = sides[(i + count - 1) % count];
      var b:Array<Float> = sides[i];
      var x:Float = a[0] + b[0];
      var y:Float = a[1] + b[1];
      var length:Float = Math.sqrt(x * x + y * y);
      if (length < 1e-6)
      {
        out.push([b[0], b[1], 1]);
        continue;
      }
      x /= length;
      y /= length;
      var turn:Float = x * b[0] + y * b[1];
      out.push([x, y, Math.min(1 / Math.max(turn, 0.1), 2.5)]);
    }
    return out;
  }

  /**
   * El contorno corrido para afuera (o para adentro, con un número negativo).
   */
  public static function moved(points:Array<Array<Float>>, amount:Float):Array<Array<Float>>
  {
    var to:Array<Array<Float>> = normals(points);
    return [for (i in 0...points.length) [points[i][0] + to[i][0] * to[i][2] * amount, points[i][1] + to[i][1] * to[i][2] * amount]];
  }

  /**
   * Los triángulos que llenan una figura con agujeros. Los números son los de los puntos, con los de `holes` atrás de los de `outer`.
   */
  public static function fill(outer:Array<Array<Float>>, ?holes:Array<Array<Array<Float>>>):Array<Int>
  {
    var points:Array<Array<Float>> = outer.copy();
    var loop:Array<Int> = [for (i in 0...outer.length) i];
    if (area(outer) < 0) loop.reverse();
    if (holes != null)
    {
      var rings:Array<Array<Int>> = [];
      for (hole in holes)
      {
        var ring:Array<Int> = [for (i in 0...hole.length) points.length + i];
        if (area(hole) > 0) ring.reverse();
        for (p in hole) points.push(p);
        rings.push(ring);
      }
      // cada agujero se une al borde con un corte: primero el que está más a la derecha
      function right(ring:Array<Int>):Int
      {
        var best:Int = 0;
        for (i in 0...ring.length) if (points[ring[i]][0] > points[ring[best]][0]) best = i;
        return best;
      }
      rings.sort(function(a, b) {
        var x:Float = points[a[right(a)]][0];
        var y:Float = points[b[right(b)]][0];
        return x > y ? -1 : (x < y ? 1 : 0);
      });
      for (ring in rings)
      {
        if (ring.length < 3) continue;
        var from:Int = right(ring);
        var to:Int = bridge(points, loop, points[ring[from]]);
        if (to < 0) continue;
        var joined:Array<Int> = loop.slice(0, to + 1);
        for (i in 0...ring.length + 1) joined.push(ring[(from + i) % ring.length]);
        loop = joined.concat(loop.slice(to));
      }
    }
    return clip(points, loop);
  }

  /**
   * El punto del borde que se ve derecho desde un agujero.
   */
  static function bridge(points:Array<Array<Float>>, loop:Array<Int>, from:Array<Float>):Int
  {
    var x:Float = from[0];
    var y:Float = from[1];
    var near:Float = Math.POSITIVE_INFINITY;
    var best:Int = -1;
    for (i in 0...loop.length)
    {
      var a:Array<Float> = points[loop[i]];
      var next:Int = (i + 1) % loop.length;
      var b:Array<Float> = points[loop[next]];
      if ((a[1] > y) == (b[1] > y) && a[1] != y) continue;
      if (a[1] == b[1]) continue;
      var at:Float = a[0] + (y - a[1]) / (b[1] - a[1]) * (b[0] - a[0]);
      if (at < x - 1e-9 || at >= near) continue;
      if (Math.min(a[1], b[1]) > y || Math.max(a[1], b[1]) < y) continue;
      near = at;
      best = a[0] > b[0] ? i : next;
    }
    if (best < 0) return -1;
    // si algo tapa a ese punto, se usa el que lo tapa
    var target:Array<Float> = points[loop[best]];
    var slope:Float = Math.POSITIVE_INFINITY;
    var chosen:Int = best;
    for (i in 0...loop.length)
    {
      var p:Array<Float> = points[loop[i]];
      if (p == target || p[0] < x || !inside(p, from, [near, y], target)) continue;
      var angle:Float = Math.abs(p[1] - y) / Math.max(p[0] - x, 1e-9);
      if (angle < slope)
      {
        slope = angle;
        chosen = i;
      }
    }
    return chosen;
  }

  static function inside(p:Array<Float>, a:Array<Float>, b:Array<Float>, c:Array<Float>):Bool
  {
    var d1:Float = (b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0]);
    var d2:Float = (c[0] - b[0]) * (p[1] - b[1]) - (c[1] - b[1]) * (p[0] - b[0]);
    var d3:Float = (a[0] - c[0]) * (p[1] - c[1]) - (a[1] - c[1]) * (p[0] - c[0]);
    return (d1 >= 0 && d2 >= 0 && d3 >= 0) || (d1 <= 0 && d2 <= 0 && d3 <= 0);
  }

  /**
   * Corta las puntas de a una hasta que no queda nada.
   */
  static function clip(points:Array<Array<Float>>, loop:Array<Int>):Array<Int>
  {
    var out:Array<Int> = [];
    var rest:Array<Int> = loop.copy();
    var i:Int = 0;
    var tries:Int = 0;
    while (rest.length > 3)
    {
      var count:Int = rest.length;
      i = i % count;
      var a:Int = rest[(i + count - 1) % count];
      var b:Int = rest[i];
      var c:Int = rest[(i + 1) % count];
      var pa:Array<Float> = points[a];
      var pb:Array<Float> = points[b];
      var pc:Array<Float> = points[c];
      var turn:Float = (pb[0] - pa[0]) * (pc[1] - pa[1]) - (pb[1] - pa[1]) * (pc[0] - pa[0]);
      var good:Bool = turn > 0;
      if (good && tries <= count)
      {
        for (k in rest)
        {
          var p:Array<Float> = points[k];
          if (same(p, pa) || same(p, pb) || same(p, pc)) continue;
          if (inside(p, pa, pb, pc))
          {
            good = false;
            break;
          }
        }
      }
      // (si no hay ninguna punta buena, la figura se cruza con ella misma: se corta igual)
      if (good || tries > count * 2)
      {
        if (turn > 0) for (k in [a, b, c]) out.push(k);
        rest.splice(i, 1);
        tries = 0;
      }
      else
      {
        i++;
        tries++;
      }
    }
    if (rest.length == 3) for (k in rest) out.push(k);
    return out;
  }

  static inline function same(a:Array<Float>, b:Array<Float>):Bool
    return a[0] == b[0] && a[1] == b[1];

  /**
   * Los contornos de lo que no es transparente en un dibujo, con `y` para arriba: los de afuera y los agujeros.
   * @param solid Cuánto tapa cada punto, de 0 a 1. Afuera del dibujo tiene que dar 0.
   * @param squares Si los bordes quedan cuadrados, para los dibujos de pixeles.
   */
  public static function trace(width:Int, height:Int, solid:(Int, Int) -> Float, squares:Bool = false):Array<Array<Array<Float>>>
  {
    return squares ? traceSquares(width, height, solid) : traceSmooth(width, height, solid);
  }

  static function traceSmooth(width:Int, height:Int, solid:(Int, Int) -> Float):Array<Array<Array<Float>>>
  {
    // entre cada cuatro puntos pasa un pedazo del borde ("marching squares"); cada pedazo va de un lado del cuadro a otro
    var next:Map<Int, Array<Int>> = new Map();
    var places:Map<Int, Array<Float>> = new Map();
    var wide:Int = width + 3;
    inline function value(x:Int, y:Int):Float
      return x < 0 || y < 0 || x >= width || y >= height ? 0 : solid(x, y);
    function horizontal(x:Int, y:Int, a:Float, b:Float):Int
    {
      var key:Int = ((y + 1) * wide + x + 1) * 2;
      if (!places.exists(key)) places.set(key, [x + 0.5 + (0.5 - a) / (b - a), -(y + 0.5)]);
      return key;
    }
    function vertical(x:Int, y:Int, a:Float, b:Float):Int
    {
      var key:Int = ((y + 1) * wide + x + 1) * 2 + 1;
      if (!places.exists(key)) places.set(key, [x + 0.5, -(y + 0.5 + (0.5 - a) / (b - a))]);
      return key;
    }
    function join(from:Int, to:Int):Void
    {
      if (next.exists(from)) next.get(from).push(to);
      else next.set(from, [to]);
    }
    for (y in -1...height)
    {
      for (x in -1...width)
      {
        var a:Float = value(x, y);
        var b:Float = value(x + 1, y);
        var c:Float = value(x + 1, y + 1);
        var d:Float = value(x, y + 1);
        var kind:Int = (a >= 0.5 ? 1 : 0) | (b >= 0.5 ? 2 : 0) | (c >= 0.5 ? 4 : 0) | (d >= 0.5 ? 8 : 0);
        if (kind == 0 || kind == 15) continue;
        inline function top():Int return horizontal(x, y, a, b);
        inline function bottom():Int return horizontal(x, y + 1, d, c);
        inline function left():Int return vertical(x, y, a, d);
        inline function right():Int return vertical(x + 1, y, b, c);
        // (lo de adentro queda siempre del mismo lado)
        switch (kind)
        {
          case 1: join(left(), top());
          case 2: join(top(), right());
          case 3: join(left(), right());
          case 4: join(right(), bottom());
          case 5:
            join(right(), top());
            join(left(), bottom());
          case 6: join(top(), bottom());
          case 7: join(left(), bottom());
          case 8: join(bottom(), left());
          case 9: join(bottom(), top());
          case 10:
            join(top(), left());
            join(bottom(), right());
          case 11: join(bottom(), right());
          case 12: join(right(), left());
          case 13: join(right(), top());
          case 14: join(top(), left());
          default:
        }
      }
    }
    return follow(next, places);
  }

  static function traceSquares(width:Int, height:Int, solid:(Int, Int) -> Float):Array<Array<Array<Float>>>
  {
    var next:Map<Int, Array<Int>> = new Map();
    var places:Map<Int, Array<Float>> = new Map();
    var wide:Int = width + 1;
    inline function full(x:Int, y:Int):Bool
      return x >= 0 && y >= 0 && x < width && y < height && solid(x, y) >= 0.5;
    function join(ax:Int, ay:Int, bx:Int, by:Int):Void
    {
      var from:Int = ay * wide + ax;
      var to:Int = by * wide + bx;
      places.set(from, [ax, -ay]);
      places.set(to, [bx, -by]);
      if (next.exists(from)) next.get(from).push(to);
      else next.set(from, [to]);
    }
    for (y in 0...height)
    {
      for (x in 0...width)
      {
        if (!full(x, y)) continue;
        if (!full(x, y - 1)) join(x + 1, y, x, y);
        if (!full(x - 1, y)) join(x, y, x, y + 1);
        if (!full(x, y + 1)) join(x, y + 1, x + 1, y + 1);
        if (!full(x + 1, y)) join(x + 1, y + 1, x + 1, y);
      }
    }
    return follow(next, places);
  }

  static function follow(next:Map<Int, Array<Int>>, places:Map<Int, Array<Float>>):Array<Array<Array<Float>>>
  {
    var loops:Array<Array<Array<Float>>> = [];
    for (start in [for (key in next.keys()) key])
    {
      while (next.exists(start) && next.get(start).length > 0)
      {
        var loop:Array<Array<Float>> = [];
        var at:Int = start;
        while (next.exists(at) && next.get(at).length > 0)
        {
          loop.push(places.get(at));
          at = next.get(at).pop();
        }
        if (at == start && loop.length > 2) loops.push(loop);
      }
    }
    return loops;
  }

  /**
   * Saca los puntos que no hacen falta: los que se corren menos de `tolerance` de la línea.
   */
  public static function simplify(points:Array<Array<Float>>, tolerance:Float):Array<Array<Float>>
  {
    if (points.length < 5) return points;
    // se corta en los dos puntos más lejanos entre sí
    var far:Int = 0;
    var most:Float = -1;
    for (i in 0...points.length)
    {
      var dx:Float = points[i][0] - points[0][0];
      var dy:Float = points[i][1] - points[0][1];
      if (dx * dx + dy * dy > most)
      {
        most = dx * dx + dy * dy;
        far = i;
      }
    }
    var keep:Array<Bool> = [for (i in 0...points.length + 1) false];
    keep[0] = keep[far] = keep[points.length] = true;
    var pending:Array<Array<Int>> = [[0, far], [far, points.length]];
    while (pending.length > 0)
    {
      var part:Array<Int> = pending.pop();
      var a:Array<Float> = points[part[0]];
      var b:Array<Float> = points[part[1] % points.length];
      var dx:Float = b[0] - a[0];
      var dy:Float = b[1] - a[1];
      var length:Float = Math.sqrt(dx * dx + dy * dy);
      var worst:Float = tolerance;
      var where:Int = -1;
      for (i in part[0] + 1...part[1])
      {
        var px:Float = points[i][0] - a[0];
        var py:Float = points[i][1] - a[1];
        var off:Float = length < 1e-9 ? Math.sqrt(px * px + py * py) : Math.abs(px * dy - py * dx) / length;
        if (off > worst)
        {
          worst = off;
          where = i;
        }
      }
      if (where < 0) continue;
      keep[where] = true;
      pending.push([part[0], where]);
      pending.push([where, part[1]]);
    }
    return [for (i in 0...points.length) if (keep[i]) points[i]];
  }
}
