package flux3drtx.notes;

import flux3drtx.math.RtxMat4;
import flux3drtx.model.RtxMaterial;
import flux3drtx.model.RtxMesh;
import flux3drtx.model.RtxMeshBuilder;
import flux3drtx.model.RtxTexture;
import flux3drtx.scene.RtxActor;
import flux3drtx.texture.RtxImage;

/**
 * Cómo es una clase de notas: su forma, sus colores, o el dibujo del que salió. Muchas notas comparten la misma.
 */
class RtxNoteLook
{
  /**
   * El objeto de la nota, y el de donde cae.
   */
  public var note:Null<RtxMesh> = null;

  public var receptor:Null<RtxMesh> = null;

  /**
   * El fondo del receptor, que se prende.
   */
  public var button:Null<RtxMesh> = null;

  /**
   * La imagen de cada uno, si salieron de un dibujo o de un modelo.
   */
  public var noteTexture:Null<RtxTexture> = null;

  public var receptorTexture:Null<RtxTexture> = null;

  /**
   * Cuánto se giran para apuntar para su lado, en grados (para el lado de las agujas del reloj).
   */
  public var turn:Float = 0;

  /**
   * Cuántos píxeles mide de alto.
   */
  public var size:Float = 112;

  /**
   * El color de la luz que da al tocarla, y el de su cola.
   */
  public var color:Int = 0xFFFFFF;

  public var light:Int = 0xFFFFFF;
  public var dark:Int = 0x101010;

  /**
   * El color del marco cuando nadie lo toca. (Los que tienen imagen, blanco.)
   */
  public var metal:Int = 0x9FB4BE;

  /**
   * Cuánto brilla: 0 es un espejo y 1, tiza.
   */
  public var roughness:Float = 0.28;

  /**
   * Cuánta luz propia tiene, para que se vea bien aunque la escena esté oscura.
   */
  public var shine:Float = 0.12;

  // Si los objetos y las imágenes se hicieron para esta
  var own:Bool = false;

  public function new() {}

  /**
   * Una forma hecha acá: `arrow`, `circle`, `square`, `diamond` o `star`.
   * @param turn Para dónde apunta, en grados: 0 es arriba, 90 la derecha, 180 abajo y -90 la izquierda.
   */
  public static function shaped(shape:String, turn:Float, color:Int, light:Int = 0xFFFFFF, dark:Int = 0x202020):RtxNoteLook
  {
    var look:RtxNoteLook = new RtxNoteLook();
    look.note = RtxNoteShapes.note(shape, color, light, dark);
    look.receptor = RtxNoteShapes.frame(shape);
    look.button = RtxNoteShapes.button(shape);
    look.turn = turn;
    look.color = color;
    look.light = light;
    look.dark = dark;
    return look;
  }

  /**
   * Las notas dibujadas de un juego, recortadas en 3D. Ya apuntan para su lado.
   * @param size Cuántos píxeles mide en la pantalla el alto de la imagen.
   * @param pixels Si son dibujos de pixeles.
   * @param colors El de la nota, el claro y el oscuro. Sin nada, el que más se nota en el dibujo.
   */
  public static function drawn(note:Null<RtxImage>, receptor:Null<RtxImage>, size:Float, pixels:Bool = false, ?colors:Array<Int>):RtxNoteLook
  {
    var look:RtxNoteLook = new RtxNoteLook();
    look.size = size;
    look.metal = 0xFFFFFF;
    if (colors == null) colors = [note == null ? 0xFFFFFF : RtxCutout.mainColor(note)];
    look.color = colors[0] & 0xFFFFFF;
    look.light = colors.length > 1 ? colors[1] : 0xFFFFFF;
    look.dark = colors.length > 2 ? colors[2] : RtxNoteShapes.mix(look.color, 0x000000, 0.7);
    look.roughness = 0.4;
    look.shine = 0;
    look.own = true;
    if (note != null)
    {
      look.note = RtxCutout.make(note, 0.24, pixels);
      look.noteTexture = RtxTexture.from(RtxCutout.bleed(note), false, !pixels);
    }
    if (receptor != null)
    {
      look.receptor = RtxCutout.make(receptor, 0.16, pixels);
      look.receptorTexture = RtxTexture.from(RtxCutout.bleed(receptor), false, !pixels);
    }
    return look;
  }

  /**
   * Un modelo de un archivo como nota. Se acomoda solo: queda de 1 de alto y centrado, mirando para adelante.
   * @param tint Si el modelo se pinta con el color de la nota.
   */
  public static function modeled(note:Null<RtxActor>, receptor:Null<RtxActor>, turn:Float, color:Int, light:Int = 0xFFFFFF, dark:Int = 0x202020,
      tint:Bool = true):RtxNoteLook
  {
    var look:RtxNoteLook = new RtxNoteLook();
    look.turn = turn;
    look.color = color;
    look.light = light;
    look.dark = dark;
    if (note != null)
    {
      look.note = whole(note, tint ? color : 0xFFFFFF);
      look.noteTexture = pictureOf(note);
    }
    if (receptor != null)
    {
      look.receptor = whole(receptor, 0xFFFFFF);
      look.receptorTexture = pictureOf(receptor);
    }
    return look;
  }

  /**
   * Todas las partes de un modelo en un solo objeto.
   */
  static function whole(actor:RtxActor, color:Int):RtxMesh
  {
    actor.place();
    var low:Array<Float> = [1e30, 1e30, 1e30];
    var high:Array<Float> = [-1e30, -1e30, -1e30];
    for (part in actor.models())
    {
      var mesh:RtxMesh = part.mesh;
      for (i in 0...8)
      {
        var x:Float = i & 1 == 0 ? mesh.minX : mesh.maxX;
        var y:Float = i & 2 == 0 ? mesh.minY : mesh.maxY;
        var z:Float = i & 4 == 0 ? mesh.minZ : mesh.maxZ;
        var p:Array<Float> = [part.world.pointX(x, y, z), part.world.pointY(x, y, z), part.world.pointZ(x, y, z)];
        for (c in 0...3)
        {
          low[c] = Math.min(low[c], p[c]);
          high[c] = Math.max(high[c], p[c]);
        }
      }
    }
    var size:Float = 1 / Math.max(high[1] - low[1], 0.0001);
    var fit:RtxMat4 = new RtxMat4();
    for (c in 0...3)
    {
      fit.m[c * 5] = size;
      fit.m[12 + c] = -(low[c] + high[c]) / 2 * size;
    }
    var builder:RtxMeshBuilder = new RtxMeshBuilder(1024, 4096);
    var matrix:RtxMat4 = new RtxMat4();
    for (part in actor.models())
    {
      var material:RtxMaterial = part.material;
      var paint:Int = 0;
      for (c in 0...3)
      {
        var own:Float = c == 0 ? material.red : (c == 1 ? material.green : material.blue);
        paint |= Std.int(Math.max(0, Math.min(1, own)) * ((color >> (16 - c * 8)) & 255)) << (16 - c * 8);
      }
      builder.append(part.mesh, matrix.multiply(fit, part.world), paint | (0xFF << 24));
    }
    return builder.build();
  }

  static function pictureOf(actor:RtxActor):Null<RtxTexture>
  {
    for (part in actor.models()) if (part.material.texture != null) return part.material.texture;
    return null;
  }

  /**
   * Borra lo que es solo de esta. (Las formas y los modelos los comparten varias.)
   */
  public function dispose():Void
  {
    if (!own) return;
    for (mesh in [note, receptor]) if (mesh != null) mesh.dispose();
    for (texture in [noteTexture, receptorTexture]) if (texture != null) texture.dispose();
    note = receptor = null;
    noteTexture = receptorTexture = null;
  }

  /**
   * Para dónde apunta la flecha de cada carril con cuatro teclas.
   */
  public static final TURNS:Array<Float> = [-90, 180, 0, 90];
}
