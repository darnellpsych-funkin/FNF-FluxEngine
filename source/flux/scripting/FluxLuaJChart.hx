package flux.scripting;

#if LUAJ_ALLOWED
import backend.Song;
import flux.FluxFiles;

/** Una nota de `chart()` */
typedef FluxLuaJNote =
{
	var time:Float;     // en milisegundos
	var beat:Float;
	var lane:Int;       // de 0 a 3
	var length:Float;   // en milisegundos (0 si no es larga)
	var player:Bool;    // es del jugador?
	var type:String;
}

/**
 * `chart()` de los `.luajxx`: las notas de la canción (o las de un archivo) en una sola lista, con el
 * beat de cada una.
 */
class FluxLuaJChart
{
	/** `path` es un chart de Psych (.json) o de los que lee Moonchart (.osu, .sm, .ssc, .qua). null: el de la canción. */
	public static function read(?path:String, ?difficulty:String):Dynamic
	{
		var song:SwagSong = path == null ? PlayState.SONG : load(path, difficulty);
		if (song == null)
			throw path == null ? 'no hay ninguna canción' : 'no se pudo leer el chart "$path"';
		return flatten(song);
	}

	/** Pasa un chart de Psych (con secciones) a una sola lista. */
	public static function flatten(song:Dynamic):Dynamic
	{
		var notes:Array<FluxLuaJNote> = [];
		var sections:Array<Dynamic> = song.notes != null ? song.notes : [];
		var bpm:Float = song.bpm;
		var start:Float = 0; // dónde empieza la sección
		var startBeat:Float = 0;
		for (section in sections)
		{
			if (section.changeBPM && section.bpm > 0)
				bpm = section.bpm;
			var crochet:Float = 60000 / bpm;
			var list:Array<Dynamic> = section.sectionNotes != null ? section.sectionNotes : [];
			for (data in list)
			{
				var note:Array<Dynamic> = data;
				var lane:Int = Std.int(note[1]);
				if (lane < 0) // los eventos de los charts viejos
					continue;
				var type:Dynamic = note[3];
				notes.push({
					time: note[0],
					beat: startBeat + (note[0] - start) / crochet,
					lane: lane % 4,
					length: note[2] != null ? note[2] : 0,
					player: lane < 4,
					type: Std.isOfType(type, String) ? type : ''
				});
			}
			var beats:Float = section.sectionBeats > 0 ? section.sectionBeats : 4;
			start += beats * crochet;
			startBeat += beats;
		}
		notes.sort((a, b) -> a.time < b.time ? -1 : (a.time > b.time ? 1 : 0));
		return {song: song.song, bpm: song.bpm, speed: song.speed, notes: notes};
	}

	static function load(path:String, difficulty:String):SwagSong
	{
		var file:String = FluxLuaJHooks.findFile(path);
		if (file == null)
			throw 'no existe el chart "$path"';
		if (path.toLowerCase().endsWith('.json'))
			return Song.parseJSON(FluxFiles.getContent(file), path);
		#if MOONCHART_ALLOWED
		return flux.moonchart.FluxMoonchart.readFile(file, difficulty);
		#else
		throw 'este engine se compiló sin Moonchart (MOONCHART_ALLOWED)';
		#end
	}
}
#end
