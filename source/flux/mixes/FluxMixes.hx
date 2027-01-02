package flux.mixes;

import backend.WeekData;
import states.FreeplayState.SongMetadata;

/** Lo que es una canción: la original, su versión Erect o la de otro personaje. */
typedef FluxMixInfo =
{
	var song:SongMetadata;
	var path:String;
	/** La canción original (su ruta), o null si es ella. */
	var base:String;
	var erect:Bool;
	/** Con quién se juega. */
	var character:String;
}

/** Una de las dificultades que salen con una canción: puede ser de otra (la Erect). */
typedef FluxMixDifficulty =
{
	var song:SongMetadata;
	var list:Array<String>;
	var index:Int;
	var label:String;
}

/**
 * Flux Engine: los mixes de una canción salen con ella en Freeplay (SK Options > Freeplay).
 *
 * - **Erect**: "Bopeebo Erect" no sale aparte; sus dificultades se eligen después de las de Bopeebo.
 * - **Pico Mix, BF Mix, Girlfriend Mix...**: con TAB se elige con quién jugar (FluxMixSelect), y la lista queda con las
 *   canciones de ese personaje.
 *
 * Qué canción es de cuál sale del nombre (FluxMixNames) o de `data/mixes.json`, que escribe el editor de mixes
 * (FluxMixEditor). Una canción cuyo original no está instalado sale aparte, como siempre.
 *
 * La idea viene de Cheetah Engine (https://github.com/Cheetahbrawl291/FNFCheetahEngine, licencia Apache 2.0: ErectRemix.hx,
 * PicoMix.hx, MixesConfig.hx y los cambios de FreeplayState.hx), de Cheetah e IamDanteDev. Qué cambió: está hecho de nuevo;
 * sirve para cualquier personaje, para los mixes de mods distintos y para los de V-Slice, y se usan todas las dificultades
 * que tenga la Erect, no solo Erect y Nightmare. El `mixes.json` de Cheetah Engine también se lee.
 */
class FluxMixes
{
	public static inline var DEFAULT:String = 'bf';
	public static inline var FILE:String = 'data/mixes.json';

	/** La canción (su ruta) que hay que dejar elegida al volver a armar la lista. */
	public static var returnTo:String = null;

	/** Las canciones que salen en la lista. */
	public var songs(default, null):Array<SongMetadata> = [];

	/** Con quiénes se puede jugar, BF primero. */
	public var characters(default, null):Array<String> = [DEFAULT];

	/** Cuántas canciones tiene cada uno. */
	public var counts(default, null):Map<String, Int> = new Map();

	/** De qué mod sale cada uno (para su ícono). */
	public var folders(default, null):Map<String, String> = new Map();

	/** El elegido. */
	public var character(default, null):String = DEFAULT;

	/** Lo que se está mirando: la canción elegida o su Erect. */
	public var target(default, null):SongMetadata = null;

	var all:Array<FluxMixInfo> = [];
	var originals:Map<SongMetadata, String> = new Map();
	var erects:Map<SongMetadata, Array<FluxMixInfo>> = new Map();
	var players:Map<SongMetadata, String> = new Map();
	var ring:Array<FluxMixDifficulty> = [];
	var current:Int = 0;

	public function new(list:Array<SongMetadata>)
	{
		var config:FluxMixConfig = FluxMixConfig.load();
		var byPath:Map<String, Array<FluxMixInfo>> = new Map();
		for (song in list)
		{
			var info:FluxMixInfo = describe(song, config);
			all.push(info);
			var names:Array<String> = [key(info.path)];
			#if FLUX_VSLICE
			// en V-Slice los mixes se anotan con la carpeta de la canción ("dadbattle"), no con su nombre
			var ref = flux.vslice.FluxVSlice.songLookup.get(info.path);
			if (ref != null && info.base == null && !names.contains(key(ref.id))) names.push(key(ref.id));
			#end
			for (name in names)
			{
				if (!byPath.exists(name)) byPath.set(name, []);
				byPath.get(name).push(info);
			}
		}

		// cada mix con su original (mejor si es del mismo mod); sin ella, es una canción más
		var mixes:Map<SongMetadata, Array<FluxMixInfo>> = new Map();
		for (info in all)
		{
			if (info.base == null) continue;
			var found:FluxMixInfo = null;
			var options:Array<FluxMixInfo> = byPath.get(key(info.base));
			if (options != null)
				for (option in options)
					if (option.base == null && option != info && (found == null || option.song.folder == info.song.folder)) found = option;
			if (found == null)
			{
				info.base = null;
				continue;
			}
			if (!mixes.exists(found.song)) mixes.set(found.song, []);
			mixes.get(found.song).push(info);
			if (info.character == null) info.character = found.character; // "Darnell Erect" es de Pico, como Darnell
			// (con una BF Mix de Darnell, la de siempre se juega eligiendo a Pico)
			for (one in [found, info])
			{
				if (characters.contains(one.character)) continue;
				characters.push(one.character);
				folders.set(one.character, one.song.folder);
			}
		}

		// (si ninguna canción tiene otro personaje, no hay nada que elegir)
		for (who in characters) counts.set(who, arrange(who, mixes).length);
		character = ClientPrefs.data.freeplayCharacter;
		if (!characters.contains(character) || counts.get(character) < 1) character = DEFAULT;
		songs = arrange(character, mixes);
	}

	/**
	 * Las canciones de un personaje. Con BF salen también las que no tienen mix de BF. Ninguna queda sin poder elegirse:
	 * cada una sale sola o como dificultad de otra con alguno de los personajes.
	 */
	function arrange(who:String, mixes:Map<SongMetadata, Array<FluxMixInfo>>):Array<SongMetadata>
	{
		var list:Array<SongMetadata> = [];
		erects.clear();
		originals.clear();
		for (info in all)
		{
			if (info.base != null) continue;
			var others:Array<FluxMixInfo> = mixes.exists(info.song) ? mixes.get(info.song) : [];
			var own:Array<FluxMixInfo> = [for (mix in others) if (mix.character == who && !mix.erect) mix]; // (puede haber más de uno)
			if (info.character == who || (own.length < 1 && who == DEFAULT)) own.unshift(info);
			if (own.length < 1)
				for (mix in others)
					if (own.length < 1 && mix.character == who) own.push(mix);
			if (own.length < 1) continue;
			for (one in own)
			{
				list.push(one.song);
				originals.set(one.song, info.path);
				players.set(one.song, one.character);
			}
			// la Erect va con la primera (con BF, 2Hot sale aunque sea de Pico: lleva la de Pico y la de BF, si las hay)
			var shown:FluxMixInfo = own[0];
			var same:Array<FluxMixInfo> = [for (mix in others) if (mix.erect && mix != shown && (mix.character == shown.character || mix.character == who)) mix];
			if (same.length > 0) erects.set(shown.song, same);
		}
		return list;
	}

	static function describe(song:SongMetadata, config:FluxMixConfig):FluxMixInfo
	{
		var path:String = Paths.formatToSongPath(song.songName);
		var info:FluxMixInfo = {song: song, path: path, base: null, erect: false, character: playerOf(song.week)};

		var own:FluxMixConfig.FluxMixEntry = config.get(path);
		if (own != null && own.of != null)
		{
			info.base = own.of;
			info.erect = own.erect;
			info.character = own.character;
			return info;
		}
		if (own != null && own.character != null) info.character = own.character;
		if (own != null && own.normal) return info;

		var folder:String = Mods.currentModDirectory;
		Mods.currentModDirectory = song.folder;
		var name:FluxMixNames.FluxMixName = FluxMixNames.parse(song.songName, isCharacter);
		Mods.currentModDirectory = folder;
		#if FLUX_VSLICE
		if (name == null)
		{
			// una variación de V-Slice con otro nombre: 'pico' y 'erect' dicen qué es
			var ref = flux.vslice.FluxVSlice.songLookup.get(path);
			var variation:String = null;
			if (ref != null)
				for (id in ref.variations) variation = id;
			if (variation != null && variation.length > 0 && !Lambda.has(ref.variations, '')) name = FluxMixNames.parse('${ref.id} ($variation)');
		}
		#end
		if (name == null) return info;
		info.base = Paths.formatToSongPath(name.base);
		info.erect = name.erect;
		info.character = name.character;
		return info;
	}

	/** "dad-battle" y "dadbattle" son la misma. */
	static function key(path:String):String
		return path.replace('-', '');

	static function isCharacter(name:String):Bool
		return Paths.fileExists('characters/$name.json', TEXT) || Paths.fileExists('images/icons/icon-$name.png', IMAGE) || Paths.fileExists('images/icons/$name.png', IMAGE);

	/** Con quién se juega una semana: el segundo personaje de Story Mode ("pico-player" es Pico). */
	static function playerOf(week:Int):String
	{
		var data:WeekData = WeekData.weeksLoaded.get(WeekData.weeksList[week]);
		var name:String = (data != null && data.weekCharacters != null) ? data.weekCharacters[1] : null;
		if (name == null) return DEFAULT;
		name = name.toLowerCase().trim();
		for (known in ['pico', 'gf', 'nene', 'darnell'])
			if (name == known || name.startsWith('$known-')) return known;
		return DEFAULT;
	}

	/** El nombre de un personaje para mostrar. */
	public static function nameOf(character:String):String
		return character.length < 3 ? character.toUpperCase() : character.charAt(0).toUpperCase() + character.substr(1).replace('-', ' ');

	// ------------------------------------------------------------------
	// Las dificultades
	// ------------------------------------------------------------------

	static function use(song:SongMetadata):Void
	{
		Mods.currentModDirectory = song.folder;
		PlayState.storyWeek = song.week;
	}

	static function difficulties(song:SongMetadata):Array<String>
	{
		use(song);
		Difficulty.loadFromWeek();
		#if FLUX_PSLICE flux.pslice.PSliceMeta.fixDifficulties(song.songName); #end
		#if FLUX_VSLICE flux.vslice.FluxVSlice.fixDifficulties(song.songName); #end
		return Difficulty.list.copy();
	}

	/**
	 * Arma las dificultades de una canción de la lista y deja puesta una.
	 * @param wanted los nombres que se buscan, en orden
	 * @return su número en `Difficulty.list`
	 */
	public function open(song:SongMetadata, wanted:Array<String>):Int
	{
		ring = [];
		add(song);
		if (erects.exists(song))
			for (erect in erects.get(song)) add(erect.song, erect.character == players.get(song) ? '' : ' (${nameOf(erect.character)})');
		current = 0;
		for (name in wanted)
		{
			var found:Int = -1;
			for (i => option in ring)
				if (found < 0 && option.label == name) found = i;
			if (found < 0) continue;
			current = found;
			break;
		}
		return apply();
	}

	/** @param note si no es null, la canción es la Erect de otra, y va después del nombre de la dificultad */
	function add(song:SongMetadata, ?note:String):Void
	{
		var list:Array<String> = difficulties(song);
		for (i => name in list)
		{
			var label:String = name;
			if (note != null) label = (['erect', 'nightmare'].contains(name.toLowerCase()) ? name : 'Erect $name') + note;
			var copies:Int = 1;
			while (Lambda.exists(ring, option -> option.label == (copies > 1 ? '$label $copies' : label))) copies++;
			ring.push({song: song, list: list, index: i, label: copies > 1 ? '$label $copies' : label});
		}
	}

	/** Cambia de dificultad. Devuelve su número en `Difficulty.list` (que pasa a ser la de la Erect, si es de ella). */
	public function turn(change:Int):Int
	{
		current = FlxMath.wrap(current + change, 0, ring.length - 1);
		return apply();
	}

	function apply():Int
	{
		var option:FluxMixDifficulty = ring[current];
		target = option.song;
		use(target);
		Difficulty.list = option.list.copy();
		return option.index;
	}

	/** El nombre de la dificultad puesta. */
	public var label(get, never):String;

	function get_label():String
		return ring.length > 0 ? ring[current].label : '';

	/** Como se muestra (con la traducción de Psych, si la tiene). */
	public function displayLabel():String
		return Language.getPhrase('difficulty_$label', label);

	public var choices(get, never):Int;

	function get_choices():Int
		return ring.length;

	// ------------------------------------------------------------------
	// Cambiar de personaje
	// ------------------------------------------------------------------

	/** Deja anotado el personaje elegido y la canción, para cuando se arme la lista de nuevo. */
	public function choose(who:String, song:SongMetadata):Void
	{
		ClientPrefs.data.freeplayCharacter = who;
		ClientPrefs.saveSettings();
		returnTo = originals.get(song);
	}

	/** Dónde quedó en la lista la canción de `returnTo` (-1 si no está). */
	public function returnIndex():Int
	{
		var path:String = returnTo;
		returnTo = null;
		if (path != null)
			for (i => song in songs)
				if (originals.get(song) == path) return i;
		return -1;
	}
}
