package flux.langs.gdscript;

import flux.langs.gdscript.GdAst;
import flux.langs.gdscript.GdTree;
import flux.langs.gdscript.GdValues;

/** Una expresión ya compilada. */
typedef GdEval = (fr:GdFrame) -> Dynamic;

/** Guarda un valor en una variable, un campo o un índice. */
typedef GdStore = (fr:GdFrame, value:Dynamic) -> Void;

enum abstract GdOpKind(Int)
{
	/** Hace `eval` */
	var OEval;

	var OJump;

	/** Salta si `eval` es falso */
	var OJumpFalse;

	/** Vuelve atrás en un bucle */
	var OLoop;

	var OReturn;

	/** Espera a `eval` y deja el valor en `slot` */
	var OAwait;

	/** El próximo elemento del GdIter de `slot`; salta si no hay más */
	var ONext;
}

/** Una instrucción: las funciones son una lista de estas, así un await puede dejarlas por la mitad. */
class GdOp
{
	public var kind:GdOpKind;
	public var line:Int;
	public var eval:GdEval;
	public var to:Int = -1;
	public var slot:Int = -1;

	/** Dónde queda el elemento (ONext) */
	public var store:GdStore;

	public function new(kind:GdOpKind, line:Int, ?eval:GdEval, slot:Int = -1)
	{
		this.kind = kind;
		this.line = line;
		this.eval = eval;
		this.slot = slot;
	}
}

/** Los tipos que cambian el valor al guardarlo (`var x: int = 5.5` guarda 5). */
enum abstract GdConv(Int) from Int to Int
{
	var CNone = 0;
	var CInt = 1;
	var CFloat = 2;
	var CBool = 3;
	var CString = 4;

	/** Un tipo conocido que se guarda como está */
	var COther = 5;
}

class GdFunc
{
	public var name:String;
	public var def:GdFuncDef = null;
	public var cls:GdClass;
	public var line:Int;
	public var isStatic:Bool = false;
	public var isLambda:Bool = false;
	public var paramNames:Array<String> = [];
	public var paramTypes:Array<GdConv> = [];
	public var defaults:Array<GdEval> = [];
	public var minArgs:Int = 0;

	/** `...resto`: los valores que sobran van en una lista, en la variable que sigue a los parámetros */
	public var rest:Bool = false;

	public var returnType:GdConv = CNone;

	/** Cuántas variables usa */
	public var slots:Int = 0;

	public var code:Array<GdOp> = [];

	/** En una lambda: de qué variables de afuera se copia el valor, y dónde queda */
	public var captureFrom:Array<Int> = [];

	public var captureTo:Array<Int> = [];

	/** _init llama a super(...): el objeto del juego se crea ahí */
	public var callsSuper:Bool = false;

	public function new(name:String, cls:GdClass, line:Int)
	{
		this.name = name;
		this.cls = cls;
		this.line = line;
	}
}

/** Una llamada: sus variables y por dónde va. */
class GdFrame
{
	public var fn:GdFunc;
	public var self:GdInstance;
	public var vars:Array<Dynamic>;
	public var pc:Int = 0;

	/** Lo que se le devolvió a quien la llamó, si está esperando algo */
	public var coroutine:GdCoroutine = null;

	public var suspended:Bool = false;

	/** Dónde va el valor de lo que espera */
	public var slot:Int = -1;

	public function new(fn:GdFunc, self:GdInstance)
	{
		this.fn = fn;
		this.self = self;
		vars = [];
		if (fn.slots > 0)
			vars[fn.slots - 1] = null;
	}
}

class GdCell
{
	public var value:Dynamic = null;
	public var defined:Bool = false;
	public var type:GdConv = CNone;

	public function new() {}
}

/** Una constante: se calcula la primera vez que se usa (puede usar otra que está más abajo). */
class GdConst
{
	public var name:String;
	public var type:GdConv = CNone;

	/** De dónde sale, para saber el tipo sin calcularla */
	public var expr:GdExpr = null;

	/** Ya se miró el tipo */
	public var typed:Bool = false;

	/** Los nombres de un enum */
	public var members:Map<String, GdConst> = null;

	/** Cómo se calcula */
	public var make:Void->Dynamic = null;

	var value:Dynamic = null;
	var done:Bool = false;
	var busy:Bool = false;

	public function new(name:String)
		this.name = name;

	public function get():Dynamic
	{
		if (done)
			return value;
		if (busy)
			throw 'La constante "$name" se necesita a sí misma';
		busy = true;
		try
			value = make()
		catch (e:Dynamic)
		{
			busy = false;
			throw e;
		}
		busy = false;
		done = true;
		return value;
	}
}

class GdMember
{
	public var name:String;
	public var index:Int;
	public var type:GdConv = CNone;
	public var def:GdVarDef;

	/** La clase que la declara (puede ser una de las que se extienden) */
	public var owner:GdClass;

	/** El tipo que se deduce de lo que se le guarda, si no tiene uno escrito */
	public var guessed:Null<GdConv> = null;

	/** `set(valor):` y `get:` */
	public var setter:GdFunc = null;

	public var getter:GdFunc = null;
	public var hasSetter:Bool;
	public var hasGetter:Bool;

	public function new(def:GdVarDef, index:Int)
	{
		this.def = def;
		this.name = def.name;
		this.index = index;
		hasSetter = def.setter != null || def.setterName != null;
		hasGetter = def.getter != null || def.getterName != null;
	}
}

/** Una clase de un script: el archivo entero, o un `class Nombre:` de adentro. */
class GdClass extends GdValue
{
	public var name(default, null):String;
	public var file(default, null):String;
	public var interp(default, null):GdInterp;
	public var def(default, null):GdClassDef;
	public var outer(default, null):GdClass;

	/** La clase del script que extiende */
	public var parent:GdClass = null;

	/** La clase del juego que extiende (FlxSprite, Sprite2D...), o null. La tienen también las que extienden a esta. */
	public var native:Dynamic = null;

	/** El nombre que va después de `extends` */
	public var baseName:String = 'RefCounted';

	public var consts:Map<String, GdConst> = new Map();
	public var classes:Map<String, GdClass> = new Map();
	public var statics:Map<String, GdCell> = new Map();
	public var methods:Map<String, GdFunc> = new Map();
	public var signals:Map<String, Bool> = new Map();

	/** Las variables de sus objetos: primero las de la clase que extiende */
	public var members:Array<GdMember> = [];

	public var memberByName:Map<String, GdMember> = new Map();

	/** Les pone el valor inicial a sus variables; `ready`, a las @onready */
	public var init:GdFunc = null;

	public var ready:GdFunc = null;
	public var staticInit:GdFunc = null;

	/** Por dónde va el compilador */
	public var linked:Bool = false;

	public var linking:Bool = false;
	public var compiled:Bool = false;
	public var started:Bool = false;

	var staticCallables:Map<String, GdCallable> = new Map();

	public function new(interp:GdInterp, name:String, file:String, def:GdClassDef, outer:GdClass)
	{
		this.interp = interp;
		this.name = name;
		this.file = file;
		this.def = def;
		this.outer = outer;
	}

	public function findMethod(name:String):GdFunc
	{
		var cls:GdClass = this;
		while (cls != null)
		{
			var fn:GdFunc = cls.methods.get(name);
			if (fn != null)
				return fn;
			cls = cls.parent;
		}
		return null;
	}

	public function hasSignal(name:String):Bool
	{
		var cls:GdClass = this;
		while (cls != null)
		{
			if (cls.signals.exists(name))
				return true;
			cls = cls.parent;
		}
		return false;
	}

	/** Una constante, un enum, una clase de adentro o una variable static, de esta o de las que extiende. */
	public function findStatic(name:String):Dynamic
	{
		var cls:GdClass = this;
		while (cls != null)
		{
			var constant:GdConst = cls.consts.get(name);
			if (constant != null)
				return constant.get();
			var inner:GdClass = cls.classes.get(name);
			if (inner != null)
				return inner;
			var cell:GdCell = cls.statics.get(name);
			if (cell != null)
				return cell.value;
			cls = cls.parent;
		}
		return GdValue.NONE;
	}

	public function findCell(name:String):GdCell
	{
		var cls:GdClass = this;
		while (cls != null)
		{
			var cell:GdCell = cls.statics.get(name);
			if (cell != null)
				return cell;
			cls = cls.parent;
		}
		return null;
	}

	public function isA(other:GdClass):Bool
	{
		var cls:GdClass = this;
		while (cls != null)
		{
			if (cls == other)
				return true;
			cls = cls.parent;
		}
		return false;
	}

	/** Todos sus nombres, para los errores. */
	public function memberNames():Array<String>
	{
		var names:Array<String> = [];
		var cls:GdClass = this;
		while (cls != null)
		{
			names = names.concat([for (name in cls.memberByName.keys()) name]);
			names = names.concat([for (name in cls.consts.keys()) name]);
			names = names.concat([for (name in cls.classes.keys()) name]);
			names = names.concat([for (name in cls.statics.keys()) name]);
			names = names.concat([for (name in cls.methods.keys()) name]);
			names = names.concat([for (name in cls.signals.keys()) name]);
			cls = cls.parent;
		}
		return names;
	}

	/** El nombre que está al final de los extends (Node, Sprite2D...). */
	public function rootName():String
		return parent != null ? parent.rootName() : baseName;

	public function callable(fn:GdFunc):GdCallable
	{
		var made:GdCallable = staticCallables.get(fn.name);
		if (made == null)
		{
			made = new GdCallable(interp, fn, null);
			staticCallables.set(fn.name, made);
		}
		return made;
	}

	/** Clase.new(...) */
	public function create(args:Array<Dynamic>):GdInstance
		return interp.instantiate(this, args);

	override public function getField(name:String):Dynamic
	{
		var value:Dynamic = findStatic(name);
		if (value != GdValue.NONE)
			return value;
		var fn:GdFunc = findMethod(name);
		if (fn != null && fn.isStatic)
			return callable(fn);
		return switch (name)
		{
			case 'resource_path': file;
			case 'new': GdCallable.native('new', create);
			default: GdValue.NONE;
		}
	}

	override public function setField(name:String, value:Dynamic):Bool
	{
		var cell:GdCell = findCell(name);
		if (cell == null)
			return false;
		cell.value = GdInterp.convert(cell.type, value);
		return true;
	}

	override public function typeName():String
		return 'GDScript';

	override public function toString():String
		return '<GDScript $name>';
}

/** Un objeto de una clase de un script. */
class GdInstance extends GdValue
{
	static var nextId:Int = 1;

	public var cls(default, null):GdClass;
	public var id(default, null):Int = nextId++;

	/** Sus variables, en el orden de cls.members */
	public var fields:Array<Dynamic>;

	/** El objeto del juego, si la clase extiende una (FlxSprite, Sprite2D...) */
	public var native:Dynamic = null;

	/** Su lugar en el árbol de nodos */
	public var node(get, null):GdNode = null;

	public var freed:Bool = false;

	function get_node():GdNode
	{
		if (node == null)
			node = new GdNode(cls.name);
		return node;
	}

	var signals:Map<String, GdSignal> = null;
	var bound:Map<String, GdCallable> = null;

	public function new(cls:GdClass)
		this.cls = cls;

	/** Pasa a ser de una clase que extiende la suya (más código en el mismo script). */
	public function become(cls:GdClass):Void
	{
		this.cls = cls;
		while (fields.length < cls.members.length)
		{
			var member:GdMember = cls.members[fields.length];
			fields.push(member.def.type != null ? GdType.initial(member.def.type.name) : null);
		}
	}

	public function signal(name:String):GdSignal
	{
		if (signals == null)
			signals = new Map();
		var made:GdSignal = signals.get(name);
		if (made == null)
		{
			made = new GdSignal(name, this);
			signals.set(name, made);
		}
		return made;
	}

	/** La función con este objeto. Siempre es la misma, para que disconnect() la encuentre. */
	public function callable(fn:GdFunc):GdCallable
	{
		if (fn.isStatic)
			return fn.cls.callable(fn);
		if (bound == null)
			bound = new Map();
		var made:GdCallable = bound.get(fn.name);
		if (made == null || made.fn != fn)
		{
			made = new GdCallable(cls.interp, fn, this);
			bound.set(fn.name, made);
		}
		return made;
	}

	/** Lo que tiene la clase del script (sin mirar el objeto del juego), o NONE. */
	public function getOwn(name:String):Dynamic
	{
		var member:GdMember = cls.memberByName.get(name);
		if (member != null)
			return cls.interp.getMemberValue(this, member);
		var value:Dynamic = cls.findStatic(name);
		if (value != GdValue.NONE)
			return value;
		var fn:GdFunc = cls.findMethod(name);
		if (fn != null)
			return callable(fn);
		if (cls.hasSignal(name) || (signals != null && signals.exists(name)))
			return signal(name);
		return GdValue.NONE;
	}

	override public function getField(name:String):Dynamic
	{
		var value:Dynamic = getOwn(name);
		if (value != GdValue.NONE)
			return value;
		if (native != null)
		{
			value = GdHost.readField(native, name);
			if (value != GdValue.NONE)
				return value;
		}
		return switch (name)
		{
			case 'name': node.name;
			case 'script': cls;
			default: GdValue.NONE;
		}
	}

	override public function setField(name:String, value:Dynamic):Bool
	{
		var member:GdMember = cls.memberByName.get(name);
		if (member != null)
		{
			cls.interp.setMemberValue(this, member, value);
			return true;
		}
		if (cls.setField(name, value))
			return true;
		if (native != null && GdHost.writeField(native, name, value))
			return true;
		if (name == 'name')
		{
			node.rename(GdOps.str(value));
			return true;
		}
		return false;
	}

	public function hasField(name:String):Bool
		return cls.memberByName.exists(name) || (native != null && GdHost.readField(native, name) != GdValue.NONE);

	override public function toHaxe():Dynamic
		return native != null ? native : this;

	override public function typeName():String
		return cls.name;

	override public function toString():String
	{
		var fn:GdFunc = cls.findMethod('_to_string');
		return fn != null ? GdOps.str(cls.interp.callFunc(fn, this, [])) : '<${cls.name}#$id>';
	}
}

/** Lo que recorre un `for`. */
class GdIter
{
	public var value(default, null):Dynamic = null;

	var list:Array<Dynamic> = null;
	var text:String = null;
	var instance:GdInstance = null;
	var state:Array<Dynamic> = null;
	var i:Float = 0;
	var end:Float = 0;
	var step:Float = 1;

	function new() {}

	public static function range(from:Float, to:Float, step:Float):GdIter
	{
		if (step == 0)
			throw 'El paso de range() no puede ser 0';
		var iter:GdIter = new GdIter();
		iter.i = from;
		iter.end = to;
		iter.step = step;
		return iter;
	}

	/** Cuántos números da un range(). */
	public function count():Float
	{
		var total:Float = Math.fceil((end - i) / step);
		return total > 0 ? total : 0;
	}

	public static function of(v:Dynamic):GdIter
	{
		var iter:GdIter = new GdIter();
		if (GdOps.isArray(v))
			iter.list = v;
		else if (GdOps.isNumber(v))
			iter.end = GdOps.toInt(v);
		else if (GdOps.isString(v))
			iter.text = v;
		else if (Std.isOfType(v, GdDict))
			iter.list = (cast v : GdDict).keys.copy();
		else if (Std.isOfType(v, GdVector2)) // for i in Vector2i(2, 5)
		{
			iter.i = (cast v : GdVector2).x;
			iter.end = (cast v : GdVector2).y;
		}
		else if (Std.isOfType(v, GdVector3))
			return range((cast v : GdVector3).x, (cast v : GdVector3).y, (cast v : GdVector3).z);
		else if (Std.isOfType(v, GdInstance) && (cast v : GdInstance).cls.findMethod('_iter_init') != null)
		{
			iter.instance = cast v;
			iter.state = [null];
		}
		else
		{
			iter.list = GdHost.items(v);
			if (iter.list == null)
				throw 'No se puede recorrer ${GdOps.typeName(v)} con un for';
		}
		return iter;
	}

	/** Pasa al próximo. false si no hay más. */
	public function next():Bool
	{
		if (list != null)
		{
			if (i >= list.length)
				return false;
			value = list[Std.int(i)];
			i++;
			return true;
		}
		if (text != null)
		{
			if (i >= text.length)
				return false;
			value = text.charAt(Std.int(i));
			i++;
			return true;
		}
		if (instance != null)
		{
			var fn:GdFunc = instance.cls.findMethod(i == 0 ? '_iter_init' : '_iter_next');
			i++;
			if (fn == null || !GdOps.truthy(instance.cls.interp.callFunc(fn, instance, [state], null, true)))
				return false;
			fn = instance.cls.findMethod('_iter_get');
			value = fn != null ? instance.cls.interp.callFunc(fn, instance, [state[0]], null, true) : null;
			return true;
		}
		if (step > 0 ? i >= end : i <= end)
			return false;
		value = GdOps.whole(i);
		i += step;
		return true;
	}
}
