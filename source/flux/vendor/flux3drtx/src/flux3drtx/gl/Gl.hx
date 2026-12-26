package flux3drtx.gl;

// El motor le habla a OpenGL 3 (o a OpenGL ES 3 y WebGL 2, que son lo mismo con otro nombre) por medio de Lime. Con `flux3drtx_web` usa
// WebGL 2 directo, sin Lime: así se prueba solo, en una página.
#if flux3drtx_web
typedef GlContext = js.html.webgl.WebGL2RenderingContext;
typedef GlTexture = js.html.webgl.Texture;
typedef GlBuffer = js.html.webgl.Buffer;
typedef GlFramebuffer = js.html.webgl.Framebuffer;
typedef GlProgram = js.html.webgl.Program;
typedef GlShader = js.html.webgl.Shader;
typedef GlLocation = js.html.webgl.UniformLocation;
typedef GlVertexArray = js.html.webgl.VertexArrayObject;
typedef GlFloats = js.lib.Float32Array;
typedef GlView = js.lib.ArrayBufferView;
#else
typedef GlContext = lime.graphics.WebGL2RenderContext;
typedef GlTexture = lime.graphics.opengl.GLTexture;
typedef GlBuffer = lime.graphics.opengl.GLBuffer;
typedef GlFramebuffer = lime.graphics.opengl.GLFramebuffer;
typedef GlProgram = lime.graphics.opengl.GLProgram;
typedef GlShader = lime.graphics.opengl.GLShader;
typedef GlLocation = lime.graphics.opengl.GLUniformLocation;
typedef GlVertexArray = lime.graphics.opengl.GLVertexArrayObject;
typedef GlFloats = lime.utils.Float32Array;
typedef GlView = lime.utils.ArrayBufferView;
#end

/**
 * Los números de OpenGL que usa el motor.
 */
class Gl
{
  public static inline final TRIANGLES:Int = 4;
  public static inline final DEPTH_BUFFER_BIT:Int = 0x100;
  public static inline final COLOR_BUFFER_BIT:Int = 0x4000;
  public static inline final LESS:Int = 0x201;
  public static inline final LEQUAL:Int = 0x203;
  public static inline final ALWAYS:Int = 0x207;
  public static inline final ZERO:Int = 0;
  public static inline final ONE:Int = 1;
  public static inline final SRC_ALPHA:Int = 0x302;
  public static inline final ONE_MINUS_SRC_ALPHA:Int = 0x303;
  public static inline final FRONT:Int = 0x404;
  public static inline final BACK:Int = 0x405;
  public static inline final CULL_FACE:Int = 0xB44;
  public static inline final CULL_FACE_MODE:Int = 0xB45;
  public static inline final FRONT_FACE:Int = 0xB46;
  public static inline final CW:Int = 0x900;
  public static inline final CCW:Int = 0x901;
  public static inline final DEPTH_TEST:Int = 0xB71;
  public static inline final DEPTH_WRITEMASK:Int = 0xB72;
  public static inline final DEPTH_FUNC:Int = 0xB74;
  public static inline final STENCIL_TEST:Int = 0xB90;
  public static inline final VIEWPORT:Int = 0xBA2;
  public static inline final BLEND:Int = 0xBE2;
  public static inline final SCISSOR_TEST:Int = 0xC11;
  public static inline final COLOR_WRITEMASK:Int = 0xC23;
  public static inline final POLYGON_OFFSET_FILL:Int = 0x8037;
  public static inline final UNPACK_ALIGNMENT:Int = 0xCF5;
  public static inline final PACK_ALIGNMENT:Int = 0xD05;
  public static inline final MAX_TEXTURE_SIZE:Int = 0xD33;
  public static inline final TEXTURE_2D:Int = 0xDE1;
  public static inline final TEXTURE_2D_ARRAY:Int = 0x8C1A;
  public static inline final BYTE:Int = 0x1400;
  public static inline final UNSIGNED_BYTE:Int = 0x1401;
  public static inline final UNSIGNED_SHORT:Int = 0x1403;
  public static inline final UNSIGNED_INT:Int = 0x1405;
  public static inline final FLOAT:Int = 0x1406;
  public static inline final HALF_FLOAT:Int = 0x140B;
  public static inline final DEPTH_COMPONENT:Int = 0x1902;
  public static inline final RED:Int = 0x1903;
  public static inline final RG:Int = 0x8227;
  public static inline final RGB:Int = 0x1907;
  public static inline final RGBA:Int = 0x1908;
  public static inline final RENDERER:Int = 0x1F01;
  public static inline final VERSION:Int = 0x1F02;
  public static inline final SHADING_LANGUAGE_VERSION:Int = 0x8B8C;
  public static inline final NEAREST:Int = 0x2600;
  public static inline final LINEAR:Int = 0x2601;
  public static inline final LINEAR_MIPMAP_LINEAR:Int = 0x2703;
  public static inline final TEXTURE_MAG_FILTER:Int = 0x2800;
  public static inline final TEXTURE_MIN_FILTER:Int = 0x2801;
  public static inline final TEXTURE_WRAP_S:Int = 0x2802;
  public static inline final TEXTURE_WRAP_T:Int = 0x2803;
  public static inline final REPEAT:Int = 0x2901;
  public static inline final CLAMP_TO_EDGE:Int = 0x812F;
  public static inline final MIRRORED_REPEAT:Int = 0x8370;
  public static inline final TEXTURE_BINDING_2D:Int = 0x8069;
  public static inline final TEXTURE_COMPARE_MODE:Int = 0x884C;
  public static inline final TEXTURE_COMPARE_FUNC:Int = 0x884D;
  public static inline final COMPARE_REF_TO_TEXTURE:Int = 0x884E;
  public static inline final TEXTURE0:Int = 0x84C0;
  public static inline final ACTIVE_TEXTURE:Int = 0x84E0;
  public static inline final RGBA8:Int = 0x8058;
  public static inline final RGBA32F:Int = 0x8814;
  public static inline final RGBA16F:Int = 0x881A;
  public static inline final RG16F:Int = 0x822F;
  public static inline final R8:Int = 0x8229;
  public static inline final DEPTH_COMPONENT24:Int = 0x81A6;
  public static inline final BLEND_DST_RGB:Int = 0x80C8;
  public static inline final BLEND_SRC_RGB:Int = 0x80C9;
  public static inline final BLEND_DST_ALPHA:Int = 0x80CA;
  public static inline final BLEND_SRC_ALPHA:Int = 0x80CB;
  public static inline final ARRAY_BUFFER:Int = 0x8892;
  public static inline final ELEMENT_ARRAY_BUFFER:Int = 0x8893;
  public static inline final ARRAY_BUFFER_BINDING:Int = 0x8894;
  public static inline final VERTEX_ARRAY_BINDING:Int = 0x85B5;
  public static inline final STATIC_DRAW:Int = 0x88E4;
  public static inline final DYNAMIC_DRAW:Int = 0x88E8;
  public static inline final FRAGMENT_SHADER:Int = 0x8B30;
  public static inline final VERTEX_SHADER:Int = 0x8B31;
  public static inline final COMPILE_STATUS:Int = 0x8B81;
  public static inline final LINK_STATUS:Int = 0x8B82;
  public static inline final CURRENT_PROGRAM:Int = 0x8B8D;
  public static inline final FRAMEBUFFER:Int = 0x8D40;
  public static inline final FRAMEBUFFER_BINDING:Int = 0x8CA6;
  public static inline final FRAMEBUFFER_COMPLETE:Int = 0x8CD5;
  public static inline final COLOR_ATTACHMENT0:Int = 0x8CE0;
  public static inline final DEPTH_ATTACHMENT:Int = 0x8D00;
}
