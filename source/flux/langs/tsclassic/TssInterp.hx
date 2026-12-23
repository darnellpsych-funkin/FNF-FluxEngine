package flux.langs.tsclassic;

import flux.langs.LangEngine;
import flux.langs.LangError;
import flux.langs.LangHost;
import flux.langs.tsclassic.TssAst;

/** Una variable con su tipo (el valor se convierte al tipo cuando se asigna). */
class TssVar
{
	public var type:String;
	public var value:Dynamic;

	public function new(type:String, value:Dynamic)
	{
		this.type = type;
		this.value = value;
	}
}

/** Un array de TScript (los de array.tsh): de 1, 2 o 3 dimensiones, con int. */
class TssArray
{
	public var dims:Array<Int>;
	public var data:Array<Int>;

	public function new(dims:Array<Int>, data:Array<Int>)
	{
		this.dims = dims;
		this.data = data;
	}

	public function copy():TssArray
		return new TssArray(dims, data.copy());

	public function toString():String
		return '<array ${dims.join('x')}>';
}

/** Un bloque de variables (los `{ }` de una función). */
class TssScope
{
	public var vars:Map<String, TssVar> = new Map<String, TssVar>();
	public var parent:TssScope;

	public function new(parent:TssScope)
		this.parent = parent;

	public function find(name:String):TssVar
	{
		var s:TssScope = this;
		while (s != null)
		{
			var v:TssVar = s.vars.get(name);
			if (v != null)
				return v;
			s = s.parent;
		}
		return null;
	}
}

/** Lo que tira Quit(): el script termina (no es un error). */
class TssQuit
{
	public function new() {}
}

/**
 * El intérprete de TScript clásico, el lenguaje tipo C de Kevery (TScriptVM y
 * TSCompiler, 2004-2005), hecho de cero en Haxe para Flux Engine.
 *
 * Tiene lo de TScript: los tipos int, char, bool, string, object y array; funciones
 * con prototipos, parámetros por referencia (`string& s`) y valores por defecto;
 * variables globales y `::nombre`; if/else, for, while, do-while, break, continue,
 * goto y etiquetas; `#include` y `#define`; los métodos de string (Append, Mid, Find,
 * Replace...) y las funciones del sistema (DisplayString, Random, Quit, IntToString,
 * StringToInt, NewArray1D...). Las reglas raras de TScript también: `x++` es igual a
 * `++x`, y `b = -1 + b = a + b` asigna a la variable de justo antes del `=`.
 *
 * Para el juego: `float` (y `double`), `obj.campo` y `obj.metodo(...)` en los objetos
 * de Haxe, las clases de Haxe se llaman como funciones, y el nombre de una función del
 * script sirve como callback para Haxe.
 */
class TssInterp implements LangEngine
{
	public static inline var MAX_DEPTH:Int = 300;

	static inline var NORMAL:Int = 0;
	static inline var BREAK:Int = 1;
	static inline var CONTINUE:Int = 2;
	static inline var RETURN:Int = 3;
	static inline var GOTO:Int = 4;

	public var parent:Dynamic = null;
	public var printHandler:String->Void = null;
	public var errorHandler:String->Void = null;
	public var warningHandler:String->Void = null;

	/** `#include "archivo"`: devuelve el código (o null). */
	public var includeHandler:String->String = null;

	public var functions(default, null):Map<String, TssFunc> = new Map<String, TssFunc>();
	public var globals(default, null):Map<String, TssVar> = new Map<String, TssVar>();

	/** Las funciones del sistema (DisplayString, Random, los arrays...). */
	public var natives(default, null):Map<String, Array<Dynamic>->Dynamic> = new Map<String, Array<Dynamic>->Dynamic>();

	/** Después de Quit() el script ya no hace nada. */
	public var terminated(default, null):Bool = false;

	var returnValue:Dynamic = null;
	var gotoLabel:String = null;
	var depth:Int = 0;
	var file:String = null;
	var warned:Map<String, Bool> = new Map<String, Bool>();
	var parentFields:Map<String, Bool> = new Map<String, Bool>();
	var parentFieldsOf:Dynamic = null;

	public function new()
	{
		TssLib.install(this);
	}

	// ------------------------------------------------------------------
	// LangEngine
	// ------------------------------------------------------------------

	public function run(code:String, origin:String):Dynamic
	{
		if (terminated)
			return null;
		file = origin;
		var program:Array<TssGlobal> = new TssParser(code, origin, includeHandler).parseProgram();
		var definesMain:Bool = false;
		// las funciones se pueden usar antes de su línea (también en los valores de las globales)
		for (item in program)
			switch (item)
			{
				case GFunc(fn):
					var old:TssFunc = functions.get(fn.name);
					if (fn.body != null)
					{
						if (old != null && old.body != null && old.file == fn.file && old.line != fn.line)
							throw new LangError('La función ${fn.name} ya está definida', fn.line, fn.file);
						functions.set(fn.name, fn);
						if (fn.name == 'main')
							definesMain = true;
					}
					else if (old == null)
						functions.set(fn.name, fn);
				default:
			}
		var savedDepth:Int = depth;
		try
		{
			var root:TssScope = new TssScope(null);
			for (item in program)
				switch (item)
				{
					case GVar(decl):
						declareGlobal(decl, root);
					default:
				}
			if (definesMain)
				invoke(functions.get('main'), [], null, 0);
		}
		catch (q:TssQuit)
		{
			depth = savedDepth;
			terminated = true;
		}
		catch (e:Dynamic)
		{
			depth = savedDepth;
			throw e;
		}
		return null;
	}

	public function setGlobal(name:String, value:Dynamic):Void
		globals.set(name, new TssVar('object', value));

	public function getGlobal(name:String):Dynamic
	{
		var v:TssVar = globals.get(name);
		return v != null ? v.value : null;
	}

	public function hasFunction(name:String):Bool
	{
		if (terminated)
			return false;
		var fn:TssFunc = functions.get(name);
		return fn != null && fn.body != null;
	}

	public function callFunction(name:String, args:Array<Dynamic>):Dynamic
	{
		if (terminated)
			return null;
		var fn:TssFunc = functions.get(name);
		if (fn == null || fn.body == null)
			return null;
		var savedDepth:Int = depth;
		try
		{
			// lo que manda el juego: los de más se ignoran y los que faltan son 0/""/null
			var values:Array<Dynamic> = [];
			for (i in 0...fn.params.length)
			{
				if (i < args.length)
					values.push(args[i]);
				else if (fn.params[i].def != null)
					break;
				else
					values.push(null);
			}
			return toHost(invoke(fn, values, null, 0));
		}
		catch (q:TssQuit)
		{
			depth = savedDepth;
			terminated = true;
		}
		catch (e:Dynamic)
		{
			depth = savedDepth;
			throw e;
		}
		return null;
	}

	public function dispose():Void
	{
		terminated = true;
		functions = new Map<String, TssFunc>();
		globals = new Map<String, TssVar>();
		parent = null;
	}

	// ------------------------------------------------------------------
	// errores
	// ------------------------------------------------------------------

	public function fail(message:String, line:Int):Dynamic
		throw new LangError(message, line, file);

	public function print(text:String):Void
	{
		if (printHandler != null)
			printHandler(text);
		else
			trace(text);
	}

	public function warnOnce(key:String, message:String):Void
	{
		if (warned.exists(key))
			return;
		warned.set(key, true);
		if (warningHandler != null)
			warningHandler(message);
		else
			trace(message);
	}

	/** Quit(): termina el script. */
	public function quit():Dynamic
		throw new TssQuit();

	function report(e:Dynamic):Void
	{
		var text:String = LangError.text(e);
		if (errorHandler != null)
			errorHandler(text);
		else
			trace(text);
	}

	// ------------------------------------------------------------------
	// variables
	// ------------------------------------------------------------------

	function declareGlobal(decl:TssStmt, root:TssScope):Void
	{
		switch (decl.s)
		{
			case SDecl(type, names, inits):
				for (i in 0...names.length)
				{
					var value:Dynamic = inits[i] != null ? eval(inits[i], root) : defaultValue(type);
					globals.set(names[i], new TssVar(type, convert(type, value, decl.line)));
				}
			default:
		}
	}

	function parentHas(name:String):Bool
	{
		if (parent == null)
			return false;
		if (parentFieldsOf != parent)
		{
			parentFieldsOf = parent;
			parentFields = new Map<String, Bool>();
			for (field in flux.scripting.FluxFields.fieldsOf(parent))
				parentFields.set(field, true);
		}
		return parentFields.exists(name);
	}

	/** La variable `name` (local, global o null). */
	inline function findVar(scope:TssScope, name:String):TssVar
	{
		var v:TssVar = scope != null ? scope.find(name) : null;
		return v != null ? v : globals.get(name);
	}

	function readName(scope:TssScope, name:String, line:Int):Dynamic
	{
		var v:TssVar = findVar(scope, name);
		if (v != null)
			return v.value;
		switch (name)
		{
			case 'NULL':
				return null;
			case 'INVALID_OBJ':
				return null;
			default:
		}
		if (parentHas(name))
			return flux.scripting.FluxFields.get(parent, name);
		var fn:TssFunc = functions.get(name);
		if (fn != null && fn.body != null)
			return functionValue(name);
		return fail('"$name" no está declarado', line);
	}

	/** Una función del script como función de Haxe (para callbacks: FlxTimer, tweens...). */
	function functionValue(name:String):Dynamic
	{
		var me:TssInterp = this;
		return Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic return me.callFromHost(name, args));
	}

	public function callFromHost(name:String, args:Array<Dynamic>):Dynamic
	{
		if (terminated)
			return null;
		var savedDepth:Int = depth;
		try
		{
			return callFunction(name, args);
		}
		catch (e:Dynamic)
		{
			depth = savedDepth;
			report(e);
		}
		return null;
	}

	public static function defaultValue(type:String):Dynamic
	{
		return switch (type)
		{
			case 'int' | 'char': 0;
			case 'float': 0.0;
			case 'bool': false;
			case 'string': '';
			default: null;
		}
	}

	// ------------------------------------------------------------------
	// tipos
	// ------------------------------------------------------------------

	public static inline function isInt(v:Dynamic):Bool
		return v != null && Type.typeof(v) == TInt;

	public static inline function isFloat(v:Dynamic):Bool
		return v != null && Type.typeof(v) == TFloat;

	public static inline function isBool(v:Dynamic):Bool
		return v != null && Std.isOfType(v, Bool);

	/** int, char, float o bool (los bool cuentan como 1 y 0, como en C). */
	public static inline function isNumeric(v:Dynamic):Bool
		return isInt(v) || isFloat(v) || isBool(v);

	public function convert(type:String, v:Dynamic, line:Int):Dynamic
	{
		switch (type)
		{
			case 'int' | 'char':
				return toInt(v, line);
			case 'float':
				if (v == null)
					return 0.0;
				if (isBool(v))
					return (v : Bool) ? 1.0 : 0.0;
				if (isInt(v) || isFloat(v))
					return (v : Float) * 1.0;
				return fail('No se puede convertir ${typeName(v)} a float', line);
			case 'bool':
				return truthy(v);
			case 'string':
				return toStr(v);
			case 'array':
				if (v != null && !Std.isOfType(v, TssArray))
					fail('No se puede convertir ${typeName(v)} a array (usa NewArray1D...)', line);
				return v;
			default:
				return v;
		}
	}

	public function toInt(v:Dynamic, line:Int):Int
	{
		if (v == null)
			return 0;
		if (isBool(v))
			return (v : Bool) ? 1 : 0;
		if (isInt(v))
			return v;
		if (isFloat(v))
		{
			var f:Float = v;
			return Std.int(f);
		}
		return fail('No se puede convertir ${typeName(v)} a int (para un string usa StringToInt)', line);
	}

	public static function truthy(v:Dynamic):Bool
	{
		if (v == null)
			return false;
		if (isBool(v))
			return v;
		if (isInt(v) || isFloat(v))
			return (v : Float) != 0;
		if (Std.isOfType(v, String))
			return (v : String).length > 0;
		return true;
	}

	public static function toStr(v:Dynamic):String
	{
		if (v == null)
			return '';
		if (Std.isOfType(v, String))
			return v;
		if (isBool(v))
			return (v : Bool) ? 'true' : 'false';
		if (isFloat(v))
		{
			var f:Float = v;
			if (f == Math.ffloor(f) && Math.abs(f) < 1e15)
				return haxe.Int64.toStr(haxe.Int64.fromFloat(f));
			return Std.string(f);
		}
		return Std.string(v);
	}

	public function typeName(v:Dynamic):String
	{
		if (v == null)
			return 'NULL';
		if (isBool(v))
			return 'bool';
		if (isInt(v))
			return 'int';
		if (isFloat(v))
			return 'float';
		if (Std.isOfType(v, String))
			return 'string';
		if (Std.isOfType(v, TssArray))
			return 'array';
		return LangHost.typeName(v);
	}

	// ------------------------------------------------------------------
	// funciones
	// ------------------------------------------------------------------

	/** Llama a una función del script. `argExprs` son las expresiones (para los parámetros por referencia). */
	function invoke(fn:TssFunc, values:Array<Dynamic>, refs:Array<TssVar>, line:Int):Dynamic
	{
		if (fn.body == null)
			fail('La función ${fn.name} está declarada pero no tiene cuerpo', line);
		if (values.length > fn.params.length)
			fail('${fn.name} recibe ${fn.params.length} argumento(s) y le pasaron ${values.length}', line);
		if (depth >= MAX_DEPTH)
			fail('Demasiadas llamadas una dentro de otra (¿una función que se llama a sí misma sin parar?)', line);
		var frame:TssScope = new TssScope(null);
		for (i in 0...fn.params.length)
		{
			var p:TssParam = fn.params[i];
			if (i < values.length)
			{
				if (p.byRef && refs != null && refs[i] != null && refs[i].type == p.type)
				{
					frame.vars.set(p.name, refs[i]); // por referencia: la misma variable
					continue;
				}
				frame.vars.set(p.name, new TssVar(p.type, convert(p.type, values[i], line)));
			}
			else if (p.def != null)
				frame.vars.set(p.name, new TssVar(p.type, convert(p.type, eval(p.def, null), line)));
			else
				fail('A ${fn.name} le falta el argumento "${p.name}"', line);
		}
		var savedFile:String = file;
		file = fn.file;
		depth++;
		var result:Int;
		try
		{
			result = execBlock(fn.body, frame);
		}
		catch (e:Dynamic)
		{
			depth--;
			file = savedFile;
			throw e;
		}
		depth--;
		file = savedFile;
		if (result == GOTO)
			throw new LangError('No existe la etiqueta "$gotoLabel" en ${fn.name}', fn.line, fn.file);
		var value:Dynamic = null;
		if (result == RETURN)
		{
			value = returnValue;
			returnValue = null;
		}
		return fn.type == 'void' ? null : convert(fn.type, value, line);
	}

	function evalCall(name:String, args:Array<TssExpr>, scope:TssScope, line:Int):Dynamic
	{
		var fn:TssFunc = functions.get(name);
		if (fn != null && (fn.body != null || !natives.exists(name)))
		{
			var values:Array<Dynamic> = [];
			var refs:Array<TssVar> = [];
			for (i in 0...args.length)
			{
				values.push(eval(args[i], scope));
				refs.push(i < fn.params.length && fn.params[i].byRef ? refOf(args[i], scope) : null);
			}
			return invoke(fn, values, refs, line);
		}
		var native:Array<Dynamic>->Dynamic = natives.get(name);
		if (native != null)
		{
			var values:Array<Dynamic> = [for (a in args) eval(a, scope)];
			try
			{
				return native(values);
			}
			catch (e:String)
			{
				return fail(e, line);
			}
		}
		// algo de Haxe: una función del preset (debugPrint...) o una clase (FlxSprite)
		var target:Dynamic = null;
		var v:TssVar = findVar(scope, name);
		if (v != null)
			target = v.value;
		else if (parentHas(name))
			target = flux.scripting.FluxFields.get(parent, name);
		if (target != null && LangHost.isCallable(target))
			return callHost(function() return LangHost.call(target, [for (a in args) toHost(eval(a, scope))]), line);
		return fail('La función "$name" no existe', line);
	}

	/** La variable de una expresión (para los parámetros por referencia), o null. */
	function refOf(e:TssExpr, scope:TssScope):TssVar
	{
		return switch (e.e)
		{
			case EVar(name): findVar(scope, name);
			case EGlobal(name): globals.get(name);
			default: null;
		}
	}

	function callHost(call:Void->Dynamic, line:Int):Dynamic
	{
		try
		{
			return call();
		}
		catch (e:LangError)
		{
			throw e;
		}
		catch (e:TssQuit)
		{
			throw e;
		}
		catch (e:Dynamic)
		{
			return fail(LangError.text(e), line);
		}
	}

	/** Un valor para Haxe (los arrays de TScript son listas de Haxe). */
	public function toHost(v:Dynamic):Dynamic
	{
		if (v != null && Std.isOfType(v, TssArray))
			return (cast v : TssArray).data.copy();
		return v;
	}

	// ------------------------------------------------------------------
	// instrucciones
	// ------------------------------------------------------------------

	function execBlock(body:Array<TssStmt>, scope:TssScope):Int
	{
		var i:Int = 0;
		while (i < body.length)
		{
			var result:Int = exec(body[i], scope);
			if (result == GOTO)
			{
				var target:Int = labelIndex(body, gotoLabel);
				if (target >= 0)
				{
					gotoLabel = null;
					i = target + 1;
					continue;
				}
				return GOTO;
			}
			if (result != NORMAL)
				return result;
			i++;
		}
		return NORMAL;
	}

	static function labelIndex(body:Array<TssStmt>, label:String):Int
	{
		for (i in 0...body.length)
			switch (body[i].s)
			{
				case SLabel(name) if (name == label):
					return i;
				default:
			}
		return -1;
	}

	function exec(st:TssStmt, scope:TssScope):Int
	{
		switch (st.s)
		{
			case SDecl(type, names, inits):
				for (i in 0...names.length)
				{
					var value:Dynamic = inits[i] != null ? eval(inits[i], scope) : defaultValue(type);
					scope.vars.set(names[i], new TssVar(type, convert(type, value, st.line)));
				}
			case SExpr(e):
				eval(e, scope);
			case SBlock(body):
				return execBlock(body, new TssScope(scope));
			case SIf(cond, then, otherwise):
				if (truthy(eval(cond, scope)))
					return execBody(then, scope);
				else if (otherwise != null)
					return execBody(otherwise, scope);
			case SWhile(cond, body):
				while (truthy(eval(cond, scope)))
				{
					var result:Int = execBody(body, scope);
					if (result == BREAK)
						break;
					if (result == RETURN || result == GOTO)
						return result;
				}
			case SDoWhile(body, cond):
				while (true)
				{
					var result:Int = execBody(body, scope);
					if (result == BREAK)
						break;
					if (result == RETURN || result == GOTO)
						return result;
					if (!truthy(eval(cond, scope)))
						break;
				}
			case SFor(init, cond, step, body):
				var loopScope:TssScope = new TssScope(scope);
				for (s in init)
					exec(s, loopScope);
				while (cond == null || truthy(eval(cond, loopScope)))
				{
					var result:Int = execBody(body, loopScope);
					if (result == BREAK)
						break;
					if (result == RETURN || result == GOTO)
						return result;
					for (e in step)
						eval(e, loopScope);
				}
			case SBreak:
				return BREAK;
			case SContinue:
				return CONTINUE;
			case SReturn(value):
				returnValue = value != null ? eval(value, scope) : null;
				return RETURN;
			case SGoto(label):
				gotoLabel = label;
				return GOTO;
			case SLabel(_) | SEmpty:
		}
		return NORMAL;
	}

	/** El cuerpo de un if/for/while: una declaración suelta tiene su propio bloque. */
	inline function execBody(st:TssStmt, scope:TssScope):Int
	{
		return switch (st.s)
		{
			case SDecl(_, _, _): exec(st, new TssScope(scope));
			default: exec(st, scope);
		}
	}

	// ------------------------------------------------------------------
	// expresiones
	// ------------------------------------------------------------------

	/** El valor de una expresión. */
	public function eval(e:TssExpr, scope:TssScope):Dynamic
	{
		var v:Dynamic = evalRaw(e, scope);
		return Std.isOfType(v, TssVar) ? (cast v : TssVar).value : v;
	}

	/**
	 * Como eval, pero `++x` devuelve la variable misma y no su valor (así lo hace TScript:
	 * en `++b + ++b` se suman las dos después de los dos ++).
	 */
	function evalRaw(e:TssExpr, scope:TssScope):Dynamic
	{
		switch (e.e)
		{
			case EInt(v):
				return v;
			case EFloat(v):
				return v;
			case EChar(c):
				return c;
			case EStr(s):
				return s;
			case EBool(b):
				return b;
			case EVar(name):
				return readName(scope, name, e.line);
			case EGlobal(name):
				var v:TssVar = globals.get(name);
				if (v == null)
					fail('No existe la variable global "$name"', e.line);
				return v.value;
			case EMember(target, name):
				var obj:Dynamic = eval(target, scope);
				if (obj == null)
					fail('No se puede leer "$name" de NULL', e.line);
				if (Std.isOfType(obj, String) || isNumeric(obj) || Std.isOfType(obj, TssArray))
					fail('${typeName(obj)} no tiene "$name"', e.line);
				return callHost(function() return LangHost.getField(obj, name), e.line);
			case ECall(name, args):
				return evalCall(name, args, scope, e.line);
			case EMethod(target, name, args):
				return evalMethod(target, name, args, scope, e.line);
			case EAssign(target, op, value):
				return assign(target, op, value, scope, e.line);
			case EUnop(op, value):
				var v:Dynamic = eval(value, scope);
				switch (op)
				{
					case '!':
						return !truthy(v);
					case '-':
						if (isFloat(v))
							return -(v : Float);
						if (isNumeric(v))
							return -toInt(v, e.line);
						return fail('"-" necesita un número, y recibió ${typeName(v)}', e.line);
					default:
						if (!isNumeric(v))
							fail('"+" necesita un número, y recibió ${typeName(v)}', e.line);
						return isBool(v) ? toInt(v, e.line) : v;
				}
			case EIncDec(target, delta):
				return incDec(target, delta, scope, e.line);
			case EBinop('&&', left, right):
				return truthy(eval(left, scope)) && truthy(eval(right, scope));
			case EBinop('||', left, right):
				return truthy(eval(left, scope)) || truthy(eval(right, scope));
			case EBinop(op, left, right):
				var a:Dynamic = evalRaw(left, scope);
				var b:Dynamic = evalRaw(right, scope);
				if (Std.isOfType(a, TssVar))
					a = (cast a : TssVar).value;
				if (Std.isOfType(b, TssVar))
					b = (cast b : TssVar).value;
				return binop(op, a, b, e.line);
		}
	}

	function incDec(target:TssExpr, delta:Int, scope:TssScope, line:Int):Dynamic
	{
		switch (target.e)
		{
			case EVar(name) | EGlobal(name):
				var v:TssVar = target.e.match(EGlobal(_)) ? globals.get(name) : findVar(scope, name);
				if (v == null)
				{
					if (parentHas(name))
					{
						var value:Dynamic = binop('+', flux.scripting.FluxFields.get(parent, name), delta, line);
						flux.scripting.FluxFields.set(parent, name, value);
						return value;
					}
					fail('"$name" no está declarado', line);
				}
				v.value = convert(v.type, binop('+', v.value, delta, line), line);
				return v;
			case EMember(objExpr, name):
				var obj:Dynamic = eval(objExpr, scope);
				var value:Dynamic = binop('+', callHost(function() return LangHost.getField(obj, name), line), delta, line);
				callHost(function() {
					LangHost.setField(obj, name, value);
					return null;
				}, line);
				return value;
			default:
				return fail('Esto no es una variable', line);
		}
	}

	function assign(target:TssExpr, op:String, valueExpr:TssExpr, scope:TssScope, line:Int):Dynamic
	{
		switch (target.e)
		{
			case EVar(name) | EGlobal(name):
				var v:TssVar = target.e.match(EGlobal(_)) ? globals.get(name) : findVar(scope, name);
				var value:Dynamic = eval(valueExpr, scope);
				if (v == null)
				{
					if (parentHas(name))
					{
						if (op != '=')
							value = compound(op, flux.scripting.FluxFields.get(parent, name), value, line);
						flux.scripting.FluxFields.set(parent, name, value);
						return value;
					}
					fail('"$name" no está declarado', line);
				}
				if (op != '=')
					value = compound(op, v.value, value, line);
				v.value = convert(v.type, value, line);
				return v.value;
			case EMember(objExpr, name):
				var obj:Dynamic = eval(objExpr, scope);
				var value:Dynamic = eval(valueExpr, scope);
				if (op != '=')
					value = compound(op, callHost(function() return LangHost.getField(obj, name), line), value, line);
				var hostValue:Dynamic = toHost(value);
				callHost(function() {
					LangHost.setField(obj, name, hostValue);
					return null;
				}, line);
				return value;
			default:
				return fail('Esto no es una variable', line);
		}
	}

	function compound(op:String, current:Dynamic, value:Dynamic, line:Int):Dynamic
	{
		return switch (op)
		{
			case '&=':
				isBool(current) || isBool(value) ? (truthy(current) && truthy(value)) : (toInt(current, line) & toInt(value, line));
			case '|=':
				isBool(current) || isBool(value) ? (truthy(current) || truthy(value)) : (toInt(current, line) | toInt(value, line));
			default:
				binop(op.substr(0, op.length - 1), current, value, line);
		}
	}

	public function binop(op:String, a:Dynamic, b:Dynamic, line:Int):Dynamic
	{
		switch (op)
		{
			case '+':
				if (Std.isOfType(a, String) || Std.isOfType(b, String))
					return toStr(a) + toStr(b);
			case '==':
				return equals(a, b);
			case '!=':
				return !equals(a, b);
			default:
		}
		if (op == '<' || op == '<=' || op == '>' || op == '>=')
		{
			if (Std.isOfType(a, String) && Std.isOfType(b, String))
			{
				var x:String = a;
				var y:String = b;
				var c:Int = x < y ? -1 : (x > y ? 1 : 0);
				return op == '<' ? c < 0 : (op == '<=' ? c <= 0 : (op == '>' ? c > 0 : c >= 0));
			}
		}
		if (!isNumeric(a) || !isNumeric(b))
			return fail('No se puede usar "$op" con ${typeName(a)} y ${typeName(b)}', line);
		if (isFloat(a) || isFloat(b))
		{
			var x:Float = isBool(a) ? ((a : Bool) ? 1 : 0) : a;
			var y:Float = isBool(b) ? ((b : Bool) ? 1 : 0) : b;
			return switch (op)
			{
				case '+': x + y;
				case '-': x - y;
				case '*': x * y;
				case '/': x / y;
				case '%': x % y;
				case '<': x < y;
				case '<=': x <= y;
				case '>': x > y;
				case '>=': x >= y;
				default: fail('Operador desconocido: $op', line);
			}
		}
		var x:Int = toInt(a, line);
		var y:Int = toInt(b, line);
		return switch (op)
		{
			case '+': x + y;
			case '-': x - y;
			case '*': x * y;
			case '/':
				if (y == 0)
					fail('División por cero', line);
				Std.int(x / y);
			case '%':
				if (y == 0)
					fail('Módulo por cero', line);
				x % y;
			case '<': x < y;
			case '<=': x <= y;
			case '>': x > y;
			case '>=': x >= y;
			default: fail('Operador desconocido: $op', line);
		}
	}

	public function equals(a:Dynamic, b:Dynamic):Bool
	{
		if (Std.isOfType(a, String) || Std.isOfType(b, String))
		{
			if ((a == null || Std.isOfType(a, String)) && (b == null || Std.isOfType(b, String)))
				return toStr(a) == toStr(b);
			return false;
		}
		if (isNumeric(a) && isNumeric(b))
		{
			var x:Float = isBool(a) ? ((a : Bool) ? 1 : 0) : a;
			var y:Float = isBool(b) ? ((b : Bool) ? 1 : 0) : b;
			return x == y;
		}
		if (Std.isOfType(a, TssArray) && Std.isOfType(b, TssArray))
		{
			var x:TssArray = cast a;
			var y:TssArray = cast b;
			return x.dims.join(',') == y.dims.join(',') && x.data.join(',') == y.data.join(',');
		}
		return a == b;
	}

	/** `texto.Metodo(...)` (los de string.tsh) u `objeto.metodo(...)` (Haxe). */
	function evalMethod(target:TssExpr, name:String, argExprs:Array<TssExpr>, scope:TssScope, line:Int):Dynamic
	{
		var receiver:Dynamic = eval(target, scope);
		var args:Array<Dynamic> = [for (a in argExprs) eval(a, scope)];
		if (receiver == null)
		{
			// un string vacío también es un string
			var v:TssVar = refOf(target, scope);
			if (v != null && v.type == 'string')
				receiver = '';
			else
				return fail('No se puede llamar a "$name" de NULL', line);
		}
		if (Std.isOfType(receiver, String))
		{
			var result:{value:String, result:Dynamic} = TssLib.stringMethod(this, cast receiver, name, args, line);
			if (result.value != null)
			{
				// los métodos que cambian el texto (Append, MakeUpper...) lo guardan en la variable
				switch (target.e)
				{
					case EVar(_) | EGlobal(_):
						var v:TssVar = refOf(target, scope);
						if (v != null)
							v.value = convert(v.type, result.value, line);
						else
							assign(target, '=', {e: EStr(result.value), line: line}, scope, line);
					case EMember(objExpr, field):
						var obj:Dynamic = eval(objExpr, scope);
						var value:String = result.value;
						callHost(function() {
							LangHost.setField(obj, field, value);
							return null;
						}, line);
					default:
				}
			}
			return result.result;
		}
		if (isNumeric(receiver) || Std.isOfType(receiver, TssArray))
			return fail('${typeName(receiver)} no tiene la función "$name"', line);
		var hostArgs:Array<Dynamic> = [for (a in args) toHost(a)];
		return callHost(function() return LangHost.callMember(receiver, name, hostArgs), line);
	}
}
