package flux3drtx.shaders;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.PositionTools;
#end

/**
 * Los shaders del motor: están en los `.glsl` de esta carpeta, y al compilar quedan adentro del juego.
 */
class RtxShaderFiles
{
  /**
   * El texto de `nombre.glsl`, con los `#incluir otro` ya puestos.
   */
  public static macro function get(name:String):Expr
  {
    var here:String = Context.resolvePath('flux3drtx/shaders/RtxShaderFiles.hx');
    var folder:String = here.substr(0, here.length - 'RtxShaderFiles.hx'.length);
    var text:String = read(folder, name, []);
    for (i in 0...text.length)
    {
      // (Lime manda mal a la placa de video un texto con acentos)
      if (StringTools.fastCodeAt(text, i) > 126) Context.error('El shader $name tiene un signo que no es del inglés: "${text.substr(i, 12)}"', Context.currentPos());
    }
    // Visual Studio no acepta textos de más de 16 KB: van en pedazos.
    var parts:Array<Expr> = [];
    var at:Int = 0;
    while (at < text.length)
    {
      parts.push(macro $v{text.substr(at, 6000)});
      at += 6000;
    }
    return macro [$a{parts}].join('');
  }

  #if macro
  static function read(folder:String, name:String, seen:Array<String>):String
  {
    if (seen.indexOf(name) >= 0) return '';
    seen.push(name);
    var path:String = folder + name + '.glsl';
    Context.registerModuleDependency(Context.getLocalModule(), path);
    var lines:Array<String> = sys.io.File.getContent(path).split('\n');
    return [
      for (line in lines)
      {
        var trimmed:String = StringTools.trim(line);
        if (StringTools.startsWith(trimmed, '#incluir ')) read(folder, StringTools.trim(trimmed.substr(9)), seen);
        else if (StringTools.startsWith(trimmed, '//') || trimmed == '') continue; // (los comentarios quedan en el archivo)
        else line;
      }
    ].join('\n') + '\n';
  }
  #end
}
