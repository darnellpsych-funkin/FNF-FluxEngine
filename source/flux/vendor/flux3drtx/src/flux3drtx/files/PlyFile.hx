package flux3drtx.files;

import flux3drtx.model.RtxMesh;
import flux3drtx.scene.RtxActor;
import flux3drtx.scene.RtxModel;
import haxe.io.Bytes;

/**
 * Los `.ply`, de texto y binarios, con sus colores.
 */
class PlyFile
{
  public static function read(data:Bytes):RtxActor
  {
    var end:Int = 0;
    var head:String = '';
    // la cabeza termina en una línea que dice `end_header`
    while (end < data.length && end < 65536)
    {
      if (data.get(end) == 10 && StringTools.endsWith(StringTools.rtrim(head = data.getString(0, end)), 'end_header')) break;
      end++;
    }
    end++;
    var format:String = 'ascii';
    var elements:Array<PlyElement> = [];
    for (line in head.split('\n'))
    {
      var words:Array<String> = StringTools.trim(line).split(' ');
      switch (words[0])
      {
        case 'format':
          format = words[1];
        case 'element':
          elements.push({name: words[1], count: Std.parseInt(words[2]), fields: []});
        case 'property':
          var list:Bool = words[1] == 'list';
          elements[elements.length - 1].fields.push({name: words[words.length - 1], type: words[list ? 3 : 1], counter: list ? words[2] : null});
      }
    }
    var ascii:Bool = format == 'ascii';
    var words:Array<String> = ascii ? ~/\s+/g.split(data.getString(end, data.length - end)) : [];
    var word:Int = 0;
    var at:Int = end;
    var big:Bool = format == 'binary_big_endian';
    function next(type:String):Float
    {
      if (ascii) return Std.parseFloat(words[word++]);
      var size:Int = switch (type)
      {
        case 'char' | 'int8' | 'uchar' | 'uint8': 1;
        case 'short' | 'int16' | 'ushort' | 'uint16': 2;
        case 'double' | 'float64': 8;
        default: 4;
      };
      var bytes:Bytes = data;
      var from:Int = at;
      if (big && size > 1)
      {
        bytes = Bytes.alloc(size);
        for (i in 0...size) bytes.set(i, data.get(at + size - 1 - i));
        from = 0;
      }
      at += size;
      return switch (type)
      {
        case 'char' | 'int8': bytes.get(from) > 127 ? bytes.get(from) - 256 : bytes.get(from);
        case 'uchar' | 'uint8': bytes.get(from);
        case 'short' | 'int16': bytes.getUInt16(from) > 32767 ? bytes.getUInt16(from) - 65536 : bytes.getUInt16(from);
        case 'ushort' | 'uint16': bytes.getUInt16(from);
        case 'int' | 'int32' | 'uint' | 'uint32': bytes.getInt32(from);
        case 'double' | 'float64': bytes.getDouble(from);
        default: bytes.getFloat(from);
      };
    }

    var positions:Array<Float> = [];
    var normals:Array<Float> = [];
    var colors:Array<Float> = [];
    var uvs:Array<Float> = [];
    var indices:Array<Int> = [];
    if (ascii && words[0] == '') word = 1;
    for (element in elements)
    {
      for (i in 0...element.count)
      {
        var values:Map<String, Float> = new Map();
        for (field in element.fields)
        {
          if (field.counter == null)
          {
            var value:Float = next(field.type);
            values.set(field.name, StringTools.startsWith(field.type, 'u') || field.type == 'int' ? value / 255 : value);
            continue;
          }
          var corners:Array<Float> = [for (k in 0...Std.int(next(field.counter))) next(field.type)];
          if (element.name == 'face' && StringTools.startsWith(field.name, 'vertex_ind'))
          {
            for (k in 1...corners.length - 1) for (c in [0, k, k + 1]) indices.push(Std.int(corners[c]));
          }
        }
        if (element.name != 'vertex') continue;
        for (name in ['x', 'y', 'z']) positions.push(values.get(name));
        if (values.exists('nx')) for (name in ['nx', 'ny', 'nz']) normals.push(values.get(name));
        if (values.exists('red')) for (name in ['red', 'green', 'blue']) colors.push(values.get(name));
        if (values.exists('red')) colors.push(values.exists('alpha') ? values.get('alpha') : 1);
        var u:String = values.exists('s') ? 's' : (values.exists('u') ? 'u' : 'texture_u');
        var v:String = values.exists('s') ? 't' : (values.exists('u') ? 'v' : 'texture_v');
        if (values.exists(u))
        {
          uvs.push(values.get(u));
          uvs.push(1 - values.get(v));
        }
      }
    }
    if (indices.length < 3) throw 'no tiene triángulos';
    var actor:RtxActor = new RtxActor();
    var model:RtxModel = new RtxModel(new RtxMesh(positions, indices, normals.length == 0 ? null : normals, uvs.length == 0 ? null : uvs, colors.length == 0 ? null : colors));
    actor.add(model);
    actor.parts.push(model);
    return actor;
  }
}

private typedef PlyElement =
{
  var name:String;
  var count:Int;
  var fields:Array<{name:String, type:String, counter:Null<String>}>;
}
