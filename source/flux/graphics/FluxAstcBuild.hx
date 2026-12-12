package flux.graphics;

#if macro
import haxe.io.Path;
import haxe.macro.Context;
import haxe.macro.Expr;

/**
 * Le agrega a FluxAstcNative el `@:buildXml` que compila el decodificador de ASTC dentro del juego
 * (como GameBananaNativeBuild con unrar y 7-Zip): hxcpp necesita la ruta absoluta de
 * `source/flux/vendor/astc/`.
 */
class FluxAstcBuild
{
	public static function inject():Array<Field>
	{
		var xmlFile:String = Context.resolvePath('flux/vendor/astc/astc.xml');
		var dir:String = Path.addTrailingSlash(Path.normalize(Path.directory(sys.FileSystem.fullPath(xmlFile))));
		var xml:String = "<set name=\"FLUX_ASTC_PATH\" value=\"" + dir + "\" />\n<include name=\"$" + "{FLUX_ASTC_PATH}astc.xml\" />";

		var cls = Context.getLocalClass().get();
		cls.meta.add(':buildXml', [macro $v{xml}], cls.pos);
		return null;
	}
}
#end
