package flux.scripting.custom;

#if FLUX_SCRIPTS_ALLOWED
using StringTools;

/**
 * Lo que crea el menú de Custom Scripts: una carpeta en `custom_scripts/` con el `lenguaje.json` del tipo nuevo, un script de
 * ejemplo que ya funciona y un LEEME.txt con todo lo que se puede usar.
 */
class FluxCustomTemplates
{
	/** Crea un add-on (`languages`: de 1 a 3, el primero es el principal) o un lenguaje desde cero (`null`). Devuelve la ruta del ejemplo. */
	public static function create(name:String, extension:String, ?languages:Array<String>):String
	{
		var folder:String = folderPath(name);
		FileSystem.createDirectory(folder);
		var isAddon:Bool = languages != null && languages.length > 0;
		save(folder + FluxCustomLanguage.FILE, isAddon ? addonDefinition(name, extension, languages) : newDefinition(name, extension));
		save(folder + 'LEEME.txt', isAddon ? addonHelp(name, extension, languages) : newHelp(name, extension));
		var example:String = '${folder}ejemplo$extension';
		save(example, isAddon ? addonExample(name, languages) : newExample(name));
		FluxCustomLanguages.reload();
		return example;
	}

	/** Otro script de un tipo que ya existe. */
	public static function createScript(language:FluxCustomLanguage, name:String):String
	{
		var path:String = scriptPath(language, name);
		save(path, language.isAddon ? addonExample(language.name, language.languages) : newExample(language.name));
		return path;
	}

	/** Dónde quedaría un tipo con ese nombre. */
	public static function folderPath(name:String):String
		return FluxCustomLanguages.FOLDER + freeName(FluxCustomLanguages.FOLDER, FluxCustomCommands.identifier(name), '') + '/';

	/** Dónde quedaría un script de ese tipo. */
	public static function scriptPath(language:FluxCustomLanguage, name:String):String
		return language.folder + freeName(language.folder, FluxCustomCommands.identifier(name), language.extension) + language.extension;

	/** El nombre, o "nombre2", "nombre3"... si ya está. */
	static function freeName(folder:String, name:String, extension:String):String
	{
		if (name.length == 0)
			name = 'script';
		var free:String = name;
		var i:Int = 2;
		while (FileSystem.exists(folder + free + extension))
			free = name + i++;
		return free;
	}

	static function save(path:String, text:String):Void
	{
		#if windows
		text = text.replace('\n', '\r\n'); // el Bloc de notas de los Windows viejos no entiende los otros
		#end
		File.saveContent(path, text);
	}

	static inline function quote(text:String):String
		return haxe.Json.stringify(text);

	// ----- lenguaje.json -----

	static function addonDefinition(name:String, extension:String, languages:Array<String>):String
	{
		return '{
	"nombre": ${quote(name)},
	"autor": "",
	"extension": ${quote(extension.substr(1))},
	"tipo": "add-on",

	// De 1 a ${FluxCustomLanguage.MAX_LANGUAGES} lenguajes. El primero es el principal.
	"lenguajes": [${[for (id in languages) quote(id)].join(', ')}],

	// Tus palabras: cómo la escribes tú y cómo se escribe en el lenguaje.
	// Para que valga en uno solo: "lua": {"fin": "end"}
	"palabras": {
	},

	// Tus comandos: el nombre y el código (en HScript). $$1, $$2... son los datos que le pasas.
	// "valores" es lo que vale cada dato si no lo pones.
	"comandos": {
		"decir": "debugPrint($$1)",
		"curar": {"codigo": "game.health += $$1", "valores": [0.25]}
	}
}
';
	}

	static function newDefinition(name:String, extension:String):String
	{
		return '{
	"nombre": ${quote(name)},
	"autor": "",
	"extension": ${quote(extension.substr(1))},
	"tipo": "nuevo",

	// Tus palabras: a la izquierda la tuya y a la derecha la de siempre (están en LEEME.txt).
	// Por ejemplo "listo": "fin" deja terminar los bloques con "listo".
	"palabras": {
	},

	// Tus comandos: el nombre y el código (en HScript). $$1, $$2... son los datos que le pasas.
	// "valores" es lo que vale cada dato si no lo pones.
	"comandos": {
		"curar": {"codigo": "game.health += $$1", "valores": [0.25]}
	},

	// Tus eventos ("cuando mitad"): la función del juego y, si hace falta, cuándo.
	"eventos": {
		"mitad": {"funcion": "onBeatHit", "si": "curBeat == 64"}
	},

	// Tus atajos: el nombre y lo que es en el juego.
	"variables": {
		"enemigo": "game.dad"
	},

	// Cómo termina un bloque: con la palabra "fin" o con "espacios" (como en Python).
	"bloques": "fin"
}
';
	}

	// ----- Ejemplos -----

	static function commentOf(id:String):String
	{
		return switch (FluxCustomLanguages.base(id).comments)
		{
			case 'lua': '--';
			case 'python': '#';
			default: '//';
		}
	}

	static function addonExample(name:String, languages:Array<String>):String
	{
		var main:String = languages[0];
		var mark:String = commentOf(main);
		var names:Array<String> = [for (id in languages) FluxCustomLanguages.base(id).name];
		var out:String = '$mark $name: un add-on de ${list(names)}.
$mark Corre en todas las canciones. Se prende y se apaga en Opciones > Custom Scripts.
$mark Las palabras y los comandos nuevos (como "decir") se agregan en lenguaje.json.

';
		if (languages.length == 1)
			return out + sample(main, 'start', names[0], null) + '\n' + sample(main, 'greet', names[0], null) + '\n' + sample(main, 'beat', names[0], null);

		out += sample(main, 'start', names[0], 'está más abajo, en ${names[1]}');
		out += '\n@${languages[1]}\n${commentOf(languages[1])} Desde acá es ${names[1]}\n' + sample(languages[1], 'greet', names[1], null);
		if (languages.length == 2)
			return out + '\n' + sample(languages[1], 'beat', names[1], null);
		return out + '\n@${languages[2]}\n${commentOf(languages[2])} Desde acá es ${names[2]}\n' + sample(languages[2], 'beat', names[2], null);
	}

	static function list(names:Array<String>):String
	{
		if (names.length < 2)
			return names.join('');
		return names.slice(0, names.length - 1).join(', ') + ' y ' + names[names.length - 1];
	}

	/** Un pedazo de código de un lenguaje. `start`: al empezar; `greet`: una función con un dato; `beat`: en cada golpe. */
	static function sample(id:String, kind:String, name:String, note:String):String
	{
		var greetNote:String = note != null ? ' ${commentOf(id)} $note' : '';
		var hello:String = '¡Hola desde $name!';
		switch (id)
		{
			case 'lua' | 'luaj' | 'luajx' | 'luauc' | 'luau':
				var zoom:String = id == 'luau' ? 'game.camGame.zoom += 0.03' : "setProperty('camGame.zoom', getProperty('camGame.zoom') + 0.03)";
				var beat:String = id == 'luau' ? 'game.curBeat' : 'curBeat';
				return switch (kind)
				{
					case 'start': 'function onCreatePost()\n\tdecir(\'$hello\')\n\tsaludar(\'BF\')$greetNote\nend\n';
					case 'greet': 'function saludar(nombre)\n\tdecir(\'Hola \' .. nombre .. \', soy $name\')\nend\n';
					default: 'function onBeatHit()\n\tif $beat % 4 == 0 then\n\t\t$zoom\n\tend\nend\n';
				}
			case 'python':
				return switch (kind)
				{
					case 'start': 'def onCreatePost():\n    decir("$hello")\n    saludar("BF")$greetNote\n';
					case 'greet': 'def saludar(nombre):\n    decir("Hola " + nombre + ", soy $name")\n';
					default: 'def onBeatHit():\n    if curBeat % 4 == 0:\n        game.camGame.zoom += 0.03\n';
				}
			case 'gdscript':
				return switch (kind)
				{
					case 'start': 'func onCreatePost():\n\tdecir("$hello")\n\tsaludar("BF")$greetNote\n';
					case 'greet': 'func saludar(nombre):\n\tdecir("Hola " + nombre + ", soy $name")\n';
					default: 'func onBeatHit():\n\tif game.curBeat % 4 == 0:\n\t\tgame.camGame.zoom += 0.03\n';
				}
			case 'nxscript' | 'mscript':
				var end:String = id == 'mscript' ? ';' : '';
				var condition:String = id == 'mscript' ? 'game.curBeat % 4 == 0' : '(game.curBeat % 4 == 0)';
				return switch (kind)
				{
					case 'start': 'func onCreatePost() {\n\tdecir("$hello")$end\n\tsaludar("BF")$end$greetNote\n}\n';
					case 'greet': 'func saludar(nombre) {\n\tdecir("Hola " + nombre + ", soy $name")$end\n}\n';
					default: 'func onBeatHit() {\n\tif $condition {\n\t\tgame.camGame.zoom += 0.03$end\n\t}\n}\n';
				}
			case 'tscript':
				return switch (kind)
				{
					case 'start': 'function onCreatePost()\n{\n\tdecir("$hello");\n\tsaludar("BF");$greetNote\n}\n';
					case 'greet': 'function saludar(nombre)\n{\n\tdecir("Hola " + nombre + ", soy $name");\n}\n';
					default: 'function onBeatHit()\n{\n\tif game.curBeat % 4 == 0 then game.camGame.zoom += 0.03;\n}\n';
				}
			case 'tss':
				return switch (kind)
				{
					case 'start': 'void onCreatePost()\n{\n\tdecir("$hello");\n\tsaludar("BF");$greetNote\n}\n';
					case 'greet': 'void saludar(string nombre)\n{\n\tdecir("Hola " + nombre + ", soy $name");\n}\n';
					default: 'void onBeatHit()\n{\n\tif (game.curBeat % 4 == 0)\n\t\tgame.camGame.zoom += 0.03;\n}\n';
				}
			case 'fscript':
				return switch (kind)
				{
					case 'start': 'let onCreatePost () =\n    decir "$hello"\n    saludar "BF"$greetNote\n';
					case 'greet': 'let saludar nombre =\n    decir ("Hola " + nombre + ", soy $name")\n';
					default: 'let onBeatHit beat =\n    if beat % 4 = 0 then\n        game.camGame.zoom <- game.camGame.zoom + 0.03\n    else\n        ()\n';
				}
			case 'escript':
				return switch (kind)
				{
					case 'start': 'GLOBALS.onCreatePost := fn(){\n\tdecir("$hello");\n\tsaludar("BF");$greetNote\n};\n';
					case 'greet': 'GLOBALS.saludar := fn(nombre){\n\tdecir("Hola " + nombre + ", soy $name");\n};\n';
					default: 'GLOBALS.onBeatHit := fn(beat){\n\tif(beat % 4 == 0)\n\t\tgame.camGame.zoom += 0.03;\n};\n';
				}
			default: // los que se escriben como HScript, y JavaScript
				return switch (kind)
				{
					case 'start': 'function onCreatePost() {\n\tdecir(\'$hello\');\n\tsaludar(\'BF\');$greetNote\n}\n';
					case 'greet': 'function saludar(nombre) {\n\tdecir(\'Hola \' + nombre + \', soy $name\');\n}\n';
					default: 'function onBeatHit() {\n\tif (game.curBeat % 4 == 0)\n\t\tgame.camGame.zoom = game.camGame.zoom + 0.03;\n}\n';
				}
		}
	}

	static function newExample(name:String):String
	{
		return '// $name: un script desde cero.
// Corre en todas las canciones. Se prende y se apaga en Opciones > Custom Scripts.
// Todo lo que puedes escribir está en LEEME.txt, y tus palabras y comandos en lenguaje.json.

cuando empieza
	decir "¡Hola! Soy un script de $name"
	esperar 2 segundos
	decir "Esta canción es {cancion}"
fin

cada 4 golpes
	rebote 0.03
fin

cuando nota
	si vida es menor que 1
		curar 0.02
	fin
fin

// aprieta B en la canción para prender o apagar el botplay
cuando tecla "B"
	si botplay
		botplay no
		decir "Botplay apagado" "rojo"
	sino
		botplay si
		decir "Botplay prendido" "verde"
	fin
fin
';
	}

	// ----- LEEME.txt -----

	static function addonHelp(name:String, extension:String, languages:Array<String>):String
	{
		var names:Array<String> = [for (id in languages) FluxCustomLanguages.base(id).name];
		var other:String = languages.length > 1 ? languages[1] : 'lua';
		return '$name ($extension): un add-on de ${list(names)}
============================================================

Los scripts $extension de esta carpeta corren en todas las canciones. Para usarlos en un mod, copia esta
carpeta a mods/TuMod/custom_scripts/ y pon los scripts en mods/TuMod/scripts/ o mods/TuMod/data/<canción>/.

VARIOS LENGUAJES EN UN ARCHIVO
  El archivo empieza en ${names[0]}. Una línea con @ y el nombre de otro lenguaje cambia a ese:

      @$other

  y con @fin vuelve al primero. Se pueden usar hasta ${FluxCustomLanguage.MAX_LANGUAGES} lenguajes ("lenguajes" en lenguaje.json).
  Las funciones de una parte se pueden usar en las otras. Las del juego (onCreatePost, onBeatHit...) pueden
  estar en todas las partes: corren las de cada una.

PALABRAS (lenguaje.json)
  "palabras": {"funcion": "function"}         ahora se puede escribir "funcion"
  "palabras": {"lua": {"fin": "end"}}         solo en la parte de Lua

COMANDOS (lenguaje.json)
  "comandos": {"decir": "debugPrint($$1)"}     decir("hola") escribe en la pantalla
  El código es HScript. $$1, $$2... son los datos.
  Los comandos largos van en un archivo de esta carpeta que se llame comandos y la extensión de un lenguaje
  (por ejemplo comandos.hxs): sus funciones se pueden usar en todos los scripts $extension.

EN LOS MENÚS
  Un script con una "g" al final de la extensión (${FluxScriptHandler.globalExtensionOf(extension)}) corre siempre, también en los menús.
  Si lo cambias, elige "Volver a leer" en Opciones > Custom Scripts.
';
	}

	/** Lo que se escribe y qué hace. */
	static final COMMAND_HELP:Array<Array<String>> = [
		['decir "hola"', 'escribe un texto arriba. Con color: decir "hola" "rojo"'],
		['texto "hola" 20 120 32', 'pone un texto en la pantalla (x, y, tamaño, color)'],
		['imagen "nombre" 100 200', 'pone una imagen de images/ (x, y)'],
		['cuadro 300 40 20 300 "azul"', 'pone un cuadro (ancho, alto, x, y, color)'],
		['mover bf 700 300 0.5', 'lo mueve a ese lugar. El último número son los segundos (sin él, de inmediato)'],
		['girar bf 90 1', 'lo gira. También: escala, transparencia, color'],
		['mostrar gf / ocultar gf', 'lo muestra o lo esconde. borrar: lo saca'],
		['animar bf "hey"', 'hace una animación'],
		['personaje bf "pico"', 'cambia un personaje (bf, dad o gf)'],
		['zoom 1.2 0.5', 'acerca la cámara. rebote 0.03: un golpecito'],
		['sacudir 0.01 0.3', 'mueve la cámara (fuerza, segundos)'],
		['destello "blanco" 0.5', 'un destello'],
		['sonido "confirmMenu"', 'un sonido de sounds/'],
		['lanzar "Hey!" "bf" "0.6"', 'un evento del juego con sus dos valores'],
		['esperar 2 segundos', 'espera y sigue (el juego no se detiene)'],
		['azar(1, 10)', 'un número al azar. redondear(x, 2): con 2 decimales'],
		['guardar "record" 5', 'lo guarda para la próxima vez. leer("record", 0): lo lee'],
		['terminar', 'termina la canción']
	];

	static final EVENT_HELP:Array<Array<String>> = [
		['cuando empieza', 'la canción ya cargó'],
		['cuando golpe 32', 'en ese golpe (beat). Sin número: en todos'],
		['cuando paso 64', 'en ese paso (step). También: seccion'],
		['cuando segundo 10', 'al llegar a ese segundo'],
		['cada 4 golpes', 'también: pasos, secciones y segundos'],
		['cuando nota', 'le pegas a una nota (nota.noteData, nota.noteType...)'],
		['cuando nota larga', 'cada pedazo de una nota larga'],
		['cuando nota rival', 'el rival canta una nota'],
		['cuando fallar', 'fallas una nota'],
		['cuando tecla "SPACE"', 'aprietas una tecla'],
		['cuando evento "Hey!"', 'pasa un evento de la canción (nombre, valor1, valor2)'],
		['cuando siempre', 'en cada cuadro del juego (tiempo: los segundos que pasaron)'],
		['cuando cancion empieza', 'empieza la música. También: cancion termina, pausa, reanudar, morir'],
		['cuando onSpawnNote (n)', 'cualquier función de Psych, con el nombre que quieras para sus datos']
	];

	static function table(rows:Array<Array<String>>):String
		return [for (row in rows) '  ' + row[0].rpad(' ', 32) + row[1]].join('\n');

	static function newHelp(name:String, extension:String):String
	{
		return '$name ($extension): un script desde cero
============================================================

Los scripts $extension de esta carpeta corren en todas las canciones. Para usarlos en un mod, copia esta
carpeta a mods/TuMod/custom_scripts/ y pon los scripts en mods/TuMod/scripts/ o mods/TuMod/data/<canción>/.

Da lo mismo escribir con tildes o sin ellas, y con mayúsculas o minúsculas. Un comentario empieza con // o con #.

EVENTOS: cuándo pasa algo
${table(EVENT_HELP)}

COMANDOS: qué pasa
${table(COMMAND_HELP)}
  También se pueden usar las funciones de Psych, sin paréntesis: makeLuaSprite "caja" "imagen" 100 200

ATAJOS: lo que ya tiene nombre
  vida, puntos, fallos, combo, velocidad, botplay, practica
  bf, rival (o dad), gf, camara, hud, juego
  golpe, paso, seccion, segundos, cancion, ancho, alto
  Se cambian con = o sin él:   vida = 2     vida 2     botplay si     bf.x += 100

PREGUNTAS
  si vida es mayor que 1              también: es, no es, menor que, ==, !=, <, >
      decir "bien"
  sino si combo > 50 y no botplay     y, o, no
      decir "¡qué racha!"
  sino
      decir "mal"
  fin
  En una línea:   si combo == 100 entonces decir "¡cien!"

VARIABLES
  var veces = 0
  veces += 1
  decir "Van {veces}"                 lo que está entre llaves se cambia por su valor

REPETIR
  repetir 3 veces ... fin
  para i de 1 a 10 ... fin
  para x en [1, 2, 3] ... fin
  mientras vida < 2 ... fin           salir: termina la vuelta. seguir: pasa a la que viene

FUNCIONES
  funcion saludar(nombre)
      decir "Hola " + nombre
  fin
  saludar "BF"                        con "devolver" una función da un valor

LO TUYO (lenguaje.json)
  "palabras": {"listo": "fin"}        ahora un bloque también termina con "listo"
  "comandos": {"curar": "game.health += $$1"}
  "eventos": {"mitad": {"funcion": "onBeatHit", "si": "curBeat == 64"}}
  "variables": {"enemigo": "game.dad"}
  Los comandos largos van en un archivo comandos.flux en esta carpeta (en FluxScript, el HScript de Flux): sus
  funciones se pueden usar en todos los scripts $extension. Una línea que empieza con | es HScript tal cual.

EN LOS MENÚS
  Un script con una "g" al final de la extensión (${FluxScriptHandler.globalExtensionOf(extension)}) corre siempre, también en los menús.
  Si lo cambias, elige "Volver a leer" en Opciones > Custom Scripts.
';
	}
}
#end
