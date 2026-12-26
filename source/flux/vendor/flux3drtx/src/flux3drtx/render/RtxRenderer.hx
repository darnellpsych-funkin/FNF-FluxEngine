package flux3drtx.render;

import flux3drtx.gl.Gl;
import flux3drtx.gl.RtxGpu;
import flux3drtx.gl.RtxProgram;
import flux3drtx.gl.RtxTarget;
import flux3drtx.math.RtxMat4;
import flux3drtx.model.RtxMaterial;
import flux3drtx.model.RtxTexture;
import flux3drtx.scene.RtxCamera;
import flux3drtx.scene.RtxLight;
import flux3drtx.scene.RtxModel;
import flux3drtx.scene.RtxNode;
import flux3drtx.scene.RtxWorld;
import flux3drtx.shaders.RtxShaderFiles;
import haxe.ds.Vector;

/**
 * El que dibuja la escena.
 *
 * Primero se guarda de qué está hecho lo que se ve en cada punto de la imagen (el color, para dónde mira, cuánto brilla). Después se
 * calcula la luz de cada punto una sola vez, con sus sombras y reflejos; con los rayos o sin ellos. Al final van las cosas transparentes,
 * el resplandor y el paso a los colores de la pantalla.
 */
class RtxRenderer
{
  static inline final MAX_LIGHTS:Int = 16;
  static inline final MAX_GLOW:Int = 6;

  /**
   * Desde qué transparencia un dibujo tapa lo que hay atrás. Lo que tiene menos es el borde, que se mezcla al final.
   */
  static inline final SPRITE_CUT:Float = 0.9;

  public var quality(default, null):RtxQuality;

  /**
   * La imagen terminada.
   */
  public var output(default, null):Null<RtxTarget> = null;

  /**
   * Si la última imagen se calculó con rayos.
   */
  public var traced(default, null):Bool = false;

  /**
   * Cuántos objetos se dibujaron.
   */
  public var drawn(default, null):Int = 0;

  /**
   * Si anda todo. Con `false`, a algún shader no lo aceptó la placa y no conviene mostrar la escena.
   */
  public var working(default, null):Bool = true;

  var objectProgram:RtxProgram;
  var shadowProgram:RtxProgram;
  var lightProgram:RtxProgram;
  var composeProgram:RtxProgram;
  var glassProgram:RtxProgram;
  var finalProgram:RtxProgram;
  var edgeProgram:Null<RtxProgram> = null;
  var cornerProgram:Null<RtxProgram> = null;
  var smoothProgram:Null<RtxProgram> = null;
  var reflectProgram:Null<RtxProgram> = null;
  var glowDownProgram:Null<RtxProgram> = null;
  var glowUpProgram:Null<RtxProgram> = null;
  // con rayos
  var traceProgram:Null<RtxProgram> = null;
  var joinProgram:Null<RtxProgram> = null;
  var filterProgram:Null<RtxProgram> = null;
  var tracedLightProgram:Null<RtxProgram> = null;
  var tracedComposeProgram:Null<RtxProgram> = null;

  var surface:Null<RtxTarget> = null;
  var lit:Null<RtxTarget> = null;
  var mixed:Null<RtxTarget> = null;
  var mixedDepth:Null<RtxTarget> = null;
  var directTarget:Null<RtxTarget> = null;
  var plain:Null<RtxTarget> = null;
  var corners:Null<RtxTarget> = null;
  var cornersSmooth:Null<RtxTarget> = null;
  var reflection:Null<RtxTarget> = null;
  var mirror:Null<RtxTarget> = null;
  var shadowMap:RtxTarget;
  var glow:Array<RtxTarget> = [];
  var traces:Array<RtxTarget> = [];
  var joined:Array<RtxTarget> = [];
  var filtered:Array<RtxTarget> = [];
  var ownOutput:Null<RtxTarget> = null;
  var rays:Null<RtxRays> = null;

  var frame:Int = 0;
  var hasHistory:Bool = false;
  final before:RtxMat4 = new RtxMat4();

  final solid:Array<RtxModel> = [];
  final glass:Array<RtxModel> = [];
  final every:Array<RtxModel> = [];
  final lights:Array<RtxLight> = [];
  final lightData:GlFloats = new GlFloats(MAX_LIGHTS * 16);
  var lightCount:Int = 0;
  final skyData:GlFloats = new GlFloats(12);
  final sunView:RtxCamera = new RtxCamera();
  final sunMatrix:RtxMat4 = new RtxMat4();
  final sunDirection:Vector<Float> = new Vector<Float>(3);
  final normalMatrix:RtxMat4 = new RtxMat4();
  final mirrorMatrix:RtxMat4 = new RtxMat4();
  final planes:Vector<Float> = new Vector<Float>(24);
  final box:Vector<Float> = new Vector<Float>(6);
  var hasSunShadow:Bool = false;
  var mirrorOn:Bool = false;
  var lastMaterial:Null<RtxMaterial> = null;

  public function new(quality:RtxQuality)
  {
    this.quality = quality;
    RtxGpu.apart(prepare);
  }

  function prepare():Void
  {
    objectProgram = new RtxProgram('objeto', RtxShaderFiles.get('objeto.vert'), RtxShaderFiles.get('objeto.frag'));
    lightProgram = new RtxProgram('iluminar', RtxShaderFiles.get('pantalla.vert'), RtxShaderFiles.get('iluminar.frag'));
    composeProgram = new RtxProgram('componer', RtxShaderFiles.get('pantalla.vert'), RtxShaderFiles.get('componer.frag'));
    glassProgram = new RtxProgram('cristal', RtxShaderFiles.get('objeto.vert'), RtxShaderFiles.get('cristal.frag'));
    finalProgram = new RtxProgram('final', RtxShaderFiles.get('pantalla.vert'), RtxShaderFiles.get('final.frag'));
    shadowProgram = new RtxProgram('sombra', RtxShaderFiles.get('sombra.vert'), RtxShaderFiles.get('sombra.frag'));
    working = objectProgram.ok && lightProgram.ok && composeProgram.ok && finalProgram.ok;
    // (se hacen ahora, y no cuando ya hay otras texturas puestas: hacer una le saca el lugar a la que estaba)
    RtxTexture.white();
    RtxTexture.black();
    RtxTexture.flat();
    shadowMap = makeShadowMap(1);
  }

  /**
   * Cambia la calidad en cualquier momento.
   */
  public function setQuality(quality:RtxQuality):Void
  {
    if (rays != null && (!quality.rays || quality.rayTextures != this.quality.rayTextures))
    {
      RtxGpu.apart(rays.dispose);
      rays = null;
    }
    this.quality = quality;
    hasHistory = false;
  }

  /**
   * Los rayos juntan varios cuadros. Hay que llamarla si la escena cambió de golpe.
   */
  public function forget():Void
    hasHistory = false;

  /**
   * Dibuja la escena.
   * @param into Dónde. Si no, en `output`.
   * @param flip Si la imagen va dada vuelta, como las de Flixel.
   */
  public function render(world:RtxWorld, width:Int, height:Int, ?into:RtxTarget, flip:Bool = false):Bool
  {
    if (!RtxGpu.ready || !working) return false;
    var gl:GlContext = RtxGpu.gl;
    var w:Int = Std.int(Math.max(8, Math.round(width * quality.scale)));
    var h:Int = Std.int(Math.max(8, Math.round(height * quality.scale)));
    frame++;
    var direct:Bool = quality.direct && world.transparent && glassProgram.ok;
    traced = !direct && quality.rays && RtxGpu.canTrace && prepareRays();

    world.root.place();
    world.camera.prepare(width / height);
    collect(world);
    prepareSky(world);
    prepareSun(world);
    prepareLights(world);

    RtxGpu.toggle(Gl.SCISSOR_TEST, false);
    RtxGpu.toggle(Gl.STENCIL_TEST, false);
    RtxGpu.toggle(Gl.BLEND, false);
    gl.colorMask(true, true, true, true);
    gl.frontFace(Gl.CCW);
    gl.cullFace(Gl.BACK);
    gl.depthFunc(Gl.LEQUAL);

    RtxGpu.check('lo de antes');
    drawShadows(world);
    RtxGpu.check('las sombras');
    if (direct)
    {
      drawDirect(world, w, h);
      RtxGpu.check('los objetos');
      closeUp(world, directTarget, width, height, into, flip);
      return true;
    }
    drawSurface(world, w, h);
    RtxGpu.check('los objetos');
    mirrorOn = !traced && world.mirror != null && quality.mirror > 0 && glassProgram.ok;
    if (mirrorOn) drawMirror(world, Std.int(w * quality.mirror), Std.int(h * quality.mirror));

    RtxGpu.toggle(Gl.DEPTH_TEST, false);
    RtxGpu.toggle(Gl.CULL_FACE, false);
    gl.depthMask(false);
    if (traced) trace3D(world, w, h);
    else if (quality.corners) drawCorners(world, w, h);
    RtxGpu.check('los rayos');
    light(world, w, h);
    RtxGpu.check('la luz');
    var reflects:Bool = !traced && quality.screenReflections;
    if (reflects) drawReflections(world, w, h);
    compose(world, w, h, reflects);
    RtxGpu.check('los reflejos');
    drawGlass(world);
    RtxGpu.check('lo transparente');
    closeUp(world, mixed, width, height, into, flip);
    before.copyFrom(world.camera.viewProjection);
    return true;
  }

  /**
   * Lo último: el resplandor y los colores de la pantalla.
   */
  function closeUp(world:RtxWorld, from:RtxTarget, width:Int, height:Int, into:Null<RtxTarget>, flip:Bool):Void
  {
    RtxGpu.toggle(Gl.DEPTH_TEST, false);
    RtxGpu.toggle(Gl.CULL_FACE, false);
    RtxGpu.toggle(Gl.BLEND, false);
    RtxGpu.gl.depthMask(false);
    var levels:Int = quality.glow && world.look.glow > 0 ? drawGlow(world, from) : 0;
    finish(world, from, width, height, into, flip, levels);
    RtxGpu.gl.depthMask(true);
  }

  static function sized(target:Null<RtxTarget>, width:Int, height:Int, formats:Array<Int>, depth:Bool = false, filter:Int = Gl.LINEAR):RtxTarget
  {
    if (target == null) return new RtxTarget(width, height, formats, depth, filter);
    target.resize(width, height);
    return target;
  }

  //
  // Qué hay en la escena
  //

  function collect(world:RtxWorld):Void
  {
    solid.resize(0);
    glass.resize(0);
    every.resize(0);
    lights.resize(0);
    gather(world.root);
    findPlanes(world.camera.viewProjection);
    var eye:RtxMat4 = world.camera.world;
    var ex:Float = eye.m[12];
    var ey:Float = eye.m[13];
    var ez:Float = eye.m[14];
    for (model in every)
    {
      if (model.deform != null) model.deform.update(model.mesh, model.world);
      RtxRays.worldBox(model, box, 0);
      model.seen = !model.onlyReflected && inView();
      var dx:Float = (box[0] + box[3]) / 2 - ex;
      var dy:Float = (box[1] + box[4]) / 2 - ey;
      var dz:Float = (box[2] + box[5]) / 2 - ez;
      model.away = dx * dx + dy * dy + dz * dz;
      var opaque:Bool = model.material.blend == NONE;
      if (opaque) solid.push(model);
      if (!opaque || model.isSprite) glass.push(model); // (el borde de un dibujo es medio transparente)
    }
    solid.sort(function(a, b) return a.away < b.away ? -1 : (a.away > b.away ? 1 : 0));
    glass.sort(function(a, b) return a.layer != b.layer ? a.layer - b.layer : (a.away > b.away ? -1 : (a.away < b.away ? 1 : 0)));
  }

  function gather(node:RtxNode):Void
  {
    if (!node.visible) return;
    if (Std.isOfType(node, RtxModel))
    {
      var model:RtxModel = cast node;
      if (model.mesh != null && model.mesh.indexCount > 0 && model.material.alpha > 0) every.push(model);
    }
    else if (Std.isOfType(node, RtxLight))
    {
      var light:RtxLight = cast node;
      if (light.power > 0 && light.range > 0) lights.push(light);
    }
    for (child in node.children) gather(child);
  }

  /**
   * Los seis lados de lo que ve la cámara.
   */
  function findPlanes(camera:RtxMat4):Void
  {
    var m:Vector<Float> = camera.m;
    for (i in 0...6)
    {
      var row:Int = i >> 1;
      var sign:Float = i & 1 == 0 ? 1 : -1;
      for (c in 0...4) planes[i * 4 + c] = m[c * 4 + 3] + sign * m[c * 4 + row];
    }
  }

  function inView():Bool
  {
    for (i in 0...6)
    {
      var a:Float = planes[i * 4];
      var b:Float = planes[i * 4 + 1];
      var c:Float = planes[i * 4 + 2];
      // el rincón de la caja que está más adentro
      if (a * box[a > 0 ? 3 : 0] + b * box[b > 0 ? 4 : 1] + c * box[c > 0 ? 5 : 2] + planes[i * 4 + 3] < 0) return false;
    }
    return true;
  }

  //
  // Lo que usan todos los shaders
  //

  function prepareSky(world:RtxWorld):Void
  {
    var sky:RtxSky = world.sky;
    for (i in 0...3)
    {
      var color:Int = i == 0 ? sky.top : (i == 1 ? sky.horizon : sky.bottom);
      skyData[i * 4] = RtxMaterial.linear(((color >> 16) & 255) / 255);
      skyData[i * 4 + 1] = RtxMaterial.linear(((color >> 8) & 255) / 255);
      skyData[i * 4 + 2] = RtxMaterial.linear((color & 255) / 255);
      skyData[i * 4 + 3] = 1;
    }
  }

  function setSky(program:RtxProgram, world:RtxWorld):Void
  {
    var texture:Null<RtxTexture> = world.sky.texture;
    program.list('uCielo[0]', skyData);
    program.vec4('uCieloDatos', texture == null ? 0 : (texture.hdr ? 2 : 1), world.sky.angle / 360, world.sky.power,
      texture == null ? 0 : Math.log(texture.width) / Math.log(2));
    program.texture('tCielo', 5, texture == null ? RtxTexture.white().texture : texture.texture);
  }

  function prepareSun(world:RtxWorld):Void
  {
    var sun:RtxSun = world.sun;
    var high:Float = sun.height * Math.PI / 180;
    var side:Float = sun.side * Math.PI / 180;
    sunDirection[0] = Math.sin(side) * Math.cos(high);
    sunDirection[1] = Math.sin(high);
    sunDirection[2] = Math.cos(side) * Math.cos(high);
    var needed:Bool = !traced;
    if (traced) for (model in glass) if (!model.material.flat && !model.isSprite) needed = true;
    hasSunShadow = sun.power > 0 && sun.shadow && quality.shadowSize > 0 && needed && shadowProgram.ok;
    if (!hasSunShadow) return;
    // la cámara del sol mira al medio de la zona con sombras
    var far:Float = sun.area * 3;
    sunView.setPosition(0, 0, 0);
    sunView.lookAt(-sunDirection[0], -sunDirection[1], -sunDirection[2]);
    sunView.place();
    var m:Vector<Float> = sunView.world.m;
    // (de a un punto del mapa por vez: si no, los bordes de las sombras tiemblan cuando la zona se mueve)
    var step:Float = sun.area / quality.shadowSize;
    var right:Float = sun.aimX * m[0] + sun.aimY * m[1] + sun.aimZ * m[2];
    var up:Float = sun.aimX * m[4] + sun.aimY * m[5] + sun.aimZ * m[6];
    var back:Float = sun.aimX * m[8] + sun.aimY * m[9] + sun.aimZ * m[10] + far / 2;
    right = Math.round(right / step) * step;
    up = Math.round(up / step) * step;
    sunView.setPosition(m[0] * right + m[4] * up + m[8] * back, m[1] * right + m[5] * up + m[9] * back, m[2] * right + m[6] * up + m[10] * back);
    sunView.place();
    sunView.view.invert(sunView.world);
    sunView.projection.orthographic(sun.area, sun.area, 0, far);
    sunMatrix.multiply(sunView.projection, sunView.view);
  }

  function prepareLights(world:RtxWorld):Void
  {
    var eye:RtxMat4 = world.camera.world;
    // las que más se notan
    for (light in lights)
    {
      var m:Vector<Float> = light.world.m;
      var dx:Float = m[12] - eye.m[12];
      var dy:Float = m[13] - eye.m[13];
      var dz:Float = m[14] - eye.m[14];
      light.away = Math.sqrt(dx * dx + dy * dy + dz * dz) - light.range;
    }
    if (lights.length > MAX_LIGHTS) lights.sort(function(a, b) return a.away < b.away ? -1 : (a.away > b.away ? 1 : 0));
    lightCount = lights.length < MAX_LIGHTS ? lights.length : MAX_LIGHTS;
    var shadows:Int = 0;
    for (i in 0...lightCount)
    {
      var light:RtxLight = lights[i];
      var m:Vector<Float> = light.world.m;
      var at:Int = i * 16;
      lightData[at] = m[12];
      lightData[at + 1] = m[13];
      lightData[at + 2] = m[14];
      lightData[at + 3] = light.spot ? 2 : 1;
      var length:Float = Math.sqrt(m[8] * m[8] + m[9] * m[9] + m[10] * m[10]);
      if (length == 0) length = 1;
      // (si el modelo que la tiene se achica, alumbra más cerca)
      var power:Float = light.power * length * length;
      lightData[at + 4] = RtxMaterial.linear(light.red) * power;
      lightData[at + 5] = RtxMaterial.linear(light.green) * power;
      lightData[at + 6] = RtxMaterial.linear(light.blue) * power;
      lightData[at + 7] = light.range * length;
      lightData[at + 8] = -m[8] / length;
      lightData[at + 9] = -m[9] / length;
      lightData[at + 10] = -m[10] / length;
      var half:Float = light.angle * Math.PI / 360;
      lightData[at + 11] = Math.cos(half);
      lightData[at + 12] = Math.cos(half * (1 - light.softEdge)) + 0.0001;
      lightData[at + 13] = light.size;
      lightData[at + 14] = light.shadow && traced && shadows < 3 ? ++shadows : 0;
      lightData[at + 15] = 0;
    }
  }

  function setLights(program:RtxProgram, world:RtxWorld, forRays:Bool):Void
  {
    var sun:RtxSun = world.sun;
    var softness:Float = sun.softness;
    // (en el mapa de sombras, lo borroso se mide en partes del mapa)
    if (!forRays) softness = Math.max(sun.softness * 3 / sun.area, 1.5 / Math.max(quality.shadowSize, 1));
    program.vec4('uSolHacia', sunDirection[0], sunDirection[1], sunDirection[2], softness);
    program.vec4('uSolColor', RtxMaterial.linear(sun.red) * sun.power, RtxMaterial.linear(sun.green) * sun.power, RtxMaterial.linear(sun.blue) * sun.power,
      (forRays ? sun.shadow : hasSunShadow) ? 1 : 0);
    program.matrix('uSolCamara', sunMatrix);
    program.texture('tSolSombra', 4, shadowMap.depth);
    program.list('uLamparas[0]', lightData);
    program.int('uCuantas', lightCount);
    program.vec4('uAmbiente', RtxMaterial.linear(world.ambientRed), RtxMaterial.linear(world.ambientGreen), RtxMaterial.linear(world.ambientBlue),
      !traced && quality.corners && cornersSmooth != null ? 1 : 0);
  }

  function setCamera(program:RtxProgram, camera:RtxCamera):Void
  {
    program.matrix('uAlMundo', camera.inverse);
    program.matrix('uCamara', camera.viewProjection);
    program.vec3('uOjo', camera.world.m[12], camera.world.m[13], camera.world.m[14]);
    var near:Float = camera.near;
    var far:Float = camera.far;
    program.vec2('uCerca', near * far / (far - near), far / (far - near));
    program.float('uCuadro', frame);
    program.float('uVoltear', 0);
  }

  function setFog(program:RtxProgram, fog:RtxFog):Void
  {
    program.vec4('uNiebla', ((fog.color >> 16) & 255) / 255, ((fog.color >> 8) & 255) / 255, (fog.color & 255) / 255, fog.amount);
    program.vec4('uNieblaDatos', fog.start, fog.end, fog.height, fog.falloff);
  }

  //
  // Los objetos
  //

  function setMaterial(program:RtxProgram, model:RtxModel, full:Bool, cut:Float):Void
  {
    var material:RtxMaterial = model.material;
    if (material == lastMaterial) return;
    lastMaterial = material;
    program.vec4('uUv', material.repeatX, material.repeatY, material.offsetX, material.offsetY);
    program.texture('tColor', 0, material.texture == null ? RtxTexture.white().texture : material.texture.texture);
    program.vec4('uMaterial', material.roughness, material.metal, cut, material.normalMap == null ? 0 : material.normalStrength);
    program.vec4('uColor', RtxMaterial.linear(material.red), RtxMaterial.linear(material.green), RtxMaterial.linear(material.blue), material.alpha);
    if (!full) return;
    program.float('uMultiplicado', material.premultiplied ? 1 : 0);
    program.texture('tRelieve', 1, material.normalMap == null ? RtxTexture.flat().texture : material.normalMap.texture);
    program.texture('tMaterial', 2, material.surfaceMap == null ? RtxTexture.white().texture : material.surfaceMap.texture);
    program.texture('tLuz', 3, material.lightMap == null ? RtxTexture.white().texture : material.lightMap.texture);
    program.vec4('uLuz', RtxMaterial.linear(material.lightRed) * material.light, RtxMaterial.linear(material.lightGreen) * material.light,
      RtxMaterial.linear(material.lightBlue) * material.light, material.flat ? 1 : 0);
  }

  function drawModel(program:RtxProgram, model:RtxModel, full:Bool, ?cut:Float):Void
  {
    program.matrix('uModelo', model.world);
    if (full)
    {
      normalMatrix.normalOf(model.world);
      program.matrix('uNormal', normalMatrix);
    }
    setMaterial(program, model, full, cut == null ? model.material.alphaCut : cut);
    model.mesh.draw();
  }

  function cull(model:RtxModel, mirrored:Bool):Void
  {
    RtxGpu.toggle(Gl.CULL_FACE, !model.material.doubleSided);
    // (con un tamaño negativo, los triángulos quedan del otro lado)
    if (!model.material.doubleSided) RtxGpu.gl.frontFace((model.world.determinant() < 0) != mirrored ? Gl.CW : Gl.CCW);
  }

  function makeShadowMap(size:Int):RtxTarget
  {
    var target:RtxTarget = new RtxTarget(size, size, [], true);
    var gl:GlContext = RtxGpu.gl;
    gl.bindTexture(Gl.TEXTURE_2D, target.depth);
    gl.texParameteri(Gl.TEXTURE_2D, Gl.TEXTURE_COMPARE_MODE, Gl.COMPARE_REF_TO_TEXTURE);
    gl.texParameteri(Gl.TEXTURE_2D, Gl.TEXTURE_COMPARE_FUNC, Gl.LEQUAL);
    gl.texParameteri(Gl.TEXTURE_2D, Gl.TEXTURE_MIN_FILTER, Gl.LINEAR);
    gl.texParameteri(Gl.TEXTURE_2D, Gl.TEXTURE_MAG_FILTER, Gl.LINEAR);
    return target;
  }

  function drawShadows(world:RtxWorld):Void
  {
    if (!hasSunShadow) return;
    if (shadowMap.width != quality.shadowSize)
    {
      shadowMap.dispose();
      shadowMap = makeShadowMap(quality.shadowSize);
    }
    var gl:GlContext = RtxGpu.gl;
    // (nadie puede estar leyendo el mapa mientras se dibuja)
    RtxGpu.bind(4, null);
    shadowMap.use();
    RtxGpu.toggle(Gl.DEPTH_TEST, true);
    RtxGpu.toggle(Gl.CULL_FACE, false);
    shadowMap.clear();
    shadowProgram.use();
    shadowProgram.matrix('uCamara', sunMatrix);
    lastMaterial = null;
    findPlanes(sunMatrix);
    for (model in solid)
    {
      if (!model.shadow) continue;
      RtxRays.worldBox(model, box, 0);
      if (inView()) drawModel(shadowProgram, model, false);
    }
    findPlanes(world.camera.viewProjection);
  }

  function drawSurface(world:RtxWorld, width:Int, height:Int):Void
  {
    surface = sized(surface, width, height, [Gl.RGBA8, RtxGpu.floatFormat, RtxGpu.floatFormat], true, Gl.NEAREST);
    surface.use();
    RtxGpu.toggle(Gl.DEPTH_TEST, true);
    surface.clear();
    objectProgram.use();
    objectProgram.matrix('uCamara', world.camera.viewProjection);
    lastMaterial = null;
    drawn = 0;
    for (model in solid)
    {
      if (!model.seen) continue;
      cull(model, false);
      drawModel(objectProgram, model, true, model.isSprite ? SPRITE_CUT : null);
      drawn++;
    }
    RtxGpu.gl.frontFace(Gl.CCW);
  }

  /**
   * Todo de una sola vez, con el shader de lo transparente (ver `RtxQuality.direct`).
   */
  function drawDirect(world:RtxWorld, width:Int, height:Int):Void
  {
    directTarget = sized(directTarget, width, height, [RtxGpu.floatFormat], true);
    RtxGpu.bind(0, null);
    directTarget.use();
    RtxGpu.toggle(Gl.DEPTH_TEST, true);
    directTarget.clear();
    glassProgram.use();
    setCamera(glassProgram, world.camera);
    setSky(glassProgram, world);
    setLights(glassProgram, world, false);
    setFog(glassProgram, world.fog);
    glassProgram.vec4('uCorte', 0, 0, 0, 1e9);
    glassProgram.float('uMezcla', 0);
    glassProgram.float('uBorde', 2);
    lastMaterial = null;
    drawn = 0;
    for (model in solid)
    {
      if (!model.seen) continue;
      cull(model, false);
      drawModel(glassProgram, model, true, model.isSprite ? SPRITE_CUT : null);
      drawn++;
    }
    RtxGpu.gl.frontFace(Gl.CCW);
    drawBlended(world, false);
  }

  /**
   * La escena vista desde abajo del piso, para el reflejo.
   */
  function drawMirror(world:RtxWorld, width:Int, height:Int):Void
  {
    var gl:GlContext = RtxGpu.gl;
    var y:Float = world.mirror;
    var camera:RtxCamera = world.camera;
    if (camera.world.m[13] <= y)
    {
      mirrorOn = false;
      return;
    }
    mirrorMatrix.identity();
    mirrorMatrix.m[5] = -1;
    mirrorMatrix.m[13] = 2 * y;
    mirrorMatrix.multiply(camera.viewProjection, mirrorMatrix);
    mirror = sized(mirror, width, height, [RtxGpu.floatFormat], true, Gl.LINEAR_MIPMAP_LINEAR);
    mirror.use();
    RtxGpu.toggle(Gl.DEPTH_TEST, true);
    mirror.clear();
    glassProgram.use();
    setCamera(glassProgram, camera);
    glassProgram.matrix('uCamara', mirrorMatrix);
    glassProgram.vec3('uOjo', camera.world.m[12], 2 * y - camera.world.m[13], camera.world.m[14]);
    setSky(glassProgram, world);
    setLights(glassProgram, world, false);
    setFog(glassProgram, world.fog);
    glassProgram.vec4('uCorte', 0, 1, 0, -y - 0.01);
    glassProgram.float('uMezcla', 0);
    glassProgram.float('uBorde', 2);
    lastMaterial = null;
    findPlanes(mirrorMatrix);
    for (model in solid)
    {
      RtxRays.worldBox(model, box, 0);
      if (box[4] <= y + 0.02 || !inView()) continue;
      cull(model, true);
      drawModel(glassProgram, model, true, model.isSprite ? SPRITE_CUT : null);
    }
    drawBlended(world, true);
    findPlanes(camera.viewProjection);
    gl.bindTexture(Gl.TEXTURE_2D, null);
    RtxGpu.bind(6, mirror.colors[0]);
    gl.generateMipmap(Gl.TEXTURE_2D);
  }

  /**
   * Las cosas transparentes, con el shader ya puesto.
   */
  function drawBlended(world:RtxWorld, mirrored:Bool):Void
  {
    if (glass.length == 0) return;
    var gl:GlContext = RtxGpu.gl;
    RtxGpu.toggle(Gl.BLEND, true);
    gl.depthMask(false);
    for (model in glass)
    {
      if (mirrored)
      {
        RtxRays.worldBox(model, box, 0);
        if (box[4] <= world.mirror + 0.02 || !inView()) continue;
      }
      else if (!model.seen) continue;
      var adds:Bool = model.material.blend == ADD;
      if (adds) gl.blendFuncSeparate(Gl.SRC_ALPHA, Gl.ONE, Gl.ZERO, Gl.ONE);
      else
        gl.blendFuncSeparate(Gl.SRC_ALPHA, Gl.ONE_MINUS_SRC_ALPHA, Gl.ONE, Gl.ONE_MINUS_SRC_ALPHA);
      var edge:Bool = model.isSprite && model.material.blend == NONE;
      glassProgram.float('uMezcla', adds ? 2 : 1);
      glassProgram.float('uBorde', edge ? SPRITE_CUT : 2);
      lastMaterial = null;
      if (model.material.doubleSided && !model.material.flat)
      {
        // primero lo de atrás y después lo de adelante
        RtxGpu.toggle(Gl.CULL_FACE, true);
        gl.frontFace(mirrored ? Gl.CCW : Gl.CW);
        drawModel(glassProgram, model, true);
        gl.frontFace(mirrored ? Gl.CW : Gl.CCW);
        drawModel(glassProgram, model, true);
      }
      else
      {
        cull(model, mirrored);
        if (model.material.oneLayer)
        {
          // primero se anota qué es lo de más adelante, y después se dibuja solo eso
          gl.colorMask(false, false, false, false);
          gl.depthMask(true);
          drawModel(glassProgram, model, true);
          gl.colorMask(true, true, true, true);
          gl.depthMask(false);
        }
        drawModel(glassProgram, model, true, edge ? 0 : null);
      }
      if (!mirrored && !edge) drawn++;
    }
    gl.frontFace(Gl.CCW);
    RtxGpu.toggle(Gl.BLEND, false);
    gl.depthMask(true);
  }

  function drawGlass(world:RtxWorld):Void
  {
    if (glass.length == 0 || !glassProgram.ok) return;
    // (con la profundidad de lo demás: lo transparente que está atrás de algo no se ve)
    if (mixedDepth != null && (mixedDepth.depth != surface.depth || mixedDepth.colors[0] != mixed.colors[0]))
    {
      mixedDepth.dispose();
      mixedDepth = null;
    }
    if (mixedDepth == null) mixedDepth = RtxTarget.around(mixed.colors[0], mixed.width, mixed.height, surface.depth);
    RtxGpu.bind(3, null);
    mixedDepth.use();
    RtxGpu.toggle(Gl.DEPTH_TEST, true);
    glassProgram.use();
    setCamera(glassProgram, world.camera);
    setSky(glassProgram, world);
    setLights(glassProgram, world, false);
    setFog(glassProgram, world.fog);
    glassProgram.vec4('uCorte', 0, 0, 0, 1e9);
    lastMaterial = null;
    drawBlended(world, false);
  }

  //
  // La luz, punto por punto
  //

  function setSurface(program:RtxProgram):Void
  {
    program.texture('tG0', 0, surface.colors[0]);
    program.texture('tG1', 1, surface.colors[1]);
    program.texture('tG2', 2, surface.colors[2]);
    program.texture('tFondo', 3, surface.depth);
  }

  function setRays(program:RtxProgram, unit:Int):Void
  {
    var last:RtxTarget = quality.filter > 0 ? filtered[(quality.filter - 1) & 1] : joined[frame & 1];
    program.texture('tRayos0', unit, last.colors[0]);
    program.texture('tRayos1', unit + 1, last.colors[1]);
    program.texture('tRayos2', unit + 2, last.colors[2]);
    program.texture('tGuia', unit + 3, traces[frame & 1].colors[3]);
  }

  function light(world:RtxWorld, width:Int, height:Int):Void
  {
    lit = sized(lit, width, height, [RtxGpu.floatFormat], false, Gl.LINEAR_MIPMAP_LINEAR);
    lit.use();
    var program:RtxProgram = traced ? tracedLightProgram : lightProgram;
    program.use();
    setCamera(program, world.camera);
    setSky(program, world);
    setLights(program, world, traced);
    setSurface(program);
    program.float('uOpaco', world.transparent ? 0 : 1);
    if (traced) setRays(program, 6);
    else if (cornersSmooth != null) program.texture('tOclusion', 6, cornersSmooth.colors[0]);
    else
      program.texture('tOclusion', 6, RtxTexture.white().texture);
    RtxGpu.fullScreen();
    // (la textura tiene que tener todos los tamaños, aunque no se usen)
    RtxGpu.bind(6, lit.colors[0]);
    RtxGpu.gl.generateMipmap(Gl.TEXTURE_2D);
  }

  function drawCorners(world:RtxWorld, width:Int, height:Int):Void
  {
    if (cornerProgram == null)
    {
      cornerProgram = new RtxProgram('oclusion', RtxShaderFiles.get('pantalla.vert'), RtxShaderFiles.get('oclusion.frag'));
      smoothProgram = new RtxProgram('alisar', RtxShaderFiles.get('pantalla.vert'), RtxShaderFiles.get('alisar.frag'));
    }
    if (!cornerProgram.ok || !smoothProgram.ok) return;
    corners = sized(corners, width >> 1, height >> 1, [Gl.RGBA8]);
    cornersSmooth = sized(cornersSmooth, width >> 1, height >> 1, [Gl.RGBA8]);
    corners.use();
    cornerProgram.use();
    setCamera(cornerProgram, world.camera);
    cornerProgram.float('uCuadro', 1); // (siempre el mismo ruido: así no tiembla)
    cornerProgram.float('uRadio', 0.5);
    cornerProgram.texture('tG1', 1, surface.colors[1]);
    cornerProgram.texture('tFondo', 3, surface.depth);
    RtxGpu.fullScreen();
    cornersSmooth.use();
    smoothProgram.use();
    setCamera(smoothProgram, world.camera);
    smoothProgram.texture('tColor', 6, corners.colors[0]);
    smoothProgram.texture('tFondo', 3, surface.depth);
    RtxGpu.fullScreen();
  }

  function drawReflections(world:RtxWorld, width:Int, height:Int):Void
  {
    if (reflectProgram == null) reflectProgram = new RtxProgram('reflejos', RtxShaderFiles.get('pantalla.vert'), RtxShaderFiles.get('reflejo_pantalla.frag'));
    if (!reflectProgram.ok) return;
    reflection = sized(reflection, width >> 1, height >> 1, [RtxGpu.floatFormat]);
    reflection.use();
    reflectProgram.use();
    setCamera(reflectProgram, world.camera);
    reflectProgram.float('uCuadro', 1);
    reflectProgram.float('uMips', Math.log(Math.max(width, height)) / Math.log(2));
    reflectProgram.texture('tEscena', 6, lit.colors[0]);
    reflectProgram.texture('tG1', 1, surface.colors[1]);
    reflectProgram.texture('tG2', 2, surface.colors[2]);
    reflectProgram.texture('tFondo', 3, surface.depth);
    RtxGpu.fullScreen();
  }

  function compose(world:RtxWorld, width:Int, height:Int, reflects:Bool):Void
  {
    mixed = sized(mixed, width, height, [RtxGpu.floatFormat]);
    mixed.use();
    var program:RtxProgram = traced ? tracedComposeProgram : composeProgram;
    program.use();
    setCamera(program, world.camera);
    setSky(program, world);
    setFog(program, world.fog);
    setSurface(program);
    program.float('uOpaco', world.transparent ? 0 : 1);
    program.texture('tEscena', 6, lit.colors[0]);
    program.vec4('uReflejos', reflects && reflection != null ? 1 : 0, quality.rayRoughness, 0, 0);
    if (traced) setRays(program, 7);
    else
    {
      program.texture('tReflejo', 7, reflection == null ? RtxTexture.white().texture : reflection.colors[0]);
      program.texture('tEspejo', 8, mirror == null ? RtxTexture.white().texture : mirror.colors[0]);
      program.vec4('uEspejo', 0, 1, 0, world.mirror == null ? 0 : -world.mirror);
      program.vec4('uEspejoDatos', mirrorOn ? 1 : 0, world.ripple, mirror == null ? 0 : Math.log(Math.max(mirror.width, mirror.height)) / Math.log(2), 0);
    }
    RtxGpu.fullScreen();
  }

  function drawGlow(world:RtxWorld, source:RtxTarget):Int
  {
    if (glowDownProgram == null)
    {
      glowDownProgram = new RtxProgram('resplandor 1', RtxShaderFiles.get('pantalla.vert'), RtxShaderFiles.get('bloom_bajar.frag'));
      glowUpProgram = new RtxProgram('resplandor 2', RtxShaderFiles.get('pantalla.vert'), RtxShaderFiles.get('bloom_subir.frag'));
    }
    if (!glowDownProgram.ok || !glowUpProgram.ok) return 0;
    var gl:GlContext = RtxGpu.gl;
    var levels:Int = 0;
    glowDownProgram.use();
    glowDownProgram.float('uVoltear', 0);
    var from:GlTexture = source.colors[0];
    var w:Int = source.width;
    var h:Int = source.height;
    while (levels < MAX_GLOW && w > 8 && h > 8)
    {
      w >>= 1;
      h >>= 1;
      glow[levels] = sized(glow[levels], w, h, [RtxGpu.floatFormat]);
      glow[levels].use();
      glowDownProgram.texture('tColor', 0, from);
      glowDownProgram.vec4('uDatos', world.look.glowFrom, levels == 0 ? 1 : 0, 0, 0);
      RtxGpu.fullScreen();
      from = glow[levels].colors[0];
      levels++;
    }
    if (levels == 0) return 0;
    glowUpProgram.use();
    glowUpProgram.float('uVoltear', 0);
    RtxGpu.toggle(Gl.BLEND, true);
    gl.blendFuncSeparate(Gl.ONE, Gl.ONE, Gl.ONE, Gl.ONE);
    var i:Int = levels - 1;
    while (i > 0)
    {
      glow[i - 1].use();
      glowUpProgram.texture('tColor', 0, glow[i].colors[0]);
      RtxGpu.fullScreen();
      i--;
    }
    RtxGpu.toggle(Gl.BLEND, false);
    return levels;
  }

  function finish(world:RtxWorld, from:RtxTarget, width:Int, height:Int, into:Null<RtxTarget>, flip:Bool, levels:Int):Void
  {
    if (into == null) into = ownOutput = sized(ownOutput, width, height, [Gl.RGBA8]);
    output = into;
    if (quality.smooth && edgeProgram == null) edgeProgram = new RtxProgram('bordes', RtxShaderFiles.get('pantalla.vert'), RtxShaderFiles.get('bordes.frag'));
    var smooth:Bool = quality.smooth && edgeProgram.ok;
    if (smooth) plain = sized(plain, from.width, from.height, [Gl.RGBA8]);
    (smooth ? plain : into).use();
    var look:RtxLook = world.look;
    finalProgram.use();
    finalProgram.float('uVoltear', flip && !smooth ? 1 : 0);
    finalProgram.texture('tEscena', 0, from.colors[0]);
    finalProgram.texture('tBloom', 1, levels == 0 ? RtxTexture.black().texture : glow[0].colors[0]);
    finalProgram.vec4('uFinal0', look.exposure, levels == 0 ? 0 : look.glow / levels, look.saturation, look.contrast);
    finalProgram.vec4('uFinal1', look.vignette, look.grain, frame % 4096, look.keepColors ? 1 : 0);
    finalProgram.vec4('uTinte', RtxMaterial.linear(((look.tint >> 16) & 255) / 255), RtxMaterial.linear(((look.tint >> 8) & 255) / 255),
      RtxMaterial.linear((look.tint & 255) / 255), 1);
    RtxGpu.fullScreen();
    if (!smooth) return;
    into.use();
    edgeProgram.use();
    edgeProgram.float('uVoltear', flip ? 1 : 0);
    edgeProgram.texture('tColor', 0, plain.colors[0]);
    RtxGpu.fullScreen();
  }

  //
  // Los rayos
  //

  /**
   * Si esta placa puede con los rayos. Los shaders se compilan la primera vez que hacen falta.
   */
  function prepareRays():Bool
  {
    if (traceProgram == null)
    {
      traceProgram = new RtxProgram('trazar', RtxShaderFiles.get('pantalla.vert'), RtxShaderFiles.get('trazar.frag'));
      joinProgram = new RtxProgram('acumular', RtxShaderFiles.get('pantalla.vert'), RtxShaderFiles.get('acumular.frag'));
      filterProgram = new RtxProgram('filtrar', RtxShaderFiles.get('pantalla.vert'), RtxShaderFiles.get('filtrar.frag'));
      tracedLightProgram = new RtxProgram('iluminar con rayos', RtxShaderFiles.get('pantalla.vert'), RtxShaderFiles.get('iluminar.frag'), ['TRAZADO']);
      tracedComposeProgram = new RtxProgram('componer con rayos', RtxShaderFiles.get('pantalla.vert'), RtxShaderFiles.get('componer.frag'), ['TRAZADO']);
    }
    if (!traceProgram.ok || !joinProgram.ok || !filterProgram.ok || !tracedLightProgram.ok || !tracedComposeProgram.ok) return false;
    if (rays == null) rays = new RtxRays(quality.rayTextures);
    return true;
  }

  function trace3D(world:RtxWorld, width:Int, height:Int):Void
  {
    rays.update(every);
    var w:Int = Std.int(Math.max(4, Math.round(width * quality.rayScale)));
    var h:Int = Std.int(Math.max(4, Math.round(height * quality.rayScale)));
    var float:Int = Gl.RGBA16F;
    for (i in 0...2)
    {
      if (traces[i] != null && (traces[i].width != w || traces[i].height != h)) hasHistory = false;
      traces[i] = sized(traces[i], w, h, [float, float, float, float], false, Gl.NEAREST);
      joined[i] = sized(joined[i], w, h, [float, float, float, float], false, Gl.NEAREST);
      if (quality.filter > 0) filtered[i] = sized(filtered[i], w, h, [float, float, float], false, Gl.NEAREST);
    }
    var now:Int = frame & 1;
    var old:Int = 1 - now;

    // un rayo de cada clase por punto
    traces[now].use();
    traceProgram.use();
    setCamera(traceProgram, world.camera);
    traceProgram.float('uCuadro', frame % 1024);
    setSurface(traceProgram);
    setSky(traceProgram, world);
    setLights(traceProgram, world, true);
    rays.set(traceProgram, 6);
    traceProgram.vec4('uOpciones', quality.rayRoughness, quality.rayLength, 1, 1);
    RtxGpu.fullScreen();

    // con los de los cuadros anteriores
    joined[now].use();
    joinProgram.use();
    setCamera(joinProgram, world.camera);
    joinProgram.matrix('uAntes', before);
    var moved:Bool = false;
    for (i in 0...16) if (Math.abs(before.m[i] - world.camera.viewProjection.m[i]) > 1e-5) moved = true;
    joinProgram.vec4('uMemoria', quality.memory, hasHistory ? 1 : 0, moved ? 1 : 0, 0);
    joinProgram.texture('tNuevo0', 0, traces[now].colors[0]);
    joinProgram.texture('tNuevo1', 1, traces[now].colors[1]);
    joinProgram.texture('tNuevo2', 2, traces[now].colors[2]);
    joinProgram.texture('tGuia', 3, traces[now].colors[3]);
    joinProgram.texture('tViejo0', 4, joined[old].colors[0]);
    joinProgram.texture('tViejo1', 5, joined[old].colors[1]);
    joinProgram.texture('tViejo2', 6, joined[old].colors[2]);
    joinProgram.texture('tViejoGuia', 7, traces[old].colors[3]);
    joinProgram.texture('tCuenta', 8, joined[old].colors[3]);
    joinProgram.texture('tG1', 9, surface.colors[1]);
    RtxGpu.fullScreen();
    hasHistory = true;

    // y se alisa lo que queda
    if (quality.filter == 0) return;
    filterProgram.use();
    filterProgram.float('uVoltear', 0);
    filterProgram.texture('tGuia', 3, traces[now].colors[3]);
    filterProgram.texture('tCuenta', 4, joined[now].colors[3]);
    filterProgram.texture('tG1', 5, surface.colors[1]);
    var from:RtxTarget = joined[now];
    for (i in 0...quality.filter)
    {
      filtered[i & 1].use();
      filterProgram.texture('t0', 0, from.colors[0]);
      filterProgram.texture('t1', 1, from.colors[1]);
      filterProgram.texture('t2', 2, from.colors[2]);
      filterProgram.vec4('uPaso', 1 << i, i < 2 ? 1 : 0, 0, 0);
      RtxGpu.fullScreen();
      from = filtered[i & 1];
    }
  }

  public function dispose():Void
    RtxGpu.apart(clean);

  function clean():Void
  {
    var targets:Array<Null<RtxTarget>> = [
      mixedDepth, surface, lit, mixed, directTarget, plain, corners, cornersSmooth, reflection, mirror, shadowMap, ownOutput
    ];
    for (target in targets.concat(glow).concat(traces).concat(joined).concat(filtered)) if (target != null) target.dispose();
    mixedDepth = surface = lit = mixed = directTarget = plain = corners = cornersSmooth = reflection = mirror = shadowMap = ownOutput = output = null;
    glow = [];
    traces = [];
    joined = [];
    filtered = [];
    if (rays != null) rays.dispose();
    rays = null;
    for (program in [
      objectProgram, shadowProgram, lightProgram, composeProgram, glassProgram, finalProgram, edgeProgram, cornerProgram, smoothProgram, reflectProgram,
      glowDownProgram, glowUpProgram, traceProgram, joinProgram, filterProgram, tracedLightProgram, tracedComposeProgram
    ])
    {
      if (program != null) program.dispose();
    }
    working = false;
  }
}
