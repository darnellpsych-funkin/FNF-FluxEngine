package flux.scripting.custom;

#if FLUX_SCRIPTS_ALLOWED
import flux.scripting.custom.FluxCustomLanguage.FluxCustomEvent;

using StringTools;

private enum FluxCustomTokenType
{
	Word;
	Number;
	Text;
	Symbol;
	/** Una línea de HScript tal cual: `| código` */
	Raw;
	LineEnd;
}

private typedef FluxCustomToken =
{
	var type:FluxCustomTokenType;
	var text:String;
	/** Qué palabra de FluxCustomCommands.WORDS es, o null. */
	var key:String;
	var line:Int;
	/** Si hay un espacio antes, y si hay uno después: `mover bf -10 5` no es una resta. */
	var spaced:Bool;
	var spacedAfter:Bool;
	/** Los espacios del principio de su línea. */
	var indent:Int;
}

/** Un error del script, con la línea (desde 1). */
class FluxCustomError
{
	public var line:Int;
	public var message:String;

	public function new(line:Int, message:String)
	{
		this.line = line;
		this.message = message;
	}

	public function toString():String
		return 'línea $line: $message';
}

/**
 * Pasa un script desde cero (FluxCustomLanguage que no es un add-on) a FluxScript, el HScript de Flux.
 *
 *     cuando empieza
 *         decir "Hola {bf.curCharacter}"
 *     fin
 *
 *     cada 4 golpes
 *         mover bf 700 300 0.5
 *         si vida es menor que 0.5
 *             vida = 1
 *         fin
 *     fin
 *
 * Las palabras, los eventos, los atajos y los comandos son los de FluxCustomCommands y los del jugador. Cada línea sale en la
 * misma línea del código nuevo, así los errores al correr también dicen bien la línea.
 */
class FluxCustomCompiler
{
	var definition:FluxCustomLanguage;
	var tokens:Array<FluxCustomToken> = [];
	var at:Int = 0;

	var out:Array<StringBuf> = [];
	var line:Int = 0; // donde se está escribiendo

	/** Palabras del jugador (sin tildes ni mayúsculas) -> lo que son. */
	var words:Map<String, String> = new Map<String, String>();

	var longestPhrase:Int = 1;

	/** Nombres del jugador (variables y argumentos): ganan sobre los atajos. */
	var declared:Map<String, Bool> = new Map<String, Bool>();

	var functions:Map<String, Bool> = new Map<String, Bool>();
	var commands:Map<String, Bool> = new Map<String, Bool>();

	var handlers:Array<{func:String, name:String, args:Int}> = [];
	var functionDepth:Int = 0;
	var blockDepth:Int = 0;

	/** Funciones del juego que reciben algo, y cómo se llama si el script no le pone nombre. */
	static final CALLBACK_ARGS:Map<String, Array<String>> = [
		'onUpdate' => ['tiempo'], 'onUpdatePost' => ['tiempo'], 'goodNoteHit' => ['nota'], 'opponentNoteHit' => ['nota'], 'goodNoteHitPre' => ['nota'],
		'opponentNoteHitPre' => ['nota'], 'noteMiss' => ['nota'], 'noteMissPress' => ['direccion'], 'onEvent' => ['nombre', 'valor1', 'valor2'],
		'onEventPushed' => ['nombre', 'valor1', 'valor2'], 'onCountdownTick' => ['parte', 'numero'], 'onKeyPress' => ['tecla'], 'onKeyRelease' => ['tecla'],
		'onGhostTap' => ['tecla'], 'onSpawnNote' => ['nota'], 'onMoveCamera' => ['quien'], 'onGameOverConfirm' => ['reintentar'], 'onStateCreate' => ['estado'],
		'onStateSwitch' => ['estado'], 'onBeatHit' => ['numero'], 'onStepHit' => ['numero'], 'onSectionHit' => ['numero']
	];

	public function new(definition:FluxCustomLanguage)
	{
		this.definition = definition;
		for (word => kind in FluxCustomCommands.WORDS)
			addWord(word, kind);
		for (word => meaning in definition.words)
		{
			var kind:String = FluxCustomCommands.WORDS.get(FluxCustomWords.normalize(meaning));
			addWord(word, kind != null ? kind : '=$meaning');
		}
		for (command in definition.commands)
		{
			var id:String = identifier(command.name);
			if (command.name.indexOf(' ') > 0) // "salto alto": en el código es una sola palabra
				addWord(command.name, '=$id');
			commands.set(FluxCustomWords.normalize(id), true);
		}
	}

	function addWord(word:String, kind:String):Void
	{
		word = FluxCustomWords.normalize(word);
		words.set(word, kind);
		longestPhrase = Std.int(Math.max(longestPhrase, word.split(' ').length));
	}

	/** Funciones que el script puede usar y no están en él (las de comandos.flux). */
	public function addFunction(name:String):Void
		functions.set(FluxCustomWords.normalize(name), true);

	/** El código de FluxScript. Tira un FluxCustomError si algo está mal escrito. */
	public function compile(code:String):String
	{
		tokens = readTokens(code.replace('\r\n', '\n').replace('\r', '\n'), 0);
		at = 0;
		scanNames();
		while (skipLines())
			statement();
		finish();
		return [for (buffer in out) buffer.toString()].join('\n');
	}

	function fail(message:String, ?token:FluxCustomToken):Dynamic
	{
		if (token == null)
			token = tokens[Std.int(Math.min(at, tokens.length - 1))];
		throw new FluxCustomError((token != null ? token.line : line) + 1, message);
	}

	// ----- Leer las palabras -----

	static final SYMBOLS:Array<String> = ['==', '!=', '<=', '>=', '&&', '||', '+=', '-=', '*=', '/=', '%=', '++', '--'];

	function readTokens(code:String, firstLine:Int):Array<FluxCustomToken>
	{
		var list:Array<FluxCustomToken> = [];
		var comments:Array<String> = definition.comments != null ? definition.comments : ['//', '#'];
		var i:Int = 0;
		var row:Int = firstLine;
		var indent:Int = 0;
		var fresh:Bool = true; // principio de línea
		var spaced:Bool = false;
		var nested:Int = 0; // adentro de ( ) o [ ] la línea sigue

		var push = function(type:FluxCustomTokenType, text:String, end:Int)
		{
			var next:Int = end < code.length ? code.charCodeAt(end) : '\n'.code;
			list.push({
				type: type, text: text, key: null, line: row, spaced: spaced, indent: indent,
				spacedAfter: next == ' '.code || next == '\t'.code || next == '\n'.code
			});
			spaced = false;
			fresh = false;
		}
		while (i < code.length)
		{
			var char:Int = code.charCodeAt(i);
			if (char == '\n'.code)
			{
				if (nested == 0 && list.length > 0 && list[list.length - 1].type != LineEnd)
					push(LineEnd, '', i);
				row++;
				i++;
				indent = 0;
				fresh = true;
				spaced = false;
				continue;
			}
			if (char == ' '.code || char == '\t'.code)
			{
				if (fresh)
					indent += char == '\t'.code ? 4 : 1;
				spaced = true;
				i++;
				continue;
			}
			// comentarios
			var comment:String = null;
			for (start in comments)
				if (start.length > 0 && code.substr(i, start.length) == start)
					comment = start;
			if (comment != null)
			{
				while (i < code.length && code.charCodeAt(i) != '\n'.code)
					i++;
				continue;
			}
			if (code.substr(i, 2) == '/*')
			{
				var end:Int = code.indexOf('*/', i + 2);
				end = end < 0 ? code.length : end + 2;
				for (k in i...end)
					if (code.charCodeAt(k) == '\n'.code)
						row++;
				i = end;
				spaced = true;
				continue;
			}
			if (fresh && char == '|'.code)
			{
				var end:Int = code.indexOf('\n', i);
				if (end < 0)
					end = code.length;
				push(Raw, code.substring(i + 1, end).trim(), end);
				i = end;
				continue;
			}
			if (char == '"'.code || char == "'".code)
			{
				var end:Int = textEnd(code, i);
				if (end <= i + 1 || code.charCodeAt(end - 1) != char)
					throw new FluxCustomError(row + 1, 'a este texto le falta la comilla del final');
				push(Text, code.substring(i + 1, end - 1), end);
				i = end;
				continue;
			}
			if (FluxCustomWords.isDigit(char) || (char == '.'.code && i + 1 < code.length && FluxCustomWords.isDigit(code.charCodeAt(i + 1))
				&& (spaced || list.length == 0 || list[list.length - 1].type == Symbol)))
			{
				var pattern:EReg = ~/^(0[xX][0-9a-fA-F]+|[0-9]*\.?[0-9]+)/;
				pattern.match(code.substr(i, 40));
				var text:String = pattern.matched(1);
				push(Number, text.startsWith('.') ? '0$text' : text, i + text.length);
				i += text.length;
				continue;
			}
			if (FluxCustomWords.isWord(char))
			{
				var end:Int = i;
				while (end < code.length && FluxCustomWords.isWord(code.charCodeAt(end)))
					end++;
				push(Word, code.substring(i, end), end);
				i = end;
				continue;
			}
			var symbol:String = null;
			for (known in SYMBOLS)
				if (code.substr(i, known.length) == known)
				{
					symbol = known;
					break;
				}
			if (symbol == null)
				symbol = code.charAt(i);
			if (symbol == ';')
			{
				push(LineEnd, '', i + 1);
				i++;
				continue;
			}
			if ('()[]{}+-*/%=<>!.,:?&'.indexOf(symbol.charAt(0)) < 0)
				throw new FluxCustomError(row + 1, 'no sé qué es "$symbol"');
			if (symbol == '(' || symbol == '[')
				nested++;
			else if ((symbol == ')' || symbol == ']') && nested > 0)
				nested--;
			push(Symbol, symbol, i + symbol.length);
			i += symbol.length;
		}
		if (list.length > 0 && list[list.length - 1].type != LineEnd)
			push(LineEnd, '', i);
		return join(list);
	}

	/** Dónde termina un texto (después de la comilla). Adentro de `{ }` puede haber otras comillas: "Van {leer("veces")}". */
	static function textEnd(code:String, from:Int):Int
	{
		var quote:Int = code.charCodeAt(from);
		var i:Int = from + 1;
		while (i < code.length)
		{
			var char:Int = code.charCodeAt(i);
			if (char == '\n'.code)
				return i;
			if (char == quote)
				return i + 1;
			var close:Int = char == '{'.code ? braceEnd(code, i) : -1;
			i = close >= 0 ? close + 1 : i + (char == '\\'.code ? 2 : 1);
		}
		return code.length;
	}

	/** La `}` de una `{` de un texto, o -1 si no está en la misma línea. */
	static function braceEnd(code:String, from:Int):Int
	{
		var depth:Int = 0;
		var i:Int = from;
		while (i < code.length)
		{
			var char:Int = code.charCodeAt(i);
			if (char == '\n'.code)
				return -1;
			if (i > from && (char == '"'.code || char == "'".code))
			{
				var end:Int = code.indexOf(String.fromCharCode(char), i + 1);
				if (end < 0)
					return -1;
				i = end + 1;
				continue;
			}
			if (char == '{'.code)
				depth++;
			else if (char == '}'.code && --depth == 0)
				return i;
			i++;
		}
		return -1;
	}

	/** Reconoce las palabras y las frases ("si no", "mayor que"): quedan en un solo token con su `key`. */
	function join(list:Array<FluxCustomToken>):Array<FluxCustomToken>
	{
		var result:Array<FluxCustomToken> = [];
		var i:Int = 0;
		while (i < list.length)
		{
			var token:FluxCustomToken = list[i];
			if (token.type != Word || (i > 0 && list[i - 1].type == Symbol && list[i - 1].text == '.' && !token.spaced))
			{
				result.push(token);
				i++;
				continue;
			}
			var phrase:String = '';
			var best:Int = 0;
			var kind:String = null;
			var k:Int = i;
			while (k < list.length && k - i < longestPhrase && list[k].type == Word && list[k].line == token.line)
			{
				phrase += (k > i ? ' ' : '') + FluxCustomWords.normalize(list[k].text);
				if (words.exists(phrase))
				{
					best = k - i + 1;
					kind = words.get(phrase);
				}
				k++;
			}
			// "si no" es "sino" solo si no sigue nada más (o sigue otro "si"): "si no botplay" es una pregunta
			if (kind == 'sino' && best == 2 && FluxCustomWords.normalize(token.text) == 'si')
			{
				var after:FluxCustomToken = list[i + 2];
				if (after != null && after.type != LineEnd && after.text != '{' && after.text != ':' && FluxCustomWords.normalize(after.text) != 'si')
				{
					best = 1;
					kind = 'si';
				}
			}
			if (best == 0)
			{
				result.push(token);
				i++;
				continue;
			}
			token.spacedAfter = list[i + best - 1].spacedAfter;
			if (kind.startsWith('=')) // una palabra que no es de la base: un símbolo, un comando o cualquier nombre
			{
				token.text = kind.substr(1);
				if (!FluxCustomWords.isWord(token.text.charCodeAt(0)))
					token.type = Symbol;
			}
			else
				token.key = kind;
			result.push(token);
			i += best;
		}
		return result;
	}

	/** Las funciones y las variables de todo el script, antes de empezar: se pueden usar aunque estén más abajo. */
	function scanNames():Void
	{
		for (i in 0...tokens.length)
		{
			var next:FluxCustomToken = tokens[i + 1];
			if (next == null || next.type != Word)
				continue;
			if (tokens[i].key == 'funcion')
				functions.set(FluxCustomWords.normalize(next.text), true);
			else if (tokens[i].key == 'var' && tokens[i].indent == 0)
				declare(next.text);
		}
	}

	inline function declare(name:String):Void
		declared.set(FluxCustomWords.normalize(name), true);

	// ----- Moverse -----

	function peek(ahead:Int = 0):FluxCustomToken
		return at + ahead < tokens.length ? tokens[at + ahead] : null;

	function next():FluxCustomToken
	{
		var token:FluxCustomToken = tokens[at];
		at++;
		return token;
	}

	function isKey(key:String, ahead:Int = 0):Bool
	{
		var token:FluxCustomToken = peek(ahead);
		return token != null && token.key == key;
	}

	function isSymbol(text:String, ahead:Int = 0):Bool
	{
		var token:FluxCustomToken = peek(ahead);
		return token != null && token.type == Symbol && token.text == text;
	}

	function lineEnds():Bool
	{
		var token:FluxCustomToken = peek();
		return token == null || token.type == LineEnd;
	}

	function acceptKey(key:String):Bool
	{
		if (!isKey(key))
			return false;
		at++;
		return true;
	}

	function acceptSymbol(text:String):Bool
	{
		if (!isSymbol(text))
			return false;
		at++;
		return true;
	}

	/** Pasa las líneas vacías. Devuelve false si ya no hay más. */
	function skipLines():Bool
	{
		while (at < tokens.length && tokens[at].type == LineEnd)
			at++;
		return at < tokens.length;
	}

	function emit(row:Int, text:String):Void
	{
		row = Std.int(Math.max(row, line));
		line = row;
		while (out.length <= row)
			out.push(new StringBuf());
		out[row].add(text);
	}

	function endStatement():Void
	{
		if (lineEnds() || isSymbol('}') || isKey('sino') || isKey('fin'))
			return;
		fail('no entiendo "${describe(peek())}" acá');
	}

	static function describe(token:FluxCustomToken):String
		return token == null || token.type == LineEnd ? 'el final de la línea' : (token.type == Text ? '"${token.text}"' : token.text);

	// ----- Sentencias -----

	static final ASSIGN:Array<String> = ['=', '+=', '-=', '*=', '/=', '%='];

	/** Una palabra de la base que acá es el nombre de algo del jugador: `a = 3`, `cada.x`. */
	function isName(ahead:Int = 0):Bool
	{
		var after:FluxCustomToken = peek(ahead + 1);
		return after != null && after.type == Symbol && (ASSIGN.contains(after.text) || after.text == '.' || after.text == '++' || after.text == '--');
	}

	/** Una línea o un bloque. Los nombres de un bloque (sus variables y sus datos) no salen de él. */
	function statement():Void
	{
		var outside:Map<String, Bool> = declared.copy();
		var isVar:Bool = peek().key == 'var';
		readStatement();
		if (!isVar)
			declared = outside;
	}

	function readStatement():Void
	{
		var token:FluxCustomToken = peek();
		if (token.type == Raw)
		{
			next();
			emit(token.line, token.text + ' ');
			return;
		}
		switch (isName() ? null : token.key)
		{
			case 'cuando':
				event();
			case 'cada':
				every();
			case 'funcion':
				functionBlock();
			case 'si':
				ifBlock();
			case 'mientras':
				next();
				emit(token.line, 'while (${expression()}) {');
				block(token);
				emit(line, '} ');
			case 'repetir':
				next();
				var times:String = expression();
				acceptKey('veces');
				declare('vuelta');
				emit(token.line, 'for (vuelta in 0...Std.int($times)) {');
				block(token);
				emit(line, '} ');
			case 'para':
				forBlock();
			case 'var':
				next();
				var name:FluxCustomToken = next();
				if (name == null || name.type != Word)
					fail('después de "${token.text}" va el nombre de la variable', token);
				var value:String = acceptSymbol('=') ? expression() : 'null';
				declare(name.text);
				emit(token.line, 'var ${identifier(name.text)} = $value; ');
				endStatement();
			case 'devolver':
				next();
				if (functionDepth == 0)
					fail('"${token.text}" va adentro de un evento o de una función', token);
				emit(token.line, lineEnds() || isSymbol('}') ? 'return null; ' : 'return ${expression()}; ');
				endStatement();
			case 'salir' | 'seguir':
				next();
				emit(token.line, token.key == 'salir' ? 'break; ' : 'continue; ');
				endStatement();
			case 'esperar':
				next();
				if (functionDepth == 0)
					fail('"${token.text}" va adentro de un evento o de una función', token);
				var seconds:String = expression();
				if (isWordOf(peek(), ['segundo', 'segundos', 'seg', 'second', 'seconds']))
					next(); // "esperar 2 segundos"
				emit(token.line, 'task.wait($seconds); ');
				endStatement();
			case 'fin':
				fail('hay un "${token.text}" de más');
			case 'sino':
				fail('este "${token.text}" no tiene su "si"');
			default:
				simple();
		}
	}

	/** Lo de adentro de un evento, una función, un "si"... Devuelve cómo terminó: 'fin', 'sino' o 'linea'. */
	function block(header:FluxCustomToken, canElse:Bool = false):String
	{
		var then:Bool = acceptKey('entonces');
		var colon:Bool = acceptSymbol(':');
		blockDepth++;
		var ending:String = blockBody(header, canElse, then || colon);
		blockDepth--;
		return ending;
	}

	function blockBody(header:FluxCustomToken, canElse:Bool, oneLine:Bool):String
	{
		if (acceptSymbol('{'))
		{
			while (true)
			{
				if (!skipLines())
					fail('falta la "}" de "${header.text}"', header);
				if (isSymbol('}'))
				{
					line = Std.int(Math.max(line, next().line));
					// "} sino {", también en la línea siguiente
					var back:Int = at;
					if (canElse && skipLines() && isKey('sino'))
						return 'sino';
					at = back;
					return 'fin';
				}
				statement();
			}
		}
		if (!lineEnds())
		{
			if (!oneLine)
				fail('no entiendo "${describe(peek())}" acá. Lo que hace "${header.text}" va en las líneas de abajo (o después de "entonces")');
			statement();
			if (canElse && isKey('sino'))
				return 'sino';
			acceptKey('fin'); // "si x entonces y fin"
			return 'linea';
		}

		while (true)
		{
			if (!skipLines())
			{
				if (definition.indented)
					return 'fin';
				fail('falta el "fin" de "${header.text}"', header);
			}
			var token:FluxCustomToken = peek();
			if (definition.indented && token.indent <= header.indent)
				return canElse && token.key == 'sino' && token.indent == header.indent ? 'sino' : 'fin';
			if (token.key == 'fin' && !isName())
			{
				next();
				line = Std.int(Math.max(line, token.line));
				return 'fin';
			}
			if (canElse && token.key == 'sino')
				return 'sino';
			statement();
		}
	}

	function ifBlock():Void
	{
		var token:FluxCustomToken = next();
		emit(token.line, 'if (${expression()}) {');
		var ending:String = block(token, true);
		while (ending == 'sino')
		{
			var other:FluxCustomToken = next();
			if (isKey('si') && peek().line == other.line)
			{
				next();
				emit(other.line, '} else if (${expression()}) {');
				ending = block(token, true);
			}
			else
			{
				emit(other.line, '} else {');
				if (!lineEnds() && !isSymbol('{') && !isSymbol(':')) // "si x entonces a sino b"
				{
					blockDepth++;
					statement();
					blockDepth--;
					acceptKey('fin');
				}
				else
					block(token);
				ending = 'fin';
			}
		}
		emit(line, '} ');
	}

	function forBlock():Void
	{
		var token:FluxCustomToken = next();
		var name:FluxCustomToken = next();
		if (name == null || name.type != Word)
			fail('después de "${token.text}" va el nombre de la variable', token);
		var id:String = identifier(name.text);
		if (acceptKey('en'))
			emit(token.line, 'for ($id in ${expression()}) {');
		else
		{
			if (!acceptKey('de') && !acceptSymbol('='))
				fail('escribe "${token.text} ${name.text} de 1 a 10" o "${token.text} ${name.text} en lista"', token);
			var from:String = expression();
			if (!acceptKey('a') && !acceptSymbol(','))
				fail('falta hasta dónde: "${token.text} ${name.text} de $from a 10"', token);
			var to:String = expression();
			var step:FluxCustomToken = peek();
			if (step != null && step.type == Word && ['paso', 'step', 'pasos'].contains(FluxCustomWords.normalize(step.text)))
			{
				next();
				var by:String = expression();
				emit(token.line, 'var $id = $from - ($by); while (($id += $by) <= $to) {');
			}
			else
				emit(token.line, 'for ($id in Std.int($from)...(Std.int($to) + 1)) {');
		}
		declare(name.text);
		block(token);
		emit(line, '} ');
	}

	// ----- Eventos y funciones -----

	/** Los nombres entre paréntesis (o sueltos, si es una función): `(a, b = 2)`. */
	function readParams(loose:Bool):{names:Array<String>, defaults:String}
	{
		var names:Array<String> = [];
		var defaults:String = '';
		var closed:Bool = isSymbol('(');
		if (!closed && !loose)
			return {names: names, defaults: defaults};
		if (closed)
			next();
		while (true)
		{
			var token:FluxCustomToken = peek();
			if (closed && acceptSymbol(')'))
				break;
			if (token == null || token.type != Word || token.key == 'entonces')
			{
				if (closed)
					fail('falta el ")"', token);
				break;
			}
			next();
			declare(token.text);
			var id:String = identifier(token.text);
			names.push(id);
			if (acceptSymbol('='))
				defaults += 'if ($id == null) $id = ${expression()}; ';
			acceptSymbol(',');
		}
		return {names: names, defaults: defaults};
	}

	function functionBlock():Void
	{
		var token:FluxCustomToken = next();
		var name:FluxCustomToken = next();
		if (name == null || name.type != Word)
			fail('después de "${token.text}" va el nombre de la función', token);
		var id:String = identifier(name.text);
		var params = readParams(true);
		if (FluxCustomWords.isCallback(id)) // `funcion onBeatHit()` es lo mismo que `cuando onBeatHit`
		{
			handler(token, id, params.names, null, params.defaults);
			return;
		}
		emit(token.line, 'function $id(${[for (param in params.names) '?$param'].join(', ')}) {${params.defaults}');
		functionDepth++;
		block(token);
		functionDepth--;
		emit(line, '} ');
	}

	/** `cuando golpe`, `cuando golpe 32`, `cuando nota (n)`, `cuando onBeatHit`... */
	function event():Void
	{
		var token:FluxCustomToken = next();
		checkTop(token);

		// el nombre más largo que esté en la lista: primero los del jugador
		var found:FluxCustomEvent = null;
		var length:Int = 0;
		var phrase:String = '';
		var k:Int = 0;
		while (peek(k) != null && (peek(k).type == Word || (k > 0 && peek(k).type == Number)) && k < 5)
		{
			phrase += (k > 0 ? ' ' : '') + FluxCustomWords.normalize(peek(k).text);
			k++;
			var match:FluxCustomEvent = findEvent(phrase);
			if (match != null)
			{
				found = match;
				length = k;
			}
		}
		if (found == null)
		{
			var name:FluxCustomToken = peek();
			if (name == null || name.type != Word)
				fail('después de "${token.text}" va el nombre del evento', token);
			if (!FluxCustomWords.isCallback(name.text))
				fail('no conozco el evento "${name.text}". Hay: ' + eventNames().join(', '));
			found = {name: name.text, func: name.text};
			length = 1;
		}
		at += length;

		// `cuando evento "Hey!" (nombre, valor)`: lo que se pregunta y los nombres, en cualquier orden
		var names:Array<String> = [];
		var values:Array<String> = [];
		var defaults:String = '';
		while (!headerEnds())
			if (isSymbol('(') && namesAhead())
			{
				var params = readParams(false);
				names = params.names;
				defaults = params.defaults;
			}
			else
			{
				values.push(expression(true));
				acceptSymbol(',');
			}
		handler(token, found.func, names, conditionOf(found, values), defaults, found.args);
	}

	/** Si lo que sigue es `(uno, dos)` y no hay nada más: son nombres y no una cuenta. */
	function namesAhead():Bool
	{
		var k:Int = 1;
		while (peek(k) != null && (peek(k).type == Word || isSymbol(',', k)))
			k++;
		if (!isSymbol(')', k))
			return false;
		var after:FluxCustomToken = peek(k + 1);
		return after == null || after.type == LineEnd || after.key == 'entonces' || (after.type == Symbol && (after.text == '{' || after.text == ':'))
			|| after.type == Text || after.type == Number;
	}

	/** Los eventos que se pueden usar (los del jugador primero, y los que vienen solo en español). */
	function eventNames():Array<String>
	{
		var names:Array<String> = [for (event in definition.events) event.name];
		var known:Array<String> = [];
		for (event in FluxCustomCommands.EVENTS)
		{
			var kind:String = event.func + event.condition;
			if (known.contains(kind)) // la misma en inglés
				continue;
			known.push(kind);
			names.push(event.name);
		}
		return names;
	}

	function findEvent(name:String):FluxCustomEvent
	{
		for (list in [definition.events, FluxCustomCommands.EVENTS])
			for (event in list)
				if (FluxCustomWords.normalize(event.name) == name)
					return event;
		return null;
	}

	/** `cada 4 golpes`, `cada 2 segundos` */
	function every():Void
	{
		var token:FluxCustomToken = next();
		checkTop(token);
		var amount:String = peek() != null && peek().type == Word && FluxCustomCommands.EVERY.exists(FluxCustomWords.normalize(peek().text)) ? '1' : expression();
		var unit:FluxCustomToken = next();
		var event:FluxCustomEvent = unit != null && unit.type == Word ? FluxCustomCommands.EVERY.get(FluxCustomWords.normalize(unit.text)) : null;
		if (event == null)
			fail('escribe "${token.text} $amount golpes", "pasos", "secciones" o "segundos"', token);
		handler(token, event.func, [], conditionOf(event, [amount]), '', event.args);
	}

	function checkTop(token:FluxCustomToken):Void
		if (blockDepth > 0)
			fail('"${token.text}" no puede ir adentro de otro bloque: ¿falta un "fin" más arriba?', token);

	/** La condición del evento con sus datos puestos, o null si no hay que preguntar nada. */
	function conditionOf(event:FluxCustomEvent, values:Array<String>):String
	{
		if (event.condition == null)
			return null;
		var condition:String = event.condition;
		if (condition.indexOf("$1") >= 0 && values.length == 0)
			return null; // "cuando golpe": en todos
		for (i in 0...values.length)
			condition = condition.replace('$' + (i + 1), values[i]);
		return condition.replace('$' + 'id', '"e${handlers.length}"');
	}

	function handler(token:FluxCustomToken, func:String, names:Array<String>, condition:String, defaults:String, ?args:Array<String>):Void
	{
		if (args == null)
			args = CALLBACK_ARGS.exists(func) ? CALLBACK_ARGS.get(func) : [];
		for (arg in args)
			declare(arg);
		// los nombres del script, además de los de siempre (que usan las condiciones)
		var renames:String = '';
		var params:Array<String> = args.copy();
		for (i in 0...names.length)
			if (i >= params.length)
				params.push(names[i]);
			else if (names[i] != params[i])
				renames += 'var ${names[i]} = ${params[i]}; ';

		// en los scripts globales, curBeat y curStep llegan un poco tarde: gana el número del evento
		var counter:String = switch (func)
		{
			case 'onBeatHit': 'curBeat';
			case 'onStepHit': 'curStep';
			case 'onSectionHit': 'curSection';
			default: null;
		}
		if (counter != null)
			renames += 'var $counter = numero != null ? numero : $counter; ';

		var name:String = '__evento${handlers.length}';
		handlers.push({func: func, name: name, args: params.length});
		emit(token.line, 'function $name(${[for (param in params) '?$param'].join(', ')}) {$defaults$renames' + (condition != null ? 'if ($condition) {' : '{'));
		functionDepth++;
		block(token);
		functionDepth--;
		emit(line, '}} ');
	}

	/** Las funciones que llama el juego: un script puede tener varias veces el mismo evento. */
	function finish():Void
	{
		var done:Array<String> = [];
		for (first in handlers)
		{
			if (done.contains(first.func))
				continue;
			done.push(first.func);
			var same = handlers.filter(handler -> handler.func == first.func);
			var count:Int = 0;
			for (handler in same)
				count = Std.int(Math.max(count, handler.args));
			var args:Array<String> = [for (i in 0...count) 'd$i'];
			var body:String = 'var r = null; var v = null; ';
			for (handler in same)
				body += 'v = ${handler.name}(${args.slice(0, handler.args).join(', ')}); if (v != null) r = v; ';
			emit(line, 'function ${first.func}(${[for (arg in args) '?$arg'].join(', ')}) { ${body}return r; } ');
		}
	}

	// ----- Comandos y asignaciones -----

	function simple():Void
	{
		var token:FluxCustomToken = peek();
		if (token.type != Word)
		{
			// una expresión suelta: `(algo).cosa()`
			if (token.type == Symbol && token.text == '(')
			{
				emit(token.line, expression() + '; ');
				endStatement();
				return;
			}
			fail('una línea no puede empezar con "${describe(token)}"');
		}

		// `decir "hola"`: un comando o una función del script
		var after:FluxCustomToken = peek(1);
		var plainCall:Bool = after == null || after.type != Symbol || !(ASSIGN.contains(after.text) || after.text == '.' || after.text == '++' || after.text == '--'
			|| ((after.text == '(' || after.text == '[') && !after.spaced));
		if (plainCall && isCallable(token.text))
		{
			next();
			emit(token.line, '${callee(token.text)}(${arguments().join(', ')}); ');
			endStatement();
			return;
		}

		var start:Int = at;
		var target:String = postfix(false);
		var symbol:FluxCustomToken = peek();
		if (symbol != null && symbol.type == Symbol && ASSIGN.contains(symbol.text))
		{
			next();
			checkTarget(target, token);
			emit(token.line, '$target ${symbol.text} ${expression()}; ');
		}
		else if (acceptSymbol('++'))
			emit(token.line, '$target += 1; ');
		else if (acceptSymbol('--'))
			emit(token.line, '$target -= 1; ');
		else if (lineEnds() || isSymbol('}') || isKey('sino') || isKey('fin'))
		{
			if (target.endsWith(')') && at - start > 1)
				emit(token.line, '$target; ');
			else if (at - start == 1 && aliasOf(token.text) == null && !declared.exists(FluxCustomWords.normalize(token.text)))
				emit(token.line, '$target(); '); // una función de Flux o de Psych sin datos
			else
				fail('¿qué hago con "${token.text}"? Por ejemplo: ${token.text} = 1', token);
		}
		else
		{
			var values:Array<String> = arguments();
			if (values.length == 1 && (aliasOf(token.text) != null || declared.exists(FluxCustomWords.normalize(token.text))) && at - start >= 2
				&& target.indexOf('(') < 0)
			{
				checkTarget(target, token);
				emit(token.line, '$target = ${values[0]}; '); // `botplay si`, `vida 2`
			}
			else
				emit(token.line, '$target(${values.join(', ')}); '); // `bf.playAnim "hey" si`, `makeLuaSprite "x" "y" 0 0`
		}
		endStatement();
	}

	function checkTarget(target:String, token:FluxCustomToken):Void
		if (target.startsWith('(') || target.startsWith('__c.') || ['curBeat', 'curStep', 'curSection', 'Function_Stop'].contains(target))
			fail('"${token.text}" no se puede cambiar', token);

	/** Los datos de un comando, con comas o sin comas, hasta el final de la línea. */
	function arguments():Array<String>
	{
		var list:Array<String> = [];
		while (!headerEnds())
		{
			if (list.length > 0 && isFiller())
				next();
			var number:Bool = peek().type == Number;
			list.push(expression(true));
			if (number && isWordOf(peek(), ['segundo', 'segundos', 'seg', 'second', 'seconds']))
				next();
			acceptSymbol(',');
		}
		return list;
	}

	/** El final de los datos de una línea: no hay más, o empieza el bloque. */
	function headerEnds():Bool
		return lineEnds() || isSymbol('{') || isSymbol('}') || isSymbol(':') || isKey('entonces') || isKey('sino') || isKey('fin');

	/** `mover bf a 700 300 en 0.5 segundos`: "a", "en" y "de" están de adorno. */
	function isFiller():Bool
	{
		var token:FluxCustomToken = peek();
		if (token.key != 'a' && token.key != 'en' && token.key != 'de' || declared.exists(FluxCustomWords.normalize(token.text)))
			return false;
		var after:FluxCustomToken = peek(1);
		return after != null && (after.type == Word || after.type == Number || after.type == Text || (after.type == Symbol && (after.text == '-' || after.text == '(')));
	}

	static function isWordOf(token:FluxCustomToken, list:Array<String>):Bool
		return token != null && token.type == Word && list.contains(FluxCustomWords.normalize(token.text));

	// ----- Nombres -----

	static inline function identifier(name:String):String
		return FluxCustomCommands.identifier(name);

	function aliasOf(name:String):String
	{
		var key:String = FluxCustomWords.normalize(name);
		if (declared.exists(key))
			return null;
		var own:String = definition.variables.get(key);
		return own != null ? own : FluxCustomCommands.VARIABLES.get(key);
	}

	function isCallable(name:String):Bool
	{
		var key:String = FluxCustomWords.normalize(name);
		return !declared.exists(key) && (commands.exists(key) || functions.exists(key) || FluxCustomCommands.COMMANDS.exists(key));
	}

	function callee(name:String):String
	{
		var key:String = FluxCustomWords.normalize(name);
		if (!declared.exists(key))
		{
			if (commands.exists(key))
				return '__u_' + identifier(name);
			if (!functions.exists(key) && FluxCustomCommands.COMMANDS.exists(key))
				return '__c.' + FluxCustomCommands.COMMANDS.get(key);
		}
		return identifier(name);
	}

	// ----- Expresiones -----

	/** `inArgs`: son datos de un comando separados por espacios (`mover bf -10 20` son tres). */
	function expression(inArgs:Bool = false):String
	{
		var left:String = andExpression(inArgs);
		while (isOperator('o') || isSymbol('||'))
		{
			next();
			left = '($left || ${andExpression(inArgs)})';
		}
		return left;
	}

	function andExpression(inArgs:Bool):String
	{
		var left:String = notExpression(inArgs);
		while (isOperator('y') || isSymbol('&&'))
		{
			next();
			left = '($left && ${notExpression(inArgs)})';
		}
		return left;
	}

	/** "y", "o", "no", "es"... como operadores: no lo son si el script tiene una variable con ese nombre (`mover(x, y)`). */
	function isOperator(key:String, ahead:Int = 0):Bool
		return isKey(key, ahead) && !declared.exists(FluxCustomWords.normalize(peek(ahead).text));

	/** Si después de esta palabra no hay nada más que leer: `botplay no`. */
	function nothingAfter(inArgs:Bool):Bool
	{
		var after:FluxCustomToken = peek(1);
		return after == null || after.type == LineEnd || after.key == 'entonces' || after.key == 'sino' || after.key == 'fin'
			|| (after.type == Symbol && [',', ')', ']', '}', '{', ':'].contains(after.text)) || (inArgs && after.type == Text);
	}

	function notExpression(inArgs:Bool):String
	{
		if (isOperator('no') && !nothingAfter(inArgs))
		{
			next();
			return '!(${notExpression(inArgs)})';
		}
		if (isSymbol('!'))
		{
			next();
			return '!(${notExpression(inArgs)})';
		}
		return compareExpression(inArgs);
	}

	function compareExpression(inArgs:Bool):String
	{
		var left:String = addExpression(inArgs);
		while (true)
		{
			var sign:String = compareOperator();
			if (sign == null)
				return left;
			left = '($left $sign ${addExpression(inArgs)})';
		}
	}

	/** Lee `==`, `<`, `es`, `no es`, `es mayor que`... o devuelve null. */
	function compareOperator():String
	{
		var token:FluxCustomToken = peek();
		if (token == null)
			return null;
		if (token.type == Symbol)
		{
			if (['==', '!=', '<', '>', '<=', '>='].contains(token.text))
				return next().text;
			if (token.text == '=') // `si vida = 0`: es una pregunta, no un cambio
			{
				next();
				return '==';
			}
			return null;
		}
		var negated:Bool = false;
		if (isOperator('no') && (isKey('es', 1) || isKey('mayor', 1) || isKey('menor', 1)))
		{
			next();
			negated = true;
		}
		if (!isOperator('es') && !isOperator('mayor') && !isOperator('menor'))
			return null;
		var equal:Bool = acceptKey('es');
		if (equal && isKey('no') && !nothingAfter(false)) // "es no igual"...
		{
			next();
			negated = !negated;
		}
		if (acceptKey('mayor'))
			return negated ? '<=' : '>';
		if (acceptKey('menor'))
			return negated ? '>=' : '<';
		return negated ? '!=' : '==';
	}

	/** En los datos de un comando, un `-` pegado a lo que sigue y con espacio antes empieza otro dato. */
	function startsArgument(token:FluxCustomToken, inArgs:Bool):Bool
		return inArgs && token.spaced && !token.spacedAfter;

	function addExpression(inArgs:Bool):String
	{
		var left:String = mulExpression(inArgs);
		while ((isSymbol('+') || isSymbol('-')) && !startsArgument(peek(), inArgs))
		{
			var sign:String = next().text;
			left = '($left $sign ${mulExpression(inArgs)})';
		}
		return left;
	}

	function mulExpression(inArgs:Bool):String
	{
		var left:String = unaryExpression(inArgs);
		while (isSymbol('*') || isSymbol('/') || isSymbol('%'))
		{
			var sign:String = next().text;
			left = '($left $sign ${unaryExpression(inArgs)})';
		}
		return left;
	}

	function unaryExpression(inArgs:Bool):String
	{
		if (acceptSymbol('-'))
			return '-' + unaryExpression(inArgs);
		if (acceptSymbol('+'))
			return unaryExpression(inArgs);
		return postfix(inArgs);
	}

	function postfix(inArgs:Bool):String
	{
		var value:String = primary(inArgs);
		while (true)
		{
			var token:FluxCustomToken = peek();
			if (token == null || token.type != Symbol)
				return value;
			switch (token.text)
			{
				case '.':
					next();
					var field:FluxCustomToken = next();
					if (field == null || field.type != Word)
						fail('después del punto va el nombre de algo', token);
					value += '.' + identifier(field.text);
				case '(':
					if (token.spaced)
						return value;
					value += '(' + callArguments() + ')';
				case '[':
					if (token.spaced)
						return value;
					next();
					var index:String = expression();
					if (!acceptSymbol(']'))
						fail('falta el "]"');
					value += '[$index]';
				default:
					return value;
			}
		}
	}

	function callArguments():String
	{
		next(); // el "("
		var list:Array<String> = [];
		while (!acceptSymbol(')'))
		{
			if (lineEnds())
				fail('falta el ")"');
			list.push(expression());
			if (!acceptSymbol(',') && !isSymbol(')'))
				fail('entre los datos va una coma, y al final un ")"');
		}
		return list.join(', ');
	}

	function primary(inArgs:Bool):String
	{
		var token:FluxCustomToken = peek();
		if (token == null || token.type == LineEnd)
			fail('acá falta algo');
		switch (token.type)
		{
			case Number:
				return next().text;
			case Text:
				return text(next());
			case Symbol:
				switch (token.text)
				{
					case '(':
						next();
						var inside:String = expression();
						if (!acceptSymbol(')'))
							fail('falta el ")"', token);
						return '($inside)';
					case '[':
						next();
						var items:Array<String> = [];
						while (!acceptSymbol(']'))
						{
							if (lineEnds())
								fail('falta el "]"', token);
							items.push(expression());
							acceptSymbol(',');
						}
						return '[${items.join(', ')}]';
					case '{':
						next();
						var fields:Array<String> = [];
						while (true)
						{
							skipLines();
							if (acceptSymbol('}'))
								break;
							var name:FluxCustomToken = next();
							if (name == null || (name.type != Word && name.type != Text) || !acceptSymbol(':'))
								fail('un objeto se escribe así: {x: 1, y: 2}', token);
							fields.push('${identifier(name.text)}: ${expression()}');
							acceptSymbol(',');
						}
						return '{${fields.join(', ')}}';
					default:
						fail('no entiendo "${token.text}" acá');
				}
			default:
		}

		next();
		switch (token.key)
		{
			case 'verdadero' | 'si': // `botplay si`
				return 'true';
			case 'falso' | 'no':
				return 'false';
			case 'nada':
				return 'null';
			case 'nuevo':
				var type:FluxCustomToken = next();
				if (type == null || type.type != Word)
					fail('después de "${token.text}" va el nombre de la clase', token);
				return 'new ${identifier(type.text)}(${isSymbol('(') ? callArguments() : ''})';
			default:
		}

		if (isSymbol('(') && !peek().spaced)
			return callee(token.text); // la llamada la termina postfix()
		// atajos de dos palabras: "mis flechas"
		var second:FluxCustomToken = peek();
		if (second != null && second.type == Word && second.line == token.line)
		{
			var both:String = aliasOf(token.text + ' ' + second.text);
			if (both != null)
			{
				next();
				return both;
			}
		}
		var alias:String = aliasOf(token.text);
		return alias != null ? alias : identifier(token.text);
	}

	/** "Hola {nombre}" -> ("Hola " + nombre) */
	function text(token:FluxCustomToken):String
	{
		var source:String = token.text;
		var parts:Array<String> = [];
		var plain:StringBuf = new StringBuf();
		var hasText:Bool = false;
		var i:Int = 0;
		var flush = function()
		{
			// el primero va aunque esté vacío, para que lo demás se sume como texto
			if (parts.length == 0 || plain.length > 0)
				parts.push(haxe.Json.stringify(plain.toString()));
			plain = new StringBuf();
		}
		while (i < source.length)
		{
			var char:String = source.charAt(i);
			if (char == '\\' && i + 1 < source.length)
			{
				var after:String = source.charAt(i + 1);
				plain.add(switch (after)
				{
					case 'n': '\n';
					case 't': '\t';
					default: after;
				});
				i += 2;
				continue;
			}
			if (char == '{')
			{
				var end:Int = braceEnd(source, i);
				var value:String = end > i + 1 ? embedded(source.substring(i + 1, end), token.line) : null;
				if (value != null)
				{
					flush();
					parts.push(value);
					hasText = true;
					i = end + 1;
					continue;
				}
			}
			plain.add(char);
			i++;
		}
		flush();
		return hasText ? '(${parts.join(' + ')})' : parts[0];
	}

	/** Lo de adentro de unas llaves en un texto, o null si no es una cuenta ni una variable. */
	function embedded(source:String, row:Int):String
	{
		var savedTokens:Array<FluxCustomToken> = tokens;
		var savedAt:Int = at;
		var result:String = null;
		try
		{
			tokens = readTokens(source, row);
			at = 0;
			if (tokens.length > 0)
			{
				result = expression();
				if (!lineEnds())
					result = null;
			}
		}
		catch (e:FluxCustomError)
		{
			result = null;
		}
		tokens = savedTokens;
		at = savedAt;
		return result;
	}
}
#end
