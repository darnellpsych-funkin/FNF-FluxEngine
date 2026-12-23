package flux.foxlite;

#if (FEATURE_FOXLITE || macro)
#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;
#end

/**
 * Flux: los shaders de FoxLite (`source/flux/vendor/foxlite/shaders`) van adentro del ejecutable, así no hay que
 * copiarlos a `assets/`. Un mod puede cambiarlos con su propio `shaders/foxlite/...`.
 */
class FoxShaderFiles
{
  #if !macro
  static final ROOT:String = 'assets/shaders/foxlite/';

  static final FILES:Array<String> = embed();

  /**
   * Los archivos del código de FoxLite que ya están en el engine (`foxlite/FoxScene`).
   */
  static final SOURCES:Array<String> = listSources();

  /**
   * Si un script de un mod (`src/foxlite/FoxScene.hx`) es uno de FoxLite, que ya está en el engine.
   */
  public static function isBuiltIn(file:String):Bool
  {
    if (!~/\.hxc?$/i.match(file)) return false;
    var start:Int = file.startsWith('foxlite/') ? 0 : file.indexOf('/foxlite/') + 1;
    if (start == 0 && !file.startsWith('foxlite/')) return false;
    return SOURCES.contains(file.substring(start, file.lastIndexOf('.')));
  }

  public static function exists(path:String):Bool
  {
    return path.startsWith(ROOT) && FILES.contains(path.substr(ROOT.length));
  }

  public static function get(path:String):Null<String>
  {
    return exists(path) ? haxe.Resource.getString('foxlite/' + path.substr(ROOT.length)) : null;
  }
  #end

  static macro function listSources():Expr
  {
    var here:String = Path.directory(Context.getPosInfos(Context.currentPos()).file);
    var root:String = Path.normalize('$here/../vendor/foxlite/src');
    var names:Array<String> = [];
    function read(folder:String):Void
    {
      for (file in FileSystem.readDirectory('$root/$folder'))
      {
        var name:String = '$folder/$file';
        if (FileSystem.isDirectory('$root/$name')) read(name);
        else if (Path.extension(name) == 'hx') names.push(Path.withoutExtension(name));
      }
    }
    read('foxlite');
    names.sort(Reflect.compare);
    return macro $v{names};
  }

  static macro function embed():Expr
  {
    var here:String = Path.directory(Context.getPosInfos(Context.currentPos()).file);
    var root:String = Path.normalize('$here/../vendor/foxlite/shaders/foxlite');
    var names:Array<String> = [];
    function read(folder:String):Void
    {
      for (file in FileSystem.readDirectory('$root/$folder'))
      {
        var name:String = folder == '' ? file : '$folder/$file';
        if (FileSystem.isDirectory('$root/$name'))
        {
          read(name);
          continue;
        }
        Context.addResource('foxlite/$name', File.getBytes('$root/$name'));
        Context.registerModuleDependency(Context.getLocalModule(), '$root/$name');
        names.push(name);
      }
    }
    read('');
    names.sort(Reflect.compare);
    return macro $v{names};
  }
}
#end
