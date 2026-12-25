package flux3drtx.files;

import flux3drtx.model.RtxDeform;
import flux3drtx.model.RtxMaterial;
import flux3drtx.model.RtxMesh;
import flux3drtx.model.RtxTexture;
import flux3drtx.scene.RtxActor;
import flux3drtx.scene.RtxAnimation;
import flux3drtx.scene.RtxModel;
import flux3drtx.texture.RtxImage;
import haxe.ds.Vector;
import haxe.io.Bytes;

/**
 * Los `.md2`: los personajes de Quake 2, que también usaban muchos juegos y mods viejos. Cada cuadro de la animación es una forma.
 */
class Md2File
{
  public static function read(data:Bytes, files:String->Null<Bytes>, name:String):RtxActor
  {
    function head(i:Int):Int
      return data.getInt32(i * 4);
    if (head(1) != 8) throw 'es de otra versión de .md2';
    var skinWidth:Int = head(2);
    var skinHeight:Int = head(3);
    var frameSize:Int = head(4);
    var skins:Int = head(5);
    var points:Int = head(6);
    var triangles:Int = head(8);
    var frames:Int = head(10);
    var skinAt:Int = head(11);
    var uvAt:Int = head(12);
    var triangleAt:Int = head(13);
    var frameAt:Int = head(14);

    // un vértice por cada pareja de punto y lugar en la imagen
    var known:Map<Int, Int> = new Map();
    var from:Array<Int> = [];
    var uvs:Array<Float> = [];
    var indices:Array<Int> = [];
    for (i in 0...triangles)
    {
      for (k in [0, 2, 1])
      {
        var point:Int = data.getUInt16(triangleAt + i * 12 + k * 2);
        var uv:Int = data.getUInt16(triangleAt + i * 12 + 6 + k * 2);
        var key:Int = (point << 16) | uv;
        if (!known.exists(key))
        {
          known.set(key, from.length);
          from.push(point);
          uvs.push(data.getUInt16(uvAt + uv * 4) / skinWidth);
          uvs.push(data.getUInt16(uvAt + uv * 4 + 2) / skinHeight);
        }
        indices.push(known.get(key));
      }
    }

    var actor:RtxActor = new RtxActor();
    var all:Array<Array<Float>> = [];
    var groups:Array<{name:String, first:Int, count:Int}> = [];
    for (f in 0...frames)
    {
      var at:Int = frameAt + f * frameSize;
      var title:String = data.getString(at + 24, 16);
      var zero:Int = title.indexOf('\x00');
      if (zero >= 0) title = title.substr(0, zero);
      title = ~/_?\d+$/.replace(title, '');
      var last = groups[groups.length - 1];
      if (last == null || last.name != title) groups.push({name: title, first: f, count: 1});
      else
        last.count++;
      var place:Array<Float> = [];
      for (point in from)
      {
        var to:Int = at + 40 + point * 4;
        var x:Float = data.get(to) * data.getFloat(at) + data.getFloat(at + 12);
        var y:Float = data.get(to + 1) * data.getFloat(at + 4) + data.getFloat(at + 16);
        var z:Float = data.get(to + 2) * data.getFloat(at + 8) + data.getFloat(at + 20);
        // (en Quake, para arriba es Z y miran para X)
        place.push(y);
        place.push(z);
        place.push(x);
      }
      all.push(place);
    }

    var mesh:RtxMesh = new RtxMesh(all[0], indices, null, uvs);
    var material:RtxMaterial = new RtxMaterial('piel');
    var image:Null<RtxImage> = null;
    var names:Array<String> = [
      for (i in 0...skins)
      {
        var text:String = data.getString(skinAt + i * 64, 64);
        var zero:Int = text.indexOf('\x00');
        zero < 0 ? text : text.substr(0, zero);
      }
    ];
    names.push(~/\.[^.\/]*$/.replace(name, '.png'));
    for (option in names)
    {
      if (image == null) image = RtxModels.image(option, files);
    }
    if (image != null) material.texture = RtxTexture.from(image);
    var model:RtxModel = new RtxModel(mesh, material);
    actor.add(model);
    actor.parts.push(model);

    if (frames > 1)
    {
      var deform:RtxDeform = new RtxDeform(mesh);
      var restNormals:Array<Float> = RtxMesh.normalsOf(all[0], indices);
      for (f in 0...frames)
      {
        var normals:Array<Float> = RtxMesh.normalsOf(all[f], indices);
        var move:Vector<Float> = new Vector<Float>(all[f].length);
        var turn:Vector<Float> = new Vector<Float>(all[f].length);
        for (i in 0...move.length)
        {
          move[i] = all[f][i] - all[0][i];
          turn[i] = normals[i] - restNormals[i];
        }
        deform.shapes.push(move);
        deform.shapeNormals.push(turn);
        deform.shapeNames.push('cuadro$f');
        deform.weights.push(0);
      }
      model.deform = deform;
      for (group in groups)
      {
        var animation:RtxAnimation = new RtxAnimation(group.name);
        // (el último cuadro vuelve al primero)
        var count:Int = group.count + 1;
        var times:Vector<Float> = new Vector<Float>(count);
        var values:Vector<Float> = new Vector<Float>(count * frames);
        for (i in 0...values.length) values[i] = 0;
        for (i in 0...count)
        {
          times[i] = i / 10;
          values[i * frames + group.first + i % group.count] = 1;
        }
        animation.length = times[count - 1];
        animation.tracks.push(new RtxTrack(0, SHAPES, LINEAR, times, values, frames));
        actor.animations.push(animation);
      }
    }
    return actor;
  }
}
