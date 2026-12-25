package flux.scripting;

#if PYTHON_ALLOWED
import flux.vm.FluxVM;

using StringTools;

/**
 * Scripts `.py` (y `.pyg`, los globales): Python 3 con pocketpy (https://github.com/pocketpy/pocketpy, de blueloveTH,
 * licencia MIT; incluido en source/flux/vendor/pocketpy). La idea de tener Python en un engine de FNF es de MultiSlice y su
 * extension-python.
 *
 * Los objetos del juego se usan directo, y una clase del script puede heredar de una del juego:
 *
 *   class Estrella(FlxSprite):
 *       def __init__(self, x, y):
 *           super().__init__(x, y)
 *           self.makeGraphic(80, 80, FlxColor.YELLOW)
 *
 *       def update(self, elapsed):
 *           super().update(elapsed)
 *           self.angle += 90 * elapsed
 *
 *   def onSongStart():
 *       estrella = add(Estrella(200, 100))
 *       yield 2                  # espera 2 segundos sin detener el juego
 *       yield waitBeat(4)        # 4 beats; también waitStep(2) y waitFor('evento')
 *       FlxTween.tween(estrella, {'x': 600}, 1, ease=FlxEase.quadOut)
 *
 *   @on('beatHit')
 *   def saludo(beat):
 *       if beat % 4 == 0:
 *           boyfriend.playAnim('hey', True)
 *
 * Los campos del juego se leen con su nombre (`health`) y se cambian con `game.health = 2`, o con `global health` antes,
 * como cualquier variable de Python que no es de la función.
 */
class FluxPython extends FluxVMScript
{
	/** Lo que Python ya tiene, o que tiene otro sentido. */
	static final RESERVED:Array<String> = [
		'print', 'wait', 'on', 'off', 'start', 'after', 'every', 'exit', 'quit', 'int', 'float', 'str', 'list', 'dict', 'set', 'tuple', 'bool', 'type',
		'object', 'len', 'range', 'min', 'max', 'sum', 'abs', 'round', 'map', 'filter', 'zip', 'super', 'self', 'input', 'open', 'long', 'unicode',
		'xrange', 'bytes', 'Exception'
	];

	static final FRAME:EReg = ~/^\s*File "(.*)", line (\d+)/;

	public function new(origin:String, code:String, ?parent:Dynamic)
	{
		super(origin, code, parent, FluxVM.PYTHON, RESERVED);
		language = 'Python';
		scope.extensions = ['.py'];
	}

	/** La última línea del script por la que pasó el error. */
	override function placeOf(trace:String):String
	{
		var place:String = '';
		if (trace != null)
			for (line in trace.split('\n'))
				if (FRAME.match(line) && !FRAME.matched(1).startsWith('<'))
					place = placeAt(FRAME.matched(1), FRAME.matched(2));
		return place;
	}

	static final SYNTAX:Array<{pattern:EReg, text:String}> = [
		{pattern: ~/^invalid syntax$/, text: 'el código está mal escrito'},
		{pattern: ~/^expected an expression, got (.*)$/, text: 'falta un valor (hay $1)'},
		{pattern: ~/^expected an infix operator, got (.*)$/, text: 'acá no va $1'},
		{pattern: ~/^expected '(.*)', got '(.*)'$/, text: 'falta $1 (hay $2)'},
		{pattern: ~/^expected statement end$/, text: 'sobra algo al final de la línea'},
		{pattern: ~/^expected a new line after ':'$/, text: 'después de ":" va una línea nueva, con más espacios'},
		{pattern: ~/^EOL while scanning string literal$/, text: 'falta cerrar un texto'},
		{pattern: ~/^unterminated f-string expression$/, text: 'falta cerrar una { de un texto f'},
		{pattern: ~/^unindent does not match any outer indentation level$/, text: 'los espacios del principio de la línea no coinciden con los de arriba'},
		{pattern: ~/^'(return|yield|yield from)' outside function$/, text: '$1 solo puede ir en una función'},
		{pattern: ~/^'(break|continue)' .*loop$/, text: '$1 solo puede ir en un for o un while'},
		{pattern: ~/^finally clause is not supported yet$/, text: 'este Python no tiene finally'},
		{pattern: ~/^nested class is not allowed$/, text: 'este Python no puede tener una clase adentro de otra'},
		{pattern: ~/^class definition not allowed here$/, text: 'este Python no puede tener una clase adentro de una función'},
		{pattern: ~/^positional argument follows keyword argument$/, text: 'los argumentos con nombre van después de los otros'},
		{pattern: ~/^duplicate argument name$/, text: 'dos argumentos se llaman igual'},
		{pattern: ~/^invalid char: (.*)$/, text: 'hay un signo que no va: $1'},
		{pattern: ~/^invalid number literal$/, text: 'ese número está mal escrito'},
		{pattern: ~/^maximum number of local variables exceeded$/, text: 'una función tiene demasiadas variables'}
	];

	static final MESSAGES:Array<{pattern:EReg, text:String}> = [
		{pattern: ~/^'NoneType' object has no attribute '(.*)'$/, text: 'se usó "$1" de algo que es None'},
		{pattern: ~/^type object '(.*)' has no attribute '(.*)'$/, text: 'la clase $1 no tiene "$2"'},
		{pattern: ~/^'module' object has no attribute '(.*)'$/, text: 'ese módulo no tiene "$1"'},
		{pattern: ~/^'(.*)' object has no attribute '__len__'$/, text: 'len() no se puede usar con $1'},
		{pattern: ~/^'(una lista|un objeto)' object has no attribute '(.*)'$/, text: '$1 no tiene "$2"'},
		{pattern: ~/^'(.*)' object has no attribute '(.*)'$/, text: 'un objeto $1 no tiene "$2"'},
		{pattern: ~/^'NoneType' object is not callable$/, text: 'se llamó a algo que es None'},
		{pattern: ~/^'(.*)' object is not callable$/, text: 'eso no es una función (es $1)'},
		{pattern: ~/^'(.*)' object is not (?:iterable|an iterator)$/, text: 'eso no se puede recorrer (es $1)'},
		{pattern: ~/^'(.*)' object is not subscriptable$/, text: 'a eso no se le puede poner [ ] (es $1)'},
		{pattern: ~/^'(.*)' object does not support item (?:assignment|deletion)$/, text: 'eso no se puede cambiar con [ ] (es $1)'},
		{pattern: ~/^'(.*)' type does not support '__contains__'$/, text: 'no se puede usar "in" con $1'},
		{pattern: ~/^unsupported operand type\(s\) for '(.*)': '(.*)' and '(.*)'$/, text: 'no se puede hacer "$1" entre $2 y $3'},
		{pattern: ~/^(.*)\(\) takes (\d+) positional arguments but (\d+) were given$/, text: '$1() lleva $2 argumentos y se le pasaron $3'},
		{pattern: ~/^(.*)\(\) missing required argument '(.*)'$/, text: 'a $1() le falta el argumento "$2"'},
		{pattern: ~/^(.*)\(\) got multiple values for argument '(.*)'$/, text: '$1() recibió dos veces "$2"'},
		{pattern: ~/^(.*)\(\) takes no arguments$/, text: '$1() no lleva argumentos'},
		{pattern: ~/^'(.*)' is an invalid keyword argument for (.*)\(\)$/, text: '$2() no tiene un argumento llamado "$1"'},
		{pattern: ~/^too many arguments \((.*)\)$/, text: 'demasiados argumentos para $1()'},
		{pattern: ~/^expected '(.*)', got '(.*)'$/, text: 'tiene que ser $1, y es $2'},
		{pattern: ~/^cannot access local variable '(.*)' where it is not associated with a value$/, text: '"$1" se usó antes de darle un valor. Si es del juego o de afuera de la función, falta poner "global $1" al principio'},
		{pattern: ~/^(?:No module named|module) '(.*?)'(?: not found)?$/, text: 'no existe el módulo "$1"'},
		{pattern: ~/^cannot import name '(.*)'(?: from .*)?$/, text: 'no se puede importar "$1"'},
		{pattern: ~/^.*(?:division|modulo) by zero$/, text: 'división por cero'},
		{pattern: ~/^list index out of range$/, text: 'la lista no tiene ese lugar'},
		{pattern: ~/^(-?\d+) not in \[0, (\d+)\)$/, text: 'la lista no tiene el lugar $1 (tiene $2)'},
		{pattern: ~/^(?:list|tuple|string) indices must be integers$/, text: 'el lugar de una lista tiene que ser un número entero'},
		{pattern: ~/^list\.(?:remove|index)\(x\): x not in list$/, text: 'eso no está en la lista'},
		{pattern: ~/^expected (\d+) values to unpack, got (\d+)$/, text: 'hacen falta $1 valores y hay $2'},
		{pattern: ~/^invalid literal for (?:int|float)\(\)(?: with base \d+)?: (.*)$/, text: 'eso no es un número: $1'},
		{pattern: ~/^maximum recursion depth exceeded$|^value stack overflow$/, text: 'una función se llama a sí misma sin fin'},
		{pattern: ~/^(?:watchdog )?timeout$/, text: 'el script tardó demasiado (¿un bucle sin fin?)'},
		{pattern: ~/^generator raised StopIteration$/, text: 'next() llegó al final'}
	];

	static final UNDEFINED:EReg = ~/^name '(.*)' is not defined$/;
	static final KIND:EReg = ~/^(\w+): /;
	static final KNOWN:Array<String> = [
		'RuntimeError', 'TypeError', 'NameError', 'AttributeError', 'ValueError', 'IndexError', 'SyntaxError', 'ImportError', 'IndentationError',
		'UnboundLocalError', 'RecursionError', 'TimeoutError', 'ZeroDivisionError', 'Exception'
	];

	/** Los tipos de Python que tienen los objetos del juego. */
	static final TYPES:Map<String, String> = [
		'HaxeObject' => 'un objeto del juego',
		'HaxeArray' => 'una lista',
		'HaxeMap' => 'un Map',
		'HaxeFunction' => 'una función',
		'NoneType' => 'None'
	];

	/** Lo que pocketpy llama @eol, @indent... */
	static final TOKENS:Map<String, String> = [
		'@eof' => 'el final del archivo',
		'@eol' => 'el final de la línea',
		'@id' => 'un nombre',
		'@num' => 'un número',
		'@str' => 'un texto',
		'@indent' => 'una línea con más espacios',
		'@dedent' => 'una línea con menos espacios'
	];

	override function translate(message:String):String
	{
		var kind:String = KIND.match(message) ? KIND.matched(1) : '';
		var text:String = KNOWN.contains(kind) ? message.substr(kind.length + 2) : message;
		if (kind == 'KeyError')
			return 'no tiene la clave ${message.substr(10)}';
		if (UNDEFINED.match(text))
			return unknownName(UNDEFINED.matched(1));
		var syntax:Bool = kind == 'SyntaxError';
		for (rule in (syntax ? SYNTAX : MESSAGES))
			if (rule.pattern.match(text))
			{
				var result:String = rule.text;
				for (i in 1...4)
				{
					if (result.indexOf('$$$i') < 0)
						break;
					var part:String = rule.pattern.matched(i);
					if (part == null)
						part = '';
					if (syntax)
						part = TOKENS.exists(part) ? TOKENS.get(part) : '"$part"';
					else if (TYPES.exists(part))
						part = TYPES.get(part);
					result = result.replace('$$$i', part);
				}
				return result;
			}
		return text;
	}
}
#end
