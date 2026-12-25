package flux3drtx.gl;

import flux3drtx.gl.Gl;
import flux3drtx.math.RtxMat4;

/**
 * Un programa de la placa de video (un par de shaders).
 *
 * Los shaders del motor se escriben una sola vez, sin `#version`, y acá se les pone lo que le hace falta a cada placa: OpenGL 3.0 (GLSL
 * 1.30), OpenGL 3.3, o celulares y navegador (GLSL ES 3.00). Los colores que salen se escriben `salida 0 color;`.
 */
class RtxProgram
{
  /**
   * El lugar de cada dato de los vértices, el mismo en todos los shaders.
   */
  static final ATTRIBUTES:Array<String> = ['aPosition', 'aNormal', 'aUv', 'aColor', 'aJoints', 'aWeights'];

  public var name(default, null):String;

  /**
   * Si compiló. Si no, lo que se dibuje con él no se ve (y ya salió el aviso).
   */
  public var ok(default, null):Bool = false;

  var program:GlProgram;
  var places:Map<String, GlLocation> = new Map();
  var missing:Map<String, Bool> = new Map();

  public function new(name:String, vertex:String, fragment:String, ?defines:Array<String>)
  {
    this.name = name;
    var gl:GlContext = RtxGpu.gl;
    var extra:String = defines == null ? '' : [for (define in defines) '#define $define\n'].join('');
    var first:Null<GlShader> = compile(Gl.VERTEX_SHADER, header(false) + extra + vertex);
    var second:Null<GlShader> = first == null ? null : compile(Gl.FRAGMENT_SHADER, header(true) + extra + outputs(fragment));
    if (second == null) return;
    program = gl.createProgram();
    for (i in 0...ATTRIBUTES.length) gl.bindAttribLocation(program, i, ATTRIBUTES[i]);
    gl.attachShader(program, first);
    gl.attachShader(program, second);
    gl.linkProgram(program);
    ok = truth(gl.getProgramParameter(program, Gl.LINK_STATUS));
    if (!ok) RtxGpu.warn('El shader "$name" no se pudo unir: ${gl.getProgramInfoLog(program)}');
    gl.deleteShader(first);
    gl.deleteShader(second);
  }

  static inline function truth(value:Dynamic):Bool
    return value == true || value == 1;

  function compile(type:Int, source:String):Null<GlShader>
  {
    var gl:GlContext = RtxGpu.gl;
    var shader:GlShader = gl.createShader(type);
    gl.shaderSource(shader, source);
    gl.compileShader(shader);
    if (truth(gl.getShaderParameter(shader, Gl.COMPILE_STATUS))) return shader;
    var log:String = Std.string(gl.getShaderInfoLog(shader));
    // La línea del primer error, para no tener que contarlas
    var where:EReg = ~/(?:ERROR: )?\d+[:(](\d+)/;
    var line:String = '';
    if (where.match(log)) line = '\n> ' + StringTools.trim(source.split('\n')[Std.parseInt(where.matched(1)) - 1]);
    RtxGpu.warn('El shader "$name" (${type == Gl.VERTEX_SHADER ? 'vértices' : 'píxeles'}) no compila en ${RtxGpu.name}: ${log.substr(0, 400)}$line');
    gl.deleteShader(shader);
    return null;
  }

  static function header(fragment:Bool):String
  {
    if (RtxGpu.es)
    {
      return '#version 300 es\nprecision highp float;\nprecision highp int;\nprecision highp sampler2D;\nprecision highp sampler2DArray;\nprecision highp sampler2DShadow;\n';
    }
    return RtxGpu.glsl >= 330 ? '#version 330\n' : '#version 130\n#define VIEJO\n';
  }

  static final OUTPUT:EReg = ~/^salida (\d) (\w+);/gm;

  static function outputs(source:String):String
  {
    var modern:Bool = RtxGpu.es || RtxGpu.glsl >= 330;
    return OUTPUT.map(source, function(found) {
      return modern ? 'layout(location = ${found.matched(1)}) out vec4 ${found.matched(2)};' : '#define ${found.matched(2)} gl_FragData[${found.matched(1)}]';
    });
  }

  public function dispose():Void
  {
    if (program != null) RtxGpu.gl.deleteProgram(program);
    program = null;
    ok = false;
  }

  public function use():Bool
  {
    if (!ok) return false;
    RtxGpu.gl.useProgram(program);
    RtxGpu.program = name;
    return true;
  }

  function place(name:String):Null<GlLocation>
  {
    if (places.exists(name)) return places.get(name);
    if (missing.exists(name)) return null;
    var found:Null<GlLocation> = RtxGpu.gl.getUniformLocation(program, name);
    #if (js || flux3drtx_web)
    var there:Bool = found != null;
    #else
    var there:Bool = found >= 0;
    #end
    if (there) places.set(name, found);
    else
      missing.set(name, true);
    return there ? found : null;
  }

  public function int(name:String, value:Int):Void
  {
    var at = place(name);
    if (at != null) RtxGpu.gl.uniform1i(at, value);
  }

  public function float(name:String, value:Float):Void
  {
    var at = place(name);
    if (at != null) RtxGpu.gl.uniform1f(at, value);
  }

  public function vec2(name:String, x:Float, y:Float):Void
  {
    var at = place(name);
    if (at != null) RtxGpu.gl.uniform2f(at, x, y);
  }

  public function vec3(name:String, x:Float, y:Float, z:Float):Void
  {
    var at = place(name);
    if (at != null) RtxGpu.gl.uniform3f(at, x, y, z);
  }

  public function vec4(name:String, x:Float, y:Float, z:Float, w:Float):Void
  {
    var at = place(name);
    if (at != null) RtxGpu.gl.uniform4f(at, x, y, z, w);
  }

  static final MATRIX:GlFloats = new GlFloats(16);

  public function matrix(name:String, value:RtxMat4):Void
  {
    var at = place(name);
    if (at == null) return;
    for (i in 0...16) MATRIX[i] = value.m[i];
    RtxGpu.gl.uniformMatrix4fv(at, false, MATRIX);
  }

  /**
   * Una lista de `vec4` (o de matrices, con cuatro por cada una).
   */
  public function list(name:String, values:GlFloats, matrices:Bool = false):Void
  {
    var at = place(name);
    if (at == null) return;
    if (matrices) RtxGpu.gl.uniformMatrix4fv(at, false, values);
    else RtxGpu.gl.uniform4fv(at, values);
  }

  /**
   * Una textura, en la unidad que se le diga.
   */
  public function texture(name:String, unit:Int, texture:GlTexture, target:Int = Gl.TEXTURE_2D):Void
  {
    var at = place(name);
    if (at == null) return;
    RtxGpu.bind(unit, texture, target);
    RtxGpu.gl.uniform1i(at, unit);
  }
}
