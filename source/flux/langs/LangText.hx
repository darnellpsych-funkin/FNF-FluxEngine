package flux.langs;

import haxe.io.Bytes;

/**
 * Leer el código de los lenguajes propios de Flux: si el archivo no es UTF-8 (los
 * scripts viejos de TScript clásico están en GBK o Latin-1), cada byte es una letra.
 */
class LangText
{
	public static function decode(bytes:Bytes):String
	{
		if (bytes == null)
			return null;
		if (UnicodeString.validate(bytes, UTF8))
			return bytes.toString();
		var buf:StringBuf = new StringBuf();
		for (i in 0...bytes.length)
			buf.addChar(bytes.get(i));
		return buf.toString();
	}

	#if sys
	/** El texto de un archivo (null si no existe). */
	public static function read(path:String):String
	{
		if (path == null || !sys.FileSystem.exists(path) || sys.FileSystem.isDirectory(path))
			return null;
		return decode(sys.io.File.getBytes(path));
	}

	/**
	 * Busca `path` (relativo a `dir`) sin importar mayúsculas y minúsculas, como en
	 * Windows (los scripts viejos hacen `#include "customlib.tss"` para CustomLib.tss).
	 */
	public static function findIgnoreCase(dir:String, path:String):String
	{
		var direct:String = dir.length > 0 ? dir + '/' + path : path;
		if (sys.FileSystem.exists(direct))
			return direct;
		var current:String = dir.length > 0 ? dir : '.';
		for (part in path.split('/'))
		{
			if (part == '' || part == '.')
				continue;
			if (!sys.FileSystem.exists(current) || !sys.FileSystem.isDirectory(current))
				return null;
			var found:String = null;
			for (entry in sys.FileSystem.readDirectory(current))
				if (entry.toLowerCase() == part.toLowerCase())
				{
					found = entry;
					break;
				}
			if (found == null)
				return null;
			current = current + '/' + found;
		}
		return current;
	}
	#end
}
