package flux.scripting.custom;

#if FLUX_SCRIPTS_ALLOWED
import flux.scripting.custom.FluxCustomLanguages.FluxCustomBase;
import psychlua.LuaUtils;
#if LUA_ALLOWED
import psychlua.FunkinLua;
#end

using StringTools;

/** El código de un script que va en uno de los lenguajes del add-on. */
private class FluxCustomPart
{
	public var base:FluxCustomBase;
	public var code:String;

	/** Sus funciones: las otras partes también las pueden usar. */
	public var functions:Array<String> = [];

	/** Las que son de otra parte (no hay que llamarlas dos veces). */
	public var linked:Map<String, Dynamic> = new Map<String, Dynamic>();

	public var script:FluxScript = null;
	#if LUA_ALLOWED
	/** En las canciones, las partes de Lua son scripts de Lua de Psych: PlayState los llama solo, con los datos de Lua. */
	public var funk:FunkinLua = null;
	#end

	public function new(base:FluxCustomBase, code:String)
	{
		this.base = base;
		this.code = code;
	}

	public function run(name:String, args:Array<Dynamic>):Dynamic
	{
		#if LUA_ALLOWED
		if (funk != null)
		{
			var result:Dynamic = funk.call(name, args);
			return result == LuaUtils.Function_Continue ? null : result;
		}
		#end
		return script != null && script.active ? script.call(name, args) : null;
	}
}

/**
 * Un script de un add-on (ver FluxCustomLanguage): de 1 a 3 lenguajes de Flux en el mismo archivo.
 *
 * El archivo empieza en el lenguaje principal, y una línea con `@lua` (o el nombre de otro de sus lenguajes) cambia a ese:
 *
 *     function onCreatePost() {
 *         saludar('BF'); // esta función es de la parte de Lua
 *     }
 *
 *     @lua
 *     function saludar(nombre)
 *         debugPrint('Hola ' .. nombre)
 *     end
 *
 * Cada parte es un script completo de su lenguaje, con todo lo que ese lenguaje tiene en Flux. Las funciones de una parte se
 * pueden usar en las demás, y también los comandos del add-on. Los errores dicen la línea del archivo.
 */
class FluxCustomAddon extends FluxScript
{
	/** La parte de Lua que se está creando: FunkinLua corre el código en su constructor (ver `connect`). */
	static var starting:FluxCustomPart = null;

	static var startingPrelude:String = null;

	var definition:FluxCustomLanguage;
	var parts:Array<FluxCustomPart> = [];

	/** Si corre en una canción: ahí sus partes de Lua son scripts de Lua de Psych. */
	var inSong:Bool = false;

	/** Si las partes de Lua las llama otro (ver `takeLuaParts`). */
	var luaApart:Bool = false;

	public function new(origin:String, code:String, definition:FluxCustomLanguage)
	{
		super(origin, code);
		this.definition = definition;
		language = definition.name;
	}

	override public function usesPreset():Bool
		return false; // cada parte tiene el de su lenguaje

	override public function wantsCount():Bool
		return true;

	override public function execute():Bool
	{
		if (!active || code == null)
			return false;
		clear();
		parts = split(code, definition);

		var helper:FluxCustomPart = commandPart();
		if (helper != null)
			parts.unshift(helper);
		for (part in parts)
			for (other in parts)
				if (other != part)
					for (name in other.functions)
						if (!FluxCustomWords.isCallback(name) && !part.functions.contains(name) && !part.linked.exists(name)) // las que llama el juego son de cada parte
							part.linked.set(name, linkTo(other, name));

		inSong = !FluxScriptHandler.creatingGlobal && PlayState.instance != null && FlxG.state == PlayState.instance;
		// primero las que no son de Lua: así un onCreate de Lua (que corre al cargarla) ya puede usar sus funciones
		for (part in parts)
			if (!(inSong && part.base.lua) && !startScript(part))
				return false;
		#if LUA_ALLOWED
		if (inSong)
			for (part in parts)
				if (part.base.lua)
					startLua(part);
		#end
		return true;
	}

	// ----- Partes -----

	/** Separa el código por lenguajes. Las líneas de los demás quedan vacías, así los errores dicen bien la línea. */
	static function split(code:String, definition:FluxCustomLanguage):Array<FluxCustomPart>
	{
		var lines:Array<String> = code.replace('\r\n', '\n').replace('\r', '\n').split('\n');
		var current:String = definition.languages[0];
		var used:Array<String> = [];
		var owner:Array<String> = [];
		for (i in 0...lines.length)
		{
			var marker:String = markerOf(lines[i], definition);
			if (marker != null)
			{
				current = marker;
				owner.push(null);
				continue;
			}
			owner.push(current);
			if (lines[i].trim().length > 0 && !used.contains(current))
				used.push(current);
		}

		var result:Array<FluxCustomPart> = [];
		for (id in used)
		{
			var base:FluxCustomBase = FluxCustomLanguages.base(id);
			var text:String = [for (i in 0...lines.length) owner[i] == id ? lines[i] : ''].join('\n');
			text = FluxCustomWords.replace(text, wordsOf(definition, id), base.comments);
			var part:FluxCustomPart = new FluxCustomPart(base, text);
			part.functions = FluxCustomWords.functionNames(text);
			result.push(part);
		}
		return result;
	}

	/** "@lua" -> "lua"; "@fin" -> el lenguaje principal; null si la línea no cambia de lenguaje. */
	static function markerOf(line:String, definition:FluxCustomLanguage):String
	{
		line = line.trim();
		if (!line.startsWith('@'))
			return null;
		var name:String = line.substr(1).trim();
		switch (FluxCustomWords.normalize(name))
		{
			case 'fin' | 'end':
				return definition.languages[0];
			default:
		}
		var base:FluxCustomBase = FluxCustomLanguages.base(name);
		return base != null && definition.languages.contains(base.id) ? base.id : null;
	}

	static function wordsOf(definition:FluxCustomLanguage, id:String):Map<String, String>
	{
		var own:Map<String, String> = definition.wordsFor.get(id);
		if (own == null)
			return definition.words;
		var all:Map<String, String> = definition.words.copy();
		for (from => to in own)
			all.set(from, to);
		return all;
	}

	static function linkTo(part:FluxCustomPart, name:String):Dynamic
		return Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic return part.run(name, args));

	/** Los "comandos" del lenguaje.json: funciones de HScript que tienen todas las partes. */
	function commandPart():FluxCustomPart
	{
		if (definition.commands.length == 0)
			return null;
		var base:FluxCustomBase = FluxCustomLanguages.base('fluxscript');
		if (base == null)
			base = FluxCustomLanguages.base('hscript');
		if (base == null)
			return null;
		var part:FluxCustomPart = new FluxCustomPart(base, FluxCustomCommands.toHScript(definition.commands, ''));
		part.functions = FluxCustomWords.functionNames(part.code);
		return part;
	}

	/** comandos.<extensión>: lo que tienen todos los scripts del add-on en ese lenguaje. */
	function preludeOf(part:FluxCustomPart):String
	{
		var file:String = definition.commandFile(part.base.extension);
		if (file == null)
			return null;
		return FluxCustomWords.replace(FluxScriptHandler.readCode(file), wordsOf(definition, part.base.id), part.base.comments);
	}

	// ----- Crear cada parte -----

	function startScript(part:FluxCustomPart):Bool
	{
		var prelude:String = preludeOf(part);
		#if LUA_GLOBAL_ALLOWED
		if (part.base.id == 'lua') // fuera de una canción, el Lua de los .luag
		{
			var lua:FluxLuaGlobal = new FluxLuaGlobal(origin, prelude != null ? prelude : part.code);
			lua.modFolder = modFolder;
			lua.set('modFolder', modFolder);
			for (name => link in part.linked)
				lua.addCallback(name, link);
			part.script = lua;
			if (!lua.execute())
			{
				lua.destroy();
				return false;
			}
			return prelude == null || lua.executeCode(part.code);
		}
		#end
		part.script = FluxScriptHandler.createFromCode(origin, part.base.extension, prelude != null ? prelude : part.code, modFolder, part.linked);
		if (part.script == null)
			return false; // el error ya se mostró
		return prelude == null || part.script.executeCode(part.code);
	}

	#if LUA_ALLOWED
	function startLua(part:FluxCustomPart):Void
	{
		starting = part;
		startingPrelude = preludeOf(part);
		try
		{
			part.funk = new FunkinLua(origin + part.base.extension, part.code);
		}
		catch (e:Dynamic)
		{
			error('$e');
		}
		starting = null;
		startingPrelude = null;
	}

	/** Lo llama FunkinLua antes de correr el código: las funciones de las otras partes y los comandos en Lua. */
	public static function connect(funk:FunkinLua):Void
	{
		var part:FluxCustomPart = starting;
		if (part == null)
			return;
		starting = null; // si el script carga otro .lua, ese no es una parte
		part.funk = funk;
		funk.set('luaDebugMode', true); // sin esto, Psych no muestra los errores
		for (name => link in part.linked)
			funk.addLocalCallback(name, link);
		if (startingPrelude != null)
			funk.runChunk(startingPrelude);
	}
	#end

	/**
	 * En un script global, sus partes de Lua: FluxStateScripts las llama aparte, porque en las canciones reciben otros datos
	 * que las demás (`goodNoteHit(id, dirección...)` en vez de `goodNoteHit(nota)`).
	 */
	public function takeLuaParts():Array<FluxScript>
	{
		luaApart = true;
		return [for (part in parts) if (part.base.lua && part.script != null && part.script.active) part.script];
	}

	// ----- FluxScript -----

	/** Las partes que contestan `exists` y `call`: las que no son scripts de Lua de Psych ni se llaman aparte. */
	inline function answers(part:FluxCustomPart):Bool
		return part.script != null && part.script.active && !(luaApart && part.base.lua);

	override public function exists(name:String):Bool
	{
		if (active)
			for (part in parts)
				if (answers(part) && !part.linked.exists(name) && part.script.exists(name))
					return true;
		return false;
	}

	override public function call(name:String, ?args:Array<Dynamic>):Dynamic
	{
		if (!active)
			return null;
		// en una canción, el número del golpe es solo para los lenguajes que lo reciben (en el HScript de Psych no hay)
		var count:Bool = inSong && (name == 'onStepHit' || name == 'onBeatHit' || name == 'onSectionHit');
		var result:Dynamic = null;
		for (part in parts)
		{
			var script:FluxScript = part.script;
			if (!answers(part) || part.linked.exists(name) || !script.exists(name))
				continue;
			var value:Dynamic = script.call(name, count && !script.wantsCount() ? [] : args);
			if (value == null || value == LuaUtils.Function_Continue)
				continue;
			result = value;
			if (value == LuaUtils.Function_StopHScript || value == LuaUtils.Function_StopAll)
				break;
		}
		return result;
	}

	override public function set(name:String, value:Dynamic):Void
	{
		for (part in parts)
			if (part.script != null && part.script.active)
				part.script.set(name, value);
	}

	override public function get(name:String):Dynamic
	{
		for (part in parts)
		{
			var value:Dynamic = part.script != null && part.script.active ? part.script.get(name) : null;
			if (value != null)
				return value;
		}
		return null;
	}

	override public function setParentInstance(parent:Dynamic):Void
	{
		for (part in parts)
			if (part.script != null && part.script.active)
				part.script.setParentInstance(parent);
	}

	function clear():Void
	{
		for (part in parts)
		{
			if (part.script != null && part.script.active)
				part.script.destroy();
			#if LUA_ALLOWED
			if (part.funk != null && !part.funk.closed)
				part.funk.stop();
			#end
		}
		parts = [];
	}

	override public function destroy():Void
	{
		clear();
		super.destroy();
	}
}
#end
