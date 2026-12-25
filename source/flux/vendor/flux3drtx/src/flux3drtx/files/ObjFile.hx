package flux3drtx.files;

import flux3drtx.model.RtxMaterial;
import flux3drtx.model.RtxMesh;
import flux3drtx.model.RtxTexture;
import flux3drtx.scene.RtxActor;
import flux3drtx.scene.RtxModel;
import flux3drtx.texture.RtxImage;
import haxe.io.Bytes;

/**
 * Los `.obj`, con sus materiales en un `.mtl`.
 */
class ObjFile
{
  public static function read(text:String, files:String->Null<Bytes>):RtxActor
  {
    var actor:RtxActor = new RtxActor();
    var positions:Array<Float> = [];
    var colors:Array<Float> = [];
    var normals:Array<Float> = [];
    var uvs:Array<Float> = [];
    var materials:Map<String, RtxMaterial> = new Map();
    var parts:Array<ObjPart> = [];
    var part:ObjPart = null;
    var object:String = '';
    var material:String = '';
    var hasColors:Bool = false;

    for (line in lines(text))
    {
      var words:Array<String> = split(line);
      switch (words[0])
      {
        case 'v':
          for (i in 1...4) positions.push(number(words[i]));
          for (i in 4...7) colors.push(words.length >= 7 ? number(words[i]) : 1);
          if (words.length >= 7) hasColors = true;
        case 'vn':
          for (i in 1...4) normals.push(number(words[i]));
        case 'vt':
          uvs.push(number(words[1]));
          uvs.push(1 - number(words[2])); // (los .obj empiezan por abajo)
        case 'o' | 'g':
          object = words.slice(1).join(' ');
          part = null;
        case 'usemtl':
          material = words.slice(1).join(' ');
          part = null;
        case 'mtllib':
          var data:Null<Bytes> = files(StringTools.trim(line.substr(6)));
          if (data != null) readMaterials(data.toString(), files, materials);
        case 'f':
          if (part == null)
          {
            for (other in parts) if (other.name == object && other.material == material) part = other;
            if (part == null) parts.push(part = new ObjPart(object, material));
          }
          var corners:Array<Int> = [];
          for (i in 1...words.length)
          {
            var place:Array<String> = words[i].split('/');
            corners.push(part.vertex(index(place[0], Std.int(positions.length / 3)), index(place[1], uvs.length >> 1), index(place[2], Std.int(normals.length / 3))));
          }
          for (i in 1...corners.length - 1) for (k in [0, i, i + 1]) part.indices.push(corners[k]);
      }
    }

    for (part in parts)
    {
      var p:Array<Float> = [];
      var n:Array<Float> = [];
      var t:Array<Float> = [];
      var c:Array<Float> = [];
      var smooth:Bool = true;
      for (key in part.keys)
      {
        for (i in 0...3) p.push(at(positions, key[0] * 3 + i));
        for (i in 0...2) t.push(key[1] < 0 ? 0 : at(uvs, key[1] * 2 + i));
        for (i in 0...3) n.push(key[2] < 0 ? 0 : at(normals, key[2] * 3 + i));
        if (key[2] < 0) smooth = false;
        for (i in 0...3) c.push(at(colors, key[0] * 3 + i));
        c.push(1);
      }
      var mesh:RtxMesh = new RtxMesh(p, part.indices, smooth ? n : null, t, hasColors ? c : null);
      if (!smooth) mesh = mesh.faceted();
      var look:Null<RtxMaterial> = materials.get(part.material);
      if (look == null) look = new RtxMaterial(part.material);
      var model:RtxModel = new RtxModel(mesh, look, part.name == '' ? part.material : part.name);
      actor.add(model);
      actor.parts.push(model);
    }
    return actor;
  }

  static inline function at(list:Array<Float>, index:Int):Float
    return index >= 0 && index < list.length ? list[index] : 0;

  static function lines(text:String):Array<String>
    return StringTools.replace(StringTools.replace(text, '\r', ''), '\\\n', ' ').split('\n');

  static final SPACES:EReg = ~/\s+/g;

  static function split(line:String):Array<String>
    return SPACES.split(StringTools.trim(line));

  static function number(text:Null<String>):Float
  {
    var value:Float = text == null ? 0 : Std.parseFloat(text);
    return Math.isNaN(value) ? 0 : value;
  }

  /**
   * Los números de los `.obj` empiezan en 1, y los negativos cuentan desde el final.
   */
  static function index(text:Null<String>, count:Int):Int
  {
    var value:Null<Int> = text == null || text == '' ? null : Std.parseInt(text);
    return value == null || value == 0 ? -1 : (value < 0 ? count + value : value - 1);
  }

  static function readMaterials(text:String, files:String->Null<Bytes>, out:Map<String, RtxMaterial>):Void
  {
    var now:RtxMaterial = new RtxMaterial();
    var pictures:Map<String, Null<RtxImage>> = new Map();
    function open(words:Array<String>):Null<RtxImage>
    {
      // (antes del nombre puede haber opciones, como `-bm 0.5`)
      var i:Int = 1;
      while (i < words.length && words[i].charAt(0) == '-')
      {
        i++;
        while (i < words.length - 1 && !Math.isNaN(Std.parseFloat(words[i]))) i++;
        if (words[i] == 'on' || words[i] == 'off') i++;
      }
      var name:String = words.slice(i).join(' ');
      if (!pictures.exists(name)) pictures.set(name, RtxModels.image(name, files));
      return pictures.get(name);
    }
    function texture(words:Array<String>):Null<RtxTexture>
    {
      var image:Null<RtxImage> = open(words);
      return image == null ? null : RtxTexture.from(image);
    }
    for (line in lines(text))
    {
      var words:Array<String> = split(line);
      switch (words[0].toLowerCase())
      {
        case 'newmtl':
          now = new RtxMaterial(words.slice(1).join(' '));
          out.set(now.name, now);
        case 'kd':
          now.red = number(words[1]);
          now.green = number(words[2]);
          now.blue = number(words[3]);
        case 'ns':
          // (cuanto más alto, más pulido)
          now.roughness = Math.pow(2 / (Math.min(number(words[1]), 1000) + 2), 0.25);
        case 'pr':
          now.roughness = number(words[1]);
        case 'pm':
          now.metal = number(words[1]);
        case 'ke':
          var power:Float = Math.max(number(words[1]), Math.max(number(words[2]), number(words[3])));
          if (power > 0)
          {
            now.lightRed = number(words[1]) / power;
            now.lightGreen = number(words[2]) / power;
            now.lightBlue = number(words[3]) / power;
            now.light = power;
          }
        case 'd':
          now.alpha = number(words[words.length - 1]);
          if (now.alpha < 0.999) now.blend = MIX;
        case 'tr':
          now.alpha = 1 - number(words[1]);
          if (now.alpha < 0.999) now.blend = MIX;
        case 'map_kd':
          var image:Null<RtxImage> = open(words);
          if (image == null) continue;
          now.texture = RtxTexture.from(image);
          if (image.hasAlpha()) now.alphaCut = 0.5;
        case 'map_ke':
          now.lightMap = texture(words);
          if (now.light == 0) now.light = 1;
        case 'norm' | 'map_bump' | 'bump':
          now.normalMap = texture(words);
      }
    }
  }
}

private class ObjPart
{
  public var name:String;
  public var material:String;
  public var keys:Array<Array<Int>> = [];
  public var indices:Array<Int> = [];

  var known:Map<String, Int> = new Map();

  public function new(name:String, material:String)
  {
    this.name = name;
    this.material = material;
  }

  /**
   * El número de un vértice con ese lugar, esa imagen y esa normal. Si no estaba, lo agrega.
   */
  public function vertex(position:Int, uv:Int, normal:Int):Int
  {
    var key:String = '$position/$uv/$normal';
    var old:Null<Int> = known.get(key);
    if (old != null) return old;
    known.set(key, keys.length);
    keys.push([position, uv, normal]);
    return keys.length - 1;
  }
}
