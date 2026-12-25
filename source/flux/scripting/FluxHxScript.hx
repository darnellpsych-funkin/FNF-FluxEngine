package flux.scripting;

#if HXSCRIPT_ALLOWED
import hxscript.Config;
import hxscript.Environment;
import hxscript.Module;
import hxscript.error.Diagnostic;
import hxscript.error.ErrorKind;
import hxscript.error.InterpException;
import hxscript.error.ParserException;
import hxscript.error.Phase;
import hxscript.error.Sink;
import hxscript.error.Sources;
import hxscript.runtime.Interp;
import hxscript.syntax.Expr;
import hxscript.syntax.ExprTools;
import hxscript.syntax.Parser;
import hxscript.types.IScriptedType;

using StringTools;

/**
 * Scripts `.hxscript` (y `.hxscriptg`, los globales): hxScript, el Haxe de MeguminBOT que usan Infinite Engine y Super Plus
 * Engine (https://github.com/MeguminBOT/hxscript, licencia MIT; incluido en source/flux/vendor/hxscript).
 *
 * Es el que más se parece a Haxe: clases (también de las del juego, como FlxSprite), interfaces, `enum`, `abstract`,
 * `typedef`, propiedades, `static`, `switch` con patrones, `using`, comprensiones de listas y mapas...
 *
 *   enum Poder { Fuego(fuerza:Int); Nada; }
 *
 *   class Estrella extends FlxSprite
 *   {
 *       public var poder:Poder = Fuego(3);
 *
 *       override public function update(elapsed:Float):Void
 *       {
 *           super.update(elapsed);
 *           angle += switch (poder) { case Fuego(n): n; case Nada: 0; }
 *       }
 *   }
 *
 *   function onCreatePost()
 *       add(new Estrella(200, 100));
 *
 * Los `import` también encuentran las clases que están en `scripts/classes/` del mod, y son las mismas para todos los scripts.
 */
class FluxHxScript extends FluxScript
{
	public var interp(default, null):FluxHxInterp;
	public var scope(default, null):FluxScope;

	static var initialized:Bool = false;

	/** Las clases de `scripts/classes/`: las comparten todos los `.hxscript`. */
	static var world:FluxHxWorld = null;

	/** Un script que ya tiene las clases y funciones del juego, para las clases de `scripts/classes/`. */
	static var modules:FluxHxScript = null;

	public function new(origin:String, code:String, ?parent:Dynamic)
	{
		super(origin, code);
		language = 'hxScript';
		init();
		scope = new FluxScope(this, ['Type', 'Std', 'Reflect', 'Math', 'StringMap', 'IntMap', 'ObjectMap']);
		scope.parent = parent;
		scope.extensions = ['.hxscript', '.hx'];
		interp = new FluxHxInterp(world, null);
		interp.script = this;
		interp.defineGlobals = true;
		interp.setDefaults();
	}

	static function init():Void
	{
		if (initialized)
			return;
		initialized = true;
		Config.interpClass = FluxHxInterp;
		Config.typedMode = false; // muchos tipos del juego (FlxColor, FlxPoint...) no existen cuando el juego corre: no se pueden revisar
		Config.typeResolver = FluxScope.findClass;
		Sink.listen(function(problem:Diagnostic) { // lo que pasa al preparar una clase de otro archivo
			if (FluxHxWorld.loading != null)
				FluxHxWorld.loading.push(textOf(problem));
		});
		FluxHxBridges.init();
		world = new FluxHxWorld();
	}

	/** El de las clases de `scripts/classes/`. */
	public static function moduleScript():FluxHxScript
	{
		if (modules == null || !modules.active)
			modules = new FluxHxScript('scripts/classes', '');
		return modules;
	}

	override public function usesPreset():Bool
		return false;

	override public function wantsCount():Bool
		return true;

	override public function execute():Bool
	{
		if (!active || code == null)
			return false;
		world.forget();
		return executeCode(code);
	}

	override public function executeCode(newCode:String):Bool
	{
		if (!active || newCode == null)
			return false;
		try
		{
			Sources.remember(origin, newCode);
			var parser:Parser = new Parser();
			parser.allowTypes = parser.allowJSON = parser.allowMetadata = true;
			var program:Expr = parser.parseScript(newCode, origin);
			returnValue = interp.guarded(function() return interp.runProgram(program), false);
			return true;
		}
		catch (e:Dynamic)
		{
			error('Error al cargar: ' + errorText(e));
			interp.clean();
			return false;
		}
	}

	function functionOf(name:String):Dynamic
	{
		if (name == null)
			return null;
		var value:Dynamic = interp.variables.get(name);
		return Reflect.isFunction(value) ? value : null;
	}

	override public function exists(name:String):Bool
		return active && functionOf(name) != null;

	override public function call(name:String, ?args:Array<Dynamic>):Dynamic
	{
		if (!active)
			return null;
		var fn:Dynamic = functionOf(name);
		var result:Dynamic = null;
		if (fn != null)
			try
				result = interp.guarded(function() return Reflect.callMethod(null, fn, args != null ? args : []), false)
			catch (e:Dynamic)
			{
				error('Error en $name: ' + errorText(e));
				interp.clean();
			}
		if (scope.closeRequested && active)
			destroy();
		return result;
	}

	override public function set(name:String, value:Dynamic):Void
	{
		if (active)
			interp.variables.set(name, value);
	}

	override public function get(name:String):Dynamic
		return active ? interp.variables.get(name) : null;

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

	public function reportCallback(e:Dynamic):Void
	{
		error('Error en un callback: ' + errorText(e));
		interp.clean();
	}

	public function errorText(e:Dynamic):String
	{
		if (Std.isOfType(e, InterpException))
		{
			var problem:InterpException = cast e;
			var info:Diagnostic = problem.toDiagnostic();
			return where(info) + (problem.kind != null ? message(problem.kind, problem.message) : problem.message);
		}
		if (Std.isOfType(e, ParserException))
		{
			var problem:ParserException = cast e;
			return where(problem.toDiagnostic()) + message(problem.e, hxscript.error.Printer.errorMessage(problem.e));
		}
		var line:Int = interp.currentLine();
		return (line > 0 ? 'línea $line: ' : '') + (Std.isOfType(e, haxe.Exception) ? (e : haxe.Exception).message : Std.string(e));
	}

	function where(info:Diagnostic):String
	{
		var text:String = info.line > 0 ? 'línea ${info.line}: ' : '';
		return info.origin != null && info.origin != origin ? '${info.origin}, $text' : text;
	}

	static function textOf(info:Diagnostic):String
		return (info.origin != null ? '${info.origin}, ' : '') + (info.line > 0 ? 'línea ${info.line}: ' : '') + info.message;

	/** Los errores más comunes, en español. */
	function message(kind:ErrorKind, original:String):String
	{
		return switch (kind)
		{
			case EUnknownVariable(name):
				var near:String = active ? scope.suggest(name) : null;
				'no existe "$name"' + (near != null ? ' (¿quisiste decir "$near"?)' : '');
			case EUnknownType(name): 'no existe la clase "$name"';
			case EUnknownField(object, field): '${hxscript.error.Hint.typeName(object)} no tiene "$field"';
			case ENullAccess(field): 'se usó "$field" de algo que es null';
			case EInvalidOp(op): 'el operador "$op" no se puede usar ahí';
			case EInvalidIterator(what): 'no se puede recorrer $what';
			case EInvalidAccess(field): 'no se puede usar "$field"';
			case EUnexpected(token): 'acá no va "$token"';
			case EUnterminatedString: 'falta cerrar un texto';
			case EUnterminatedComment: 'falta cerrar un comentario';
			case EUnterminatedRegex: 'falta cerrar una expresión regular';
			case EInvalidChar(c): 'acá no va "${String.fromCharCode(c)}"' + (c > 127 ? ' (en Haxe los nombres no pueden tener ñ ni acentos)' : '');
			case EHasNoSuper: 'la clase no hereda de ninguna: no tiene super';
			default: original;
		}
	}
}

/** Las clases de `scripts/classes/` del mod: se cargan la primera vez que un script las usa. */
class FluxHxWorld extends Environment
{
	/** Los errores de la clase que se está cargando. */
	public static var loading:Array<String> = null;

	var files:Map<String, {file:String, time:Float}> = new Map();
	var misses:Map<String, Bool> = new Map();

	/** Un script nuevo: vuelve a mirar si cambiaron los archivos. */
	public function forget():Void
	{
		misses.clear();
		for (path => info in files)
		{
			var file:String = findFile(path);
			if (file == info.file && FluxScopeHooks.fileTime(file) == info.time)
				continue;
			files.remove(path);
			if (modules.exists(path))
				removeModule(modules.get(path));
		}
	}

	static function findFile(path:String):String
	{
		var file:String = path.replace('.', '/');
		for (folder in FluxScopeHooks.classFolders())
			for (extension in ['.hxscript', '.hx'])
				if (FluxScopeHooks.fileExists(folder + file + extension))
					return folder + file + extension;
		return null;
	}

	override public function resolve(path:String):IScriptedType
	{
		var found:IScriptedType = super.resolve(path);
		if (found != null || path == null || misses.exists(path) || files.exists(path))
			return found;
		if (!load(path))
			misses.set(path, true);
		return super.resolve(path);
	}

	/** Carga `scripts/classes/<ruta>.hxscript`. false si no hay un archivo con ese nombre. */
	public function load(path:String):Bool
	{
		if (files.exists(path))
			return true;
		var file:String = findFile(path);
		if (file == null)
			return false;
		files.set(path, {file: file, time: FluxScopeHooks.fileTime(file)});

		var parts:Array<String> = path.split('.');
		var outer:Array<String> = loading;
		var problems:Array<String> = loading = [];
		try
		{
			var module:Module = new Module(FluxScopeHooks.readFile(file), parts.pop(), parts, file);
			(cast module.interp : FluxHxInterp).script = FluxHxScript.moduleScript();
			addModule(module);
			module.init(this);
			module.start(this);
			module.startTypes(this);
		}
		catch (e:Dynamic)
			problems.push('$file: ' + (Std.isOfType(e, haxe.Exception) ? (e : haxe.Exception).message : Std.string(e)));
		loading = outer;
		for (problem in problems)
			@:privateAccess FluxHxScript.moduleScript().error(problem);
		return true;
	}
}

/** El intérprete de hxScript con lo que tiene el juego. */
class FluxHxInterp extends Interp
{
	/** El script de este intérprete (el de las clases y sus objetos se busca con `host`). */
	public var script:FluxHxScript = null;

	/** Cuántas llamadas a código de scripts están corriendo (de todos los `.hxscript`). */
	static var depth:Int = 0;

	override function fillsArguments():Bool
		return depth <= 2; // lo llamó el juego (guarded de la llamada y de la función)

	override public function inherit(from:Interp):Void
		script = (cast from : FluxHxInterp).host();

	/** El script donde está escrito este código. */
	public function host():FluxHxScript
	{
		if (script == null && ownerClass != null && ownerClass.interp != this)
			script = (cast ownerClass.interp : FluxHxInterp).host();
		return script;
	}

	/** Corre código del script. Si nadie espera el resultado (lo llamó un tween, el `update` de un sprite...), el error se avisa y el juego sigue. */
	public function guarded(fn:Void->Dynamic, ?report:Bool = true):Dynamic
	{
		var outermost:Bool = depth == 0;
		depth++;
		try
		{
			var result:Dynamic = fn();
			depth--;
			return result;
		}
		catch (e:Dynamic)
		{
			depth--;
			if (!report || !outermost)
				throw e;
			var owner:FluxHxScript = host();
			if (owner == null || !owner.active)
				owner = FluxHxScript.moduleScript();
			owner.reportCallback(e);
			if (owner.interp != this)
				clean();
			return null;
		}
	}

	override function wrapFunction(f:Dynamic):Dynamic
		return Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic return guarded(function() return Reflect.callMethod(null, f, args)));

	/** Después de un error que nadie atajó: el intérprete queda como nuevo (con sus variables). */
	public function clean():Void
	{
		if (depth > 0)
			return;
		returning = breaking = continuing = false;
		returnValue = null;
		inTry = true;
		resolveFields.resize(0);
		if (ownerClass != null)
			return; // el de un objeto o una clase tiene ahí sus campos
		stack.stack.resize(0);
		frameLocals = null;
		declaredNames.resize(0);
		declaredOld.resize(0);
		if (script != null)
			pushStack(SScript(script.origin)); // para que los errores digan la línea
	}

	public function currentLine():Int
		return position != null ? position.line : 0;

	/** El programa, con las `var` de arriba de todo como variables del script (en hxScript quedan solo para el programa). */
	public function runProgram(program:Expr):Dynamic
	{
		var lines:Array<Expr> = switch (ExprTools.expr(program))
		{
			case EBlock(list): list;
			default: [program];
		};
		var result:Dynamic = null;
		try
		{
			for (line in lines)
			{
				switch (ExprTools.expr(line))
				{
					case EVar(name, type, value, get, set, _) if (get == null && set == null):
						position = line.pos;
						result = value != null ? expr(value, type) : null;
						variables.set(name, result);
					default:
						result = expr(line);
				}
				if (returning)
				{
					returning = false;
					result = returnValue;
					returnValue = null;
					break;
				}
			}
		}
		catch (e:haxe.Exception)
		{
			if (Std.isOfType(e, InterpException))
				throw e;
			pushStack();
			throw new InterpException(stack, e.message);
		}
		return result;
	}

	override public function setDefaults(wipe:Bool = true, includeConfig:Bool = true)
	{
		super.setDefaults(wipe, includeConfig);
		variables.set('trace', Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic {
			var owner:FluxHxScript = host();
			if (owner != null)
				FluxLangScript.printHandler(owner, args.join(', '));
			return null;
		}));
	}

	// ------------------------------------------------------------------
	// Nombres
	// ------------------------------------------------------------------

	override public function resolve(id:String):Dynamic
	{
		if (super.isResolvable(id))
			return super.resolve(id);
		var owner:FluxHxScript = host();
		if (owner != null && owner.active)
		{
			if (owner.interp != this && owner.interp.variables.exists(id)) // en una clase: las variables y funciones de su script
				return owner.interp.variables.get(id);
			var value:Dynamic = owner.scope.find(id);
			if (value != FluxScope.UNKNOWN)
			{
				if (owner.scope.isFixed(id, value))
					variables.set(id, value);
				return value;
			}
		}
		return super.resolve(id); // el error
	}

	override public function isResolvable(id:String):Bool
	{
		if (super.isResolvable(id))
			return true;
		var owner:FluxHxScript = host();
		return owner != null
			&& owner.active
			&& ((owner.interp != this && owner.interp.variables.exists(id)) || owner.scope.find(id) != FluxScope.UNKNOWN);
	}

	override function setVar(name:String, v:Dynamic):Dynamic
	{
		if (super.isResolvable(name))
			return super.setVar(name, v);
		var owner:FluxHxScript = host();
		if (owner != null && owner.active)
		{
			if (owner.interp != this && owner.interp.variables.exists(name))
			{
				owner.interp.variables.set(name, v);
				return v;
			}
			if (owner.scope.assign(name, v))
				return v;
		}
		return super.setVar(name, v);
	}

	override function importPath(path:Array<String>, mode:ImportMode):Void
	{
		if (mode == IAll)
		{
			super.importPath(path, mode);
			return;
		}
		var full:String = path.join('.');
		var name:String = switch (mode)
		{
			case IAsName(alias): alias;
			default: path[path.length - 1];
		};
		// las clases del mod, las que en este engine son otra y las que en Haxe no son clases (FlxColor...)
		if (environment != null)
			environment.resolve(full);
		var replacement:Dynamic = FluxScopeHooks.resolveImport(full);
		if (replacement != null)
		{
			imports.set(name, replacement);
			return;
		}
		try
			super.importPath(path, mode)
		catch (e:InterpException)
			imports.remove(name);
		if (imports.get(name) != null)
			return;
		imports.remove(name);
		var found:Dynamic = FluxScope.findClass(full);
		var owner:FluxHxScript = host();
		if (found == null && owner != null) // FlxTextAlign, FlxAxes...: los tienen los otros lenguajes con su nombre
		{
			var value:Dynamic = owner.scope.find(path[path.length - 1]);
			if (value != FluxScope.UNKNOWN)
				found = value;
		}
		if (found != null)
			imports.set(name, found);
		else if (owner != null)
		{
			FluxScript.onWarning(owner, 'import: no existe "$full" (queda en null)');
			variables.set(name, null);
		}
	}
}
#end
