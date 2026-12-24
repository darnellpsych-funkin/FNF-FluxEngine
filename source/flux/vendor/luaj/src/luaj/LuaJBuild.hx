package luaj;

import haxe.macro.Expr;
#if macro
import haxe.io.Path;
import haxe.macro.Context;
#end

/**
 * Le agrega a `LuaJNative` el `@:buildXml` que compila la VM dentro del juego.
 *
 * hxcpp necesita la ruta completa de la carpeta de LuaJ (la que tiene `luaj.xml`): se calcula desde
 * donde está este archivo, así funciona igual como librería de haxelib o copiado en un engine.
 */
class LuaJBuild
{
	#if macro
	public static function inject():Array<Field>
	{
		var dir:String = Path.addTrailingSlash(root());
		var xml:String = "<set name=\"LUAJ_PATH\" value=\"" + dir + "\" />\n<include name=\"$" + "{LUAJ_PATH}luaj.xml\" />";
		Context.getLocalClass().get().meta.add(':buildXml', [macro $v{xml}], Context.currentPos());
		return null;
	}

	/** La carpeta de LuaJ. */
	static function root():String
	{
		var folder:String = Path.directory(sys.FileSystem.fullPath(Context.resolvePath('luaj/LuaJBuild.hx')));
		return Path.normalize(Path.join([folder, '..', '..']));
	}
	#end

	/** El texto de un archivo de LuaJ, que queda adentro del programa. */
	public static macro function text(file:String):ExprOf<String>
	{
		var path:String = Path.join([root(), file]);
		Context.registerModuleDependency(Context.getLocalModule(), path);
		return macro $v{sys.io.File.getContent(path)};
	}
}
