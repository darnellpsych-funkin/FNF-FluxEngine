package flux.codename;

#if FLUX_CODENAME
import backend.Song.SwagSong;
import backend.WeekData;
import flux.codename.CodenameCharts.CodenameSong;
import haxe.io.Path;
import openfl.media.Sound;

using StringTools;

/**
 * Flux Engine: las canciones de los mods de Codename Engine, sin convertir nada.
 *
 * Cada una es una carpeta de `songs/` con `charts/<dificultad>.json`, `meta.json` y el audio en `song/`. En Codename el nombre de
 * la carpeta puede tener espacios y mayúsculas ("Too Slow"); en Psych esa canción es `too-slow`.
 */
class CodenameSongs
{
	/** Dónde guarda el editor de charts (Ctrl+S) la última que se cargó: al lado de la original, con el nombre de Psych. */
	public static var lastChartPath(default, null):String = null;

	/** Lo llama Song.getChart con "mi-cancion-hard" y "mi-cancion". null si no es una canción de Codename. */
	public static function getChart(jsonInput:String, ?folder:String):SwagSong
	{
		if (folder == null) folder = jsonInput;
		var key:String = Paths.formatToSongPath(folder);
		var input:String = Paths.formatToSongPath(jsonInput);
		if (key.length == 0 || !input.startsWith(key)) return null; // por ejemplo "events"

		var postfix:String = input.substr(key.length);
		var wanted:String = null;
		if (postfix.length == 0) wanted = Paths.formatToSongPath(Difficulty.getDefault());
		else if (postfix.charAt(0) == '-') wanted = postfix.substr(1);
		if (wanted == null || wanted.length == 0) return null;

		var dir:String = folderOf(key);
		if (dir == null) return null;
		var names:Array<String> = chartsIn(dir);
		var chosen:String = null;
		for (name in names)
			if (Paths.formatToSongPath(name) == wanted) chosen = name;
		if (chosen == null && names.length == 1) chosen = names[0];
		if (chosen == null)
			throw 'Codename: no hay chart para la dificultad "$wanted" de "$folder".\nLas que trae: ${names.join(', ')}.';

		var song:SwagSong = CodenameCharts.load('$dir/charts/$chosen.json', '$dir/meta.json', Path.withoutDirectory(dir));
		song.song = titleOf(folder, song.song);
		lastChartPath = '$dir/charts/$input.json';
		trace('[SK Codename] $dir ($chosen)');
		return song;
	}

	/** Las carpetas `songs/` donde buscar: la del mod actual primero. */
	static function roots():Array<String>
	{
		var found:Array<String> = Mods.directoriesWithFile('assets/', 'songs/');
		found.reverse();
		var result:Array<String> = [];
		for (dir in found)
		{
			while (dir.endsWith('/')) dir = dir.substr(0, dir.length - 1);
			if (!result.contains(dir) && FileSystem.exists(dir) && FileSystem.isDirectory(dir)) result.push(dir);
		}
		return result;
	}

	/** La carpeta de una canción de Codename (con su ruta), o null. */
	public static function folderOf(name:String):String
	{
		var key:String = Paths.formatToSongPath(name);
		for (root in roots())
			for (entry in FileSystem.readDirectory(root))
				if (Paths.formatToSongPath(entry) == key && isSong('$root/$entry')) return '$root/$entry';
		return null;
	}

	/** Si una carpeta es una canción de Codename: tiene `charts/` con algún chart. */
	public static function isSong(dir:String):Bool
		return FileSystem.exists('$dir/charts') && FileSystem.isDirectory('$dir/charts') && chartsIn(dir).length > 0;

	/** Las dificultades que trae una canción, por el nombre de sus charts. */
	public static function chartsIn(dir:String):Array<String>
	{
		if (!FileSystem.exists('$dir/charts') || !FileSystem.isDirectory('$dir/charts')) return [];
		var names:Array<String> = [];
		for (file in FileSystem.readDirectory('$dir/charts'))
			if (Path.extension(file).toLowerCase() == 'json' && !FileSystem.isDirectory('$dir/charts/$file'))
				names.push(Path.withoutExtension(file));
		return CodenameData.sortDifficulties(names);
	}

	/** Las dificultades de una canción en el orden de su `meta.json`. */
	public static function difficultiesOf(dir:String):Array<String>
	{
		var charts:Array<String> = chartsIn(dir);
		var meta:Dynamic = readMeta(dir);
		if (meta == null || !Std.isOfType(meta.difficulties, Array)) return charts;
		var result:Array<String> = [];
		for (name in (meta.difficulties : Array<Dynamic>))
			for (chart in charts)
				if (Paths.formatToSongPath(chart) == Paths.formatToSongPath(Std.string(name)) && !result.contains(chart)) result.push(chart);
		return result.length > 0 ? result : charts;
	}

	#if FLUX_CODENAME_SCRIPTS
	/** Los scripts de la carpeta de la canción y los que valen para todas, en el orden en que los carga Codename. */
	public static function scriptsOf(song:SwagSong):Array<String>
	{
		var info:CodenameCharts.CodenameSong = CodenameCharts.infoOf(song);
		if (info == null) return [];
		var songs:String = Path.directory(info.folder);
		var result:Array<String> = [];
		for (folder in ['${info.folder}/scripts', '${info.folder}/scripts/${info.difficulty}', '${Path.directory(songs)}/data/charts', songs])
			for (path in CodenameScript.inFolder(folder)) result.push(path);
		return result;
	}
	#end

	public static function readMeta(dir:String):Dynamic
		return FileSystem.exists('$dir/meta.json') ? CodenameData.parseJson(File.getContent('$dir/meta.json')) : null;

	/** Freeplay: una semana junta las dificultades de todas sus canciones; quedan solo las que tiene esta. */
	public static function fixDifficulties(songName:String):Void
	{
		var dir:String = folderOf(songName);
		if (dir == null) return;
		var own:Array<String> = [for (name in difficultiesOf(dir)) Paths.formatToSongPath(name)];
		var list:Array<String> = backend.Difficulty.list.filter(diff -> own.contains(Paths.formatToSongPath(diff)));
		if (list.length > 0 && list.length < backend.Difficulty.list.length) backend.Difficulty.list = list;
	}

	/** El nombre como está en la semana ("Mi Canción"), si coincide con la carpeta: de ahí salen el puntaje y los scripts. */
	static function titleOf(folder:String, title:String):String
	{
		var key:String = Paths.formatToSongPath(folder);
		if (title != null && Paths.formatToSongPath(title) == key) return title;
		for (week in WeekData.weeksLoaded)
		{
			if (week == null || week.songs == null) continue;
			for (song in week.songs)
				if (Paths.formatToSongPath(Std.string(song[0])) == key) return Std.string(song[0]);
		}
		return folder;
	}

	//
	// El audio: song/Inst.ogg y song/Voices.ogg, o con un sufijo y la dificultad (Voices-Player-hard.ogg)
	//

	/** El instrumental de la canción, o null si no es de Codename. */
	public static function inst(song:SwagSong):Sound
	{
		var info:CodenameSong = CodenameCharts.infoOf(song);
		return info == null ? null : sound(info, 'Inst' + CodenameData.str(info.chart.meta.instSuffix, ''));
	}

	/**
	 * Las voces de un lado. En Codename cada strumLine puede tener las suyas (`vocalsSuffix`) y además están las de todos: si el
	 * jugador no tiene las suyas, van esas.
	 */
	public static function voices(song:SwagSong, player:Bool):Sound
	{
		var info:CodenameSong = CodenameCharts.infoOf(song);
		if (info == null) return null;
		var own:Sound = lineVoices(info, CodenameCharts.lineOf(info.chart.strumLines, player ? CodenameCharts.PLAYER : CodenameCharts.OPPONENT));
		if (own != null || !player) return own;
		return commonVoices(info);
	}

	/** Las voces de todos (`Voices.ogg`), si la canción las usa. */
	public static function commonVoices(info:CodenameSong):Sound
		return info.chart.meta.needsVoices == false ? null : sound(info, 'Voices' + CodenameData.str(info.chart.meta.vocalsSuffix, ''));

	/** Las voces propias de una strumLine, o null. */
	public static function lineVoices(info:CodenameSong, line:Dynamic):Sound
	{
		var suffix:String = line == null ? null : CodenameData.str(line.vocalsSuffix, null);
		return suffix == null || suffix.trim().length == 0 ? null : sound(info, 'Voices$suffix');
	}

	/**
	 * Las voces que no entran en las dos pistas de Psych: las de todos, si el jugador tiene las suyas, y las de GF o las de un
	 * personaje de más.
	 */
	public static function extraVoices(info:CodenameSong):Array<Sound>
	{
		var lines:Array<Dynamic> = info.chart.strumLines;
		var main:Array<Dynamic> = [CodenameCharts.lineOf(lines, CodenameCharts.PLAYER), CodenameCharts.lineOf(lines, CodenameCharts.OPPONENT)];
		var result:Array<Sound> = [];
		if (lineVoices(info, main[0]) != null) result.push(commonVoices(info));
		var used:Array<String> = [for (line in main) line == null ? null : CodenameData.str(line.vocalsSuffix, null)];
		for (line in lines)
		{
			if (line == null || main.contains(line) || used.contains(CodenameData.str(line.vocalsSuffix, null))) continue;
			used.push(CodenameData.str(line.vocalsSuffix, null));
			result.push(lineVoices(info, line));
		}
		return [for (sound in result) if (sound != null) sound];
	}

	/** El audio por el nombre de la canción: lo usan Paths.inst y Paths.voices (Freeplay y el editor de charts). */
	public static function named(song:String, voices:Bool, ?postfix:String):Sound
	{
		var current:SwagSong = PlayState.SONG;
		var info:CodenameSong = CodenameCharts.infoOf(current);
		if (info == null || Paths.formatToSongPath(song) != Paths.formatToSongPath(current.song)) return null;
		if (!voices) return inst(current);
		return switch (postfix)
		{
			case null, '': CodenameSongs.voices(current, true);
			case 'Opponent': CodenameSongs.voices(current, false);
			case 'Player': null;
			default: sound(info, 'Voices-$postfix');
		}
	}

	static function sound(info:CodenameSong, name:String):Sound
	{
		var result:Sound = load('${info.folder}/song/$name-${info.difficulty}.ogg');
		return result != null ? result : load('${info.folder}/song/$name.ogg');
	}

	static function load(path:String):Sound
	{
		#if FLUX_AUDIO
		path = flux.audio.FluxAudio.findFile(path); // también .mp3, .wav, .flac...
		if (path == null) return null;
		#else
		if (!FileSystem.exists(path)) return null;
		#end
		if (!Paths.currentTrackedSounds.exists(path))
			Paths.currentTrackedSounds.set(path, #if FLUX_AUDIO flux.audio.FluxAudio.load(path) #else Sound.fromFile(path) #end);
		Paths.localTrackedAssets.push(path);
		return Paths.currentTrackedSounds.get(path);
	}
}
#end
