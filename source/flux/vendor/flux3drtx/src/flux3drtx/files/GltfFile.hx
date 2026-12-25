package flux3drtx.files;

import flux3drtx.gl.RtxGpu;
import flux3drtx.math.RtxMat4;
import flux3drtx.model.RtxDeform;
import flux3drtx.model.RtxMaterial;
import flux3drtx.model.RtxMesh;
import flux3drtx.model.RtxTexture;
import flux3drtx.scene.RtxActor;
import flux3drtx.scene.RtxAnimation;
import flux3drtx.scene.RtxCamera;
import flux3drtx.scene.RtxLight;
import flux3drtx.scene.RtxModel;
import flux3drtx.scene.RtxNode;
import flux3drtx.texture.RtxImage;
import flux3drtx.texture.RtxTextures;
import haxe.ds.Vector;
import haxe.io.Bytes;

/**
 * Los `.glb` y `.gltf`: el formato que mejor exporta Blender. Se leen las formas, los materiales, los huesos, las animaciones, las formas
 * de la cara (`shape keys`), las cámaras y las luces.
 */
class GltfFile
{
  static inline final BYTE:Int = 5120;
  static inline final UBYTE:Int = 5121;
  static inline final SHORT:Int = 5122;
  static inline final USHORT:Int = 5123;
  static inline final UINT:Int = 5125;

  var files:String->Null<Bytes>;
  var json:Dynamic;
  var chunk:Null<Bytes> = null;
  var buffers:Array<Null<Bytes>> = [];
  var textures:Map<String, Null<RtxTexture>> = new Map();
  var materials:Map<Int, RtxMaterial> = new Map();
  var actor:RtxActor;
  var skinned:Array<{model:RtxModel, skin:Int}> = [];

  public function new(files:String->Null<Bytes>)
    this.files = files;

  public function binary(data:Bytes):RtxActor
  {
    var at:Int = 12;
    var text:String = null;
    while (at + 8 <= data.length)
    {
      var length:Int = data.getInt32(at);
      var kind:Int = data.getInt32(at + 4);
      if (length < 0 || at + 8 + length > data.length) break;
      if (kind == 0x4E4F534A) text = data.getString(at + 8, length);
      else if (kind == 0x004E4942 && chunk == null) chunk = data.sub(at + 8, length);
      at += 8 + length;
    }
    if (text == null) throw 'al .glb le falta su descripción';
    return this.text(text);
  }

  public function text(text:String):RtxActor
  {
    json = haxe.Json.parse(text);
    var needed:Array<String> = list(json, 'extensionsRequired');
    for (name in needed)
    {
      if (name == 'KHR_draco_mesh_compression') throw 'está comprimido con Draco: en Blender, al exportar, saca la marca de "Compression"';
      if (name == 'EXT_meshopt_compression') throw 'está comprimido con meshopt: hay que exportarlo sin comprimir';
    }
    actor = new RtxActor();
    var nodes:Array<Dynamic> = list(json, 'nodes');
    for (i in 0...nodes.length) actor.parts.push(makeNode(nodes[i]));
    for (i in 0...nodes.length)
    {
      var children:Array<Int> = list(nodes[i], 'children');
      for (child in children) actor.parts[i].add(actor.parts[child]);
    }
    var scenes:Array<Dynamic> = list(json, 'scenes');
    var scene:Dynamic = scenes[number(json, 'scene', 0)];
    var roots:Array<Int> = scene == null ? [for (i in 0...nodes.length) if (actor.parts[i].parent == null) i] : list(scene, 'nodes');
    for (root in roots) actor.add(actor.parts[root]);
    for (pair in skinned) bones(pair.model, pair.skin);
    readAnimations();
    return actor;
  }

  static function list<T>(from:Dynamic, field:String):Array<T>
  {
    var value:Dynamic = from == null ? null : Reflect.field(from, field);
    return value == null ? [] : value;
  }

  /**
   * El que tiene ese número en una de las listas del archivo.
   */
  function item(field:String, index:Int):Dynamic
  {
    var all:Array<Dynamic> = list(json, field);
    return index < 0 ? null : all[index];
  }

  static function number(from:Dynamic, field:String, normal:Int):Int
  {
    var value:Dynamic = from == null ? null : Reflect.field(from, field);
    return value == null ? normal : Std.int(value);
  }

  static function float(from:Dynamic, field:String, normal:Float):Float
  {
    var value:Dynamic = from == null ? null : Reflect.field(from, field);
    return value == null ? normal : value;
  }

  static function extension(from:Dynamic, name:String):Dynamic
  {
    var all:Dynamic = from == null ? null : Reflect.field(from, 'extensions');
    return all == null ? null : Reflect.field(all, name);
  }

  //
  // Los datos
  //

  function buffer(index:Int):Bytes
  {
    if (buffers[index] != null) return buffers[index];
    var uri:Null<String> = Reflect.field(item('buffers', index), 'uri');
    var data:Null<Bytes> = uri == null ? chunk : open(uri);
    if (data == null) throw uri == null ? 'le faltan los datos' : 'falta el archivo "$uri" al lado del modelo';
    buffers[index] = data;
    return data;
  }

  function open(uri:String):Null<Bytes>
  {
    if (StringTools.startsWith(uri, 'data:'))
    {
      var text:String = StringTools.replace(uri.substr(uri.indexOf(',') + 1), '=', '');
      return haxe.crypto.Base64.decode(text, false);
    }
    return files(StringTools.urlDecode(uri));
  }

  static function parts(type:String):Int
  {
    return switch (type)
    {
      case 'VEC2': 2;
      case 'VEC3': 3;
      case 'VEC4' | 'MAT2': 4;
      case 'MAT3': 9;
      case 'MAT4': 16;
      default: 1;
    };
  }

  /**
   * Los números de un `accessor`, uno atrás del otro.
   */
  function numbers(index:Int):Vector<Float>
  {
    var accessor:Dynamic = item('accessors', index);
    var count:Int = accessor.count;
    var size:Int = parts(accessor.type);
    var out:Vector<Float> = new Vector<Float>(count * size);
    var kind:Int = accessor.componentType;
    var normalized:Bool = accessor.normalized == true;
    if (accessor.bufferView == null) for (i in 0...out.length) out[i] = 0;
    else
      copy(accessor.bufferView, number(accessor, 'byteOffset', 0), kind, normalized, size, count, function(i, c, value) out[i * size + c] = value);
    var sparse:Dynamic = accessor.sparse;
    if (sparse != null)
    {
      // (solo dice los que cambian)
      var places:Vector<Int> = new Vector<Int>(sparse.count);
      copy(sparse.indices.bufferView, number(sparse.indices, 'byteOffset', 0), sparse.indices.componentType, false, 1, sparse.count,
        function(i, c, value) places[i] = Std.int(value));
      copy(sparse.values.bufferView, number(sparse.values, 'byteOffset', 0), kind, normalized, size, sparse.count,
        function(i, c, value) out[places[i] * size + c] = value);
    }
    return out;
  }

  function copy(view:Int, offset:Int, kind:Int, normalized:Bool, size:Int, count:Int, put:Int->Int->Float->Void):Void
  {
    var from:Dynamic = item('bufferViews', view);
    var data:Bytes = buffer(from.buffer);
    var bytes:Int = kind == BYTE || kind == UBYTE ? 1 : (kind == SHORT || kind == USHORT ? 2 : 4);
    var stride:Int = number(from, 'byteStride', bytes * size);
    var start:Int = number(from, 'byteOffset', 0) + offset;
    if (start + stride * (count - 1) + bytes * size > data.length) throw 'está cortado';
    for (i in 0...count)
    {
      var at:Int = start + i * stride;
      for (c in 0...size)
      {
        var value:Float = switch (kind)
        {
          case BYTE:
            var v:Int = data.get(at + c);
            if (v > 127) v -= 256;
            normalized ? Math.max(v / 127, -1) : v;
          case UBYTE:
            normalized ? data.get(at + c) / 255 : data.get(at + c);
          case SHORT:
            var v:Int = data.getUInt16(at + c * 2);
            if (v > 32767) v -= 65536;
            normalized ? Math.max(v / 32767, -1) : v;
          case USHORT:
            normalized ? data.getUInt16(at + c * 2) / 65535 : data.getUInt16(at + c * 2);
          case UINT:
            data.getInt32(at + c * 4);
          default:
            data.getFloat(at + c * 4);
        };
        put(i, c, value);
      }
    }
  }

  //
  // Las partes
  //

  function makeNode(from:Dynamic):RtxNode
  {
    var node:RtxNode = null;
    var camera:Dynamic = from.camera == null ? null : item('cameras', from.camera);
    var light:Dynamic = extension(from, 'KHR_lights_punctual');
    if (from.mesh != null) node = makeModel(item('meshes', from.mesh), from);
    else if (camera != null)
    {
      var eyes:RtxCamera = new RtxCamera();
      if (camera.perspective != null)
      {
        eyes.fov = float(camera.perspective, 'yfov', 1) * 180 / Math.PI;
        eyes.near = float(camera.perspective, 'znear', 0.1);
        eyes.far = float(camera.perspective, 'zfar', 200);
      }
      actor.cameras.push(eyes);
      node = eyes;
    }
    else if (light != null)
    {
      var lamps:Array<Dynamic> = list(extension(json, 'KHR_lights_punctual'), 'lights');
      var lamp:Null<RtxLight> = makeLight(lamps[light.light]);
      if (lamp != null)
      {
        actor.lights.push(lamp);
        node = lamp;
      }
    }
    if (node == null) node = new RtxNode();
    node.name = from.name == null ? '' : from.name;

    if (from.matrix != null) split(node, from.matrix);
    else
    {
      var move:Array<Float> = from.translation;
      var turn:Array<Float> = from.rotation;
      var scale:Array<Float> = from.scale;
      if (move != null) node.setPosition(move[0], move[1], move[2]);
      if (scale != null) node.setScale(scale[0], scale[1], scale[2]);
      if (turn != null)
      {
        node.turnX = turn[0];
        node.turnY = turn[1];
        node.turnZ = turn[2];
        node.turnW = turn[3];
      }
    }
    return node;
  }

  /**
   * De una matriz al lugar, el giro y el tamaño.
   */
  static function split(node:RtxNode, m:Array<Float>):Void
  {
    node.setPosition(m[12], m[13], m[14]);
    var sx:Float = Math.sqrt(m[0] * m[0] + m[1] * m[1] + m[2] * m[2]);
    var sy:Float = Math.sqrt(m[4] * m[4] + m[5] * m[5] + m[6] * m[6]);
    var sz:Float = Math.sqrt(m[8] * m[8] + m[9] * m[9] + m[10] * m[10]);
    if (m[0] * (m[5] * m[10] - m[6] * m[9]) - m[4] * (m[1] * m[10] - m[2] * m[9]) + m[8] * (m[1] * m[6] - m[2] * m[5]) < 0) sx = -sx;
    node.setScale(sx, sy, sz);
    if (sx == 0 || sy == 0 || sz == 0) return;
    var a:Float = m[0] / sx;
    var b:Float = m[5] / sy;
    var c:Float = m[10] / sz;
    var xy:Float = m[1] / sx;
    var xz:Float = m[2] / sx;
    var yx:Float = m[4] / sy;
    var yz:Float = m[6] / sy;
    var zx:Float = m[8] / sz;
    var zy:Float = m[9] / sz;
    if (a + b + c > 0)
    {
      var s:Float = Math.sqrt(a + b + c + 1) * 2;
      node.turnW = s / 4;
      node.turnX = (yz - zy) / s;
      node.turnY = (zx - xz) / s;
      node.turnZ = (xy - yx) / s;
    }
    else if (a > b && a > c)
    {
      var s:Float = Math.sqrt(1 + a - b - c) * 2;
      node.turnW = (yz - zy) / s;
      node.turnX = s / 4;
      node.turnY = (yx + xy) / s;
      node.turnZ = (zx + xz) / s;
    }
    else if (b > c)
    {
      var s:Float = Math.sqrt(1 + b - a - c) * 2;
      node.turnW = (zx - xz) / s;
      node.turnX = (yx + xy) / s;
      node.turnY = s / 4;
      node.turnZ = (zy + yz) / s;
    }
    else
    {
      var s:Float = Math.sqrt(1 + c - a - b) * 2;
      node.turnW = (xy - yx) / s;
      node.turnX = (zx + xz) / s;
      node.turnY = (zy + yz) / s;
      node.turnZ = s / 4;
    }
  }

  function makeLight(from:Dynamic):Null<RtxLight>
  {
    if (from == null || from.type == 'directional') return null; // (el sol es uno solo, y se pone en la escena)
    var light:RtxLight = new RtxLight();
    var color:Array<Float> = from.color;
    if (color != null)
    {
      light.red = gamma(color[0]);
      light.green = gamma(color[1]);
      light.blue = gamma(color[2]);
    }
    // Blender guarda la luz en candelas (683 por cada vatio) o en vatios sueltos: por el tamaño se nota cuál es
    var power:Float = float(from, 'intensity', 1) / Math.PI;
    if (power > 150) power /= 683;
    light.power = power;
    light.range = float(from, 'range', Math.min(60, Math.sqrt(power / 0.01)));
    if (from.type == 'spot')
    {
      var outer:Float = float(from.spot, 'outerConeAngle', Math.PI / 4);
      light.spot = true;
      light.angle = outer * 360 / Math.PI;
      light.softEdge = outer <= 0 ? 0 : 1 - float(from.spot, 'innerConeAngle', 0) / outer;
    }
    return light;
  }

  /**
   * Un color de los de verdad ("lineal") a como se ve en la pantalla.
   */
  static inline function gamma(value:Float):Float
    return value <= 0 ? 0 : Math.pow(value, 1 / 2.2);

  function makeModel(mesh:Dynamic, node:Dynamic):RtxNode
  {
    var models:Array<RtxModel> = [];
    var weights:Array<Float> = node.weights == null ? mesh.weights : node.weights;
    var names:Array<String> = mesh.extras == null ? null : mesh.extras.targetNames;
    var primitives:Array<Dynamic> = list(mesh, 'primitives');
    for (part in primitives)
    {
      var model:Null<RtxModel> = makePart(part, weights, names, node.skin != null);
      if (model == null) continue;
      if (node.skin != null) skinned.push({model: model, skin: node.skin});
      models.push(model);
    }
    if (models.length == 1) return models[0];
    var group:RtxNode = new RtxNode();
    for (i in 0...models.length)
    {
      models[i].name = models[i].material.name;
      group.add(models[i]);
    }
    return group;
  }

  function makePart(part:Dynamic, weights:Null<Array<Float>>, names:Null<Array<String>>, bones:Bool):Null<RtxModel>
  {
    var data:Dynamic = part.attributes;
    var mode:Int = number(part, 'mode', 4);
    if (data == null || data.POSITION == null || mode < 4) return null;
    var positions:Array<Float> = numbers(data.POSITION).toArray();
    var count:Int = Std.int(positions.length / 3);
    var indices:Array<Int> = part.indices == null ? [for (i in 0...count) i] : [for (value in numbers(part.indices)) Std.int(value)];
    if (mode == 5)
    {
      var strip:Array<Int> = indices;
      indices = [];
      for (i in 0...strip.length - 2) for (k in (i & 1 == 0 ? [0, 1, 2] : [1, 0, 2])) indices.push(strip[i + k]);
    }
    else if (mode == 6)
    {
      var fan:Array<Int> = indices;
      indices = [];
      for (i in 1...fan.length - 1) for (k in [0, i, i + 1]) indices.push(fan[k]);
    }
    var normals:Null<Array<Float>> = data.NORMAL == null ? null : numbers(data.NORMAL).toArray();
    var uvs:Null<Array<Float>> = data.TEXCOORD_0 == null ? null : numbers(data.TEXCOORD_0).toArray();
    var colors:Null<Array<Float>> = null;
    if (data.COLOR_0 != null)
    {
      var from:Vector<Float> = numbers(data.COLOR_0);
      var size:Int = Std.int(from.length / count);
      colors = [];
      for (i in 0...count)
      {
        for (c in 0...3) colors.push(gamma(from[i * size + c]));
        colors.push(size > 3 ? from[i * size + 3] : 1);
      }
    }
    // Si no trae para dónde mira cada vértice, los triángulos son planos y no comparten vértices
    var loose:Null<Array<Int>> = null;
    if (normals == null)
    {
      loose = indices;
      positions = apart(positions, 3, loose);
      if (uvs != null) uvs = apart(uvs, 2, loose);
      if (colors != null) colors = apart(colors, 4, loose);
      count = loose.length;
      indices = [for (i in 0...count) i];
    }
    var mesh:RtxMesh = new RtxMesh(positions, indices, normals, uvs, colors);
    var model:RtxModel = new RtxModel(mesh, material(number(part, 'material', -1)));
    var targets:Array<Dynamic> = list(part, 'targets');
    if (targets.length > 0 || (bones && data.JOINTS_0 != null && data.WEIGHTS_0 != null))
    {
      var deform:RtxDeform = new RtxDeform(mesh);
      for (i in 0...targets.length)
      {
        if (targets[i].POSITION == null) continue;
        deform.shapes.push(maybeApart(numbers(targets[i].POSITION), 3, loose));
        deform.shapeNormals.push(targets[i].NORMAL == null ? null : maybeApart(numbers(targets[i].NORMAL), 3, loose));
        deform.shapeNames.push(names == null || names[i] == null ? '$i' : names[i]);
        deform.weights.push(weights == null || i >= weights.length ? 0 : weights[i]);
      }
      if (bones && data.JOINTS_0 != null && data.WEIGHTS_0 != null)
      {
        var from:Vector<Float> = maybeApart(numbers(data.JOINTS_0), 4, loose);
        deform.jointOf = new Vector<Int>(from.length);
        for (i in 0...from.length) deform.jointOf[i] = Std.int(from[i]);
        deform.weightOf = maybeApart(numbers(data.WEIGHTS_0), 4, loose);
        for (i in 0...count)
        {
          var sum:Float = 0;
          for (k in 0...4) sum += deform.weightOf[i * 4 + k];
          if (sum > 0) for (k in 0...4) deform.weightOf[i * 4 + k] /= sum;
        }
      }
      model.deform = deform;
    }
    return model;
  }

  /**
   * Los datos de cada vértice, repetidos para que cada triángulo tenga los suyos.
   */
  static function apart(values:Array<Float>, size:Int, indices:Array<Int>):Array<Float>
    return [for (index in indices) for (c in 0...size) values[index * size + c]];

  static function maybeApart(values:Vector<Float>, size:Int, indices:Null<Array<Int>>):Vector<Float>
    return indices == null ? values : Vector.fromArrayCopy(apart(values.toArray(), size, indices));

  function bones(model:RtxModel, index:Int):Void
  {
    var skin:Dynamic = item('skins', index);
    var deform:Null<RtxDeform> = model.deform;
    if (skin == null || deform == null || deform.jointOf == null) return;
    var joints:Array<Int> = skin.joints;
    deform.joints = [for (joint in joints) actor.parts[joint]];
    var from:Null<Vector<Float>> = skin.inverseBindMatrices == null ? null : numbers(skin.inverseBindMatrices);
    deform.bind = [
      for (i in 0...joints.length)
      {
        var matrix:RtxMat4 = new RtxMat4();
        if (from != null) for (c in 0...16) matrix.m[c] = from[i * 16 + c];
        matrix;
      }
    ];
  }

  //
  // Los materiales
  //

  function material(index:Int):RtxMaterial
  {
    if (materials.exists(index)) return materials.get(index);
    var result:RtxMaterial = new RtxMaterial();
    materials.set(index, result);
    var from:Dynamic = item('materials', index);
    if (from == null) return result;
    result.name = from.name == null ? '' : from.name;
    var base:Dynamic = from.pbrMetallicRoughness;
    var old:Dynamic = extension(from, 'KHR_materials_pbrSpecularGlossiness');
    var color:Array<Float> = base == null ? null : base.baseColorFactor;
    if (old != null) color = old.diffuseFactor;
    if (color != null)
    {
      result.red = gamma(color[0]);
      result.green = gamma(color[1]);
      result.blue = gamma(color[2]);
      result.alpha = color[3];
    }
    var picture:Dynamic = old != null ? old.diffuseTexture : (base == null ? null : base.baseColorTexture);
    result.texture = texture(picture);
    result.roughness = old != null ? 1 - float(old, 'glossinessFactor', 1) : float(base, 'roughnessFactor', 1);
    result.metal = old != null ? 0 : float(base, 'metallicFactor', 1);
    if (base != null) result.surfaceMap = texture(base.metallicRoughnessTexture);
    var place:Dynamic = extension(picture, 'KHR_texture_transform');
    if (place != null)
    {
      if (place.scale != null)
      {
        result.repeatX = place.scale[0];
        result.repeatY = place.scale[1];
      }
      if (place.offset != null)
      {
        result.offsetX = place.offset[0];
        result.offsetY = place.offset[1];
      }
    }
    result.normalMap = texture(from.normalTexture);
    result.normalStrength = float(from.normalTexture, 'scale', 1);
    var light:Array<Float> = from.emissiveFactor;
    if (light != null && light[0] + light[1] + light[2] > 0)
    {
      result.lightRed = gamma(light[0]);
      result.lightGreen = gamma(light[1]);
      result.lightBlue = gamma(light[2]);
      result.light = float(extension(from, 'KHR_materials_emissive_strength'), 'emissiveStrength', 1);
      result.lightMap = texture(from.emissiveTexture);
    }
    if (extension(from, 'KHR_materials_unlit') != null) result.flat = true;
    // un vidrio
    var glass:Float = float(extension(from, 'KHR_materials_transmission'), 'transmissionFactor', 0);
    if (glass > 0)
    {
      result.alpha *= 1 - glass * 0.85;
      result.blend = MIX;
    }
    if (from.alphaMode == 'BLEND') result.blend = MIX;
    else if (from.alphaMode == 'MASK') result.alphaCut = float(from, 'alphaCutoff', 0.5);
    result.doubleSided = from.doubleSided == true;
    return result;
  }

  function texture(from:Dynamic):Null<RtxTexture>
  {
    if (from == null) return null;
    var info:Dynamic = item('textures', from.index);
    if (info == null) return null;
    // las que están comprimidas para la placa de video van en una extensión, con la común por las dudas
    var sources:Array<Null<Int>> = [];
    for (name in ['MSFT_texture_dds', 'KHR_texture_basisu', 'EXT_texture_webp', 'EXT_texture_avif'])
    {
      var other:Dynamic = extension(info, name);
      if (other != null) sources.push(other.source);
    }
    sources.push(info.source);
    var sampler:Dynamic = info.sampler == null ? null : item('samplers', info.sampler);
    var smooth:Bool = number(sampler, 'magFilter', 9729) != 9728;
    var repeat:Bool = number(sampler, 'wrapS', 10497) != 33071;
    for (source in sources)
    {
      if (source == null) continue;
      var key:String = '$source $smooth $repeat';
      if (textures.exists(key) && textures.get(key) != null) return textures.get(key);
      var image:Null<RtxImage> = picture(item('images', source));
      if (image == null) continue;
      var made:RtxTexture = RtxTexture.from(image, repeat, smooth);
      textures.set(key, made);
      return made;
    }
    return null;
  }

  function picture(from:Dynamic):Null<RtxImage>
  {
    if (from == null) return null;
    if (from.bufferView != null)
    {
      var view:Dynamic = item('bufferViews', from.bufferView);
      var data:Bytes = buffer(view.buffer).sub(number(view, 'byteOffset', 0), view.byteLength);
      var image:Null<RtxImage> = RtxTextures.read(data);
      if (image == null) RtxGpu.warn('El modelo tiene una imagen que no se puede leer (${from.mimeType}).');
      return image;
    }
    if (from.uri == null) return null;
    if (StringTools.startsWith(from.uri, 'data:')) return RtxTextures.read(open(from.uri));
    return RtxModels.image(StringTools.urlDecode(from.uri), files);
  }

  //
  // Las animaciones
  //

  function readAnimations():Void
  {
    var count:Int = 0;
    var animations:Array<Dynamic> = list(json, 'animations');
    for (from in animations)
    {
      var animation:RtxAnimation = new RtxAnimation(from.name == null ? 'animacion${++count}' : from.name);
      var samplers:Array<Dynamic> = list(from, 'samplers');
      var channels:Array<Dynamic> = list(from, 'channels');
      for (channel in channels)
      {
        var target:Dynamic = channel.target;
        if (target == null || target.node == null) continue;
        var sampler:Dynamic = samplers[channel.sampler];
        var kind:RtxTrackKind = switch (target.path)
        {
          case 'translation': MOVE;
          case 'rotation': TURN;
          case 'scale': SCALE;
          default: SHAPES;
        };
        var style:RtxTrackStyle = sampler.interpolation == 'STEP' ? STEP : (sampler.interpolation == 'CUBICSPLINE' ? CURVE : LINEAR);
        var times:Vector<Float> = numbers(sampler.input);
        var values:Vector<Float> = numbers(sampler.output);
        if (times.length == 0) continue;
        var size:Int = Std.int(values.length / times.length / (style == CURVE ? 3 : 1));
        animation.tracks.push(new RtxTrack(target.node, kind, style, times, values, size));
        if (times[times.length - 1] > animation.length) animation.length = times[times.length - 1];
      }
      if (animation.tracks.length > 0) actor.animations.push(animation);
    }
  }
}
