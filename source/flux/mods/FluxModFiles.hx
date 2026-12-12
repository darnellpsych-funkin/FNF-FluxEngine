package flux.mods;

import haxe.io.Path;

using StringTools;

/**
 * Flux Engine: encontrar archivos de los mods aunque las mayúsculas no coincidan.
 *
 * Windows (y casi siempre Mac) no distingue mayúsculas en los nombres de archivo, pero Linux sí: un mod
 * hecho en Windows con `data/Bopeebo/Bopeebo-Hard.json` o `songs/Bopeebo/inst.ogg` no carga en Linux,
 * porque Psych busca `data/bopeebo/bopeebo-hard.json` y `songs/bopeebo/Inst.ogg`. Cuando un archivo no
 * está tal cual, Paths y Mods lo buscan acá carpeta por carpeta sin importar mayúsculas. Las carpetas de
 * las canciones (en `data/` y `songs/`) y lo que tienen adentro también se comparan como
 * Paths.formatToSongPath, así `Cool Song!` sirve para `cool-song` (en cualquier sistema).
 *
 * Idea de MultiSlice (https://github.com/MultiSliceCrew/MultiSlice, de BrenoCooler98 y StefanDeluxe93),
 * que lo hace en su conversor de mods de Psych; acá está escrito de nuevo para el Paths de Psych.
 *
 * Lo que se lee de cada carpeta se guarda hasta Paths.clearStoredMemory (al cambiar de estado). Con un
 * candado, porque la pantalla de carga busca archivos desde varios hilos a la vez.
 */
class FluxModFiles
{
	#if MODS_ALLOWED
	static var folders:Map<String, Null<FluxModFolder>> = new Map();
	static var found:Map<String, String> = new Map(); // '' = no está
	#if target.threaded
	static final lock:sys.thread.Mutex = new sys.thread.Mutex();
	#end
	#end

	/**
	 * `key` adentro de la carpeta `root`, sin importar mayúsculas (la ruta con los nombres de verdad), o
	 * null si no está. No sirve para rutas con `..`.
	 */
	public static function find(root:String, key:String):Null<String>
	{
		#if MODS_ALLOWED
		#if target.threaded
		lock.acquire();
		#end
		var result:Null<String> = null;
		try
		{
			final cacheKey:String = root + '|' + key;
			final cached:Null<String> = found.get(cacheKey);
			if (cached != null)
				result = cached.length > 0 ? cached : null;
			else
			{
				result = search(root, key);
				found.set(cacheKey, result == null ? '' : result);
			}
		}
		catch (e:Dynamic) {}
		#if target.threaded
		lock.release();
		#end
		return result;
		#else
		return null;
		#end
	}

	/** `key` en el mod cargado o en los mods globales (en ese orden), sin importar mayúsculas. */
	public static function findInMods(key:String):Null<String>
	{
		#if MODS_ALLOWED
		if (Mods.currentModDirectory != null && Mods.currentModDirectory.length > 0)
		{
			final path:Null<String> = find(Paths.mods(Mods.currentModDirectory), key);
			if (path != null)
				return path;
		}
		for (mod in Mods.getGlobalMods())
		{
			final path:Null<String> = find(Paths.mods(mod), key);
			if (path != null)
				return path;
		}
		#end
		return null;
	}

	/**
	 * Para Mods.directoriesWithFile: `exact` si existe; si no, `file` adentro de `root` sin importar
	 * mayúsculas (con la barra del final si `file` la tiene); o null.
	 */
	public static function existing(exact:String, root:String, file:String):Null<String>
	{
		#if MODS_ALLOWED
		if (FileSystem.exists(exact))
			return exact;
		final path:Null<String> = find(root, file);
		if (path != null)
			return file.endsWith('/') ? path + '/' : path;
		#end
		return null;
	}

	/** Olvida lo que se leyó de las carpetas (por si cambiaron). */
	public static function clear():Void
	{
		#if MODS_ALLOWED
		#if target.threaded
		lock.acquire();
		#end
		folders.clear();
		found.clear();
		#if target.threaded
		lock.release();
		#end
		#end
	}

	#if MODS_ALLOWED
	static function search(root:String, key:String):Null<String>
	{
		final parts:Array<String> = [for (part in key.replace('\\', '/').split('/')) if (part.length > 0) part];
		if (parts.length == 0)
			return null;
		final songFiles:Bool = ['data', 'songs'].contains(parts[0].toLowerCase());
		var path:String = root;
		while (path.length > 1 && path.endsWith('/'))
			path = path.substr(0, path.length - 1);
		for (i in 0...parts.length)
		{
			final part:String = parts[i];
			if (part == '.' || part == '..')
				return null;
			final folder:Null<FluxModFolder> = folderAt(path);
			if (folder == null)
				return null;
			var name:Null<String> = folder.byLowerCase.get(part.toLowerCase());
			// la carpeta de la canción y sus charts y audio, como los nombra Paths.formatToSongPath
			if (name == null && songFiles && (i == 1 || i == 2))
				name = folder.bySongName(part);
			if (name == null)
				return null;
			path = path + '/' + name;
		}
		return path;
	}

	static function folderAt(path:String):Null<FluxModFolder>
	{
		if (folders.exists(path))
			return folders.get(path);
		var folder:Null<FluxModFolder> = null;
		try
		{
			if (FileSystem.exists(path) && FileSystem.isDirectory(path))
				folder = new FluxModFolder(FileSystem.readDirectory(path));
		}
		catch (e:Dynamic) {}
		folders.set(path, folder);
		return folder;
	}
	#end
}

#if MODS_ALLOWED
/** Los nombres de una carpeta, buscables sin mayúsculas. */
private class FluxModFolder
{
	public final byLowerCase:Map<String, String> = new Map();

	final names:Array<String>;
	var bySong:Null<Map<String, String>> = null;

	public function new(names:Array<String>)
	{
		this.names = names;
		names.sort(Reflect.compare); // si dos se llaman igual salvo las mayúsculas, gana siempre el mismo
		for (name in names)
		{
			final lower:String = name.toLowerCase();
			if (!byLowerCase.exists(lower))
				byLowerCase.set(lower, name);
		}
	}

	public function bySongName(part:String):Null<String>
	{
		if (bySong == null)
		{
			bySong = new Map();
			for (name in names)
			{
				final key:String = songName(name);
				if (!bySong.exists(key))
					bySong.set(key, name);
			}
		}
		return bySong.get(songName(part));
	}

	static function songName(name:String):String
	{
		final ext:String = Path.extension(name);
		final base:String = ext.length > 0 ? name.substr(0, name.length - ext.length - 1) : name;
		return Paths.formatToSongPath(base) + (ext.length > 0 ? '.' + ext.toLowerCase() : '');
	}
}
#end
