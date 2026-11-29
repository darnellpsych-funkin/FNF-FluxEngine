package flux.langs.tscript;

import flux.langs.LangEngine;
import flux.langs.LangError;
import flux.langs.LangHost;
import flux.langs.tscript.TsAst;
import flux.langs.tscript.TsRuntime;

/**
 * El intérprete de TScript, el lenguaje para aprender a programar de Tobias Glasmachers
 * (https://github.com/TGlas/tscript, MIT), hecho de cero en Haxe para Flux Engine.
 *
 * Sigue la documentación de TScript: variables, funciones con parámetros con nombre y
 * valores por defecto, funciones anónimas con clausura (`function [x] () { ... }`),
 * clases con `public:`/`protected:`/`private:`, `static`, constructor con `: super(...)`,
 * namespaces con `use`, Range (`0:10`), los tipos y sus métodos, `try ... catch var e do`
 * y la biblioteca (print, math...).
 *
 * Para el juego: los objetos de Haxe (game, FlxG, FlxSprite...) se usan directo con `.`,
 * las clases de Haxe se llaman como funciones para crear objetos, los diccionarios y las
 * funciones se convierten solos al pasarlos a Haxe, y los campos del estado del juego se
 * pueden usar sin `game.`.
 */
class TsInterp implements LangEngine
{
	public static inline var MAX_DEPTH:Int = 300;

	static inline var NORMAL:Int = 0;
	static inline var BREAK:Int = 1;
	static inline var CONTINUE:Int = 2;
	static inline var RETURN:Int = 3;

	public var parent:Dynamic = null;
	public var printHandler:String->Void = null;
	public var errorHandler:String->Void = null;
	public var warningHandler:String->Void = null;

	/** `include "archivo";`: devuelve el código del archivo (o null si no existe). */
	public var includeHandler:String->String = null;

	public var builtins(default, null):TsScope;
	public var globals(default, null):TsScope;
	public var file(default, null):String = null;

	/** Después de terminate() el script ya no hace nada. */
	public var terminated(default, null):Bool = false;

	/** Los tipos que no son clases del script (Integer, String...). */
	public var types(default, null):Map<String, TsType> = new Map<String, TsType>();

	/** setEventHandler("nombre", función). */
	public var events(default, null):Map<String, Dynamic> = new Map<String, Dynamic>();

	var returnValue:Dynamic = null;
	var depth:Int = 0;
	var parentFields:Map<String, Bool> = new Map<String, Bool>();
	var included:Map<String, Bool> = new Map<String, Bool>();
	var warned:Map<String, Bool> = new Map<String, Bool>();

	public function new()
	{
		builtins = new TsScope(KBuiltin, null);
		globals = new TsScope(KGlobal, builtins);
		TsLib.install(this);
	}

	var parentFieldsOf:Dynamic = null;

	/** Si el estado del juego (parent) tiene ese campo. */
	function parentHas(name:String):Bool
	{
		if (parent == null)
			return false;
		if (parentFieldsOf != parent)
		{
			parentFieldsOf = parent;
			parentFields = new Map<String, Bool>();
			var cls:Class<Dynamic> = Type.getClass(parent);
			if (cls != null)
				for (field in Type.getInstanceFields(cls))
					parentFields.set(field, true);
		}
		return parentFields.exists(name);
	}

	// ------------------------------------------------------------------
	// LangEngine
	// ------------------------------------------------------------------

	public function run(code:String, origin:String):Dynamic
	{
		if (terminated)
			return null;
		file = origin;
		var program:Array<TsStmt> = new TsParser(code, origin).parseProgram();
		var savedDepth:Int = depth;
		try
		{
			var result:Int = execBlock(program, globals);
			if (result == RETURN)
			{
				var value:Dynamic = returnValue;
				returnValue = null;
				return toHost(value);
			}
		}
		catch (t:TsThrow)
		{
			depth = savedDepth;
			throw new LangError('Excepción sin atrapar: ' + toStr(t.value), t.line, file);
		}
		catch (t:TsTerminate)
		{
			depth = savedDepth;
			terminated = true;
		}
		return null;
	}

	public function setGlobal(name:String, value:Dynamic):Void
		globals.declareVar(name, value);

	public function getGlobal(name:String):Dynamic
		return globals.vars.get(name);

	public function hasFunction(name:String):Bool
	{
		if (terminated || name == null)
			return false;
		var fn:Dynamic = globals.vars.get(name);
		if (fn != null && isCallable(fn))
			return true;
		return handlersFor(name).length > 0;
	}

	public function callFunction(name:String, args:Array<Dynamic>):Dynamic
	{
		if (terminated)
			return null;
		var result:Dynamic = null;
		var savedDepth:Int = depth;
		try
		{
			var fn:Dynamic = globals.vars.get(name);
			if (fn != null && isCallable(fn))
				result = callValue(fn, adaptArgs(fn, args), null, 0);
			for (handler in handlersFor(name))
			{
				var value:Dynamic = callValue(handler, adaptArgs(handler, args), null, 0);
				if (result == null)
					result = value;
			}
		}
		catch (t:TsThrow)
		{
			depth = savedDepth;
			throw new LangError('Excepción sin atrapar: ' + toStr(t.value), t.line, file);
		}
		catch (t:TsTerminate)
		{
			depth = savedDepth;
			terminated = true;
			return null;
		}
		catch (e:Dynamic)
		{
			depth = savedDepth;
			throw e;
		}
		return toHost(result);
	}

	public function dispose():Void
	{
		terminated = true;
		events = new Map<String, Dynamic>();
		globals = new TsScope(KGlobal, builtins);
		parent = null;
	}

	/** Lo que llama el juego: los parámetros de más se ignoran y los que faltan son null. */
	function adaptArgs(fn:Dynamic, args:Array<Dynamic>):Array<Dynamic>
	{
		var f:TsFunction = Std.isOfType(fn, TsMethod) ? (cast fn : TsMethod).fn : (Std.isOfType(fn, TsFunction) ? cast fn : null);
		if (f == null || f.decl == null)
			return args;
		var params:Array<TsParamDecl> = f.decl.params;
		var list:Array<Dynamic> = args.length > params.length ? args.slice(0, params.length) : args.copy();
		while (list.length < params.length && params[list.length].def == null)
			list.push(null);
		return list;
	}

	/** Las funciones de setEventHandler para un callback del juego (onBeatHit -> "beatHit"; onUpdate -> "timer"). */
	function handlersFor(name:String):Array<Dynamic>
	{
		var list:Array<Dynamic> = [];
		var keys:Array<String> = [name];
		if (name.length > 2 && StringTools.startsWith(name, 'on'))
			keys.push(name.charAt(2).toLowerCase() + name.substr(3));
		if (name == 'onUpdate')
			keys.push('timer');
		for (key in keys)
		{
			var handler:Dynamic = events.get(key);
			if (handler != null && list.indexOf(handler) < 0)
				list.push(handler);
		}
		return list;
	}

	// ------------------------------------------------------------------
	// errores y avisos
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

	/** Un aviso una sola vez por tema. */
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

	// ------------------------------------------------------------------
	// instrucciones
	// ------------------------------------------------------------------

	/** Funciones, clases y namespaces se ven en todo su ámbito (antes de su línea también). */
	function hoist(body:Array<TsStmt>, scope:TsScope):Void
	{
		for (st in body)
			switch (st.s)
			{
				case SFunction(fd):
					scope.vars.set(fd.name, new TsFunction(fd.name, fd, scope));
					scope.isVar.remove(fd.name);
				case SClass(cd):
					scope.vars.set(cd.name, new TsClass(cd, scope));
					scope.isVar.remove(cd.name);
				case SNamespace(name, _):
					if (!Std.isOfType(scope.vars.get(name), TsNamespace))
					{
						scope.vars.set(name, new TsNamespace(name, new TsScope(KNamespace, scope)));
						scope.isVar.remove(name);
					}
				default:
			}
	}

	function execBlock(body:Array<TsStmt>, scope:TsScope):Int
	{
		hoist(body, scope);
		for (st in body)
		{
			var result:Int = exec(st, scope);
			if (result != NORMAL)
				return result;
		}
		return NORMAL;
	}

	/** El cuerpo de un if, for o while (una declaración suelta tiene su propio ámbito). */
	function execBody(st:TsStmt, scope:TsScope):Int
	{
		return switch (st.s)
		{
			case SVar(_, _) | SFunction(_) | SClass(_) | SNamespace(_, _): execBlock([st], new TsScope(KBlock, scope));
			default: exec(st, scope);
		}
	}

	function exec(st:TsStmt, scope:TsScope):Int
	{
		switch (st.s)
		{
			case SVar(names, inits):
				for (i in 0...names.length)
				{
					var value:Dynamic = inits[i] != null ? eval(inits[i], scope) : null;
					if (scope.kind != KGlobal && scope.isVar.exists(names[i]))
						fail('La variable "${names[i]}" ya está declarada en este ámbito', st.line);
					scope.declareVar(names[i], value);
				}
			case SFunction(_):
			case SClass(cd):
				resolveClass(scope.vars.get(cd.name), st.line);
			case SNamespace(name, body):
				var ns:TsNamespace = scope.vars.get(name);
				var result:Int = execBlock(body, ns.scope);
				if (result != NORMAL)
					fail('No se puede usar break, continue ni return dentro de un namespace', st.line);
			case SUse(from, items):
				applyUse(scope, from, items, st.line);
			case SExpr(e):
				eval(e, scope);
			case SAssign(target, op, value):
				assign(target, op, value, scope, st.line);
			case SBlock(body):
				return execBlock(body, new TsScope(KBlock, scope));
			case SIf(cond, then, otherwise):
				if (condition(eval(cond, scope), cond.line))
					return execBody(then, scope);
				else if (otherwise != null)
					return execBody(otherwise, scope);
			case SFor(declare, target, iterable, body):
				return execFor(declare, target, iterable, body, scope, st.line);
			case SWhile(cond, body):
				while (condition(eval(cond, scope), cond.line))
				{
					var result:Int = execBody(body, scope);
					if (result == BREAK)
						break;
					if (result == RETURN)
						return result;
				}
			case SDoWhile(body, cond):
				while (true)
				{
					var result:Int = execBody(body, scope);
					if (result == BREAK)
						break;
					if (result == RETURN)
						return result;
					if (!condition(eval(cond, scope), cond.line))
						break;
				}
			case SBreak:
				return BREAK;
			case SContinue:
				return CONTINUE;
			case SReturn(value):
				returnValue = value != null ? eval(value, scope) : null;
				return RETURN;
			case SThrow(value):
				throw new TsThrow(eval(value, scope), st.line);
			case STry(body, name, handler):
				var savedDepth:Int = depth;
				var caught:Dynamic = null;
				var hasCaught:Bool = false;
				try
				{
					return execBody(body, scope);
				}
				catch (t:TsThrow)
				{
					caught = t.value;
					hasCaught = true;
				}
				catch (e:LangError)
				{
					throw e;
				}
				catch (e:TsTerminate)
				{
					throw e;
				}
				catch (e:Dynamic)
				{
					// un error de Haxe (de una función del juego) también se atrapa
					caught = LangError.text(e);
					hasCaught = true;
				}
				if (hasCaught)
				{
					depth = savedDepth;
					var inner:TsScope = new TsScope(KBlock, scope);
					inner.declareVar(name, caught);
					return execBody(handler, inner);
				}
			case SInclude(path):
				include(path, st.line);
			case SEmpty:
		}
		return NORMAL;
	}

	function execFor(declare:Bool, target:TsExpr, iterable:TsExpr, body:TsStmt, scope:TsScope, line:Int):Int
	{
		var source:Dynamic = eval(iterable, scope);
		var range:TsRange = null;
		var items:Array<Dynamic> = null;
		if (Std.isOfType(source, TsRange))
			range = cast source;
		else if (Std.isOfType(source, Array))
			items = (cast source : Array<Dynamic>).copy();
		else if (source != null && !isTsValue(source) && Reflect.isFunction(Reflect.field(source, 'iterator')))
		{
			// algo de Haxe que se recorre (un FlxGroup, un Map...)
			items = [];
			var it:Dynamic = Reflect.callMethod(source, Reflect.field(source, 'iterator'), []);
			while (it.hasNext())
				items.push(it.next());
		}
		else
			fail('El for necesita un Range o un Array, y recibió ${typeName(source)}', line);

		var loopScope:TsScope = declare ? new TsScope(KBlock, scope) : scope;
		var name:String = null;
		if (declare)
		{
			name = switch (target.e)
			{
				case EName(n): n;
				default: null;
			}
			loopScope.declareVar(name, null);
		}
		var count:Int = range != null ? range.size() : items.length;
		for (i in 0...count)
		{
			var value:Dynamic = range != null ? range.begin + i : items[i];
			if (declare)
				loopScope.vars.set(name, value);
			else if (target != null)
				assignTo(target, value, scope, line);
			var result:Int = execBody(body, loopScope);
			if (result == BREAK)
				break;
			if (result == RETURN)
				return result;
		}
		return NORMAL;
	}

	function include(path:String, line:Int):Void
	{
		if (included.exists(path))
			return;
		included.set(path, true);
		var code:String = includeHandler != null ? includeHandler(path) : null;
		if (code == null)
			fail('include: no existe "$path"', line);
		var savedFile:String = file;
		file = path;
		try
		{
			execBlock(new TsParser(code, path).parseProgram(), globals);
		}
		catch (e:Dynamic)
		{
			file = savedFile;
			throw e;
		}
		file = savedFile;
	}

	function applyUse(scope:TsScope, from:Array<String>, items:Array<TsUseItem>, line:Int):Void
	{
		for (item in items)
		{
			var path:Array<String> = from != null ? from.concat(item.path) : item.path;
			if (item.isNamespace)
			{
				var target:Dynamic = lookupPath(scope, path, line);
				if (!Std.isOfType(target, TsNamespace))
					fail('"${path.join('.')}" no es un namespace', line);
				if (scope.uses == null)
					scope.uses = [];
				scope.uses.push(cast target);
			}
			else
			{
				if (path.length < 2)
					fail('use necesita un namespace o una clase: "from N use nombre;" o "use N.nombre;"', line);
				var owner:Dynamic = lookupPath(scope, path.slice(0, path.length - 1), line);
				var name:String = path[path.length - 1];
				getMember(owner, name, scope, line); // que exista
				if (scope.aliases == null)
					scope.aliases = new Map<String, TsAlias>();
				scope.aliases.set(item.alias != null ? item.alias : name, new TsAlias(owner, name));
			}
		}
	}

	// ------------------------------------------------------------------
	// nombres
	// ------------------------------------------------------------------

	/**
	 * Busca un nombre desde un ámbito. Las variables locales de una función no se ven desde
	 * otra función que esté adentro (como dice TScript: para eso está la clausura).
	 */
	public function lookup(scope:TsScope, name:String, line:Int):Dynamic
	{
		var s:TsScope = scope;
		var crossed:Bool = false;
		var self:TsObject = null;
		while (s != null)
		{
			if (self == null && s.self != null)
				self = s.self;
			if (s.vars.exists(name) && !(crossed && s.isLocal() && s.isVar.exists(name)))
				return s.vars.get(name);
			if (s.aliases != null && s.aliases.exists(name))
			{
				var alias:TsAlias = s.aliases.get(name);
				return getMember(alias.owner, alias.name, s, line);
			}
			if (s.uses != null)
				for (ns in s.uses)
					if (ns.scope.vars.exists(name))
						return ns.scope.vars.get(name);
			if (s.kind == KClass)
			{
				var m:TsMember = findMember(s.cls, name, s.cls);
				if (m != null)
					return memberValue(m, self, line);
			}
			if (s.kind == KFunction)
				crossed = true;
			s = s.parent;
		}
		if (parentHas(name))
			return Reflect.getProperty(parent, name);
		return fail('"$name" no está definido', line);
	}

	function assignName(scope:TsScope, name:String, value:Dynamic, line:Int):Void
	{
		var s:TsScope = scope;
		var crossed:Bool = false;
		var self:TsObject = null;
		while (s != null)
		{
			if (self == null && s.self != null)
				self = s.self;
			if (s.vars.exists(name) && !(crossed && s.isLocal() && s.isVar.exists(name)))
			{
				if (!s.isVar.exists(name))
					fail('No se le puede asignar un valor a "$name" (es una función, una clase o un namespace)', line);
				s.vars.set(name, value);
				return;
			}
			if (s.aliases != null && s.aliases.exists(name))
			{
				var alias:TsAlias = s.aliases.get(name);
				setMember(alias.owner, alias.name, value, s, line);
				return;
			}
			if (s.uses != null)
				for (ns in s.uses)
					if (ns.scope.vars.exists(name))
					{
						if (!ns.scope.isVar.exists(name))
							fail('No se le puede asignar un valor a "$name"', line);
						ns.scope.vars.set(name, value);
						return;
					}
			if (s.kind == KClass)
			{
				var m:TsMember = findMember(s.cls, name, s.cls);
				if (m != null)
				{
					setMemberValue(m, self, value, line);
					return;
				}
			}
			if (s.kind == KFunction)
				crossed = true;
			s = s.parent;
		}
		if (parentHas(name))
		{
			Reflect.setProperty(parent, name, toHost(value));
			return;
		}
		fail('"$name" no está declarado (para crear una variable usa var $name = ...;)', line);
	}

	function lookupPath(scope:TsScope, path:Array<String>, line:Int):Dynamic
	{
		var value:Dynamic = lookup(scope, path[0], line);
		for (i in 1...path.length)
			value = getMember(value, path[i], scope, line);
		return value;
	}

	/** La clase del código que se está ejecutando (para la visibilidad), o null. */
	function classOf(scope:TsScope):TsClass
	{
		var s:TsScope = scope;
		while (s != null)
		{
			if (s.kind == KClass)
				return s.cls;
			s = s.parent;
		}
		return null;
	}

	function selfOf(scope:TsScope):TsObject
	{
		var s:TsScope = scope;
		while (s != null)
		{
			if (s.self != null)
				return s.self;
			s = s.parent;
		}
		return null;
	}

	function thisValue(scope:TsScope, line:Int):Dynamic
	{
		var s:TsScope = scope;
		while (s != null)
		{
			if (s.kind == KFunction)
			{
				if (s.self != null)
					return s.self;
				if (s.fn != null && s.fn.isLambda)
					return s.fn;
				break;
			}
			s = s.parent;
		}
		return fail('"this" solo existe dentro de un método o de una función anónima', line);
	}

	// ------------------------------------------------------------------
	// clases
	// ------------------------------------------------------------------

	public function resolveClass(cls:TsClass, line:Int):Void
	{
		if (cls == null || cls.resolved)
			return;
		cls.resolved = true;
		var d:TsClassDecl = cls.decl;
		if (d.superName != null)
		{
			var sup:Dynamic = lookupPath(cls.scope.parent, d.superName, d.line);
			if (!Std.isOfType(sup, TsClass))
				fail('Una clase de TScript solo puede heredar de otra clase de TScript ("${d.superName.join('.')}" no es una)', d.line);
			var superClass:TsClass = cast sup;
			if (superClass == cls || superClass.isSubclassOf(cls))
				fail('La clase ${cls.name} no puede heredar de sí misma', d.line);
			cls.superClass = superClass;
			resolveClass(superClass, d.line);
		}
		for (directive in d.directives)
			switch (directive.s)
			{
				case SUse(from, items):
					applyUse(cls.scope, from, items, directive.line);
				default:
			}
		var namespaces:Array<{ns:TsNamespace, body:Array<TsStmt>}> = [];
		for (m in d.members)
		{
			switch (m.decl.s)
			{
				case SVar(names, inits):
					for (i in 0...names.length)
					{
						var member:TsMember = new TsMember(names[i], cls, m.visibility, m.isStatic, TsMember.VAR);
						member.init = inits[i];
						addMember(cls, member, m.decl.line);
						if (!m.isStatic)
							cls.attributes.push(member);
					}
				case SFunction(fd):
					var member:TsMember = new TsMember(fd.name, cls, m.visibility, m.isStatic, TsMember.FUNCTION);
					var fn:TsFunction = new TsFunction(fd.name, fd, cls.scope);
					fn.cls = cls;
					fn.isStatic = m.isStatic;
					member.fn = fn;
					addMember(cls, member, m.decl.line);
				case SClass(cd):
					var member:TsMember = new TsMember(cd.name, cls, m.visibility, true, TsMember.NESTED);
					member.value = new TsClass(cd, cls.scope);
					addMember(cls, member, m.decl.line);
				case SNamespace(name, body):
					var member:TsMember = new TsMember(name, cls, m.visibility, true, TsMember.NESTED);
					var ns:TsNamespace = new TsNamespace(name, new TsScope(KNamespace, cls.scope));
					member.value = ns;
					addMember(cls, member, m.decl.line);
					namespaces.push({ns: ns, body: body});
				default:
			}
		}
		if (d.ctor != null)
		{
			cls.ctor = new TsFunction('constructor', d.ctor, cls.scope);
			cls.ctor.cls = cls;
			cls.ctorVisibility = d.ctorVisibility;
		}
		for (member in cls.members)
			if (member.kind == TsMember.VAR && member.isStatic && member.init != null)
				member.value = eval(member.init, cls.scope);
		for (entry in namespaces)
			execBlock(entry.body, entry.ns.scope);
	}

	function addMember(cls:TsClass, member:TsMember, line:Int):Void
	{
		if (cls.members.exists(member.name))
			fail('La clase ${cls.name} ya tiene "${member.name}"', line);
		cls.members.set(member.name, member);
	}

	function canSee(m:TsMember, from:TsClass):Bool
	{
		if (m.visibility == 'public')
			return true;
		if (from == null)
			return false;
		if (m.visibility == 'private')
			return from == m.owner;
		return from.isSubclassOf(m.owner);
	}

	/** El miembro `name` de la clase o de sus padres que se ve desde `from`, o null. */
	public function findMember(cls:TsClass, name:String, from:TsClass):TsMember
	{
		var c:TsClass = cls;
		while (c != null)
		{
			resolveClass(c, 0);
			var m:TsMember = c.members.get(name);
			if (m != null && canSee(m, from))
				return m;
			c = c.superClass;
		}
		return null;
	}

	function hiddenMember(cls:TsClass, name:String):Bool
	{
		var c:TsClass = cls;
		while (c != null)
		{
			if (c.members.exists(name))
				return true;
			c = c.superClass;
		}
		return false;
	}

	function memberError(cls:TsClass, name:String):String
	{
		if (hiddenMember(cls, name))
			return '"$name" de ${cls.name} no se puede usar desde acá (es private o protected)';
		return '${cls.name} no tiene "$name"';
	}

	/** El método que corre de verdad: el de la clase del objeto si lo cambió (override). */
	function dispatch(cls:TsClass, m:TsMember):TsFunction
	{
		var c:TsClass = cls;
		while (c != null && c != m.owner)
		{
			var other:TsMember = c.members.get(m.name);
			if (other != null && other.kind == TsMember.FUNCTION && !other.isStatic)
				return other.fn;
			c = c.superClass;
		}
		return m.fn;
	}

	function memberValue(m:TsMember, self:TsObject, line:Int):Dynamic
	{
		switch (m.kind)
		{
			case TsMember.VAR:
				if (m.isStatic)
					return m.value;
				if (self == null)
					fail('"${m.name}" es una variable de los objetos de ${m.owner.name} (acá no hay un objeto)', line);
				return self.attrs.get(m.key);
			case TsMember.FUNCTION:
				if (m.isStatic)
					return m.fn;
				if (self == null)
					fail('"${m.name}" es un método de ${m.owner.name}: se usa con un objeto (acá no hay uno)', line);
				return new TsMethod(self, dispatch(self.cls, m));
			default:
				return m.value;
		}
	}

	function setMemberValue(m:TsMember, self:TsObject, value:Dynamic, line:Int):Void
	{
		if (m.kind != TsMember.VAR)
			fail('No se puede cambiar "${m.name}": no es una variable', line);
		if (m.isStatic)
			m.value = value;
		else
		{
			if (self == null)
				fail('"${m.name}" es una variable de los objetos de ${m.owner.name} (acá no hay un objeto)', line);
			self.attrs.set(m.key, value);
		}
	}

	public function instantiate(cls:TsClass, args:Array<Dynamic>, names:Array<String>, line:Int):TsObject
	{
		resolveClass(cls, line);
		var obj:TsObject = new TsObject(cls);
		initAttributes(cls, obj);
		construct(cls, obj, args, names, line);
		return obj;
	}

	function initAttributes(cls:TsClass, obj:TsObject):Void
	{
		if (cls.superClass != null)
			initAttributes(cls.superClass, obj);
		for (m in cls.attributes)
			obj.attrs.set(m.key, m.init != null ? eval(m.init, cls.scope) : null);
	}

	function construct(cls:TsClass, obj:TsObject, args:Array<Dynamic>, names:Array<String>, line:Int):Void
	{
		if (cls.ctor == null)
		{
			if (args.length > 0)
				fail('${cls.name} no tiene constructor: no recibe argumentos', line);
			if (cls.superClass != null)
				construct(cls.superClass, obj, [], null, line);
			return;
		}
		if (depth >= MAX_DEPTH)
			fail('Demasiadas llamadas una dentro de otra (¿una función que se llama a sí misma sin parar?)', line);
		var frame:TsScope = new TsScope(KFunction, cls.scope);
		frame.fn = cls.ctor;
		frame.self = obj;
		bindParams(cls.ctor, frame, args, names, line);
		depth++;
		try
		{
			if (cls.superClass != null)
			{
				var superArgs:Array<Dynamic> = cls.decl.superArgs != null ? [for (a in cls.decl.superArgs) eval(a, frame)] : [];
				construct(cls.superClass, obj, superArgs, null, line);
			}
			var result:Int = execBlock(cls.ctor.decl.body, frame);
			if (result == BREAK || result == CONTINUE)
				fail('break o continue fuera de un ciclo', line);
		}
		catch (e:Dynamic)
		{
			depth--;
			throw e;
		}
		depth--;
		returnValue = null;
	}

	// ------------------------------------------------------------------
	// llamadas
	// ------------------------------------------------------------------

	public function isCallable(value:Dynamic):Bool
	{
		return Std.isOfType(value, TsFunction) || Std.isOfType(value, TsMethod) || Std.isOfType(value, TsClass)
			|| Std.isOfType(value, TsType) || LangHost.isCallable(value);
	}

	public function callValue(fn:Dynamic, args:Array<Dynamic>, names:Array<String>, line:Int):Dynamic
	{
		if (fn == null)
			return fail('No se puede llamar a null', line);
		if (Std.isOfType(fn, TsFunction))
			return invoke(cast fn, null, args, names, line);
		if (Std.isOfType(fn, TsMethod))
		{
			var m:TsMethod = cast fn;
			return invoke(m.fn, m.self, args, names, line);
		}
		if (Std.isOfType(fn, TsClass))
			return instantiate(cast fn, args, names, line);
		if (Std.isOfType(fn, TsType))
		{
			var t:TsType = cast fn;
			if (t.ctor == null)
				fail('No se puede crear un ${t.name}', line);
			if (names != null)
				fail('${t.name}(...) no recibe argumentos con nombre', line);
			return t.ctor(args);
		}
		if (LangHost.isCallable(fn))
		{
			if (names != null)
				fail('Las funciones de Haxe no reciben argumentos con nombre', line);
			return callHost(fn, args, line);
		}
		return fail('No se puede llamar a ${typeName(fn)} (no es una función)', line);
	}

	function callHost(fn:Dynamic, args:Array<Dynamic>, line:Int):Dynamic
	{
		var hostArgs:Array<Dynamic> = [for (a in args) toHost(a)];
		try
		{
			return LangHost.call(fn, hostArgs);
		}
		catch (e:LangError)
		{
			throw e;
		}
		catch (e:TsThrow)
		{
			throw e;
		}
		catch (e:TsTerminate)
		{
			throw e;
		}
		catch (e:Dynamic)
		{
			throw new TsThrow(LangError.text(e), line);
		}
	}

	function callHostMember(target:Dynamic, name:String, args:Array<Dynamic>, line:Int):Dynamic
	{
		var hostArgs:Array<Dynamic> = [for (a in args) toHost(a)];
		try
		{
			return LangHost.callMember(target, name, hostArgs);
		}
		catch (e:LangError)
		{
			throw e;
		}
		catch (e:TsThrow)
		{
			throw e;
		}
		catch (e:TsTerminate)
		{
			throw e;
		}
		catch (e:Dynamic)
		{
			throw new TsThrow(LangError.text(e), line);
		}
	}

	function invoke(fn:TsFunction, self:TsObject, args:Array<Dynamic>, names:Array<String>, line:Int):Dynamic
	{
		if (fn.native != null)
		{
			if (names != null)
				fail('${fn.name} no recibe argumentos con nombre', line);
			try
			{
				return fn.native(args);
			}
			catch (e:String)
			{
				// las funciones del sistema tiran el error como texto: con la línea
				return fail(e, line);
			}
		}
		if (depth >= MAX_DEPTH)
			fail('Demasiadas llamadas una dentro de otra (¿una función que se llama a sí misma sin parar?)', line);
		var frame:TsScope = new TsScope(KFunction, fn.home);
		frame.fn = fn;
		frame.self = self;
		bindParams(fn, frame, args, names, line);
		if (fn.isLambda && fn.closureNames != null)
			for (i in 0...fn.closureNames.length)
				frame.declareVar(fn.closureNames[i], fn.closureValues[i]);
		depth++;
		var result:Int;
		try
		{
			result = execBlock(fn.decl.body, frame);
		}
		catch (e:Dynamic)
		{
			depth--;
			throw e;
		}
		depth--;
		if (result == RETURN)
		{
			var value:Dynamic = returnValue;
			returnValue = null;
			return value;
		}
		if (result == BREAK || result == CONTINUE)
			fail('break o continue fuera de un ciclo', line);
		return null;
	}

	function functionName(fn:TsFunction):String
		return fn.name != null ? (fn.cls != null ? fn.cls.name + '.' : '') + fn.name : 'la función anónima';

	function bindParams(fn:TsFunction, frame:TsScope, args:Array<Dynamic>, names:Array<String>, line:Int):Void
	{
		var params:Array<TsParamDecl> = fn.decl.params;
		var given:Array<Bool> = [for (p in params) false];
		var values:Array<Dynamic> = [for (p in params) null];
		for (i in 0...args.length)
		{
			var name:String = names != null ? names[i] : null;
			if (name == null)
			{
				if (i >= params.length)
					fail('${functionName(fn)} recibe ${params.length} argumento(s) y le pasaron ${args.length}', line);
				values[i] = args[i];
				given[i] = true;
			}
			else
			{
				var index:Int = -1;
				for (j in 0...params.length)
					if (params[j].name == name)
						index = j;
				if (index < 0)
					fail('${functionName(fn)} no tiene un parámetro "$name"', line);
				if (given[index])
					fail('El argumento "$name" de ${functionName(fn)} está dos veces', line);
				values[index] = args[i];
				given[index] = true;
			}
		}
		for (i in 0...params.length)
		{
			if (!given[i])
			{
				if (params[i].def == null)
					fail('A ${functionName(fn)} le falta el argumento "${params[i].name}"', line);
				values[i] = eval(params[i].def, fn.home != null ? fn.home : frame);
			}
			frame.declareVar(params[i].name, values[i]);
		}
	}

	/** Llama a una función del script desde Haxe (un callback de un timer, un tween...): los errores se avisan y no cortan el juego. */
	public function callFromHost(fn:Dynamic, args:Array<Dynamic>):Dynamic
	{
		if (terminated)
			return null;
		var savedDepth:Int = depth;
		try
		{
			return callValue(fn, adaptArgs(fn, args), null, 0);
		}
		catch (t:TsThrow)
		{
			depth = savedDepth;
			report(new LangError('Excepción sin atrapar: ' + toStr(t.value), t.line, file));
		}
		catch (t:TsTerminate)
		{
			depth = savedDepth;
			terminated = true;
		}
		catch (e:Dynamic)
		{
			depth = savedDepth;
			report(e);
		}
		return null;
	}

	function report(e:Dynamic):Void
	{
		var text:String = LangError.text(e);
		if (errorHandler != null)
			errorHandler(text);
		else
			trace(text);
	}

	// ------------------------------------------------------------------
	// expresiones
	// ------------------------------------------------------------------

	public function eval(e:TsExpr, scope:TsScope):Dynamic
	{
		switch (e.e)
		{
			case EConst(value):
				return value;
			case EArray(items):
				return [for (item in items) eval(item, scope)];
			case EDict(keys, values):
				var d:TsDict = new TsDict();
				for (i in 0...keys.length)
					d.set(keys[i], eval(values[i], scope));
				return d;
			case ELambda(decl, names, values):
				var fn:TsFunction = new TsFunction(null, decl, scope);
				fn.isLambda = true;
				fn.closureNames = names;
				fn.closureValues = [for (v in values) eval(v, scope)];
				return fn;
			case EName(name):
				return lookup(scope, name, e.line);
			case EThis:
				return thisValue(scope, e.line);
			case ESuper(name):
				return getSuper(scope, name, e.line);
			case EMember(target, name):
				return getMember(eval(target, scope), name, scope, e.line);
			case EIndex(target, index):
				var obj:Dynamic = eval(target, scope);
				return getIndex(obj, eval(index, scope), e.line);
			case ECall(fn, args, names):
				return evalCall(fn, args, names, scope, e.line);
			case EUnop(op, value):
				return unop(op, eval(value, scope), e.line);
			case EBinop(op, left, right):
				var a:Dynamic = eval(left, scope);
				var b:Dynamic = eval(right, scope);
				return binop(op, a, b, e.line);
		}
	}

	function evalCall(fnExpr:TsExpr, argExprs:Array<TsExpr>, names:Array<String>, scope:TsScope, line:Int):Dynamic
	{
		var named:Array<String> = null;
		for (n in names)
			if (n != null)
				named = names;
		switch (fnExpr.e)
		{
			case EMember(targetExpr, name):
				var target:Dynamic = eval(targetExpr, scope);
				var args:Array<Dynamic> = [for (a in argExprs) eval(a, scope)];
				if (isHostObject(target) && TsLib.method(this, target, name) == null)
				{
					if (named != null)
						fail('Las funciones de Haxe no reciben argumentos con nombre', line);
					return callHostMember(target, name, args, line);
				}
				return callValue(getMember(target, name, scope, line), args, named, line);
			default:
		}
		var fn:Dynamic = eval(fnExpr, scope);
		var args:Array<Dynamic> = [for (a in argExprs) eval(a, scope)];
		return callValue(fn, args, named, line);
	}

	function getSuper(scope:TsScope, name:String, line:Int):Dynamic
	{
		var cls:TsClass = classOf(scope);
		if (cls == null || cls.superClass == null)
			fail('"super" solo va dentro de una clase que hereda de otra', line);
		var m:TsMember = findMember(cls.superClass, name, cls);
		if (m == null)
			fail(memberError(cls.superClass, name), line);
		if (m.kind == TsMember.FUNCTION && !m.isStatic)
		{
			var self:TsObject = selfOf(scope);
			if (self == null)
				fail('super.$name necesita un objeto (acá no hay uno)', line);
			return new TsMethod(self, m.fn);
		}
		return memberValue(m, selfOf(scope), line);
	}

	/** `objeto.nombre` */
	public function getMember(obj:Dynamic, name:String, scope:TsScope, line:Int):Dynamic
	{
		if (obj == null)
			return fail('null no tiene "$name"', line);
		if (Std.isOfType(obj, TsObject))
		{
			var o:TsObject = cast obj;
			var m:TsMember = findMember(o.cls, name, classOf(scope));
			if (m == null)
				fail(memberError(o.cls, name), line);
			return memberValue(m, o, line);
		}
		if (Std.isOfType(obj, TsClass))
		{
			var c:TsClass = cast obj;
			var m:TsMember = findMember(c, name, classOf(scope));
			if (m == null)
				fail(memberError(c, name), line);
			if (!m.isStatic)
				fail('"$name" no es static: se usa con un objeto de ${c.name}', line);
			return memberValue(m, null, line);
		}
		if (Std.isOfType(obj, TsNamespace))
		{
			var ns:TsNamespace = cast obj;
			if (ns.scope.vars.exists(name))
				return ns.scope.vars.get(name);
			return fail('El namespace ${ns.name} no tiene "$name"', line);
		}
		if (Std.isOfType(obj, TsType))
		{
			var t:TsType = cast obj;
			if (t.statics.exists(name))
				return t.statics.get(name);
			return fail('${t.name} no tiene "$name"', line);
		}
		var builtin:Dynamic = TsLib.method(this, obj, name);
		if (builtin != null)
			return builtin;
		if (!isHostObject(obj) && !Std.isOfType(obj, String) && !Std.isOfType(obj, Array))
			return fail('${typeName(obj)} no tiene "$name"', line);
		// un objeto de Haxe (o algo de String/Array de Haxe que TScript no tiene)
		try
		{
			return LangHost.getField(obj, name);
		}
		catch (e:Dynamic)
		{
			return fail(LangError.text(e), line);
		}
	}

	/** `objeto.nombre = valor` */
	public function setMember(obj:Dynamic, name:String, value:Dynamic, scope:TsScope, line:Int):Void
	{
		if (obj == null)
			fail('null no tiene "$name"', line);
		if (Std.isOfType(obj, TsObject))
		{
			var o:TsObject = cast obj;
			var m:TsMember = findMember(o.cls, name, classOf(scope));
			if (m == null)
				fail(memberError(o.cls, name), line);
			setMemberValue(m, o, value, line);
			return;
		}
		if (Std.isOfType(obj, TsClass))
		{
			var c:TsClass = cast obj;
			var m:TsMember = findMember(c, name, classOf(scope));
			if (m == null)
				fail(memberError(c, name), line);
			if (!m.isStatic)
				fail('"$name" no es static: se usa con un objeto de ${c.name}', line);
			setMemberValue(m, null, value, line);
			return;
		}
		if (Std.isOfType(obj, TsNamespace))
		{
			var ns:TsNamespace = cast obj;
			if (!ns.scope.vars.exists(name))
				fail('El namespace ${ns.name} no tiene "$name"', line);
			if (!ns.scope.isVar.exists(name))
				fail('No se le puede asignar un valor a ${ns.name}.$name', line);
			ns.scope.vars.set(name, value);
			return;
		}
		if (!isHostObject(obj))
			fail('No se puede cambiar "$name" de ${typeName(obj)}', line);
		try
		{
			LangHost.setField(obj, name, toHost(value));
		}
		catch (e:Dynamic)
		{
			fail(LangError.text(e), line);
		}
	}

	/** `objeto[índice]` */
	public function getIndex(obj:Dynamic, index:Dynamic, line:Int):Dynamic
	{
		if (Std.isOfType(obj, String))
		{
			var s:String = cast obj;
			if (Std.isOfType(index, TsRange))
			{
				var r:TsRange = cast index;
				checkRange(r, s.length, line);
				return s.substring(r.begin, r.end);
			}
			var i:Int = intIndex(index, line);
			if (i < 0 || i >= s.length)
				fail('El índice $i está fuera del texto (tiene ${s.length} letras)', line);
			return StringTools.fastCodeAt(s, i);
		}
		if (Std.isOfType(obj, Array))
		{
			var a:Array<Dynamic> = cast obj;
			if (Std.isOfType(index, TsRange))
			{
				var r:TsRange = cast index;
				checkRange(r, a.length, line);
				return a.slice(r.begin, r.end);
			}
			var i:Int = intIndex(index, line);
			if (i < 0 || i >= a.length)
				fail('El índice $i está fuera del array (tiene ${a.length})', line);
			return a[i];
		}
		if (Std.isOfType(obj, TsDict))
		{
			var d:TsDict = cast obj;
			if (!Std.isOfType(index, String))
				fail('Las claves de un diccionario son String, y recibió ${typeName(index)}', line);
			if (!d.has(index))
				fail('El diccionario no tiene la clave "$index"', line);
			return d.get(index);
		}
		if (Std.isOfType(obj, TsRange))
		{
			var range:TsRange = cast obj;
			if (Std.isOfType(index, TsRange))
			{
				var r:TsRange = cast index;
				checkRange(r, range.size(), line);
				return new TsRange(range.begin + r.begin, range.begin + r.end);
			}
			var i:Int = intIndex(index, line);
			if (i < 0 || i >= range.size())
				fail('El índice $i está fuera del range', line);
			return range.begin + i;
		}
		if (obj != null && Std.isOfType(obj, haxe.Constraints.IMap))
			return (cast obj : haxe.Constraints.IMap<Dynamic, Dynamic>).get(toHost(index));
		return fail('No se puede usar [] con ${typeName(obj)}', line);
	}

	public function setIndex(obj:Dynamic, index:Dynamic, value:Dynamic, line:Int):Void
	{
		if (Std.isOfType(obj, Array))
		{
			var a:Array<Dynamic> = cast obj;
			var i:Int = intIndex(index, line);
			if (i < 0 || i >= a.length)
				fail('El índice $i está fuera del array (tiene ${a.length}; para agregar usa push)', line);
			a[i] = value;
			return;
		}
		if (Std.isOfType(obj, TsDict))
		{
			if (!Std.isOfType(index, String))
				fail('Las claves de un diccionario son String, y recibió ${typeName(index)}', line);
			(cast obj : TsDict).set(index, value);
			return;
		}
		if (obj != null && Std.isOfType(obj, haxe.Constraints.IMap))
		{
			(cast obj : haxe.Constraints.IMap<Dynamic, Dynamic>).set(toHost(index), toHost(value));
			return;
		}
		if (Std.isOfType(obj, String))
			fail('Un String no se puede cambiar (se crea uno nuevo)', line);
		fail('No se puede usar [] con ${typeName(obj)}', line);
	}

	function intIndex(index:Dynamic, line:Int):Int
	{
		if (isInt(index))
			return index;
		if (isReal(index) && Math.ffloor(index) == index)
			return Std.int(index);
		return fail('El índice tiene que ser un Integer (o un Range), y recibió ${typeName(index)}', line);
	}

	function checkRange(r:TsRange, size:Int, line:Int):Void
	{
		if (r.begin < 0 || r.end > size || r.begin > r.end)
			fail('El range ${r.begin}:${r.end} está fuera (el tamaño es $size)', line);
	}

	function assign(target:TsExpr, op:String, valueExpr:TsExpr, scope:TsScope, line:Int):Void
	{
		var binary:String = op == '=' ? null : op.substr(0, op.length - 1);
		switch (target.e)
		{
			case EName(name):
				var value:Dynamic = eval(valueExpr, scope);
				if (binary != null)
					value = binop(binary, lookup(scope, name, line), value, line);
				assignName(scope, name, value, line);
			case ESuper(name):
				var cls:TsClass = classOf(scope);
				if (cls == null || cls.superClass == null)
					fail('"super" solo va dentro de una clase que hereda de otra', line);
				var m:TsMember = findMember(cls.superClass, name, cls);
				if (m == null)
					fail(memberError(cls.superClass, name), line);
				var value:Dynamic = eval(valueExpr, scope);
				if (binary != null)
					value = binop(binary, memberValue(m, selfOf(scope), line), value, line);
				setMemberValue(m, selfOf(scope), value, line);
			case EMember(objExpr, name):
				var obj:Dynamic = eval(objExpr, scope);
				var value:Dynamic = eval(valueExpr, scope);
				if (binary != null)
					value = binop(binary, getMember(obj, name, scope, line), value, line);
				setMember(obj, name, value, scope, line);
			case EIndex(objExpr, indexExpr):
				var obj:Dynamic = eval(objExpr, scope);
				var index:Dynamic = eval(indexExpr, scope);
				var value:Dynamic = eval(valueExpr, scope);
				if (binary != null)
					value = binop(binary, getIndex(obj, index, line), value, line);
				setIndex(obj, index, value, line);
			default:
				fail('No se le puede asignar un valor a esto', line);
		}
	}

	/** La variable del `for i in ...` (una que ya existe). */
	function assignTo(target:TsExpr, value:Dynamic, scope:TsScope, line:Int):Void
	{
		switch (target.e)
		{
			case EName(name):
				assignName(scope, name, value, line);
			case EMember(objExpr, name):
				setMember(eval(objExpr, scope), name, value, scope, line);
			default:
				fail('La variable del for tiene que ser un nombre', line);
		}
	}

	// ------------------------------------------------------------------
	// operadores
	// ------------------------------------------------------------------

	public static inline function isInt(v:Dynamic):Bool
		return v != null && Type.typeof(v) == TInt;

	public static inline function isReal(v:Dynamic):Bool
		return v != null && Type.typeof(v) == TFloat;

	public static inline function isNum(v:Dynamic):Bool
		return isInt(v) || isReal(v);

	function condition(value:Dynamic, line:Int):Bool
	{
		if (value != null && Std.isOfType(value, Bool))
			return value;
		return fail('La condición tiene que ser un Boolean (true o false), y es ${typeName(value)}', line);
	}

	function unop(op:String, a:Dynamic, line:Int):Dynamic
	{
		switch (op)
		{
			case 'not':
				if (Std.isOfType(a, Bool))
					return !(a : Bool);
				if (isInt(a))
				{
					var x:Int = a;
					return ~x;
				}
				return fail('"not" necesita un Boolean o un Integer, y recibió ${typeName(a)}', line);
			case '-':
				if (isInt(a))
				{
					var x:Int = a;
					return -x;
				}
				if (isReal(a))
				{
					var f:Float = a;
					return -f;
				}
				return fail('"-" necesita un número, y recibió ${typeName(a)}', line);
			default:
				if (isNum(a))
					return a;
				return fail('"+" necesita un número, y recibió ${typeName(a)}', line);
		}
	}

	static function floorDiv(x:Int, y:Int):Int
		return Std.int(Math.floor(x / y));

	public function binop(op:String, a:Dynamic, b:Dynamic, line:Int):Dynamic
	{
		switch (op)
		{
			case '+':
				if (Std.isOfType(a, String) || Std.isOfType(b, String))
					return toStr(a) + toStr(b);
				if (isInt(a) && isInt(b))
				{
					var x:Int = a;
					var y:Int = b;
					return x + y;
				}
				if (isNum(a) && isNum(b))
				{
					var x:Float = a;
					var y:Float = b;
					return x + y;
				}
				return fail('No se puede sumar ${typeName(a)} y ${typeName(b)}', line);
			case '-':
				if (isInt(a) && isInt(b))
				{
					var x:Int = a;
					var y:Int = b;
					return x - y;
				}
				if (isNum(a) && isNum(b))
				{
					var x:Float = a;
					var y:Float = b;
					return x - y;
				}
				return fail('No se puede restar ${typeName(a)} y ${typeName(b)}', line);
			case '*':
				if (isInt(a) && isInt(b))
				{
					var x:Int = a;
					var y:Int = b;
					return x * y;
				}
				if (isNum(a) && isNum(b))
				{
					var x:Float = a;
					var y:Float = b;
					return x * y;
				}
				return fail('No se puede multiplicar ${typeName(a)} y ${typeName(b)}', line);
			case '/':
				if (isNum(a) && isNum(b))
				{
					var x:Float = a;
					var y:Float = b;
					return x / y;
				}
				return fail('No se puede dividir ${typeName(a)} y ${typeName(b)}', line);
			case '//':
				if (isInt(a) && isInt(b))
				{
					var x:Int = a;
					var y:Int = b;
					if (y == 0)
						fail('División entera por cero', line);
					return floorDiv(x, y);
				}
				if (isNum(a) && isNum(b))
				{
					var x:Float = a;
					var y:Float = b;
					return Math.ffloor(x / y);
				}
				return fail('No se puede dividir ${typeName(a)} y ${typeName(b)}', line);
			case '%':
				if (isInt(a) && isInt(b))
				{
					var x:Int = a;
					var y:Int = b;
					if (y == 0)
						fail('Módulo por cero', line);
					return x - floorDiv(x, y) * y;
				}
				if (isNum(a) && isNum(b))
				{
					var x:Float = a;
					var y:Float = b;
					return x - Math.ffloor(x / y) * y;
				}
				return fail('No se puede usar % con ${typeName(a)} y ${typeName(b)}', line);
			case '^':
				if (isInt(a) && isInt(b) && (b : Int) >= 0)
				{
					var base:Int = a;
					var exponent:Int = b;
					var result:Int = 1;
					while (exponent > 0)
					{
						if (exponent & 1 == 1)
							result = result * base;
						base = base * base;
						exponent >>= 1;
					}
					return result;
				}
				if (isNum(a) && isNum(b))
					return Math.pow(a, b);
				return fail('No se puede usar ^ con ${typeName(a)} y ${typeName(b)}', line);
			case '==':
				return equals(a, b);
			case '!=':
				return !equals(a, b);
			case '<':
				return compare(a, b, line) < 0;
			case '<=':
				return compare(a, b, line) <= 0;
			case '>':
				return compare(a, b, line) > 0;
			case '>=':
				return compare(a, b, line) >= 0;
			case ':':
				var from:Int = intIndex(a, line);
				var to:Int = intIndex(b, line);
				return new TsRange(from, to);
			case 'and' | 'or' | 'xor':
				if (Std.isOfType(a, Bool) && Std.isOfType(b, Bool))
				{
					var x:Bool = a;
					var y:Bool = b;
					return op == 'and' ? (x && y) : (op == 'or' ? (x || y) : (x != y));
				}
				if (isInt(a) && isInt(b))
				{
					var x:Int = a;
					var y:Int = b;
					return op == 'and' ? (x & y) : (op == 'or' ? (x | y) : (x ^ y));
				}
				return fail('"$op" necesita dos Boolean o dos Integer, y recibió ${typeName(a)} y ${typeName(b)}', line);
			default:
				return fail('Operador desconocido: $op', line);
		}
	}

	public function equals(a:Dynamic, b:Dynamic):Bool
	{
		if (a == null || b == null)
			return a == null && b == null;
		if (isNum(a) && isNum(b))
			return (a : Float) == (b : Float);
		if (Std.isOfType(a, String) || Std.isOfType(b, String))
			return Std.isOfType(a, String) && Std.isOfType(b, String) && (a : String) == (b : String);
		if (Std.isOfType(a, Bool) || Std.isOfType(b, Bool))
			return Std.isOfType(a, Bool) && Std.isOfType(b, Bool) && (a : Bool) == (b : Bool);
		if (Std.isOfType(a, Array) && Std.isOfType(b, Array))
		{
			var x:Array<Dynamic> = cast a;
			var y:Array<Dynamic> = cast b;
			if (x.length != y.length)
				return false;
			for (i in 0...x.length)
				if (!equals(x[i], y[i]))
					return false;
			return true;
		}
		if (Std.isOfType(a, TsDict) && Std.isOfType(b, TsDict))
		{
			var x:TsDict = cast a;
			var y:TsDict = cast b;
			if (x.keys.length != y.keys.length)
				return false;
			for (k in x.keys)
				if (!y.has(k) || !equals(x.get(k), y.get(k)))
					return false;
			return true;
		}
		if (Std.isOfType(a, TsRange) && Std.isOfType(b, TsRange))
			return (cast a : TsRange).begin == (cast b : TsRange).begin && (cast a : TsRange).end == (cast b : TsRange).end;
		if (Std.isOfType(a, TsMethod) && Std.isOfType(b, TsMethod))
			return (cast a : TsMethod).fn == (cast b : TsMethod).fn && (cast a : TsMethod).self == (cast b : TsMethod).self;
		if (Std.isOfType(a, TsFunction) && Std.isOfType(b, TsFunction))
		{
			var x:TsFunction = cast a;
			var y:TsFunction = cast b;
			if (x == y)
				return true;
			if (!x.isLambda || !y.isLambda || x.decl != y.decl)
				return false;
			for (i in 0...x.closureValues.length)
				if (!equals(x.closureValues[i], y.closureValues[i]))
					return false;
			return true;
		}
		return a == b;
	}

	public function compare(a:Dynamic, b:Dynamic, line:Int):Int
	{
		if (isNum(a) && isNum(b))
		{
			var x:Float = a;
			var y:Float = b;
			return x < y ? -1 : (x > y ? 1 : 0);
		}
		if (Std.isOfType(a, String) && Std.isOfType(b, String))
		{
			var x:String = a;
			var y:String = b;
			return x < y ? -1 : (x > y ? 1 : 0);
		}
		if (Std.isOfType(a, Array) && Std.isOfType(b, Array))
		{
			var x:Array<Dynamic> = cast a;
			var y:Array<Dynamic> = cast b;
			var n:Int = x.length < y.length ? x.length : y.length;
			for (i in 0...n)
			{
				var c:Int = compare(x[i], y[i], line);
				if (c != 0)
					return c;
			}
			return x.length < y.length ? -1 : (x.length > y.length ? 1 : 0);
		}
		return fail('No se pueden ordenar ${typeName(a)} y ${typeName(b)}', line);
	}

	// ------------------------------------------------------------------
	// valores
	// ------------------------------------------------------------------

	/** Si es un valor propio de TScript (no un objeto de Haxe). */
	public static function isTsValue(v:Dynamic):Bool
	{
		return v == null || Std.isOfType(v, TsObject) || Std.isOfType(v, TsClass) || Std.isOfType(v, TsFunction) || Std.isOfType(v, TsMethod)
			|| Std.isOfType(v, TsDict) || Std.isOfType(v, TsRange) || Std.isOfType(v, TsType) || Std.isOfType(v, TsNamespace);
	}

	/** Un objeto (o clase) de Haxe: no es de TScript ni un valor básico. */
	public static function isHostObject(v:Dynamic):Bool
	{
		if (v == null || isTsValue(v) || Std.isOfType(v, String) || Std.isOfType(v, Array) || Std.isOfType(v, Bool) || isNum(v))
			return false;
		return true;
	}

	/** El nombre del tipo de TScript de un valor (para los errores). */
	public function typeName(v:Dynamic):String
	{
		if (v == null)
			return 'null';
		if (Std.isOfType(v, Bool))
			return 'Boolean';
		if (isInt(v))
			return 'Integer';
		if (isReal(v))
			return 'Real';
		if (Std.isOfType(v, String))
			return 'String';
		if (Std.isOfType(v, Array))
			return 'Array';
		if (Std.isOfType(v, TsDict))
			return 'Dictionary';
		if (Std.isOfType(v, TsFunction) || Std.isOfType(v, TsMethod))
			return 'Function';
		if (Std.isOfType(v, TsRange))
			return 'Range';
		if (Std.isOfType(v, TsType) || Std.isOfType(v, TsClass))
			return 'Type';
		if (Std.isOfType(v, TsNamespace))
			return 'namespace';
		if (Std.isOfType(v, TsObject))
			return (cast v : TsObject).cls.name;
		return LangHost.typeName(v);
	}

	/** Un valor como texto, como lo hace TScript (`String(valor)`, print y `"..." + valor`). */
	public function toStr(v:Dynamic, depth:Int = 0):String
	{
		if (v == null)
			return 'null';
		if (Std.isOfType(v, String))
			return v;
		if (Std.isOfType(v, Bool))
			return (v : Bool) ? 'true' : 'false';
		if (isInt(v))
			return Std.string(v);
		if (isReal(v))
			return realToString(v);
		if (depth > 50)
			return '...';
		if (Std.isOfType(v, Array))
		{
			var a:Array<Dynamic> = cast v;
			return '[' + [for (item in a) toStr(item, depth + 1)].join(',') + ']';
		}
		if (Std.isOfType(v, TsDict))
		{
			var d:TsDict = cast v;
			return '{' + [for (k in d.keys) k + ':' + toStr(d.get(k), depth + 1)].join(',') + '}';
		}
		return Std.string(v);
	}

	public static function realToString(f:Float):String
	{
		if (Math.isNaN(f))
			return 'NaN';
		if (!Math.isFinite(f))
			return f > 0 ? 'Infinity' : '-Infinity';
		if (f == Math.ffloor(f) && Math.abs(f) < 1e15)
			return haxe.Int64.toStr(haxe.Int64.fromFloat(f));
		return Std.string(f);
	}

	/** Un valor de TScript para pasárselo a Haxe: los diccionarios son objetos y las funciones, funciones de Haxe. */
	public function toHost(v:Dynamic):Dynamic
	{
		if (v == null)
			return null;
		if (Std.isOfType(v, TsDict))
		{
			var d:TsDict = cast v;
			var o:Dynamic = {};
			for (k in d.keys)
				Reflect.setField(o, k, toHost(d.get(k)));
			return o;
		}
		if (Std.isOfType(v, TsFunction) || Std.isOfType(v, TsMethod))
		{
			var me:TsInterp = this;
			var fn:Dynamic = v;
			return Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic return me.toHost(me.callFromHost(fn, args)));
		}
		if (Std.isOfType(v, Array))
		{
			var a:Array<Dynamic> = cast v;
			for (item in a)
				if (item != null && (Std.isOfType(item, TsDict) || Std.isOfType(item, TsFunction) || Std.isOfType(item, TsMethod) || Std.isOfType(item, TsRange)))
					return [for (x in a) toHost(x)];
			return a;
		}
		if (Std.isOfType(v, TsRange))
		{
			var r:TsRange = cast v;
			return [for (i in r.begin...r.end) i];
		}
		return v;
	}
}
