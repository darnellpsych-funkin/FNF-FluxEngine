package flux3drtx.math;

import haxe.ds.Vector;

/**
 * Una matriz de 4x4: mueve, gira y agranda los objetos, y hace la perspectiva de la cámara. Está por columnas, como en OpenGL.
 */
class RtxMat4
{
  public var m(default, null):Vector<Float> = new Vector<Float>(16);

  public function new()
    identity();

  public function identity():RtxMat4
  {
    for (i in 0...16) m[i] = i % 5 == 0 ? 1 : 0;
    return this;
  }

  public function copyFrom(other:RtxMat4):RtxMat4
  {
    for (i in 0...16) m[i] = other.m[i];
    return this;
  }

  /**
   * `a * b`: primero se aplica `b` y después `a`.
   */
  public function multiply(a:RtxMat4, b:RtxMat4):RtxMat4
  {
    var x:Vector<Float> = a.m;
    var y:Vector<Float> = b.m;
    var out:Vector<Float> = a == this || b == this ? new Vector<Float>(16) : m;
    for (c in 0...4)
    {
      var y0:Float = y[c * 4];
      var y1:Float = y[c * 4 + 1];
      var y2:Float = y[c * 4 + 2];
      var y3:Float = y[c * 4 + 3];
      for (r in 0...4) out[c * 4 + r] = x[r] * y0 + x[4 + r] * y1 + x[8 + r] * y2 + x[12 + r] * y3;
    }
    m = out;
    return this;
  }

  /**
   * Lugar, giro (un cuaternión) y tamaño.
   */
  public function compose(x:Float, y:Float, z:Float, qx:Float, qy:Float, qz:Float, qw:Float, sx:Float, sy:Float, sz:Float):RtxMat4
  {
    m[0] = (1 - 2 * (qy * qy + qz * qz)) * sx;
    m[1] = 2 * (qx * qy + qz * qw) * sx;
    m[2] = 2 * (qx * qz - qy * qw) * sx;
    m[3] = 0;
    m[4] = 2 * (qx * qy - qz * qw) * sy;
    m[5] = (1 - 2 * (qx * qx + qz * qz)) * sy;
    m[6] = 2 * (qy * qz + qx * qw) * sy;
    m[7] = 0;
    m[8] = 2 * (qx * qz + qy * qw) * sz;
    m[9] = 2 * (qy * qz - qx * qw) * sz;
    m[10] = (1 - 2 * (qx * qx + qy * qy)) * sz;
    m[11] = 0;
    m[12] = x;
    m[13] = y;
    m[14] = z;
    m[15] = 1;
    return this;
  }

  /**
   * La perspectiva de una cámara.
   * @param fov El ángulo que abarca de alto, en grados.
   * @param shiftX Cuánto se corre el centro de la imagen, en pantallas (sirve para copiar cómo se mueve una cámara 2D).
   */
  public function perspective(fov:Float, aspect:Float, near:Float, far:Float, shiftX:Float = 0, shiftY:Float = 0):RtxMat4
  {
    var f:Float = 1 / Math.tan(fov * Math.PI / 360);
    for (i in 0...16) m[i] = 0;
    m[0] = f / aspect;
    m[5] = f;
    m[8] = -shiftX * 2;
    m[9] = -shiftY * 2;
    m[10] = (far + near) / (near - far);
    m[11] = -1;
    m[14] = 2 * far * near / (near - far);
    return this;
  }

  /**
   * Una cámara sin perspectiva: la que ve lo que ilumina el sol.
   */
  public function orthographic(width:Float, height:Float, near:Float, far:Float):RtxMat4
  {
    for (i in 0...16) m[i] = 0;
    m[0] = 2 / width;
    m[5] = 2 / height;
    m[10] = 2 / (near - far);
    m[14] = (far + near) / (near - far);
    m[15] = 1;
    return this;
  }

  /**
   * La que deshace lo que hace `other`.
   */
  public function invert(other:RtxMat4):RtxMat4
  {
    var a:Vector<Float> = other.m;
    var b00:Float = a[0] * a[5] - a[1] * a[4];
    var b01:Float = a[0] * a[6] - a[2] * a[4];
    var b02:Float = a[0] * a[7] - a[3] * a[4];
    var b03:Float = a[1] * a[6] - a[2] * a[5];
    var b04:Float = a[1] * a[7] - a[3] * a[5];
    var b05:Float = a[2] * a[7] - a[3] * a[6];
    var b06:Float = a[8] * a[13] - a[9] * a[12];
    var b07:Float = a[8] * a[14] - a[10] * a[12];
    var b08:Float = a[8] * a[15] - a[11] * a[12];
    var b09:Float = a[9] * a[14] - a[10] * a[13];
    var b10:Float = a[9] * a[15] - a[11] * a[13];
    var b11:Float = a[10] * a[15] - a[11] * a[14];
    var d:Float = b00 * b11 - b01 * b10 + b02 * b09 + b03 * b08 - b04 * b07 + b05 * b06;
    d = d == 0 ? 0 : 1 / d;
    var out:Vector<Float> = other == this ? new Vector<Float>(16) : m;
    out[0] = (a[5] * b11 - a[6] * b10 + a[7] * b09) * d;
    out[1] = (a[2] * b10 - a[1] * b11 - a[3] * b09) * d;
    out[2] = (a[13] * b05 - a[14] * b04 + a[15] * b03) * d;
    out[3] = (a[10] * b04 - a[9] * b05 - a[11] * b03) * d;
    out[4] = (a[6] * b08 - a[4] * b11 - a[7] * b07) * d;
    out[5] = (a[0] * b11 - a[2] * b08 + a[3] * b07) * d;
    out[6] = (a[14] * b02 - a[12] * b05 - a[15] * b01) * d;
    out[7] = (a[8] * b05 - a[10] * b02 + a[11] * b01) * d;
    out[8] = (a[4] * b10 - a[5] * b08 + a[7] * b06) * d;
    out[9] = (a[1] * b08 - a[0] * b10 - a[3] * b06) * d;
    out[10] = (a[12] * b04 - a[13] * b02 + a[15] * b00) * d;
    out[11] = (a[9] * b02 - a[8] * b04 - a[11] * b00) * d;
    out[12] = (a[5] * b07 - a[4] * b09 - a[6] * b06) * d;
    out[13] = (a[0] * b09 - a[1] * b07 + a[2] * b06) * d;
    out[14] = (a[13] * b01 - a[12] * b03 - a[14] * b00) * d;
    out[15] = (a[8] * b03 - a[9] * b01 + a[10] * b00) * d;
    m = out;
    return this;
  }

  /**
   * La que gira las normales de un objeto (aunque esté estirado).
   */
  public function normalOf(model:RtxMat4):RtxMat4
  {
    var a:Vector<Float> = model.m;
    // los productos cruzados de sus ejes; el largo no importa, porque el shader las normaliza
    var sign:Float = model.determinant() < 0 ? -1 : 1;
    for (i in 0...16) m[i] = 0;
    for (c in 0...3)
    {
      var u:Int = ((c + 1) % 3) * 4;
      var v:Int = ((c + 2) % 3) * 4;
      m[c * 4] = (a[u + 1] * a[v + 2] - a[u + 2] * a[v + 1]) * sign;
      m[c * 4 + 1] = (a[u + 2] * a[v] - a[u] * a[v + 2]) * sign;
      m[c * 4 + 2] = (a[u] * a[v + 1] - a[u + 1] * a[v]) * sign;
    }
    m[15] = 1;
    return this;
  }

  /**
   * Menor que cero si da vuelta los objetos, como un espejo.
   */
  public function determinant():Float
    return m[0] * (m[5] * m[10] - m[6] * m[9]) - m[4] * (m[1] * m[10] - m[2] * m[9]) + m[8] * (m[1] * m[6] - m[2] * m[5]);

  public inline function pointX(x:Float, y:Float, z:Float):Float
    return m[0] * x + m[4] * y + m[8] * z + m[12];

  public inline function pointY(x:Float, y:Float, z:Float):Float
    return m[1] * x + m[5] * y + m[9] * z + m[13];

  public inline function pointZ(x:Float, y:Float, z:Float):Float
    return m[2] * x + m[6] * y + m[10] * z + m[14];
}
