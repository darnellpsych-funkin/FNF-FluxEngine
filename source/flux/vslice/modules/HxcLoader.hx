package flux.vslice.modules;

#if FLUX_VSLICE_SCRIPTS
import hscript.Expr;
import hscript.Parser.Token;
import rulescript.parsers.HxParser;

using StringTools;

typedef HxcClass =
{
	var name:String;

	/** Nombre corto de la clase padre (ej. "Module", "Song") o null. */
	var superName:String;

	/** Cuerpo de la clase listo para RuleScript (imports + funciones + variables). Lo arma HxcLoader.link(). */
	var expr:Expr;

	/** El primer texto del `super(...)` del constructor (el id: `super('dave')`). */
	var ?superId:String;

	/** La clase padre con su paquete, como la importa el archivo ("funkin.play.stage.Stage"), o null. */
	var ?superPath:String;

	/** Los imports y los enums del archivo. */
	var ?header:Array<Expr>;

	/** La clase como está en el archivo. */
	var ?decl:ClassDecl;

	/** Sus funciones y variables, ya arregladas y con las de la clase padre (si es de otro .hxc). */
	var ?fields:Array<FieldDecl>;

	/** Se está uniendo con su clase padre (para no dar vueltas si dos se heredan entre ellas). */
	var ?linking:Bool;
}

/**
 * Lee un archivo .hxc de V-Slice (formato Polymod) y separa sus clases.
 *
 * Arreglos para que RuleScript entienda el código de V-Slice:
 *  - `final` -> `var` (hscript 2.6 no lo conoce) y `final function` / `dynamic function` -> `function`.
 *  - `a?.b = x`, `a?.b += x`, `a?.b++` y `a?.f()` se reescriben para que no fallen si `a` es null.
 *  - Todas las variables de la clase quedan accesibles con `this.x` y desde otros scripts.
 *  - Si el constructor no llama a `super(...)`, se agrega `super("NombreDeLaClase")`.
 *  - `this` suelto (`FlxTween.tween(this, ...)`, `if (this == bf)`) es el objeto de verdad; en `this.x` sigue siendo
 *    el script, que también tiene sus propias variables y funciones.
 *  - `import funkin.modding.events.*;` importa las clases conocidas de ese paquete.
 *  - `enum Estado { A; B; }` y `enum abstract Estado(Int) { var A = 0; }` son un objeto con esos valores (`Estado.A` o `A`).
 *  - Una clase puede heredar de otra de un .hxc (`class PicoDark extends PicoBase`): ver link().
 *  - Los `@:merge_...` de la carpeta _merge cambian la clase de otro mod: ver merge().
 */
class HxcLoader
{
	/** Cómo queda en el código un `this` que se usa como valor (ver fix y FluxVSliceInterp.resolve). */
	public static inline var SELF:String = '__flux_this';

	public static function parse(code:String, origin:String):Array<HxcClass>
	{
		var parser:HxcScriptParser = new HxcScriptParser();
		for (key => value in new HxParser().preprocesorValues)
			parser.preprocesorValues.set(key, value);
		#if desktop parser.preprocesorValues.set('desktop', 1); #end
		#if windows parser.preprocesorValues.set('windows', 1); #end
		#if linux parser.preprocesorValues.set('linux', 1); #end
		#if mac parser.preprocesorValues.set('mac', 1); #end
		parser.preprocesorValues.set('FLUX_ENGINE', 1);
		parser.line = 1;
		var enums:Array<HxcEnum> = [];
		var decls:Array<ModuleDecl> = parser.parseModule(preprocess(code, enums), origin, 0);
		return buildClasses(decls, enums);
	}

	static function buildClasses(decls:Array<ModuleDecl>, enums:Array<HxcEnum>):Array<HxcClass>
	{
		var header:Array<Expr> = [];
		var classes:Array<ClassDecl> = [];
		var imported:Map<String, String> = new Map<String, String>();

		for (decl in decls)
		{
			switch (decl)
			{
				case DPackage(path):
					header.push(make(EPackage(path.join('.'))));
				case DImport(path, star, alias, func):
					if (star)
					{
						// el parser toma "events" de "funkin.modding.events.*" como si fuera una función
						var pack:Array<String> = path.copy();
						if (func != null)
							pack.push(func);
						for (full in VSliceTypes.expandStar(pack.join('.')))
							header.push(make(EImport(full, false, null, null)));
					}
					else
					{
						header.push(make(EImport(path.join('.'), false, alias, func)));
						if (func == null)
							imported.set(alias != null ? alias : path[path.length - 1], path.join('.'));
					}
				case DUsing(path):
					header.push(make(EUsing(path)));
				case DClass(c):
					classes.push(c);
				default:
			}
		}

		var used:Map<String, Bool> = new Map<String, Bool>();
		for (c in classes)
			for (field in c.fields)
				used.set(field.name, true);
		for (type in enums)
		{
			header.push(make(EVar(type.name, null, make(EObject([for (value in type.values) {name: value.name, e: enumValue(value.value)}])), true)));
			if (!type.isAbstract)
				for (value in type.values)
					if (!used.exists(value.name))
					{
						used.set(value.name, true);
						header.push(make(EVar(value.name, null, enumValue(value.value), true))); // `case DEFAULT:`
					}
		}

		var result:Array<HxcClass> = [];
		for (c in classes)
			result.push({
				name: c.name,
				superName: typeName(c.extend),
				expr: null,
				superId: superId(c),
				superPath: superPath(c.extend, imported),
				header: header,
				decl: c
			});
		return result;
	}

	static function enumValue(value:Dynamic):Expr
		return make(EConst(Std.isOfType(value, String) ? CString(value) : (Std.isOfType(value, Int) ? CInt(value) : CFloat(value))));

	// ----- Clases que heredan de otra de un .hxc -----

	static var linked:Int = 0;

	/**
	 * Arma el código de la clase. Si su clase padre es de otro .hxc (`find` la busca por nombre), se le suman las funciones y
	 * variables del padre: las que las dos tienen quedan con otro nombre, y ahí van los `super.algo()` de la clase hija. El
	 * `super(...)` del constructor pasa a ser el constructor del padre.
	 */
	public static function link(c:HxcClass, find:String->HxcClass):Void
	{
		if (c.fields != null || c.linking == true)
			return;
		c.linking = true;
		var parent:HxcClass = c.superName != null && c.superName != c.name ? find(c.superName) : null;
		if (parent != null)
			link(parent, find);
		if (parent != null && parent.fields == null)
			parent = null; // se heredan entre ellas

		var names:Map<String, String> = null;
		var own:Map<String, Bool> = [for (field in c.decl.fields) field.name => true];
		if (parent != null)
		{
			names = new Map<String, String>();
			linked++;
			for (field in parent.fields)
				if (field.name != 'new' && field.kind.match(KFunction(_)))
					names.set(field.name, own.exists(field.name) ? '__flux_super${linked}_${field.name}' : field.name);
		}
		superNames = names;
		var fields:Array<FieldDecl> = [for (field in c.decl.fields) fixField(field)];
		superNames = null;

		if (parent != null)
		{
			var inherited:Array<FieldDecl> = [];
			var parentNew:FunctionDecl = null;
			for (field in parent.fields)
			{
				if (field.name == 'new')
				{
					switch (field.kind)
					{
						case KFunction(f): parentNew = f;
						default:
					}
					if (own.exists('new'))
						continue;
				}
				else if (own.exists(field.name))
				{
					if (field.kind.match(KFunction(_)))
						inherited.push(renamed(field, names.get(field.name)));
					continue;
				}
				inherited.push(field);
			}
			if (parentNew != null)
				for (field in fields)
					if (field.name == 'new')
						switch (field.kind)
						{
							case KFunction(f): f.expr = inlineSuper(f.expr, parentNew);
							default:
						}
			fields = inherited.concat(fields);
			c.header = joinHeaders(parent.header, c.header);
			c.superName = parent.superName;
			c.superPath = parent.superPath;
			if (c.superId == null)
				c.superId = parent.superId;
		}
		c.fields = fields;
		c.expr = classExpr(c.header, fields, c.name);
		c.linking = false;
	}

	/** Los `import` de las dos clases. El `package` tiene que ir primero y una sola vez: queda el de la clase hija. */
	static function joinHeaders(parent:Array<Expr>, child:Array<Expr>):Array<Expr>
	{
		if (parent == child)
			return child; // son del mismo archivo
		var isPackage = function(e:Expr):Bool return def(e).match(EPackage(_));
		var packages:Array<Expr> = child.filter(isPackage);
		if (packages.length == 0)
			packages = parent.filter(isPackage);
		var rest = function(list:Array<Expr>) return list.filter(function(e) return !isPackage(e));
		return packages.slice(0, 1).concat(rest(parent)).concat(rest(child));
	}

	static function fixField(field:FieldDecl):FieldDecl
	{
		var kind:FieldKind = switch (field.kind)
		{
			case KFunction(f): KFunction({args: optional(f.args, true), expr: withDefaults(f.args, fix(f.expr)), ret: f.ret});
			case KVar(v): KVar({get: v.get, set: v.set, expr: v.expr != null ? fix(v.expr) : null, type: v.type});
		}
		return {name: field.name, meta: field.meta, kind: kind, access: field.access};
	}

	/**
	 * Los argumentos que faltan, como en V-Slice: quedan en null (o en el valor de `x:Int = 3`). RuleScript da un
	 * error con los que tienen valor por defecto, y no usa ese valor.
	 */
	static function optional(args:Array<Argument>, all:Bool):Array<Argument>
	{
		return [
			for (arg in args)
				(all || arg.value != null) && !isRest(arg) ? {name: arg.name, t: arg.t, opt: true, value: arg.value} : arg
		];
	}

	static function isRest(arg:Argument):Bool
		return arg.t != null && arg.t.match(CTPath(['haxe', 'Rest'], _));

	/** `function f(x = 3) {...}` -> `function f(?x) { if (x == null) x = 3; ... }` */
	static function withDefaults(args:Array<Argument>, body:Expr):Expr
	{
		if (body == null)
			return null;
		var checks:Array<Expr> = [];
		for (arg in args)
			if (arg.value != null)
			{
				var name:Expr = makeAt(EIdent(arg.name), body);
				var isNull:Expr = makeAt(EBinop('==', name, makeAt(EIdent('null'), body)), body);
				checks.push(makeAt(EIf(isNull, makeAt(EBinop('=', name, fix(arg.value)), body)), body));
			}
		return checks.length > 0 ? makeAt(EBlock(checks.concat(blockOf(body))), body) : body;
	}

	static function renamed(field:FieldDecl, name:String):FieldDecl
		return {name: name, meta: field.meta, kind: field.kind, access: field.access};

	/** `super(a, b)` -> `var x = a; var y = b;` y el código del constructor del padre (que tiene su propio `super(...)`). */
	static function inlineSuper(body:Expr, parent:FunctionDecl):Expr
	{
		var list:Array<Expr> = blockOf(body);
		var result:Array<Expr> = [];
		var done:Bool = false;
		for (e in list)
		{
			var args:Array<Expr> = done ? null : superArgs(e);
			if (args == null)
			{
				result.push(e);
				continue;
			}
			done = true;
			for (i in 0...parent.args.length)
			{
				var arg = parent.args[i];
				var value:Expr = i < args.length ? args[i] : (arg.value != null ? arg.value : makeAt(EIdent('null'), e));
				// el argumento puede ser una variable que se llama igual que el parámetro
				var same:Bool = switch (def(value))
				{
					case EIdent(id): id == arg.name;
					default: false;
				}
				if (!same)
					result.push(makeAt(EVar(arg.name, null, value, false), e)); // hoist() lo pasa a ser un argumento
			}
			for (line in blockOf(parent.expr))
				result.push(line);
		}
		return makeAt(EBlock(result), body);
	}

	static function blockOf(e:Expr):Array<Expr>
	{
		return switch (def(e))
		{
			case EBlock(list): list.copy();
			default: [e];
		}
	}

	/** Lo que se le pasa a `super(...)`, o null si no es eso. */
	static function superArgs(e:Expr):Array<Expr>
	{
		switch (def(e))
		{
			case ECall(callee, args):
				switch (def(callee))
				{
					case EIdent('super'):
						return args;
					default:
				}
			default:
		}
		return null;
	}

	/** Mientras se arregla una clase que hereda de otra: función del padre -> cómo quedó. */
	static var superNames:Map<String, String> = null;

	// ----- Carpeta _merge -----

	/** 'combine', 'add', 'override' o null: qué dice el `@:merge_...` de una clase o de una función. */
	public static function mergeKind(meta:Metadata):String
	{
		var kind:String = null;
		if (meta != null)
			for (kinds in ['combine', 'insert', 'add', 'override'])
				for (entry in meta)
					if (kind == null && (entry.name == ':merge_$kinds' || entry.name == 'merge_$kinds'))
						kind = kinds;
		return kind;
	}

	/** Cambia una clase con lo que dice la de `_merge` (como el ScriptParseFormat de Polymod). */
	public static function merge(base:HxcClass, patch:HxcClass):Void
	{
		switch (mergeKind(patch.decl.meta))
		{
			case 'combine':
				base.header = base.header.concat(patch.header);
				for (field in patch.decl.fields)
				{
					var index:Int = -1;
					for (i in 0...base.decl.fields.length)
						if (base.decl.fields[i].name == field.name)
							index = i;
					switch (mergeKind(field.meta))
					{
						case 'insert' if (index >= 0):
							switch [base.decl.fields[index].kind, field.kind]
							{
								case [KFunction(f), KFunction(added)]:
									var list:Array<Expr> = blockOf(f.expr);
									list.insert(Std.int(Math.min(insertIndex(field.meta), list.length)), added.expr);
									f.expr = makeAt(EBlock(list), f.expr);
								default:
							}
						case 'override' | 'insert':
							if (index >= 0)
								base.decl.fields.splice(index, 1);
							base.decl.fields.push(field);
						case 'add':
							if (index < 0)
								base.decl.fields.push(field);
						default: // sin @:merge_ no se toca
					}
				}
			case 'override':
				base.header = patch.header;
				base.decl = patch.decl;
				base.superName = patch.superName;
				base.superPath = patch.superPath;
				if (patch.superId != null)
					base.superId = patch.superId;
			default: // 'add': ya hay una con ese nombre
		}
	}

	static function insertIndex(meta:Metadata):Int
	{
		for (entry in meta)
			if (entry.name.endsWith('merge_insert') && entry.params != null && entry.params.length > 0)
				switch (def(entry.params[0]))
				{
					case EConst(CInt(value)):
						return value;
					default:
				}
		return 0;
	}

	static function superId(c:ClassDecl):String
	{
		for (field in c.fields)
			if (field.name == 'new')
				switch (field.kind)
				{
					case KFunction(f):
						return findSuperId(f.expr);
					default:
				}
		return null;
	}

	static function findSuperId(e:Expr):String
	{
		if (e == null)
			return null;
		switch (def(e))
		{
			case EBlock(list):
				for (x in list)
				{
					var found:String = findSuperId(x);
					if (found != null)
						return found;
				}
			case ECall(callee, args):
				switch (def(callee))
				{
					case EIdent('super'):
						if (args.length > 0)
							switch (def(args[0]))
							{
								case EConst(CString(id)):
									return id;
								default:
							}
					default:
				}
			default:
		}
		return null;
	}

	static function superPath(type:CType, imported:Map<String, String>):String
	{
		if (type == null)
			return null;
		return switch (type)
		{
			case CTPath(path, _): path.length > 1 ? path.join('.') : imported.get(path[0]);
			default: null;
		}
	}

	static function typeName(type:CType):String
	{
		if (type == null)
			return null;
		return switch (type)
		{
			case CTPath(path, _): path[path.length - 1];
			default: null;
		}
	}

	/** El código que corre RuleScript: `fields` ya viene arreglado (fixField). */
	static function classExpr(header:Array<Expr>, fields:Array<FieldDecl>, className:String):Expr
	{
		var functions:Array<Expr> = [];
		var variables:Array<Expr> = [];

		for (field in fields)
		{
			switch (field.kind)
			{
				case KFunction(f):
					if (field.name == 'new')
						f = hoist({args: f.args, expr: ensureSuperCall(f.expr, className), ret: f.ret});
					functions.push(make(EFunction(f.args, f.expr, field.name, f.ret)));
				case KVar(v):
					if (v.get == null && v.set == null)
						variables.push(make(EVar(field.name, v.type, v.expr, true)));
					else
						variables.push(make(EProp(field.name, v.get, v.set, v.type, v.expr, true)));
			}
		}

		// funciones primero: así un valor inicial puede llamar a una función de la clase
		return make(EBlock(header.concat(functions).concat(variables)));
	}

	/**
	 * RuleScript corre el constructor en dos partes, lo de antes y lo de después de `super(...)`, y una variable de la primera
	 * ya no existe en el `super(...)`: las del primer nivel pasan a ser argumentos (que nadie da) y se les pone su valor.
	 */
	static function hoist(f:FunctionDecl):FunctionDecl
	{
		var args:Array<Argument> = f.args.copy();
		var known:Map<String, Bool> = [for (arg in args) arg.name => true];
		var body:Array<Expr> = [];
		for (e in blockOf(f.expr))
			switch (def(e))
			{
				case EVar(name, _, value, _):
					if (!known.exists(name))
					{
						known.set(name, true);
						args.push({name: name, opt: true});
					}
					body.push(makeAt(EBinop('=', makeAt(EIdent(name), e), value != null ? value : makeAt(EIdent('null'), e)), e));
				default:
					body.push(e);
			}
		return {args: args, expr: makeAt(EBlock(body), f.expr), ret: f.ret};
	}

	/** El constructor generado por RuleScript necesita un `super(...)` en el primer nivel. */
	static function ensureSuperCall(body:Expr, className:String):Expr
	{
		var list:Array<Expr> = switch (def(body))
		{
			case EBlock(exprs): exprs.copy();
			default: [body];
		}
		var hasSuper:Bool = false;
		for (e in list)
		{
			switch (def(e))
			{
				case ECall(callee, _):
					switch (def(callee))
					{
						case EIdent('super'):
							hasSuper = true;
						default:
					}
				default:
			}
			if (hasSuper)
				break;
		}
		if (!hasSuper)
			list.insert(0, makeAt(ECall(makeAt(EIdent('super'), body), [makeAt(EConst(CString(className)), body)]), body));
		return makeAt(EBlock(list), body);
	}

	// ----- Reescritura de "?." -----

	static var ASSIGN_OPS:Array<String> = ['=', '+=', '-=', '*=', '/=', '%=', '<<=', '>>=', '>>>=', '|=', '&=', '^=', '??='];

	/** Recorre todo el código y arregla los usos de `?.` en asignaciones y llamadas. */
	public static function fix(e:Expr):Expr
	{
		if (e == null)
			return null;

		var result:ExprDef = switch (def(e))
		{
			case EVar(n, t, v, global): EVar(n, t, fix(v), global);
			case EProp(n, g, s, t, v, global): EProp(n, g, s, t, fix(v), global);
			case EIdent('this'): EIdent(SELF);
			case EParent(x): EParent(fix(x));
			case EBlock(list): EBlock([for (x in list) fix(x)]);
			case EField(x, f) if (superNames != null && isSuper(x) && superNames.exists(f)): EIdent(superNames.get(f)); // `super.algo()` de otro .hxc
			case EField(x, f): EField(isThis(x) ? x : fix(x), f);
			case EBinop(op, a, b):
				var left:Expr = fix(a);
				var right:Expr = fix(b);
				var safe = safeField(left);
				if (safe != null && ASSIGN_OPS.contains(op))
				{
					// a?.b = x  ->  { var tmp = a; if (tmp != null) tmp.b = x; }
					EBlock([
						makeAt(EVar(safe.tmp, null, safe.target, false), e),
						makeAt(EIf(notNull(safe.tmp, e), makeAt(EBinop(op, makeAt(EField(makeAt(EIdent(safe.tmp), e), safe.field), e), right), e), null), e)
					]);
				}
				else
					EBinop(op, left, right);
			case EUnop(op, prefix, x):
				var inner:Expr = fix(x);
				var safe = safeField(inner);
				if (safe != null && (op == '++' || op == '--'))
					EBlock([
						makeAt(EVar(safe.tmp, null, safe.target, false), e),
						makeAt(EIf(notNull(safe.tmp, e), makeAt(EUnop(op, prefix, makeAt(EField(makeAt(EIdent(safe.tmp), e), safe.field), e)), e), null), e)
					]);
				else
					EUnop(op, prefix, inner);
			case ECall(x, args):
				var callee:Expr = fix(x);
				var params:Array<Expr> = [for (a in args) fix(a)];
				var safe = safeField(callee);
				if (safe != null)
				{
					// a?.f(x)  ->  { var tmp = a; tmp == null ? null : tmp.f(x); }
					EBlock([
						makeAt(EVar(safe.tmp, null, safe.target, false), e),
						makeAt(ETernary(makeAt(EBinop('==', makeAt(EIdent(safe.tmp), e), makeAt(EIdent('null'), e)), e), makeAt(EIdent('null'), e),
							makeAt(ECall(makeAt(EField(makeAt(EIdent(safe.tmp), e), safe.field), e), params), e)),
							e)
					]);
				}
				else
					ECall(callee, params);
			case EIf(c, a, b): EIf(fix(c), fix(a), fix(b));
			case EWhile(c, x): EWhile(fix(c), fix(x));
			case EDoWhile(c, x): EDoWhile(fix(c), fix(x));
			case EFor(k, it, x, v): EFor(k, fix(it), fix(x), v);
			case EFunction(args, x, name, ret): EFunction(optional(args, false), withDefaults(args, fix(x)), name, ret);
			case EReturn(x): EReturn(fix(x));
			case EArray(a, i): EArray(fix(a), fix(i));
			case EArrayDecl(list): EArrayDecl([for (x in list) fix(x)]);
			case ENew(cl, args): ENew(cl, [for (a in args) fix(a)]);
			case EThrow(x): EThrow(fix(x));
			case ETry(x, v, t, c): ETry(fix(x), v, t, fix(c));
			case EObject(fields): EObject([for (f in fields) {name: f.name, e: fix(f.e)}]);
			case ETernary(c, a, b): ETernary(fix(c), fix(a), fix(b));
			case ESwitch(x, cases, d): ESwitch(fix(x), [for (c in cases) {values: [for (v in c.values) fix(v)], expr: fix(c.expr)}], fix(d));
			case EMeta(name, args, x): EMeta(name, args == null ? null : [for (a in args) fix(a)], fix(x));
			case ECheckType(x, t): ECheckType(fix(x), t);
			default: def(e);
		}
		return makeAt(result, e);
	}

	static function isSuper(e:Expr):Bool
	{
		return switch (def(e))
		{
			case EIdent('super'): true;
			default: false;
		}
	}

	static function isThis(e:Expr):Bool
	{
		return switch (def(e))
		{
			case EIdent('this'): true;
			default: false;
		}
	}

	/**
	 * El parser convierte `a?.b` en `{ var __a_N = a; __a_N == null ? null : __a_N.b; }`.
	 * Si `e` tiene esa forma devuelve sus partes.
	 */
	static function safeField(e:Expr):{tmp:String, target:Expr, field:String}
	{
		switch (def(e))
		{
			case EBlock(list) if (list.length == 2):
				switch (def(list[0]))
				{
					case EVar(tmp, _, target, _) if (tmp != null && tmp.startsWith('__a_')):
						switch (def(list[1]))
						{
							case ETernary(_, _, access):
								switch (def(access))
								{
									case EField(obj, field):
										switch (def(obj))
										{
											case EIdent(id) if (id == tmp):
												return {tmp: tmp, target: target, field: field};
											default:
										}
									default:
								}
							default:
						}
					default:
				}
			default:
		}
		return null;
	}

	static function notNull(tmp:String, at:Expr):Expr
		return makeAt(EBinop('!=', makeAt(EIdent(tmp), at), makeAt(EIdent('null'), at)), at);

	// ----- `final` y `dynamic` -----

	/** Cambia `final` por `var` y saca los typedef y los enums (que quedan en `enums`), fuera de strings y comentarios. */
	public static function preprocess(code:String, ?enums:Array<HxcEnum>):String
	{
		var out:StringBuf = new StringBuf();
		var i:Int = 0;
		var n:Int = code.length;
		var last:Int = 0; // lo último que no es espacio ni comentario (un punto: `x.final` es un campo)
		while (i < n)
		{
			var c:Int = StringTools.fastCodeAt(code, i);

			// comentarios
			if (c == '/'.code && i + 1 < n)
			{
				var next:Int = StringTools.fastCodeAt(code, i + 1);
				if (next == '/'.code)
				{
					var end:Int = code.indexOf('\n', i);
					if (end < 0)
						end = n;
					out.add(code.substring(i, end));
					i = end;
					continue;
				}
				if (next == '*'.code)
				{
					var end:Int = code.indexOf('*/', i + 2);
					end = end < 0 ? n : end + 2;
					out.add(code.substring(i, end));
					i = end;
					continue;
				}
			}

			// strings
			if (c == '"'.code || c == "'".code)
			{
				var j:Int = i + 1;
				while (j < n)
				{
					var d:Int = StringTools.fastCodeAt(code, j);
					if (d == '\\'.code)
					{
						j += 2;
						continue;
					}
					j++;
					if (d == c)
						break;
				}
				if (j > n)
					j = n;
				out.add(code.substring(i, j));
				i = j;
				last = c;
				continue;
			}

			// palabras
			if (isIdentStart(c))
			{
				var j:Int = i + 1;
				while (j < n && isIdentChar(StringTools.fastCodeAt(code, j)))
					j++;
				var word:String = code.substring(i, j);
				if (word == 'typedef' && last != '.'.code)
				{
					// los typedef son solo tipos: se sacan (el parser no entiende `?campo:Tipo`)
					var end:Int = typedefEnd(code, j);
					var removed:String = code.substring(i, end);
					for (k in 0...removed.length)
						out.add(removed.charAt(k) == '\n' ? '\n' : ' ');
					i = end;
					continue;
				}
				if (word == 'enum' && enums != null && last != '.'.code)
				{
					var end:Int = readEnum(code, j, enums);
					if (end > 0)
					{
						for (k in i...end)
							out.add(code.charAt(k) == '\n' ? '\n' : ' ');
						i = end;
						continue;
					}
				}
				if ((word == 'final' || word == 'dynamic') && last != '.'.code)
				{
					var k:Int = j;
					while (k < n && isSpace(StringTools.fastCodeAt(code, k)))
						k++;
					var e:Int = k;
					while (e < n && isIdentChar(StringTools.fastCodeAt(code, e)))
						e++;
					var nextWord:String = code.substring(k, e);
					if (nextWord == 'function' || nextWord == 'class' || nextWord == 'var')
						word = ''; // "final function" -> "function"
					else if (word == 'final')
						word = 'var'; // "final x = 1" -> "var x = 1"
				}
				out.add(word);
				i = j;
				last = 'a'.code;
				continue;
			}

			out.addChar(c);
			if (!isSpace(c))
				last = c;
			i++;
		}
		return out.toString();
	}

	/** Lee `enum X { A; B; }` o `enum abstract X(Int) { var A = 0; }` y devuelve dónde termina (0 si no era uno). */
	static function readEnum(code:String, from:Int, enums:Array<HxcEnum>):Int
	{
		var open:Int = code.indexOf('{', from);
		if (open < 0)
			return 0;
		var head:EReg = ~/^\s*(abstract\s+)?(\w+)\s*(?:<[^>]*>)?\s*(?:\((\w+)\))?/;
		if (!head.match(code.substring(from, open)))
			return 0;
		var depth:Int = 0;
		var end:Int = open;
		while (end < code.length)
		{
			var c:String = code.charAt(end++);
			if (c == '/' && code.charAt(end) == '/')
			{
				var line:Int = code.indexOf('\n', end);
				end = line < 0 ? code.length : line;
			}
			else if (c == '/' && code.charAt(end) == '*')
			{
				var close:Int = code.indexOf('*/', end);
				end = close < 0 ? code.length : close + 2;
			}
			else if (c == '{')
				depth++;
			else if (c == '}' && --depth == 0)
				break;
		}

		var body:String = code.substring(open + 1, end - 1);
		body = ~/\/\*[\s\S]*?\*\//g.replace(body, '');
		body = ~/\/\/[^\n]*/g.replace(body, '');
		var result:HxcEnum = {name: head.matched(2), isAbstract: head.matched(1) != null && head.matched(1).length > 0, values: []};
		var entry:EReg = result.isAbstract ? ~/^\s*(?:public\s+|static\s+|inline\s+)*(?:var|final)\s+(\w+)\s*(?::[^=;]+)?(?:=\s*([^;]+))?$/ : ~/^\s*(\w+)\s*(?:\(.*\))?\s*$/;
		var number:Int = 0;
		for (line in body.split(';'))
		{
			if (!entry.match(line))
				continue;
			var value:Dynamic = result.name + '.' + entry.matched(1);
			if (result.isAbstract)
			{
				var written:String = entry.matched(2) != null ? entry.matched(2).trim() : '';
				if (written.length == 0)
					value = head.matched(3) == 'Int' ? number : entry.matched(1);
				else if (written.charAt(0) == '"' || written.charAt(0) == "'")
					value = written.substring(1, written.length - 1);
				else if (written.startsWith('0x') || written.indexOf('.') < 0)
					value = Std.parseInt(written);
				else
					value = Std.parseFloat(written);
				if (Std.isOfType(value, Int))
					number = (value : Int) + 1;
			}
			if (value != null)
				result.values.push({name: entry.matched(1), value: value});
		}
		enums.push(result);
		return end;
	}

	/** Dónde termina `typedef X = { ... }` o `typedef X = Tipo;` (después del `;` si hay). */
	static function typedefEnd(code:String, from:Int):Int
	{
		var n:Int = code.length;
		var i:Int = from;
		while (i < n && code.charAt(i) != '=' && code.charAt(i) != '{' && code.charAt(i) != ';')
			i++;
		if (i < n && code.charAt(i) == '=')
			i++;
		while (i < n && isSpace(StringTools.fastCodeAt(code, i)))
			i++;
		if (i < n && code.charAt(i) == '{')
		{
			var depth:Int = 0;
			while (i < n)
			{
				var c:String = code.charAt(i);
				if (c == '{')
					depth++;
				else if (c == '}')
				{
					depth--;
					if (depth == 0)
					{
						i++;
						break;
					}
				}
				i++;
			}
		}
		else
			while (i < n && code.charAt(i) != ';' && code.charAt(i) != '\n')
				i++;
		var k:Int = i;
		while (k < n && (code.charAt(k) == ' ' || code.charAt(k) == '\t'))
			k++;
		if (k < n && code.charAt(k) == ';')
			i = k + 1;
		return i;
	}

	static inline function isIdentStart(c:Int):Bool
		return (c >= 'a'.code && c <= 'z'.code) || (c >= 'A'.code && c <= 'Z'.code) || c == '_'.code;

	static inline function isIdentChar(c:Int):Bool
		return isIdentStart(c) || (c >= '0'.code && c <= '9'.code);

	static inline function isSpace(c:Int):Bool
		return c == ' '.code || c == '\t'.code || c == '\n'.code || c == '\r'.code;

	// ----- utilidades de Expr (con o sin hscriptPos) -----

	static inline function def(e:Expr):ExprDef
		return #if hscriptPos e.e #else e #end;

	static function make(d:ExprDef):Expr
	{
		#if hscriptPos
		return rulescript.Tools.toExpr(d);
		#else
		return d;
		#end
	}

	static function makeAt(d:ExprDef, at:Expr):Expr
	{
		#if hscriptPos
		if (at == null)
			return rulescript.Tools.toExpr(d);
		return {
			e: d,
			pmin: at.pmin,
			pmax: at.pmax,
			origin: at.origin,
			line: at.line
		};
		#else
		return d;
		#end
	}
}

/** Un enum de un .hxc: sus valores son textos ("Estado.A") o, en los `enum abstract`, los que tenga escritos. */
typedef HxcEnum =
{
	var name:String;
	var isAbstract:Bool;
	var values:Array<{name:String, value:Dynamic}>;
}

/** El parser de RuleScript con dos detalles más para el código de V-Slice. */
class HxcScriptParser extends HScriptParserPlus
{
	public function new()
	{
		super();
		allowJSON = true;
		allowMetadata = true;
		allowTypes = true;
		allowStringInterpolation = true;
		// `x is T == false` -> `(x is T) == false` (igual en todas las plataformas)
		opPriority.set('is', 0);
	}

	/**
	 * Salta un bloque `#if` apagado. El parser de RuleScript deja los textos con comillas simples a medio leer, y
	 * tomaba lo que dicen por código: un signo o un acento en una parte que ni se usa rompía el archivo entero.
	 */
	override function skipTokens():Void
	{
		var spot:Int = preprocStack.length - 1;
		var block = preprocStack[spot];
		var start:Int = currentPos;
		while (true)
		{
			var tk:Token = token();
			if (tk == TEof)
				error(EInvalidPreprocessor('Unclosed'), start, start);
			if (preprocStack[spot] != block)
			{
				push(tk);
				break;
			}
			switch (tk)
			{
				case TApostr:
					skipText();
				default:
			}
		}
	}

	/** Salta hasta la comilla simple que cierra, con los `${...}` que haya en el medio. */
	function skipText():Void
	{
		var start:Int = line;
		while (true)
		{
			var c:Int = nextChar();
			if (StringTools.isEof(c))
			{
				line = start;
				error(EUnterminatedString, currentPos, currentPos);
				return;
			}
			if (c == "'".code)
				return;
			if (c == '\n'.code)
				line++;
			else if (c == '\\'.code)
				nextChar();
			else if (c == '$'.code)
			{
				c = nextChar();
				if (c == '{'.code)
					skipBraces();
				else
					this.char = c;
			}
		}
	}

	function skipBraces():Void
	{
		var depth:Int = 1;
		while (depth > 0)
		{
			var c:Int = nextChar();
			if (StringTools.isEof(c))
				return;
			if (c == '{'.code)
				depth++;
			else if (c == '}'.code)
				depth--;
			else if (c == "'".code)
				skipText();
			else if (c == '"'.code)
				readString(c);
		}
	}

	inline function nextChar():Int
	{
		if (this.char < 0)
			return readChar();
		var c:Int = this.char;
		this.char = -1;
		return c;
	}

	/** `function f() return x;` deja un ";" suelto después de la función. */
	override function parseField():FieldDecl
	{
		var field:FieldDecl = super.parseField();
		maybe(TSemicolon);
		return field;
	}
}
#end
