package flux.scripting;

#if LUAJ_ALLOWED
import flixel.FlxG;
import fluxscript.FluxClasses;
import luaj.LuaJ;

/**
 * Los scripts de LuaJ (https://github.com/darnellpsych-funkin/luaj) en los engines Flux.
 *
 * Es `luaj.LuaJ` con lo que tiene el juego. Una variable que el script no tiene se busca en:
 *
 *  1. las funciones de Lua de Psych (`getProperty`, `makeLuaSprite`...);
 *  2. `game`, `state`, y los objetos por su nombre (`makeLuaSprite('fondo')` -> `fondo.alpha = 0.5`);
 *  3. los campos del juego (`health`, `boyfriend` o `bf`, `camGame`, `songScore`...);
 *  4. lo que tienen los `.flux` y los `.hxs` (`FlxColor`, `makeSprite`, `make3DScene`...);
 *  5. las clases del juego, sin `import` (`FlxSprite`, `HealthIcon`...).
 *
 * Este archivo es el mismo en los tres engines: lo de cada uno está en FluxLuaJHooks y en las clases
 * que lo extienden.
 */
class FluxLuaJ extends LuaJ
{
	public var modFolder:String = null;

	/** Tiene la API de Psych aunque no haya una canción (los globales y los de los menús). */
	public var standalone(default, null):Bool = false;

	var helper:FluxLuaJHelper = null;
	var helperReady:Bool = false;
	var shown:Map<String, Bool> = new Map();
	var others:Array<FluxScript> = []; // los módulos de otros lenguajes

	static var initialized:Bool = false;
	static var classes:Map<String, Dynamic> = new Map();

	public function new(origin:String, ?dialect:Int)
	{
		init();
		super(origin, null, dialect);
		shortcuts.set('bf', 'boyfriend');
	}

	/** Conecta luaj.LuaJ con el juego. */
	static function init():Void
	{
		if (initialized)
			return;
		initialized = true;
		FluxLuaJHooks.init();

		LuaJ.readField = FluxFields.get;
		LuaJ.writeField = FluxFields.set;
		LuaJ.createObject = instantiate;
		LuaJ.fieldsOf = FluxFields.fieldsOf;
		LuaJ.importer = findClass;
		LuaJ.fileFinder = (script, name) -> findNear(script.origin, name);
		LuaJ.fileReader = FluxLuaJHooks.readFile;
		LuaJ.onPrint = (script, text) -> FluxLuaJHooks.showText(cast script, text, 0xFFFFFFFF);
		LuaJ.onWarning = (script, text) -> FluxLuaJHooks.showText(cast script, text, 0xFFFFFF00);
		LuaJ.onError = (script, text) -> (cast script : FluxLuaJ).showError(text);
		LuaJ.otherModule = (script, path) -> (cast script : FluxLuaJ).loadOther(path);
		LuaJ.modchart = _ -> FluxLuaJHooks.modchart();
		LuaJ.easeOf = FluxLuaJHooks.easeOf;
		LuaJ.chartReader = (_, path, difficulty) -> FluxLuaJHooks.readChart(path, difficulty);
		#if FEATURE_FOXLITE
		LuaJ.function3D = function3D;
		#end
		LuaJ.language = FluxLuaJHooks.language();
	}

	/** `Clase(...)`. `FlxColor('red')` es el color, como en el Lua de Psych. */
	static function instantiate(cls:Dynamic, args:Array<Dynamic>):Dynamic
	{
		if (cls == FluxLuaJHooks.colorClass())
			return FluxLuaJHooks.colorOf(args[0]);
		return FluxFields.create(cls, args);
	}

	/** Un archivo que está al lado del script, en `scripts/` o en la carpeta del mod. */
	static function findNear(origin:String, name:String):String
	{
		var folder:String = haxe.io.Path.directory(origin);
		if (folder.length > 0)
		{
			var near:String = haxe.io.Path.join([folder, name]);
			if (FluxLuaJHooks.fileExists(near))
				return near;
		}
		var found:String = FluxLuaJHooks.findFile(name);
		return found != null ? found : FluxLuaJHooks.findFile('scripts/$name');
	}

	/** Una clase por su nombre (`FlxSprite`) o su ruta (`flixel.FlxSprite`). */
	static function findClass(name:String):Dynamic
	{
		if (classes.exists(name))
			return classes.get(name);
		var found:Dynamic = FluxLuaJHooks.resolveImport(name);
		if (found == null)
			found = name.indexOf('.') >= 0 ? FluxClasses.resolvePath(name) : FluxClasses.find(name);
		classes.set(name, found);
		return found;
	}

	// ------------------------------------------------------------------
	// Variables que el script no tiene
	// ------------------------------------------------------------------

	/** Una función de Lua de Psych. */
	function findFunction(name:String):Dynamic
		return null;

	static var functions3D:Map<String, Dynamic> = null;

	#if FEATURE_FOXLITE
	/** Una función 3D (`make3DCube`...): como LuaJ usa los objetos directo, devuelve el objeto (en Lua, `true`). */
	static function function3D(name:String):Dynamic
	{
		if (functions3D == null)
		{
			flux.foxlite.FluxFoxLite.setPaths();
			functions3D = flux.foxlite.Flux3D.functions();
		}
		return functions3D.get(name);
	}
	#end

	function find3D(name:String):Dynamic
	{
		var found:Dynamic = #if FEATURE_FOXLITE function3D(name) #else null #end;
		return found != null ? tableFunction(found) : null;
	}

	/** Un objeto por su nombre (`makeLuaSprite`, `setVar`...). */
	function findObject(name:String):Dynamic
		return FluxLuaJHooks.findObject(name);

	/** El objeto `game`: la canción, o el menú. */
	function gameObject():Dynamic
		return FluxLuaJHooks.gameObject();

	override function findGlobal(name:String):Dynamic
	{
		var value:Dynamic = find3D(name);
		if (value == null && name != 'FlxColor') // FlxColor.RED y FlxColor('red')
			value = findFunction(name);
		if (value != null)
			return fixed(value);
		switch (name)
		{
			case 'game':
				return gameObject();
			case 'state':
				return FlxG.state;
			default:
		}
		value = findObject(name);
		if (value == null)
			value = contextValue(name);
		if (value == null && !isGameField(name)) // un campo del juego que ahora es null
		{
			value = fromHelper(name);
			value = value != null ? fixed(value) : classValue(name);
		}
		return value;
	}

	function getHelper():FluxLuaJHelper
	{
		if (!helperReady)
		{
			helperReady = true;
			helper = new FluxLuaJHelper(this);
			FluxLuaJHooks.fillHelper(helper, standalone);
		}
		return helper;
	}

	/** Lo que tienen los `.flux` y los `.hxs`. */
	function fromHelper(name:String):Dynamic
	{
		var source:FluxLuaJHelper = getHelper();
		if (source == null || !source.interp.variables.exists(name))
			return null;
		var value:Dynamic = source.interp.variables.get(name);
		return Reflect.isFunction(value) ? tableFunction(value) : value;
	}

	override function knownNames():Array<String>
	{
		var names:Array<String> = [];
		var source:FluxLuaJHelper = getHelper();
		if (source != null)
			for (name => value in source.interp.variables)
				if (Reflect.isFunction(value)) names.push(name);
		return names;
	}

	// ------------------------------------------------------------------
	// Módulos de otros lenguajes: require('util.luau').suma(1, 2)
	// ------------------------------------------------------------------

	function loadOther(path:String):Dynamic
	{
		var script:FluxScript = FluxLuaJHooks.runOther(path);
		if (script == null)
			return null;
		others.push(script);
		return moduleOf(script);
	}

	/** Lo que el archivo devolvió con `return`; si no devolvió nada, el script (con sus funciones). */
	static function moduleOf(script:FluxScript):Dynamic
	{
		var value:Dynamic = script.returnValue;
		if (Std.isOfType(script, FluxScriptLang))
			return (cast script : FluxScriptLang).runtime.returnedValue ? value : script;
		// en los que se parecen a HScript, una función al final del archivo también cuenta como lo que devolvió
		return value == null || (Reflect.isFunction(value) && script.language != 'Luau') ? script : value;
	}

	override function getField(target:Dynamic, key:Dynamic):Dynamic
	{
		if (Std.isOfType(target, FluxScript) && Std.isOfType(key, String))
		{
			var script:FluxScript = target;
			var name:String = key;
			if (script.exists(name))
				return Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic return script.call(name, args));
			return script.get(name);
		}
		return super.getField(target, key);
	}

	override function setField(target:Dynamic, key:Dynamic, value:Dynamic):Void
	{
		if (Std.isOfType(target, FluxScript) && Std.isOfType(key, String))
			(target : FluxScript).set(key, value);
		else
			super.setField(target, key, value);
	}

	// ------------------------------------------------------------------
	// Llamadas
	// ------------------------------------------------------------------

	/** Los eventos del juego también mueven `esperar()`, `esperarBeat()`, `esperarEvento('onSongStart')`... */
	override public function call(name:String, ?args:Array<Dynamic>):Dynamic
	{
		var first:Dynamic = args != null ? args[0] : null;
		switch (name)
		{
			case 'onUpdate':
				update(first != null ? first : 0);
			case 'onUpdatePost':
			case 'onBeatHit':
				signal('beat', counter('curBeat', first));
				signal(name, first);
			case 'onStepHit':
				signal('step', counter('curStep', first));
				signal(name, first);
			default:
				signal(name, first);
		}
		return super.call(name, args);
	}

	/** El beat (o el step): el que llega con el evento, el que puso el engine o el del menú. */
	function counter(name:String, value:Dynamic):Dynamic
	{
		if (value == null)
			value = get(name);
		if (value == null && FlxG.state != null)
			value = Reflect.getProperty(FlxG.state, name);
		return value;
	}

	/** Cada error sale una sola vez (uno en onUpdate saldría en cada cuadro). */
	public function showError(message:String):Void
	{
		if (shown.exists(message))
			return;
		shown.set(message, true);
		FluxLuaJHooks.showText(this, message, 0xFFFF0000);
	}

	override function close():Void
	{
		super.close();
		for (script in others)
			script.destroy();
		others = [];
		if (helper != null)
			helper.destroy();
		helper = null;
	}
}
#end
