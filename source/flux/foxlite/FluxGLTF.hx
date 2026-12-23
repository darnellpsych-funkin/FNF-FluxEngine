package flux.foxlite;

#if FEATURE_FOXLITE
import foxlite.mesh.FoxMesh;
import foxlite.FoxLog;
import haxe.io.Bytes;
import openfl.utils.ByteArray;

/**
 * Flux: completa un archivo glTF antes de que lo lea FoxLite, que está pensado para los que exporta Blender. Así también
 * se ven los modelos de otros programas y de internet (Sketchfab, por ejemplo), que vienen de otra forma:
 *
 * - Objetos sin nombre (o repetido): las animaciones los buscan por el nombre.
 * - Objetos con una matriz en vez de posición, giro y tamaño.
 * - Mallas sin índices, sin normales, o sin tangentes (con un mapa de normales).
 * - Datos intercalados en un mismo lugar (`byteStride`).
 * - Materiales de "specular-glossiness", los de antes.
 */
class FluxGLTF
{
  /**
   * Lo que un archivo puede exigir y no se sabe leer: el modelo no se va a ver bien (o no se va a ver).
   */
  static final UNSUPPORTED:Map<String, String> = [
    'KHR_draco_mesh_compression' => 'compresión Draco: hay que exportarlo sin comprimir',
    'EXT_meshopt_compression' => 'compresión Meshopt: hay que exportarlo sin comprimir',
    'KHR_mesh_quantization' => 'mallas cuantizadas: hay que exportarlo sin esa opción',
    'KHR_texture_basisu' => 'texturas KTX2: hay que exportarlo con PNG o JPG',
    'EXT_texture_webp' => 'texturas WebP: hay que exportarlo con PNG o JPG'
  ];

  public static function prepare(name:String, gltf:Dynamic, buffers:Array<ByteArray>):Void
  {
    for (extension in list(gltf.extensionsRequired))
    {
      var reason:Null<String> = UNSUPPORTED.get(extension);
      if (reason != null) FoxLog.warning('FoxGLTFLoader', '$name usa $reason.');
    }

    for (view in list(gltf.bufferViews))
    {
      if (view.byteOffset == null) view.byteOffset = 0;
    }
    for (accessor in list(gltf.accessors))
    {
      if (accessor.byteOffset == null) accessor.byteOffset = 0;
    }
    for (accessor in list(gltf.accessors))
      unpack(gltf, buffers, accessor);

    prepareNodes(gltf);
    for (i => animation in list(gltf.animations))
    {
      if (!Std.isOfType(animation.name, String)) animation.name = 'Animation_$i';
    }
    for (material in list(gltf.materials))
      prepareMaterial(material);
    for (mesh in list(gltf.meshes))
    {
      for (primitive in list(mesh.primitives))
        preparePrimitive(gltf, buffers, primitive);
    }
  }

  static function list(value:Dynamic):Array<Dynamic>
  {
    return Std.isOfType(value, Array) ? value : [];
  }

  //
  // Objetos
  //

  static function prepareNodes(gltf:Dynamic):Void
  {
    var used:Map<String, Bool> = [];
    for (i => node in list(gltf.nodes))
    {
      if (!Std.isOfType(node.name, String)) node.name = 'Node_$i';
      if (used.exists(node.name)) node.name = '${node.name}_$i';
      used.set(node.name, true);
      if (Std.isOfType(node.matrix, Array)) splitMatrix(node);
    }
  }

  static function splitMatrix(node:Dynamic):Void
  {
    var m:Array<Float> = [for (value in list(node.matrix)) (value : Float)];
    if (m.length < 16) return;
    var scaleX:Float = Math.sqrt(m[0] * m[0] + m[1] * m[1] + m[2] * m[2]);
    var scaleY:Float = Math.sqrt(m[4] * m[4] + m[5] * m[5] + m[6] * m[6]);
    var scaleZ:Float = Math.sqrt(m[8] * m[8] + m[9] * m[9] + m[10] * m[10]);
    // Una matriz que da vuelta el objeto (como un espejo) tiene un tamaño negativo.
    var determinant:Float = m[0] * (m[5] * m[10] - m[6] * m[9]) - m[4] * (m[1] * m[10] - m[2] * m[9]) + m[8] * (m[1] * m[6] - m[2] * m[5]);
    if (determinant < 0) scaleX = -scaleX;

    node.translation = [m[12], m[13], m[14]];
    node.scale = [scaleX, scaleY, scaleZ];
    if (scaleX == 0 || scaleY == 0 || scaleZ == 0) return;

    var m00:Float = m[0] / scaleX, m01:Float = m[4] / scaleY, m02:Float = m[8] / scaleZ;
    var m10:Float = m[1] / scaleX, m11:Float = m[5] / scaleY, m12:Float = m[9] / scaleZ;
    var m20:Float = m[2] / scaleX, m21:Float = m[6] / scaleY, m22:Float = m[10] / scaleZ;
    var trace:Float = m00 + m11 + m22;
    node.rotation = if (trace > 0)
    {
      var s:Float = Math.sqrt(trace + 1) * 2;
      [(m21 - m12) / s, (m02 - m20) / s, (m10 - m01) / s, s / 4];
    }
    else if (m00 > m11 && m00 > m22)
    {
      var s:Float = Math.sqrt(1 + m00 - m11 - m22) * 2;
      [s / 4, (m01 + m10) / s, (m02 + m20) / s, (m21 - m12) / s];
    }
    else if (m11 > m22)
    {
      var s:Float = Math.sqrt(1 + m11 - m00 - m22) * 2;
      [(m01 + m10) / s, s / 4, (m12 + m21) / s, (m02 - m20) / s];
    }
    else
    {
      var s:Float = Math.sqrt(1 + m22 - m00 - m11) * 2;
      [(m02 + m20) / s, (m12 + m21) / s, s / 4, (m10 - m01) / s];
    };
  }

  //
  // Materiales
  //

  static function prepareMaterial(material:Dynamic):Void
  {
    var old:Dynamic = material.extensions?.KHR_materials_pbrSpecularGlossiness;
    if (old == null || material.pbrMetallicRoughness != null) return;
    var glossiness:Float = old.glossinessFactor ?? 1;
    var modern:Dynamic = {metallicFactor: 0, roughnessFactor: 1 - glossiness};
    if (old.diffuseTexture != null) modern.baseColorTexture = old.diffuseTexture;
    if (old.diffuseFactor != null) modern.baseColorFactor = old.diffuseFactor;
    material.pbrMetallicRoughness = modern;
  }

  //
  // Mallas
  //

  static function preparePrimitive(gltf:Dynamic, buffers:Array<ByteArray>, primitive:Dynamic):Void
  {
    var attributes:Dynamic = primitive.attributes;
    if (attributes == null || attributes.POSITION == null) return;
    var count:Int = gltf.accessors[attributes.POSITION].count;
    var material:Dynamic = Std.isOfType(primitive.material, Int) ? list(gltf.materials)[primitive.material] : null;
    var needsNormals:Bool = attributes.NORMAL == null;
    var needsTangents:Bool = attributes.TANGENT == null && attributes.TEXCOORD_0 != null && material?.normalTexture != null;

    if (primitive.indices == null) primitive.indices = addIndices(gltf, buffers, count);
    if (!needsNormals && !needsTangents) return;

    var positions:Null<Array<Float>> = numbers(gltf, buffers, attributes.POSITION);
    var order:Null<Array<Float>> = numbers(gltf, buffers, primitive.indices);
    if (positions == null || order == null) return;
    var indices:Array<Int> = [for (index in order) Std.int(index)];

    var normals:Null<Array<Float>> = needsNormals ? normalsOf(positions, indices) : numbers(gltf, buffers, attributes.NORMAL);
    if (normals == null) return;
    if (needsNormals) attributes.NORMAL = addFloats(gltf, buffers, normals, 'VEC3', 3);

    var uvs:Null<Array<Float>> = needsTangents ? numbers(gltf, buffers, attributes.TEXCOORD_0) : null;
    if (uvs == null) return;
    var tangents:Null<Array<Float>> = FoxMesh.computeTangents(positions, uvs, normals, indices, true);
    if (tangents != null) attributes.TANGENT = addFloats(gltf, buffers, tangents, 'VEC4', 4);
  }

  /**
   * Las normales de una malla que no las trae: para dónde mira cada cara (y entre las caras que comparten un punto, el promedio).
   */
  static function normalsOf(positions:Array<Float>, indices:Array<Int>):Array<Float>
  {
    var normals:Array<Float> = [for (i in 0...positions.length) 0.0];
    for (face in 0...Std.int(indices.length / 3))
    {
      var a:Int = indices[face * 3] * 3;
      var b:Int = indices[face * 3 + 1] * 3;
      var c:Int = indices[face * 3 + 2] * 3;
      var ux:Float = positions[b] - positions[a], uy:Float = positions[b + 1] - positions[a + 1], uz:Float = positions[b + 2] - positions[a + 2];
      var vx:Float = positions[c] - positions[a], vy:Float = positions[c + 1] - positions[a + 1], vz:Float = positions[c + 2] - positions[a + 2];
      var nx:Float = uy * vz - uz * vy;
      var ny:Float = uz * vx - ux * vz;
      var nz:Float = ux * vy - uy * vx;
      for (corner in [a, b, c])
      {
        normals[corner] += nx;
        normals[corner + 1] += ny;
        normals[corner + 2] += nz;
      }
    }
    var i:Int = 0;
    while (i < normals.length)
    {
      var length:Float = Math.sqrt(normals[i] * normals[i] + normals[i + 1] * normals[i + 1] + normals[i + 2] * normals[i + 2]);
      if (length > 0)
      {
        normals[i] /= length;
        normals[i + 1] /= length;
        normals[i + 2] /= length;
      }
      else
        normals[i + 1] = 1;
      i += 3;
    }
    return normals;
  }

  //
  // Datos
  //

  static function componentSize(type:Int):Int
  {
    return switch (type)
    {
      case 5120 | 5121: 1;
      case 5122 | 5123: 2;
      default: 4;
    };
  }

  static function componentCount(type:String):Int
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
   * Separa los datos de un `accessor` que están intercalados con otros.
   */
  static function unpack(gltf:Dynamic, buffers:Array<ByteArray>, accessor:Dynamic):Void
  {
    if (accessor.bufferView == null) return;
    var view:Dynamic = list(gltf.bufferViews)[accessor.bufferView];
    var size:Int = componentSize(accessor.componentType) * componentCount(accessor.type);
    if (view == null || view.byteStride == null || view.byteStride == size) return;
    var source:Null<ByteArray> = buffers[view.buffer];
    if (source == null) return;

    var stride:Int = view.byteStride;
    var start:Int = view.byteOffset + accessor.byteOffset;
    var count:Int = accessor.count;
    var from:Bytes = source;
    var bytes:Bytes = Bytes.alloc(count * size);
    for (i in 0...count)
    {
      if (start + i * stride + size > from.length) break;
      bytes.blit(i * size, from, start + i * stride, size);
    }
    accessor.bufferView = addView(gltf, buffers, bytes);
    accessor.byteOffset = 0;
  }

  static function addView(gltf:Dynamic, buffers:Array<ByteArray>, bytes:Bytes):Int
  {
    buffers.push(ByteArray.fromBytes(bytes));
    return list(gltf.bufferViews).push({buffer: buffers.length - 1, byteOffset: 0, byteLength: bytes.length}) - 1;
  }

  static function addFloats(gltf:Dynamic, buffers:Array<ByteArray>, values:Array<Float>, type:String, components:Int):Int
  {
    var bytes:Bytes = Bytes.alloc(values.length * 4);
    for (i => value in values)
      bytes.setFloat(i * 4, value);
    return list(gltf.accessors).push({
      bufferView: addView(gltf, buffers, bytes),
      byteOffset: 0,
      componentType: 5126,
      count: Std.int(values.length / components),
      type: type
    }) - 1;
  }

  static function addIndices(gltf:Dynamic, buffers:Array<ByteArray>, count:Int):Int
  {
    var big:Bool = count > 65535;
    var bytes:Bytes = Bytes.alloc(count * (big ? 4 : 2));
    for (i in 0...count)
    {
      if (big) bytes.setInt32(i * 4, i);
      else
        bytes.setUInt16(i * 2, i);
    }
    return list(gltf.accessors).push({
      bufferView: addView(gltf, buffers, bytes),
      byteOffset: 0,
      componentType: big ? 5125 : 5123,
      count: count,
      type: 'SCALAR'
    }) - 1;
  }

  /**
   * Los números de un `accessor` (ya desintercalado).
   */
  static function numbers(gltf:Dynamic, buffers:Array<ByteArray>, index:Int):Null<Array<Float>>
  {
    var accessor:Dynamic = gltf.accessors[index];
    if (accessor == null || accessor.bufferView == null) return null;
    var view:Dynamic = gltf.bufferViews[accessor.bufferView];
    var source:Null<ByteArray> = buffers[view.buffer];
    if (source == null) return null;
    var bytes:Bytes = source;
    var type:Int = accessor.componentType;
    var size:Int = componentSize(type);
    var start:Int = view.byteOffset + accessor.byteOffset;
    var count:Int = accessor.count;
    var total:Int = count * componentCount(accessor.type);
    if (start + total * size > bytes.length) return null;
    var normalized:Bool = accessor.normalized == true;
    return [
      for (i in 0...total)
      {
        var at:Int = start + i * size;
        switch (type)
        {
          case 5120:
            var value:Int = bytes.get(at);
            if (value > 127) value -= 256;
            normalized ? Math.max(value / 127, -1) : value;
          case 5121: normalized ? bytes.get(at) / 255 : bytes.get(at);
          case 5122:
            var value:Int = bytes.getUInt16(at);
            if (value > 32767) value -= 65536;
            normalized ? Math.max(value / 32767, -1) : value;
          case 5123: normalized ? bytes.getUInt16(at) / 65535 : bytes.getUInt16(at);
          case 5125: bytes.getInt32(at);
          default: bytes.getFloat(at);
        }
      }
    ];
  }
}
#end
