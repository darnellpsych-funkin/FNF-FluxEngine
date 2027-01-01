package flux.vslice;

#if FLUX_VSLICE
using StringTools;

/**
 * Flux Engine: las carpetas nuevas de los mods de V-Slice 0.9. Cada cosa tiene la suya, con todo lo que usa:
 *
 *   gameplay/songs/mi-cancion/       la metadata, el chart, el Inst y las voces
 *   gameplay/characters/mi-pj/       el JSON, la imagen y el ícono (icon-mi-pj.png)
 *   gameplay/stages/, gameplay/notestyles/, gameplay/dialogue/{conversations,boxes,speakers}/
 *   ui/story-mode/levels/            las semanas
 *   ui/shaders/                      los shaders
 *
 * y las imágenes, los sonidos y lo demás se piden por la ruta entera (`Paths.image('gameplay/characters/mi-pj/mi-pj')`), no
 * desde `images/` o `sounds/`.
 *
 * Flux sigue pidiendo los archivos con los nombres de antes: cuando no están, FluxVSliceAssets pregunta acá cómo se llaman.
 */
class FluxVSliceLayout
{
	/** Carpeta de antes, la de ahora y "id" si cada cosa tiene su propia carpeta adentro. */
	static var MOVED:Array<Array<String>> = [
		['data/characters/', 'gameplay/characters/', 'id'],
		['data/stages/', 'gameplay/stages/', 'id'],
		['data/notestyles/', 'gameplay/notestyles/', 'id'],
		['data/dialogue/conversations/', 'gameplay/dialogue/conversations/', 'id'],
		['data/dialogue/boxes/', 'gameplay/dialogue/boxes/', 'id'],
		['data/dialogue/speakers/', 'gameplay/dialogue/speakers/', 'id'],
		['data/players/', 'gameplay/playable-characters/', 'id'],
		['data/songs/', 'gameplay/songs/', ''],
		['songs/', 'gameplay/songs/', ''],
		['data/levels/', 'ui/story-mode/levels/', ''],
		['shaders/', 'ui/shaders/', '']
	];

	/** Carpetas que ya no están: lo que había adentro se pide por su ruta entera. */
	static var CONTENT:Array<String> = ['images/', 'sounds/', 'music/', 'videos/', 'fonts/', 'shaders/', 'data/'];

	static var checked:Map<String, Bool> = new Map();

	/** Los mods pueden haber cambiado. */
	public static function reset():Void
		checked.clear();

	/** Si el mod usa las carpetas de la 0.9. `root`: "mods/MiMod". */
	public static function isNew(root:String):Bool
	{
		if (checked.exists(root))
			return checked.get(root);
		var result:Bool = false;
		for (folder in ['gameplay', 'ui', '_merge/gameplay', '_merge/ui', '_append/gameplay', '_append/ui'])
			if (isFolder('$root/$folder'))
			{
				result = true;
				break;
			}
		checked.set(root, result);
		return result;
	}

	/** Cómo se puede llamar en la 0.9 un archivo de antes ("data/characters/bf.json" -> "gameplay/characters/bf/bf.json"). */
	public static function names(key:String):Array<String>
	{
		var list:Array<String> = [];
		for (row in MOVED)
			if (key.startsWith(row[0]))
			{
				var rest:String = key.substr(row[0].length);
				var dot:Int = rest.lastIndexOf('.');
				list.push(row[1] + (row[2] == 'id' && rest.indexOf('/') < 0 && dot > 0 ? rest.substr(0, dot) + '/' : '') + rest);
			}
		if (key.startsWith('images/icons/icon-'))
		{
			var file:String = key.substr('images/icons/'.length);
			var dot:Int = file.lastIndexOf('.');
			if (dot > 0)
				list.push('gameplay/characters/${file.substring('icon-'.length, dot)}/$file');
		}
		for (folder in CONTENT)
			if (key.startsWith(folder))
				list.push(key.substr(folder.length));
		return list;
	}

	/** El archivo (o la carpeta) de un mod de la 0.9 pedido con el nombre de antes, o null si no está. */
	public static function find(root:String, key:String):String
	{
		if (!isNew(root))
			return null;
		for (name in names(key))
			if (name.length > 0 && FileSystem.exists('$root/$name'))
				return '$root/$name';
		return null;
	}

	/** La ruta de algo de un mod, con el nombre de antes o el de la 0.9 (si no está, con el de antes). `directory`: "mods/MiMod/". */
	public static function path(directory:String, key:String):String
	{
		if (FileSystem.exists(directory + key))
			return directory + key;
		var found:String = find(directory.endsWith('/') ? directory.substr(0, directory.length - 1) : directory, key);
		return found != null ? found : directory + key;
	}

	/** Los nombres de los JSON de una carpeta de datos ("data/levels/"), en orden: de los dos lugares. */
	public static function listIds(directory:String, folder:String):Array<String>
	{
		var ids:Array<String> = [];
		function add(id:String)
			if (!ids.contains(id)) ids.push(id);

		for (file in filesIn(directory + folder))
			if (file.endsWith('.json'))
				add(file.substr(0, file.length - 5));
		if (isNew(directory.endsWith('/') ? directory.substr(0, directory.length - 1) : directory))
			for (row in MOVED)
				if (row[0] == folder)
					for (file in filesIn(directory + row[1]))
						if (file.endsWith('.json'))
							add(file.substr(0, file.length - 5));
						else if (row[2] == 'id' && FileSystem.exists('$directory${row[1]}$file/$file.json'))
							add(file);
		ids.sort((a, b) -> a < b ? -1 : (a > b ? 1 : 0));
		return ids;
	}

	/** Las carpetas que hay adentro de una de datos ("data/songs/"), en orden: de los dos lugares. */
	public static function listFolders(directory:String, folder:String):Array<String>
	{
		var list:Array<String> = [];
		for (root in [directory + folder].concat([for (name in names(folder)) directory + name]))
			for (file in filesIn(root))
				if (!list.contains(file) && isFolder('$root/$file'))
					list.push(file);
		list.sort((a, b) -> a < b ? -1 : (a > b ? 1 : 0));
		return list;
	}

	/**
	 * En la 0.9 el `assetPath` también puede ser desde la carpeta de lo que lo usa: "bopper" en gameplay/stages/mi-escenario/ es
	 * "gameplay/stages/mi-escenario/bopper", y "../otro/x" sube una carpeta.
	 */
	public static function relative(asset:String, folder:String):String
	{
		if (asset == null || asset.length == 0 || asset.startsWith('#') || asset.indexOf(':') >= 0 || FluxVSliceAssets.hasImage(asset))
			return asset;
		var file:String = asset;
		while (file.startsWith('../'))
		{
			file = file.substr(3);
			var slash:Int = folder.lastIndexOf('/');
			folder = slash > 0 ? folder.substr(0, slash) : '';
		}
		return FluxVSliceAssets.hasImage('$folder/$file') ? '$folder/$file' : asset;
	}

	static function filesIn(path:String):Array<String>
		return isFolder(path) ? FileSystem.readDirectory(path) : [];

	static inline function isFolder(path:String):Bool
		return FileSystem.exists(path) && FileSystem.isDirectory(path);
}
#end
