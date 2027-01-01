package flux.scripting.custom;

#if FLUX_SCRIPTS_ALLOWED
using StringTools;

/** Las palabras propias de los scripts de los jugadores: compararlas y cambiarlas por las del lenguaje. */
class FluxCustomWords
{
	static final ACCENTS:Map<String, String> = [
		'á' => 'a', 'é' => 'e', 'í' => 'i', 'ó' => 'o', 'ú' => 'u', 'ü' => 'u', 'Á' => 'A', 'É' => 'E', 'Í' => 'I', 'Ó' => 'O', 'Ú' => 'U', 'Ü' => 'U',
		'ã' => 'a', 'õ' => 'o', 'â' => 'a', 'ê' => 'e', 'ô' => 'o', 'à' => 'a', 'è' => 'e', 'ç' => 'c', 'Ç' => 'C'
	];

	/** Sin tildes ni mayúsculas y con un solo espacio entre palabras: "Función" y "funcion" son la misma. */
	public static function normalize(text:String):String
	{
		if (text == null)
			return '';
		text = plain(text).toLowerCase().trim();
		return ~/\s+/g.replace(text, ' ');
	}

	/** Sin tildes; la ñ queda como "ni" (los lenguajes de scripts solo aceptan nombres con letras del inglés). */
	public static function plain(text:String):String
	{
		var simple:Bool = true;
		for (i in 0...text.length)
			if (text.charCodeAt(i) > 127)
			{
				simple = false;
				break;
			}
		if (simple)
			return text;
		for (from => to in ACCENTS)
			text = text.replace(from, to);
		return text.replace('ñ', 'ni').replace('Ñ', 'Ni');
	}

	/** Letra, número o "_" (las letras con tilde y la ñ también). */
	public static inline function isWord(code:Int):Bool
		return (code >= 'a'.code && code <= 'z'.code) || (code >= 'A'.code && code <= 'Z'.code) || (code >= '0'.code && code <= '9'.code) || code == '_'.code
			|| code > 127;

	public static inline function isDigit(code:Int):Bool
		return code >= '0'.code && code <= '9'.code;

	/**
	 * Cambia las palabras del jugador por las del lenguaje, menos en los textos y en los comentarios.
	 * `comments`: 'c' (`//` y `/* *\/`), 'lua' (`--` y `--[[ ]]`) o 'python' (`#`). Las líneas quedan donde estaban.
	 */
	public static function replace(code:String, words:Map<String, String>, comments:String):String
	{
		var keys:Array<String> = [for (word in words.keys()) word];
		if (keys.length == 0)
			return code;
		var map:Map<String, String> = new Map<String, String>();
		var longest:Int = 1; // palabras seguidas: "si no" -> "else"
		for (word in keys)
		{
			var key:String = normalize(word);
			map.set(key, words.get(word));
			longest = Std.int(Math.max(longest, key.split(' ').length));
		}

		var out:StringBuf = new StringBuf();
		var i:Int = 0;
		var length:Int = code.length;
		while (i < length)
		{
			var char:Int = code.charCodeAt(i);

			var end:Int = skip(code, i, comments);
			if (end > i)
			{
				out.add(code.substring(i, end));
				i = end;
				continue;
			}
			if (!isWord(char))
			{
				out.addChar(char);
				i++;
				continue;
			}

			// las palabras que siguen, hasta la frase más larga
			var ends:Array<Int> = [];
			var phrases:Array<String> = [];
			var at:Int = i;
			while (ends.length < longest)
			{
				var stop:Int = at;
				while (stop < length && isWord(code.charCodeAt(stop)))
					stop++;
				if (stop == at)
					break;
				ends.push(stop);
				phrases.push(normalize(code.substring(i, stop)));
				at = stop;
				while (at < length && code.charCodeAt(at) == ' '.code)
					at++;
				if (at == stop)
					break;
			}
			var found:Int = ends.length - 1;
			while (found >= 0 && !map.exists(phrases[found]))
				found--;
			if (found >= 0 && !(i > 0 && code.charCodeAt(i - 1) == '.'.code)) // `algo.fin` es un campo
			{
				out.add(map.get(phrases[found]));
				i = ends[found];
			}
			else
			{
				out.add(code.substring(i, ends[0]));
				i = ends[0];
			}
		}
		return out.toString();
	}

	/** Si en `i` empieza un texto o un comentario, dónde termina; si no, `i`. */
	public static function skip(code:String, i:Int, comments:String):Int
	{
		var char:Int = code.charCodeAt(i);
		var next:Int = i + 1 < code.length ? code.charCodeAt(i + 1) : 0;

		if (char == '"'.code || char == "'".code || (char == '`'.code && comments == 'c'))
			return stringEnd(code, i);
		switch (comments)
		{
			case 'lua':
				if (char == '-'.code && next == '-'.code)
				{
					if (code.substr(i + 2, 2) == '[[')
						return after(code, ']]', i + 4);
					return lineEnd(code, i);
				}
				if (char == '['.code && next == '['.code)
					return after(code, ']]', i + 2);
			case 'python':
				if (char == '#'.code)
					return lineEnd(code, i);
			default:
				if (char == '/'.code && next == '/'.code)
					return lineEnd(code, i);
				if (char == '/'.code && next == '*'.code)
					return after(code, '*/', i + 2);
		}
		return i;
	}

	/** Las funciones que están en el primer nivel (sin espacios adelante): las de adentro de una clase no cuentan. */
	public static function functionNames(code:String):Array<String>
	{
		var names:Array<String> = [];
		var patterns:Array<EReg> = [
			~/^(?:async +)?(?:function|func|def|fn) +([A-Za-z_][A-Za-z0-9_]*)/,
			~/^(?:void|int|float|string|bool|object) +([A-Za-z_][A-Za-z0-9_]*) *\(/, // TScript clásico
			~/^let +(?:rec +)?([A-Za-z_][A-Za-z0-9_]*) +[A-Za-z_(]/, // FScript: `let sumar a b =`
			~/^GLOBALS\.([A-Za-z_][A-Za-z0-9_]*) *:= *fn\b/ // EScript
		];
		for (line in code.split('\n'))
			for (pattern in patterns)
				if (pattern.match(line) && !names.contains(pattern.matched(1)))
					names.push(pattern.matched(1));
		return names;
	}

	static final CALLBACK:EReg = ~/^(on[A-Z]\w*|goodNoteHit(Pre)?|opponentNoteHit(Pre)?|noteMiss(Press)?|preUpdateScore|eventEarlyTrigger)$/;

	/** Si es una función que llama el juego (onBeatHit, goodNoteHit...). */
	public static function isCallback(name:String):Bool
		return CALLBACK.match(name);

	static function after(code:String, close:String, from:Int):Int
	{
		var at:Int = code.indexOf(close, from);
		return at < 0 ? code.length : at + close.length;
	}

	static function lineEnd(code:String, from:Int):Int
	{
		var at:Int = code.indexOf('\n', from);
		return at < 0 ? code.length : at;
	}

	/** Dónde termina el texto que empieza en `i` (después de la comilla). Un texto sin cerrar termina con la línea. */
	public static function stringEnd(code:String, i:Int):Int
	{
		var quote:Int = code.charCodeAt(i);
		// """texto de varias líneas""" de Python
		if (code.substr(i, 3) == '"""' || code.substr(i, 3) == "'''")
			return after(code, code.substr(i, 3), i + 3);
		var at:Int = i + 1;
		while (at < code.length)
		{
			var char:Int = code.charCodeAt(at);
			if (char == '\\'.code)
			{
				at += 2;
				continue;
			}
			if (char == quote)
				return at + 1;
			if (char == '\n'.code && quote != '`'.code)
				return at;
			at++;
		}
		return code.length;
	}
}
#end
