package flux3drtx.scene;

import flux3drtx.math.RtxMat4;

/**
 * Los ojos de la escena.
 */
class RtxCamera extends RtxNode
{
  /**
   * Cuánto abarca de alto, en grados.
   */
  public var fov:Float = 60;

  /**
   * Lo que está más cerca o más lejos que esto no se ve.
   */
  public var near:Float = 0.1;

  public var far:Float = 200;

  /**
   * Cuánto se corre el centro de la imagen, en pantallas.
   */
  public var shiftX:Float = 0;

  public var shiftY:Float = 0;

  public var view(default, null):RtxMat4 = new RtxMat4();
  public var projection(default, null):RtxMat4 = new RtxMat4();
  public var viewProjection(default, null):RtxMat4 = new RtxMat4();

  /**
   * Para pasar de un punto de la imagen al lugar de la escena.
   */
  public var inverse(default, null):RtxMat4 = new RtxMat4();

  /**
   * Hace que mire a un punto.
   */
  public function lookAt(x:Float, y:Float, z:Float):Void
  {
    var dx:Float = x - this.x;
    var dy:Float = y - this.y;
    var dz:Float = z - this.z;
    angleX = Math.atan2(dy, Math.sqrt(dx * dx + dz * dz)) * 180 / Math.PI;
    angleY = Math.atan2(-dx, -dz) * 180 / Math.PI;
  }

  @:allow(flux3drtx)
  function prepare(aspect:Float):Void
  {
    place(parent == null ? null : parent.world);
    view.invert(world);
    projection.perspective(fov, aspect, near, far, shiftX, shiftY);
    viewProjection.multiply(projection, view);
    inverse.invert(viewProjection);
  }
}
