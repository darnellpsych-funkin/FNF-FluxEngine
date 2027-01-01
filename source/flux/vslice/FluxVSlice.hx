package flux.vslice;

#if FLUX_VSLICE
import backend.Song;
import haxe.Json;
import openfl.media.Sound;
import states.editors.content.VSlice;

using StringTools;

/** Una canción de V-Slice registrada desde un level (semana) */
typedef VSliceSongRef =
{
	var id:String;                       // carpeta en data/songs/
	var variations:Map<String, String>;  // dificultad -> variación ('' = la normal)
}

/**
 * Compatibilidad con mods de V-Slice, fase 1: canciones.
 *
 * Si no existe el chart de Psych, Song.getChart() llama a FluxVSlice.getChart(),
 * que busca el formato de V-Slice:
 *   data/songs/<id>/<id>-metadata[-variacion].json
 *   data/songs/<id>/<id>-chart[-variacion].json
 * y lo convierte con el convertidor de V-Slice que trae Psych (VSlice.convertToPsych).
 *
 * El audio se busca con los nombres de V-Slice:
 *   songs/<id>/Inst[-instrumental].ogg
 *   songs/<id>/Voices-<personaje>[-variacion].ogg
 *
 * Las variaciones con dificultades propias (erect, nightmare) se juntan con la
 * canción normal; las que repiten dificultades (pico, bf) salen aparte en Freeplay
 * con su propio nombre, por ejemplo "Bopeebo (Pico Mix)".
 */
class FluxVSlice
{
	/** nombre formateado de la canción en Freeplay -> canción de V-Slice */
	public static var songLookup:Map<String, VSliceSongRef> = new Map();

	public static function registerSong(displayName:String, ref:VSliceSongRef)
		songLookup.set(Paths.formatToSongPath(displayName), ref);

	/** Freeplay: una semana de V-Slice junta las dificultades de todas sus canciones; quedan solo las que tiene esta. */
	public static function fixDifficulties(songName:String):Void
	{
		var ref:VSliceSongRef = songLookup.get(Paths.formatToSongPath(songName));
		if (ref == null)
			return;
		var own:Array<String> = backend.Difficulty.list.filter(diff -> ref.variations.exists(Paths.formatToSongPath(diff)));
		if (own.length > 0 && own.length < backend.Difficulty.list.length)
			backend.Difficulty.list = own;
	}

	/** Los nombres con los que Flux guarda el puntaje de una canción de V-Slice (en V-Slice va por su carpeta). */
	public static function scoreNames(id:String):Array<String>
	{
		var names:Array<String> = [Paths.formatToSongPath(id)];
		for (name => ref in songLookup)
			if (ref.id == id && !names.contains(name))
				names.push(name);
		return names;
	}

	public static inline function info(song:SwagSong):Dynamic
		return song != null ? Reflect.field(song, 'fluxVSlice') : null;

	public static inline function isVSlice(song:SwagSong):Bool
		return info(song) != null;

	// ------------------------------------------------------------------ charts

	/**
	 * jsonInput: "bopeebo-hard" (canción + dificultad), folder: "bopeebo".
	 * Devuelve null si no es una canción de V-Slice.
	 */
	public static function getChart(jsonInput:String, ?folder:String):SwagSong
	{
		if (folder == null) folder = jsonInput;
		var key:String = Paths.formatToSongPath(folder);
		var input:String = Paths.formatToSongPath(jsonInput);
		if (!input.startsWith(key)) return null; // ej. "events"

		var postfix:String = input.substr(key.length);
		var diff:String = null;
		if (postfix.length == 0) diff = Paths.formatToSongPath(Difficulty.getDefault());
		else if (postfix.charAt(0) == '-') diff = postfix.substr(1);
		if (diff == null || diff.length == 0) return null;

		var id:String = key;
		var variation:String = null;
		var ref:VSliceSongRef = songLookup.get(key);
		if (ref != null)
		{
			id = ref.id;
			if (ref.variations.exists(diff)) variation = ref.variations.get(diff);
		}
		if (variation == null) variation = findVariationForDifficulty(id, diff);
		if (variation == null) return null;

		try
		{
			var metaPath:String = findDataFile(id, 'metadata', variation);
			var chartPath:String = findDataFile(id, 'chart', variation);
			if (metaPath == null || chartPath == null) return null;

			var metadata:Dynamic = FluxVSliceMerge.apply(dataFile(id, 'metadata', variation), Json.parse(File.getContent(metaPath)));
			var chart:Dynamic = FluxVSliceMerge.apply(dataFile(id, 'chart', variation), Json.parse(File.getContent(chartPath)));
			return convert(chart, metadata, diff, id, variation);
		}
		catch (e:Dynamic)
		{
			trace('[Flux V-Slice] Error al cargar $id ($diff): $e');
			return null;
		}
	}

	/** Convierte un chart + metadata de V-Slice a una dificultad de Psych */
	public static function convert(chart:Dynamic, metadata:Dynamic, diff:String, id:String, variation:String):SwagSong
	{
		var playData:Dynamic = metadata.playData;
		var difficulties:Array<String> = playData.difficulties;
		if (difficulties == null || !difficulties.contains(diff)) return null;

		if (metadata.timeChanges == null || (metadata.timeChanges : Array<Dynamic>).length == 0)
			metadata.timeChanges = [{t: 0, bpm: 100}];

		// Copia de los cambios de BPM: el convertidor de Psych modifica la lista
		var timeChanges:Array<Dynamic> = [for (tc in (metadata.timeChanges : Array<Dynamic>)) {t: tc.t, bpm: tc.bpm}];
		timeChanges.sort((a, b) -> a.t < b.t ? -1 : (a.t > b.t ? 1 : 0));

		// Psych se encarga de secciones, notas, BPM y FocusCamera; el resto de eventos los convierto aquí
		// (las secciones quedan con el mustHitSection que corresponde, pero la cámara la mueve el evento: FluxVSliceCamera)
		var allEvents:Array<Dynamic> = chart.events != null ? chart.events : [];
		var otherEvents:Array<Dynamic> = allEvents.copy();
		var focusEvents:Array<Dynamic> = allEvents.filter(e -> e.e == 'FocusCamera');
		chart.events = focusEvents;
		if (chart.notes == null) chart.notes = {};
		if (chart.scrollSpeed == null) chart.scrollSpeed = {};
		var allDifficulties:Array<String> = [for (d in difficulties) Std.string(d)];
		playData.difficulties = [diff]; // solo convertir la dificultad pedida

		var pack:PsychPackage = VSlice.convertToPsych(cast chart, cast metadata);
		var song:SwagSong = pack.difficulties.get(diff);
		if (song == null) return null;

		if (Math.isNaN(song.speed) || song.speed <= 0)
		{
			var speed:Null<Float> = Reflect.field(chart.scrollSpeed, 'default');
			song.speed = (speed != null && speed > 0) ? speed : 1;
		}

		for (section in song.notes)
			for (note in section.sectionNotes)
				if (note.length > 3 && note[3] != null)
					note[3] = noteKind(Std.string(note[3]));

		song.events = convertEvents(otherEvents, timeChanges, song.speed);

		var characters:Dynamic = playData.characters != null ? playData.characters : {};
		var instrumental:String = characters.instrumental != null ? Std.string(characters.instrumental) : '';
		var playerVocals:Array<String> = toStringArray(characters.playerVocals, song.player1);
		var opponentVocals:Array<String> = toStringArray(characters.opponentVocals, song.player2);
		Reflect.setField(song, 'fluxVSlice', {
			id: id,
			variation: variation,
			difficulty: diff,
			difficulties: allDifficulties,
			instrumental: instrumental,
			playerVocals: playerVocals,
			opponentVocals: opponentVocals,
			noteStyle: playData.noteStyle,
			stage: playData.stage, // con el nombre de V-Slice ("mainStage", no "stage")
			focusEvents: focusEvents.length > 0,
			// para PlayState.currentSong / currentChart de los scripts
			songName: metadata.songName,
			artist: metadata.artist,
			charter: metadata.charter,
			album: playData.album,
			generatedBy: metadata.generatedBy,
			timeChanges: timeChanges
		});

		// lo del juego base que Psych no tiene
		song.stage = FluxVSliceStage.available(song.stage);
		song.player1 = FluxVSliceCharacters.available(song.player1);
		song.player2 = FluxVSliceCharacters.available(song.player2);
		song.gfVersion = FluxVSliceCharacters.available(song.gfVersion);
		return song;
	}

	static function toStringArray(value:Dynamic, fallback:String):Array<String>
	{
		var list:Array<String> = [];
		if (value != null && Std.isOfType(value, Array))
			for (item in (value : Array<Dynamic>))
				if (item != null) list.push(Std.string(item));
		if (list.length == 0 && fallback != null) list.push(fallback);
		return list;
	}

	/** Busca en qué variación está una dificultad (null si en ninguna) */
	public static function findVariationForDifficulty(id:String, diff:String):String
	{
		var metaPath:String = findDataFile(id, 'metadata', '');
		if (metaPath == null) return findLooseVariation(id, diff);
		try
		{
			var meta:Dynamic = Json.parse(File.getContent(metaPath));
			var diffs:Array<String> = meta.playData.difficulties;
			if (diffs != null && diffs.contains(diff)) return '';

			var variations:Array<String> = meta.playData.songVariations;
			if (variations != null)
				for (variation in variations)
				{
					var path:String = findDataFile(id, 'metadata', variation);
					if (path == null) continue;
					var vmeta:Dynamic = Json.parse(File.getContent(path));
					var vdiffs:Array<String> = vmeta.playData.difficulties;
					if (vdiffs != null && vdiffs.contains(diff)) return variation;
				}
		}
		catch (e:Dynamic) {}
		return null;
	}

	/** El mod solo trae variaciones de una canción del juego (un Erect, un Pico Mix...). */
	static function findLooseVariation(id:String, diff:String):String
	{
		#if MODS_ALLOWED
		for (mod in FluxVSliceAssets.modsToCheck())
			for (variation in variationsIn(FluxVSliceLayout.path(Paths.mods('$mod/'), 'data/songs/$id'), id))
			{
				var meta:Dynamic = FluxVSliceAssets.readJson(FluxVSliceLayout.path(Paths.mods('$mod/'), 'data/songs/$id/$id-metadata-$variation.json'));
				var diffs:Array<Dynamic> = meta != null && meta.playData != null ? meta.playData.difficulties : null;
				if (diffs != null && diffs.contains(diff)) return variation;
			}
		#end
		return null;
	}

	/** Las variaciones que tienen su metadata y su chart en esa carpeta. */
	public static function variationsIn(folder:String, id:String):Array<String>
	{
		var list:Array<String> = [];
		if (!FileSystem.exists(folder) || !FileSystem.isDirectory(folder)) return list;
		var prefix:String = '$id-metadata-';
		for (file in FileSystem.readDirectory(folder))
			if (file.startsWith(prefix) && file.endsWith('.json'))
			{
				var variation:String = file.substring(prefix.length, file.length - '.json'.length);
				if (FileSystem.exists('$folder/$id-chart-$variation.json')) list.push(variation);
			}
		// el orden de la carpeta cambia según el sistema: primero erect, como en el juego
		list.sort((a, b) -> (a == 'erect' ? '' : a) < (b == 'erect' ? '' : b) ? -1 : 1);
		return list;
	}

	static function dataFile(id:String, kind:String, variation:String):String
		return 'data/songs/$id/$id-$kind' + (variation != null && variation.length > 0 ? '-$variation' : '') + '.json';

	/** data/songs/<id>/<id>-<kind>[-variation].json en el mod actual, mods globales o assets */
	public static function findDataFile(id:String, kind:String, variation:String):String
	{
		var file:String = dataFile(id, kind, variation);
		#if MODS_ALLOWED
		var modPath:String = Paths.modFolders(file);
		if (FileSystem.exists(modPath)) return modPath;
		#end
		var shared:String = Paths.getSharedPath(file);
		if (FileSystem.exists(shared)) return shared;
		return null;
	}

	/** Tipos de nota de V-Slice -> tipos de Psych (si un mod trae un script para ese tipo, queda como está) */
	static function noteKind(kind:String):String
	{
		#if FLUX_VSLICE_SCRIPTS
		if (flux.vslice.modules.FluxVSliceModules.noteKinds.exists(kind))
			return kind;
		#end
		return switch (kind)
		{
			case 'alt': 'Alt Animation';
			case 'noAnim' | 'noanim' | 'no-anim': 'No Animation';
			case 'hey': 'Hey!';
			case 'gf' | 'gfSing' | 'gf-sing': 'GF Sing';
			case 'hurt': 'Hurt Note';
			default: kind;
		}
	}

	/** Al revés: el nombre de V-Slice de un tipo de nota de Psych (para los scripts que miran `note.kind`) */
	public static function vsliceKind(type:String):String
	{
		return switch (type)
		{
			case 'Alt Animation': 'alt';
			case 'No Animation': 'noanim';
			case 'Hey!': 'hey';
			case 'GF Sing': 'gf';
			case 'Hurt Note': 'hurt';
			default: type;
		}
	}

	/** Eventos de V-Slice -> eventos de Psych ([tiempo, [[nombre, valor1, valor2]]]) */
	static function convertEvents(events:Array<Dynamic>, timeChanges:Array<Dynamic>, baseSpeed:Float):Array<Dynamic>
	{
		// Se ordenan los eventos originales (objetos). No ordenar "out" después: en C++,
		// ordenar una lista de arrays Dynamic puede convertirlos a arrays de números.
		events.sort((a, b) -> Reflect.compare(a.t, b.t));
		var out:Array<Dynamic> = [];
		var rowSpeeds:Bool = usesRowSpeeds(events);
		for (event in events)
		{
			var time:Float = event.t;
			var name:String = event.e;
			var v:Dynamic = event.v;
			switch (name)
			{
				case 'PlayAnimation':
					var target:String = v != null && v.target != null ? Std.string(v.target).toLowerCase() : '';
					var anim:String = v != null && v.anim != null ? Std.string(v.anim) : null;
					var psychChar:String = switch (target)
					{
						case 'bf' | 'boyfriend' | 'player': 'bf';
						case 'dad' | 'opponent': 'dad';
						case 'gf' | 'girlfriend': 'gf';
						default: null;
					}
					if (psychChar != null && anim != null)
						out.push(psychEvent(time, 'Play Animation', anim, psychChar));
					else
						out.push(psychEvent(time, name, Json.stringify(v), ''));

				case 'ScrollSpeed' if (!rowSpeeds):
					var scroll:Float = (v != null && v.scroll != null) ? v.scroll : 1;
					var absolute:Bool = v != null && v.absolute == true;
					var steps:Float = (v != null && v.duration != null) ? v.duration : 4;
					var ease:String = (v != null && v.ease != null) ? Std.string(v.ease) : 'linear';
					var mult:Float = absolute ? scroll / baseSpeed : scroll;
					var seconds:Float = (ease.toUpperCase() == 'INSTANT' || steps <= 0) ? 0 : steps * stepCrochetAt(time, timeChanges) / 1000;
					out.push(psychEvent(time, 'Change Scroll Speed', Std.string(mult), Std.string(seconds)));

				default:
					// cambio de personaje de un script del mod (ChangeCharacter...): lo hace el "Change Character" de Psych
					var change:Array<String> = characterChange(name, v);
					if (change != null)
					{
						out.push(psychEvent(time, 'Change Character', change[0], change[1]));
						continue;
					}
					// ZoomCamera, SetCameraBop... los maneja FluxVSliceEvents; el resto llega a onEvent de los scripts
					out.push(psychEvent(time, name, Std.isOfType(v, String) ? v : Json.stringify(v), ''));
			}
		}
		return out;
	}

	/** Si la canción cambia la velocidad de un lado solo, o con una curva: eso lo hace FluxVSliceEvents (Psych tiene una sola velocidad). */
	static function usesRowSpeeds(events:Array<Dynamic>):Bool
	{
		for (event in events)
		{
			var v:Dynamic = event.v;
			if (event.e != 'ScrollSpeed' || v == null)
				continue;
			if (v.strumline != null && v.strumline != 'both')
				return true;
			if (v.ease != null && v.ease != 'INSTANT' && v.ease != 'linear')
				return true;
		}
		return false;
	}

	/** Nombres de los eventos de cambio de personaje que usan los mods de V-Slice (sin espacios, guiones ni mayúsculas). */
	static var CHARACTER_CHANGE_EVENTS:Array<String> = [
		'changecharacter', 'characterchange', 'changechar', 'charchange', 'switchcharacter', 'swapcharacter', 'setcharacter'
	];

	/**
	 * V-Slice no trae un evento para cambiar personajes: cada mod usa uno de un script,
	 * casi siempre el "ChangeCharacter" de NebulaStellaNova ({character: 'dad', newchar: 'pico'}).
	 * Devuelve [personaje de Psych (bf, dad o gf), personaje nuevo] o null si no es uno de esos.
	 */
	public static function characterChange(name:String, v:Dynamic):Array<String>
	{
		if (name == null || v == null || Std.isOfType(v, String) || Type.typeof(v) != TObject)
			return null;
		var key:String = name.toLowerCase();
		for (c in [' ', '_', '-'])
			key = key.split(c).join('');
		if (!CHARACTER_CHANGE_EVENTS.contains(key))
			return null;

		// a quién se cambia: el primer campo que diga bf, dad o gf
		var target:String = null;
		var targetField:String = null;
		for (field in ['character', 'char', 'target', 'type', 'who', 'slot', 'charType', 'characterType', 'old', 'oldChar', 'value1'])
		{
			var role:String = characterRole(Reflect.field(v, field));
			if (role != null)
			{
				target = role;
				targetField = field;
				break;
			}
		}

		// el personaje nuevo
		var newChar:String = null;
		for (field in ['newchar', 'newChar', 'newCharacter', 'new', 'to', 'id', 'charId', 'characterId', 'name', 'value2', 'character', 'char'])
		{
			if (field == targetField)
				continue;
			var value:Dynamic = Reflect.field(v, field);
			if (value != null && Std.isOfType(value, String) && (value : String).trim().length > 0)
			{
				newChar = (value : String).trim();
				break;
			}
		}

		return (target != null && newChar != null) ? [target, newChar] : null;
	}

	static function characterRole(value:Dynamic):String
	{
		if (value == null)
			return null;
		return switch (Std.string(value).toLowerCase().trim())
		{
			case 'bf' | 'boyfriend' | 'player' | 'p1' | '0': 'bf';
			case 'dad' | 'opponent' | 'p2' | '1': 'dad';
			case 'gf' | 'girlfriend' | 'spectator' | '2': 'gf';
			default: null;
		}
	}

	/**
	 * [tiempo, [[nombre, valor1, valor2]]] armado con push(): en C++ un Array<Dynamic>
	 * creado como literal que empieza con un Float guarda solo números y la lista
	 * quedaría en 0. Con push() queda igual que un chart leído de JSON.
	 */
	static function psychEvent(time:Float, name:String, value1:String, value2:String):Array<Dynamic>
	{
		var entry:Array<Dynamic> = [];
		entry.push(name);
		entry.push(value1);
		entry.push(value2);
		var list:Array<Dynamic> = [];
		list.push(entry);
		var event:Array<Dynamic> = [];
		event.push(time);
		event.push(list);
		return event;
	}

	static function stepCrochetAt(time:Float, timeChanges:Array<Dynamic>):Float
	{
		var bpm:Float = timeChanges.length > 0 ? timeChanges[0].bpm : 100;
		for (change in timeChanges)
		{
			if (change.t > time) break;
			bpm = change.bpm;
		}
		return 60000 / bpm / 4;
	}

	// ------------------------------------------------------------------- audio

	/** Instrumental: Inst-<instrumental>, Inst-<variación>, Inst */
	public static function inst(song:SwagSong):Sound
	{
		var data:Dynamic = info(song);
		if (data == null) return null;
		var id:String = data.id;
		var names:Array<String> = [];
		if (data.instrumental != null && data.instrumental.length > 0) names.push('Inst-' + data.instrumental);
		if (data.variation != null && data.variation.length > 0) names.push('Inst-' + data.variation);
		names.push('Inst');
		for (name in names)
		{
			var sound:Sound = Paths.returnSound('$id/$name', 'songs', true, false);
			if (sound != null) return sound;
		}
		return null;
	}

	/**
	 * Voces como en V-Slice: Voices-<personaje>-<variación>, quitando partes del
	 * nombre si no existe (pico-playable -> pico), después sin variación.
	 * Para el jugador, al final prueba Voices-<variación> y Voices (un solo archivo).
	 */
	public static function voices(song:SwagSong, player:Bool):Sound
	{
		var data:Dynamic = info(song);
		if (data == null) return null;
		var id:String = data.id;
		var suffix:String = (data.variation != null && data.variation.length > 0) ? '-' + data.variation : '';
		var vocalIds:Array<String> = player ? data.playerVocals : data.opponentVocals;
		if (vocalIds == null || vocalIds.length == 0) vocalIds = [player ? song.player1 : song.player2];

		for (useSuffix in [true, false])
		{
			var charId:String = vocalIds[0];
			while (charId != null && charId.length > 0)
			{
				var sound:Sound = Paths.voices(id, charId + (useSuffix ? suffix : ''));
				if (sound != null) return sound;
				var parts:Array<String> = charId.split('-');
				parts.pop();
				charId = parts.join('-');
			}
			if (suffix.length == 0) break;
		}

		if (player)
		{
			if (suffix.length > 0)
			{
				var single:Sound = Paths.voices(id, suffix.substr(1));
				if (single != null) return single;
			}
			return Paths.voices(id);
		}
		return null;
	}
}
#end
