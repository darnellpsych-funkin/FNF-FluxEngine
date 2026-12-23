package flux.langs.mscript;

import flux.langs.mscript.MsAst;
import flux.langs.mscript.MsStore;
import flux.langs.mscript.MsValues;

/*
 * mscript (https://github.com/chrisrink10/mscript), de Chris Rink, licencia Apache 2.0:
 * ver LICENSE-mscript.txt en esta carpeta.
 *
 * Flux Engine: el intérprete. Sigue lo que hacen bytecode.c, vm.c y obj.c del original
 * (variables por bloque, el for con `:` que incluye el final y vuelve a leer la variable,
 * los números de obj.c) y completa lo que su máquina virtual dejaba "not implemented":
 * llamar funciones y return, closures, listas, objetos, for in, import, del, las
 * @globales y las $funciones (MsLib).
 * Cambios pensados para los mods:
 * - `/` siempre da float (como en Python 3): los valores del juego como zoom llegan como
 *   enteros y 1 / 2 daría 0. Para dividir enteros está `\`, que ya existía.
 * - `&&` y `||` no evalúan el lado derecho si no hace falta (y dan true o false).
 * - `continue` en un for con `:` suma el paso (en el original volvía a comparar sin
 *   sumar y el for no terminaba), y el paso puede ser negativo.
 * - Usar una variable que no existe es un error al ejecutar (no al leer el archivo): el
 *   juego agrega variables en cualquier momento (setOnScripts).
 */
class MsInterp implements LangEngine
{
	public var parent:Dynamic;
	public var printHandler:String->Void;
	public var errorHandler:String->Void;
	public var warningHandler:String->Void;

	/** Lee el archivo de un `import a.b;`: ("a/b.mscript", archivo que importa) -> {file, code}, o null. */
	public var importHandler:(path:String, from:String) -> {file:String, code:String};

	/** Dónde viven las @globales (Flux las guarda por mod). */
	public var store:MsStore = new MsMemoryStore();

	/** Cuánta pila de C++ pueden usar las funciones una adentro de otra antes de cortar con un error. */
	public static inline var MAX_STACK:Float = 384 * 1024;

	/** Sin poder medir la pila (fuera de C++): cuántas llamadas una adentro de otra. */
	public static inline var MAX_DEPTH:Int = #if js 500 #else 100 #end;

	/** Lo que pone el juego (game, FlxG, debugPrint...), en celdas (ver MsCell). */
	var base:Map<String, MsCell> = new Map();

	/** Las $funciones y $constantes (MsLib), en celdas (ver MsCell). */
	public var builtins(default, null):Map<String, MsCell> = new Map();

	/** Las variables del archivo principal. */
	public var main(default, null):MsScope;

	/** El archivo que se está ejecutando (para los errores) */
	var file:String = 'script.mscript';
	var mainFile:String = 'script.mscript';

	var modules:Map<String, MsObject> = new Map();
	var loading:Array<String> = [];

	var depth:Int = 0;
	var stackBase:Float = 0;

	static inline var NORMAL:Int = 0;
	static inline var BREAK:Int = 1;
	static inline var CONTINUE:Int = 2;
	static inline var RETURN:Int = 3;

	var returnValue:Dynamic = null;

	var parentFields:Map<String, Bool>;
	var parentFieldsOf:Dynamic;

	public function new()
	{
		main = new MsScope();
		main.top = true;
		MsLib.install(this);
	}

	// ---------- LangEngine ----------

	public function run(code:String, origin:String):Dynamic
	{
		var savedDepth:Int = depth;
		try
		{
			mainFile = file = origin != null ? origin : mainFile;
			execBlock(MsParser.parse(code, file), main);
			depth = savedDepth;
			file = mainFile;
			return null;
		}
		catch (e:LangError)
		{
			depth = savedDepth;
			file = mainFile;
			throw e.withFile(origin);
		}
		catch (e:Dynamic)
		{
			depth = savedDepth;
			file = mainFile;
			throw new LangError(LangError.text(e), 0, origin);
		}
	}

	public function setGlobal(name:String, value:Dynamic):Void
	{
		// como en Lua: setOnScripts cambia la variable del script si ya la tiene
		if (main.has(name))
			main.assign(name, value);
		else
			base.set(name, new MsCell(value));
	}

	public function getGlobal(name:String):Dynamic
	{
		if (main.has(name))
			return toHost(main.get(name));
		var cell:MsCell = base.get(name);
		return cell != null ? cell.value : null;
	}

	public function hasFunction(name:String):Bool
	{
		if (!main.has(name))
			return false;
		var v:Dynamic = main.get(name);
		return Std.isOfType(v, MsClosure) || Std.isOfType(v, MsNative);
	}

	public function callFunction(name:String, args:Array<Dynamic>):Dynamic
	{
		if (!main.has(name))
			return null;
		var fn:Dynamic = main.get(name);
		var savedDepth:Int = depth;
		var savedFile:String = file;
		try
		{
			var result:Dynamic = toHost(callValue(fn, args != null ? [for (a in args) MsValues.fromHost(a)] : [], 0));
			depth = savedDepth;
			file = savedFile;
			return result;
		}
		catch (e:LangError)
		{
			depth = savedDepth;
			file = savedFile;
			throw e.withFile(mainFile);
		}
		catch (e:Dynamic)
		{
			depth = savedDepth;
			file = savedFile;
			throw new LangError(LangError.text(e), 0, mainFile);
		}
	}

	public function dispose():Void
	{
		try
		{
			store.flush();
		}
		catch (e:Dynamic) {}
		main = new MsScope();
		main.top = true;
		modules = new Map();
		base = new Map();
		parent = null;
		parentFieldsOf = null;
	}

	// ---------- errores ----------

	inline function fail(message:String, line:Int):LangError
		return new LangError(message, line, file);

	function warn(message:String):Void
		if (warningHandler != null)
			warningHandler(message);

	// ---------- sentencias ----------

	function execBlock(stmts:Array<MsStmt>, scope:MsScope):Int
	{
		for (st in stmts)
		{
			var code:Int = exec(st, scope);
			if (code != NORMAL)
				return code;
		}
		return NORMAL;
	}

	function exec(st:MsStmt, scope:MsScope):Int
	{
		switch (st.s)
		{
			case SExpr(e):
				eval(e, scope);
			case SVar(names, values):
				for (i in 0...names.length)
					declare(scope, names[i], values[i] != null ? eval(values[i], scope) : null, st.line);
			case SFunc(fn):
				declare(scope, fn.name, new MsClosure(fn, scope, file), st.line);
			case SAssign(targets, values):
				if (targets.length == 1)
					assign(targets[0], eval(values[0], scope), scope, st.line);
				else
				{
					// primero todos los valores: a, b := b, a
					var vals:Array<Dynamic> = [for (v in values) eval(v, scope)];
					for (i in 0...targets.length)
						assign(targets[i], vals[i], scope, st.line);
				}
			case SCompound(target, op, value):
				compound(target, op, value, scope, st.line);
			case SIf(cond, then, otherwise):
				if (MsValues.truthy(eval(cond, scope)))
					return execBlock(then, new MsScope(scope));
				if (otherwise != null)
					return execBlock(otherwise, new MsScope(scope));
			case SWhile(cond, body):
				while (MsValues.truthy(eval(cond, scope)))
				{
					var code:Int = execBlock(body, new MsScope(scope));
					if (code == BREAK)
						break;
					if (code == RETURN)
						return RETURN;
				}
			case SForRange(target, isDecl, start, end, step, body):
				return forRange(target, isDecl, start, end, step, body, scope, st.line);
			case SForIn(target, isDecl, iter, body):
				return forIn(target, isDecl, iter, body, scope, st.line);
			case SBreak:
				return BREAK;
			case SContinue:
				return CONTINUE;
			case SReturn(e):
				returnValue = e != null ? eval(e, scope) : null;
				return RETURN;
			case SDel(target):
				del(target, scope, st.line);
			case SImport(path, alias):
				doImport(path, alias, scope, st.line);
		}
		return NORMAL;
	}

	function declare(scope:MsScope, name:String, value:Dynamic, line:Int):Void
	{
		if (!scope.top && scope.has(name))
			throw fail('"$name" ya está declarada en este bloque', line);
		scope.declare(name, value);
	}

	/**
	 * `for var i := inicio : fin : paso { }`: el fin se incluye y, como en el original, el fin y el
	 * paso se vuelven a leer en cada vuelta y se suma el paso a lo que tiene la variable después
	 * del cuerpo. La variable vive en el bloque del cuerpo (otro `var i` adentro es un error), y
	 * cada vuelta tiene la suya (una función creada en el for se queda con la i de su vuelta).
	 */
	function forRange(target:MsExpr, isDecl:Bool, start:MsExpr, end:MsExpr, step:MsExpr, body:Array<MsStmt>, scope:MsScope, line:Int):Int
	{
		var name:String = null;
		if (isDecl)
			switch (target.e)
			{
				case EIdent(n):
					name = n;
				default:
			}
		var current:Dynamic = eval(start, scope);
		if (!isDecl)
			assign(target, current, scope, line);

		while (true)
		{
			var iter:MsScope = new MsScope(scope);
			if (name != null)
				iter.declare(name, current);
			else
				current = eval(target, iter);
			var last:Dynamic = eval(end, iter);
			var by:Dynamic = step != null ? eval(step, iter) : 1;
			if (!MsValues.isNum(current) || !MsValues.isNum(last) || !MsValues.isNum(by))
				throw fail('El for necesita números (va de ${MsValues.typeName(current)} a ${MsValues.typeName(last)} de a ${MsValues.typeName(by)})', line);
			var stepF:Float = MsValues.toFloat(by);
			if (stepF == 0)
				throw fail('El paso del for no puede ser 0', line);
			var i:Float = MsValues.toFloat(current);
			if (stepF > 0 ? i > MsValues.toFloat(last) : i < MsValues.toFloat(last))
				break;

			var code:Int = execBlock(body, iter);
			if (code == BREAK)
				break;
			if (code == RETURN)
				return RETURN;

			// suma el paso a lo que tiene la variable ahora (el cuerpo la puede cambiar)
			current = name != null ? iter.get(name) : eval(target, iter);
			if (!MsValues.isNum(current))
				throw fail('La variable del for dejó de ser un número', line);
			current = arith('+', current, by, line);
			if (name == null)
				assign(target, current, iter, line);
		}
		return NORMAL;
	}

	/** `for var x in algo { }`: igual que arriba, la variable vive en el bloque de cada vuelta. */
	function forIn(target:MsExpr, isDecl:Bool, iterExpr:MsExpr, body:Array<MsStmt>, scope:MsScope, line:Int):Int
	{
		var it:Dynamic = eval(iterExpr, scope);
		var name:String = null;
		if (isDecl)
			switch (target.e)
			{
				case EIdent(n):
					name = n;
				default:
			}

		var result:Int = NORMAL;
		function step(value:Dynamic):Bool
		{
			var iter:MsScope = new MsScope(scope);
			if (name != null)
				iter.declare(name, value);
			else
				assign(target, value, iter, line);
			var code:Int = execBlock(body, iter);
			if (code == RETURN)
				result = RETURN;
			return code != BREAK && code != RETURN;
		}

		if (it == null)
			throw fail('No se puede recorrer null con for in', line);
		if (Std.isOfType(it, Array))
		{
			var arr:Array<Dynamic> = it;
			var i:Int = 0;
			while (i < arr.length)
				if (!step(MsValues.fromHost(arr[i++])))
					break;
		}
		else if (Std.isOfType(it, String))
		{
			var s:String = it;
			for (i in 0...s.length)
				if (!step(s.charAt(i)))
					break;
		}
		else if (Std.isOfType(it, MsObject))
		{
			for (k in (it : MsObject).keys.copy())
				if (!step(k))
					break;
		}
		else if (Std.isOfType(it, MsClosure) || Std.isOfType(it, MsNative) || Reflect.isFunction(it))
		{
			// una función: se llama hasta que devuelve null (el NEXT del original)
			while (true)
			{
				var v:Dynamic = callValue(it, [], line);
				if (v == null || !step(v))
					break;
			}
		}
		else if (Std.isOfType(it, haxe.Constraints.IMap))
		{
			var keys:Array<Dynamic> = [for (k in (it : haxe.Constraints.IMap<Dynamic, Dynamic>).keys()) k];
			for (k in keys)
				if (!step(k))
					break;
		}
		else
		{
			var iterator:Dynamic = hostIterator(it);
			if (iterator == null)
				throw fail('No se puede recorrer ${MsValues.typeName(it)} con for in', line);
			while (iterator.hasNext())
				if (!step(MsValues.fromHost(iterator.next())))
					break;
		}
		return result;
	}

	/** El iterador de un objeto de Haxe (algo con iterator(), o con hasNext y next), o null. */
	function hostIterator(it:Dynamic):Dynamic
	{
		try
		{
			if (Reflect.isFunction(Reflect.field(it, 'hasNext')) && Reflect.isFunction(Reflect.field(it, 'next')))
				return it;
			var fn:Dynamic = Reflect.field(it, 'iterator');
			if (Reflect.isFunction(fn))
				return Reflect.callMethod(it, fn, []);
		}
		catch (e:Dynamic) {}
		return null;
	}

	function del(target:MsExpr, scope:MsScope, line:Int):Void
	{
		switch (target.e)
		{
			case EIdent(name):
				var s:MsScope = scope.find(name);
				if (s == null)
					throw fail('No se puede borrar "$name": no está declarada', line);
				s.remove(name);
			case EGlobal(name):
				store.remove(name);
			case EField(objE, name, _):
				var obj:Dynamic = eval(objE, scope);
				if (Std.isOfType(obj, MsObject))
					(obj : MsObject).remove(name);
				else if (obj != null && Reflect.hasField(obj, name))
					Reflect.deleteField(obj, name);
				else
					throw fail('No se puede borrar ".$name" de ${MsValues.typeName(obj)}', line);
			case EIndex(objE, keyE, _):
				var obj:Dynamic = eval(objE, scope);
				var key:Dynamic = eval(keyE, scope);
				if (Std.isOfType(obj, Array))
				{
					var arr:Array<Dynamic> = obj;
					var i:Int = index(key, arr.length, line);
					if (i < 0 || i >= arr.length)
						throw fail('Índice fuera de la lista: ${MsValues.show(key)} (tiene ${arr.length})', line);
					arr.splice(i, 1);
				}
				else if (Std.isOfType(obj, MsObject))
					(obj : MsObject).remove(keyOf(key, line));
				else if (Std.isOfType(obj, haxe.Constraints.IMap))
					(obj : haxe.Constraints.IMap<Dynamic, Dynamic>).remove(toHost(key));
				else
					throw fail('No se puede borrar [${MsValues.show(key)}] de ${MsValues.typeName(obj)}', line);
			default:
				throw fail('No se puede borrar eso', line);
		}
	}

	function doImport(path:Array<String>, alias:String, scope:MsScope, line:Int):Void
	{
		var name:String = alias != null ? alias : path[path.length - 1];
		var wanted:String = path.join('/') + '.mscript';
		var found = importHandler != null ? importHandler(wanted, file) : null;
		if (found == null || found.code == null)
			throw fail('No existe el módulo ${path.join('.')} (se busca $wanted)', line);
		var key:String = found.file;
		var mod:MsObject = modules.get(key);
		if (mod == null)
		{
			if (loading.indexOf(key) >= 0)
				throw fail('import circular: ${path.join('.')} se importa a sí mismo', line);
			loading.push(key);
			var modScope:MsScope = new MsScope();
			modScope.top = true;
			var savedFile:String = file;
			try
			{
				file = key;
				execBlock(MsParser.parse(found.code, key), modScope);
			}
			catch (e:Dynamic)
			{
				loading.remove(key);
				file = savedFile;
				throw e;
			}
			file = savedFile;
			loading.remove(key);
			mod = new MsObject();
			var names:Array<String> = modScope.names();
			names.sort(Reflect.compare);
			for (n in names)
				mod.set(n, modScope.get(n));
			modules.set(key, mod);
		}
		if (!scope.top && scope.has(name))
			throw fail('El import no puede volver a declarar "$name"', line);
		scope.declare(name, mod);
	}

	// ---------- asignaciones ----------

	function assign(target:MsExpr, value:Dynamic, scope:MsScope, line:Int):Void
	{
		switch (target.e)
		{
			case EIdent(name):
				var s:MsScope = scope.find(name);
				if (s != null)
					s.assign(name, value);
				else if (base.exists(name))
					base.get(name).value = value;
				else if (parentHas(name))
					hostSet(parent, name, value, line);
				else
					throw fail('"$name" no está declarada: para crearla usa var $name := ...;', line);
			case EGlobal(name):
				store.set(name, value);
			case EField(objE, name, _):
				setField(eval(objE, scope), name, value, line);
			case EIndex(objE, keyE, _):
				var obj:Dynamic = eval(objE, scope);
				setIndex(obj, eval(keyE, scope), value, line);
			default:
				throw fail('No se puede asignar a eso', line);
		}
	}

	/** `a op= b`: lo de la izquierda (el objeto y la clave) se evalúa una sola vez */
	function compound(target:MsExpr, op:String, valueExpr:MsExpr, scope:MsScope, line:Int):Void
	{
		switch (target.e)
		{
			case EField(objE, name, _):
				var obj:Dynamic = eval(objE, scope);
				var current:Dynamic = getField(obj, name, line);
				setField(obj, name, binaryOp(op, current, eval(valueExpr, scope), line), line);
			case EIndex(objE, keyE, _):
				var obj:Dynamic = eval(objE, scope);
				var key:Dynamic = eval(keyE, scope);
				var current:Dynamic = getIndex(obj, key, line);
				setIndex(obj, key, binaryOp(op, current, eval(valueExpr, scope), line), line);
			default:
				var current:Dynamic = eval(target, scope);
				assign(target, binaryOp(op, current, eval(valueExpr, scope), line), scope, line);
		}
	}

	// ---------- expresiones ----------

	function eval(x:MsExpr, scope:MsScope):Dynamic
	{
		switch (x.e)
		{
			case ENum(v):
				return v;
			case EStr(s):
				return s;
			case EBool(b):
				return b;
			case ENull:
				return null;
			case EIdent(name):
				return lookup(name, scope, x.line);
			case EBuiltin(name):
				var cell:MsCell = builtins.get(name);
				if (cell == null)
					throw fail('$$$name no existe (las $$funciones de mscript están en el README)', x.line);
				return cell.value;
			case EGlobal(name):
				return store.get(name);
			case EArray(items):
				return [for (item in items) eval(item, scope)];
			case EObject(names, keys, values):
				var o:MsObject = new MsObject();
				for (i in 0...values.length)
				{
					var key:String = names[i] != null ? names[i] : keyOf(eval(keys[i], scope), keys[i].line);
					o.set(key, eval(values[i], scope));
				}
				return o;
			case EFunc(fn):
				return new MsClosure(fn, scope, file);
			case EUnary(op, e):
				return unaryOp(op, eval(e, scope), x.line);
			case EBinary(op, a, b):
				var left:Dynamic = eval(a, scope);
				return binaryOp(op, left, eval(b, scope), x.line);
			case EAnd(a, b):
				return MsValues.truthy(eval(a, scope)) && MsValues.truthy(eval(b, scope));
			case EOr(a, b):
				return MsValues.truthy(eval(a, scope)) || MsValues.truthy(eval(b, scope));
			case ECond(c, a, b):
				return MsValues.truthy(eval(c, scope)) ? eval(a, scope) : eval(b, scope);
			case ECall(fn, args):
				return evalCall(fn, args, scope, x.line);
			case EField(objE, name, safe):
				var obj:Dynamic = eval(objE, scope);
				if (obj == null && safe)
					return null;
				return getField(obj, name, x.line);
			case EIndex(objE, keyE, safe):
				var obj:Dynamic = eval(objE, scope);
				if (obj == null && safe)
					return null;
				return getIndex(obj, eval(keyE, scope), x.line);
		}
	}

	function lookup(name:String, scope:MsScope, line:Int):Dynamic
	{
		var s:MsScope = scope.find(name);
		if (s != null)
			return s.get(name);
		var cell:MsCell = base.get(name);
		if (cell != null)
			return MsValues.fromHost(cell.value);
		if (parentHas(name))
			return hostGet(parent, name, line);
		throw fail('"$name" no está definida', line);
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

	function evalCall(fnExpr:MsExpr, argExprs:Array<MsExpr>, scope:MsScope, line:Int):Dynamic
	{
		switch (fnExpr.e)
		{
			case EField(objE, name, safe):
				// obj.metodo(...): en un objeto del juego se llama con su `this`
				var obj:Dynamic = eval(objE, scope);
				if (obj == null && safe)
					return null;
				var args:Array<Dynamic> = [for (a in argExprs) eval(a, scope)];
				return callMember(obj, name, args, line);
			default:
				var fn:Dynamic = eval(fnExpr, scope);
				var args:Array<Dynamic> = [for (a in argExprs) eval(a, scope)];
				return callValue(fn, args, line);
		}
	}

	function callMember(obj:Dynamic, name:String, args:Array<Dynamic>, line:Int):Dynamic
	{
		if (obj == null)
			throw fail('No se puede llamar a .$name() de null', line);
		if (Std.isOfType(obj, MsObject))
		{
			var o:MsObject = obj;
			if (!o.exists(name))
				throw fail('El objeto no tiene la función "$name"', line);
			return callValue(o.get(name), args, line);
		}
		if (Std.isOfType(obj, MsClosure) || Std.isOfType(obj, MsNative) || Std.isOfType(obj, MsFloat))
			throw fail('${MsValues.typeName(obj)} no tiene la función "$name"', line);
		if (Std.isOfType(obj, Array) && ARRAY_METHODS.indexOf(name) >= 0)
			return arrayMethod(obj, name, args, line);
		var hostArgs:Array<Dynamic> = [for (a in args) toHost(a)];
		try
		{
			return MsValues.fromHost(LangHost.callMember(obj, name, hostArgs));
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

	static final ARRAY_METHODS:Array<String> = [
		'push', 'pop', 'shift', 'unshift', 'remove', 'insert', 'indexOf', 'lastIndexOf', 'contains', 'copy', 'concat', 'join', 'reverse',
		'slice', 'splice'
	];

	/**
	 * Los métodos de las listas de Haxe (game.unspawnNotes.remove(note)). En JavaScript Haxe no
	 * los pone en la lista (son funciones aparte), así que se llaman directo, igual en todos lados.
	 * Los números van sin la caja de MsFloat, porque la lista puede ser del juego (Array<Float>).
	 */
	function arrayMethod(arr:Array<Dynamic>, name:String, args:Array<Dynamic>, line:Int):Dynamic
	{
		var a:Array<Dynamic> = [for (x in args) MsValues.unbox(x)];
		inline function int(i:Int):Int
			return i < a.length && MsValues.isNum(a[i]) ? MsValues.toInt(a[i]) : 0;
		var result:Dynamic = switch (name)
		{
			case 'push': arr.push(a[0]);
			case 'pop': arr.pop();
			case 'shift': arr.shift();
			case 'unshift':
				arr.unshift(a[0]);
				null;
			case 'remove': arr.remove(a[0]);
			case 'insert':
				arr.insert(int(0), a[1]);
				null;
			case 'indexOf': arr.indexOf(a[0]);
			case 'lastIndexOf': arr.lastIndexOf(a[0]);
			case 'contains': arr.contains(a[0]);
			case 'copy': arr.copy();
			case 'concat':
				if (!Std.isOfType(a[0], Array))
					throw fail('concat necesita una lista', line);
				arr.concat(a[0]);
			case 'join': arr.join(a.length > 0 ? MsValues.show(a[0]) : ',');
			case 'reverse':
				arr.reverse();
				null;
			case 'slice': a.length > 1 ? arr.slice(int(0), int(1)) : arr.slice(int(0));
			default: arr.splice(int(0), int(1));
		}
		return MsValues.fromHost(result);
	}

	/** Llama a cualquier cosa que se pueda llamar: una función del script, una $función, una de Haxe o una clase. */
	public function callValue(fn:Dynamic, args:Array<Dynamic>, line:Int):Dynamic
	{
		if (Std.isOfType(fn, MsClosure))
			return callClosure(fn, args, line);
		if (Std.isOfType(fn, MsNative))
		{
			try
			{
				return (fn : MsNative).fn(args);
			}
			catch (e:LangError)
			{
				// $error("...") no sabe en qué línea está: es la de la llamada
				if (e.line <= 0 && e.file == null)
					throw fail(e.message, line);
				throw e;
			}
			catch (e:Dynamic)
			{
				throw fail('$$${(fn : MsNative).name}: ' + LangError.text(e), line);
			}
		}
		if (LangHost.isCallable(fn))
		{
			var hostArgs:Array<Dynamic> = [for (a in args) toHost(a)];
			try
			{
				return MsValues.fromHost(LangHost.call(fn, hostArgs));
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
		throw fail('No se puede llamar a ${MsValues.typeName(fn)} (no es una función)', line);
	}

	function callClosure(c:MsClosure, args:Array<Dynamic>, line:Int):Dynamic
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

		var def:MsFuncDef = c.def;
		var scope:MsScope = new MsScope(c.scope);
		// el nombre de la función se ve adentro (para la recursión de func f(...) anónimas)
		if (def.name != null)
			scope.declare(def.name, c);
		var params:Array<String> = def.params;
		for (i in 0...params.length)
			scope.declare(params[i], i < args.length ? args[i] : null);

		var savedFile:String = file;
		file = c.file;
		var code:Int = execBlock(def.body, scope);
		file = savedFile;
		depth--;
		if (code == RETURN)
		{
			var result:Dynamic = returnValue;
			returnValue = null;
			return result;
		}
		return null;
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
		return fail('Demasiadas funciones una adentro de otra: ¿una recursión que no termina?', line);

	// ---------- campos e índices ----------

	function getField(obj:Dynamic, name:String, line:Int):Dynamic
	{
		if (obj == null)
			throw fail('No se puede leer ".$name" de null', line);
		if (Std.isOfType(obj, MsObject))
			return (obj : MsObject).get(name);
		if (Std.isOfType(obj, MsClosure) || Std.isOfType(obj, MsNative) || Std.isOfType(obj, MsFloat) || MsValues.isNum(obj))
			throw fail('${MsValues.typeName(obj)} no tiene ".$name"', line);
		if (name == 'length' && Std.isOfType(obj, Array))
			return (obj : Array<Dynamic>).length;
		return hostGet(obj, name, line);
	}

	function setField(obj:Dynamic, name:String, value:Dynamic, line:Int):Void
	{
		if (obj == null)
			throw fail('No se puede cambiar ".$name" de null', line);
		if (Std.isOfType(obj, MsObject))
		{
			(obj : MsObject).set(name, value);
			return;
		}
		if (Std.isOfType(obj, MsClosure) || Std.isOfType(obj, MsNative) || Std.isOfType(obj, String) || Std.isOfType(obj, Array)
			|| MsValues.isNum(obj))
			throw fail('No se puede cambiar ".$name" de ${MsValues.typeName(obj)}', line);
		hostSet(obj, name, value, line);
	}

	function getIndex(obj:Dynamic, key:Dynamic, line:Int):Dynamic
	{
		if (obj == null)
			throw fail('No se puede leer [${MsValues.show(key)}] de null', line);
		if (Std.isOfType(obj, Array))
		{
			var arr:Array<Dynamic> = obj;
			var i:Int = index(key, arr.length, line);
			return i >= 0 && i < arr.length ? MsValues.fromHost(arr[i]) : null;
		}
		if (Std.isOfType(obj, String))
		{
			var s:String = obj;
			var i:Int = index(key, s.length, line);
			return i >= 0 && i < s.length ? s.charAt(i) : null;
		}
		if (Std.isOfType(obj, MsObject))
			return (obj : MsObject).get(keyOf(key, line));
		if (Std.isOfType(obj, haxe.Constraints.IMap))
			return MsValues.fromHost((obj : haxe.Constraints.IMap<Dynamic, Dynamic>).get(toHost(key)));
		if (Std.isOfType(key, String) && !MsValues.isNum(obj) && !Std.isOfType(obj, MsClosure) && !Std.isOfType(obj, MsNative))
			return hostGet(obj, key, line);
		throw fail('No se puede leer [${MsValues.show(key)}] de ${MsValues.typeName(obj)}', line);
	}

	function setIndex(obj:Dynamic, key:Dynamic, value:Dynamic, line:Int):Void
	{
		if (obj == null)
			throw fail('No se puede cambiar [${MsValues.show(key)}] de null', line);
		if (Std.isOfType(obj, Array))
		{
			var arr:Array<Dynamic> = obj;
			var i:Int = index(key, arr.length, line);
			if (i == arr.length)
				arr.push(value);
			else if (i >= 0 && i < arr.length)
				arr[i] = value;
			else
				throw fail('Índice fuera de la lista: ${MsValues.show(key)} (tiene ${arr.length})', line);
			return;
		}
		if (Std.isOfType(obj, MsObject))
		{
			(obj : MsObject).set(keyOf(key, line), value);
			return;
		}
		if (Std.isOfType(obj, haxe.Constraints.IMap))
		{
			(obj : haxe.Constraints.IMap<Dynamic, Dynamic>).set(toHost(key), toHost(value));
			return;
		}
		if (Std.isOfType(obj, String))
			throw fail('Los textos no se pueden cambiar letra por letra', line);
		if (Std.isOfType(key, String) && !MsValues.isNum(obj) && !Std.isOfType(obj, MsClosure) && !Std.isOfType(obj, MsNative))
		{
			hostSet(obj, key, value, line);
			return;
		}
		throw fail('No se puede cambiar [${MsValues.show(key)}] de ${MsValues.typeName(obj)}', line);
	}

	/** Un índice de lista (los negativos cuentan desde el final). */
	function index(key:Dynamic, length:Int, line:Int):Int
	{
		if (!MsValues.isNum(key) || Std.isOfType(key, Bool))
			throw fail('El índice tiene que ser un número y es ${MsValues.typeName(key)}', line);
		var f:Float = MsValues.toFloat(key);
		if (Math.ffloor(f) != f)
			throw fail('El índice tiene que ser entero: ${MsValues.show(key)}', line);
		var i:Int = Std.int(f);
		return i < 0 ? length + i : i;
	}

	/** La clave de un objeto: los números y los bool se vuelven texto. */
	function keyOf(key:Dynamic, line:Int):String
	{
		if (Std.isOfType(key, String))
			return key;
		if (key == null)
			throw fail('Un objeto no puede tener null como clave', line);
		if (MsValues.isNum(key) || Std.isOfType(key, Bool))
			return MsValues.show(key);
		throw fail('La clave de un objeto tiene que ser un texto o un número, y es ${MsValues.typeName(key)}', line);
	}

	function hostGet(obj:Dynamic, name:String, line:Int):Dynamic
	{
		try
		{
			return MsValues.fromHost(LangHost.getField(obj, name));
		}
		catch (e:Dynamic)
		{
			throw fail(LangError.text(e), line);
		}
	}

	function hostSet(obj:Dynamic, name:String, value:Dynamic, line:Int):Void
	{
		try
		{
			LangHost.setField(obj, name, toHost(value));
		}
		catch (e:Dynamic)
		{
			throw fail(LangError.text(e), line);
		}
	}

	// ---------- operadores ----------

	function unaryOp(op:String, v:Dynamic, line:Int):Dynamic
	{
		switch (op)
		{
			case '-':
				if (MsValues.isNum(v))
					return MsValues.negate(v);
			case '!':
				return !MsValues.truthy(v);
			case '~':
				if (MsValues.isIntLike(v))
					return ~MsValues.toInt(v);
			default:
		}
		throw fail('No se puede usar "$op" con ${MsValues.typeName(v)}', line);
	}

	public function binaryOp(op:String, a:Dynamic, b:Dynamic, line:Int):Dynamic
	{
		switch (op)
		{
			case '+':
				if (MsValues.isNum(a) && MsValues.isNum(b))
					return arith(op, a, b, line);
				if (Std.isOfType(a, String) || Std.isOfType(b, String))
					return MsValues.show(a) + MsValues.show(b);
				if (Std.isOfType(a, Array) && Std.isOfType(b, Array))
					return (a : Array<Dynamic>).concat(b);
			case '-' | '*' | '%' | '**':
				if (MsValues.isNum(a) && MsValues.isNum(b))
					return arith(op, a, b, line);
			case '/':
				if (MsValues.isNum(a) && MsValues.isNum(b))
				{
					var d:Float = MsValues.toFloat(b);
					if (d == 0)
						throw fail('División por cero', line);
					return MsValues.mkFloat(MsValues.toFloat(a) / d);
				}
			case '\\':
				if (MsValues.isNum(a) && MsValues.isNum(b))
				{
					var d:Float = MsValues.toFloat(b);
					if (d == 0)
						throw fail('División por cero', line);
					var q:Float = MsValues.toFloat(a) / d;
					return MsValues.mkInt(q >= 0 ? Math.ffloor(q) : Math.fceil(q));
				}
			case '==':
				return MsValues.equals(a, b);
			case '!=':
				return !MsValues.equals(a, b);
			case '<' | '<=' | '>' | '>=':
				if (MsValues.isNum(a) && MsValues.isNum(b))
				{
					var x:Float = MsValues.toFloat(a);
					var y:Float = MsValues.toFloat(b);
					return switch (op)
					{
						case '<': x < y;
						case '<=': x <= y;
						case '>': x > y;
						default: x >= y;
					}
				}
				if (Std.isOfType(a, String) && Std.isOfType(b, String))
				{
					var c:Int = Reflect.compare((a : String), (b : String));
					return switch (op)
					{
						case '<': c < 0;
						case '<=': c <= 0;
						case '>': c > 0;
						default: c >= 0;
					}
				}
			case '&' | '|' | '^' | '<<' | '>>':
				if (MsValues.isIntLike(a) && MsValues.isIntLike(b))
				{
					var x:Int = MsValues.toInt(a);
					var y:Int = MsValues.toInt(b);
					return switch (op)
					{
						case '&': x & y;
						case '|': x | y;
						case '^': x ^ y;
						case '<<': x << y;
						default: x >> y;
					}
				}
				throw fail('"$op" va con números enteros (y es ${MsValues.typeName(a)} $op ${MsValues.typeName(b)})', line);
			default:
		}
		throw fail('No se puede usar "$op" con ${MsValues.typeName(a)} y ${MsValues.typeName(b)}', line);
	}

	/** + - * % ** con números: int si los dos son int (y el resultado entra), si no float. */
	function arith(op:String, a:Dynamic, b:Dynamic, line:Int):Dynamic
	{
		var isFloat:Bool = MsValues.isFloat(a) || MsValues.isFloat(b);
		var x:Float = MsValues.toFloat(a);
		var y:Float = MsValues.toFloat(b);
		var r:Float = switch (op)
		{
			case '+': x + y;
			case '-': x - y;
			case '*': x * y;
			case '%':
				if (y == 0)
					throw fail('División por cero (%)', line);
				x % y;
			default:
				if (y < 0)
					isFloat = true;
				Math.pow(x, y);
		}
		return isFloat ? MsValues.mkFloat(r) : MsValues.mkInt(r);
	}

	// ---------- Haxe <-> mscript ----------

	/** Un valor de mscript para Haxe: MsFloat a Float, objetos a estructuras y funciones a funciones de Haxe. */
	public function toHost(v:Dynamic):Dynamic
	{
		if (v == null)
			return null;
		if (Std.isOfType(v, MsFloat))
			return (v : MsFloat).value;
		if (Std.isOfType(v, Array))
		{
			var arr:Array<Dynamic> = v;
			var needs:Bool = false;
			for (x in arr)
				if (x != null && (Std.isOfType(x, MsFloat) || Std.isOfType(x, MsObject) || Std.isOfType(x, MsClosure) || Std.isOfType(x, MsNative)
					|| Std.isOfType(x, Array)))
				{
					needs = true;
					break;
				}
			return needs ? [for (x in arr) toHost(x)] : arr;
		}
		if (Std.isOfType(v, MsObject))
		{
			var o:MsObject = v;
			var out:Dynamic = {};
			for (k in o.keys)
				Reflect.setField(out, k, toHost(o.get(k)));
			return out;
		}
		if (Std.isOfType(v, MsClosure) || Std.isOfType(v, MsNative))
		{
			var fn:Dynamic = v;
			return Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic {
				return callFromHost(fn, args);
			});
		}
		return v;
	}

	/** Una función del script que llama el juego (un tween, un timer...): los errores se avisan y no cierran el juego. */
	function callFromHost(fn:Dynamic, args:Array<Dynamic>):Dynamic
	{
		var savedDepth:Int = depth;
		var savedFile:String = file;
		try
		{
			var result:Dynamic = toHost(callValue(fn, [for (a in args) MsValues.fromHost(a)], 0));
			depth = savedDepth;
			file = savedFile;
			return result;
		}
		catch (e:Dynamic)
		{
			depth = savedDepth;
			file = savedFile;
			var text:String = Std.isOfType(e, LangError) ? (e : LangError).withFile(file).toString() : LangError.text(e);
			if (errorHandler != null)
				errorHandler(text);
			else
				throw e;
			return null;
		}
	}
}
