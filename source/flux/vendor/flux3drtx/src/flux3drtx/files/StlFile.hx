package flux3drtx.files;

import flux3drtx.model.RtxMesh;
import flux3drtx.scene.RtxActor;
import flux3drtx.scene.RtxModel;
import haxe.io.Bytes;

/**
 * Los `.stl` (los de las impresoras 3D), de texto y binarios.
 */
class StlFile
{
  public static function read(data:Bytes):RtxActor
  {
    var positions:Array<Float> = [];
    var count:Int = data.length >= 84 ? data.getInt32(80) : -1;
    if (count >= 0 && data.length == 84 + count * 50)
    {
      for (i in 0...count) for (k in 0...9) positions.push(data.getFloat(84 + i * 50 + 12 + k * 4));
    }
    else
    {
      var numbers:EReg = ~/vertex\s+(\S+)\s+(\S+)\s+(\S+)/;
      for (line in data.toString().split('\n')) if (numbers.match(line)) for (i in 1...4) positions.push(Std.parseFloat(numbers.matched(i)));
    }
    if (positions.length < 9) throw 'no tiene triángulos';
    // (en los .stl, para arriba es Z)
    var i:Int = 0;
    while (i + 2 < positions.length)
    {
      var y:Float = positions[i + 1];
      positions[i + 1] = positions[i + 2];
      positions[i + 2] = -y;
      i += 3;
    }
    var actor:RtxActor = new RtxActor();
    var total:Int = Std.int(positions.length / 9) * 3;
    var model:RtxModel = new RtxModel(new RtxMesh(positions, [for (i in 0...total) i]));
    actor.add(model);
    actor.parts.push(model);
    return actor;
  }
}
