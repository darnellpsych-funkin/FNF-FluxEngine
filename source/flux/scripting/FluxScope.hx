package flux.scripting;

#if FLUXSCRIPT_ALLOWED
import flixel.FlxG;
import fluxscript.FluxClasses;

/**
 * Lo que un script puede usar sin definirlo, para los lenguajes que buscan los nombres cuando los usan (ALE-HScript,
 * hxScript, JavaScript, Python...). En orden:
 *
 *  1. `game` y `state`;
 *  2. lo que tienen los `.flux` y los `.hxs` (`makeSprite`, `make3DScene`, `FlxColor`...) y la API de Lua de Psych
 *     (`makeLuaSprite`, `doTweenX`, `setProperty`...);
 *  3. los objetos por su nombre (`makeLuaSprite('fondo')` -> `fondo.alpha = 0.5`);
 *  4. los campos del juego (`health`, `boyfriend` o `bf`, `camGame`, `songScore`...);
 *  5. las variables que Psych les da a los scripts de Lua (`songName`, `curBpm`, `downscroll`...);
 *  6. las clases del juego, sin `import` (`FlxSprite`, `HealthIcon`...).
 *
 * Este archivo es el mismo en los tres engines: lo de cada uno está en FluxScopeHooks.
 */
class FluxScope
{
	/** Lo que devuelve `find` si no hay nada con ese nombre (null también es un valor: el de un campo vacío). */
	public static final UNKNOWN:Dynamic = new FluxScopeUnknown();

	/** Los nombres cortos: `bf` es `boyfriend`. */
	static final SHORTCUTS:Map<String, String> = ['bf' => 'boyfriend'];

	public var owner(default, null):FluxScript;

	/** El menú (o el substate) del script. null: la canción o el menú que esté abierto. */
	public var parent:Dynamic = null;

	/** El script corre en todos los menús y las canciones. */
	public var isGlobal(default, null):Bool = false;

	/** Lo que el lenguaje tiene a su manera: no se toma de los otros lenguajes. */
	var reserved:Array<String>;

	var helper:FluxScopeHelper = null;
	var closed:Bool = false;

	static var classes:Map<String, Dynamic> = new Map();
	static final IS_TYPE:EReg = ~/^[A-Z]/;
	static var fields:Map<String, Map<String, Bool>> = new Map();

	public function new(owner:FluxScript, ?reserved:Array<String>)
	{
		this.owner = owner;
		this.reserved = reserved != null ? reserved : [];
		isGlobal = FluxScopeHooks.creatingGlobal();
		FluxScopeHooks.init();
	}

	/** El objeto `game`: la canción, o el menú. */
	public function gameObject():Dynamic
		return FluxScopeHooks.gameObject(parent);

	/** Las funciones y las clases que comparte con los otros lenguajes. */
	function getHelper():FluxScopeHelper
	{
		if (helper == null && !closed)
		{
			helper = new FluxScopeHelper(this);
			FluxScopeHooks.fill(this, helper);
			for (name in ['this', 'importScript', 'close', 'game', 'scriptName', 'scriptLanguage', 'modFolder', 'trace', 'null', 'true', 'false'])
				helper.interp.variables.remove(name); // cada lenguaje tiene los suyos
			for (name in reserved)
				helper.interp.variables.remove(name);
		}
		return helper;
	}

	/** El valor de ese nombre, o `UNKNOWN`. */
	public function find(name:String):Dynamic
	{
		switch (name)
		{
			case 'game':
				return gameObject();
			case 'state':
				return FlxG.state;
			case 'scriptName':
				return owner.origin;
			case 'scriptLanguage':
				return owner.language;
			case 'modFolder':
				return owner.modFolder;
			case 'importScript':
				return importScript;
			case 'close':
				return close;
			default:
		}
		var source:FluxScopeHelper = getHelper();
		if (source != null && source.interp.variables.exists(name))
			return source.interp.variables.get(name);
		var object:Dynamic = FluxScopeHooks.findObject(name);
		if (object != null)
			return object;
		var field:String = fieldName(name);
		if (field != null)
			return FluxFields.get(gameObject(), field);
		var variable:Dynamic = FluxScopeHooks.luaVariable(name);
		if (variable != UNKNOWN)
			return variable;
		var cls:Dynamic = findClass(name);
		return cls != null ? cls : UNKNOWN;
	}

	/** Solo las funciones y las clases (lo que no cambia mientras el script corre): el lenguaje lo puede guardar. */
	public function isFixed(name:String, value:Dynamic):Bool
	{
		if (value == null || name == 'game' || name == 'state')
			return false;
		if (Reflect.isFunction(value))
			return fieldName(name) == null;
		return Std.isOfType(value, Class) || Std.isOfType(value, Enum);
	}

	/** Cambia un campo del juego (`health = 2`). false si no hay ninguno con ese nombre. */
	public function assign(name:String, value:Dynamic):Bool
	{
		var field:String = fieldName(name);
		if (field == null)
			return false;
		FluxFields.set(gameObject(), field, value);
		return true;
	}

	/** El campo del juego con ese nombre, o null. */
	public function fieldName(name:String):String
	{
		var game:Dynamic = gameObject();
		if (game == null)
			return null;
		var known:Map<String, Bool> = fieldsOf(game);
		if (known.exists(name))
			return name;
		var short:String = SHORTCUTS.get(name);
		return short != null && known.exists(short) ? short : null;
	}

	static function fieldsOf(object:Dynamic):Map<String, Bool>
	{
		var cls:Class<Dynamic> = Type.getClass(object);
		var key:String = cls != null ? Type.getClassName(cls) : '';
		var known:Map<String, Bool> = fields.get(key);
		if (known == null)
		{
			known = [for (field in FluxFields.fieldsOf(object)) field => true];
			fields.set(key, known);
		}
		return known;
	}

	/** Una clase por su nombre (`FlxSprite`) o su ruta (`flixel.FlxSprite`), o null. */
	public static function findClass(name:String):Dynamic
	{
		if (name == null)
			return null;
		if (classes.exists(name))
			return classes.get(name);
		var found:Dynamic = FluxScopeHooks.resolveImport(name);
		if (found == null)
			found = name.indexOf('.') >= 0 ? FluxClasses.resolvePath(name) : FluxClasses.find(name);
		if (found == null) // una que está en el archivo de otra: flixel.text.FlxText.FlxTextBorderStyle es flixel.text.FlxTextBorderStyle
		{
			var parts:Array<String> = name.split('.');
			if (parts.length > 2 && IS_TYPE.match(parts[parts.length - 2]))
			{
				parts.splice(parts.length - 2, 1);
				found = FluxClasses.resolvePath(parts.join('.'));
			}
		}
		classes.set(name, found);
		return found;
	}

	/** Los nombres de las funciones y clases que hay (para sugerir uno parecido). */
	public function names():Array<String>
	{
		var source:FluxScopeHelper = getHelper();
		var list:Array<String> = source != null ? [for (name in source.interp.variables.keys()) name] : [];
		var game:Dynamic = gameObject();
		if (game != null)
			for (name in fieldsOf(game).keys())
				list.push(name);
		return list;
	}

	/** El nombre más parecido a uno que no existe (`makeLuaSprit` -> `makeLuaSprite`), o null. */
	public function suggest(name:String):String
	{
		var best:String = null;
		var bestScore:Int = name.length <= 4 ? 2 : 3; // cuántas letras pueden cambiar (sin llegar)
		var lower:String = name.toLowerCase();
		for (candidate in names())
		{
			if (Math.abs(candidate.length - name.length) >= bestScore)
				continue;
			var score:Int = distance(lower, candidate.toLowerCase(), bestScore);
			if (score < bestScore)
			{
				bestScore = score;
				best = candidate;
			}
		}
		return best;
	}

	static function distance(a:String, b:String, limit:Int):Int
	{
		var row:Array<Int> = [for (i in 0...b.length + 1) i];
		for (i in 0...a.length)
		{
			var previous:Int = row[0];
			row[0] = i + 1;
			var least:Int = row[0];
			for (j in 0...b.length)
			{
				var saved:Int = row[j + 1];
				var cost:Int = a.charCodeAt(i) == b.charCodeAt(j) ? 0 : 1;
				var value:Int = previous + cost;
				if (row[j] + 1 < value)
					value = row[j] + 1;
				if (saved + 1 < value)
					value = saved + 1;
				row[j + 1] = value;
				previous = saved;
				if (value < least)
					least = value;
			}
			if (least >= limit)
				return limit;
		}
		return row[b.length];
	}

	// ------------------------------------------------------------------
	// Archivos
	// ------------------------------------------------------------------

	/** Un archivo que está al lado del script, en `scripts/` o en la carpeta del mod; prueba también con esas extensiones. */
	public function findFile(name:String, ?extensions:Array<String>):String
	{
		var folder:String = haxe.io.Path.directory(owner.origin);
		for (extension in [''].concat(extensions != null ? extensions : []))
		{
			var file:String = name + extension;
			if (folder.length > 0)
			{
				var near:String = haxe.io.Path.normalize(haxe.io.Path.join([folder, file]));
				if (FluxScopeHooks.fileExists(near))
					return near;
			}
			for (path in [file, 'scripts/$file', 'scripts/classes/$file'])
			{
				var found:String = FluxScopeHooks.findFile(path);
				if (found != null)
					return found;
			}
		}
		return null;
	}

	public static function readFile(path:String):String
		return FluxScopeHooks.readFile(path);

	/** Las extensiones que prueba `importScript('utilidades')`. */
	public var extensions:Array<String> = [];

	/** `importScript('utilidades')`: corre ese archivo dentro de este script. */
	function importScript(path:String):Bool
	{
		var file:String = findFile(path, extensions);
		if (file == null)
		{
			FluxScript.onWarning(owner, 'importScript: no existe "$path"');
			return false;
		}
		return owner.executeCode(readFile(file));
	}

	/** `close()`: el script se cierra al terminar lo que está haciendo. */
	function close():Bool
	{
		closeRequested = true;
		return true;
	}

	/** El script pidió cerrarse. */
	public var closeRequested:Bool = false;

	public function destroy():Void
	{
		closed = true;
		if (helper != null)
			helper.close();
		helper = null;
		parent = null;
	}
}

/**
 * Un FluxScript vacío con las funciones del engine. Lo que esas funciones le avisan al script (onTweenCompleted,
 * onTimerCompleted...) le llega al dueño.
 */
class FluxScopeHelper extends fluxscript.FluxScript
{
	var scope:FluxScope;

	public function new(scope:FluxScope)
	{
		super('', scope.owner.origin, null, false);
		this.scope = scope;
		modFolder = scope.owner.modFolder;
		persistent = scope.isGlobal;
		onError = message -> FluxScript.onError(scope.owner, message);
		onWarning = message -> FluxScript.onWarning(scope.owner, message);
		onPrint = message -> FluxLangScript.printHandler(scope.owner, message);
	}

	override public function call(name:String, ?args:Array<Dynamic>):Dynamic
		return scope != null ? scope.owner.call(name, args) : null;

	override public function exists(name:String):Bool
		return scope != null && scope.owner.exists(name);
}

/** El tipo de `FluxScope.UNKNOWN`. */
private class FluxScopeUnknown
{
	public function new() {}

	public function toString():String
		return 'UNKNOWN';
}
#end
