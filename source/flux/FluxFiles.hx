package flux;

/**
 * Flux: leer archivos igual en todos los engines de Flux (en el del juego base también lee los mods en `.zip`).
 * El código que se comparte entre los engines usa esta clase.
 */
class FluxFiles
{
	public static function exists(path:String):Bool
	{
		#if sys
		return path != null && FileSystem.exists(path);
		#else
		return false;
		#end
	}

	public static function isDirectory(path:String):Bool
	{
		#if sys
		return exists(path) && FileSystem.isDirectory(path);
		#else
		return false;
		#end
	}

	/** El texto del archivo, o `null` si no se puede leer. */
	public static function getContent(path:String):String
	{
		var bytes:haxe.io.Bytes = getBytes(path);
		return bytes == null ? null : bytes.toString();
	}

	/** Los bytes del archivo, o `null` si no se puede leer. */
	public static function getBytes(path:String):haxe.io.Bytes
	{
		#if sys
		return (exists(path) && !isDirectory(path)) ? File.getBytes(path) : null;
		#else
		return null;
		#end
	}

	/** Lo que hay en la carpeta (sin la ruta), o una lista vacía. */
	public static function readDirectory(path:String):Array<String>
	{
		#if sys
		if (isDirectory(path)) return FileSystem.readDirectory(path);
		#end
		return [];
	}
}
