package flux.mixes;

using StringTools;

/** Lo que dice el nombre de una canción: "Lit Up Erect (Girlfriend Mix)" es la Erect de Lit Up con GF. */
typedef FluxMixName =
{
	/** El nombre de la canción original. */
	var base:String;
	var erect:Bool;
	/** 'bf', 'pico', 'gf'... o null si no dice. */
	var character:String;
}

/**
 * Flux Engine: saca del nombre de una canción de qué otra es (ver FluxMixes). No usa nada del juego, para poder probarlo
 * aparte.
 *
 * La idea de juntar las canciones por el final del nombre viene de Cheetah Engine
 * (https://github.com/Cheetahbrawl291/FNFCheetahEngine, licencia Apache 2.0, source/backend/ErectRemix.hx y PicoMix.hx), de
 * Cheetah e IamDanteDev. Qué cambió: está hecho de nuevo; sirve para cualquier personaje y entiende más formas de escribirlo.
 */
class FluxMixNames
{
	/** Nombres que se usan en los mixes, y a quién se refieren. */
	static final CHARACTERS:Map<String, String> = [
		'bf' => 'bf', 'boyfriend' => 'bf', 'pico' => 'pico', 'gf' => 'gf', 'girlfriend' => 'gf', 'nene' => 'nene',
		'darnell' => 'darnell', 'otis' => 'otis', 'tankman' => 'tankman', 'dad' => 'dad', 'daddy dearest' => 'dad', 'mom' => 'mom',
		'mommy mearest' => 'mom', 'senpai' => 'senpai', 'spooky' => 'spooky', 'spooky kids' => 'spooky', 'skid and pump' => 'spooky',
		'monster' => 'monster', 'lemon demon' => 'monster', 'spirit' => 'spirit'
	];

	/** Palabras que no dicen nada del mix. */
	static final FILLER:Array<String> = ['fansong', 'fan song', 'fanmade', 'fan made', 'fan', 'official', 'oficial', 'unofficial', 'no oficial'];

	static final INSIDE:EReg = ~/^(.*[^\s\-_])[\s\-_]*[\(\[]([^\(\)\[\]]+)[\)\]]$/;
	static final ERECT:EReg = ~/^(.*[^\s\-_])[\s\-_]+erect([\s\-_]+(re)?mix)?$/i;
	static final MIX:EReg = ~/^(.*[^\s\-_])[\s\-_]+([a-z]+)[\s\-_]+(re)?mix$/i;

	/**
	 * @param isCharacter si no es null, pregunta si un nombre que no está en la lista es un personaje ("Bambi Mix").
	 * @return null si el nombre no es el de un mix
	 */
	public static function parse(name:String, ?isCharacter:String->Bool):FluxMixName
	{
		if (name == null) return null;
		var base:String = name.trim();
		var erect:Bool = false;
		var character:String = null;
		while (true)
		{
			// "Canción (Pico Mix)", "Canción [Erect Remix]", "Canción (Pico)"
			if (INSIDE.match(base))
			{
				var rest:String = INSIDE.matched(1);
				var isErect:Bool = false, unknown:Bool = false, found:String = null;
				for (part in INSIDE.matched(2).split(',')) // "(BF Mix, Fansong)"
				{
					if (FILLER.contains(spaces(part))) continue;
					var words:Array<String> = spaces(part).split(' ');
					var isMix:Bool = words.length > 1 && ['mix', 'remix', 'cover', 'version', 'ver', 'ver.'].contains(words[words.length - 1]);
					if (isMix) words.pop();
					if (words.remove('erect')) isErect = true;
					var who:String = words.join(' ');
					if (who.length < 1) continue;
					var id:String = CHARACTERS.get(who);
					if (id == null && isMix && isCharacter != null && isCharacter(who.replace(' ', '-'))) id = who.replace(' ', '-');
					if (id == null) unknown = true; // "(Old Mix)", "(In-Game Version)"
					else found = id;
				}
				if (unknown) break;
				if (isErect) erect = true;
				if (found != null) character = found;
				base = rest;
				continue;
			}
			// "Canción Erect", "cancion-erect", "Canción Erect Remix"
			if (ERECT.match(base))
			{
				erect = true;
				base = ERECT.matched(1);
				continue;
			}
			// "Canción BF Mix" (sin paréntesis, solo con los nombres de la lista)
			if (character == null && MIX.match(base) && CHARACTERS.exists(MIX.matched(2).toLowerCase()))
			{
				character = CHARACTERS.get(MIX.matched(2).toLowerCase());
				base = MIX.matched(1);
				continue;
			}
			break;
		}
		if (!erect && character == null) return null;
		// "Pico Fanmade Erect" es la Erect de Pico
		for (word in FILLER)
			if (base.length > word.length + 1 && base.toLowerCase().endsWith(' $word')) base = base.substr(0, base.length - word.length - 1).rtrim();
		return {base: base, erect: erect, character: character};
	}

	/** El id de un personaje por su nombre ("Boyfriend" es 'bf'). */
	public static function characterId(name:String):String
	{
		var text:String = spaces(name);
		return CHARACTERS.exists(text) ? CHARACTERS.get(text) : text.replace(' ', '-');
	}

	static function spaces(text:String):String
		return ~/[\s\-_]+/g.replace(text.trim().toLowerCase(), ' ').trim();
}
