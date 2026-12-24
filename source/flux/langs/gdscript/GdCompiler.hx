package flux.langs.gdscript;

import flux.langs.gdscript.GdAst;
import flux.langs.gdscript.GdClass;
import flux.langs.gdscript.GdLib;
import flux.langs.gdscript.GdMethods;
import flux.langs.gdscript.GdType;
import flux.langs.gdscript.GdValues;

/** Una variable de una función, al compilar. */
class GdLocal
{
	public var slot:Int;

	/** Lo que se sabe del valor */
	public var type:GdConv;

	/** A qué se convierte lo que se guarda (`var x: int`) */
	public var conv:GdConv;

	public var isConst:Bool = false;

	public function new(slot:Int, type:GdConv, conv:GdConv)
	{
		this.slot = slot;
		this.type = type;
		this.conv = conv;
	}
}

private typedef GdLoop =
{
	var breaks:Array<GdOp>;
	var continues:Array<GdOp>;
}

/** Una función mientras se compila. */
class GdScope
{
	public var fn:GdFunc;

	/** La función de afuera, en una lambda */
	public var outer:GdScope;

	public var blocks:Array<Map<String, GdLocal>> = [new Map()];
	public var loops:Array<GdLoop> = [];

	/** La variable de la que es set o get: adentro se usa directo */
	public var accessorOf:String = null;

	/** Los await de una expresión se pueden sacar antes: solo en las instrucciones */
	public var canAwait:Bool = true;

	public function new(fn:GdFunc, ?outer:GdScope)
	{
		this.fn = fn;
		this.outer = outer;
	}

	public function find(name:String):GdLocal
	{
		var i:Int = blocks.length;
		while (--i >= 0)
		{
			var local:GdLocal = blocks[i].get(name);
			if (local != null)
				return local;
		}
		return null;
	}

	public inline function newSlot():Int
		return fn.slots++;
}

/** GDScript para Flux: pasa las clases de un archivo (GdAst) a funciones de Haxe. */
class GdCompiler
{
	var interp:GdInterp;
	var file:String;
	var cls:GdClass;
	var scope:GdScope = null;
	var line:Int = 0;

	/** Los nombres del enum que se está calculando */
	var siblings:Map<String, GdConst> = null;

	function new(interp:GdInterp, file:String, cls:GdClass)
	{
		this.interp = interp;
		this.file = file;
		this.cls = cls;
	}

	function fail(message:String, ?at:Int):LangError
		return new LangError(message, at != null ? at : line, file);

	// ---------- clases ----------

	/**
	 * Crea las clases de un archivo, todavía vacías: así una puede usar otra que está más abajo (o en otro archivo
	 * que también usa esta).
	 */
	public static function declare(interp:GdInterp, def:GdClassDef, file:String, outer:GdClass):GdClass
	{
		var cls:GdClass = new GdClass(interp, def.name != null ? def.name : haxe.io.Path.withoutExtension(haxe.io.Path.withoutDirectory(file)), file, def,
			outer);
		for (inner in def.classes)
		{
			if (cls.classes.exists(inner.name))
				throw new LangError('Hay dos clases que se llaman "${inner.name}"', inner.line, file);
			cls.classes.set(inner.name, declare(interp, inner, file, cls));
		}
		return cls;
	}

	/** Les pone todo lo que tienen. */
	public static function define(interp:GdInterp, cls:GdClass):Void
	{
		link(interp, cls);
		body(interp, cls);
	}

	/** Lo que extiende, sus variables y sus funciones (sin compilarlas). */
	static function link(interp:GdInterp, cls:GdClass):Void
	{
		if (cls.linked)
		{
			if (cls.linking)
				throw new LangError('La clase "${cls.name}" se extiende a sí misma', cls.def.line, cls.file);
			return;
		}
		cls.linked = true;
		cls.linking = true;
		new GdCompiler(interp, cls.file, cls).linkClass();
		cls.linking = false;
		for (inner in cls.def.classes)
			link(interp, cls.classes.get(inner.name));
	}

	static function body(interp:GdInterp, cls:GdClass):Void
	{
		if (cls.compiled)
			return;
		cls.compiled = true;
		if (cls.parent != null && cls.parent.file == cls.file)
			body(interp, cls.parent);
		new GdCompiler(interp, cls.file, cls).compileClass();
		for (inner in cls.def.classes)
			body(interp, cls.classes.get(inner.name));
	}

	function linkClass():Void
	{
		var def:GdClassDef = cls.def;
		line = def.line;
		if (cls.parent == null) // (si no, es más código para un script que ya está)
			findParent();
		if (cls.parent != null)
		{
			cls.native = cls.parent.native;
			cls.members = cls.parent.members.copy();
			cls.memberByName = [for (member in cls.members) member.name => member];
		}

		var used:Map<String, Int> = new Map();
		function take(name:String, at:Int):Void
		{
			if (used.exists(name))
				throw fail('"$name" está dos veces en la clase (la otra está en la línea ${used.get(name)})', at);
			used.set(name, at);
		}

		for (e in def.enums)
			defineEnum(e, take);
		for (v in def.consts)
		{
			take(v.name, v.line);
			defineConst(v);
		}
		for (s in def.signals)
		{
			take(s.name, s.line);
			cls.signals.set(s.name, true);
		}
		for (v in def.vars)
		{
			take(v.name, v.line);
			if (v.isStatic)
			{
				var cell:GdCell = new GdCell();
				cell.defined = true;
				cell.type = convOf(v.type);
				cell.value = v.type != null ? GdType.initial(v.type.name) : null;
				cls.statics.set(v.name, cell);
				continue;
			}
			var member:GdMember = new GdMember(v, cls.members.length);
			member.type = convOf(v.type);
			member.owner = cls;
			cls.members.push(member);
			cls.memberByName.set(v.name, member);
		}
		for (f in def.funcs)
		{
			take(f.name, f.line);
			cls.methods.set(f.name, header(f));
			if (f.name == '_input' || f.name == '_unhandled_input' || f.name == '_unhandled_key_input')
				interp.wantsInput = true;
			else if (f.name == '_draw')
				interp.warn('_draw() no se usa en este juego: para dibujar están ColorRect, Sprite2D y Label');
		}
	}

	function findParent():Void
	{
		var def:GdClassDef = cls.def;
		if (def.parentPath != null)
		{
			var loaded:Dynamic = interp.loadScript(def.parentPath, file);
			if (loaded == null)
				throw fail('No existe el script "${def.parentPath}" que extiende');
			if (def.parent != null)
				for (name in def.parent.name.split('.'))
				{
					loaded = (cast loaded : GdClass).classes.get(name);
					if (loaded == null)
						throw fail('No existe la clase "$name" en "${def.parentPath}"');
				}
			cls.parent = cast loaded;
			link(interp, cls.parent);
			cls.baseName = cls.parent.name;
			return;
		}
		if (def.parent == null)
			return;
		var name:String = def.parent.name;
		cls.baseName = name;
		var found:Dynamic = findScriptClass(name.split('.'));
		if (found != null)
		{
			cls.parent = cast found;
			link(interp, cls.parent);
			return;
		}
		if (GdInterp.isPlainNode(name, cls.outer == null))
			return;
		cls.native = interp.nativeClass(name);
		if (cls.native == null)
			throw fail('No existe la clase "$name" que extiende ${cls.name}');
	}

	/** Una clase de un script por su nombre: de esta, de las de afuera o con class_name. */
	function findScriptClass(names:Array<String>):GdClass
	{
		var found:GdClass = null;
		var at:GdClass = cls;
		while (at != null && found == null)
		{
			var owner:GdClass = at;
			while (owner != null && found == null)
			{
				found = owner.classes.get(names[0]);
				owner = owner.parent;
			}
			if (found == cls && names.length == 1) // class A extends A: la de afuera
				found = null;
			at = at.outer;
		}
		if (found == null)
			found = interp.globalClass(names[0], file);
		for (i in 1...names.length)
			if (found != null)
				found = found.classes.get(names[i]);
		return found;
	}

	function defineEnum(e:GdEnumDef, take:(name:String, at:Int) -> Void):Void
	{
		var inside:Map<String, GdConst> = new Map();
		var made:Array<GdConst> = [];
		for (i in 0...e.names.length)
		{
			var before:GdConst = i > 0 ? made[i - 1] : null;
			var expr:GdExpr = e.values[i];
			var constant:GdConst = new GdConst(e.names[i]);
			constant.type = CInt;
			constant.make = expr != null ? function():Dynamic return GdOps.toInt(evalConst(expr, e.line,
				inside)) : function():Dynamic return before != null ? (before.get() : Int) + 1 : 0;
			made.push(constant);
			inside.set(constant.name, constant);
			if (e.name == null)
			{
				take(constant.name, e.line);
				cls.consts.set(constant.name, constant);
			}
		}
		if (e.name == null)
			return;
		take(e.name, e.line);
		var all:GdConst = new GdConst(e.name);
		all.members = inside;
		all.make = function():Dynamic return GdDict.of([for (constant in made) constant.name], [for (constant in made) constant.get()]);
		cls.consts.set(e.name, all);
	}

	function defineConst(v:GdVarDef):Void
	{
		var constant:GdConst = new GdConst(v.name);
		var type:GdConv = convOf(v.type);
		constant.type = type;
		constant.expr = v.value;
		constant.make = function():Dynamic return GdInterp.convert(type, evalConst(v.value, v.line));
		cls.consts.set(v.name, constant);
	}

	/** El valor de una constante, calculado con las otras de la clase (y con las del mismo enum). */
	function evalConst(e:GdExpr, at:Int, ?siblings:Map<String, GdConst>):Dynamic
	{
		var fn:GdFunc = new GdFunc('const', cls, at);
		var compiler:GdCompiler = new GdCompiler(interp, file, cls);
		compiler.scope = new GdScope(fn);
		compiler.scope.canAwait = false;
		compiler.siblings = siblings;
		compiler.line = at;
		fn.isStatic = true;
		var eval:GdEval = compiler.expr(e);
		try
			return eval(new GdFrame(fn, null))
		catch (error:Dynamic)
			throw Std.isOfType(error, LangError) ? error : fail(LangError.text(error), at);
	}

	function header(def:GdFuncDef):GdFunc
	{
		var fn:GdFunc = new GdFunc(def.name, cls, def.line);
		fn.def = def;
		fn.isStatic = def.isStatic;
		fn.isLambda = def.isLambda;
		fn.returnType = convOf(def.returnType);
		fn.rest = def.rest != null;
		for (param in def.params)
		{
			fn.paramNames.push(param.name);
			fn.paramTypes.push(convOf(param.type));
			if (param.value == null)
			{
				if (fn.minArgs < fn.paramNames.length - 1)
					throw fail('En ${def.name}(), "${param.name}" necesita un valor por defecto porque el de antes tiene uno', def.line);
				fn.minArgs = fn.paramNames.length;
			}
		}
		return fn;
	}

	static function convOf(type:GdTypeRef):GdConv
		return type != null ? GdType.conversion(type.name) : CNone;

	function compileClass():Void
	{
		var def:GdClassDef = cls.def;
		for (f in def.funcs)
			compileFunc(cls.methods.get(f.name), f);

		var starts:Array<GdStmt> = [];
		var readies:Array<GdStmt> = [];
		var statics:Array<GdStmt> = [];
		for (v in def.vars)
		{
			if (v.setter != null)
				cls.memberByName.get(v.name).setter = accessor(v.setter, v.name);
			else if (v.setterName != null)
				cls.memberByName.get(v.name).setter = namedAccessor(v.setterName, v);
			if (v.getter != null)
				cls.memberByName.get(v.name).getter = accessor(v.getter, v.name);
			else if (v.getterName != null)
				cls.memberByName.get(v.name).getter = namedAccessor(v.getterName, v);
			if (v.value != null)
				(v.isStatic ? statics : v.onready ? readies : starts).push(new GdStmt(v.line, SAssign(EName(v.name), null, v.value)));
		}
		cls.init = initializer('variables', starts);
		cls.ready = initializer('@onready', readies);
		cls.staticInit = initializer('variables static', statics);
	}

	function namedAccessor(name:String, v:GdVarDef):GdFunc
	{
		var fn:GdFunc = cls.findMethod(name);
		if (fn == null)
			throw fail('No existe la función "$name" de la variable "${v.name}"', v.line);
		return fn;
	}

	function accessor(def:GdFuncDef, name:String):GdFunc
	{
		var fn:GdFunc = header(def);
		compileFunc(fn, def, null, name);
		return fn;
	}

	function initializer(name:String, list:Array<GdStmt>):GdFunc
	{
		if (list.length == 0)
			return null;
		var fn:GdFunc = new GdFunc(name, cls, list[0].line);
		scope = new GdScope(fn);
		scope.accessorOf = '*'; // los valores del principio no pasan por set
		for (stmt in list)
			statement(stmt);
		scope = null;
		return fn;
	}

	function compileFunc(fn:GdFunc, def:GdFuncDef, ?outer:GdScope, ?accessorOf:String):Void
	{
		var saved:GdScope = scope;
		var savedLine:Int = line;
		scope = new GdScope(fn, outer);
		scope.accessorOf = accessorOf;
		if (accessorOf == null && outer == null)
			for (v in cls.def.vars) // set = funcion: adentro de esa función también se usa directo
				if (v.setterName == def.name || v.getterName == def.name)
					scope.accessorOf = v.name;
		for (param in def.params)
		{
			var conv:GdConv = convOf(param.type);
			declareLocal(param.name, param.inferred ? typeOf(param.value) : conv, conv);
		}
		if (def.rest != null)
			declareLocal(def.rest, COther, CNone);
		line = def.line;
		scope.canAwait = false;
		fn.defaults = [for (param in def.params) param.value != null ? expr(param.value) : null];
		scope.canAwait = true;
		if (def.name == '_init' && outer == null)
			fn.callsSuper = usesSuper(def.body);
		block(def.body, false);
		scope = saved;
		line = savedLine;
	}

	/** _init llama a super(...) */
	static function usesSuper(list:Array<GdStmt>):Bool
	{
		for (stmt in list)
			switch (stmt.def)
			{
				case SExpr(ESuper(name, _)) if (name == null || name == '_init'):
					return true;
				case SIf(_, body, orelse):
					if (usesSuper(body) || (orelse != null && usesSuper(orelse)))
						return true;
				default:
			}
		return false;
	}

	// ---------- variables ----------

	function declareLocal(name:String, type:GdConv, conv:GdConv):GdLocal
	{
		var local:GdLocal = new GdLocal(scope.newSlot(), type, conv);
		scope.blocks[scope.blocks.length - 1].set(name, local);
		return local;
	}

	/** Una variable de esta función; en una lambda, también las de afuera (se copia el valor). */
	function findLocal(name:String, ?at:GdScope):GdLocal
	{
		if (at == null)
			at = scope;
		var local:GdLocal = at.find(name);
		if (local != null || at.outer == null)
			return local;
		var outside:GdLocal = findLocal(name, at.outer);
		if (outside == null)
			return null;
		local = new GdLocal(at.newSlot(), outside.type, outside.conv);
		at.blocks[0].set(name, local);
		at.fn.captureFrom.push(outside.slot);
		at.fn.captureTo.push(local.slot);
		return local;
	}

	// ---------- lo que se sabe de cada valor ----------

	/** El tipo de una expresión sin calcularla (CNone: puede ser cualquiera). Solo importa para las divisiones. */
	function typeOf(e:GdExpr):GdConv
	{
		if (e == null)
			return CNone;
		switch (e)
		{
			case EConst(value):
				return GdOps.isInt(value) ? CInt : GdOps.isString(value) ? CString : Std.isOfType(value, Bool) ? CBool : CNone;
			case EFloat(_):
				return CFloat;
			case EName(name):
				var local:GdLocal = scope != null ? findLocalType(name, scope) : null;
				if (local != null)
					return local.type;
				var member:GdMember = cls.memberByName.get(name);
				if (member != null)
					return memberType(member);
				var constant:GdConst = findConst(name);
				if (constant != null)
					return constType(constant);
				var cell:GdCell = findStaticCell(name);
				if (cell != null)
					return cell.type;
				if (GdLib.constants.exists(name))
					return GdOps.isInt(GdLib.constants.get(name)) ? CInt : CFloat;
				return GdHost.intNames.exists(name) ? CInt : CNone;
			case EField(EName(name), field):
				var constant:GdConst = findLocalType(name, scope) == null ? findConst(name) : null;
				if (constant != null && constant.members != null && constant.members.exists(field))
					return CInt;
				return GdHost.intNames.exists(field) ? CInt : CNone;
			case EField(ESelf, name):
				return typeOf(EName(name));
			case EField(_, name):
				return GdHost.intNames.exists(name) ? CInt : CNone;
			case EUnop(op, e):
				return op == 'not' ? CBool : op == '~' ? CInt : typeOf(e);
			case EAnd(_, _) | EOr(_, _) | EIs(_, _, _) | EIn(_, _, _):
				return CBool;
			case ETernary(_, a, b):
				var type:GdConv = typeOf(a);
				return type == typeOf(b) ? type : CNone;
			case EBinop(op, a, b):
				return binopType(op, typeOf(a), typeOf(b));
			case EAs(_, type):
				return convOf(type);
			case ECall(EName(name), args):
				if (scope != null && findLocalType(name, scope) != null)
					return CNone;
				var fn:GdFunc = cls.findMethod(name);
				if (fn != null)
					return fn.returnType;
				var builtin:GdBuiltin = GdLib.functions.get(name);
				if (builtin != null)
				{
					if (!builtin.sameType)
						return builtin.type;
					var type:GdConv = args.length > 0 ? typeOf(args[0]) : CNone;
					for (i in 1...args.length)
						type = joinNumbers(type, typeOf(args[i]));
					return type;
				}
				return GdLib.types.exists(name) ? GdType.conversion(name) : CNone;
			case ECall(EField(obj, name), _):
				if (GdText.INTS.indexOf(name) >= 0)
					return CInt;
				return name == 'length' && typeOf(obj) == CString ? CInt : name == 'to_float' ? CFloat : CNone;
			default:
				return CNone;
		}
	}

	/** Como findLocal, sin anotar que la lambda la usa. */
	static function findLocalType(name:String, at:GdScope):GdLocal
	{
		while (at != null)
		{
			var local:GdLocal = at.find(name);
			if (local != null)
				return local;
			at = at.outer;
		}
		return null;
	}

	static function joinNumbers(a:GdConv, b:GdConv):GdConv
		return a == CFloat || b == CFloat ? CFloat : a == CInt && b == CInt ? CInt : CNone;

	static function binopType(op:String, a:GdConv, b:GdConv):GdConv
	{
		return switch (op)
		{
			case '==' | '!=' | '<' | '>' | '<=' | '>=': CBool;
			case '&' | '|' | '^' | '<<' | '>>': CInt;
			case '%': a == CString ? CString : joinNumbers(a, b);
			case '+': a == CString || b == CString ? CString : joinNumbers(a, b);
			// con un Vector2 (o algo que no se sabe) el resultado puede no ser un número
			case '-' | '*' | '/' | '**': (a == CInt || a == CFloat) && (b == CInt || b == CFloat) ? joinNumbers(a, b) : CNone;
			default: CNone;
		}
	}

	function constType(constant:GdConst):GdConv
	{
		if (constant.type != CNone || constant.expr == null || constant.typed)
			return constant.type;
		constant.typed = true;
		return constant.type = typeOf(constant.expr);
	}

	/** Una variable sin tipo que siempre guarda enteros es un entero (`var puntos = 0`, `puntos += 1`). */
	function memberType(member:GdMember):GdConv
	{
		if (member.type != CNone)
			return member.type;
		if (member.guessed != null)
			return member.guessed;
		member.guessed = CInt; // mientras se mira, se supone que sí
		var owner:GdCompiler = new GdCompiler(interp, file, member.owner);
		owner.scope = new GdScope(new GdFunc('', member.owner, 0));
		var type:GdConv = owner.typeOf(member.def.value);
		if (type == CInt && !member.def.inferred)
			for (f in member.owner.def.funcs)
				if (!owner.staysInt(member.name, f.body, [for (param in f.params) param.name => convOf(param.type)]))
				{
					type = CNone;
					break;
				}
		return member.guessed = type;
	}

	/** Cuántas variables se están mirando a la vez en staysInt (una puede depender de otra, y esa de otra...). */
	static var guessing:Int = 0;

	/** Si todo lo que se le guarda a `name` en esas instrucciones es entero. */
	function staysInt(name:String, list:Array<GdStmt>, ?locals:Map<String, GdConv>):Bool
	{
		if (list == null)
			return true;
		var block:Map<String, GdLocal> = new Map();
		if (locals != null)
			for (local => type in locals)
				block.set(local, new GdLocal(0, type, CNone));
		scope.blocks.push(block);
		var ok:Bool = true;
		for (i in 0...list.length)
		{
			ok = switch (list[i].def)
			{
				case SVar(v):
					if (v.name == name) // desde acá es otra
						break;
					block.set(v.name, new GdLocal(0, guessLocal(v, list.slice(i + 1)), CNone));
					true;
				case SAssign(EName(target) | EField(ESelf, target), op, value) if (target == name):
					op == null ? typeOf(value) == CInt : binopType(op, CInt, typeOf(value)) == CInt;
				case SIf(_, body, orelse): staysInt(name, body) && staysInt(name, orelse);
				case SWhile(_, body): staysInt(name, body);
				case SFor(item, type, iter, body): item == name || staysInt(name, body, [item => type != null ? convOf(type) : itemType(iter)]);
				case SMatch(_, branches): Lambda.foreach(branches, function(branch) return staysInt(name, branch.body));
				default: true;
			}
			if (!ok)
				break;
		}
		scope.blocks.pop();
		return ok;
	}

	/** El tipo de una variable de una función (con lo que se le guarda en `rest`). */
	function guessLocal(v:GdVarDef, rest:Array<GdStmt>):GdConv
	{
		if (v.type != null)
			return convOf(v.type);
		var type:GdConv = typeOf(v.value);
		if (type != CInt || v.inferred || v.isConst)
			return type == CInt || v.inferred || v.isConst ? type : CNone;
		if (guessing >= 3)
			return CNone;
		guessing++;
		scope.blocks.push([v.name => new GdLocal(0, CInt, CNone)]);
		var ok:Bool = staysInt(v.name, rest);
		scope.blocks.pop();
		guessing--;
		return ok ? CInt : CNone;
	}

	/** El tipo de lo que da un `for`. */
	function itemType(iter:GdExpr):GdConv
	{
		return switch (iter)
		{
			case ECall(EName('range'), _): CInt;
			default: typeOf(iter) == CInt ? CInt : CNone;
		}
	}

	function findConst(name:String):GdConst
	{
		if (siblings != null && siblings.exists(name))
			return siblings.get(name);
		var at:GdClass = cls;
		while (at != null)
		{
			var owner:GdClass = at;
			while (owner != null)
			{
				var constant:GdConst = owner.consts.get(name);
				if (constant != null)
					return constant;
				owner = owner.parent;
			}
			at = at.outer;
		}
		return null;
	}

	function findStaticCell(name:String):GdCell
	{
		var at:GdClass = cls;
		while (at != null)
		{
			var cell:GdCell = at.findCell(name);
			if (cell != null)
				return cell;
			at = at.outer;
		}
		return null;
	}

	/** Una clase de adentro de esta, de la que extiende o de las de afuera. */
	function findInner(name:String):GdClass
	{
		var at:GdClass = cls;
		while (at != null)
		{
			var owner:GdClass = at;
			while (owner != null)
			{
				var inner:GdClass = owner.classes.get(name);
				if (inner != null)
					return inner;
				owner = owner.parent;
			}
			if (at.def.name == name) // class_name, o su propio nombre
				return at;
			at = at.outer;
		}
		return null;
	}

	// ---------- instrucciones ----------

	function emit(kind:GdOpKind, ?eval:GdEval, slot:Int = -1):GdOp
	{
		var op:GdOp = new GdOp(kind, line, eval, slot);
		scope.fn.code.push(op);
		return op;
	}

	inline function here():Int
		return scope.fn.code.length;

	function block(list:Array<GdStmt>, own:Bool = true):Void
	{
		if (own)
			scope.blocks.push(new Map());
		for (i in 0...list.length)
		{
			switch (list[i].def)
			{
				case SVar(v):
					line = list[i].line;
					localVar(v, list.slice(i + 1));
				default:
					statement(list[i]);
			}
		}
		if (own)
			scope.blocks.pop();
	}

	function localVar(v:GdVarDef, rest:Array<GdStmt>):Void
	{
		var value:GdExpr = v.value != null ? lift(v.value) : null;
		var eval:GdEval;
		var conv:GdConv = convOf(v.type);
		var type:GdConv = conv;
		if (value != null)
		{
			eval = expr(value);
			if (v.type == null)
				type = guessLocal(v, rest);
		}
		else
			eval = initial(v.type);
		var local:GdLocal = declareLocal(v.name, type, v.inferred ? type : conv);
		local.isConst = v.isConst;
		var slot:Int = local.slot;
		conv = local.conv;
		emit(OEval, conv == CNone || conv == COther ? function(fr) return fr.vars[slot] = eval(fr) : function(fr) return fr.vars[slot] = GdInterp.convert(conv,
			eval(fr)));
	}

	/** El valor de `var x: Tipo` sin nada. */
	static function initial(type:GdTypeRef):GdEval
	{
		if (type == null)
			return function(_) return null;
		if (GdType.isFresh(type.name))
			return function(_) return GdType.initial(type.name);
		var value:Dynamic = GdType.initial(type.name);
		return function(_) return value;
	}

	function statement(stmt:GdStmt):Void
	{
		line = stmt.line;
		switch (stmt.def)
		{
			case SPass:
			case SVar(v):
				localVar(v, []);
			case SExpr(e):
				e = lift(e);
				switch (e)
				{
					case ETemp(_): // `await algo` solo: ya se hizo
					default:
						emit(OEval, expr(e));
				}
			case SAssign(target, op, value):
				assign(target, op, value);
			case SIf(cond, body, orelse):
				var ends:Array<GdOp> = [];
				while (true)
				{
					var skip:GdOp = emit(OJumpFalse, expr(lift(cond)));
					block(body);
					if (orelse == null)
					{
						skip.to = here();
						break;
					}
					ends.push(emit(OJump));
					skip.to = here();
					var next:GdStmt = orelse.length == 1 ? orelse[0] : null;
					switch (next != null ? next.def : null)
					{
						case SIf(cond2, body2, orelse2): // elif
							line = next.line;
							cond = cond2;
							body = body2;
							orelse = orelse2;
						default:
							block(orelse);
							break;
					}
				}
				for (end in ends)
					end.to = here();
			case SWhile(cond, body):
				var top:Int = here();
				var out:GdOp = emit(OJumpFalse, expr(lift(cond)));
				loop(body, top);
				out.to = here();
			case SFor(name, type, iter, body):
				forLoop(name, type, iter, body);
			case SMatch(e, branches):
				match(e, branches);
			case SReturn(e):
				var conv:GdConv = scope.fn.returnType;
				if (e == null)
					emit(OReturn);
				else
				{
					var eval:GdEval = expr(lift(e));
					emit(OReturn, conv == CNone || conv == COther ? eval : function(fr) return GdInterp.convert(conv, eval(fr)));
				}
			case SBreak | SContinue:
				if (scope.loops.length == 0)
					throw fail(stmt.def == SBreak ? '"break" va adentro de un for o un while' : '"continue" va adentro de un for o un while');
				var jump:GdOp = emit(stmt.def == SContinue ? OLoop : OJump);
				var loop:GdLoop = scope.loops[scope.loops.length - 1];
				(stmt.def == SBreak ? loop.breaks : loop.continues).push(jump);
			case SAssert(cond, message):
				var test:GdEval = expr(lift(cond));
				var text:GdEval = message != null ? expr(message) : null;
				emit(OEval, function(fr) {
					if (!GdOps.truthy(test(fr)))
						throw text != null ? GdOps.str(text(fr)) : 'assert: la condición no se cumple';
					return null;
				});
		}
	}

	/** El cuerpo de un bucle que vuelve a `top`. */
	function loop(body:Array<GdStmt>, top:Int):Void
	{
		var jumps:GdLoop = {breaks: [], continues: []};
		scope.loops.push(jumps);
		block(body);
		scope.loops.pop();
		emit(OLoop).to = top;
		for (jump in jumps.continues)
			jump.to = top;
		for (jump in jumps.breaks)
			jump.to = here();
	}

	function forLoop(name:String, type:GdTypeRef, iter:GdExpr, body:Array<GdStmt>):Void
	{
		var slot:Int = scope.newSlot();
		var itemType:GdConv = convOf(type);
		var known:GdConv = itemType;
		iter = lift(iter);
		switch (iter)
		{
			case ECall(EName('range'), args) if (findLocal('range') == null && cls.findMethod('range') == null):
				var list:Array<GdEval> = [for (arg in args) expr(arg)];
				GdLib.functions.get('range').check(list.length);
				emit(OEval, function(fr) return fr.vars[slot] = GdLib.rangeIter([for (item in list) item(fr)]));
				known = CInt;
			default:
				if (typeOf(iter) == CInt)
					known = CInt;
				var eval:GdEval = expr(iter);
				emit(OEval, function(fr) return fr.vars[slot] = GdIter.of(eval(fr)));
		}
		var top:Int = here();
		var next:GdOp = emit(ONext, null, slot);
		scope.blocks.push(new Map());
		var local:GdLocal = declareLocal(name, known, itemType);
		if (known == CInt && type == null && !staysInt(name, body)) // se cambia adentro del for
			local.type = CNone;
		var item:Int = local.slot;
		next.store = itemType == CNone || itemType == COther ? function(fr,
				v) fr.vars[item] = v : function(fr, v) fr.vars[item] = GdInterp.convert(itemType, v);
		loop(body, top);
		next.to = here();
		scope.blocks.pop();
	}

	function match(e:GdExpr, branches:Array<GdBranch>):Void
	{
		var slot:Int = scope.newSlot();
		var eval:GdEval = expr(lift(e));
		emit(OEval, function(fr) return fr.vars[slot] = eval(fr));
		var ends:Array<GdOp> = [];
		for (branch in branches)
		{
			line = branch.line;
			scope.blocks.push(new Map());
			var tests:Array<(fr:GdFrame, v:Dynamic) -> Bool> = [for (p in branch.patterns) pattern(p)];
			var guard:GdEval = branch.guard != null ? expr(branch.guard) : null;
			var skip:GdOp = emit(OJumpFalse, function(fr):Dynamic {
				var v:Dynamic = fr.vars[slot];
				for (test in tests)
					if (test(fr, v))
						return guard == null || GdOps.truthy(guard(fr));
				return false;
			});
			block(branch.body);
			ends.push(emit(OJump));
			skip.to = here();
			scope.blocks.pop();
		}
		for (end in ends)
			end.to = here();
	}

	function pattern(p:GdPattern):(fr:GdFrame, v:Dynamic) -> Bool
	{
		switch (p)
		{
			case PAny:
				return function(_, _) return true;
			case PBind(name):
				var slot:Int = declareLocal(name, CNone, CNone).slot;
				return function(fr, v) {
					fr.vars[slot] = v;
					return true;
				}
			case PExpr(e):
				var eval:GdEval = expr(e);
				return function(fr, v) return GdOps.equal(v, eval(fr));
			case PArray(items, open):
				var tests:Array<(fr:GdFrame, v:Dynamic) -> Bool> = [for (item in items) pattern(item)];
				return function(fr, v) {
					if (!GdOps.isArray(v))
						return false;
					var list:Array<Dynamic> = v;
					if (open ? list.length < tests.length : list.length != tests.length)
						return false;
					for (i in 0...tests.length)
						if (!tests[i](fr, list[i]))
							return false;
					return true;
				}
			case PDict(keys, values, open):
				var names:Array<GdEval> = [for (key in keys) expr(key)];
				var tests:Array<(fr:GdFrame, v:Dynamic) -> Bool> = [for (value in values) value != null ? pattern(value) : null];
				return function(fr, v) {
					if (GdOps.isAnonymous(v))
						v = GdDict.fromHaxe(v);
					if (!Std.isOfType(v, GdDict))
						return false;
					var dict:GdDict = cast v;
					if (!open && dict.size != names.length)
						return false;
					for (i in 0...names.length)
					{
						var key:Dynamic = names[i](fr);
						if (!dict.has(key) || (tests[i] != null && !tests[i](fr, dict.get(key))))
							return false;
					}
					return true;
				}
		}
	}

	// ---------- guardar ----------

	function assign(target:GdExpr, op:String, value:GdExpr):Void
	{
		// lo de la izquierda se calcula una sola vez aunque se lea y se escriba: `lista[siguiente()] += 1`
		target = steady(target, op != null || hasAwait(value));
		if (op != null)
			value = EBinop(op, target, value);
		value = lift(value);
		var eval:GdEval = expr(value);
		switch (target)
		{
			case EName(name):
				var local:GdLocal = findLocal(name);
				if (local != null)
				{
					if (local.isConst)
						throw fail('"$name" es una constante: no se puede cambiar');
					var slot:Int = local.slot;
					var conv:GdConv = local.conv;
					emit(OEval, conv == CNone || conv == COther ? function(fr) return fr.vars[slot] = eval(fr) : function(fr) return
						fr.vars[slot] = GdInterp.convert(conv, eval(fr)));
					return;
				}
			default:
		}
		var store:GdStore = storeTo(target);
		emit(OEval, function(fr) {
			store(fr, eval(fr));
			return null;
		});
	}

	/** Deja `e` lista para leerla y escribirla: las llamadas de adentro se hacen antes, una sola vez. */
	function steady(e:GdExpr, twice:Bool):GdExpr
	{
		return switch (e)
		{
			case EName(_) | ESelf | EConst(_) | EFloat(_) | ETemp(_) | ENode(_): e;
			case EField(obj, name): EField(steady(obj, twice), name);
			case EIndex(obj, index):
				obj = steady(obj, twice);
				EIndex(obj, twice ? steadyIndex(index) : index);
			default: temp(lift(e));
		}
	}

	function steadyIndex(e:GdExpr):GdExpr
	{
		return switch (e)
		{
			case EConst(_) | EName(_) | ETemp(_): e;
			default: temp(lift(e));
		}
	}

	/** Guarda el valor en una variable sin nombre. */
	function temp(e:GdExpr):GdExpr
	{
		switch (e)
		{
			case ETemp(_) | EConst(_) | EFloat(_):
				return e;
			default:
		}
		var slot:Int = scope.newSlot();
		var eval:GdEval = expr(e);
		emit(OEval, function(fr) return fr.vars[slot] = eval(fr));
		return ETemp(slot);
	}

	function storeTo(target:GdExpr):GdStore
	{
		switch (target)
		{
			case EName(name):
				return storeName(name);
			case ETemp(slot):
				return function(fr, v) fr.vars[slot] = v;
			case EField(obj, name):
				var get:GdEval = expr(obj);
				var back:GdStore = isPlace(obj) ? storeTo(obj) : null;
				var interp:GdInterp = this.interp;
				return function(fr, v) {
					var o:Dynamic = get(fr);
					if (Std.isOfType(o, GdStruct)) // position.x = 5 guarda en position uno nuevo
					{
						var changed:GdStruct = (cast o : GdStruct).with(name, v);
						if (changed == null)
							throw GdHost.missing(o, name);
						if (back != null)
							back(fr, changed);
					}
					else
						interp.setField(o, name, v);
				}
			case EIndex(obj, index):
				var get:GdEval = expr(obj);
				var key:GdEval = expr(index);
				var back:GdStore = isPlace(obj) ? storeTo(obj) : null;
				var interp:GdInterp = this.interp;
				return function(fr, v) {
					var o:Dynamic = get(fr);
					if (Std.isOfType(o, GdStruct))
					{
						var changed:GdStruct = GdInterp.withIndex(cast o, key(fr), v);
						if (back != null)
							back(fr, changed);
					}
					else
						interp.setIndex(o, key(fr), v);
				}
			default:
				throw fail('A eso no se le puede poner un valor');
		}
	}

	/** Algo donde se puede guardar (el resultado de una función no). */
	static function isPlace(e:GdExpr):Bool
	{
		return switch (e)
		{
			case EName(_) | EField(_, _) | EIndex(_, _) | ETemp(_): true;
			default: false;
		}
	}

	function storeName(name:String):GdStore
	{
		var local:GdLocal = findLocal(name);
		if (local != null)
		{
			if (local.isConst)
				throw fail('"$name" es una constante: no se puede cambiar');
			var slot:Int = local.slot;
			var conv:GdConv = local.conv;
			return function(fr, v) fr.vars[slot] = GdInterp.convert(conv, v);
		}
		var interp:GdInterp = this.interp;
		var member:GdMember = cls.memberByName.get(name);
		if (member != null)
		{
			noStatic(name);
			var index:Int = member.index;
			var conv:GdConv = member.type;
			if (!member.hasSetter || isDirect(name))
				return conv == CNone || conv == COther ? function(fr, v) fr.self.fields[index] = v : function(fr, v) fr.self.fields[index] = GdInterp.convert(conv,
					v);
			return function(fr, v) interp.setMemberValue(fr.self, member, v);
		}
		var cell:GdCell = findStaticCell(name);
		if (cell != null)
			return function(_, v) cell.value = GdInterp.convert(cell.type, v);
		if (findConst(name) != null)
			throw fail('"$name" es una constante: no se puede cambiar');
		if (cls.findMethod(name) != null)
			throw fail('"$name" es una función: no se puede cambiar');
		if (GdLib.constants.exists(name) || GdLib.types.exists(name))
			throw fail('"$name" es del lenguaje: no se puede cambiar');
		var global:GdCell = interp.cell(name);
		return function(fr, v) interp.assignName(name, global, fr.self, v);
	}

	/** Adentro del set o del get de esa variable. */
	function isDirect(name:String):Bool
	{
		var at:GdScope = scope;
		while (at != null)
		{
			if (at.accessorOf == name || at.accessorOf == '*')
				return true;
			at = at.outer;
		}
		return false;
	}

	function noStatic(name:String):Void
		if (scope.fn.isStatic)
			throw fail('Una función static no puede usar "$name", que es de cada objeto');

	// ---------- await ----------

	static function hasAwait(e:GdExpr):Bool
	{
		if (e == null)
			return false;
		return switch (e)
		{
			case EAwait(_): true;
			case EArray(items): Lambda.exists(items, hasAwait);
			case EDict(keys, values): Lambda.exists(keys, hasAwait) || Lambda.exists(values, hasAwait);
			case EUnop(_, a) | EField(a, _) | EIs(a, _, _) | EAs(a, _): hasAwait(a);
			case EBinop(_, a, b) | EAnd(a, b) | EOr(a, b) | EIndex(a, b) | EIn(a, b, _): hasAwait(a) || hasAwait(b);
			case ETernary(c, a, b): hasAwait(c) || hasAwait(a) || hasAwait(b);
			case ECall(fn, args): hasAwait(fn) || Lambda.exists(args, hasAwait);
			case ESuper(_, args): Lambda.exists(args, hasAwait);
			default: false;
		}
	}

	/**
	 * Saca los await de una expresión: cada uno queda como una instrucción de antes, que es donde la función puede
	 * quedarse esperando. Lo que iba antes que el await también se calcula antes, para no cambiar el orden.
	 */
	function lift(e:GdExpr):GdExpr
	{
		if (!hasAwait(e))
			return e;
		if (!scope.canAwait)
			throw fail('"await" no puede ir acá');
		switch (e)
		{
			case EAwait(inner):
				var eval:GdEval = expr(lift(inner));
				var slot:Int = scope.newSlot();
				emit(OAwait, eval, slot);
				return ETemp(slot);
			case EArray(items):
				return EArray(liftAll(items));
			case EDict(keys, values):
				var all:Array<GdExpr> = [];
				for (i in 0...keys.length)
				{
					all.push(keys[i]);
					all.push(values[i]);
				}
				all = liftAll(all);
				return EDict([for (i in 0...keys.length) all[i * 2]], [for (i in 0...keys.length) all[i * 2 + 1]]);
			case EUnop(op, a):
				return EUnop(op, lift(a));
			case EField(a, name):
				return EField(lift(a), name);
			case EIs(a, type, negated):
				return EIs(lift(a), type, negated);
			case EAs(a, type):
				return EAs(lift(a), type);
			case EBinop(op, a, b):
				var both:Array<GdExpr> = liftAll([a, b]);
				return EBinop(op, both[0], both[1]);
			case EIndex(a, b):
				var both:Array<GdExpr> = liftAll([a, b]);
				return EIndex(both[0], both[1]);
			case EIn(a, b, negated):
				var both:Array<GdExpr> = liftAll([a, b]);
				return EIn(both[0], both[1], negated);
			case ECall(EName(name), args):
				return ECall(EName(name), liftAll(args));
			case ECall(EField(obj, name), args):
				var all:Array<GdExpr> = liftAll([obj].concat(args));
				return ECall(EField(all[0], name), all.slice(1));
			case ECall(fn, args):
				var all:Array<GdExpr> = liftAll([fn].concat(args));
				return ECall(all[0], all.slice(1));
			case ESuper(name, args):
				return ESuper(name, liftAll(args));
			case EAnd(a, b):
				return liftBranch(EUnop('not', EUnop('not', a)), b, true);
			case EOr(a, b):
				return liftBranch(EUnop('not', EUnop('not', a)), b, false);
			case ETernary(cond, a, b):
				var slot:Int = scope.newSlot();
				var skip:GdOp = emit(OJumpFalse, expr(lift(cond)));
				save(slot, lift(a));
				var end:GdOp = emit(OJump);
				skip.to = here();
				save(slot, lift(b));
				end.to = here();
				return ETemp(slot);
			default:
				return e;
		}
	}

	function save(slot:Int, e:GdExpr):Void
	{
		var eval:GdEval = expr(e);
		emit(OEval, function(fr) return fr.vars[slot] = eval(fr));
	}

	/** a and b (goOn: sigue si a es verdadero) o a or b, con un await en alguno. */
	function liftBranch(a:GdExpr, b:GdExpr, goOn:Bool):GdExpr
	{
		var slot:Int = scope.newSlot();
		save(slot, lift(a));
		var skip:GdOp = emit(OJumpFalse, function(fr):Dynamic return fr.vars[slot] == goOn);
		save(slot, lift(EUnop('not', EUnop('not', b))));
		skip.to = here();
		return ETemp(slot);
	}

	function liftAll(items:Array<GdExpr>):Array<GdExpr>
	{
		var last:Int = -1;
		for (i in 0...items.length)
			if (hasAwait(items[i]))
				last = i;
		return [
			for (i in 0...items.length)
				i < last ? temp(lift(items[i])) : i == last ? lift(items[i]) : items[i]
		];
	}

	// ---------- expresiones ----------

	static function constant(value:Dynamic):GdEval
		return function(_) return value;

	function expr(e:GdExpr):GdEval
	{
		switch (e)
		{
			case EConst(value):
				return constant(value);
			case EFloat(value):
				return constant(value);
			case ETemp(slot):
				return function(fr) return fr.vars[slot];
			case ESelf:
				if (scope.fn.isStatic)
					throw fail('Una función static no tiene "self"');
				return function(fr) return fr.self;
			case EName(name):
				return nameExpr(name);
			case EArray(items):
				var list:Array<GdEval> = [for (item in items) expr(item)];
				return function(fr):Dynamic {
					var out:Array<Dynamic> = [for (item in list) item(fr)];
					return out;
				}
			case EDict(keys, values):
				var names:Array<GdEval> = [for (key in keys) expr(key)];
				var list:Array<GdEval> = [for (value in values) expr(value)];
				return function(fr) {
					var dict:GdDict = new GdDict();
					for (i in 0...names.length)
						dict.set(names[i](fr), list[i](fr));
					return dict;
				}
			case EUnop(op, a):
				var eval:GdEval = expr(a);
				return switch (op)
				{
					case 'not': function(fr):Dynamic return !GdOps.truthy(eval(fr));
					case '-': function(fr) return GdOps.neg(eval(fr));
					case '~': function(fr):Dynamic return ~GdOps.toInt(eval(fr));
					default: eval;
				}
			case EAnd(a, b):
				var x:GdEval = expr(a);
				var y:GdEval = expr(b);
				return function(fr):Dynamic return GdOps.truthy(x(fr)) && GdOps.truthy(y(fr));
			case EOr(a, b):
				var x:GdEval = expr(a);
				var y:GdEval = expr(b);
				return function(fr):Dynamic return GdOps.truthy(x(fr)) || GdOps.truthy(y(fr));
			case EBinop(op, a, b):
				return binop(op, a, b);
			case ETernary(cond, a, b):
				var test:GdEval = expr(cond);
				var x:GdEval = expr(a);
				var y:GdEval = expr(b);
				return function(fr) return GdOps.truthy(test(fr)) ? x(fr) : y(fr);
			case EIn(a, b, negated):
				var x:GdEval = expr(a);
				var y:GdEval = expr(b);
				return function(fr):Dynamic {
					var item:Dynamic = x(fr);
					return GdOps.contains(y(fr), item) != negated;
				}
			case EField(obj, name):
				return fieldExpr(obj, name);
			case EIndex(obj, index):
				var get:GdEval = expr(obj);
				var key:GdEval = expr(index);
				var interp:GdInterp = this.interp;
				return function(fr) {
					var o:Dynamic = get(fr);
					return interp.getIndex(o, key(fr));
				}
			case ENode(path):
				var interp:GdInterp = this.interp;
				return function(fr) {
					var found:Dynamic = GdNodes.findNode(interp, fr.self != null ? fr.self : interp.main, path);
					if (found == GdValue.NONE)
						throw 'No existe el nodo $$$path';
					return found;
				}
			case ELambda(def):
				return lambda(def);
			case EIs(a, type, negated):
				var eval:GdEval = expr(a);
				if (type.name == 'float' && typeOf(a) == CFloat) // (en C++ un 5.0 llega como el entero 5)
					return function(_):Dynamic return !negated;
				var test:(v:Dynamic) -> Bool = typeTest(type);
				return function(fr):Dynamic return test(eval(fr)) != negated;
			case EAs(a, type):
				var eval:GdEval = expr(a);
				var conv:GdConv = convOf(type);
				if (conv != COther)
				{
					var target:GdType = GdLib.types.get(type.name);
					var interp:GdInterp = this.interp;
					return function(fr) return target.create(interp, [eval(fr)]);
				}
				if (GdLib.types.exists(type.name) || type.name == 'Variant')
					return eval;
				var test:(v:Dynamic) -> Bool = typeTest(type);
				return function(fr) {
					var v:Dynamic = eval(fr);
					return v != null && test(v) ? v : null;
				}
			case ECall(fn, args):
				return call(fn, args);
			case ESuper(name, args):
				return superCall(name, args);
			case EAwait(_):
				throw fail('"await" no puede ir acá');
		}
	}

	function typeTest(type:GdTypeRef):(v:Dynamic) -> Bool
	{
		var name:String = type.name;
		if (GdLib.types.exists(name) || name == 'Variant')
			return function(v) return GdType.is(name, v);
		var found:GdClass = findInner(name.split('.')[0]);
		if (found != null)
		{
			for (part in name.split('.').slice(1))
			{
				if (found.consts.exists(part)) // el tipo de un enum
					return GdOps.isInt;
				found = found.classes.get(part);
				if (found == null)
					throw fail('No existe la clase "$name"');
			}
			return function(v) return Std.isOfType(v, GdInstance) && (cast v : GdInstance).cls.isA(found);
		}
		var constant:GdConst = findConst(name);
		if (constant != null)
		{
			if (constant.members != null)
				return GdOps.isInt;
			var interp:GdInterp = this.interp;
			return function(v) return interp.isInstance(v, constant.get()); // const Enemigo = preload("enemigo.gd")
		}
		var interp:GdInterp = this.interp;
		return function(v) return interp.isType(v, name);
	}

	function binop(op:String, a:GdExpr, b:GdExpr):GdEval
	{
		var x:GdEval = expr(a);
		var y:GdEval = expr(b);
		switch (op)
		{
			case '+':
				return function(fr) {
					var v:Dynamic = x(fr);
					return GdOps.add(v, y(fr));
				}
			case '-':
				return function(fr) {
					var v:Dynamic = x(fr);
					return GdOps.sub(v, y(fr));
				}
			case '*':
				return function(fr) {
					var v:Dynamic = x(fr);
					return GdOps.mul(v, y(fr));
				}
			case '/':
				var left:GdConv = typeOf(a);
				var right:GdConv = typeOf(b);
				if (left == CInt && right == CInt)
					return function(fr) {
						var v:Dynamic = x(fr);
						return GdOps.divInt(v, y(fr));
					}
				if (left == CFloat || right == CFloat)
					return function(fr) {
						var v:Dynamic = x(fr);
						return GdOps.divFloat(v, y(fr));
					}
				return function(fr) {
					var v:Dynamic = x(fr);
					return GdOps.div(v, y(fr));
				}
			case '%':
				return function(fr) {
					var v:Dynamic = x(fr);
					return GdOps.mod(v, y(fr));
				}
			case '**':
				return function(fr) {
					var v:Dynamic = x(fr);
					return GdOps.pow(v, y(fr));
				}
			case '==':
				return function(fr):Dynamic {
					var v:Dynamic = x(fr);
					return GdOps.equal(v, y(fr));
				}
			case '!=':
				return function(fr):Dynamic {
					var v:Dynamic = x(fr);
					return !GdOps.equal(v, y(fr));
				}
			case '<':
				return function(fr):Dynamic {
					var v:Dynamic = x(fr);
					return GdOps.less(v, y(fr));
				}
			case '<=':
				return function(fr):Dynamic {
					var v:Dynamic = x(fr);
					return GdOps.lessEqual(v, y(fr));
				}
			case '>':
				return function(fr):Dynamic {
					var v:Dynamic = x(fr);
					return GdOps.less(y(fr), v);
				}
			case '>=':
				return function(fr):Dynamic {
					var v:Dynamic = x(fr);
					return GdOps.lessEqual(y(fr), v);
				}
			default:
				return function(fr) {
					var v:Dynamic = x(fr);
					return GdOps.bits(op, v, y(fr));
				}
		}
	}

	function nameExpr(name:String):GdEval
	{
		var local:GdLocal = findLocal(name);
		if (local != null)
		{
			var slot:Int = local.slot;
			return function(fr) return fr.vars[slot];
		}
		var interp:GdInterp = this.interp;
		var member:GdMember = cls.memberByName.get(name);
		if (member != null)
		{
			noStatic(name);
			var index:Int = member.index;
			if (!member.hasGetter || isDirect(name))
				return function(fr) return fr.self.fields[index];
			return function(fr) return interp.getMemberValue(fr.self, member);
		}
		var constant:GdConst = findConst(name);
		if (constant != null)
			return function(_) return constant.get();
		var fn:GdFunc = cls.findMethod(name);
		if (fn != null)
		{
			if (fn.isStatic)
				return function(_) return fn.cls.callable(fn);
			noStatic(name);
			return function(fr) return fr.self.callable(fr.self.cls.findMethod(name));
		}
		if (cls.hasSignal(name))
		{
			noStatic(name);
			return function(fr) return fr.self.signal(name);
		}
		var cell:GdCell = findStaticCell(name);
		if (cell != null)
			return function(_) return cell.value;
		var inner:GdClass = findInner(name);
		if (inner != null)
			return function(_) return inner;
		var outerFn:GdFunc = outerStatic(name);
		if (outerFn != null)
			return function(_) return outerFn.cls.callable(outerFn);
		if (GdLib.constants.exists(name))
			return constantOf(GdLib.constants.get(name));
		if (GdLib.types.exists(name))
			return constantOf(GdLib.types.get(name));
		if (GdLib.classes.exists(name))
			return constantOf(GdLib.classes.get(name));
		if (GdLib.functions.exists(name))
		{
			var builtin:GdBuiltin = GdLib.functions.get(name);
			return constantOf(GdCallable.native(name, function(args) return builtin.run(interp, args)));
		}
		if (GdNodes.NAMES.exists(name) && !scope.fn.isStatic) // timer.timeout.connect(queue_free)
			return function(fr) return interp.methodCallable(fr.self, name);
		var global:GdCell = interp.cell(name);
		return function(fr) return interp.lookupName(name, global, fr.self);
	}

	static inline function constantOf(value:Dynamic):GdEval
		return constant(value);

	/** Una función static de una clase de afuera. */
	function outerStatic(name:String):GdFunc
	{
		var at:GdClass = cls.outer;
		while (at != null)
		{
			var fn:GdFunc = at.findMethod(name);
			if (fn != null && fn.isStatic)
				return fn;
			at = at.outer;
		}
		return null;
	}

	function fieldExpr(obj:GdExpr, name:String):GdEval
	{
		var interp:GdInterp = this.interp;
		switch (obj)
		{
			case EName(owner) if (findLocal(owner) == null && !cls.memberByName.exists(owner)):
				var constant:GdConst = findConst(owner);
				if (constant != null && constant.members != null) // Estado.QUIETO
				{
					var value:GdConst = constant.members.get(name);
					if (value != null)
						return function(_) return value.get();
				}
				else if (constant == null && GdLib.types.exists(owner)) // Vector2.ZERO, Color.RED
				{
					var value:Dynamic = GdLib.types.get(owner).getField(name);
					if (value != GdValue.NONE)
						return constantOf(value);
				}
			case ESelf if (cls.memberByName.exists(name)):
				return nameExpr2(name);
			default:
		}
		var get:GdEval = expr(obj);
		return function(fr) return interp.getField(get(fr), name);
	}

	/** self.nombre: la variable de la clase, aunque haya una de la función que se llama igual. */
	function nameExpr2(name:String):GdEval
	{
		var interp:GdInterp = this.interp;
		var member:GdMember = cls.memberByName.get(name);
		noStatic(name);
		var index:Int = member.index;
		if (!member.hasGetter || isDirect(name))
			return function(fr) return fr.self.fields[index];
		return function(fr) return interp.getMemberValue(fr.self, member);
	}

	function lambda(def:GdFuncDef):GdEval
	{
		var fn:GdFunc = header(def);
		fn.isStatic = scope.fn.isStatic;
		compileFunc(fn, def, scope);
		var interp:GdInterp = this.interp;
		var from:Array<Int> = fn.captureFrom;
		return function(fr) return new GdCallable(interp, fn, fr.self, [for (slot in from) fr.vars[slot]]);
	}

	// ---------- llamadas ----------

	static function run(list:Array<GdEval>, fr:GdFrame):Array<Dynamic>
	{
		var out:Array<Dynamic> = [];
		for (item in list)
			out.push(item(fr));
		return out;
	}

	function checkCount(fn:GdFunc, count:Int):Void
	{
		if (count < fn.minArgs)
			throw fail(GdInterp.countError(fn, count));
		if (count > fn.paramNames.length && !fn.rest)
			throw fail(GdInterp.countError(fn, count));
	}

	function call(fn:GdExpr, args:Array<GdExpr>):GdEval
	{
		var list:Array<GdEval> = [for (arg in args) expr(arg)];
		var interp:GdInterp = this.interp;
		switch (fn)
		{
			case EName(name):
				var local:GdLocal = findLocal(name);
				if (local != null)
				{
					var slot:Int = local.slot;
					return function(fr) return GdOps.call(fr.vars[slot], run(list, fr));
				}
				var method:GdFunc = cls.findMethod(name);
				if (method != null)
				{
					checkCount(method, list.length);
					if (method.isStatic)
						return function(fr) return interp.callFunc(method, null, run(list, fr));
					noStatic('$name()');
					var known:GdClass = null; // casi siempre es la misma clase
					var target:GdFunc = null;
					return function(fr) {
						var self:GdInstance = fr.self;
						if (self.cls != known)
						{
							target = self.cls.findMethod(name);
							known = self.cls;
						}
						return interp.callFunc(target, self, run(list, fr));
					}
				}
				if (cls.memberByName.exists(name) || cls.hasSignal(name) || findConst(name) != null || findStaticCell(name) != null)
				{
					var get:GdEval = nameExpr(name);
					return function(fr) return GdOps.call(get(fr), run(list, fr));
				}
				var outer:GdFunc = outerStatic(name);
				if (outer != null)
				{
					checkCount(outer, list.length);
					return function(fr) return interp.callFunc(outer, null, run(list, fr));
				}
				var type:GdType = GdLib.types.get(name);
				if (type != null)
				{
					if (args.length > 0 && (name == 'Vector2' || name == 'Color') && Lambda.foreach(args, isLiteral))
					{
						try
							return constantOf(type.create(interp, run(list, null)))
						catch (e:Dynamic) // `Color("no existe")`: el error sale al llegar a esa línea
						{
						}
					}
					return function(fr) return type.create(interp, run(list, fr));
				}
				var builtin:GdBuiltin = GdLib.functions.get(name);
				if (builtin != null)
				{
					try
						builtin.check(list.length)
					catch (e:Dynamic)
						throw fail(LangError.text(e));
					if (name == 'preload' && args.length == 1) // se carga una sola vez
					{
						var made:Dynamic = GdValue.NONE;
						return function(fr) return made != GdValue.NONE ? made : made = builtin.run(interp, run(list, fr));
					}
					return function(fr) return builtin.run(interp, run(list, fr));
				}
				if (GdNodes.NAMES.exists(name) && !scope.fn.isStatic)
					return function(fr) {
						var result:Dynamic = GdNodes.call(interp, fr.self != null ? fr.self : interp.main, name, run(list, fr));
						if (result == GdValue.NONE)
							throw 'No existe la función "$name()"';
						return result;
					}
				var global:GdCell = interp.cell(name);
				return function(fr) return interp.callName(name, global, fr.self, run(list, fr));
			case EField(obj, name):
				var get:GdEval = expr(obj);
				return function(fr) {
					var o:Dynamic = get(fr);
					return interp.callMethod(o, name, run(list, fr));
				}
			default:
				var get:GdEval = expr(fn);
				return function(fr) {
					var f:Dynamic = get(fr);
					return GdOps.call(f, run(list, fr));
				}
		}
	}

	static function isLiteral(e:GdExpr):Bool
	{
		return switch (e)
		{
			case EConst(value): value != null;
			case EFloat(_): true;
			default: false;
		}
	}

	/** super(...) y super.nombre(...) */
	function superCall(name:String, args:Array<GdExpr>):GdEval
	{
		var list:Array<GdEval> = [for (arg in args) expr(arg)];
		var interp:GdInterp = this.interp;
		if (name == null)
		{
			name = scope.fn.name;
			if (name == null || scope.outer != null)
				throw fail('super(...) no puede ir en una lambda: va super.nombre(...)');
		}
		var owner:GdClass = cls;
		if (name == '_init')
			return function(fr) {
				interp.superInit(owner, fr.self, run(list, fr));
				return null;
			}
		var method:GdFunc = cls.parent != null ? cls.parent.findMethod(name) : null;
		if (method != null)
		{
			checkCount(method, list.length);
			return function(fr) return interp.callFunc(method, fr.self, run(list, fr));
		}
		return function(fr) {
			var values:Array<Dynamic> = run(list, fr);
			// la del objeto del juego (super._ready() de un Node no hace nada)
			if (StringTools.startsWith(name, '_'))
				return null;
			var native:Dynamic = fr.self != null ? fr.self.native : null;
			var result:Dynamic = native != null ? interp.callNative(native, fr.self, name, values) : GdValue.NONE;
			if (result == GdValue.NONE)
				throw 'La clase que extiende ${owner.name} no tiene la función "$name()"';
			return result;
		}
	}
}
