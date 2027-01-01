package flux;

#if sys
import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;
#end

/**
 * Flux Engine pasó a llamarse SKEngine, y con el nombre cambió la carpeta donde quedan las opciones, los controles y los
 * puntajes. La primera vez que se abre con el nombre nuevo, copia lo que había en la carpeta vieja, que queda como estaba.
 */
class FluxOldSaves
{
	/** Los nombres que tuvo el engine (el `file` de Project.xml). */
	static final OLD_NAMES:Array<String> = ['FluxEngine'];

	/** Se llama antes de abrir el primer archivo de guardado. */
	public static function copy():Void
	{
		#if sys
		try
		{
			var savePath:String = CoolUtil.getSavePath(); // "ShadowMario/SKEngine"
			var current:String = folderOf(savePath);
			if (FileSystem.exists('$current/funkin.sol')) return;
			for (name in OLD_NAMES)
			{
				var old:String = folderOf(Path.directory(savePath) + '/' + name);
				if (old == current || !FileSystem.exists('$old/funkin.sol')) continue;
				copyFolder(old, current);
				trace('Las opciones y los puntajes de $name se copiaron a $current');
				return;
			}
		}
		catch (e:Dynamic)
		{
			trace('No se pudieron copiar las opciones y los puntajes de antes: $e');
		}
		#end
	}

	#if sys
	/** La misma cuenta que hace FlxSave para saber dónde guarda. */
	static function folderOf(savePath:String):String
		return Path.normalize('${lime.system.System.applicationStorageDirectory}/../../../$savePath');

	static function copyFolder(from:String, to:String):Void
	{
		if (!FileSystem.exists(to)) FileSystem.createDirectory(to);
		for (entry in FileSystem.readDirectory(from))
		{
			if (FileSystem.isDirectory('$from/$entry'))
				copyFolder('$from/$entry', '$to/$entry');
			else if (!FileSystem.exists('$to/$entry'))
				File.copy('$from/$entry', '$to/$entry');
		}
	}
	#end
}
