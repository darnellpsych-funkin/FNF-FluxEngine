package flux.mixes;

/** Lo que dice `data/mixes.json` de una canción. */
typedef FluxMixEntry =
{
	/** La canción original (su ruta); null si no es un mix. */
	var of:String;
	var erect:Bool;
	/** Con quién se juega, o null si no lo dice. */
	var character:String;
	/** Es una canción aparte, aunque por el nombre parezca un mix. */
	var normal:Bool;
}

/**
 * Flux Engine: `data/mixes.json`, donde un mod dice de qué canción es cada mix cuando el nombre no alcanza (ver FluxMixes).
 * Lo escribe el editor de mixes (FluxMixEditor). Las canciones van con su ruta ("lit-up-(gf-mix)").
 *
 * ```json
 * {
 *   "mixes": {
 *     "lit-up-remastered": {"of": "lit-up", "character": "gf"},
 *     "fresh-v2": {"of": "fresh", "erect": true},
 *     "old-erect": "normal"
 *   },
 *   "characters": {"mi-cancion": "pico"}
 * }
 * ```
 *
 * También se lee el de Cheetah Engine (`marks` y `links`).
 */
class FluxMixConfig
{
	var entries:Map<String, FluxMixEntry> = new Map();

	public function new() {}

	public function get(path:String):FluxMixEntry
		return entries.get(path);

	/** Junta todos. Si dos hablan de la misma canción manda el de la carpeta mods (el del jugador) y después el mod de más arriba. */
	public static function load():FluxMixConfig
	{
		var config:FluxMixConfig = new FluxMixConfig();
		#if sys
		var files:Array<String> = [Paths.getSharedPath(FluxMixes.FILE)]; // (el último que se lee es el que manda)
		#if MODS_ALLOWED
		var mods:Array<String> = Mods.parseList().enabled;
		mods.reverse();
		for (mod in mods) files.push(Paths.mods('$mod/${FluxMixes.FILE}'));
		files.push(Paths.mods(FluxMixes.FILE));
		#end
		for (file in files)
			if (FileSystem.exists(file)) config.read(file);
		#end
		return config;
	}

	/** Lee uno solo (el del editor). */
	public static function of(file:String):FluxMixConfig
	{
		var config:FluxMixConfig = new FluxMixConfig();
		#if sys
		if (FileSystem.exists(file)) config.read(file);
		#end
		return config;
	}

	function read(file:String):Void
	{
		#if sys
		try
		{
			apply(tjson.TJSON.parse(File.getContent(file)));
		}
		catch (e:Dynamic)
		{
			trace('[SK] $file: $e');
		}
		#end
	}

	/** Suma lo de un JSON ya leído. */
	public function apply(data:Dynamic):Void
	{
		if (data == null) return;
		each(data.marks, function(path:String, value:Dynamic)
		{
			// Cheetah Engine: 'normal', 'erect' o 'pico' (la canción ya es de Pico)
			switch (Std.string(value))
			{
				case 'normal': set(path, null, false, null, true);
				case 'erect':
				case who: set(path, null, false, FluxMixNames.characterId(who), true);
			}
		});
		each(data.links, function(path:String, value:Dynamic) set(Paths.formatToSongPath(Std.string(value)), path, true, null, false));
		each(data.characters, function(path:String, value:Dynamic) set(path, null, false, FluxMixNames.characterId(Std.string(value)), true));
		each(data.mixes, function(path:String, value:Dynamic)
		{
			if (Std.string(value) == 'normal') set(path, null, false, null, true);
			else if (value != null && value.of != null)
				set(path, Paths.formatToSongPath(Std.string(value.of)), value.erect == true, value.character != null ? FluxMixNames.characterId(Std.string(value.character)) : null, false);
		});
	}

	static function each(list:Dynamic, call:(path:String, value:Dynamic) -> Void):Void
	{
		if (list != null && Reflect.isObject(list) && !Std.isOfType(list, String) && !Std.isOfType(list, Array))
			for (name in Reflect.fields(list)) call(Paths.formatToSongPath(name), Reflect.field(list, name));
	}

	public function set(path:String, of:String, erect:Bool, character:String, normal:Bool):Void
	{
		if (path == null || path.length < 1 || path == of) return;
		entries.set(path, {of: of, erect: erect, character: character, normal: normal});
	}

	public function remove(path:String):Void
		entries.remove(path);

	public function isEmpty():Bool
		return !entries.keys().hasNext();

	/** El texto del archivo. */
	public function toJson():String
	{
		var mixes:Dynamic = {}, characters:Dynamic = {};
		var paths:Array<String> = [for (path in entries.keys()) path];
		paths.sort(Reflect.compare);
		for (path in paths)
		{
			var entry:FluxMixEntry = entries.get(path);
			if (entry.of != null)
			{
				var value:Dynamic = {of: entry.of};
				if (entry.erect) value.erect = true;
				if (entry.character != null) value.character = entry.character;
				Reflect.setField(mixes, path, value);
			}
			else if (entry.character != null) Reflect.setField(characters, path, entry.character);
			else if (entry.normal) Reflect.setField(mixes, path, 'normal');
		}
		return haxe.Json.stringify({mixes: mixes, characters: characters}, '\t');
	}
}
