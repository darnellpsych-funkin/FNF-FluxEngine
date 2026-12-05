package flux.scripting.luau;

#if macro
import haxe.io.Path;
import haxe.macro.Context;
import haxe.macro.Expr;
#end

/**
 * Le agrega a FluxLuau el `@:buildXml` que compila Luau dentro del juego.
 *
 * hxcpp necesita la ruta absoluta de `source/flux/vendor/luau/`, así que se
 * calcula acá (igual que hacen las librerías linc) y se le pasa a `luau.xml`
 * con la variable FLUX_LUAU_PATH.
 */
class LuauBuild
{
	#if macro
	public static function inject():Array<Field>
	{
		var xmlFile:String = Context.resolvePath('flux/vendor/luau/luau.xml');
		var dir:String = Path.addTrailingSlash(Path.normalize(Path.directory(sys.FileSystem.fullPath(xmlFile))));
		var xml:String = "<set name=\"FLUX_LUAU_PATH\" value=\"" + dir + "\" />\n<include name=\"$" + "{FLUX_LUAU_PATH}luau.xml\" />";

		var cls = Context.getLocalClass().get();
		cls.meta.add(':buildXml', [macro $v{xml}], cls.pos);
		return null;
	}
	#end

	/**
	 * Los tipos de Roblox de `source/flux/vendor/luau-roblox/` (nombre -> código),
	 * metidos dentro del juego al compilar: así no hace falta copiarlos a assets.
	 */
	public static macro function robloxModules():haxe.macro.Expr.ExprOf<Map<String, String>>
	{
		var dir:String = Path.directory(Context.resolvePath('flux/vendor/luau-roblox/init.luau'));
		var entries:Array<Expr> = [];
		var files:Array<String> = sys.FileSystem.readDirectory(dir);
		files.sort(Reflect.compare);
		for (file in files)
		{
			if (Path.extension(file) != 'luau')
				continue;
			var path:String = Path.join([dir, file]);
			Context.registerModuleDependency(Context.getLocalModule(), path);
			entries.push(macro $v{Path.withoutExtension(file)} => $v{sys.io.File.getContent(path)});
		}
		return macro [$a{entries}];
	}
}
