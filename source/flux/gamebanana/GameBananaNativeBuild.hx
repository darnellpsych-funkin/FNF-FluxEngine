package flux.gamebanana;

#if macro
import haxe.io.Path;
import haxe.macro.Context;
import haxe.macro.Expr;

/**
 * Le agrega a GameBananaNative el `@:buildXml` que compila unrar y 7-Zip dentro del juego (como
 * AudioBuild con dr_libs): hxcpp necesita la ruta absoluta de `source/flux/vendor/archives/`.
 */
class GameBananaNativeBuild
{
	public static function inject():Array<Field>
	{
		var xmlFile:String = Context.resolvePath('flux/vendor/archives/archives.xml');
		var dir:String = Path.addTrailingSlash(Path.normalize(Path.directory(sys.FileSystem.fullPath(xmlFile))));
		var xml:String = "<set name=\"FLUX_ARCHIVES_PATH\" value=\"" + dir + "\" />\n<include name=\"$" + "{FLUX_ARCHIVES_PATH}archives.xml\" />";

		var cls = Context.getLocalClass().get();
		cls.meta.add(':buildXml', [macro $v{xml}], cls.pos);
		return null;
	}
}
#end
