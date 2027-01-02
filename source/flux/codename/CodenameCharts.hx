package flux.codename;

#if FLUX_CODENAME
import backend.Song;
import backend.Song.SwagSong;
import haxe.Json;
import haxe.io.Path;

using StringTools;

/** Una canción de Codename ya cargada. */
typedef CodenameSong =
{
	/** El chart de Psych que se está jugando. */
	var song:SwagSong;

	/** El chart como lo ven los scripts: `strumLines`, `events` (también los de events.json), `noteTypes`, `stage`, `scrollSpeed` y `meta`. */
	var chart:Dynamic;

	/** Su carpeta (`mods/<mod>/songs/<canción>`). */
	var folder:String;

	var difficulty:String;

	/** Cuántos eventos de Psych salieron del chart: si no son los mismos, se cambió en el editor. */
	var eventCount:Int;
}

/**
 * Flux Engine: los charts de Codename Engine (`songs/<canción>/charts/<dificultad>.json` y `meta.json`) como uno de Psych.
 *
 * En Codename la cámara y los BPM son eventos sueltos. Los cambios de BPM van en las secciones, como en Psych (se corta una
 * en cada compás y en cada cambio), y la cámara la mueven los eventos en su momento justo (ver `CodenameGame`).
 *
 * Codename también abre los charts del formato viejo de FNF y los de Psych: `normalize` los pasa al suyo.
 */
class CodenameCharts
{
	/** Los tipos de strumLine: el oponente, el jugador y las de más (GF u otro personaje que canta solo). */
	public static inline var OPPONENT:Int = 0;
	public static inline var PLAYER:Int = 1;
	public static inline var ADDITIONAL:Int = 2;

	/** La última canción de Codename que se cargó. */
	static var loaded:CodenameSong = null;

	/** Los datos de Codename de una canción, o null si no es de Codename. */
	public static function infoOf(song:SwagSong):CodenameSong
		return (loaded != null && song != null && loaded.song == song) ? loaded : null;

	/** Si los eventos se cambiaron en el editor de charts: ahí mandan los de Psych. */
	public static function isEdited(info:CodenameSong):Bool
		return info.song.events != null && info.song.events.length != info.eventCount;

	/** En Codename GF está solo si el chart la pone. */
	public static function hidesGirlfriend(song:SwagSong):Bool
	{
		var info:CodenameSong = infoOf(song);
		return info != null && girlfriendLine(info.chart.strumLines) == null;
	}

	/** Los escenarios y los personajes que Codename trae de fábrica con otro nombre. */
	static final RENAMED:Map<String, String> = [
		'stages/mall-evil' => 'mallEvil',
		'stages/school-evil' => 'schoolEvil',
		'characters/pico-speakers' => 'pico-speaker'
	];

	/** El nombre que tiene en Psych un escenario (`stages`) o un personaje (`characters`) de fábrica, si el mod no trae el suyo. */
	public static function psychName(folder:String, name:String):String
	{
		if (!RENAMED.exists('$folder/$name') || FluxCodename.find('data/$folder/$name.xml') != null) return name;
		return RENAMED.get('$folder/$name');
	}

	/** Carga el chart `<carpeta>/charts/<archivo>.json`. */
	public static function load(path:String, metaPath:String, name:String):SwagSong
	{
		var folder:String = Path.directory(Path.directory(path));
		var chart:Dynamic = normalize(CodenameData.parseJson(File.getContent(path)));
		if (chart == null) throw 'Codename: no se entiende el chart $path (los de V-Slice, Codename tampoco los abre).';
		var meta:Dynamic = readJson(metaPath);
		var extra:Dynamic = readJson('$folder/events.json');
		prepare(chart, meta, extra != null ? extra.events : null, name);

		var psych:Dynamic = toPsych(chart, name);
		var song:SwagSong = Song.parseJSON(Json.stringify(psych), path);
		loaded = {
			song: song, chart: chart, folder: folder, difficulty: Path.withoutExtension(Path.withoutDirectory(path)),
			eventCount: song.events == null ? 0 : song.events.length
		};
		return song;
	}

	static function readJson(path:String):Dynamic
	{
		if (path == null || !FileSystem.exists(path)) return null;
		return CodenameData.parseJson(File.getContent(path));
	}

	/** Lo que Codename pone por defecto en un chart: los scripts lo leen de `PlayState.SONG`. */
	static function prepare(chart:Dynamic, meta:Dynamic, extraEvents:Dynamic, name:String):Void
	{
		// el chart puede traer su propio meta, que manda
		var full:Dynamic = {};
		for (source in ([chart.meta, meta] : Array<Dynamic>))
			if (source != null)
				for (field in Reflect.fields(source))
					if (Reflect.field(full, field) == null) Reflect.setField(full, field, Reflect.field(source, field));
		if (full.name == null) full.name = name;
		if (full.displayName == null) full.displayName = full.name;
		if (full.bpm == null || !(CodenameData.num(full.bpm, 0) > 0)) full.bpm = 100;
		if (full.beatsPerMeasure == null) full.beatsPerMeasure = 4;
		if (full.stepsPerBeat == null) full.stepsPerBeat = 4;
		if (full.needsVoices == null) full.needsVoices = true;
		if (full.icon == null) full.icon = 'face';
		if (full.difficulties == null) full.difficulties = [];
		if (full.customValues == null) full.customValues = {};
		chart.meta = full;

		if (!Std.isOfType(chart.strumLines, Array)) chart.strumLines = [];
		if (!Std.isOfType(chart.noteTypes, Array)) chart.noteTypes = [];
		if (chart.scrollSpeed == null) chart.scrollSpeed = 1;
		if (chart.stage == null || Std.string(chart.stage).trim().length == 0) chart.stage = 'stage';
		for (line in (chart.strumLines : Array<Dynamic>))
		{
			if (line == null) continue;
			if (!Std.isOfType(line.notes, Array)) line.notes = [];
			if (!Std.isOfType(line.characters, Array)) line.characters = [];
		}

		// los de events.json valen para todas las dificultades
		var events:Array<Dynamic> = Std.isOfType(chart.events, Array) ? (chart.events : Array<Dynamic>).copy() : [];
		if (Std.isOfType(extraEvents, Array))
			for (event in (extraEvents : Array<Dynamic>)) events.push(event);
		events = [for (event in events) if (event != null && event.name != null) event];
		for (event in events)
			if (!Std.isOfType(event.params, Array)) event.params = [];
		haxe.ds.ArraySort.sort(events, (a, b) -> compare(CodenameData.num(a.time, 0), CodenameData.num(b.time, 0)));
		chart.events = events;
	}

	/**
	 * El chart de una carpeta de Codename, que también puede ser del formato viejo de FNF o de Psych: Codename los abre igual,
	 * con una strumLine para cada lado y la de GF. null si no se entiende.
	 */
	public static function normalize(data:Dynamic):Dynamic
	{
		if (data == null) return null;
		if (Std.isOfType(data.strumLines, Array))
		{
			// los más viejos tienen un número en lugar del nombre del evento
			if (Std.isOfType(data.events, Array))
				for (event in (data.events : Array<Dynamic>))
					if (event != null && event.name == null && event.type != null) event.name = OLD_EVENTS.get(CodenameData.whole(event.type, 0));
			return data;
		}

		var song:Dynamic = data.song != null && !Std.isOfType(data.song, String) ? data.song : data;
		if (!Std.isOfType(song.notes, Array)) return null;
		// en los de Psych 1.0 el carril dice de quién es la nota; en los de antes, de quién es la sección
		var direct:Bool = CodenameData.str(song.format, '').startsWith('psych_v1');
		var keys:Int = flux.keys.FluxKeysData.chartKeys(song, !direct);
		var opponent:String = CodenameData.str(song.player2, 'dad');
		var girlfriend:String = CodenameData.str(song.gf, CodenameData.str(song.gfVersion, CodenameData.str(song.player3, 'gf')));
		var lines:Array<Dynamic> = [
			{characters: [opponent], type: OPPONENT, position: opponent.startsWith('gf') ? 'girlfriend' : 'dad', notes: []},
			{characters: [CodenameData.str(song.player1, 'bf')], type: PLAYER, position: 'boyfriend', notes: []}
		];
		if (keys != 4)
			for (line in lines) line.keyCount = keys;
		if (!opponent.startsWith('gf') && girlfriend != 'none' && girlfriend.length > 0)
			lines.push({characters: [girlfriend], type: ADDITIONAL, position: 'girlfriend', notes: [], visible: false});

		var types:Array<String> = [];
		var old:Array<Dynamic> = Std.isOfType(song.noteTypes, Array) ? song.noteTypes : [];
		function typeOf(name:String):Int
		{
			if (name == null || name.trim().length == 0 || name == 'Default Note') return 0;
			if (!types.contains(name)) types.push(name);
			return types.indexOf(name) + 1;
		}

		var events:Array<Dynamic> = [];
		var bpm:Float = CodenameData.num(song.bpm, 100);
		if (bpm <= 0) bpm = 100;
		var firstBpm:Float = bpm;
		var beats:Float = CodenameData.num(song.beatsPerMeasure, 4);
		var time:Float = 0;
		var player:Bool = false;
		var alt:Bool = false;
		for (section in (song.notes : Array<Dynamic>))
		{
			if (section == null)
			{
				time += 60000 / bpm * beats;
				continue;
			}
			var must:Bool = section.mustHitSection == true;
			if (must != player)
			{
				player = must;
				events.push({name: 'Camera Movement', time: time, params: [must ? 1 : 0]});
			}
			if ((section.altAnim == true) != alt)
			{
				alt = section.altAnim == true;
				var params:Array<Dynamic> = [];
				params.push(alt);
				params.push(false);
				params.push(0);
				events.push({name: 'Alt Animation Toggle', time: time, params: params});
			}
			if (Std.isOfType(section.sectionNotes, Array))
				for (note in (section.sectionNotes : Array<Dynamic>))
				{
					var lane:Int = note == null ? -1 : CodenameData.whole(note[1], -1);
					if (lane < 0) continue;
					var type:Int = 0;
					if (Std.isOfType(note[3], String)) type = typeOf(note[3]);
					else if (old.length > 0) type = typeOf(CodenameData.str(old[(note[3] == null ? Std.int(lane / (keys * 2)) : CodenameData.whole(note[3], 0)) - 1], null));
					var side:Int = lane % (keys * 2);
					var mine:Bool = direct ? side < keys : (side >= keys ? !must : must);
					(lines[mine ? 1 : 0].notes : Array<Dynamic>).push({time: CodenameData.num(note[0], 0), id: lane % keys, sLen: CodenameData.num(note[2], 0), type: type});
				}
			var nextBpm:Float = CodenameData.num(section.bpm, bpm);
			if (section.changeBPM == true && nextBpm > 0 && nextBpm != bpm)
			{
				bpm = nextBpm;
				events.push({name: 'BPM Change', time: time, params: [bpm]});
			}
			time += 60000 / bpm * CodenameData.num(section.sectionBeats, beats);
		}

		return {
			codenameChart: true,
			strumLines: lines,
			noteTypes: types,
			events: events,
			stage: CodenameData.str(song.stage, 'stage'),
			scrollSpeed: CodenameData.num(song.speed, 2),
			meta: {bpm: firstBpm, needsVoices: song.needsVoices != false}
		};
	}

	static final OLD_EVENTS:Map<Int, String> = [
		-1 => 'HScript Call',
		1 => 'Camera Movement',
		2 => 'BPM Change',
		3 => 'Alt Animation Toggle'
	];

	/** El chart (con lo que pone `prepare`) como un JSON de Psych 1.0. */
	public static function toPsych(chart:Dynamic, name:String):Dynamic
	{
		var lines:Array<Dynamic> = chart.strumLines;
		var player:Dynamic = lineOf(lines, PLAYER);
		var opponent:Dynamic = lineOf(lines, OPPONENT);
		var speed:Float = CodenameData.num(chart.scrollSpeed, 1);
		var bpm:Float = CodenameData.num(chart.meta.bpm, 100);
		var events:Array<Dynamic> = chart.events;

		var clock:CodenameClock = new CodenameClock(bpm);
		for (event in events)
			if (event.name == 'BPM Change') clock.change(CodenameData.num(event.time, 0), CodenameData.num(param(event, 0), bpm));

		// las teclas del jugador; el oponente puede tener otras
		var keys:Int = keysOf(player != null ? player : opponent);
		var converted:Dynamic = CodenameData.events(events, lines, speed, bpm);
		var notes:Array<Array<Dynamic>> = [];
		collectNotes(chart, player, lines.indexOf(player), keys, 0, converted.alt, notes);
		collectNotes(chart, opponent, lines.indexOf(opponent), keys, keys, converted.alt, notes);
		haxe.ds.ArraySort.sort(notes, (a, b) -> compare(a[0], b[0]));

		var last:Float = notes.length == 0 ? 0 : notes[notes.length - 1][0];
		if (events.length > 0) last = Math.max(last, CodenameData.num(events[events.length - 1].time, 0));

		var beatsPerMeasure:Int = CodenameData.whole(chart.meta.beatsPerMeasure, 4);
		var girlfriend:String = firstCharacter(girlfriendLine(lines));
		var result:Dynamic = {
			song: CodenameData.str(chart.meta.displayName, name),
			notes: sections(notes, events, lines, clock, last, beatsPerMeasure < 1 ? 4 : beatsPerMeasure),
			events: converted.events,
			bpm: clock.bpmAt(0),
			needsVoices: chart.meta.needsVoices != false,
			speed: speed,
			offset: 0,
			player1: psychName('characters', orElse(firstCharacter(player), 'bf')),
			player2: psychName('characters', orElse(firstCharacter(opponent), 'dad')),
			gfVersion: psychName('characters', orElse(girlfriend, 'gf')),
			stage: psychName('stages', CodenameData.str(chart.stage, 'stage')),
			format: 'psych_v1'
		};
		if (keys != 4) result.keyCount = keys;
		return result;
	}

	static inline function orElse(value:String, fallback:String):String
		return value != null ? value : fallback;

	/** La primera strumLine de un tipo, o null. */
	public static function lineOf(lines:Array<Dynamic>, type:Int):Dynamic
	{
		for (line in lines)
			if (line != null && CodenameData.whole(line.type, OPPONENT) == type) return line;
		return null;
	}

	/** La strumLine de GF: la primera de más que está en su lugar. */
	public static function girlfriendLine(lines:Array<Dynamic>):Dynamic
	{
		var player:Dynamic = lineOf(lines, PLAYER);
		var opponent:Dynamic = lineOf(lines, OPPONENT);
		for (line in lines)
		{
			if (line == null || line == opponent || line == player || firstCharacter(line) == null) continue;
			if (CodenameData.roleOf([line], 0) == 'gf') return line;
		}
		return null;
	}

	/** Quién es en Psych el primer personaje de una strumLine ("dad", "bf" o "gf"), o null si es de más. */
	public static function mainRole(lines:Array<Dynamic>, index:Int):String
	{
		var line:Dynamic = lines == null || index < 0 || index >= lines.length ? null : lines[index];
		if (line == null) return null;
		if (line == lineOf(lines, PLAYER)) return 'bf';
		if (line == lineOf(lines, OPPONENT)) return 'dad';
		return line == girlfriendLine(lines) ? 'gf' : null;
	}

	public static function firstCharacter(line:Dynamic):String
	{
		if (line == null || !Std.isOfType(line.characters, Array)) return null;
		var characters:Array<Dynamic> = line.characters;
		return characters.length == 0 ? null : CodenameData.str(characters[0], null);
	}

	/** Cuántas teclas tiene una strumLine. */
	public static function keysOf(line:Dynamic):Int
	{
		var keys:Int = line == null ? 4 : CodenameData.whole(line.keyCount, 4);
		return keys < 1 ? 4 : keys;
	}

	/** El carril de una nota si se juega con otra cantidad de teclas; -1 si no tiene lugar. */
	public static function laneOf(id:Int, from:Int, to:Int):Int
	{
		if (id < 0 || id >= from) return -1;
		return from == to ? id : (from < to ? columnsOf(from, to)[id] : Std.int(id * to / from));
	}

	/**
	 * En qué columna va cada tecla de una `strumLine` que tiene menos (`from`) que la partida (`to`): en una de su misma dirección, sin
	 * cambiar el orden si se puede. null si tiene las mismas o más.
	 */
	public static function columnsOf(from:Int, to:Int):Array<Int>
	{
		if (from >= to) return null;
		var own:Array<Int> = flux.keys.FluxKeysData.layout(from);
		var all:Array<Int> = flux.keys.FluxKeysData.layout(to);
		var result:Array<Int> = [];
		for (i in 0...from)
		{
			var last:Int = i == 0 ? -1 : result[i - 1];
			var column:Int = -1;
			for (k in 0...to)
				if (all[k] == own[i] && !result.contains(k) && (column < 0 || (column < last && k > last))) column = k;
			result.push(column);
		}
		for (i in 0...from)
			for (k in 0...to)
				if (result[i] < 0 && !result.contains(k)) result[i] = k; // (no hay una de esa dirección)
		return result;
	}

	static function collectNotes(chart:Dynamic, line:Dynamic, index:Int, keys:Int, offset:Int, alt:Array<Dynamic>, output:Array<Array<Dynamic>>):Void
	{
		if (line == null) return;
		var types:Array<Dynamic> = chart.noteTypes;
		var from:Int = keysOf(line);
		var toggles:Array<Dynamic> = [for (toggle in alt) if (toggle.line == index) toggle];
		for (note in (line.notes : Array<Dynamic>))
		{
			if (note == null) continue;
			var lane:Int = laneOf(CodenameData.whole(note.id, 0), from, keys);
			if (lane < 0) continue;
			var time:Float = CodenameData.num(note.time, 0);
			var type:Int = CodenameData.whole(note.type, 0);
			var kind:String = type > 0 && type <= types.length ? kindOf(CodenameData.str(types[type - 1], '')) : '';
			if (kind.length == 0 && altAt(toggles, time)) kind = 'Alt Animation';
			var entry:Array<Dynamic> = [];
			entry.push(time);
			entry.push(lane + offset);
			entry.push(CodenameData.num(note.sLen, 0));
			entry.push(kind);
			output.push(entry);
		}
	}

	/** Los tipos de nota que trae Codename, con el nombre que tienen en Psych. */
	public static function kindOf(name:String):String
	{
		return switch (name)
		{
			case 'No Anim Note': 'No Animation';
			case 'Alt Anim Note': 'Alt Animation';
			default: name;
		}
	}

	static function altAt(toggles:Array<Dynamic>, time:Float):Bool
	{
		var enabled:Bool = false;
		for (toggle in toggles)
		{
			if (toggle.time > time) break;
			enabled = toggle.enabled == true;
		}
		return enabled;
	}

	static function sections(notes:Array<Array<Dynamic>>, events:Array<Dynamic>, lines:Array<Dynamic>, clock:CodenameClock, last:Float,
		beatsPerMeasure:Int):Array<Dynamic>
	{
		// en qué pasos se corta, y a qué momento de la canción corresponde cada uno
		var times:Map<Int, Float> = [];
		var end:Int = Math.ceil(clock.stepAt(last)) + beatsPerMeasure * 4;
		var measure:Int = 0;
		while (measure < end)
		{
			times.set(measure, clock.timeAt(measure));
			measure += beatsPerMeasure * 4;
		}
		for (change in clock.changes)
			times.set(Math.round(change.step), change.time);
		var steps:Array<Int> = [for (step in times.keys()) step];
		steps.sort((a, b) -> a - b);

		var result:Array<Dynamic> = [];
		// hasta el primer movimiento, Codename mira a la primera strumLine
		var role:String = CodenameData.roleOf(lines, 0);
		var moves:Array<Dynamic> = [for (event in events) if (event.name == 'Camera Movement') event];
		var nextMove:Int = 0;
		var bpm:Float = clock.bpmAt(0);
		var next:Int = 0;
		for (i in 0...steps.length)
		{
			var step:Int = steps[i];
			var start:Float = times.get(step);
			while (nextMove < moves.length && CodenameData.num(moves[nextMove].time, 0) <= start + 10)
				role = CodenameData.roleOf(lines, param(moves[nextMove++], 0));
			var currentBpm:Float = clock.bpmAt(start);
			var limit:Float = i + 1 < steps.length ? times.get(steps[i + 1]) : Math.POSITIVE_INFINITY;
			var list:Array<Dynamic> = [];
			while (next < notes.length && (notes[next][0] : Float) < limit)
				list.push(notes[next++]);
			result.push({
				sectionNotes: list,
				sectionBeats: ((i + 1 < steps.length ? steps[i + 1] : step + beatsPerMeasure * 4) - step) / 4,
				// (gfSection no: en Psych las notas del oponente las cantaría ella)
				mustHitSection: role == 'bf',
				changeBPM: currentBpm != bpm,
				bpm: currentBpm
			});
			bpm = currentBpm;
		}
		return result;
	}

	public static function param(event:Dynamic, index:Int):Dynamic
	{
		if (event == null || !Std.isOfType(event.params, Array)) return null;
		var params:Array<Dynamic> = event.params;
		return index < params.length ? params[index] : null;
	}

	static inline function compare(a:Float, b:Float):Int
		return a < b ? -1 : (a > b ? 1 : 0);
}

/** Los cambios de BPM de una canción: en qué paso va cada momento, y al revés. */
class CodenameClock
{
	public var changes(default, null):Array<{time:Float, step:Float, bpm:Float}> = [];

	public function new(bpm:Float)
		changes.push({time: 0, step: 0, bpm: bpm});

	/** Hay que agregarlos en orden. */
	public function change(time:Float, bpm:Float):Void
	{
		if (bpm <= 0) return;
		if (time <= 0) changes[0].bpm = bpm;
		else if (bpm != changes[changes.length - 1].bpm) changes.push({time: time, step: stepAt(time), bpm: bpm});
	}

	public function stepAt(time:Float):Float
	{
		var change = changes[0];
		for (item in changes)
			if (item.time <= time) change = item;
		return change.step + (time - change.time) * change.bpm / 15000;
	}

	public function timeAt(step:Float):Float
	{
		var change = changes[0];
		for (item in changes)
			if (item.step <= step) change = item;
		return change.time + (step - change.step) * 15000 / change.bpm;
	}

	public function bpmAt(time:Float):Float
	{
		var change = changes[0];
		for (item in changes)
			if (item.time <= time + 0.001) change = item;
		return change.bpm;
	}
}
#end
