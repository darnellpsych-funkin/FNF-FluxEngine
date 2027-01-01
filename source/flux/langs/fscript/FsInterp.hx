package flux.langs.fscript;

import flux.langs.LangEngine;
import flux.langs.LangError;
import flux.langs.LangHost;
import flux.langs.fscript.FsAst;
import flux.langs.fscript.FsValues;

/**
 * El intérprete de FScript (https://github.com/FScriptLang/FScript, de Magnus Opera, MIT),
 * hecho de cero en Haxe para Flux siguiendo su evaluador (src/FScript.Language/Eval.fs).
 *
 * No hace la inferencia de tipos de FScript: los errores de tipo salen al correr. Las
 * llamadas en posición de cola no crecen la pila (las funciones `let rec loop` sirven
 * para listas largas).
 *
 * Para el juego: los objetos de Haxe se usan con `.` (`game.boyfriend.x`), las funciones
 * y clases de Haxe se llaman con una tupla como en F# (`FlxSprite(10.0, 20.0)`,
 * `game.add sprite`), y los records, listas y funciones se convierten solos.
 */
class FsInterp implements LangEngine
{
	public var parent:Dynamic;
	public var printHandler:String->Void;
	public var errorHandler:String->Void;
	public var warningHandler:String->Void;

	/** Lee el archivo de un `import "x.fss" as X`: (ruta, archivo que lo importa) -> {file, code}, o null. */
	public var importHandler:(path:String, from:String) -> {file:String, code:String};

	/** Cuánta pila de C++ pueden usar las llamadas que no son de cola antes de cortar con un error. */
	public static inline var MAX_STACK:Float = 384 * 1024;

	/** Sin poder medir la pila (al probar fuera de C++): cuántas llamadas una adentro de otra. */
	public static inline var MAX_DEPTH:Int = 100;

	var stackBase:Float = 0;

	/** La biblioteca (List.map...) y lo que pone el juego (game, FlxG, debugPrint...). */
	public var base(default, null):Map<String, Dynamic> = new Map();

	public var baseTypes(default, null):Map<String, FsTypeDef> = new Map();

	/** El archivo principal. */
	public var main(default, null):FsModule;

	var modules:Map<String, FsModule> = new Map();
	var loading:Array<String> = [];
	var depth:Int = 0;
	var warned:Map<String, Bool> = new Map();

	var parentFields:Map<String, Bool>;
	var parentFieldsOf:Dynamic;

	public function new()
	{
		main = new FsModule('script.fss');
		FsLib.install(this);
	}

	// ---------- LangEngine ----------

	public function run(code:String, origin:String):Dynamic
		return toHost(runValue(code, origin));

	/** Como run, pero devuelve el último valor como valor de FScript. */
	public function runValue(code:String, origin:String):Dynamic
	{
		var saved:Int = depth;
		try
		{
			main.file = origin;
			FsLib.setScriptName(this, origin);
			var result:Dynamic = runStatements(main, FsParser.parse(code, origin));
			depth = saved;
			return result;
		}
		catch (e:LangError)
		{
			depth = saved;
			throw e.withFile(origin);
		}
		catch (e:Dynamic)
		{
			depth = saved;
			throw new LangError(LangError.text(e), 0, origin);
		}
	}

	public function setGlobal(name:String, value:Dynamic):Void
		base.set(name, value);

	public function getGlobal(name:String):Dynamic
	{
		if (main.globals.exists(name))
			return toHost(main.globals.get(name));
		return base.get(name);
	}

	public function hasFunction(name:String):Bool
	{
		var v:Dynamic = main.globals.get(name);
		return v != null && (Std.isOfType(v, FsClosure) || Std.isOfType(v, FsNative) || Std.isOfType(v, FsCtor));
	}

	public function callFunction(name:String, args:Array<Dynamic>):Dynamic
	{
		var fn:Dynamic = main.globals.exists(name) ? main.globals.get(name) : base.get(name);
		if (fn == null)
			return null;
		var saved:Int = depth;
		try
		{
			var result:Dynamic = toHost(callValue(fn, args));
			depth = saved;
			return result;
		}
		catch (e:LangError)
		{
			depth = saved;
			throw e.withFile(main.file);
		}
	}

	public function dispose():Void
	{
		main = new FsModule(main.file);
		modules = new Map();
		parent = null;
		parentFieldsOf = null;
	}

	// ---------- mensajes ----------

	public function print(text:String):Void
	{
		if (printHandler != null)
			printHandler(text);
	}

	public function warnOnce(key:String, message:String):Void
	{
		if (warned.exists(key))
			return;
		warned.set(key, true);
		if (warningHandler != null)
			warningHandler(message);
	}

	inline function fail(message:String, line:Int):LangError
		return new LangError(message, line);

	// ---------- los archivos ----------

	function runStatements(mod:FsModule, stmts:Array<FsStmt>):Dynamic
	{
		// los tipos primero: sus casos se pueden usar desde cualquier parte del archivo
		for (s in stmts)
			switch (s)
			{
				case SType(def):
					registerType(mod, def);
				default:
			}
		var last:Dynamic = FsUnit.UNIT;
		for (s in stmts)
		{
			switch (s)
			{
				case SType(_):
				case SImport(alias, path, line):
					importModule(mod, alias, path, line);
				case SLet(name, value, isRec, mutable, line):
					var v:Dynamic = isRec ? closureOf(value, mod.root, line) : eval(value, mod.root, false);
					mod.globals.set(name, v);
					if (mutable)
						mod.mutables.set(name, true);
					else
						mod.mutables.remove(name);
				case SLetPattern(pattern, value, line):
					var v:Dynamic = eval(value, mod.root, false);
					var env:FsEnv = matchPattern(pattern, v, mod.root);
					if (env == null)
						throw fail('El valor no coincide con el patrón del let: ' + FsLib.show(v), line);
					var seen:Map<String, Bool> = new Map();
					while (env.name != null)
					{
						if (!seen.exists(env.name))
						{
							seen.set(env.name, true);
							mod.globals.set(env.name, env.value);
							mod.mutables.remove(env.name);
						}
						env = env.next;
					}
				case SLetRecGroup(bindings, line):
					for (b in bindings)
						mod.globals.set(b.name, closureOf(b.value, mod.root, b.line));
				case SBackendImport(name, line):
					mod.globals.set(name, new FsNative(name, 1, function(_):Dynamic {
						throw '"$name" es un [<Import>] de los backends de .NET: no se puede correr en SKEngine';
					}, []));
				case SExpr(e):
					last = eval(e, mod.root, false);
			}
		}
		return last;
	}

	function registerType(mod:FsModule, def:FsTypeDef):Void
	{
		mod.types.set(def.name, def);
		for (c in def.cases)
		{
			var value:Dynamic = c.payload == null ? new FsUnion(def.name, c.name, null, false) : new FsCtor(def.name, c.name);
			mod.globals.set(c.name, value);
			mod.globals.set(def.name + '.' + c.name, value);
		}
	}

	function importModule(mod:FsModule, alias:String, path:String, line:Int):Void
	{
		if (!StringTools.endsWith(path.toLowerCase(), '.fss'))
			throw fail('Los import son de archivos .fss: "$path"', line);
		var found = importHandler != null ? importHandler(path, mod.file) : null;
		if (found == null)
			throw fail('No se encontró el archivo del import: "$path"', line);
		var child:FsModule = modules.get(found.file);
		if (child == null)
		{
			if (loading.contains(found.file) || found.file == main.file)
				throw fail('Import circular: "$path" se importa a sí mismo', line);
			loading.push(found.file);
			child = new FsModule(found.file);
			try
			{
				runStatements(child, FsParser.parse(found.code, found.file));
			}
			catch (e:LangError)
			{
				loading.pop();
				throw e.withFile(found.file);
			}
			loading.pop();
			modules.set(found.file, child);
		}
		// lo del archivo con el nombre de adelante: Common.describe, Common.Shape.Circle...
		for (name => value in child.globals)
			mod.globals.set(alias + '.' + name, value);
		for (name => def in child.types)
			mod.types.set(alias + '.' + name, def);
	}

	// ---------- variables ----------

	static function moduleOf(env:FsEnv):FsModule
	{
		var e:FsEnv = env;
		while (e.name != null)
			e = e.next;
		return e.module;
	}

	static function isLocal(env:FsEnv, name:String):Bool
	{
		var e:FsEnv = env;
		while (e.name != null)
		{
			if (e.name == name)
				return true;
			e = e.next;
		}
		return false;
	}

	function lookup(env:FsEnv, name:String, line:Int):Dynamic
	{
		var e:FsEnv = env;
		while (e.name != null)
		{
			if (e.name == name)
				return e.value;
			e = e.next;
		}
		var globals:Map<String, Dynamic> = e.module.globals;
		var v:Dynamic = globals.get(name);
		if (v != null || globals.exists(name))
			return v;
		v = base.get(name);
		if (v != null || base.exists(name))
			return v;
		// los campos del estado del juego, directo (health, boyfriend, add...)
		if (parentHas(name))
			return fromHost(callHost(function() return flux.scripting.FluxFields.get(parent, name), line));
		throw fail('"$name" no existe', line);
	}

	function isBound(env:FsEnv, name:String):Bool
	{
		if (isLocal(env, name))
			return true;
		return moduleOf(env).globals.exists(name) || base.exists(name) || parentHas(name);
	}

	function parentHas(name:String):Bool
	{
		if (parent == null)
			return false;
		if (parentFieldsOf != parent)
		{
			parentFieldsOf = parent;
			parentFields = new Map();
			var cls:Class<Dynamic> = Type.getClass(parent);
			var names:Array<String> = cls != null ? flux.scripting.FluxFields.fieldsOf(parent) : Reflect.fields(parent);
			for (f in names)
				parentFields.set(f, true);
		}
		return parentFields.exists(name);
	}

	/** `Lista.map`, `Common.Shape.Circle`: el nombre con puntos, o null si no empieza con un nombre. */
	static function pathOf(x:FsExpr):String
	{
		if (x.path != null)
			return x.path;
		switch (x.e)
		{
			case EVar(name):
				x.path = name;
			case EFieldGet(target, field):
				var p:String = pathOf(target);
				if (p != null && p.length > 0)
					x.path = p + '.' + field;
				else
					x.path = '';
			default:
				x.path = '';
		}
		return x.path;
	}

	static function rootOf(x:FsExpr):String
	{
		var e:FsExpr = x;
		while (true)
			switch (e.e)
			{
				case EFieldGet(target, _):
					e = target;
				case EVar(name):
					return name;
				default:
					return null;
			}
	}

	// ---------- funciones ----------

	function closureOf(value:FsExpr, env:FsEnv, line:Int):FsClosure
	{
		return switch (value.e)
		{
			case ELambda(param, body): new FsClosure(param, body, env);
			default: throw fail('"let rec" necesita una función', line);
		}
	}

	function bindParam(param:FsParam, arg:Dynamic, env:FsEnv, line:Int):FsEnv
	{
		if (param.pattern != null)
		{
			var bound:FsEnv = matchPattern(param.pattern, arg, env);
			if (bound == null)
				throw fail('El argumento no coincide con el patrón del parámetro: ' + FsLib.show(arg), line);
			return bound;
		}
		if (param.name == '()' || param.name == '_')
			return env;
		return new FsEnv(param.name, arg, env);
	}

	/** Dónde está la pila de C++ ahora (crece hacia abajo). */
	static inline function stackPos():Float
	{
		#if cpp
		var marker:Int = 0;
		return untyped __cpp__('(double)(size_t)&{0}', marker);
		#else
		return 0;
		#end
	}

	function tooDeep(line:Int):LangError
		return fail('Demasiadas llamadas una adentro de otra: ¿una recursión sin fin? Para recorrer listas largas usa List.* o una función con acumulador (let rec loop acc xs = ...)', line);

	/** Aplica una función a un argumento (y sigue las llamadas de cola). */
	public function apply(fn:Dynamic, arg:Dynamic, line:Int):Dynamic
	{
		#if cpp
		// se mide la pila de verdad (la del juego en Windows es de 1 MB): un error en vez de cerrar el juego
		if (depth++ == 0)
			stackBase = stackPos();
		else if (stackBase - stackPos() > MAX_STACK)
			throw tooDeep(line);
		#else
		if (++depth > MAX_DEPTH)
			throw tooDeep(line);
		#end
		var result:Dynamic = applyStep(fn, arg, line);
		while (Std.isOfType(result, FsTailCall))
		{
			var tc:FsTailCall = result;
			result = applyStep(tc.fn, tc.arg, tc.line);
		}
		depth--;
		return result;
	}

	public inline function apply2(fn:Dynamic, a:Dynamic, b:Dynamic, line:Int = 0):Dynamic
		return apply(apply(fn, a, line), b, line);

	function applyStep(fn:Dynamic, arg:Dynamic, line:Int):Dynamic
	{
		if (Std.isOfType(fn, FsClosure))
		{
			var c:FsClosure = fn;
			var env:FsEnv = bindParam(c.param, arg, c.env, line);
			switch (c.body.e)
			{
				case ELambda(param, body):
					return new FsClosure(param, body, env);
				default:
					return eval(c.body, env, true);
			}
		}
		if (Std.isOfType(fn, FsNative))
		{
			var nat:FsNative = fn;
			var args:Array<Dynamic> = nat.args.copy();
			args.push(arg);
			if (args.length < nat.arity)
				return new FsNative(nat.name, nat.arity, nat.fn, args);
			return callNative(nat, args, line);
		}
		if (Std.isOfType(fn, FsCtor))
		{
			var ctor:FsCtor = fn;
			return new FsUnion(ctor.typeName, ctor.caseName, arg, true);
		}
		return applyHost(fn, arg, line);
	}

	/** Una función o clase de Haxe: f (a, b) es f(a, b) y f () es f(). */
	function applyHost(fn:Dynamic, arg:Dynamic, line:Int):Dynamic
	{
		if (fn == null || isFsValue(fn) || !LangHost.isCallable(fn))
			throw fail('Esto no es una función: ' + FsLib.describe(fn), line);
		var args:Array<Dynamic> = Std.isOfType(arg, FsTuple) ? (arg : FsTuple).items : (Std.isOfType(arg, FsUnit) ? [] : [arg]);
		var hostArgs:Array<Dynamic> = [for (a in args) toHost(a)];
		return fromHost(callHost(function() return LangHost.call(fn, hostArgs), line));
	}

	function callNative(nat:FsNative, args:Array<Dynamic>, line:Int):Dynamic
	{
		try
		{
			return nat.fn(args);
		}
		catch (e:LangError)
		{
			if (e.line == 0 && line > 0)
				throw new LangError(e.message, line, e.file);
			throw e;
		}
		catch (e:Dynamic)
		{
			throw fail(nat.name + ': ' + LangError.text(e), line);
		}
	}

	/** Corre algo de Haxe y pasa sus errores a errores de FScript con la línea. */
	function callHost(fn:Void->Dynamic, line:Int):Dynamic
	{
		try
		{
			return fn();
		}
		catch (e:LangError)
		{
			throw e;
		}
		catch (e:Dynamic)
		{
			throw fail(LangError.text(e), line);
		}
	}

	static function paramsOf(c:FsClosure):Array<FsParam>
	{
		var params:Array<FsParam> = [c.param];
		var body:FsExpr = c.body;
		while (true)
			switch (body.e)
			{
				case ELambda(param, inner):
					params.push(param);
					body = inner;
				default:
					return params;
			}
	}

	/**
	 * Llama a una función del script con valores de Haxe (un callback del juego): los
	 * argumentos de más se ignoran, los que faltan van como null y `()` no necesita nada.
	 */
	public function callValue(fn:Dynamic, args:Array<Dynamic>):Dynamic
	{
		if (Std.isOfType(fn, FsClosure))
		{
			var result:Dynamic = fn;
			var i:Int = 0;
			for (p in paramsOf(fn))
			{
				var a:Dynamic = p.name == '()' ? FsUnit.UNIT : (i < args.length ? fromHost(args[i]) : null);
				if (p.name != '()')
					i++;
				result = apply(result, a, 0);
			}
			return result;
		}
		if (Std.isOfType(fn, FsNative))
		{
			var nat:FsNative = fn;
			var result:Dynamic = fn;
			for (i in 0...nat.arity - nat.args.length)
				result = apply(result, i < args.length ? fromHost(args[i]) : FsUnit.UNIT, 0);
			return result;
		}
		if (Std.isOfType(fn, FsCtor))
			return apply(fn, args.length > 0 ? fromHost(args[0]) : FsUnit.UNIT, 0);
		if (!isFsValue(fn) && LangHost.isCallable(fn))
			return fromHost(LangHost.call(fn, args));
		return fn;
	}

	/** Una función de FScript como función de Haxe (para los callbacks del juego). */
	public function hostFunction(fn:Dynamic):Dynamic
	{
		var self:FsInterp = this;
		return Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic {
			var saved:Int = self.depth;
			try
			{
				var result:Dynamic = self.toHost(self.callValue(fn, args));
				self.depth = saved;
				return result;
			}
			catch (e:Dynamic)
			{
				self.depth = saved;
				if (self.errorHandler != null)
				{
					self.errorHandler(Std.isOfType(e, LangError) ? (cast e : LangError).withFile(self.main.file).toString() : LangError.text(e));
					return null;
				}
				throw e;
			}
		});
	}

	// ---------- Haxe <-> FScript ----------

	public static function isFsValue(v:Dynamic):Bool
	{
		return Std.isOfType(v, FsList) || Std.isOfType(v, FsTuple) || Std.isOfType(v, FsRecord) || Std.isOfType(v, FsMap)
			|| Std.isOfType(v, FsOption) || Std.isOfType(v, FsUnion) || Std.isOfType(v, FsCtor) || Std.isOfType(v, FsClosure)
			|| Std.isOfType(v, FsNative) || Std.isOfType(v, FsUnit) || Std.isOfType(v, FsTypeToken) || Std.isOfType(v, FsRef)
			|| Std.isOfType(v, FsTask) || Std.isOfType(v, FsMailbox) || Std.isOfType(v, FsFloat);
	}

	/** Un valor de FScript para Haxe: las listas y tuplas como Array, los records como objetos... */
	public function toHost(v:Dynamic):Dynamic
	{
		if (v == null)
			return null;
		if (Std.isOfType(v, FsUnit))
			return null;
		if (Std.isOfType(v, FsFloat))
			return (v : FsFloat).value;
		if (Std.isOfType(v, FsList))
			return [for (item in (v : FsList)) toHost(item)];
		if (Std.isOfType(v, FsTuple))
			return [for (item in (v : FsTuple).items) toHost(item)];
		if (Std.isOfType(v, FsRecord))
		{
			var r:FsRecord = v;
			var obj:Dynamic = {};
			for (i in 0...r.keys.length)
				Reflect.setField(obj, r.keys[i], toHost(r.values[i]));
			return obj;
		}
		if (Std.isOfType(v, FsMap))
		{
			var m:FsMap = v;
			if (m.length > 0 && FsInterp.isInt(m.keys[0]))
			{
				var out:Map<Int, Dynamic> = new Map();
				for (i in 0...m.length)
					out.set(m.keys[i], toHost(m.values[i]));
				return out;
			}
			var obj:Dynamic = {};
			for (i in 0...m.length)
				Reflect.setField(obj, FsLib.show(m.keys[i]), toHost(m.values[i]));
			return obj;
		}
		if (Std.isOfType(v, FsOption))
		{
			var o:FsOption = v;
			return o.isSome ? toHost(o.value) : null;
		}
		if (Std.isOfType(v, FsClosure) || Std.isOfType(v, FsNative) || Std.isOfType(v, FsCtor))
			return hostFunction(v);
		return v;
	}

	/** Un valor de Haxe para FScript (los Array se pueden usar como listas). */
	public inline function fromHost(v:Dynamic):Dynamic
		return v;

	// ---------- tipos ----------

	public static inline function isInt(v:Dynamic):Bool
		return v != null && Type.typeof(v) == TInt;

	public static inline function isFloat(v:Dynamic):Bool
		return v != null && (Type.typeof(v) == TFloat || Std.isOfType(v, FsFloat));

	/** Un float de FScript (los que hxcpp volvería Int van en una caja, FsFloat). */
	public static function float(f:Float):Dynamic
	{
		if (f == Math.ffloor(f) && f >= -1 && f < 256)
			return new FsFloat(f);
		return f;
	}

	/** El número de un int o un float de FScript (o de Haxe). */
	public static inline function num(v:Dynamic):Float
		return Std.isOfType(v, FsFloat) ? (v : FsFloat).value : (v : Float);

	public static inline function isNumber(v:Dynamic):Bool
		return isInt(v) || isFloat(v);

	public static inline function isBool(v:Dynamic):Bool
		return v != null && Std.isOfType(v, Bool);

	/** Una lista de FScript, o un Array de Haxe como lista (null si no es ninguna). */
	public static function listOf(v:Dynamic):FsList
	{
		if (Std.isOfType(v, FsList))
			return v;
		if (Std.isOfType(v, Array))
			return FsList.fromArray(v);
		return null;
	}

	function findType(env:FsEnv, name:String):FsTypeDef
	{
		var def:FsTypeDef = moduleOf(env).types.get(name);
		return def != null ? def : baseTypes.get(name);
	}

	// ---------- patrones ----------

	/** El entorno con lo que ata el patrón, o null si no coincide. */
	public function matchPattern(p:FsPattern, v:Dynamic, env:FsEnv):FsEnv
	{
		switch (p.p)
		{
			case PWild:
				return env;
			case PVar(name):
				return new FsEnv(name, v, env);
			case PLit(lit):
				return FsLib.equals(lit, v) ? env : null;
			case PNil:
				var l:FsList = listOf(v);
				return l != null && l.length == 0 ? env : null;
			case PCons(head, tail):
				var l:FsList = listOf(v);
				if (l == null || l.length == 0)
					return null;
				var e:FsEnv = matchPattern(head, l.head, env);
				return e == null ? null : matchPattern(tail, l.tail, e);
			case PTuple(items):
				if (!Std.isOfType(v, FsTuple))
					return null;
				var t:FsTuple = v;
				if (t.items.length != items.length)
					return null;
				var e:FsEnv = env;
				for (i in 0...items.length)
				{
					e = matchPattern(items[i], t.items[i], e);
					if (e == null)
						return null;
				}
				return e;
			case PRecord(fields):
				if (!Std.isOfType(v, FsRecord))
					return null;
				var r:FsRecord = v;
				var e:FsEnv = env;
				for (f in fields)
				{
					var at:Int = r.indexOf(f.name);
					if (at < 0)
						return null;
					e = matchPattern(f.pattern, r.values[at], e);
					if (e == null)
						return null;
				}
				return e;
			case PMap(clauses, tail):
				if (!Std.isOfType(v, FsMap))
					return null;
				return matchMap(clauses, 0, tail, v, env, env);
			case PSome(inner):
				if (!Std.isOfType(v, FsOption) || !(v : FsOption).isSome)
					return null;
				return matchPattern(inner, (v : FsOption).value, env);
			case PNone:
				return Std.isOfType(v, FsOption) && !(v : FsOption).isSome ? env : null;
			case PUnion(qualifier, caseName, payload):
				if (!Std.isOfType(v, FsUnion))
					return null;
				var u:FsUnion = v;
				if (u.caseName != caseName)
					return null;
				if (qualifier != null && qualifier != u.typeName && !StringTools.endsWith(qualifier, '.' + u.typeName))
					return null;
				if (payload == null)
					return u.hasPayload ? null : env;
				return u.hasPayload ? matchPattern(payload, u.payload, env) : null;
			case PTypeRef(type):
				return typeMatches(type, v, env) ? env : null;
		}
	}

	static function boundSince(env:FsEnv, start:FsEnv, name:String):FsEnv
	{
		var e:FsEnv = env;
		while (e != start && e.name != null)
		{
			if (e.name == name)
				return e;
			e = e.next;
		}
		return null;
	}

	/** Los patrones de map: { ["a"] = x; [k] = v; ..resto }, como el matchMapClauses del original. */
	function matchMap(clauses:Array<FsMapClause>, i:Int, tail:FsPattern, remaining:FsMap, env:FsEnv, start:FsEnv):FsEnv
	{
		if (i == clauses.length)
		{
			if (tail != null)
				return matchPattern(tail, remaining, env);
			return clauses.length > 0 || remaining.length == 0 ? env : null;
		}
		var clause:FsMapClause = clauses[i];
		switch (clause.key.p)
		{
			case PVar(name):
				var bound:FsEnv = boundSince(env, start, name);
				if (bound == null)
				{
					// [k] = v con k nueva: la primera clave que queda
					if (remaining.length == 0)
						return null;
					var key:Dynamic = remaining.keys[0];
					var e:FsEnv = matchPattern(clause.key, key, env);
					e = matchPattern(clause.value, remaining.values[0], e);
					return e == null ? null : matchMap(clauses, i + 1, tail, remaining.remove(key), e, start);
				}
				var at:Int = remaining.find(bound.value);
				if (at < 0)
					return null;
				var e:FsEnv = matchPattern(clause.value, remaining.values[at], env);
				return e == null ? null : matchMap(clauses, i + 1, tail, remaining.remove(bound.value), e, start);
			default:
				for (k in 0...remaining.length)
				{
					var e:FsEnv = matchPattern(clause.key, remaining.keys[k], env);
					if (e != null)
						e = matchPattern(clause.value, remaining.values[k], e);
					if (e != null)
						return matchMap(clauses, i + 1, tail, remaining.remove(remaining.keys[k]), e, start);
				}
				return null;
		}
	}

	function typeMatches(type:FsTypeRef, v:Dynamic, env:FsEnv):Bool
	{
		switch (type)
		{
			case TRName(name) | TRApplied(name, _):
				switch (name)
				{
					case 'int':
						return isInt(v);
					case 'float':
						return isFloat(v);
					case 'bool':
						return isBool(v);
					case 'string':
						return Std.isOfType(v, String);
					case 'unit':
						return Std.isOfType(v, FsUnit);
					default:
				}
				var def:FsTypeDef = findType(env, name);
				if (def == null)
					return false;
				if (def.cases.length > 0)
					return Std.isOfType(v, FsUnion) && ((v : FsUnion).typeName == def.name);
				return recordHas(def.fields, v, env);
			case TRPostfix(inner, kind):
				switch (kind)
				{
					case 'list':
						var l:FsList = listOf(v);
						if (l == null)
							return false;
						for (item in l)
							if (!typeMatches(inner, item, env))
								return false;
						return true;
					case 'option':
						if (!Std.isOfType(v, FsOption))
							return false;
						return !(v : FsOption).isSome || typeMatches(inner, (v : FsOption).value, env);
					case 'map':
						return Std.isOfType(v, FsMap);
					case 'task':
						return Std.isOfType(v, FsTask);
					default:
						return false;
				}
			case TRMap(_, _):
				return Std.isOfType(v, FsMap);
			case TRTuple(items):
				if (!Std.isOfType(v, FsTuple) || (v : FsTuple).items.length != items.length)
					return false;
				for (i in 0...items.length)
					if (!typeMatches(items[i], (v : FsTuple).items[i], env))
						return false;
				return true;
			case TRRecord(fields):
				// { Campo: tipo }: el record declarado con esos campos
				var names:Array<String> = [for (f in fields) f.name];
				names.sort(FsLib.compareStrings);
				var mod:FsModule = moduleOf(env);
				var defs:Array<FsTypeDef> = [for (d in mod.types) d].concat([for (d in baseTypes) d]);
				for (def in defs)
				{
					if (def.cases.length > 0 || def.fields.length != names.length)
						continue;
					var defNames:Array<String> = [for (f in def.fields) f.name];
					defNames.sort(FsLib.compareStrings);
					if (defNames.join(',') == names.join(','))
						return recordHas(def.fields, v, env);
				}
				return false;
			case TRStructural(fields):
				return recordHas(fields, v, env);
			case TRVar(_):
				return true;
			case TRFun(_, _):
				return false;
		}
	}

	function recordHas(fields:Array<FsTypeField>, v:Dynamic, env:FsEnv):Bool
	{
		if (!Std.isOfType(v, FsRecord))
			return false;
		var r:FsRecord = v;
		for (f in fields)
		{
			var at:Int = r.indexOf(f.name);
			if (at < 0 || !typeMatches(f.type, r.values[at], env))
				return false;
		}
		return true;
	}

	// ---------- expresiones ----------

	public function eval(x:FsExpr, env:FsEnv, tail:Bool):Dynamic
	{
		// eval solo reparte (sin sacar los datos de cada caso): así usa poca pila de C++,
		// porque la recursión de FScript pasa varias veces por acá
		return switch (x.e)
		{
			case EVar(name): lookup(env, name, x.line);
			case EInt(_) | EFloat(_) | EBool(_) | EStr(_) | EUnit | ENone: literal(x);
			case EApply(_, _): evalApply(x, env, tail);
			case EBinOp(_, _, _): binop(x, env, tail);
			case EIf(_, _, _): evalIf(x, env, tail);
			case EMatch(_, _): evalMatch(x, env, tail);
			case ELet(_, _, _, _, _): evalLet(x, env, tail);
			case EFieldGet(_, _): fieldGet(x, env);
			case EParen(_) | ETypeApply(_, _): evalInner(x, env, tail);
			default: evalOther(x, env, tail);
		}
	}

	function literal(x:FsExpr):Dynamic
	{
		return switch (x.e)
		{
			case EInt(v): v;
			case EFloat(v): float(v);
			case EBool(v): v;
			case EStr(v): v;
			case ENone: FsOption.NONE;
			default: FsUnit.UNIT;
		}
	}

	function evalInner(x:FsExpr, env:FsEnv, tail:Bool):Dynamic
	{
		return switch (x.e)
		{
			case EParen(e) | ETypeApply(e, _): eval(e, env, tail);
			default: null;
		}
	}

	/** Lo que no es parte de la recursión de todos los días. */
	function evalOther(x:FsExpr, env:FsEnv, tail:Bool):Dynamic
	{
		return switch (x.e)
		{
			case ELambda(param, body): new FsClosure(param, body, env);
			case ERaise(e): evalRaise(x, e, env);
			case EFor(name, source, body): evalFor(x, name, source, body, env);
			case ELetPattern(pattern, value, body): evalLetPattern(x, pattern, value, body, env, tail);
			case ELetRecGroup(bindings, body): evalLetRecGroup(bindings, body, env, tail);
			case EList(items): evalList(items, env);
			case ERange(a, b): evalRange(x, a, b, env);
			case ETuple(items): evalTuple(items, env);
			case ERecord(fields): evalRecord(fields, env);
			case EMap(entries): evalMap(entries, env);
			case ERecordUpdate(target, updates, structural): evalRecordUpdate(x, target, updates, structural, env);
			case EIndexGet(target, key): evalIndex(x, target, key, env);
			case ESome(e): FsOption.some(eval(e, env, false));
			case ETypeOf(name): evalTypeOf(x, name, env);
			case ENameOf(name): evalNameOf(x, name, env);
			case EInterp(parts): evalInterp(parts, env);
			case ENeg(e): evalNeg(x, e, env);
			case EAssign(target, value): evalAssign(x, target, value, env);
			default: throw fail('Expresión desconocida', x.line);
		}
	}

	function evalApply(x:FsExpr, env:FsEnv, tail:Bool):Dynamic
	{
		switch (x.e)
		{
			case EApply(fn, arg):
				var f:Dynamic = eval(fn, env, false);
				var a:Dynamic = eval(arg, env, false);
				if (tail)
					return new FsTailCall(f, a, x.line);
				return apply(f, a, x.line);
			default:
				return null;
		}
	}

	function evalIf(x:FsExpr, env:FsEnv, tail:Bool):Dynamic
	{
		switch (x.e)
		{
			case EIf(cond, yes, no):
				var c:Dynamic = eval(cond, env, false);
				if (!isBool(c))
					throw notBool('La condición del if', c, x.line);
				return (c : Bool) ? eval(yes, env, tail) : eval(no, env, tail);
			default:
				return null;
		}
	}

	function notBool(what:String, v:Dynamic, line:Int):LangError
		return fail('$what tiene que ser bool, y es ' + FsLib.describe(v), line);

	function evalRaise(x:FsExpr, e:FsExpr, env:FsEnv):Dynamic
	{
		var message:Dynamic = eval(e, env, false);
		if (!Std.isOfType(message, String))
			throw fail('raise necesita un string', x.line);
		throw fail(message, x.line);
	}

	function evalFor(x:FsExpr, name:String, source:FsExpr, body:FsExpr, env:FsEnv):Dynamic
	{
		var src:Dynamic = eval(source, env, false);
		if (Std.isOfType(src, FsList))
		{
			for (item in (src : FsList))
				eval(body, new FsEnv(name, item, env), false);
		}
		else if (Std.isOfType(src, Array))
		{
			for (item in (src : Array<Dynamic>))
				eval(body, new FsEnv(name, fromHost(item), env), false);
		}
		else
			throw fail('El for recorre una lista, y esto es ' + FsLib.describe(src), x.line);
		return FsUnit.UNIT;
	}

	function evalMatch(x:FsExpr, env:FsEnv, tail:Bool):Dynamic
	{
		var scrutinee:FsExpr = null;
		var cases:Array<FsCase> = null;
		switch (x.e)
		{
			case EMatch(e, c):
				scrutinee = e;
				cases = c;
			default:
				return null;
		}
		var v:Dynamic = eval(scrutinee, env, false);
		for (c in cases)
		{
			var bound:FsEnv = matchPattern(c.pattern, v, env);
			if (bound == null)
				continue;
			if (c.guard != null)
			{
				var ok:Dynamic = eval(c.guard, bound, false);
				if (!isBool(ok))
					throw notBool('El "when" del match', ok, c.guard.line);
				if (!(ok : Bool))
					continue;
			}
			return eval(c.body, bound, tail);
		}
		throw fail('Ningún caso del match coincide con ' + FsLib.show(v), x.line);
	}

	function evalLet(x:FsExpr, env:FsEnv, tail:Bool):Dynamic
	{
		// las líneas de un bloque son lets uno adentro de otro: se recorren sin recursión
		var current:FsExpr = x;
		var scope:FsEnv = env;
		while (true)
		{
			switch (current.e)
			{
				case ELet(name, value, body, isRec, mutable):
					if (isRec)
					{
						var node:FsEnv = new FsEnv(name, null, scope);
						node.value = closureOf(value, node, current.line);
						scope = node;
					}
					else
					{
						var v:Dynamic = eval(value, scope, false);
						if (name != '_')
							scope = new FsEnv(name, v, scope, mutable);
					}
					current = body;
				default:
					return eval(current, scope, tail);
			}
		}
	}

	function evalLetPattern(x:FsExpr, pattern:FsPattern, value:FsExpr, body:FsExpr, env:FsEnv, tail:Bool):Dynamic
	{
		var v:Dynamic = eval(value, env, false);
		var bound:FsEnv = matchPattern(pattern, v, env);
		if (bound == null)
			throw fail('El valor no coincide con el patrón del let: ' + FsLib.show(v), x.line);
		return eval(body, bound, tail);
	}

	function evalLetRecGroup(bindings:Array<FsRecBinding>, body:FsExpr, env:FsEnv, tail:Bool):Dynamic
	{
		var node:FsEnv = env;
		var nodes:Array<FsEnv> = [];
		for (b in bindings)
		{
			node = new FsEnv(b.name, null, node);
			nodes.push(node);
		}
		for (i in 0...bindings.length)
			nodes[i].value = closureOf(bindings[i].value, node, bindings[i].line);
		return eval(body, node, tail);
	}

	function evalList(items:Array<FsExpr>, env:FsEnv):Dynamic
	{
		var values:Array<Dynamic> = [];
		for (item in items)
			values.push(eval(item, env, false));
		return FsList.fromArray(values);
	}

	function evalRange(x:FsExpr, a:FsExpr, b:FsExpr, env:FsEnv):Dynamic
	{
		var from:Dynamic = eval(a, env, false);
		var to:Dynamic = eval(b, env, false);
		if (!isInt(from) || !isInt(to))
			throw fail('Los rangos [a..b] son de int', x.line);
		var s:Int = from;
		var e:Int = to;
		if (Math.abs((e : Float) - s) > 10000000)
			throw fail('El rango [$s..$e] es demasiado grande', x.line);
		var items:Array<Dynamic> = [];
		if (s <= e)
			for (i in s...e + 1)
				items.push(i);
		else
		{
			var i:Int = s;
			while (i >= e)
				items.push(i--);
		}
		return FsList.fromArray(items);
	}

	function evalTuple(items:Array<FsExpr>, env:FsEnv):Dynamic
	{
		var values:Array<Dynamic> = [];
		for (item in items)
			values.push(eval(item, env, false));
		return new FsTuple(values);
	}

	function evalRecord(fields:Array<FsField>, env:FsEnv):Dynamic
	{
		var names:Array<String> = [];
		var values:Array<Dynamic> = [];
		for (f in fields)
		{
			names.push(f.name);
			values.push(eval(f.value, env, false));
		}
		return FsRecord.make(names, values);
	}

	function evalMap(entries:Array<FsMapEntry>, env:FsEnv):Dynamic
	{
		var m:FsMap = FsMap.EMPTY;
		for (entry in entries)
			switch (entry)
			{
				case MEKeyValue(k, value):
					var key:Dynamic = eval(k, env, false);
					if (!FsLib.isKey(key))
						throw fail('Las claves de un map son string, int, bool o un caso sin datos (y esto es ${FsLib.describe(key)})', k.line);
					m = m.set(key, eval(value, env, false));
				case MESpread(value):
					var other:Dynamic = eval(value, env, false);
					if (!Std.isOfType(other, FsMap))
						throw fail('Lo de "..resto" tiene que ser un map', value.line);
					var o:FsMap = other;
					for (i in 0...o.length)
						if (!m.has(o.keys[i]))
							m = m.set(o.keys[i], o.values[i]);
			}
		return m;
	}

	function evalRecordUpdate(x:FsExpr, target:FsExpr, updates:Array<FsField>, structural:Bool, env:FsEnv):Dynamic
	{
		var t:Dynamic = eval(target, env, false);
		if (!Std.isOfType(t, FsRecord))
			throw fail('{ ... with ... } necesita un record, y esto es ' + FsLib.describe(t), x.line);
		var r:FsRecord = t;
		for (u in updates)
		{
			if (!structural && r.indexOf(u.name) < 0)
				throw fail('El record no tiene el campo "${u.name}"', u.value.line);
			r = r.with(u.name, eval(u.value, env, false));
		}
		return r;
	}

	function evalIndex(x:FsExpr, target:FsExpr, key:FsExpr, env:FsEnv):Dynamic
	{
		var t:Dynamic = eval(target, env, false);
		var k:Dynamic = eval(key, env, false);
		if (Std.isOfType(t, FsMap))
		{
			if (!FsLib.isKey(k))
				throw fail('Las claves de un map son string, int, bool o un caso sin datos', x.line);
			var m:FsMap = t;
			var at:Int = m.find(k);
			return at >= 0 ? FsOption.some(m.values[at]) : FsOption.NONE;
		}
		var l:FsList = Std.isOfType(t, FsList) ? t : null;
		if (l != null || Std.isOfType(t, Array))
		{
			if (!isInt(k))
				throw fail('El índice de una lista tiene que ser int', x.line);
			var i:Int = k;
			if (l == null)
			{
				var arr:Array<Dynamic> = t;
				return i >= 0 && i < arr.length ? FsOption.some(fromHost(arr[i])) : FsOption.NONE;
			}
			if (i < 0 || i >= l.length)
				return FsOption.NONE;
			while (i-- > 0)
				l = l.tail;
			return FsOption.some(l.head);
		}
		throw fail('[...] es para listas y maps, y esto es ' + FsLib.describe(t), x.line);
	}

	function evalTypeOf(x:FsExpr, name:String, env:FsEnv):Dynamic
	{
		if (findType(env, name) == null)
			throw fail('No existe el tipo "$name"', x.line);
		return new FsTypeToken(name);
	}

	function evalNameOf(x:FsExpr, name:String, env:FsEnv):Dynamic
	{
		if (!isBound(env, name))
			throw fail('"$name" no existe', x.line);
		return name;
	}

	function evalInterp(parts:Array<FsInterpPart>, env:FsEnv):Dynamic
	{
		var buf = new StringBuf();
		for (part in parts)
			switch (part)
			{
				case IPText(text):
					buf.add(text);
				case IPExpr(e):
					buf.add(FsLib.show(eval(e, env, false)));
			}
		return buf.toString();
	}

	function evalNeg(x:FsExpr, e:FsExpr, env:FsEnv):Dynamic
	{
		var v:Dynamic = eval(e, env, false);
		if (isInt(v))
			return -(v : Int);
		if (isFloat(v))
			return float(-num(v));
		throw fail('"-" necesita un número, y esto es ' + FsLib.describe(v), x.line);
	}

	function evalAssign(x:FsExpr, target:FsExpr, value:FsExpr, env:FsEnv):Dynamic
	{
		assign(target, eval(value, env, false), env, x.line);
		return FsUnit.UNIT;
	}

	function fieldGet(x:FsExpr, env:FsEnv):Dynamic
	{
		var target:FsExpr = null;
		var field:String = null;
		switch (x.e)
		{
			case EFieldGet(t, f):
				target = t;
				field = f;
			default:
				return null;
		}
		// List.map, Shape.Circle, Common.describe: los nombres con puntos de la biblioteca y los import
		var path:String = pathOf(x);
		if (path.length > 0 && !isLocal(env, rootOf(x)))
		{
			var globals:Map<String, Dynamic> = moduleOf(env).globals;
			if (globals.exists(path))
				return globals.get(path);
			if (base.exists(path))
				return base.get(path);
		}
		var t:Dynamic = eval(target, env, false);
		if (Std.isOfType(t, FsRecord))
		{
			var r:FsRecord = t;
			var at:Int = r.indexOf(field);
			if (at < 0)
				throw fail('El record no tiene el campo "$field"', x.line);
			return r.values[at];
		}
		if (t == null)
			throw fail('No se puede leer "$field" de null', x.line);
		if (isFsValue(t) || isBool(t) || isNumber(t))
		{
			var p:String = path.length > 0 ? path : field;
			throw fail('"$p" no existe (no se puede usar ".$field" con ${FsLib.describe(t)})', x.line);
		}
		// un objeto o una clase de Haxe
		return fromHost(callHost(function() return LangHost.getField(t, field), x.line));
	}

	function assign(target:FsExpr, value:Dynamic, env:FsEnv, line:Int):Void
	{
		switch (target.e)
		{
			case EVar(name):
				var e:FsEnv = env;
				while (e.name != null)
				{
					if (e.name == name)
					{
						if (!e.mutable)
							throw fail('"$name" no se puede cambiar: decláralo con "let mutable"', line);
						e.value = value;
						return;
					}
					e = e.next;
				}
				var mod:FsModule = e.module;
				if (mod.globals.exists(name))
				{
					if (!mod.mutables.exists(name))
						throw fail('"$name" no se puede cambiar: decláralo con "let mutable"', line);
					mod.globals.set(name, value);
					return;
				}
				if (parentHas(name))
				{
					var hostValue:Dynamic = toHost(value);
					callHost(function() {
						flux.scripting.FluxFields.set(parent, name, hostValue);
						return null;
					}, line);
					return;
				}
				throw fail('"$name" no existe', line);
			case EFieldGet(objExpr, field):
				var obj:Dynamic = eval(objExpr, env, false);
				if (Std.isOfType(obj, FsRecord))
					throw fail('Los records no se cambian: usa { r with $field = ... }', line);
				if (obj == null || isFsValue(obj))
					throw fail('No se puede cambiar "$field" de ' + FsLib.describe(obj), line);
				var hostValue:Dynamic = toHost(value);
				callHost(function() {
					LangHost.setField(obj, field, hostValue);
					return null;
				}, line);
			case EIndexGet(arrExpr, indexExpr):
				var arr:Dynamic = eval(arrExpr, env, false);
				var i:Dynamic = eval(indexExpr, env, false);
				if (!Std.isOfType(arr, Array) || !isInt(i))
					throw fail('xs[i] <- valor solo cambia un Array de Haxe (las listas de FScript no se cambian)', line);
				(arr : Array<Dynamic>)[(i : Int)] = toHost(value);
			case EParen(inner):
				assign(inner, value, env, line);
			default:
				throw fail('Lo de la izquierda de "<-" no se puede cambiar', line);
		}
	}

	function binop(x:FsExpr, env:FsEnv, tail:Bool):Dynamic
	{
		var op:String = null;
		var a:FsExpr = null;
		var b:FsExpr = null;
		switch (x.e)
		{
			case EBinOp(o, l, r):
				op = o;
				a = l;
				b = r;
			default:
				return null;
		}
		switch (op)
		{
			case '&&' | '||':
				return logic(x, op, a, b, env);
			case '|>':
				var arg:Dynamic = eval(a, env, false);
				var fn:Dynamic = eval(b, env, false);
				if (tail)
					return new FsTailCall(fn, arg, x.line);
				return apply(fn, arg, x.line);
			default:
				var l:Dynamic = eval(a, env, false);
				return operate(op, l, eval(b, env, false), x.line);
		}
	}

	function logic(x:FsExpr, op:String, a:FsExpr, b:FsExpr, env:FsEnv):Dynamic
	{
		var left:Dynamic = eval(a, env, false);
		if (!isBool(left))
			throw notBool('Lo de "$op"', left, x.line);
		if ((op == '&&') != (left : Bool))
			return left;
		var right:Dynamic = eval(b, env, false);
		if (!isBool(right))
			throw notBool('Lo de "$op"', right, x.line);
		return right;
	}

	function operate(op:String, l:Dynamic, r:Dynamic, line:Int):Dynamic
	{
		switch (op)
		{
			case '::':
				var list:FsList = listOf(r);
				if (list == null)
					throw fail('Lo de la derecha de "::" tiene que ser una lista', line);
				return FsList.cons(l, list);
			case '@':
				var left:FsList = listOf(l);
				var right:FsList = listOf(r);
				if (left == null || right == null)
					throw fail('Los dos lados de "@" tienen que ser listas', line);
				if (right.length == 0)
					return left;
				var items:Array<Dynamic> = left.toArray();
				var result:FsList = right;
				var i:Int = items.length - 1;
				while (i >= 0)
					result = FsList.cons(items[i--], result);
				return result;
			case '=':
				return FsLib.equals(l, r);
			case '<>':
				return !FsLib.equals(l, r);
			case '<' | '>' | '<=' | '>=':
				if (!((isNumber(l) && isNumber(r)) || (Std.isOfType(l, String) && Std.isOfType(r, String))))
					throw fail('"$op" compara números (o strings), y recibió ${FsLib.describe(l)} y ${FsLib.describe(r)}', line);
				var c:Int = FsLib.compare(l, r);
				return switch (op)
				{
					case '<': c < 0;
					case '>': c > 0;
					case '<=': c <= 0;
					default: c >= 0;
				}
			default:
				return arith(op, l, r, line);
		}
	}

	function arith(op:String, l:Dynamic, r:Dynamic, line:Int):Dynamic
	{
		if (isInt(l) && isInt(r))
		{
			var x:Int = l;
			var y:Int = r;
			switch (op)
			{
				case '+':
					return x + y;
				case '-':
					return x - y;
				case '*':
					return x * y;
				case '/':
					if (y == 0)
						throw fail('División por cero', line);
					return Std.int(x / y);
				case '%':
					if (y == 0)
						throw fail('División por cero', line);
					return x % y;
				default:
			}
		}
		else if (isNumber(l) && isNumber(r))
		{
			// en Flux un int y un float se pueden mezclar (da float)
			var x:Float = num(l);
			var y:Float = num(r);
			switch (op)
			{
				case '+':
					return float(x + y);
				case '-':
					return float(x - y);
				case '*':
					return float(x * y);
				case '/':
					return float(x / y);
				case '%':
					return float(x % y);
				default:
			}
		}
		else if (op == '+' && Std.isOfType(l, String) && Std.isOfType(r, String))
			return (l : String) + (r : String);
		if (op == '-' && isNumber(r) && (Std.isOfType(l, FsClosure) || Std.isOfType(l, FsNative) || Std.isOfType(l, FsCtor)))
			throw fail('"f -1" es una resta: para pasar un número negativo usa paréntesis, f (-1)', line);
		throw fail('"$op" necesita números, y recibió ${FsLib.describe(l)} y ${FsLib.describe(r)}', line);
	}
}
