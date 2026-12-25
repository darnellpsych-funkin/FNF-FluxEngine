package flux3drtx.scene;

import flux3drtx.model.RtxDeform;
import flux3drtx.model.RtxMaterial;
import flux3drtx.model.RtxMesh;

/**
 * Un objeto que se ve: una forma y de qué está hecha.
 */
class RtxModel extends RtxNode
{
  public var mesh:Null<RtxMesh>;
  public var material:RtxMaterial;

  /**
   * Los huesos y las formas que lo mueven, si tiene.
   */
  public var deform:Null<RtxDeform> = null;

  /**
   * Si hace sombra.
   */
  public var shadow:Bool = true;

  /**
   * Si se ve directo, o solamente en los reflejos y por su sombra. (Para algo que el juego ya dibuja adelante de la escena.)
   */
  public var onlyReflected:Bool = false;

  /**
   * El orden de las cosas transparentes que están juntas: las de número más alto van arriba.
   */
  public var layer:Int = 0;

  /**
   * Un dibujo plano, de cuatro vértices: los bordes quedan suaves, y los rayos lo ven con su transparencia. Los rayos ven hasta cuatro.
   */
  public var isSprite:Bool = false;

  // Si lo ve la cámara y a qué distancia está (al cuadrado)
  @:allow(flux3drtx) var seen:Bool = true;
  @:allow(flux3drtx) var away:Float = 0;

  public function new(?mesh:RtxMesh, ?material:RtxMaterial, ?name:String)
  {
    super(name);
    this.mesh = mesh;
    this.material = material == null ? new RtxMaterial() : material;
  }
}
