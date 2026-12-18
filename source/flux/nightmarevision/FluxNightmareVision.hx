package flux.nightmarevision;

#if FLUX_NIGHTMAREVISION
import backend.WeekData;
import haxe.io.Path;
import flux.mods.FluxModFiles;

using StringTools;

/**
 * Flux Engine: los mods de NightmareVision (https://github.com/NMVTeam/NightmareVision, del NMV Team,
 * licencia Apache 2.0).
 *
 * NightmareVision es un fork de Psych Engine: los charts, personajes, escenarios y semanas tienen el
 * formato de Psych, pero están en otras carpetas, que fueron cambiando con las versiones:
 *
 *   Lo que busca Psych                    En NightmareVision
 *   data/<canción>/<canción>-hard.json    songs/<canción>/<canción>-hard.json (versión 1, 2025)
 *                                         songs/<canción>/data/hard.json (diciembre de 2025)
 *                                         songs/<canción>/charts/hard.json (2026)
 *   data/<canción>/events.json            songs/<canción>/events.json, .../charts/events.json o .../data/events.json
 *   data/<canción>/ (scripts)             songs/<canción>/ y songs/<canción>/scripts/
 *   songs/<canción>/Inst.ogg              songs/<canción>/audio/Inst.ogg
 *   songs/<canción>/Voices-Opponent.ogg   songs/<canción>/Voices-opp.ogg (o en audio/)
 *   characters/<x>.json y .hx             data/characters/<x>.json y .hx
 *   stages/<x>.json                       data/stages/<x>/data.json, data/stages/<x>.json o stages/<x>/data.json
 *   stages/<x>.hx                         data/stages/<x>/script.hx, data/stages/<x>.hx o stages/<x>/script.hx
 *   weeks/<x>.json                        data/weeks/<x>.json
 *   custom_events/<x>                     data/events/<x> o events/<x>
 *   custom_notetypes/<x>                  data/notetypes/<x> o notetypes/<x>
 *   pack.json                             meta.json (name, description, global, iconFile)
 *
 * Paths, Mods y WeekData preguntan acá cuando no encuentran un archivo, y solo en los mods que son de
 * NightmareVision (ver isMod): así no se mezclan con los de V-Slice o de Codename, que también usan
 * data/characters, data/stages y songs/<canción>/charts pero con otros formatos.
 *
 * La idea de mostrar un mod de NightmareVision en las rutas de uno de Psych es de MultiSlice
 * (https://github.com/MultiSliceCrew/MultiSlice); acá está escrito de nuevo para el Paths de Psych y
 * suma las carpetas de las versiones viejas de NightmareVision.
 */
class FluxNightmareVision
{
	/** Las extensiones de los scripts de NightmareVision (HScript). */
	public static final SCRIPT_EXTENSIONS:Array<String> = ['hx', 'hxs', 'hscript'];

	#if MODS_ALLOWED
	static final known:Map<String, Bool> = new Map();
	#if target.threaded
	static final lock:sys.thread.Mutex = new sys.thread.Mutex();
	#end
	#end

	public static function init():Void
	{
		#if HSCRIPT_ALLOWED
		NMVScripts.init();
		#end
	}

	/** true si la carpeta `folder` (dentro de mods/) es un mod de NightmareVision. */
	public static function isMod(folder:Null<String>):Bool
	{
		#if MODS_ALLOWED
		if (folder == null || folder.length == 0)
			return false;
		#if target.threaded
		lock.acquire();
		#end
		var result:Null<Bool> = known.get(folder);
		if (result == null)
		{
			try
			{
				result = detect(Paths.mods(folder));
			}
			catch (e:Dynamic)
			{
				result = false;
			}
			known.set(folder, result);
		}
		#if target.threaded
		lock.release();
		#end
		return result == true;
		#else
		return false;
		#end
	}

	/** Olvida qué mods eran de NightmareVision (por si cambiaron); lo llama Paths.clearStoredMemory. */
	public static function reset():Void
	{
		#if MODS_ALLOWED
		#if target.threaded
		lock.acquire();
		#end
		known.clear();
		#if target.threaded
		lock.release();
		#end
		#end
	}

	/** El mod que se está jugando es de NightmareVision. */
	public static inline function isCurrentMod():Bool
		return isMod(Mods.currentModDirectory);

	/**
	 * El archivo de `key` (una ruta de Psych, ej. `data/darnell/darnell-hard.json`) en el mod cargado o
	 * en los globales que son de NightmareVision (en ese orden), o null.
	 */
	public static function find(key:String):Null<String>
	{
		#if MODS_ALLOWED
		if (key == null || key.length == 0)
			return null;
		var current:String = Mods.currentModDirectory;
		if (current != null && current.length > 0)
		{
			var path:Null<String> = findIn(current, key);
			if (path != null)
				return path;
		}
		for (mod in Mods.getGlobalMods())
		{
			if (mod == current)
				continue;
			var path:Null<String> = findIn(mod, key);
			if (path != null)
				return path;
		}
		#end
		return null;
	}

	/** Igual que find, pero solo en el mod `mod` (null si no es de NightmareVision o no tiene el archivo). */
	public static function findIn(mod:String, key:String):Null<String>
	{
		#if MODS_ALLOWED
		if (!isMod(mod))
			return null;
		var root:String = Paths.mods(mod);
		for (candidate in candidates(key))
		{
			var path:Null<String> = FluxModFiles.find(root, candidate);
			if (path != null && !FileSystem.isDirectory(path))
				return path;
		}
		#end
		return null;
	}

	/**
	 * Dónde puede estar `key` (una ruta de Psych) en un mod de NightmareVision, de la versión más vieja a
	 * la más nueva. Las rutas son relativas a la carpeta del mod.
	 */
	public static function candidates(key:String):Array<String>
	{
		var list:Array<String> = [];
		if (key == null)
			return list;
		var parts:Array<String> = [for (part in key.replace('\\', '/').split('/')) if (part.length > 0) part];
		if (parts.length < 2)
			return list;

		switch (parts[0].toLowerCase())
		{
			case 'data':
				// data/<canción>/<archivo>: charts, events.json y los demás archivos de la canción (diálogos...)
				if (parts.length != 3 || OWN_DATA_FOLDERS.contains(parts[1].toLowerCase()))
					return list;
				var song:String = parts[1];
				var file:String = parts[2];
				list.push('songs/$song/$file');
				if (Path.extension(file).toLowerCase() == 'json')
				{
					var chart:Null<String> = chartName(song, Path.withoutExtension(file));
					if (chart != null)
					{
						list.push('songs/$song/charts/$chart.json');
						list.push('songs/$song/data/$chart.json');
					}
				}
				list.push('data/dialogue/$song/$file');

			case 'songs':
				// songs/<canción>/<audio>: también en audio/, y Voices-Opponent se llama Voices-opp
				if (parts.length != 3)
					return list;
				var song:String = parts[1];
				var file:String = parts[2];
				list.push('songs/$song/audio/$file');
				var other:Null<String> = audioName(file);
				if (other != null)
				{
					list.push('songs/$song/$other');
					list.push('songs/$song/audio/$other');
				}

			case 'characters' | 'weeks':
				list.push('data/' + parts.join('/'));

			case 'stages':
				if (parts.length != 2)
					return list;
				var file:String = parts[1];
				var ext:String = Path.extension(file);
				var name:String = Path.withoutExtension(file);
				if (ext.toLowerCase() == 'json')
				{
					list.push('data/stages/$name/data.json');
					list.push('data/stages/$name.json');
					list.push('stages/$name/data.json');
				}
				else if (ext.length > 0)
				{
					list.push('data/stages/$name/script.$ext');
					list.push('data/stages/$name.$ext');
					list.push('stages/$name/script.$ext');
				}

			case 'custom_events':
				var rest:String = parts.slice(1).join('/');
				list.push('data/events/$rest');
				list.push('events/$rest');

			case 'custom_notetypes':
				var rest:String = parts.slice(1).join('/');
				list.push('data/notetypes/$rest');
				list.push('notetypes/$rest');
		}
		return list;
	}

	/** Las carpetas de data/ que en NightmareVision no son de canciones. */
	static final OWN_DATA_FOLDERS:Array<String> = ['characters', 'stages', 'weeks', 'events', 'notetypes', 'scripts', 'noteskins', 'dialogue'];

	/**
	 * El nombre del archivo de NightmareVision para el chart `name` de la canción `song`: 'events', la
	 * dificultad ('darnell-hard' -> 'hard', 'darnell' -> 'normal') o null si no es un chart.
	 */
	public static function chartName(song:String, name:String):Null<String>
	{
		var songKey:String = Paths.formatToSongPath(song);
		var nameKey:String = Paths.formatToSongPath(name);
		if (nameKey == 'events')
			return 'events';
		if (songKey.length == 0 || !nameKey.startsWith(songKey))
			return null;
		var postfix:String = nameKey.substr(songKey.length);
		if (postfix.length == 0)
			return Paths.formatToSongPath(Difficulty.getDefault());
		if (postfix.charAt(0) == '-' && postfix.length > 1)
			return postfix.substr(1);
		return null;
	}

	/** Los nombres de las voces de NightmareVision: Voices-Opponent -> Voices-opp, Voices-Player -> Voices-player. */
	static function audioName(file:String):Null<String>
	{
		var ext:String = Path.extension(file);
		var dot:String = ext.length > 0 ? '.' + ext : '';
		return switch (Path.withoutExtension(file).toLowerCase())
		{
			case 'voices-opponent': 'Voices-opp' + dot;
			case 'voices-player': 'Voices-player' + dot;
			default: null;
		}
	}

	/**
	 * Para Mods.directoriesWithFile: suma a `list` las carpetas de los mods de NightmareVision que
	 * equivalen a `fileToFind` (ej. 'data/darnell/' -> songs/darnell/ y songs/darnell/scripts/).
	 */
	public static function addDirectories(list:Array<String>, fileToFind:String):Void
	{
		#if MODS_ALLOWED
		var folders:Array<String> = folderCandidates(fileToFind);
		if (folders.length == 0)
			return;
		// como Psych: primero los globales y al final el mod cargado
		var mods:Array<String> = [];
		for (mod in Mods.getGlobalMods())
			if (!mods.contains(mod))
				mods.push(mod);
		var current:String = Mods.currentModDirectory;
		if (current != null && current.length > 0)
		{
			mods.remove(current);
			mods.push(current);
		}
		for (mod in mods)
		{
			if (!isMod(mod))
				continue;
			for (folder in folders)
			{
				var path:Null<String> = FluxModFiles.find(Paths.mods(mod), folder);
				if (path == null || !FileSystem.isDirectory(path))
					continue;
				path += '/';
				if (!list.contains(path))
					list.push(path);
			}
		}
		#end
	}

	static function folderCandidates(folder:String):Array<String>
	{
		var parts:Array<String> = [for (part in folder.replace('\\', '/').split('/')) if (part.length > 0) part];
		if (parts.length == 0)
			return [];
		return switch (parts[0].toLowerCase())
		{
			case 'data' if (parts.length == 2 && !OWN_DATA_FOLDERS.contains(parts[1].toLowerCase())):
				['songs/${parts[1]}', 'songs/${parts[1]}/scripts'];
			case 'characters' if (parts.length == 1): ['data/characters'];
			case 'weeks' if (parts.length == 1): ['data/weeks'];
			case 'custom_events' if (parts.length == 1): ['data/events', 'events'];
			case 'custom_notetypes' if (parts.length == 1): ['data/notetypes', 'notetypes'];
			default: [];
		}
	}

	/**
	 * Llamado al final de WeekData.reloadWeekFiles() con las mismas carpetas que revisa Psych: las semanas
	 * de data/weeks/ de los mods de NightmareVision (primero las de weekList.txt, después el resto).
	 */
	@:access(backend.WeekData)
	public static function addWeeks(directories:Array<String>, originalLength:Int):Void
	{
		#if MODS_ALLOWED
		for (i in originalLength...directories.length)
		{
			var directory:String = directories[i];
			if (!directory.startsWith(Paths.mods()))
				continue;
			var mod:String = directory.substring(Paths.mods().length, directory.length - 1);
			if (!isMod(mod))
				continue;
			var weeksDir:Null<String> = FluxModFiles.find(Paths.mods(mod), 'data/weeks');
			if (weeksDir == null || !FileSystem.isDirectory(weeksDir))
				continue;
			weeksDir += '/';

			var order:Array<String> = [];
			if (FileSystem.exists(weeksDir + 'weekList.txt'))
				for (week in CoolUtil.coolTextFile(weeksDir + 'weekList.txt'))
				{
					week = week.trim();
					if (week.length > 0 && !order.contains(week) && FileSystem.exists(weeksDir + week + '.json'))
						order.push(week);
				}
			var files:Array<String> = FileSystem.readDirectory(weeksDir);
			files.sort((a, b) -> a < b ? -1 : (a > b ? 1 : 0));
			for (file in files)
			{
				if (!file.toLowerCase().endsWith('.json') || FileSystem.isDirectory(weeksDir + file))
					continue;
				var week:String = file.substr(0, file.length - 5);
				if (!order.contains(week))
					order.push(week);
			}
			for (week in order)
				WeekData.addWeek(week, weeksDir + week + '.json', directory, i, originalLength);
		}
		#end
	}

	/**
	 * El nombre, la descripción y si es global, de `meta.json` (con los nombres de `pack.json`), o null si el
	 * mod no es de NightmareVision o no lo tiene.
	 */
	public static function getPack(folder:String):Dynamic
	{
		#if MODS_ALLOWED
		var meta:Dynamic = readMeta(folder);
		if (meta == null)
			return null;
		return {
			name: text(Reflect.field(meta, 'name')),
			description: text(Reflect.field(meta, 'description')),
			runsGlobally: Reflect.field(meta, 'global') == true
		};
		#else
		return null;
		#end
	}

	/** El ícono del mod para el menú de mods (`iconFile` de meta.json, una imagen de images/), o null. */
	public static function iconPath(folder:String):Null<String>
	{
		#if MODS_ALLOWED
		var meta:Dynamic = readMeta(folder);
		var icon:Null<String> = meta != null ? text(Reflect.field(meta, 'iconFile')) : null;
		if (icon == null)
			return null;
		var path:Null<String> = FluxModFiles.find(Paths.mods(folder), 'images/$icon.png');
		return (path != null && !FileSystem.isDirectory(path)) ? path : null;
		#else
		return null;
		#end
	}

	static function readMeta(folder:String):Dynamic
	{
		#if MODS_ALLOWED
		if (folder == null || folder.length == 0 || !isMod(folder))
			return null;
		var path:String = Paths.mods('$folder/meta.json');
		if (!FileSystem.exists(path))
			return null;
		try
		{
			return tjson.TJSON.parse(File.getContent(path));
		}
		catch (e:Dynamic)
		{
			trace('[Flux NightmareVision] meta.json inválido: $path ($e)');
		}
		#end
		return null;
	}

	static function text(value:Dynamic):Null<String>
	{
		if (value == null)
			return null;
		var str:String = Std.string(value);
		return str.trim().length > 0 ? str : null;
	}

	#if MODS_ALLOWED
	/**
	 * Si la carpeta `root` es de un mod de NightmareVision: `data/stages/<x>/data.json`, `meta.json` con
	 * personajes o semanas en `data/`, o charts de Psych adentro de `songs/<canción>/`. Los mods con
	 * `_polymod_meta.json` son de V-Slice, y los charts de `songs/<canción>/charts/` tienen que ser de
	 * Psych (los de Codename tienen otro formato). Lee como mucho dos charts.
	 */
	static function detect(root:String):Bool
	{
		if (!isDirectory(root) || FileSystem.exists('$root/_polymod_meta.json'))
			return false;

		if (isDirectory('$root/data/stages'))
			for (stage in FileSystem.readDirectory('$root/data/stages'))
				if (FileSystem.exists('$root/data/stages/$stage/data.json'))
					return true;

		if (FileSystem.exists('$root/meta.json') && !FileSystem.exists('$root/pack.json')
			&& (hasJson('$root/data/characters') || hasJson('$root/data/weeks')))
			return true;

		if (!isDirectory('$root/songs'))
			return false;
		var reads:Int = 0;
		for (song in FileSystem.readDirectory('$root/songs'))
		{
			var dir:String = '$root/songs/$song';
			if (!isDirectory(dir) || isDirectory('$dir/song')) // songs/<canción>/song/ es el audio de Codename
				continue;
			var songKey:String = Paths.formatToSongPath(song);
			// versión 1: songs/<canción>/<canción>[-dificultad].json
			for (file in FileSystem.readDirectory(dir))
			{
				if (!file.toLowerCase().endsWith('.json'))
					continue;
				var name:String = Paths.formatToSongPath(file.substr(0, file.length - 5));
				if (name == songKey || name.startsWith(songKey + '-'))
				{
					if (reads++ >= 2)
						return false;
					if (isPsychChart('$dir/$file'))
						return true;
				}
			}
			// después: songs/<canción>/data/ o songs/<canción>/charts/<dificultad>.json
			for (sub in ['data', 'charts'])
			{
				if (!isDirectory('$dir/$sub'))
					continue;
				for (file in FileSystem.readDirectory('$dir/$sub'))
				{
					var lower:String = file.toLowerCase();
					if (!lower.endsWith('.json') || lower == 'events.json')
						continue;
					if (reads++ >= 2)
						return false;
					if (isPsychChart('$dir/$sub/$file'))
						return true;
					break; // los charts de una carpeta son todos del mismo formato
				}
			}
		}
		return false;
	}

	/** Un chart con el formato de Psych (y no de Codename ni de V-Slice). */
	static function isPsychChart(path:String):Bool
	{
		try
		{
			var content:String = File.getContent(path);
			if (content.indexOf('"codenameChart"') >= 0 || content.indexOf('"strumLines"') >= 0)
				return false;
			return content.indexOf('"notes"') >= 0 && content.indexOf('"sectionNotes"') >= 0
				|| content.indexOf('"notes"') >= 0 && content.indexOf('"song"') >= 0 && content.indexOf('"scrollSpeed"') < 0;
		}
		catch (e:Dynamic)
		{
			return false;
		}
	}

	static function hasJson(dir:String):Bool
	{
		if (!isDirectory(dir))
			return false;
		for (file in FileSystem.readDirectory(dir))
			if (file.toLowerCase().endsWith('.json'))
				return true;
		return false;
	}

	static inline function isDirectory(path:String):Bool
		return FileSystem.exists(path) && FileSystem.isDirectory(path);
	#end
}
#end
