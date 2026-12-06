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
			entries.push(macro $v{Path.withoutExtension(file)} => ${splitText(sys.io.File.getContent(path))});
		}
		return macro [$a{entries}];
	}

	#if macro
	/** Largo máximo de cada pedazo (en letras). */
	static inline var MAX_PIECE:Int = 2000;

	/**
	 * Visual Studio no compila un texto de más de 16380 bytes escrito de una vez
	 * en el C++ (error C2026). hxcpp corta solo los textos sin acentos: uno con
	 * acentos queda entero como `u"..."` (2 bytes por letra, unas 8190 letras como
	 * mucho). Por eso un archivo largo entra en pedazos cortados al final de una
	 * línea, que se juntan al cargarlo.
	 */
	static function splitText(text:String):Expr
	{
		if (text.length <= MAX_PIECE)
			return macro $v{text};

		var pieces:Array<Expr> = [];
		var piece:StringBuf = new StringBuf();
		var size:Int = 0;
		var lines:Array<String> = text.split('\n');
		for (i in 0...lines.length)
		{
			var line:String = i < lines.length - 1 ? lines[i] + '\n' : lines[i];
			if (size > 0 && size + line.length > MAX_PIECE)
			{
				pieces.push(macro $v{piece.toString()});
				piece = new StringBuf();
				size = 0;
			}
			piece.add(line);
			size += line.length;
		}
		if (size > 0)
			pieces.push(macro $v{piece.toString()});
		return macro [$a{pieces}].join('');
	}
	#end
}
