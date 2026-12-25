package flux3drtx.render;

import flux3drtx.gl.Gl;
import flux3drtx.gl.RtxGpu;
import flux3drtx.gl.RtxProgram;
import flux3drtx.math.RtxMat4;
import flux3drtx.model.RtxMaterial;
import flux3drtx.model.RtxMesh;
import flux3drtx.model.RtxTexture;
import flux3drtx.scene.RtxModel;
import flux3drtx.shaders.RtxShaderFiles;
import haxe.ds.ObjectMap;
import haxe.ds.Vector;
import haxe.io.Bytes;

/**
 * La escena como la necesitan los rayos: todos los triángulos, las cajas que los contienen y los materiales, guardados en texturas.
 */
class RtxRays
{
  static inline final WIDTH:Int = 2048;

  /**
   * Las primeras cajas son las de los objetos, que se mueven: cambian en cada cuadro. Las de los triángulos van después.
   */
  static inline final TOP:Int = 2048;

  static inline final MAX_OBJECTS:Int = 1000;

  public var ready(default, null):Bool = false;

  /**
   * Cuántos triángulos y objetos hay.
   */
  public var triangles(default, null):Int = 0;

  public var objects(default, null):Int = 0;

  var meshes:ObjectMap<RtxMesh, RayMesh> = new ObjectMap();
  var meshList:Array<RayMesh> = [];
  var nodeTexture:Null<GlTexture> = null;
  var triangleTexture:Null<GlTexture> = null;
  var vertexTexture:Null<GlTexture> = null;
  var objectTexture:Null<GlTexture> = null;
  var materialTexture:Null<GlTexture> = null;
  var imageTexture:Null<GlTexture> = null;
  var imageBuffer:GlFramebuffer;
  var images:Array<RtxTexture> = [];
  var versions:Array<Int> = [];
  var room:Int = 0;
  var topCount:Int = 0;
  var copyProgram:RtxProgram;
  var sprites:Array<RtxModel> = [];
  var imageSize:Int;

  final topData:Bytes = Bytes.alloc(TOP * 32);
  final objectData:Bytes = Bytes.alloc(WIDTH * 16 * 2);
  var materialData:Bytes = Bytes.alloc(WIDTH * 16);
  final inverse:RtxMat4 = new RtxMat4();

  public function new(imageSize:Int)
  {
    this.imageSize = imageSize;
    copyProgram = new RtxProgram('copiar', RtxShaderFiles.get('pantalla.vert'), RtxShaderFiles.get('copiar.frag'));
    imageBuffer = RtxGpu.gl.createFramebuffer();
  }

  /**
   * Prepara todo para este cuadro.
   */
  public function update(models:Array<RtxModel>):Void
  {
    var gl:GlContext = RtxGpu.gl;
    gl.activeTexture(Gl.TEXTURE0);
    sprites = [];
    var solid:Array<RtxModel> = [];
    var changed:Bool = false;
    for (model in models)
    {
      if (model.isSprite)
      {
        if (sprites.length < 4) sprites.push(model);
        continue;
      }
      if (model.material.blend != NONE || model.mesh.indexCount < 3 || solid.length >= MAX_OBJECTS) continue;
      solid.push(model);
      var known:Null<RayMesh> = meshes.get(model.mesh);
      if (known == null || known.version != model.mesh.version)
      {
        var entry:RayMesh = new RayMesh(model.mesh);
        meshes.set(model.mesh, entry);
        if (known != null) meshList[meshList.indexOf(known)] = entry;
        else
          meshList.push(entry);
        changed = true;
      }
    }
    if (changed) writeMeshes();
    writeMaterials(solid);
    writeObjects(solid);
    ready = objects > 0;
  }

  static function rows(texels:Int):Int
    return texels < 1 ? 1 : Std.int((texels + WIDTH - 1) / WIDTH);

  function writeMeshes():Void
  {
    var nodeCount:Int = TOP;
    var vertexCount:Int = 0;
    triangles = 0;
    for (entry in meshList)
    {
      entry.firstNode = nodeCount;
      entry.firstTriangle = triangles;
      entry.firstVertex = vertexCount;
      nodeCount += entry.bvh.nodeCount;
      triangles += Std.int(entry.mesh.indexCount / 3);
      vertexCount += entry.mesh.vertexCount;
    }
    var nodes:Bytes = Bytes.alloc(rows(nodeCount * 2) * WIDTH * 16);
    var tris:Bytes = Bytes.alloc(rows(triangles * 3) * WIDTH * 16);
    var points:Bytes = Bytes.alloc(rows(vertexCount * 2) * WIDTH * 16);
    for (entry in meshList)
    {
      var mesh:RtxMesh = entry.mesh;
      entry.bvh.write(nodes, entry.firstNode, entry.firstTriangle);
      var data:Bytes = mesh.vertices;
      for (i in 0...Std.int(mesh.indexCount / 3))
      {
        var triangle:Int = entry.bvh.order[i];
        for (k in 0...3)
        {
          var vertex:Int = mesh.indices[triangle * 3 + k];
          var to:Int = ((entry.firstTriangle + i) * 3 + k) * 16;
          tris.blit(to, data, vertex * RtxMesh.STRIDE, 12);
          tris.setFloat(to + 12, entry.firstVertex + vertex);
        }
      }
      for (i in 0...mesh.vertexCount)
      {
        var from:Int = i * RtxMesh.STRIDE;
        var to:Int = (entry.firstVertex + i) * 32;
        points.blit(to, data, from + 12, 12); // la normal
        points.blit(to + 12, data, from + 32, 4); // el color
        points.set(to + 15, 63); // (así siempre es un número común: a los raros la placa los puede cambiar)
        points.blit(to + 16, data, from + 24, 8); // el lugar en la imagen
      }
    }
    nodeTexture = replace(nodeTexture, nodes);
    triangleTexture = replace(triangleTexture, tris);
    vertexTexture = replace(vertexTexture, points);
  }

  static function replace(old:Null<GlTexture>, data:Bytes):GlTexture
  {
    if (old != null) RtxGpu.gl.deleteTexture(old);
    return RtxGpu.texture(WIDTH, Std.int(data.length / 16 / WIDTH), Gl.RGBA32F, data);
  }

  final materialList:Array<RtxMaterial> = [];
  final materialNumbers:ObjectMap<RtxMaterial, Int> = new ObjectMap();

  function writeMaterials(models:Array<RtxModel>):Void
  {
    materialList.resize(0);
    materialNumbers.clear();
    var wanted:Array<RtxTexture> = [];
    for (model in models)
    {
      var material:RtxMaterial = model.material;
      if (materialNumbers.exists(material)) continue;
      materialNumbers.set(material, materialList.length);
      materialList.push(material);
      if (material.texture != null && wanted.indexOf(material.texture) < 0 && wanted.length < 128) wanted.push(material.texture);
    }
    copyImages(wanted);

    var size:Int = rows(materialList.length * 4) * WIDTH * 16;
    if (materialData.length < size) materialData = Bytes.alloc(size);
    for (i in 0...materialList.length)
    {
      var material:RtxMaterial = materialList[i];
      var at:Int = i * 64;
      var power:Float = material.light;
      put(at, RtxMaterial.linear(material.red), RtxMaterial.linear(material.green), RtxMaterial.linear(material.blue),
        material.texture == null ? -1 : images.indexOf(material.texture));
      put(at + 16, RtxMaterial.linear(material.lightRed) * power, RtxMaterial.linear(material.lightGreen) * power,
        RtxMaterial.linear(material.lightBlue) * power, material.roughness);
      put(at + 32, material.metal, material.flat ? 1 : 0, material.alphaCut, 0);
      put(at + 48, material.repeatX, material.repeatY, material.offsetX, material.offsetY);
    }
    if (materialTexture == null) materialTexture = RtxGpu.texture(WIDTH, 1, Gl.RGBA32F, materialData);
    RtxGpu.gl.bindTexture(Gl.TEXTURE_2D, materialTexture);
    RtxGpu.upload(WIDTH, rows(materialList.length * 4), Gl.RGBA32F, materialData);
  }

  inline function put(at:Int, a:Float, b:Float, c:Float, d:Float):Void
  {
    materialData.setFloat(at, a);
    materialData.setFloat(at + 4, b);
    materialData.setFloat(at + 8, c);
    materialData.setFloat(at + 12, d);
  }

  /**
   * Las imágenes de los materiales, todas del mismo tamaño y en una sola textura de muchas capas: un rayo le puede pegar a cualquiera.
   */
  function copyImages(wanted:Array<RtxTexture>):Void
  {
    var gl:GlContext = RtxGpu.gl;
    var fresh:Array<Int> = [];
    for (texture in wanted)
    {
      var index:Int = images.indexOf(texture);
      if (index < 0)
      {
        // (el lugar de una que ya no se usa)
        for (i in 0...images.length)
        {
          if (wanted.indexOf(images[i]) < 0)
          {
            index = i;
            break;
          }
        }
        if (index < 0) index = images.length;
        images[index] = texture;
        versions[index] = texture.version;
        fresh.push(index);
      }
      else if (versions[index] != texture.version)
      {
        versions[index] = texture.version;
        fresh.push(index);
      }
    }
    if (imageTexture == null || images.length > room)
    {
      if (imageTexture != null) gl.deleteTexture(imageTexture);
      room = room == 0 ? 8 : room;
      while (room < images.length) room *= 2;
      imageTexture = gl.createTexture();
      gl.bindTexture(Gl.TEXTURE_2D_ARRAY, imageTexture);
      gl.texImage3D(Gl.TEXTURE_2D_ARRAY, 0, Gl.RGBA8, imageSize, imageSize, room, 0, Gl.RGBA, Gl.UNSIGNED_BYTE, null);
      gl.texParameteri(Gl.TEXTURE_2D_ARRAY, Gl.TEXTURE_MIN_FILTER, Gl.LINEAR);
      gl.texParameteri(Gl.TEXTURE_2D_ARRAY, Gl.TEXTURE_MAG_FILTER, Gl.LINEAR);
      gl.texParameteri(Gl.TEXTURE_2D_ARRAY, Gl.TEXTURE_WRAP_S, Gl.REPEAT);
      gl.texParameteri(Gl.TEXTURE_2D_ARRAY, Gl.TEXTURE_WRAP_T, Gl.REPEAT);
      gl.bindTexture(Gl.TEXTURE_2D_ARRAY, null);
      fresh = [for (i in 0...images.length) i];
    }
    if (fresh.length == 0 || !copyProgram.use()) return;
    gl.bindFramebuffer(Gl.FRAMEBUFFER, imageBuffer);
    gl.viewport(0, 0, imageSize, imageSize);
    RtxGpu.toggle(Gl.DEPTH_TEST, false);
    RtxGpu.toggle(Gl.BLEND, false);
    RtxGpu.toggle(Gl.CULL_FACE, false);
    copyProgram.float('uVoltear', 0);
    for (index in fresh)
    {
      gl.framebufferTextureLayer(Gl.FRAMEBUFFER, Gl.COLOR_ATTACHMENT0, imageTexture, 0, index);
      copyProgram.texture('tColor', 0, images[index].texture);
      RtxGpu.fullScreen();
    }
  }

  function writeObjects(models:Array<RtxModel>):Void
  {
    objects = models.length;
    var boxes:Vector<Float> = new Vector<Float>(objects * 6);
    for (i in 0...objects)
    {
      var model:RtxModel = models[i];
      worldBox(model, boxes, i * 6);
      var entry:RayMesh = meshes.get(model.mesh);
      inverse.invert(model.world);
      var at:Int = i * 64;
      for (row in 0...3)
      {
        for (c in 0...4) objectData.setFloat(at + row * 16 + c * 4, inverse.m[c * 4 + row]);
      }
      objectData.setFloat(at + 48, entry.firstNode);
      objectData.setFloat(at + 52, entry.firstNode + entry.bvh.nodeCount);
      objectData.setFloat(at + 56, model.material.alphaCut > 0 && model.material.texture != null ? 1 : 0);
      objectData.setFloat(at + 60, materialNumbers.get(model.material));
    }
    var top:RtxBvh = new RtxBvh(boxes, objects, 1);
    topCount = objects == 0 ? 0 : top.nodeCount;
    if (objects == 0 || nodeTexture == null) return;
    top.write(topData, 0, 0);
    // (el orden de las cajas de arriba es el de `top.order`: se anota qué objeto es)
    for (i in 0...top.nodeCount)
    {
      var value:Float = top.nodes[i * 8 + 7];
      if (value >= 0) topData.setFloat(i * 32 + 28, top.order[Std.int(value) >> 3] * 8 + 1);
    }
    var gl:GlContext = RtxGpu.gl;
    gl.bindTexture(Gl.TEXTURE_2D, nodeTexture);
    gl.texSubImage2D(Gl.TEXTURE_2D, 0, 0, 0, WIDTH, rows(topCount * 2), Gl.RGBA, Gl.FLOAT, RtxGpu.view(topData, true));
    if (objectTexture == null) objectTexture = RtxGpu.texture(WIDTH, 2, Gl.RGBA32F, objectData);
    else
    {
      gl.bindTexture(Gl.TEXTURE_2D, objectTexture);
      gl.texSubImage2D(Gl.TEXTURE_2D, 0, 0, 0, WIDTH, rows(objects * 4), Gl.RGBA, Gl.FLOAT, RtxGpu.view(objectData, true));
    }
  }

  /**
   * La caja de un objeto en la escena.
   */
  public static function worldBox(model:RtxModel, out:Vector<Float>, at:Int):Void
  {
    var mesh:RtxMesh = model.mesh;
    var m:Vector<Float> = model.world.m;
    for (r in 0...3)
    {
      var low:Float = m[12 + r];
      var high:Float = low;
      for (c in 0...3)
      {
        var a:Float = m[c * 4 + r] * (c == 0 ? mesh.minX : (c == 1 ? mesh.minY : mesh.minZ));
        var b:Float = m[c * 4 + r] * (c == 0 ? mesh.maxX : (c == 1 ? mesh.maxY : mesh.maxZ));
        low += a < b ? a : b;
        high += a < b ? b : a;
      }
      out[at + r] = low;
      out[at + 3 + r] = high;
    }
  }

  final spriteData:GlFloats = new GlFloats(64);

  /**
   * Le pasa la escena a un shader. Usa las unidades desde `unit`.
   */
  public function set(program:RtxProgram, unit:Int):Void
  {
    program.texture('tNodos', unit, nodeTexture);
    program.texture('tTriangulos', unit + 1, triangleTexture);
    program.texture('tVertices', unit + 2, vertexTexture);
    program.texture('tObjetos', unit + 3, objectTexture);
    program.texture('tMateriales', unit + 4, materialTexture);
    program.texture('tImagenes', unit + 5, imageTexture, Gl.TEXTURE_2D_ARRAY);
    program.int('uRaiz', 0);
    program.int('uFinal', topCount);
    program.int('uDibujos', sprites.length);
    for (i in 0...4)
    {
      var sprite:Null<RtxModel> = i < sprites.length ? sprites[i] : null;
      var texture:RtxTexture = sprite == null || sprite.material.texture == null ? RtxTexture.white() : sprite.material.texture;
      program.texture('tDibujo$i', unit + 6 + i, texture.texture);
      if (sprite == null) continue;
      var data:Bytes = sprite.mesh.vertices;
      var world:RtxMat4 = sprite.world;
      var at:Int = i * 16;
      // La esquina donde empieza la imagen, y para dónde van su ancho y su alto (puede estar girada o dada vuelta)
      var left:Float = 1e9;
      var top:Float = 1e9;
      var right:Float = -1e9;
      var bottom:Float = -1e9;
      for (k in 0...4)
      {
        var u:Float = data.getFloat(k * RtxMesh.STRIDE + 24);
        var v:Float = data.getFloat(k * RtxMesh.STRIDE + 28);
        if (u < left) left = u;
        if (u > right) right = u;
        if (v < top) top = v;
        if (v > bottom) bottom = v;
      }
      var first:Int = corner(data, left, top);
      var beside:Int = corner(data, right, top);
      var below:Int = corner(data, left, bottom);
      for (k in 0...3)
      {
        var from:Float = point(world, data, first, k);
        spriteData[at + k] = from;
        spriteData[at + 4 + k] = point(world, data, beside, k) - from;
        spriteData[at + 8 + k] = point(world, data, below, k) - from;
      }
      spriteData[at + 3] = sprite.material.flat ? 1 : 0;
      spriteData[at + 7] = sprite.material.premultiplied ? 1 : 0;
      spriteData[at + 12] = left;
      spriteData[at + 13] = top;
      spriteData[at + 14] = right - left;
      spriteData[at + 15] = bottom - top;
    }
    program.list('uDibujo[0]', spriteData);
  }

  /**
   * El vértice que tiene ese punto de la imagen.
   */
  static function corner(data:Bytes, u:Float, v:Float):Int
  {
    var best:Int = 0;
    var least:Float = 1e30;
    for (k in 0...4)
    {
      var away:Float = Math.abs(data.getFloat(k * RtxMesh.STRIDE + 24) - u) + Math.abs(data.getFloat(k * RtxMesh.STRIDE + 28) - v);
      if (away < least)
      {
        least = away;
        best = k;
      }
    }
    return best;
  }

  static function point(world:RtxMat4, data:Bytes, vertex:Int, axis:Int):Float
  {
    var at:Int = vertex * RtxMesh.STRIDE;
    return world.m[axis] * data.getFloat(at) + world.m[4 + axis] * data.getFloat(at + 4) + world.m[8 + axis] * data.getFloat(at + 8) + world.m[12 + axis];
  }

  public function dispose():Void
  {
    var gl:GlContext = RtxGpu.gl;
    for (texture in [nodeTexture, triangleTexture, vertexTexture, objectTexture, materialTexture, imageTexture])
    {
      if (texture != null) gl.deleteTexture(texture);
    }
    gl.deleteFramebuffer(imageBuffer);
  }
}

/**
 * Una forma, y dónde quedó en las texturas.
 */
private class RayMesh
{
  public var mesh:RtxMesh;
  public var version:Int;
  public var bvh:RtxBvh;
  public var firstNode:Int = 0;
  public var firstTriangle:Int = 0;
  public var firstVertex:Int = 0;

  public function new(mesh:RtxMesh)
  {
    this.mesh = mesh;
    version = mesh.version;
    var count:Int = Std.int(mesh.indexCount / 3);
    var boxes:Vector<Float> = new Vector<Float>(count * 6);
    for (i in 0...count)
    {
      for (c in 0...3)
      {
        var a:Float = mesh.vertices.getFloat(mesh.indices[i * 3] * RtxMesh.STRIDE + c * 4);
        var b:Float = mesh.vertices.getFloat(mesh.indices[i * 3 + 1] * RtxMesh.STRIDE + c * 4);
        var d:Float = mesh.vertices.getFloat(mesh.indices[i * 3 + 2] * RtxMesh.STRIDE + c * 4);
        var low:Float = a < b ? a : b;
        var high:Float = a < b ? b : a;
        boxes[i * 6 + c] = d < low ? d : low;
        boxes[i * 6 + 3 + c] = d > high ? d : high;
      }
    }
    bvh = new RtxBvh(boxes, count, 4);
  }
}
