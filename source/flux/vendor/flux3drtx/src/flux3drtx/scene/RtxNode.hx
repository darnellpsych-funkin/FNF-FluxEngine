package flux3drtx.scene;

import flux3drtx.math.RtxMat4;

/**
 * Algo que está en la escena: tiene un lugar, un giro y un tamaño, y puede tener otras cosas adentro, que se mueven con él.
 *
 * `y` es para arriba, y la cámara mira para el lado de las `z` negativas. Los ángulos van en grados.
 */
class RtxNode
{
  public var name:String = '';
  public var x:Float = 0;
  public var y:Float = 0;
  public var z:Float = 0;

  /**
   * Para arriba o para abajo.
   */
  public var angleX:Float = 0;

  /**
   * Para los costados, como un trompo.
   */
  public var angleY:Float = 0;

  /**
   * Inclinado.
   */
  public var angleZ:Float = 0;

  public var scaleX:Float = 1;
  public var scaleY:Float = 1;
  public var scaleZ:Float = 1;

  public var visible:Bool = true;
  public var parent(default, null):Null<RtxNode> = null;
  public var children(default, null):Array<RtxNode> = [];

  /**
   * Dónde quedó en la escena, contando los que lo contienen.
   */
  public var world(default, null):RtxMat4 = new RtxMat4();

  // El giro con el que venía del archivo (o el de una animación), aparte del que se le da con los ángulos
  @:allow(flux3drtx) var turnX:Float = 0;
  @:allow(flux3drtx) var turnY:Float = 0;
  @:allow(flux3drtx) var turnZ:Float = 0;
  @:allow(flux3drtx) var turnW:Float = 1;

  static final LOCAL:RtxMat4 = new RtxMat4();

  public function new(?name:String)
  {
    if (name != null) this.name = name;
  }

  public function add<T:RtxNode>(child:T):T
  {
    if (child.parent != null) child.parent.remove(child);
    children.push(child);
    child.parent = this;
    return child;
  }

  public function remove(child:RtxNode):Bool
  {
    if (!children.remove(child)) return false;
    child.parent = null;
    return true;
  }

  public function setPosition(x:Float, y:Float, z:Float):Void
  {
    this.x = x;
    this.y = y;
    this.z = z;
  }

  public function setAngle(x:Float, y:Float, z:Float):Void
  {
    angleX = x;
    angleY = y;
    angleZ = z;
  }

  public function setScale(x:Float, ?y:Float, ?z:Float):Void
  {
    scaleX = x;
    scaleY = y == null ? x : y;
    scaleZ = z == null ? x : z;
  }

  /**
   * El primero que se llame así, acá adentro.
   */
  public function find(name:String):Null<RtxNode>
  {
    for (child in children)
    {
      if (child.name == name) return child;
      var inside:Null<RtxNode> = child.find(name);
      if (inside != null) return inside;
    }
    return null;
  }

  /**
   * Hace algo con cada cosa de acá adentro (y con esta).
   */
  public function each(func:RtxNode->Void):Void
  {
    func(this);
    for (child in children) child.each(func);
  }

  /**
   * Calcula dónde quedó cada cosa (`world`). Se hace solo antes de dibujar.
   */
  public function place(?from:RtxMat4):Void
  {
    // los ángulos a un giro: primero Z, después X y al final Y
    var a:Float = angleX * Math.PI / 360;
    var b:Float = angleY * Math.PI / 360;
    var c:Float = angleZ * Math.PI / 360;
    var sx:Float = Math.sin(a);
    var cx:Float = Math.cos(a);
    var sy:Float = Math.sin(b);
    var cy:Float = Math.cos(b);
    var sz:Float = Math.sin(c);
    var cz:Float = Math.cos(c);
    var qx:Float = sx * cy * cz + cx * sy * sz;
    var qy:Float = cx * sy * cz - sx * cy * sz;
    var qz:Float = cx * cy * sz - sx * sy * cz;
    var qw:Float = cx * cy * cz + sx * sy * sz;
    // y después del que ya tenía
    var x2:Float = qw * turnX + qx * turnW + qy * turnZ - qz * turnY;
    var y2:Float = qw * turnY - qx * turnZ + qy * turnW + qz * turnX;
    var z2:Float = qw * turnZ + qx * turnY - qy * turnX + qz * turnW;
    var w2:Float = qw * turnW - qx * turnX - qy * turnY - qz * turnZ;
    LOCAL.compose(x, y, z, x2, y2, z2, w2, scaleX, scaleY, scaleZ);
    if (from == null) world.copyFrom(LOCAL);
    else
      world.multiply(from, LOCAL);
    for (child in children) child.place(world);
  }
}
