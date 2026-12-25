package flux.scripting;

#if ALE_HSCRIPT_ALLOWED
import ale.hscript.Config;
import ale.hscript.errors.Error;
import ale.hscript.errors.ErrorType;
import ale.hscript.interp.Interp;
import ale.hscript.interp.Scope;
import ale.hscript.lexer.Lexer;
import ale.hscript.module.Module;
import ale.hscript.parser.Parser;
import flixel.FlxG;

/**
 * Scripts `.ale` (y `.aleg`, los globales): ALE-HScript, el HScript de ALE Psych, de AlejoGDOfficial
 * (https://github.com/ALE-Foundation/ALE-HScript, licencia MIT; incluido en source/flux/vendor/alehscript).
 *
 *   class Estrella extends FlxSprite
 *   {
 *       public var velocidad:Float;
 *
 *       function new(x:Float, velocidad:Float = 120)
 *       {
 *           super(x, -20);
 *           this.velocidad = velocidad;
 *           makeGraphic(12, 12, FlxColor.YELLOW);
 *       }
 *
 *       override function update(elapsed:Float)
 *       {
 *           super.update(elapsed);
 *           y += velocidad * elapsed;
 *       }
 *   }
 *
 *   function onCreate()
 *       add(new Estrella(FlxG.random.float(0, 1280)));
 *
 * Los `import` también encuentran las clases que están en `scripts/classes/` del mod, como en ALE Psych, y las variables
 * `public` de un script se ven desde los demás `.ale`.
 */
class FluxALEScript extends FluxScript
{
	public var interp(default, null):FluxALEInterp;
	public var scope(default, null):FluxScope;

	static var initialized:Bool = false;

	/** Las variables `public` de los `.ale` que están corriendo. */
	static var shared:Scope = null;

	static var sharedState:Dynamic = null;

	/** Un script que ya tiene las clases y funciones del juego, para las clases de `scripts/classes/`. */
	static var modules:FluxALEScript = null;

	/** ALE Psych llama `postCreate` a lo que en Psych es `onCreatePost`: valen los dos. */
	static final POST:Map<String, String> = [
		'onCreatePost' => 'postCreate', 'onUpdatePost' => 'postUpdate', 'onStepHit' => 'postStepHit', 'onBeatHit' => 'postBeatHit',
		'onSectionHit' => 'postSectionHit', 'onSongStart' => 'postSongStart', 'onEndSong' => 'postSongEnd', 'onPause' => 'postPause',
		'onResume' => 'postResume', 'onGameOver' => 'postGameOver', 'onCountdownStarted' => 'postCountdownStart',
		'onCountdownTick' => 'postCountdownTick', 'onFocus' => 'postOnFocus', 'onFocusLost' => 'postOnFocusLost', 'onDestroy' => 'postDestroy'
	];

	/** Y estas tienen otro nombre. */
	static final SAME:Map<String, String> = [
		'onEndSong' => 'onSongEnd', 'onStartCountdown' => 'onCountdownStart', 'onFocus' => 'onOnFocus', 'onFocusLost' => 'onOnFocusLost'
	];

	public function new(origin:String, code:String, ?parent:Dynamic)
	{
		super(origin, code);
		language = 'ALE-HScript';
		init();
		if (sharedState != FlxG.state || shared == null)
		{
			sharedState = FlxG.state;
			shared = new Scope();
		}
		scope = new FluxScope(this, ['Type', 'Std', 'Reflect', 'StringMap', 'IntMap', 'ObjectMap']);
		scope.parent = parent;
		scope.extensions = ['.ale', '.hx'];
		interp = new FluxALEInterp(this, shared);
	}

	static function init():Void
	{
		if (initialized)
			return;
		initialized = true;
		Config.HANDLE_ERRORS = false; // los avisa FluxScript
		Config.CLASS_RESOLVER = FluxScope.findClass;
		Config.MODULE_RESOLVER = findModule;
		Config.FILE_CHECKER = FluxScopeHooks.fileExists;
		Config.FILE_READER = FluxScopeHooks.readFile;
		Config.FILE_TIME = FluxScopeHooks.fileTime;
		Config.MODULE_OWNER = function():Interp {
			if (modules == null || !modules.active)
				modules = new FluxALEScript('scripts/classes', '');
			return modules.interp;
		};
		Config.IMPORT_FAILED = function(where:Dynamic, module:String, name:String):Dynamic {
			var interp:Interp = where;
			var script:FluxALEScript = Std.isOfType(where, FluxALEInterp) ? (where : FluxALEInterp).script : modules;
			if (script == null)
				return null;
			var value:Dynamic = script.scope.find(module.split('.').pop()); // FlxTextAlign, FlxAxes...: los tienen los otros lenguajes con su nombre
			if (value != FluxScope.UNKNOWN)
				return value;
			FluxScript.onWarning(script, 'import: no existe "$module" (queda en null)');
			interp.variables.define(name, null);
			return null;
		};
	}

	/** `import personajes.Jefe;` -> `scripts/classes/personajes/Jefe.ale` (o `.hx`, como en ALE Psych). */
	static function findModule(module:String):String
	{
		var file:String = StringTools.replace(module, '.', '/');
		for (folder in FluxScopeHooks.classFolders())
			for (extension in ['.ale', '.hx'])
				if (FluxScopeHooks.fileExists(folder + file + extension))
					return folder + file + extension;
		return null;
	}

	override public function usesPreset():Bool
		return false;

	override public function wantsCount():Bool
		return true;

	override public function execute():Bool
	{
		if (!active || code == null)
			return false;
		return executeCode(code);
	}

	override public function executeCode(newCode:String):Bool
	{
		if (!active || newCode == null)
			return false;
		try
		{
			returnValue = interp.guarded(function() return interp.execute(new Parser(new Lexer(newCode).tokenize()).parse()), false);
			return true;
		}
		catch (e:Dynamic)
		{
			error('Error al cargar: ' + errorText(interp.error(e)));
			return false;
		}
	}

	function functionOf(name:String):Dynamic
	{
		if (name == null)
			return null;
		var found:Scope = interp.variables.resolve(name);
		var value:Dynamic = found != null ? found.variables[name].value : null;
		if (value == null && (found = interp.context.resolve(name)) != null && interp.publics.exists(name))
			value = found.variables[name].value;
		return Reflect.isFunction(value) ? value : null;
	}

	override public function exists(name:String):Bool
		return active && (functionOf(name) != null || functionOf(SAME.get(name)) != null || functionOf(POST.get(name)) != null);

	override public function call(name:String, ?args:Array<Dynamic>):Dynamic
	{
		if (!active)
			return null;
		var result:Dynamic = null;
		for (own in [name, SAME.get(name), POST.get(name)])
		{
			var fn:Dynamic = functionOf(own);
			if (fn == null)
				continue;
			try
			{
				var value:Dynamic = interp.guarded(function() return Reflect.callMethod(null, fn, args != null ? args : []), false);
				if (value != null)
					result = value;
			}
			catch (e:Dynamic)
			{
				error('Error en $own: ' + errorText(interp.error(e)));
			}
		}
		if (scope.closeRequested && active)
			destroy();
		return result;
	}

	override public function set(name:String, value:Dynamic):Void
	{
		if (active)
			interp.variables.define(name, value);
	}

	override public function get(name:String):Dynamic
	{
		if (!active)
			return null;
		for (list in [interp.variables, interp.context])
		{
			var found:Scope = list.resolve(name);
			if (found != null)
				return Scope.read(found, name);
		}
		return null;
	}

	/** El menú (o el substate) del script. null: el que esté abierto. */
	override public function setParentInstance(parent:Dynamic):Void
		scope.parent = parent;

	override public function destroy():Void
	{
		super.destroy();
		scope.destroy();
	}

	// ------------------------------------------------------------------
	// Errores
	// ------------------------------------------------------------------

	public function reportCallback(e:Error):Void
		error('Error en un callback: ' + errorText(e));

	/** El error en español, con su línea (y su archivo, si es de una clase de otro). */
	function errorText(e:Error):String
	{
		var where:String = e.line > 0 ? 'línea ${e.line}: ' : '';
		if (e.name != null && e.name != origin && e.name != interp.name)
			where = '${e.name}, $where';
		return where + message(e.type, e.message);
	}

	function message(type:ErrorType, original:String):String
	{
		return switch (type)
		{
			case EUnknownVariable(id):
				var near:String = active ? scope.suggest(id) : null;
				'no existe "$id"' + (near != null ? ' (¿quisiste decir "$near"?)' : '');
			case ETypeNotFound(id): 'no existe la clase "$id"';
			case ECannotExtend(id): 'no se puede extender "$id" (se puede FlxSprite, FlxText, FlxSpriteGroup, FlxGroup, FlxBasic, Character, los estados y los substates, y las clases hechas en scripts)';
			case EFinalAssign(id): '"$id" es final: no se puede cambiar';
			case ENeverWrite(id): '"$id" es de solo lectura';
			case ENeverRead(id): '"$id" no se puede leer';
			case EInvalidAssignment: 'a eso no se le puede asignar un valor';
			case EInvalidArrayAccess(id): 'eso no es una lista ni un mapa ($id)';
			case EInvalidCast: 'el valor no es de esa clase';
			case EMissingSuper: 'falta llamar a super() en el constructor';
			case EDuplicated(id): '"$id" ya está en la clase de la que hereda (va con override)';
			case EUnsupportedStatic: 'static solo se puede usar en las clases de scripts/classes/';
			case EUnterminatedString: 'falta cerrar un texto';
			case EUnterminatedComment: 'falta cerrar un comentario';
			case EUnterminatedRegex: 'falta cerrar una expresión regular';
			case EInvalidNumber: 'el número está mal escrito';
			case EInvalidCharacter(c): 'acá no va "${String.fromCharCode(c)}"' + (c > 127 ? ' (en Haxe los nombres no pueden tener ñ ni acentos)' : '');
			case EExpected(_, _): original.split('Expected ').join('falta ').split(', got ').join(' (hay ') + ')';
			case EUnexpected(_): original.split('Unexpected ').join('acá no va ');
			default: original;
		}
	}
}

/** El intérprete de ALE-HScript con lo que tiene el juego. */
class FluxALEInterp extends Interp
{
	public final script:FluxALEScript;

	/** Los nombres de lo que este script puso con `public`. */
	public final publics:Map<String, Bool> = new Map();

	public function new(script:FluxALEScript, context:Scope)
	{
		this.script = script;
		super(null, context);
		name = script.origin;
		onCallbackError = script.reportCallback;
	}

	override function define(id:String, val:Dynamic, access:Array<ale.hscript.lexer.TokenType>, getter:ale.hscript.parser.Property,
			setter:ale.hscript.parser.Property, isFinal:Bool = false):Void
	{
		if (access != null && access.contains(TPublic))
			publics.set(id, true);
		super.define(id, val, access, getter, setter, isFinal);
	}

	override function unknown(id:String):Dynamic
	{
		var value:Dynamic = script.scope.find(id);
		if (value == FluxScope.UNKNOWN)
			throw EUnknownVariable(id);
		if (script.scope.isFixed(id, value))
			imports[id] = value;
		return value;
	}

	override function unknownAssign(id:String, value:Dynamic):Dynamic
	{
		if (!script.scope.assign(id, value))
			throw EUnknownVariable(id);
		return value;
	}

	override function thisObject():Dynamic
		return script.scope.gameObject();

	override public function onTrace(line:Int, args:Array<Dynamic>):Void
		FluxLangScript.printHandler(script, args.join(', '));
}
#end
