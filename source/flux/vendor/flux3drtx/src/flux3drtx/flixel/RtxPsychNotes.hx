package flux3drtx.flixel;

import flixel.FlxSprite;
import flixel.animation.FlxAnimation;
import flixel.graphics.frames.FlxFrame;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.util.FlxSort;
import flux3drtx.notes.RtxNoteField;
import flux3drtx.notes.RtxNoteLook;
import flux3drtx.notes.RtxNotePath;
import flux3drtx.notes.RtxNotePlace;
import haxe.ds.ObjectMap;

/**
 * Lee las notas de Psych Engine y de los engines que salieron de él (P-Slice, JS Engine, los de Flux...).
 *
 * No necesita que el engine tenga nada en especial: busca sus clases por el nombre cuando ya está andando.
 */
class RtxPsychNotes extends RtxNoteReader
{
  /**
   * La canción que se está jugando (el `PlayState`).
   */
  public static dynamic function currentGame():Dynamic
  {
    var type:Null<Class<Dynamic>> = findClass(['states.PlayState', 'PlayState']);
    return type == null ? null : Reflect.field(type, 'instance');
  }

  /**
   * Para dónde apunta la nota de un carril: 0 izquierda, 1 abajo, 2 arriba, 3 derecha y 4 un círculo. Los engines con más de cuatro teclas
   * lo cambian.
   */
  public static dynamic function directionOf(sprite:FlxSprite, lane:Int):Int
    return lane & 3;

  static final classes:Map<String, Null<Class<Dynamic>>> = new Map();

  static function findClass(names:Array<String>):Null<Class<Dynamic>>
  {
    var key:String = names[0];
    if (classes.exists(key)) return classes.get(key);
    var found:Null<Class<Dynamic>> = null;
    for (name in names) if (found == null) found = Type.resolveClass(name);
    classes.set(key, found);
    return found;
  }

  final game:Dynamic;
  final infos:ObjectMap<FlxSprite, NoteInfo> = new ObjectMap();
  final receptors:Array<Array<ReceptorInfo>> = [[], []];
  final trails:Array<Trail> = [];
  final trailOf:ObjectMap<Dynamic, Trail> = new ObjectMap();
  var shown:Array<NoteInfo> = [];
  var before:Array<NoteInfo> = [];
  var stamp:Int = 0;
  final place:RtxNotePlace = new RtxNotePlace();
  final points:Array<RtxNotePlace> = [];
  var hidden:Bool = false;

  public function new(?game:Dynamic)
  {
    super();
    this.game = game == null ? currentGame() : game;
  }

  static function conductor(field:String, normal:Float):Float
  {
    var type:Null<Class<Dynamic>> = findClass(['backend.Conductor', 'Conductor']);
    var value:Dynamic = type == null ? null : Reflect.field(type, field);
    return value == null ? normal : value;
  }

  override public function read(field:RtxNoteField, elapsed:Float):Void
  {
    if (game == null) return;
    stamp++;
    var strums:FlxTypedGroup<FlxSprite> = Reflect.field(game, 'strumLineNotes');
    var notes:FlxTypedGroup<FlxSprite> = Reflect.field(game, 'notes');
    if (strums == null) return;
    var song:Float = conductor('songPosition', 0);
    var path:Null<RtxNotePath> = currentPath();
    var copies:Int = path == null ? 1 : path.copies();
    if (path != null && hidden) path.showOriginals(false);

    // quiénes están
    for (list in receptors) for (info in list) if (info != null) info.seen = false;
    for (sprite in strums.members) if (sprite != null && sprite.exists) meetReceptor(sprite);
    var list:Array<NoteInfo> = before;
    before = shown;
    shown = list;
    shown.resize(0);
    if (notes != null) for (sprite in notes.members) if (sprite != null && sprite.exists && sprite.alive) shown.push(meetNote(sprite));

    // las que ya no están, porque alguien las acertó
    for (info in before)
    {
      if (info.stamp == stamp) continue;
      infos.remove(info.sprite);
      if (!info.sustain && Reflect.field(info.sprite, 'wasGoodHit') == true) hit(info);
    }
    for (trail in trails) trail.pieces.resize(0);
    for (info in shown)
    {
      if (!info.sustain) continue;
      if (info.trail == null) info.trail = trailFor(info);
      info.trail.pieces.push(info);
    }

    // y a dibujarlos
    for (player in 0...2) for (info in receptors[player]) if (info != null && info.seen) info.move(elapsed);
    for (copy in 0...copies)
    {
      for (player in 0...2)
      {
        for (info in receptors[player])
        {
          if (info == null || !info.seen || !RtxNoteReader.isShown(info.sprite) || info.look == null) continue;
          placeReceptor(info, path, copy, song);
          field.receptor(info.look, place, info.pressed, info.lit);
          if (info.burst > 0) field.hit(info.look, place, info.burst);
          if (info.held) field.grind(info.look, place, elapsed / copies);
        }
      }
      for (info in shown)
      {
        if (info.sustain || info.look == null || !RtxNoteReader.isShown(info.sprite)) continue;
        RtxNoteReader.placeSprite(place.reset(), info.sprite);
        if (path != null) follow(place, path, copy, info.player, info.lane, info.time, info.time - song, RtxNotePath.NOTE);
        field.note(info.look, place);
      }
      for (trail in trails) if (trail.pieces.length > 0) drawTrail(field, trail, path, copy, song);
    }
    for (player in 0...2) for (info in receptors[player]) if (info != null) info.burst = 0;
    var i:Int = trails.length;
    while (--i >= 0)
    {
      if (trails[i].pieces.length > 0) continue;
      trailOf.remove(trails[i].parent);
      trails.splice(i, 1);
    }
  }

  /**
   * Junta lo que dice el modchart con lo que tiene el sprite (su tamaño, su transparencia y lo que lo gire un script).
   */
  static function follow(place:RtxNotePlace, path:RtxNotePath, copy:Int, player:Int, lane:Int, time:Float, distance:Float, kind:Int):Void
  {
    var scaleX:Float = place.scaleX;
    var scaleY:Float = place.scaleY;
    var alpha:Float = place.alpha;
    var angle:Float = place.angleZ;
    path.locate(place.reset(), copy, player, lane, time, distance, kind);
    place.scaleX *= scaleX;
    place.scaleY *= scaleY;
    place.alpha *= alpha;
    place.angleZ += angle;
  }

  function placeReceptor(info:ReceptorInfo, path:Null<RtxNotePath>, copy:Int, song:Float):Void
  {
    RtxNoteReader.placeSprite(place.reset(), info.sprite);
    if (path != null) follow(place, path, copy, info.player, info.lane, song, 0, RtxNotePath.RECEPTOR);
  }

  static function animationOf(sprite:FlxSprite):String
    return sprite.animation == null || sprite.animation.curAnim == null ? '' : sprite.animation.curAnim.name;

  function meetReceptor(sprite:FlxSprite):Void
  {
    var player:Int = Reflect.field(sprite, 'player') == 1 ? 1 : 0;
    var lane:Null<Int> = Reflect.field(sprite, 'noteData');
    if (lane == null || lane < 0) return;
    var info:Null<ReceptorInfo> = receptors[player][lane];
    if (info == null || info.sprite != sprite)
    {
      info = receptors[player][lane] = new ReceptorInfo();
      info.sprite = sprite;
      info.player = player;
      info.lane = lane;
    }
    info.seen = true;
    var animation:String = animationOf(sprite);
    info.isPressed = animation == 'pressed';
    info.isLit = animation == 'confirm';
    if (info.look != null && info.frames == sprite.frames) return;
    info.frames = sprite.frames;
    var direction:Int = directionOf(sprite, lane);
    var still:Null<FlxFrame> = stillFrame(sprite);
    var size:Float = still == null ? Math.max(sprite.frameWidth, sprite.frameHeight) : Math.max(still.sourceSize.x, still.sourceSize.y);
    info.look = lookFor(direction, colorsOf(sprite, direction, false), still, size, !sprite.antialiasing, true, false);
  }

  /**
   * El dibujo del receptor cuando está quieto, aunque ahora esté apretado o prendido.
   */
  static function stillFrame(sprite:FlxSprite):Null<FlxFrame>
  {
    var still:Null<FlxAnimation> = sprite.animation == null ? null : sprite.animation.getByName('static');
    if (still == null || sprite.frames == null || still.frames.length == 0) return sprite.frame;
    var found:Null<FlxFrame> = sprite.frames.frames[still.frames[0]];
    return found == null ? sprite.frame : found;
  }

  /**
   * Los tres colores con los que se pinta (desde Psych Engine 0.7), o `null` si ya están en el dibujo.
   */
  static function colorsOf(sprite:FlxSprite, direction:Int, onlyIfPainted:Bool):Null<Array<Int>>
  {
    var shader:Dynamic = Reflect.field(sprite, 'rgbShader');
    if (shader == null) return onlyIfPainted ? null : RtxNoteReader.COLORS[direction];
    if (onlyIfPainted && Reflect.getProperty(shader, 'enabled') != true) return null;
    var red:Null<Int> = Reflect.getProperty(shader, 'r');
    var green:Null<Int> = Reflect.getProperty(shader, 'g');
    var blue:Null<Int> = Reflect.getProperty(shader, 'b');
    if (red == null || green == null || blue == null) return onlyIfPainted ? null : RtxNoteReader.COLORS[direction];
    return [red & 0xFFFFFF, green & 0xFFFFFF, blue & 0xFFFFFF];
  }

  function meetNote(sprite:FlxSprite):NoteInfo
  {
    var info:Null<NoteInfo> = infos.get(sprite);
    if (info == null)
    {
      info = new NoteInfo();
      info.sprite = sprite;
      info.sustain = Reflect.field(sprite, 'isSustainNote') == true;
      infos.set(sprite, info);
    }
    info.stamp = stamp;
    var lane:Null<Int> = Reflect.field(sprite, 'noteData');
    info.lane = lane == null || lane < 0 ? 0 : lane;
    info.player = Reflect.field(sprite, 'mustPress') == true ? 1 : 0;
    info.time = Reflect.field(sprite, 'strumTime');
    if (!info.sustain) dress(info);
    return info;
  }

  /**
   * Cómo se ve una nota. Se mira de nuevo si le cambiaron el dibujo o los colores.
   */
  function dress(info:NoteInfo):Void
  {
    var sprite:FlxSprite = info.sprite;
    var direction:Int = directionOf(sprite, info.lane);
    var colors:Null<Array<Int>> = colorsOf(sprite, direction, true);
    if (info.look != null && info.frames == sprite.frames && same(info.colors, colors)) return;
    info.frames = sprite.frames;
    info.colors = colors;
    // una nota con su propio dibujo (`texture`) tiene que reconocerse
    var texture:Null<String> = Reflect.field(sprite, 'texture');
    var special:Bool = texture != null && texture != '' && Reflect.field(sprite, 'rgbShader') != null && colors == null;
    info.look = lookFor(direction, colors, sprite.frame, Math.max(sprite.frameWidth, sprite.frameHeight), !sprite.antialiasing, false, special);
  }

  static function same(a:Null<Array<Int>>, b:Null<Array<Int>>):Bool
    return a == b || (a != null && b != null && a[0] == b[0] && a[1] == b[1] && a[2] == b[2]);

  /**
   * Una nota acertada: el receptor se prende y salen chispas.
   */
  function hit(info:NoteInfo):Void
  {
    var receptor:Null<ReceptorInfo> = receptors[info.player][info.lane];
    if (receptor == null) return;
    var power:Float = opponentSparks;
    if (info.player == 1)
    {
      power = switch (Std.string(Reflect.field(info.sprite, 'rating')))
      {
        case 'sick' | 'epic' | 'marvelous' | 'perfect' | 'swag': 1;
        case 'good': 0.65;
        case 'bad' | 'shit': 0.3;
        default: 0.8;
      };
    }
    receptor.lit = 1;
    receptor.burst = power;
  }

  //
  // Las colas de las notas largas
  //

  function trailFor(info:NoteInfo):Trail
  {
    var parent:Dynamic = Reflect.field(info.sprite, 'parent');
    if (parent == null) parent = info.sprite;
    var trail:Null<Trail> = trailOf.get(parent);
    if (trail != null) return trail;
    trail = new Trail(parent);
    trailOf.set(parent, trail);
    trails.push(trail);
    // la cola tiene los colores de su nota
    var direction:Int = directionOf(info.sprite, info.lane);
    var colors:Null<Array<Int>> = colorsOf(info.sprite, direction, true);
    var sprite:FlxSprite = info.sprite;
    var parentInfo:Null<NoteInfo> = Std.isOfType(parent, FlxSprite) ? infos.get(parent) : null;
    if (colors != null || parentInfo == null || parentInfo.look == null)
    {
      trail.look = new RtxNoteLook();
      var shown:Array<Int> = colors == null ? RtxNoteReader.COLORS[direction] : colors;
      trail.look.color = shown[0];
      trail.look.light = shown[1];
      trail.look.dark = shown[2];
    }
    else
      trail.look = parentInfo.look;
    trail.width = sprite.frameWidth * Math.abs(sprite.scale.x) * (sprite.frameWidth > 90 ? 0.6 : 1.1);
    if (!sprite.antialiasing) trail.width = Math.abs(sprite.scale.x) * 6;
    trail.alpha = 0.6;
    var normal:Null<Float> = Reflect.field(sprite, 'multAlpha');
    if (normal != null && normal > 0) trail.alpha = normal;
    return trail;
  }

  function point(index:Int):RtxNotePlace
  {
    while (points.length <= index) points.push(new RtxNotePlace());
    return points[index].reset();
  }

  /**
   * Cuántos milisegundos mide la punta de una cola: su dibujo es más corto que el de los otros pedazos.
   */
  function lastLength(pieces:Array<NoteInfo>, step:Float):Float
  {
    var last:NoteInfo = pieces[pieces.length - 1];
    var speed:Float = 0;
    if (pieces.length > 1)
    {
      var other:NoteInfo = pieces[pieces.length - 2];
      var down:Bool = last.sprite.flipY;
      var dx:Float = last.sprite.x - other.sprite.x;
      var dy:Float = last.sprite.y - other.sprite.y + (down ? last.sprite.height - other.sprite.height : 0);
      if (last.time - other.time > 1) speed = Math.sqrt(dx * dx + dy * dy) / (last.time - other.time);
    }
    if (!(speed > 0.02))
    {
      var chosen:Null<Float> = Reflect.getProperty(game, 'songSpeed');
      speed = 0.45 * (chosen == null || !(chosen > 0.05) ? 1 : chosen);
    }
    return Math.min(step, last.sprite.height / speed);
  }

  function drawTrail(field:RtxNoteField, trail:Trail, path:Null<RtxNotePath>, copy:Int, song:Float):Void
  {
    var pieces:Array<NoteInfo> = trail.pieces;
    var sorted:Bool = true;
    for (i in 1...pieces.length) if (pieces[i].time < pieces[i - 1].time) sorted = false;
    if (!sorted) pieces.sort(function(a, b) return FlxSort.byValues(FlxSort.ASCENDING, a.time, b.time));
    var step:Float = conductor('stepCrochet', 100);
    var first:NoteInfo = pieces[0];
    // lo que ya pasó de una que se está manteniendo no se ve
    var held:Bool = false;
    var from:Int = 0;
    var clip:Float = 0;
    // (las del oponente se aciertan solas, pero el juego marca un solo pedazo por cuadro: si va lento, algunos quedan sin marcar)
    var alone:Bool = first.player == 0 && Reflect.field(first.sprite, 'ignoreNote') != true;
    for (i in 0...pieces.length)
    {
      var piece:NoteInfo = pieces[i];
      if (Reflect.field(piece.sprite, 'wasGoodHit') != true && !(alone && piece.time <= song)) break;
      held = true;
      var end:Float = i + 1 < pieces.length ? pieces[i + 1].time : piece.time + (path == null ? lastLength(pieces, step) : step);
      if (end <= song)
      {
        from = i + 1;
        clip = 0;
      }
      else if (piece.time < song) clip = (song - piece.time) / Math.max(1, end - piece.time);
    }
    if (from >= pieces.length) return;
    // (la mano la suelta: el receptor deja de brillar solo)
    var receptor:Null<ReceptorInfo> = receptors[first.player][first.lane];
    if (held && receptor != null && receptor.isLit) receptor.held = true;
    var count:Int = 0;
    if (path != null)
    {
      var last:NoteInfo = pieces[pieces.length - 1];
      var start:Float = pieces[from].time;
      var end:Float = last.time + step;
      if (held && start < song) start = song;
      if (end <= start) return;
      var parts:Int = Std.int(Math.max(3, Math.min(48, Math.ceil((end - start) / 22))));
      var alpha:Float = first.sprite.alpha / trail.alpha;
      if (!RtxNoteReader.isShown(pieces[from].sprite)) return;
      path.holdStart = first.time;
      for (i in 0...parts + 1)
      {
        var time:Float = start + (end - start) * i / parts;
        var p:RtxNotePlace = point(count++);
        path.locate(p, copy, first.player, first.lane, time, time - song, RtxNotePath.HOLD);
        p.alpha *= alpha;
      }
    }
    else
    {
      for (i in from...pieces.length)
      {
        var sprite:FlxSprite = pieces[i].sprite;
        if (!RtxNoteReader.isShown(sprite)) continue;
        var last:Bool = i == pieces.length - 1;
        var down:Bool = receptor == null ? sprite.flipY : Reflect.field(receptor.sprite, 'downScroll') == true;
        // de cada pedazo, la punta que está más cerca del receptor; y del último, las dos
        for (tip in 0...(last ? 2 : 1))
        {
          var side:Float = (tip == 0) == down ? 0.5 : -0.5;
          var p:RtxNotePlace = point(count++);
          var t:Float = i == from && tip == 0 ? clip : 0;
          var along:Float = side + (down ? -t : t);
          p.x = sprite.x + sprite.width / 2;
          p.y = sprite.y + sprite.height / 2 + sprite.height * along;
          if (sprite.angle != 0)
          {
            var a:Float = sprite.angle * Math.PI / 180;
            p.x = sprite.x + sprite.width / 2 - Math.sin(a) * sprite.height * along;
            p.y = sprite.y + sprite.height / 2 + Math.cos(a) * sprite.height * along;
          }
          p.alpha = sprite.alpha / trail.alpha;
        }
      }
    }
    if (count < 2) return;
    for (i in 0...count) if (points[i].alpha > 1) points[i].alpha = 1;
    field.hold(trail.look, points, count, trail.width, held ? 1 : 0);
  }

  override public function showOriginals(on:Bool):Void
  {
    if (game == null || hidden == !on) return;
    hidden = !on;
    if (on) for (path in paths) path.showOriginals(true);
    var group:Dynamic = Reflect.field(game, 'noteGroup');
    if (group != null)
    {
      group.visible = on;
      return;
    }
    // (antes de Psych Engine 0.7.3 no están juntas)
    for (name in ['strumLineNotes', 'notes', 'grpNoteSplashes'])
    {
      group = Reflect.field(game, name);
      if (group != null) group.visible = on;
    }
  }

  override public function prepare():Void
  {
    if (game == null) return;
    var waiting:Array<FlxSprite> = Reflect.field(game, 'unspawnNotes');
    if (waiting == null) return;
    for (sprite in waiting)
    {
      if (sprite == null || Reflect.field(sprite, 'isSustainNote') == true) continue;
      var info:NoteInfo = new NoteInfo();
      info.sprite = sprite;
      var lane:Null<Int> = Reflect.field(sprite, 'noteData');
      info.lane = lane == null || lane < 0 ? 0 : lane;
      dress(info);
    }
  }

  override public function forgetLooks():Void
  {
    super.forgetLooks();
    infos.clear();
    shown.resize(0);
    before.resize(0);
    trails.resize(0);
    trailOf.clear();
    for (list in receptors) list.resize(0);
  }

  override public function dispose():Void
  {
    showOriginals(true);
    super.dispose();
  }
}

/**
 * Lo que hace falta recordar de cada nota.
 */
private class NoteInfo
{
  public var sprite:FlxSprite;
  public var lane:Int = 0;
  public var player:Int = 0;
  public var time:Float = 0;
  public var sustain:Bool = false;
  public var look:Null<RtxNoteLook> = null;
  public var frames:Dynamic = null;
  public var colors:Null<Array<Int>> = null;
  public var trail:Null<Trail> = null;
  public var stamp:Int = 0;

  public function new() {}
}

private class Trail
{
  public var parent:Dynamic;
  public var pieces:Array<NoteInfo> = [];
  public var look:RtxNoteLook;
  public var width:Float = 38;

  /**
   * La transparencia que tienen las colas en el juego cuando no les pasa nada: en 3D eso es no ser transparente.
   */
  public var alpha:Float = 1;

  public function new(parent:Dynamic)
    this.parent = parent;
}

private class ReceptorInfo
{
  public var sprite:FlxSprite;
  public var player:Int = 0;
  public var lane:Int = 0;
  public var look:Null<RtxNoteLook> = null;
  public var frames:Dynamic = null;
  public var seen:Bool = false;
  public var isPressed:Bool = false;
  public var isLit:Bool = false;

  /**
   * Si hay una nota larga que se está manteniendo.
   */
  public var held:Bool = false;

  /**
   * De 0 a 1, para que no cambie de golpe.
   */
  public var pressed:Float = 0;

  public var lit:Float = 0;

  /**
   * Cuántas chispas tiene que hacer en este cuadro.
   */
  public var burst:Float = 0;

  public function new() {}

  public function move(elapsed:Float):Void
  {
    pressed += ((isPressed || held ? 1 : 0) - pressed) * Math.min(1, elapsed * 28);
    var floor:Float = held ? 0.55 : (isLit ? 0.25 : 0);
    lit += (floor - lit) * Math.min(1, elapsed * (lit > floor ? 7 : 25));
    if (lit < 0.004) lit = 0;
    held = false;
  }
}
