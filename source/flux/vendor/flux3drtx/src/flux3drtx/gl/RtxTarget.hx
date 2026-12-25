package flux3drtx.gl;

import flux3drtx.gl.Gl;

/**
 * Un lugar donde dibujar que no es la pantalla: una o más texturas de color, y la profundidad si hace falta.
 */
class RtxTarget
{
  public var width(default, null):Int;
  public var height(default, null):Int;
  public var colors(default, null):Array<GlTexture> = [];
  public var depth(default, null):Null<GlTexture> = null;

  /**
   * Si la placa de video lo aceptó.
   */
  public var complete(default, null):Bool = false;

  var buffer:GlFramebuffer;
  var formats:Array<Int>;
  var filter:Int;
  var ownDepth:Bool;
  var borrowed:Bool = false;

  /**
   * @param formats El formato de cada textura de color.
   * @param depth `true` para tener su propia profundidad.
   */
  public function new(width:Int, height:Int, formats:Array<Int>, depth:Bool = false, filter:Int = Gl.LINEAR)
  {
    this.formats = formats;
    this.filter = filter;
    ownDepth = depth;
    build(width, height);
  }

  /**
   * Para dibujar en una textura que es de otro (una de Flixel, o la de otro `RtxTarget` pero con profundidad).
   */
  public static function around(texture:GlTexture, width:Int, height:Int, ?depth:GlTexture):RtxTarget
  {
    var target:RtxTarget = Type.createEmptyInstance(RtxTarget);
    var gl:GlContext = RtxGpu.gl;
    target.formats = [Gl.RGBA8];
    target.filter = Gl.LINEAR;
    target.ownDepth = false;
    target.borrowed = true;
    target.width = width;
    target.height = height;
    target.colors = [texture];
    target.buffer = gl.createFramebuffer();
    gl.bindFramebuffer(Gl.FRAMEBUFFER, target.buffer);
    gl.framebufferTexture2D(Gl.FRAMEBUFFER, Gl.COLOR_ATTACHMENT0, Gl.TEXTURE_2D, texture, 0);
    if (depth != null) gl.framebufferTexture2D(Gl.FRAMEBUFFER, Gl.DEPTH_ATTACHMENT, Gl.TEXTURE_2D, depth, 0);
    target.depth = depth;
    target.complete = gl.checkFramebufferStatus(Gl.FRAMEBUFFER) == Gl.FRAMEBUFFER_COMPLETE;
    return target;
  }

  function build(width:Int, height:Int):Void
  {
    this.width = width < 1 ? 1 : width;
    this.height = height < 1 ? 1 : height;
    var gl:GlContext = RtxGpu.gl;
    buffer = gl.createFramebuffer();
    colors = [for (format in formats) RtxGpu.texture(this.width, this.height, format, null, filter)];
    if (ownDepth) depth = RtxGpu.texture(this.width, this.height, Gl.DEPTH_COMPONENT24, null, Gl.NEAREST);
    gl.bindFramebuffer(Gl.FRAMEBUFFER, buffer);
    for (i in 0...colors.length) gl.framebufferTexture2D(Gl.FRAMEBUFFER, Gl.COLOR_ATTACHMENT0 + i, Gl.TEXTURE_2D, colors[i], 0);
    if (depth != null) gl.framebufferTexture2D(Gl.FRAMEBUFFER, Gl.DEPTH_ATTACHMENT, Gl.TEXTURE_2D, depth, 0);
    if (colors.length != 1) gl.drawBuffers([for (i in 0...colors.length) Gl.COLOR_ATTACHMENT0 + i]);
    #if !(js || flux3drtx_web)
    if (colors.length == 0) (cast gl : lime.graphics.OpenGLRenderContext).readBuffer(0);
    #end
    complete = gl.checkFramebufferStatus(Gl.FRAMEBUFFER) == Gl.FRAMEBUFFER_COMPLETE;
  }

  public function resize(width:Int, height:Int):Void
  {
    if (this.width == width && this.height == height) return;
    dispose();
    build(width, height);
  }

  /**
   * Lo que se dibuje de acá en adelante va a este lugar.
   */
  public function use():Void
  {
    RtxGpu.gl.bindFramebuffer(Gl.FRAMEBUFFER, buffer);
    RtxGpu.gl.viewport(0, 0, width, height);
  }

  public function clear(red:Float = 0, green:Float = 0, blue:Float = 0, alpha:Float = 0):Void
  {
    var gl:GlContext = RtxGpu.gl;
    var bits:Int = colors.length > 0 ? Gl.COLOR_BUFFER_BIT : 0;
    gl.clearColor(red, green, blue, alpha);
    if (depth != null)
    {
      gl.depthMask(true);
      gl.clearDepth(1);
      bits |= Gl.DEPTH_BUFFER_BIT;
    }
    gl.clear(bits);
  }

  public function dispose():Void
  {
    var gl:GlContext = RtxGpu.gl;
    if (!borrowed) for (color in colors) gl.deleteTexture(color);
    if (ownDepth && depth != null) gl.deleteTexture(depth);
    gl.deleteFramebuffer(buffer);
    colors = [];
    if (ownDepth) depth = null;
  }
}
