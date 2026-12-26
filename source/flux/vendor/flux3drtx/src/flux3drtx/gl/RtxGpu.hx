package flux3drtx.gl;

import flux3drtx.gl.Gl;
import haxe.io.Bytes;

/**
 * La placa de video: qué puede, y cómo se le mandan texturas y datos.
 */
class RtxGpu
{
  /**
   * El contexto de OpenGL. Lo pone `start`.
   */
  public static var gl(default, null):GlContext;

  /**
   * El nombre de la placa.
   */
  public static var name(default, null):String = '';

  /**
   * La versión de GLSL: 130, 140, 330... En los celulares y el navegador es 300 y `es` es `true`.
   */
  public static var glsl(default, null):Int = 0;

  public static var es(default, null):Bool = false;

  /**
   * Si alcanza para el motor: hace falta OpenGL 3.0, OpenGL ES 3.0 o WebGL 2.
   */
  public static var ready(default, null):Bool = false;

  /**
   * Si puede con el trazado de rayos (OpenGL 3.3, OpenGL ES 3.0 o WebGL 2, y dibujar en texturas con decimales).
   */
  public static var canTrace(default, null):Bool = false;

  /**
   * El formato de las texturas con decimales donde se dibuja (o el de siempre, si la placa no puede).
   */
  public static var floatFormat(default, null):Int = Gl.RGBA16F;

  public static var maxTextureSize(default, null):Int = 2048;

  /**
   * Dónde salen los avisos.
   */
  public static dynamic function warn(message:String):Void
    trace('[Flux3DRTX] $message');

  /**
   * Si hay que dejar OpenGL como estaba después de dibujar (cuando el juego también dibuja, como con Flixel).
   */
  public static var save2D:Bool = false;

  public static function start(context:GlContext):Bool
  {
    if (gl != null) return ready;
    gl = context;
    if (gl == null) return false;
    name = Std.string(gl.getParameter(Gl.RENDERER));
    var version:String = Std.string(gl.getParameter(Gl.SHADING_LANGUAGE_VERSION));
    es = version.indexOf(' ES ') >= 0;
    var number:EReg = ~/(\d)\.(\d+)/;
    if (number.match(version)) glsl = Std.parseInt(number.matched(1)) * 100 + Std.parseInt((number.matched(2) + '0').substr(0, 2));
    if (es ? glsl < 300 : glsl < 130)
    {
      warn('Esta placa de video ($name) tiene OpenGL muy viejo: hace falta OpenGL 3.0 o más.');
      return false;
    }
    maxTextureSize = Std.int(gl.getParameter(Gl.MAX_TEXTURE_SIZE));
    if (es)
    {
      gl.getExtension('EXT_color_buffer_float');
      gl.getExtension('EXT_color_buffer_half_float');
    }
    if (save2D) save();
    ready = true;
    // ¿Se puede dibujar en una textura con decimales?
    var test:RtxTarget = new RtxTarget(4, 4, [Gl.RGBA16F]);
    var floats:Bool = test.complete;
    test.dispose();
    if (!floats) floatFormat = Gl.RGBA8;
    canTrace = floats && (es || glsl >= 330);
    clean();
    restore();
    return true;
  }

  //
  // Lo que estaba puesto antes de dibujar, para dejarlo igual
  //

  static final CAPS:Array<Int> = [Gl.BLEND, Gl.CULL_FACE, Gl.DEPTH_TEST, Gl.SCISSOR_TEST, Gl.STENCIL_TEST];
  static final NUMBERS:Array<Int> = [Gl.CULL_FACE_MODE, Gl.FRONT_FACE, Gl.DEPTH_FUNC, Gl.BLEND_SRC_RGB, Gl.BLEND_DST_RGB, Gl.BLEND_SRC_ALPHA, Gl.BLEND_DST_ALPHA];
  static inline final UNITS:Int = 16;

  static var saved:Null<Array<Dynamic>> = null;

  /**
   * Se guarda cómo tiene todo OpenFL: el juego sigue dibujando después como si nada.
   */
  public static function save():Void
  {
    if (saved != null) return;
    var list:Array<Dynamic> = [];
    for (cap in CAPS) list.push(gl.getParameter(cap));
    for (number in NUMBERS) list.push(gl.getParameter(number));
    list.push(gl.getParameter(Gl.DEPTH_WRITEMASK));
    list.push(gl.getParameter(Gl.COLOR_WRITEMASK));
    list.push(gl.getParameter(Gl.VIEWPORT));
    list.push(gl.getParameter(Gl.FRAMEBUFFER_BINDING));
    list.push(gl.getParameter(Gl.CURRENT_PROGRAM));
    list.push(gl.getParameter(Gl.ARRAY_BUFFER_BINDING));
    list.push(vertexArrayInUse());
    var active:Int = gl.getParameter(Gl.ACTIVE_TEXTURE);
    list.push(active);
    for (i in 0...UNITS)
    {
      gl.activeTexture(Gl.TEXTURE0 + i);
      list.push(gl.getParameter(Gl.TEXTURE_BINDING_2D));
    }
    saved = list;
  }

  public static function restore():Void
  {
    if (saved == null) return;
    var list:Array<Dynamic> = saved;
    saved = null;
    var at:Int = 0;
    for (cap in CAPS) toggle(cap, list[at++] == true);
    gl.cullFace(list[at++]);
    gl.frontFace(list[at++]);
    gl.depthFunc(list[at++]);
    gl.blendFuncSeparate(list[at++], list[at++], list[at++], list[at++]);
    gl.depthMask(list[at++] == true);
    var mask:Array<Dynamic> = [for (i in 0...4) item(list[at], i)];
    at++;
    gl.colorMask(mask[0] == true, mask[1] == true, mask[2] == true, mask[3] == true);
    var view:Dynamic = list[at++];
    gl.viewport(item(view, 0), item(view, 1), item(view, 2), item(view, 3));
    gl.bindFramebuffer(Gl.FRAMEBUFFER, list[at++]);
    gl.useProgram(list[at++]);
    gl.bindVertexArray(null);
    var buffer:Dynamic = list[at++];
    var vertexArray:Dynamic = list[at++];
    if (vertexArray != null) gl.bindVertexArray(vertexArray);
    gl.bindBuffer(Gl.ARRAY_BUFFER, buffer);
    var active:Int = list[at++];
    for (i in 0...UNITS)
    {
      gl.activeTexture(Gl.TEXTURE0 + i);
      gl.bindTexture(Gl.TEXTURE_2D, list[at++]);
    }
    gl.activeTexture(active);
  }

  /**
   * Hace algo que usa OpenGL afuera del momento de dibujar (crear una textura, borrar algo) sin que el juego lo note.
   */
  public static function apart(work:Void->Void):Void
  {
    if (!save2D || saved != null || gl == null)
    {
      work();
      return;
    }
    save();
    try
    {
      work();
    }
    catch (e:Dynamic)
    {
      restore();
      throw e;
    }
    restore();
  }

  static function vertexArrayInUse():Dynamic
  {
    #if (flux3drtx_web || js)
    return gl.getParameter(Gl.VERTEX_ARRAY_BINDING);
    #else
    // (Lime no lo devuelve con `getParameter`.)
    var number:Int = (cast gl : lime.graphics.OpenGLRenderContext).getInteger(Gl.VERTEX_ARRAY_BINDING);
    return number == 0 ? null : (number : GlVertexArray);
    #end
  }

  static inline function item(list:Dynamic, index:Int):Dynamic
  {
    #if (js || flux3drtx_web)
    return list[index];
    #else
    if (Std.isOfType(list, Array)) return (list : Array<Dynamic>)[index];
    var view:lime.utils.Int32Array = cast(list, lime.utils.ArrayBufferView);
    return view[index];
    #end
  }

  /**
   * Suelta todo lo que usó el motor al prepararse.
   */
  static function clean():Void
  {
    gl.bindFramebuffer(Gl.FRAMEBUFFER, null);
    gl.bindTexture(Gl.TEXTURE_2D, null);
  }

  public static inline function toggle(cap:Int, on:Bool):Void
  {
    if (on) gl.enable(cap);
    else gl.disable(cap);
  }

  //
  // Texturas y datos
  //

  /**
   * Crea una textura vacía o con datos. La forma de los datos sale del formato.
   */
  public static function texture(width:Int, height:Int, format:Int, ?data:Bytes, filter:Int = Gl.NEAREST, wrap:Int = Gl.CLAMP_TO_EDGE):GlTexture
  {
    var result:GlTexture = gl.createTexture();
    gl.bindTexture(Gl.TEXTURE_2D, result);
    upload(width, height, format, data);
    gl.texParameteri(Gl.TEXTURE_2D, Gl.TEXTURE_MIN_FILTER, filter);
    gl.texParameteri(Gl.TEXTURE_2D, Gl.TEXTURE_MAG_FILTER, filter == Gl.NEAREST ? Gl.NEAREST : Gl.LINEAR);
    gl.texParameteri(Gl.TEXTURE_2D, Gl.TEXTURE_WRAP_S, wrap);
    gl.texParameteri(Gl.TEXTURE_2D, Gl.TEXTURE_WRAP_T, wrap);
    return result;
  }

  /**
   * Le pone datos a la textura que está puesta.
   */
  public static function upload(width:Int, height:Int, format:Int, ?data:Bytes, level:Int = 0):Void
  {
    var layout:Int = Gl.RGBA;
    var type:Int = Gl.UNSIGNED_BYTE;
    switch (format)
    {
      case Gl.RGBA32F:
        type = Gl.FLOAT;
      case Gl.RGBA16F:
        type = data == null ? Gl.HALF_FLOAT : Gl.FLOAT;
      case Gl.RG16F:
        layout = Gl.RG;
        type = data == null ? Gl.HALF_FLOAT : Gl.FLOAT;
      case Gl.R8:
        layout = Gl.RED;
      case Gl.DEPTH_COMPONENT24:
        layout = Gl.DEPTH_COMPONENT;
        type = Gl.UNSIGNED_INT;
      default:
    }
    #if (js || flux3drtx_web)
    gl.pixelStorei(0x9240, 0); // (WebGL puede dar vuelta la imagen o multiplicarla por la transparencia: acá no)
    gl.pixelStorei(0x9241, 0);
    #end
    gl.pixelStorei(Gl.UNPACK_ALIGNMENT, layout == Gl.RED ? 1 : 4);
    gl.texImage2D(Gl.TEXTURE_2D, level, format, width, height, 0, layout, type, view(data, type == Gl.FLOAT));
    if (layout == Gl.RED) gl.pixelStorei(Gl.UNPACK_ALIGNMENT, 4);
  }

  /**
   * Los bytes de la forma que los quiere OpenGL.
   * @param length Cuántos se usan. Sin nada, todos.
   */
  public static function view(data:Null<Bytes>, floats:Bool = false, length:Int = -1):Null<GlView>
  {
    if (data == null) return null;
    if (length < 0) length = data.length;
    #if flux3drtx_web
    return floats ? new js.lib.Float32Array(data.getData(), 0, length >> 2) : new js.lib.Uint8Array(data.getData(), 0, length);
    #else
    return floats ? lime.utils.Float32Array.fromBytes(data, 0, length >> 2) : lime.utils.UInt8Array.fromBytes(data, 0, length);
    #end
  }

  /**
   * Lee un pedazo de una textura (RGBA, 8 bits por color). Sirve para las imágenes que el juego ya borró de la memoria porque están en la placa.
   */
  public static function read(texture:GlTexture, x:Int, y:Int, width:Int, height:Int):Null<Bytes>
  {
    var data:Bytes = Bytes.alloc(width * height * 4);
    var good:Bool = false;
    apart(function() {
      var target:GlFramebuffer = gl.createFramebuffer();
      gl.bindFramebuffer(Gl.FRAMEBUFFER, target);
      gl.framebufferTexture2D(Gl.FRAMEBUFFER, Gl.COLOR_ATTACHMENT0, Gl.TEXTURE_2D, texture, 0);
      good = gl.checkFramebufferStatus(Gl.FRAMEBUFFER) == Gl.FRAMEBUFFER_COMPLETE;
      if (good)
      {
        gl.pixelStorei(Gl.PACK_ALIGNMENT, 4);
        #if flux3drtx_web
        gl.readPixels(x, y, width, height, Gl.RGBA, Gl.UNSIGNED_BYTE, new js.lib.Uint8Array(data.getData(), 0, data.length));
        #else
        var out:lime.utils.UInt8Array = lime.utils.UInt8Array.fromBytes(data);
        gl.readPixels(x, y, width, height, Gl.RGBA, Gl.UNSIGNED_BYTE, out);
        #end
      }
      gl.bindFramebuffer(Gl.FRAMEBUFFER, null);
      gl.deleteFramebuffer(target);
    });
    return good ? data : null;
  }

  public static function buffer(target:Int, data:Bytes, usage:Int = Gl.STATIC_DRAW, length:Int = -1):GlBuffer
  {
    var result:GlBuffer = gl.createBuffer();
    gl.bindBuffer(target, result);
    gl.bufferData(target, view(data, false, length), usage);
    return result;
  }

  /**
   * Pone una textura en una de las unidades.
   */
  public static inline function bind(unit:Int, texture:GlTexture, target:Int = Gl.TEXTURE_2D):Void
  {
    gl.activeTexture(Gl.TEXTURE0 + unit);
    gl.bindTexture(target, texture);
  }

  /**
   * Con `-D flux3drtx_debug`, avisa si la placa se quejó de algo desde la última vez.
   */
  public static inline function check(where:String):Void
  {
    #if flux3drtx_debug
    var error:Int = gl.getError();
    var times:Int = 0;
    while (error != 0 && times++ < 8)
    {
      warn('OpenGL: error $error en $where');
      error = gl.getError();
    }
    #end
  }

  /**
   * El shader que está puesto.
   */
  @:allow(flux3drtx) static var program:String = '';

  static var emptyArray:Null<GlVertexArray> = null;

  /**
   * Dibuja un triángulo que tapa todo: los efectos se calculan así, píxel por píxel.
   */
  public static function fullScreen():Void
  {
    if (emptyArray == null) emptyArray = gl.createVertexArray();
    gl.bindVertexArray(emptyArray);
    gl.drawArrays(Gl.TRIANGLES, 0, 3);
    check(program);
  }
}
