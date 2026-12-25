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
		return split(sys.io.File.getContent(path));
	}

	#if macro
	/** Largo máximo de cada pedazo (en letras). */
	static inline var MAX_PIECE:Int = 2000;

	/**
	 * Visual Studio 2019 y los anteriores no compilan un texto de más de 16380 bytes escrito de una vez en
	 * el C++ (error C2026), y uno con acentos queda entero y con 2 bytes por letra. Por eso el archivo entra
	 * en pedazos, cortados al final de una línea, que se juntan al usarlo.
	 */
	static function split(text:String):Expr
	{
		if (text.length <= MAX_PIECE)
			return macro $v{text};

		var pieces:Array<Expr> = [];
		var piece:String = '';
		var lines:Array<String> = text.split('\n');
		for (i in 0...lines.length)
		{
			var line:String = i < lines.length - 1 ? lines[i] + '\n' : lines[i];
			if (piece.length > 0 && piece.length + line.length > MAX_PIECE)
			{
				pieces.push(macro $v{piece});
				piece = '';
			}
			piece += line;
		}
		if (piece.length > 0)
			pieces.push(macro $v{piece});
		return macro [$a{pieces}].join('');
	}
	#end
}
