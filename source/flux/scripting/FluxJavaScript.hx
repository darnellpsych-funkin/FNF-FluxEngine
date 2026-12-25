package flux.scripting;

#if JAVASCRIPT_ALLOWED
import flux.vm.FluxVM;

using StringTools;

/**
 * Scripts `.js` (y `.jsg`, los globales): JavaScript de verdad, con QuickJS-ng (https://github.com/quickjs-ng/quickjs, de
 * Fabrice Bellard, Charlie Gordon, Ben Noordhuis y Saúl Ibarra Corretgé, licencia MIT; incluido en
 * source/flux/vendor/quickjs). La idea de tener JavaScript en un engine de FNF es de MultiSlice y su extension-javascript.
 *
 * Tiene todo el lenguaje: clases, funciones flecha, `async`/`await`, `import`/`export`, generadores, `Map`, `Set`, `JSON`,
 * expresiones regulares... Los objetos del juego se usan directo:
 *
 *   class Estrella extends FlxSprite {
 *       constructor(x, y) {
 *           super(x, y);
 *           this.makeGraphic(80, 80, FlxColor.YELLOW);
 *       }
 *       update(elapsed) {
 *           super.update(elapsed);
 *           this.angle += 90 * elapsed;
 *       }
 *   }
 *
 *   async function onSongStart() {
 *       const estrella = add(new Estrella(200, 100));
 *       await wait(2);                      // también waitBeat(4), waitStep(2)
 *       FlxTween.tween(estrella, { x: 600 }, 1, { ease: FlxEase.quadOut });
 *   }
 *
 *   on('beatHit', beat => { if (beat % 4 === 0) boyfriend.playAnim('hey', true); });
 *
 * Además: `setTimeout`, `setInterval`, `console.log`, `require('archivo')` y `health = 2` (los campos del juego se cambian
 * sin `game.`).
 */
class FluxJavaScript extends FluxVMScript
{
	/** Lo que JavaScript ya tiene. */
	static final RESERVED:Array<String> = [
		'Array', 'Math', 'Map', 'Date', 'Reflect', 'String', 'Object', 'print', 'require', 'wait', 'on', 'off', 'console', 'undefined', 'JSON',
		'Promise', 'Set', 'Symbol', 'Number', 'Boolean', 'Function', 'Error'
	];

	static final IS_MODULE:EReg = ~/^[ \t]*(import\s*(["'{*]|[A-Za-z_$][\w$]*\s*(,|from\b))|export\s+(default\b|const\b|let\b|var\b|function\b|async\b|class\b|\{|\*))/m;

	static final FRAME:EReg = ~/\(?([^\s()]+?):(\d+)(?::\d+)?\)?\s*$/;

	public function new(origin:String, code:String, ?parent:Dynamic)
	{
		super(origin, code, parent, FluxVM.JAVASCRIPT, RESERVED);
		language = 'JavaScript';
		scope.extensions = ['.js', '.mjs', '.json'];
	}

	override function modeOf(code:String):Int
		return IS_MODULE.match(code) ? FluxVM.MODULE : FluxVM.SCRIPT;

	override function placeOf(trace:String):String
	{
		if (trace == null)
			return '';
		for (line in trace.split('\n'))
			if (line.indexOf('<fluxvm>') < 0 && FRAME.match(line) && FRAME.matched(1) != 'native')
				return placeAt(FRAME.matched(1), FRAME.matched(2));
		return '';
	}

	static final MESSAGES:Array<{pattern:EReg, text:String}> = [
		{pattern: ~/^cannot read property '(.*)' of (null|undefined)$/, text: 'se usó "$1" de algo que es null'},
		{pattern: ~/^cannot set property '(.*)' of (null|undefined)$/, text: 'se quiso cambiar "$1" de algo que es null'},
		{pattern: ~/^cannot (?:read|set) property of (null|undefined)$/, text: 'se usó algo que es null'},
		{pattern: ~/^(.*) is not a function$/, text: '"$1" no es una función'},
		{pattern: ~/^not a function$/, text: 'eso no es una función (o no existe)'},
		{pattern: ~/^'(.*)' is read-only$/, text: '"$1" es const: no se puede cambiar'},
		{pattern: ~/^(.*) is not initialized$/, text: '"$1" se usó antes de crearla'},
		{pattern: ~/^(.*) is not iterable$/, text: '"$1" no se puede recorrer'},
		{pattern: ~/^(?:value|object) is not iterable$/, text: 'eso no se puede recorrer'},
		{pattern: ~/^class constructors must be invoked with 'new'$/, text: 'a una clase hay que crearla con new'},
		{pattern: ~/^invalid redefinition of (?:lexical|global) identifier$/, text: 'ya hay una variable con ese nombre'},
		{pattern: ~/^expecting '(.*)'$/, text: 'falta $1'},
		{pattern: ~/^unexpected token in expression: '(.*)'$/, text: 'acá no va "$1"'},
		{pattern: ~/^unexpected token(?:: '(.*)')?$/, text: 'acá no va "$1"'},
		{pattern: ~/^unexpected end of (?:input|string)$/, text: 'el código termina antes de tiempo (falta cerrar algo)'},
		{pattern: ~/^unterminated string literal$/, text: 'falta cerrar un texto'},
		{pattern: ~/^missing (.*) name$/, text: 'falta un nombre'},
		{pattern: ~/^stack overflow$|^Maximum call stack size exceeded$/, text: 'una función se llama a sí misma sin fin'},
		{pattern: ~/^out of memory$/, text: 'el script se quedó sin memoria'},
		{pattern: ~/^await is only valid in async functions.*$/, text: 'await solo se puede usar en una función async'}
	];

	static final UNDEFINED:EReg = ~/^(.*) is not defined$/;
	static final KIND:EReg = ~/^(?:Reference|Type|Syntax|Range|Internal|URI|Eval)?Error: /;

	override function translate(message:String):String
	{
		var text:String = KIND.replace(message, '');
		if (UNDEFINED.match(text))
			return unknownName(UNDEFINED.matched(1).replace("'", ''));
		for (rule in MESSAGES)
			if (rule.pattern.match(text))
			{
				var result:String = rule.text;
				if (result.indexOf("$1") >= 0)
				{
					var part:String = rule.pattern.matched(1);
					result = result.replace("$1", part != null ? part : '');
				}
				return result;
			}
		return text;
	}
}
#end
