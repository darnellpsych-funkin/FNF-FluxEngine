package flux.scripting.custom;

#if FLUX_SCRIPTS_ALLOWED
import flux.scripting.custom.FluxCustomLanguage.FluxCustomCommand;
import flux.scripting.custom.FluxCustomLanguage.FluxCustomEvent;

using StringTools;

/** Lo que trae un script desde cero sin que el jugador escriba nada: sus palabras, sus eventos, sus atajos y sus comandos. */
class FluxCustomCommands
{
	/** Palabra (en español o en inglés) -> qué es para FluxCustomCompiler. */
	public static final WORDS:Map<String, String> = [
		'cuando' => 'cuando', 'al' => 'cuando', 'when' => 'cuando', 'on' => 'cuando',
		'cada' => 'cada', 'every' => 'cada',
		'funcion' => 'funcion', 'function' => 'funcion', 'func' => 'funcion', 'def' => 'funcion',
		'fin' => 'fin', 'end' => 'fin',
		'si' => 'si', 'if' => 'si',
		'entonces' => 'entonces', 'then' => 'entonces', 'hacer' => 'entonces', 'do' => 'entonces',
		'sino' => 'sino', 'else' => 'sino', 'si no' => 'sino',
		'mientras' => 'mientras', 'while' => 'mientras',
		'repetir' => 'repetir', 'repeat' => 'repetir', 'veces' => 'veces', 'times' => 'veces',
		'para' => 'para', 'for' => 'para', 'de' => 'de', 'from' => 'de', 'desde' => 'de', 'a' => 'a', 'to' => 'a', 'hasta' => 'a', 'en' => 'en', 'in' => 'en',
		'var' => 'var', 'variable' => 'var', 'local' => 'var',
		'devolver' => 'devolver', 'return' => 'devolver',
		'salir' => 'salir', 'break' => 'salir', 'seguir' => 'seguir', 'continue' => 'seguir',
		'esperar' => 'esperar', 'wait' => 'esperar',
		'verdadero' => 'verdadero', 'true' => 'verdadero', 'falso' => 'falso', 'false' => 'falso', 'nada' => 'nada', 'null' => 'nada', 'nil' => 'nada',
		'y' => 'y', 'and' => 'y', 'o' => 'o', 'or' => 'o', 'no' => 'no', 'not' => 'no',
		'es' => 'es', 'is' => 'es', 'mayor que' => 'mayor', 'menor que' => 'menor',
		'nuevo' => 'nuevo', 'new' => 'nuevo'
	];

	/** "cuando <nombre>": la función del juego. `$1` es el dato que puede ir después ("cuando golpe 32"). */
	public static final EVENTS:Array<FluxCustomEvent> = [
		{name: 'crear', func: 'onCreate'}, {name: 'create', func: 'onCreate'},
		{name: 'empieza', func: 'onCreatePost'}, {name: 'empezar', func: 'onCreatePost'}, {name: 'start', func: 'onCreatePost'},
		{name: 'siempre', func: 'onUpdate', args: ['tiempo']}, {name: 'update', func: 'onUpdate', args: ['tiempo']},
		{name: 'golpe', func: 'onBeatHit', condition: 'curBeat == $1'}, {name: 'beat', func: 'onBeatHit', condition: 'curBeat == $1'},
		{name: 'paso', func: 'onStepHit', condition: 'curStep == $1'}, {name: 'step', func: 'onStepHit', condition: 'curStep == $1'},
		{name: 'seccion', func: 'onSectionHit', condition: 'curSection == $1'}, {name: 'section', func: 'onSectionHit', condition: 'curSection == $1'},
		{name: 'segundo', func: 'onUpdate', args: ['tiempo'], condition: '__c.llega($1, $$id)'},
		{name: 'second', func: 'onUpdate', args: ['tiempo'], condition: '__c.llega($1, $$id)'},
		{name: 'cuenta', func: 'onCountdownTick', args: ['parte', 'numero']}, {name: 'countdown', func: 'onCountdownTick', args: ['parte', 'numero']},
		{name: 'cancion empieza', func: 'onSongStart'}, {name: 'song start', func: 'onSongStart'},
		{name: 'cancion termina', func: 'onEndSong'}, {name: 'song end', func: 'onEndSong'},
		// las notas largas llegan en pedazos: "nota" es solo el principio
		{name: 'nota', func: 'goodNoteHit', args: ['nota'], condition: '!nota.isSustainNote'},
		{name: 'note', func: 'goodNoteHit', args: ['nota'], condition: '!nota.isSustainNote'},
		{name: 'nota larga', func: 'goodNoteHit', args: ['nota'], condition: 'nota.isSustainNote'},
		{name: 'long note', func: 'goodNoteHit', args: ['nota'], condition: 'nota.isSustainNote'},
		{name: 'nota rival', func: 'opponentNoteHit', args: ['nota'], condition: '!nota.isSustainNote'},
		{name: 'opponent note', func: 'opponentNoteHit', args: ['nota'], condition: '!nota.isSustainNote'},
		{name: 'fallar', func: 'noteMiss', args: ['nota']}, {name: 'fallo', func: 'noteMiss', args: ['nota']}, {name: 'miss', func: 'noteMiss', args: ['nota']},
		{name: 'tecla', func: 'onUpdate', args: ['tiempo'], condition: '__c.tecla($1)'}, {name: 'key', func: 'onUpdate', args: ['tiempo'], condition: '__c.tecla($1)'},
		{name: 'pausa', func: 'onPause'}, {name: 'pause', func: 'onPause'},
		{name: 'reanudar', func: 'onResume'}, {name: 'resume', func: 'onResume'},
		{name: 'morir', func: 'onGameOver'}, {name: 'game over', func: 'onGameOver'},
		{name: 'evento', func: 'onEvent', args: ['nombre', 'valor1', 'valor2'], condition: 'nombre == $1'},
		{name: 'event', func: 'onEvent', args: ['nombre', 'valor1', 'valor2'], condition: 'nombre == $1'},
		{name: 'cerrar', func: 'onDestroy'}, {name: 'destroy', func: 'onDestroy'}
	];

	/** "cada 4 golpes": la función y la condición. */
	public static final EVERY:Map<String, FluxCustomEvent> = {
		var beat:FluxCustomEvent = {name: 'golpes', func: 'onBeatHit', condition: 'curBeat % ($1) == 0'};
		var step:FluxCustomEvent = {name: 'pasos', func: 'onStepHit', condition: 'curStep % ($1) == 0'};
		var section:FluxCustomEvent = {name: 'secciones', func: 'onSectionHit', condition: 'curSection % ($1) == 0'};
		var second:FluxCustomEvent = {name: 'segundos', func: 'onUpdate', args: ['tiempo'], condition: '__c.pasaron($1, $$id, tiempo)'};
		[
			'golpe' => beat, 'golpes' => beat, 'beat' => beat, 'beats' => beat, 'paso' => step, 'pasos' => step, 'step' => step, 'steps' => step,
			'seccion' => section, 'secciones' => section, 'section' => section, 'sections' => section,
			'segundo' => second, 'segundos' => second, 'second' => second, 'seconds' => second
		];
	};

	/** Atajos: lo que se escribe -> el código. `vida 2` y `vida = 2` son lo mismo. */
	public static final VARIABLES:Map<String, String> = [
		'juego' => 'game', 'vida' => 'game.health', 'puntos' => 'game.songScore', 'fallos' => 'game.songMisses', 'combo' => 'game.combo',
		'bf' => 'game.boyfriend', 'novio' => 'game.boyfriend', 'rival' => 'game.dad', 'dad' => 'game.dad', 'gf' => 'game.gf', 'novia' => 'game.gf',
		'camara' => 'game.camGame', 'hud' => 'game.camHUD', 'velocidad' => 'game.songSpeed', 'botplay' => 'game.cpuControlled', 'practica' => 'game.practiceMode',
		'golpe' => 'curBeat', 'beat' => 'curBeat', 'paso' => 'curStep', 'step' => 'curStep', 'seccion' => 'curSection',
		'segundos' => '(Conductor.songPosition / 1000)', 'cancion' => 'PlayState.SONG.song', 'ancho' => 'FlxG.width', 'alto' => 'FlxG.height',
		'mis flechas' => 'game.playerStrums', 'flechas rival' => 'game.opponentStrums', 'parar' => 'Function_Stop'
	];

	// ----- Los comandos del jugador -----

	static final KEYWORDS:EReg = ~/^\s*(if|for|while|var|return|switch|try|do)\b/;

	/** Las funciones de HScript para los "comandos" de un lenguaje.json: `"decir": "debugPrint($1)"`. */
	public static function toHScript(commands:Array<FluxCustomCommand>, prefix:String):String
	{
		var out:StringBuf = new StringBuf();
		for (command in commands)
		{
			var name:String = prefix + identifier(command.name);
			if (name == prefix)
				continue;
			var code:String = command.code.trim();
			var body:StringBuf = new StringBuf();
			for (i in 0...command.values.length)
				if (command.values[i] != null)
					body.add('if (d${i + 1} == null) d${i + 1} = ${haxe.Json.stringify(command.values[i])}; ');
			for (i in 0...9)
				code = code.replace('$' + (i + 1), 'd${i + 1}');
			while (code.endsWith(';'))
				code = code.substr(0, code.length - 1).rtrim();
			if (KEYWORDS.match(code) || code.indexOf(';') >= 0 || code.startsWith('{'))
				body.add(code.endsWith('}') ? code : '$code;');
			else
				body.add('return ($code);');
			out.add('function $name(?d1, ?d2, ?d3, ?d4, ?d5, ?d6, ?d7, ?d8, ?d9) { ${body.toString()} }\n');
		}
		return out.toString();
	}

	/** Un nombre que se puede usar en un script: "zoom rápido" -> "zoom_rapido". */
	public static function identifier(name:String):String
	{
		name = ~/[^A-Za-z0-9_]+/g.replace(FluxCustomWords.plain(name.trim()), '_');
		return name.length > 0 && FluxCustomWords.isDigit(name.charCodeAt(0)) ? '_$name' : name;
	}

	// ----- Los comandos que ya vienen -----

	/** Nombre del comando -> cómo se llama en FluxCustomToolbox. */
	public static final COMMANDS:Map<String, String> = [
		'decir' => 'decir', 'escribir' => 'decir', 'say' => 'decir', 'print' => 'decir',
		'mover' => 'mover', 'move' => 'mover', 'girar' => 'girar', 'rotate' => 'girar', 'escala' => 'escala', 'scale' => 'escala',
		'transparencia' => 'transparencia', 'alpha' => 'transparencia', 'mostrar' => 'mostrar', 'show' => 'mostrar', 'ocultar' => 'ocultar', 'hide' => 'ocultar',
		'color' => 'color', 'borrar' => 'borrar', 'delete' => 'borrar', 'animar' => 'animar', 'animate' => 'animar',
		'imagen' => 'imagen', 'image' => 'imagen', 'texto' => 'texto', 'text' => 'texto', 'cuadro' => 'cuadro', 'box' => 'cuadro',
		'sonido' => 'sonido', 'sound' => 'sonido', 'personaje' => 'personaje', 'character' => 'personaje', 'lanzar' => 'lanzar', 'trigger' => 'lanzar',
		'zoom' => 'zoom', 'rebote' => 'rebote', 'bump' => 'rebote', 'sacudir' => 'sacudir', 'shake' => 'sacudir', 'destello' => 'destello', 'flash' => 'destello',
		'azar' => 'azar', 'random' => 'azar', 'redondear' => 'redondear', 'round' => 'redondear', 'terminar' => 'terminar', 'finish' => 'terminar',
		'guardar' => 'guardar', 'save' => 'guardar', 'leer' => 'leer', 'load' => 'leer'
	];
}
#end
