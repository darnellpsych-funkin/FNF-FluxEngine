package flux.langs.escript;

import flux.langs.escript.EsValues;

/**
 * EScript (el lenguaje de Claudius Jähn, https://github.com/EScript, MIT) para Flux:
 * la máquina de EsVM con lo que espera FluxLangScript.
 *
 * Las funciones que llama el juego (onCreate, onBeatHit...) se buscan en las variables
 * de arriba del archivo (`var onCreate = fn(){...};`) y en GLOBALS
 * (`GLOBALS.onCreate := fn(){...};`).
 */
class EsInterp implements LangEngine
{
	public var vm(default, null):EsVM;

	public var parent:Dynamic;
	public var printHandler:String->Void;
	public var errorHandler:String->Void;
	public var warningHandler:String->Void;

	/** Lee un archivo para load(...)/loadOnce(...): (nombre, archivo que lo pide) -> {file, code} o null. */
	public var loadHandler:(name:String, from:String) -> {file:String, code:String};

	/** Las variables de arriba de los archivos que se ejecutaron. */
	public var exports(default, null):Map<String, Dynamic> = new Map();

	var line:StringBuf = new StringBuf();
	var hasLine:Bool = false;
	var seenWarnings:Map<String, Bool> = new Map();
	var seenCount:Int = 0;

	/** Los nombres de EScript (Type, Math, Object...): setGlobal no los pisa. */
	var builtins:Map<String, Bool> = new Map();

	/** `Haxe`: lo que el juego quería poner con un nombre de EScript (Haxe.Type, Haxe.Math...). */
	var haxeNs:EsNamespace;

	public function new()
	{
		vm = new EsVM();
		vm.outputHandler = output;
		vm.warningHandler = function(msg:String) {
			// cada aviso una sola vez (los de onUpdate saldrían en cada cuadro)
			if (seenWarnings.exists(msg))
				return;
			if (seenCount++ > 500)
			{
				seenWarnings = new Map();
				seenCount = 0;
			}
			seenWarnings.set(msg, true);
			if (warningHandler != null)
				warningHandler(msg);
		};
		vm.loadHandler = function(name:String, from:String) return loadHandler != null ? loadHandler(name, from) : null;
		vm.onCallbackError = function(e:Dynamic) {
			flush();
			if (Std.isOfType(e, EsExit))
				return;
			var err:LangError = toLangError(e);
			if (errorHandler != null)
				errorHandler(err.toString());
			else
				throw err;
		};
		for (k in vm.globals.attrs.keys())
			builtins.set(k, true);
		haxeNs = new EsNamespace(vm.T_NAMESPACE);
		vm.globals.setAttr('Haxe', new EsAttr(haxeNs, flux.langs.escript.EsParser.EsFlag.CONST));
	}

	function output(text:String):Void
	{
		var start:Int = 0;
		while (true)
		{
			var nl:Int = text.indexOf('\n', start);
			if (nl < 0)
				break;
			line.add(text.substring(start, nl));
			emitLine();
			start = nl + 1;
		}
		if (start < text.length)
		{
			line.add(text.substr(start));
			hasLine = true;
		}
	}

	function emitLine():Void
	{
		var s:String = line.toString();
		line = new StringBuf();
		hasLine = false;
		if (printHandler != null)
			printHandler(s);
	}

	/** Lo que quedó escrito sin '\n'. */
	public function flush():Void
		if (hasLine) emitLine();

	public function run(code:String, origin:String):Dynamic
	{
		vm.parent = parent;
		try
		{
			var fn:EsUserFn = vm.compile(code, origin, null, true);
			vm.checkState();
			var frame:EsFrame = new EsFrame(fn, null);
			var result:Dynamic = vm.execute(frame);
			var names:Array<String> = fn.code.locals;
			for (i in 3...names.length)
			{
				var name:String = names[i];
				if (name.length == 0 || name.indexOf(' ') >= 0)
					continue;
				var v:Dynamic = frame.locals[i];
				if (v != null)
					exports.set(name, v);
			}
			if (vm.state == 2)
			{
				// exit
				result = vm.stateValue;
				vm.state = 0;
				vm.stateValue = null;
			}
			else
				vm.checkState();
			flush();
			return result;
		}
		catch (e:Dynamic)
		{
			flush();
			throw toLangError(e, origin);
		}
	}

	/** El texto de un error de EScript (o de Haxe) como LangError. */
	public function toLangError(e:Dynamic, ?file:String):LangError
	{
		if (Std.isOfType(e, LangError))
			return (cast e : LangError);
		if (Std.isOfType(e, EsExit))
			return new LangError('exit', 0, file);
		if (Std.isOfType(e, EsError))
		{
			var er:EsError = cast e;
			if (er.message != null)
				return new LangError(er.message, 0, file);
			var v:Dynamic = er.value;
			if (v != null && Std.isOfType(v, EsException))
			{
				var ex:EsException = cast v;
				return new LangError(ex.message, ex.line > 0 ? ex.line : 0, ex.file != null && ex.file.length > 0 ? ex.file : file);
			}
			return new LangError('Uncaught exception: ' + vm.toStr(v), 0, file);
		}
		if (Std.isOfType(e, haxe.Exception))
			return new LangError((cast e : haxe.Exception).message, 0, file);
		return new LangError(Std.string(e), 0, file);
	}

	public function setGlobal(name:String, value:Dynamic):Void
	{
		// el preset pone Type, Math, Std... de Haxe: los de EScript se quedan y los de Haxe van a Haxe.<nombre>
		if (builtins.exists(name))
		{
			haxeNs.setAttr(name, new EsAttr(value, 0));
			return;
		}
		vm.globals.setAttr(name, new EsAttr(value, 0));
	}

	public function getGlobal(name:String):Dynamic
	{
		if (exports.exists(name))
			return exports.get(name);
		var a:EsAttr = vm.globals.attrs.get(name);
		return a != null ? a.value : null;
	}

	function findFunction(name:String):Dynamic
	{
		var f:Dynamic = exports.get(name);
		if (isCallable(f))
			return f;
		var a:EsAttr = vm.globals.attrs.get(name);
		if (a != null && isCallable(a.value))
			return a.value;
		return null;
	}

	static function isCallable(v:Dynamic):Bool
		return v != null && (Std.isOfType(v, EsUserFn) || Std.isOfType(v, EsNative) || Std.isOfType(v, EsBinder));

	public function hasFunction(name:String):Bool
		return findFunction(name) != null;

	public function callFunction(name:String, args:Array<Dynamic>):Dynamic
	{
		var f:Dynamic = findFunction(name);
		if (f == null)
			return null;
		vm.parent = parent;
		try
		{
			var r:Dynamic = vm.call(f, null, args != null ? args.copy() : []);
			flush();
			return r;
		}
		catch (e:Dynamic)
		{
			flush();
			if (Std.isOfType(e, EsExit))
				return (cast e : EsExit).value;
			throw toLangError(e);
		}
	}

	public function dispose():Void
	{
		flush();
		exports = new Map();
		parent = null;
		vm.parent = null;
	}
}
