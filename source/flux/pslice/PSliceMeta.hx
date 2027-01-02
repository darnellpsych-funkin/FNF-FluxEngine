package flux.pslice;

#if FLUX_PSLICE
import backend.Song;
import backend.WeekData;

using StringTools;

/**
 * El `metadata.json` de una canción de P-Slice (`data/<canción>/metadata.json`, el de FreeplayMeta de P-Slice). Flux usa:
 *
 *  - `allowErectVariants`: Erect y Nightmare son otra canción, `<canción>-erect`, con sus charts y su audio.
 *  - `altInstrumentalSongs`: otros instrumentales, que se eligen en Freeplay con TAB.
 *  - `songRating`: la dificultad en número, al lado del nombre de la dificultad.
 *  - `freeplayPrevStart`: desde qué segundo suena la canción en Freeplay.
 *  - Las dificultades que tiene la canción, si la semana no dice cuáles son.
 *
 * Lo demás (`freeplayCharacter`, `albumId`...) es del Freeplay de V-Slice.
 */
class PSliceMeta
{
	/** De 0 a 99, o -1 si no dice. */
	public var rating(default, null):Int = -1;
	public var erectVariants(default, null):Bool = false;

	/** Las canciones de donde salen los otros instrumentales. */
	public var instrumentals(default, null):Array<String> = [];

	/** En segundos. */
	public var previewStart(default, null):Float = 0;

	static var cache:Map<String, PSliceMeta> = new Map<String, PSliceMeta>();

	function new(data:Dynamic)
	{
		if (Std.isOfType(data.songRating, Float) || Std.isOfType(data.songRating, Int))
			rating = Std.int(data.songRating);
		erectVariants = data.allowErectVariants == true;
		if (data.freeplayPrevStart != null)
			previewStart = Math.max(0, Std.parseFloat(Std.string(data.freeplayPrevStart)));
		if (Math.isNaN(previewStart))
			previewStart = 0;
		if (data.altInstrumentalSongs != null)
			instrumentals = [for (song in Std.string(data.altInstrumentalSongs).split(',')) if (song.trim().length > 0) song.trim()];
	}

	/** El de una canción (en el mod que está puesto), o null si no tiene. */
	public static function of(song:String):PSliceMeta
	{
		if (song == null)
			return null;
		var file:String = 'data/${Paths.formatToSongPath(song)}/metadata.json';
		var key:String = Mods.currentModDirectory + '|' + file;
		if (cache.exists(key))
			return cache.get(key);

		var meta:PSliceMeta = null;
		var text:String = Paths.getTextFromFile(file);
		if (text != null && text.length > 0)
		{
			try
			{
				var data:Dynamic = tjson.TJSON.parse(text);
				// otros engines también tienen un metadata.json, con otras cosas
				if (data != null && (Reflect.hasField(data, 'songRating') || Reflect.hasField(data, 'allowErectVariants') || Reflect.hasField(data, 'freeplayCharacter')))
					meta = new PSliceMeta(data);
			}
			catch (e:Dynamic)
			{
				trace('[P-Slice] $file: $e');
			}
		}
		cache.set(key, meta);
		return meta;
	}

	/** Vuelve a leerlos (al abrir Freeplay: el editor pudo cambiar alguno). */
	public static function clear():Void
		cache = new Map<String, PSliceMeta>();

	// ----- Erect y Nightmare -----

	static inline var SUFFIX:String = '-erect';

	static function isErect(difficulty:String):Bool
	{
		difficulty = difficulty != null ? difficulty.trim().toLowerCase() : '';
		return difficulty == 'erect' || difficulty == 'nightmare';
	}

	static function hasSong(song:String):Bool
		return Paths.fileExists('data/${Paths.formatToSongPath(song)}/metadata.json', TEXT) || charts(song).length > 0;

	/** Qué canción hay que cargar para esa dificultad: "Blammed" en Nightmare es "Blammed-erect". */
	public static function songFor(song:String, difficulty:String):String
	{
		if (!isErect(difficulty))
			return song;
		var meta:PSliceMeta = of(song);
		return meta != null && meta.erectVariants && !charts(song).contains(difficulty.trim().toLowerCase()) && hasSong(song + SUFFIX) ? song + SUFFIX : song;
	}

	/** Las canciones de una semana en esa dificultad: en Erect y Nightmare, las versiones Erect (las que no tienen no van). */
	public static function storySongs(songs:Array<String>, difficulty:String):Array<String>
	{
		forgetInstrumental();
		clear();
		if (!isErect(difficulty))
			return songs;
		var list:Array<String> = [];
		for (song in songs)
		{
			var name:String = songFor(song, difficulty);
			if (name != song || of(song) == null || charts(song).contains(difficulty.trim().toLowerCase()))
				list.push(name);
		}
		return list.length > 0 ? list : songs;
	}

	/** Al cambiar la dificultad en la pausa: la canción que se está jugando puede ser la Erect, y la dificultad nueva no. */
	public static function switchDifficulty(song:String, difficulty:String):String
	{
		var loaded:String = Song.loadedSongName;
		if (loaded == null || of(loaded) == null)
			return song;
		if (loaded.toLowerCase().endsWith(SUFFIX))
		{
			var base:String = loaded.substr(0, loaded.length - SUFFIX.length);
			var meta:PSliceMeta = of(base);
			if (meta != null && meta.erectVariants)
				return songFor(base, difficulty);
		}
		return songFor(loaded, difficulty);
	}

	/** Si es la versión Erect de otra canción: se llega desde la otra, así que no sale aparte en Freeplay. */
	public static function isVariant(song:String):Bool
	{
		var path:String = Paths.formatToSongPath(song);
		if (!path.endsWith(SUFFIX) || of(song) == null)
			return false;
		var meta:PSliceMeta = of(path.substr(0, path.length - SUFFIX.length));
		return meta != null && meta.erectVariants && charts(song).filter(difficulty -> !isErect(difficulty) && difficulty != 'normal').length == 0;
	}

	// ----- Dificultades -----

	/** Las dificultades que tienen chart, en orden: fácil, normal, difícil y las demás. */
	static function charts(song:String):Array<String>
	{
		var found:Array<String> = [];
		var path:String = Paths.formatToSongPath(song);
		for (folder in Mods.directoriesWithFile(Paths.getSharedPath(), 'data/$path/'))
			if (FileSystem.exists(folder) && FileSystem.isDirectory(folder))
				for (file in FileSystem.readDirectory(folder))
				{
					var name:String = file.toLowerCase();
					if (!name.endsWith('.json') || !name.startsWith(path))
						continue;
					name = name.substr(path.length, name.length - path.length - '.json'.length);
					var difficulty:String = name.length == 0 ? 'normal' : (name.startsWith('-') ? name.substr(1) : null);
					if (difficulty != null && difficulty.length > 0 && !found.contains(difficulty))
						found.push(difficulty);
				}
		var order:Array<String> = [for (difficulty in ['easy', 'normal', 'hard']) if (found.contains(difficulty)) difficulty];
		found.sort((a, b) -> a < b ? -1 : (a > b ? 1 : 0));
		return order.concat([for (difficulty in found) if (!order.contains(difficulty)) difficulty]);
	}

	/** Después de `Difficulty.loadFromWeek()`: deja las que de verdad tiene esa canción de P-Slice. */
	public static function fixDifficulties(song:String):Void
	{
		var meta:PSliceMeta = of(song);
		if (meta == null)
			return;
		var own:Array<String> = charts(song);
		var week:WeekData = WeekData.getCurrentWeek();
		var fromWeek:Bool = week != null && week.difficulties != null && week.difficulties.trim().length > 0;

		var list:Array<String> = fromWeek ? Difficulty.list : [for (difficulty in own) difficulty.charAt(0).toUpperCase() + difficulty.substr(1)];
		if (!fromWeek && meta.erectVariants)
			for (difficulty in charts(song + SUFFIX))
				if (isErect(difficulty))
					list.push(difficulty.charAt(0).toUpperCase() + difficulty.substr(1));
		if (meta.erectVariants && !hasSong(song + SUFFIX))
			list = list.filter(difficulty -> !isErect(difficulty) || own.contains(difficulty.trim().toLowerCase()));
		if (list.length > 0)
			Difficulty.list = list;
	}

	// ----- Instrumentales -----

	/** El instrumental elegido para la próxima canción (el nombre de otra canción), o null si va el suyo. */
	public static var instrumental(default, null):String = null;

	static var instrumentalFor:String = null;

	/** Los que existen, de esa canción. */
	static function choices(song:String):Array<String>
	{
		var meta:PSliceMeta = of(song);
		return meta == null ? [] : meta.instrumentals.filter(other -> Paths.fileExists('${Paths.formatToSongPath(other)}/Inst.${Paths.SOUND_EXT}', SOUND, false, 'songs'));
	}

	/** Pasa al instrumental que sigue. Devuelve false si la canción no tiene otros. */
	public static function nextInstrumental(song:String):Bool
	{
		var list:Array<String> = choices(song);
		if (list.length == 0)
			return false;
		var index:Int = instrumentalFor == song ? list.indexOf(instrumental) : -1;
		instrumental = index + 1 < list.length ? list[index + 1] : null;
		instrumentalFor = song;
		return true;
	}

	/** Para el texto de abajo de Freeplay, o null si la canción no tiene otros instrumentales. */
	public static function instrumentalText(song:String, key:String = 'TAB'):String
	{
		if (choices(song).length == 0)
			return null;
		var text:String = Language.getPhrase('freeplay_instrumental', 'Press TAB to change the Instrumental: {1}',
			[instrumentalFor == song && instrumental != null ? instrumental : Language.getPhrase('freeplay_instrumental_default', 'Default')]);
		return text.replace('TAB', key); // (con mixes, TAB elige con quién jugar)
	}

	/** Al empezar una canción desde Freeplay: olvida el instrumental si era de otra. */
	public static function useInstrumentalOf(song:String):Void
		if (instrumentalFor != song)
			instrumental = null;

	/** Al empezar una semana, o en los editores. */
	public static function forgetInstrumental():Void
		instrumental = null;

	/** De dónde sale el Inst de la canción que se juega. */
	public static function instOf(song:String):String
		return instrumental != null ? instrumental : song;
}
#end
