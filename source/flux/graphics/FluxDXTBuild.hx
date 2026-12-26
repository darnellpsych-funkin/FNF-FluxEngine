package flux.graphics;

#if macro
import haxe.io.Path;
import haxe.macro.Context;
import haxe.macro.Expr;

/**
 * Le agrega a FluxDXT el `@:buildXml` que compila el conversor de texturas dentro del juego: hxcpp necesita la ruta
 * absoluta de `source/flux/vendor/texture2ddecoder/`.
 */
class FluxDXTBuild
{
	public static function inject():Array<Field>
	{
		var xmlFile:String = Context.resolvePath('flux/vendor/texture2ddecoder/textures.xml');
		var dir:String = Path.addTrailingSlash(Path.normalize(Path.directory(sys.FileSystem.fullPath(xmlFile))));
		var xml:String = "<set name=\"FLUX_TEXTURES_PATH\" value=\"" + dir + "\" />\n<include name=\"$" + "{FLUX_TEXTURES_PATH}textures.xml\" />";

		var cls = Context.getLocalClass().get();
		cls.meta.add(':buildXml', [macro $v{xml}], cls.pos);
		return null;
	}
}
#end
