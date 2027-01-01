package flux.scripting.custom;

#if FLUX_SCRIPTS_ALLOWED
using StringTools;

/** Un comando de `lenguaje.json`: su nombre y el código (`$1`, `$2`... son lo que se le pasa). */
typedef FluxCustomCommand =
{
	var name:String;
	var code:String;
	/** Lo que vale cada dato si no se da. */
	var values:Array<Dynamic>;
}

/** Un evento: "golpe" -> onBeatHit, y si hace falta una condición ("cuando golpe 32"). */
typedef FluxCustomEvent =
{
	var name:String;
	var func:String;
	var ?condition:String;
	var ?args:Array<String>;
}

/**
 * Un tipo de script hecho por un jugador: una carpeta de `custom_scripts/` con un `lenguaje.json`.
 *
 *  - **Add-on**: usa de 1 a 3 lenguajes que Flux ya tiene (FluxCustomAddon), con palabras y comandos propios.
 *  - **Nuevo**: un lenguaje desde cero, con sus palabras, sus eventos y sus comandos (FluxCustomCompiler).
 *
 * El jugador escribe el JSON a mano: se aceptan comentarios, comas de más y las claves en español o en inglés.
 */
class FluxCustomLanguage
{
	public static inline var FILE:String = 'lenguaje.json';

	/** Cuántos lenguajes puede juntar un add-on. */
	public static inline var MAX_LANGUAGES:Int = 3;

	/** La carpeta, con la "/" del final. */
	public var folder(default, null):String;

	public var name(default, null):String = '';
	public var author(default, null):String = '';

	/** Con el punto: ".bf". */
	public var extension(default, null):String = '';

	public var isAddon(default, null):Bool = false;

	/** Los lenguajes de un add-on (los `id` de FluxCustomLanguages.base). El primero es el principal. */
	public var languages(default, null):Array<String> = [];

	/** Palabra del jugador -> palabra del lenguaje (o de la base, si es nuevo). */
	public var words(default, null):Map<String, String> = new Map<String, String>();

	/** Palabras de un solo lenguaje del add-on. */
	public var wordsFor(default, null):Map<String, Map<String, String>> = new Map<String, Map<String, String>>();

	public var commands(default, null):Array<FluxCustomCommand> = [];
	public var events(default, null):Array<FluxCustomEvent> = [];

	/** Nombre -> código: "vida" -> "game.health". */
	public var variables(default, null):Map<String, String> = new Map<String, String>();

	/** Cómo empieza un comentario, si no es `//` ni `#`. */
	public var comments(default, null):Array<String> = null;

	/** Los bloques de un lenguaje nuevo terminan con espacios (como en Python) en vez de con `fin`. */
	public var indented(default, null):Bool = false;

	/** Qué tiene mal, o null si se puede usar. */
	public var problem(default, null):String = null;

	function new(folder:String)
		this.folder = folder;

	/** Lee la carpeta, o null si no tiene un `lenguaje.json`. */
	public static function read(folder:String):FluxCustomLanguage
	{
		var file:String = null;
		for (name in [FILE, 'language.json'])
			if (file == null && FileSystem.exists(folder + name))
				file = folder + name;
		if (file == null)
			return null;

		var language:FluxCustomLanguage = new FluxCustomLanguage(folder);
		var parts:Array<String> = folder.split('/').filter(part -> part.length > 0);
		language.name = parts[parts.length - 1];
		try
		{
			language.load(tjson.TJSON.parse(FluxScriptHandler.readCode(file)));
		}
		catch (e:Dynamic)
		{
			var line:EReg = ~/line (\d+)/;
			language.problem = file.substr(folder.length) + ' está mal escrito'
				+ (line.match('$e') ? ' en la línea ${line.matched(1)}: revisa las comillas y las comas' : ': $e');
		}
		return language;
	}

	/** Uno que no está en el disco (para probar). */
	public static function fromData(folder:String, data:Dynamic):FluxCustomLanguage
	{
		var language:FluxCustomLanguage = new FluxCustomLanguage(folder);
		language.load(data);
		return language;
	}

	static function pick(data:Dynamic, names:Array<String>):Dynamic
	{
		for (name in names)
			if (Reflect.hasField(data, name))
				return Reflect.field(data, name);
		return null;
	}

	static function textOf(value:Dynamic, fallback:String):String
		return value != null ? Std.string(value).trim() : fallback;

	function load(data:Dynamic):Void
	{
		if (data == null)
		{
			problem = 'el $FILE está vacío';
			return;
		}
		name = textOf(pick(data, ['nombre', 'name']), name);
		author = textOf(pick(data, ['autor', 'author']), '');

		extension = textOf(pick(data, ['extension', 'extensión', 'ext']), '').toLowerCase();
		if (extension.length > 0 && !extension.startsWith('.'))
			extension = '.' + extension;

		var languageList:Dynamic = pick(data, ['lenguajes', 'languages', 'base']);
		var kind:String = FluxCustomWords.normalize(textOf(pick(data, ['tipo', 'type']), languageList != null ? 'addon' : 'nuevo'));
		isAddon = kind.startsWith('add') || kind.startsWith('complement') || kind.startsWith('extens');

		if (isAddon)
		{
			var list:Array<Dynamic> = Std.isOfType(languageList, Array) ? languageList : (languageList != null ? [languageList] : []);
			for (item in list)
			{
				var base = FluxCustomLanguages.base(Std.string(item));
				if (base == null)
				{
					problem = 'no conozco el lenguaje "$item". Puede ser: ' + [for (known in FluxCustomLanguages.bases()) known.id].join(', ');
					return;
				}
				if (!languages.contains(base.id))
					languages.push(base.id);
			}
			if (languages.length == 0)
				problem = 'un add-on necesita de 1 a $MAX_LANGUAGES lenguajes en "lenguajes"';
			else if (languages.length > MAX_LANGUAGES)
				problem = 'un add-on puede usar $MAX_LANGUAGES lenguajes como máximo, y este tiene ${languages.length}';
		}

		readWords(pick(data, ['palabras', 'words']));
		readCommands(pick(data, ['comandos', 'commands']));
		readEvents(pick(data, ['eventos', 'events']));
		var list:Dynamic = pick(data, ['variables', 'atajos', 'vars']);
		if (list != null)
			for (field in Reflect.fields(list))
				variables.set(FluxCustomWords.normalize(field), Std.string(Reflect.field(list, field)));

		var comment:Dynamic = pick(data, ['comentario', 'comentarios', 'comment', 'comments']);
		if (comment != null)
			comments = Std.isOfType(comment, Array) ? [for (item in (comment : Array<Dynamic>)) Std.string(item)] : [Std.string(comment)];
		indented = FluxCustomWords.normalize(textOf(pick(data, ['bloques', 'blocks']), 'fin')).startsWith('espacio')
			|| textOf(pick(data, ['bloques', 'blocks']), '') == 'indent';

		if (problem == null)
			problem = FluxCustomLanguages.checkExtension(extension);
	}

	function readWords(list:Dynamic):Void
	{
		if (list == null)
			return;
		for (field in Reflect.fields(list))
		{
			var value:Dynamic = Reflect.field(list, field);
			if (Std.isOfType(value, String))
			{
				words.set(field.trim(), (value : String).trim());
				continue;
			}
			// {"lua": {"fin": "end"}}: solo para ese lenguaje
			var base = FluxCustomLanguages.base(field);
			if (base == null || value == null)
				continue;
			var map:Map<String, String> = new Map<String, String>();
			for (word in Reflect.fields(value))
				map.set(word.trim(), Std.string(Reflect.field(value, word)).trim());
			wordsFor.set(base.id, map);
		}
	}

	function readCommands(list:Dynamic):Void
	{
		if (list == null)
			return;
		for (field in Reflect.fields(list))
		{
			var value:Dynamic = Reflect.field(list, field);
			var code:Dynamic = Std.isOfType(value, String) ? value : (value != null ? pick(value, ['codigo', 'código', 'code']) : null);
			if (code == null)
				continue;
			var values:Dynamic = Std.isOfType(value, String) ? null : pick(value, ['valores', 'values', 'defaults']);
			commands.push({name: field.trim(), code: Std.string(code), values: Std.isOfType(values, Array) ? values : []});
		}
	}

	function readEvents(list:Dynamic):Void
	{
		if (list == null)
			return;
		for (field in Reflect.fields(list))
		{
			var value:Dynamic = Reflect.field(list, field);
			if (Std.isOfType(value, String))
			{
				events.push({name: field.trim(), func: (value : String).trim()});
				continue;
			}
			var func:Dynamic = value != null ? pick(value, ['funcion', 'función', 'function', 'func']) : null;
			if (func == null)
				continue;
			var condition:Dynamic = pick(value, ['si', 'condicion', 'condición', 'if', 'condition']);
			var args:Dynamic = pick(value, ['datos', 'argumentos', 'args']);
			events.push({
				name: field.trim(),
				func: Std.string(func).trim(),
				condition: condition != null ? Std.string(condition) : null,
				args: Std.isOfType(args, Array) ? [for (item in (args : Array<Dynamic>)) Std.string(item)] : null
			});
		}
	}

	/** Lo que se ve en el menú: "Add-on de HScript y LuaJ" o "Lenguaje nuevo". */
	public function describe():String
	{
		if (!isAddon)
			return 'Script desde cero';
		var names:Array<String> = [for (id in languages) FluxCustomLanguages.base(id).name];
		var last:String = names.pop();
		return 'Add-on de ' + (names.length > 0 ? names.join(', ') + ' y $last' : last);
	}

	/** `comandos.<extensión>` de la carpeta: funciones que tienen todos los scripts de este tipo (null si no hay). */
	public function commandFile(extension:String):String
	{
		for (name in ['comandos', 'commands'])
			if (FileSystem.exists('$folder$name$extension'))
				return '$folder$name$extension';
		return null;
	}
}
#end
