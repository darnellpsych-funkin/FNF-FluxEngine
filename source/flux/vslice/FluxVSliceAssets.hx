package flux.vslice;

#if FLUX_VSLICE
using StringTools;

/**
 * Los mods de V-Slice guardan muchos archivos en "bibliotecas": `shared/` (personajes,
 * props de escenarios...) o la carpeta de un nivel (`week1/`...). Por ejemplo la
 * imagen "characters/Finn" puede estar en `mods/MiMod/shared/images/characters/Finn.png`.
 *
 * Psych solo busca en la raíz del mod, así que Paths.modFolders() y Paths.fileExists()
 * preguntan acá cuando no encuentran un archivo.
 */
class FluxVSliceAssets
{
	/** La ruta del archivo dentro de una biblioteca de V-Slice, o null si no está. */
	public static function find(key:String):String
	{
		#if MODS_ALLOWED
		if (key == null || key.length == 0)
			return null;

		var level:String = Paths.currentLevel;
		for (mod in modsToCheck())
		{
			var moved:String = FluxVSliceLayout.find(Paths.mods(mod), key); // las carpetas de la 0.9 (gameplay/, ui/)
			if (moved != null)
				return moved;
			var libraries:Array<String> = librariesOf(mod);
			if (level != null && libraries.contains(level))
			{
				var path:String = Paths.mods('$mod/$level/$key');
				if (FileSystem.exists(path))
					return path;
			}
			for (library in libraries)
			{
				if (library == level)
					continue;
				var path:String = Paths.mods('$mod/$library/$key');
				if (FileSystem.exists(path))
					return path;
			}
		}
		#end
		return null;
	}

	#if MODS_ALLOWED
	static var libraries:Map<String, Array<String>> = new Map();

	/** Las bibliotecas de un mod de V-Slice: `shared/` y las de los niveles (`week6/`, `weekend1/`...) que tenga. */
	static function librariesOf(mod:String):Array<String>
	{
		if (libraries.exists(mod))
			return libraries.get(mod);
		var list:Array<String> = [];
		var root:String = Paths.mods(mod);
		if (FileSystem.exists(root) && FileSystem.isDirectory(root))
		{
			for (folder in FileSystem.readDirectory(root))
				if (folder != 'shared' && !folder.startsWith('_') && FileSystem.isDirectory('$root/$folder')
					&& (FileSystem.exists('$root/$folder/images') || FileSystem.exists('$root/$folder/sounds') || FileSystem.exists('$root/$folder/music')))
					list.push(folder);
			list.sort(Reflect.compare);
			if (FileSystem.exists('$root/shared'))
				list.unshift('shared');
		}
		libraries.set(mod, list);
		return list;
	}

	/** Los mods pueden haber cambiado. */
	public static function reset():Void
	{
		libraries.clear();
		FluxVSliceLayout.reset();
	}
	#end

	/** Imágenes del juego base que en Psych tienen otro nombre: los mods de V-Slice las piden con el suyo. */
	static var IMAGE_FOLDERS:Array<Array<String>> = [
		['characters/abot/dark/', 'abot/'],
		['characters/abot/', 'abot/'],
		['characters/abotPixel/', 'abot/pixel/'],
		['ui/popup/funkin/', ''],
		['ui/countdown/funkin/', ''],
		['storymenu/titles/', 'storymenu/']
	];

	static var IMAGE_NAMES:Map<String, String> = [
		'characters/NeneKnifeToss' => 'NeneKnifeToss',
		'NOTE_assets' => 'noteSkins/NOTE_assets',
		'noteSplashes' => 'noteSplashes/noteSplashes',
		'ui/countdown/pixel/ready' => 'pixelUI/ready-pixel',
		'ui/countdown/pixel/set' => 'pixelUI/set-pixel',
		'ui/countdown/pixel/go' => 'pixelUI/date-pixel'
	];

	/**
	 * El nombre con el que Flux encuentra una imagen de `images/` (o la carpeta de un atlas): el mismo, o el de Psych
	 * si es una del juego base que ningún mod trae.
	 */
	public static function imageKey(key:String):String
	{
		if (key == null)
			return null;
		var colon:Int = key.indexOf(':');
		if (colon >= 0)
			key = key.substr(colon + 1); // "shared:characters/bf"
		var before:String = FluxVSliceNames.old(key); // una del juego con su nombre de la 0.9
		if (before != null && !hasImage(key))
			key = before;

		var other:String = IMAGE_NAMES.get(key);
		if (other == null)
			for (folder in IMAGE_FOLDERS)
				if (key.startsWith(folder[0]))
				{
					other = folder[1] + key.substr(folder[0].length);
					break;
				}
		if (other == null && key.startsWith('ui/popup/pixel/'))
			other = 'pixelUI/' + key.substr('ui/popup/pixel/'.length) + '-pixel';
		if (other == null || hasImage(key) || !hasImage(other))
			return key;
		return other;
	}

	/** El nombre con el que Flux encuentra un sonido o una música: el mismo, o el de antes si es uno del juego con su nombre de la 0.9. */
	public static function soundKey(key:String):String
	{
		if (key == null)
			return null;
		key = key.substr(key.indexOf(':') + 1);
		var before:String = FluxVSliceNames.old(key);
		if (before == null || Paths.fileExists('sounds/$key.${Paths.SOUND_EXT}', SOUND) || Paths.fileExists('music/$key.${Paths.SOUND_EXT}', SOUND))
			return key;
		return before;
	}

	public static function hasImage(key:String):Bool
	{
		for (file in ['$key.png', '$key.astc', '$key.dds', '$key.ktx', '$key/Animation.json'])
			if (Paths.fileExists('images/$file', file.endsWith('.png') ? IMAGE : TEXT))
				return true;
		return false;
	}

	/** Un archivo de datos (data/characters/x.json, data/stages/x.json...) del mod actual o los globales. */
	public static function findData(key:String):String
	{
		#if MODS_ALLOWED
		var path:String = Paths.modFolders(key);
		if (FileSystem.exists(path))
			return path;
		#end
		return null;
	}

	public static function readJson(path:String):Dynamic
	{
		if (path == null || !FileSystem.exists(path))
			return null;
		try
		{
			return haxe.Json.parse(File.getContent(path));
		}
		catch (e:Dynamic)
		{
			trace('[Flux V-Slice] JSON inválido: $path ($e)');
			return null;
		}
	}

	/**
	 * Si un .hx de la carpeta scripts/ es una clase de V-Slice y no un script de Psych (en un mod de V-Slice: V-Slice solo carga
	 * los .hxc, así que es una clase que el mod dejó sin usar).
	 */
	public static function isUnusedClass(path:String):Bool
	{
		#if MODS_ALLOWED
		var root:String = Paths.mods();
		if (!path.startsWith(root))
			return false;
		var mod:String = path.substr(root.length).split('/')[0];
		if (!FileSystem.exists(Paths.mods('$mod/_polymod_meta.json')) || !FileSystem.exists(path))
			return false;
		return ~/^[ \t]*class[ \t]+\w+/m.match(File.getContent(path));
		#else
		return false;
		#end
	}

	/** El mod de la canción y después los globales. */
	public static function modsToCheck():Array<String>
	{
		var list:Array<String> = [];
		if (Mods.currentModDirectory != null && Mods.currentModDirectory.length > 0)
			list.push(Mods.currentModDirectory);
		for (mod in Mods.getGlobalMods())
			if (!list.contains(mod))
				list.push(mod);
		return list;
	}
}
#end
