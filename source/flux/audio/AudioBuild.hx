package flux.audio;

#if macro
import haxe.io.Path;
import haxe.macro.Context;
import haxe.macro.Expr;

/**
 * Le agrega a FluxAudioDecoder el `@:buildXml` que compila dr_libs dentro del juego
 * (como LuauBuild con Luau): hxcpp necesita la ruta absoluta de `source/flux/vendor/drlibs/`.
 */
class AudioBuild
{
	public static function inject():Array<Field>
	{
		var xmlFile:String = Context.resolvePath('flux/vendor/drlibs/drlibs.xml');
		var dir:String = Path.addTrailingSlash(Path.normalize(Path.directory(sys.FileSystem.fullPath(xmlFile))));
		var xml:String = "<set name=\"FLUX_DRLIBS_PATH\" value=\"" + dir + "\" />\n<include name=\"$" + "{FLUX_DRLIBS_PATH}drlibs.xml\" />";

		var cls = Context.getLocalClass().get();
		cls.meta.add(':buildXml', [macro $v{xml}], cls.pos);
		return null;
	}
}
#end
