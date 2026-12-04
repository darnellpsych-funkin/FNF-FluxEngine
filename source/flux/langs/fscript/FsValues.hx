package flux.langs.fscript;

import flux.langs.fscript.FsAst;

/**
 * Los valores de FScript en Flux. Los int, float, bool y string son los de Haxe (los int
 * de 32 bits), y los objetos del juego se usan tal cual.
 */
class FsUnit
{
	public static final UNIT:FsUnit = new FsUnit();

	function new() {}

	public function toString():String
		return '()';
}

/**
 * Un float de FScript que hxcpp guardaría como Int (dentro de un Dynamic, hxcpp convierte
 * 0.0, 1.0 ... 255.0 en Int): va en una caja para no perder que es float.
 */
class FsFloat
{
	public final value:Float;

	public function new(value:Float)
		this.value = value;
}

/** Una lista de FScript: inmutable, enlazada como en F# (con el largo guardado). */
class FsList
{
	public static final NIL:FsList = new FsList(null, null, 0);

	public final head:Dynamic;
	public final tail:FsList;
	public final length:Int;

	function new(head:Dynamic, tail:FsList, length:Int)
	{
		this.head = head;
		this.tail = tail;
		this.length = length;
	}

	public static inline function cons(head:Dynamic, tail:FsList):FsList
		return new FsList(head, tail, tail.length + 1);

	public static function fromArray(items:Array<Dynamic>):FsList
	{
		var list:FsList = NIL;
		var i:Int = items.length - 1;
		while (i >= 0)
		{
			list = cons(items[i], list);
			i--;
		}
		return list;
	}

	public function toArray():Array<Dynamic>
	{
		var out:Array<Dynamic> = [];
		var l:FsList = this;
		while (l.length > 0)
		{
			out.push(l.head);
			l = l.tail;
		}
		return out;
	}

	public inline function iterator():FsListIterator
		return new FsListIterator(this);
}

class FsListIterator
{
	var current:FsList;

	public inline function new(list:FsList)
		current = list;

	public inline function hasNext():Bool
		return current.length > 0;

	public inline function next():Dynamic
	{
		var value:Dynamic = current.head;
		current = current.tail;
		return value;
	}
}

class FsTuple
{
	public final items:Array<Dynamic>;

	public function new(items:Array<Dynamic>)
		this.items = items;
}

/** Un record: los campos ordenados por nombre (como los muestra FScript). */
class FsRecord
{
	public final keys:Array<String>;
	public final values:Array<Dynamic>;

	public function new(keys:Array<String>, values:Array<Dynamic>)
	{
		this.keys = keys;
		this.values = values;
	}

	public static function make(names:Array<String>, items:Array<Dynamic>):FsRecord
	{
		var keys:Array<String> = [];
		var values:Array<Dynamic> = [];
		for (i in 0...names.length)
		{
			var at:Int = keys.indexOf(names[i]);
			if (at >= 0)
			{
				values[at] = items[i];
				continue;
			}
			var pos:Int = 0;
			while (pos < keys.length && FsLib.compareStrings(keys[pos], names[i]) < 0)
				pos++;
			keys.insert(pos, names[i]);
			values.insert(pos, items[i]);
		}
		return new FsRecord(keys, values);
	}

	public inline function indexOf(name:String):Int
		return keys.indexOf(name);

	public function with(name:String, value:Dynamic):FsRecord
	{
		var at:Int = keys.indexOf(name);
		if (at >= 0)
		{
			var values:Array<Dynamic> = this.values.copy();
			values[at] = value;
			return new FsRecord(keys, values);
		}
		return make(keys.concat([name]), values.concat([value]));
	}
}

/**
 * Un map de FScript: inmutable y ordenado por la clave (string, int, bool o un caso de
 * unión sin datos), como el Map de F#.
 */
class FsMap
{
	public static final EMPTY:FsMap = new FsMap([], []);

	public final keys:Array<Dynamic>;
	public final values:Array<Dynamic>;

	public function new(keys:Array<Dynamic>, values:Array<Dynamic>)
	{
		this.keys = keys;
		this.values = values;
	}

	public var length(get, never):Int;

	inline function get_length():Int
		return keys.length;

	/** Dónde está la clave, o -(lugar donde iría) - 1. */
	public function find(key:Dynamic):Int
	{
		var lo:Int = 0;
		var hi:Int = keys.length - 1;
		while (lo <= hi)
		{
			var mid:Int = (lo + hi) >> 1;
			var c:Int = FsLib.compareKeys(keys[mid], key);
			if (c == 0)
				return mid;
			if (c < 0)
				lo = mid + 1;
			else
				hi = mid - 1;
		}
		return -lo - 1;
	}

	public inline function has(key:Dynamic):Bool
		return find(key) >= 0;

	public function set(key:Dynamic, value:Dynamic):FsMap
	{
		var at:Int = find(key);
		var keys:Array<Dynamic> = this.keys.copy();
		var values:Array<Dynamic> = this.values.copy();
		if (at >= 0)
			values[at] = value;
		else
		{
			keys.insert(-at - 1, key);
			values.insert(-at - 1, value);
		}
		return new FsMap(keys, values);
	}

	public function remove(key:Dynamic):FsMap
	{
		var at:Int = find(key);
		if (at < 0)
			return this;
		var keys:Array<Dynamic> = this.keys.copy();
		var values:Array<Dynamic> = this.values.copy();
		keys.splice(at, 1);
		values.splice(at, 1);
		return new FsMap(keys, values);
	}
}

class FsOption
{
	public static final NONE:FsOption = new FsOption(false, null);

	public final isSome:Bool;
	public final value:Dynamic;

	function new(isSome:Bool, value:Dynamic)
	{
		this.isSome = isSome;
		this.value = value;
	}

	public static inline function some(value:Dynamic):FsOption
		return new FsOption(true, value);

	public static inline function of(value:Null<Dynamic>, has:Bool):FsOption
		return has ? some(value) : NONE;
}

/** Un caso de una unión: `Circle 3`, `Point`. */
class FsUnion
{
	public final typeName:String;
	public final caseName:String;
	public final payload:Dynamic;
	public final hasPayload:Bool;

	public function new(typeName:String, caseName:String, payload:Dynamic, hasPayload:Bool)
	{
		this.typeName = typeName;
		this.caseName = caseName;
		this.payload = payload;
		this.hasPayload = hasPayload;
	}
}

/** El constructor de un caso con datos (`Circle`), que es una función. */
class FsCtor
{
	public final typeName:String;
	public final caseName:String;

	public function new(typeName:String, caseName:String)
	{
		this.typeName = typeName;
		this.caseName = caseName;
	}
}

class FsClosure
{
	public final param:FsParam;
	public final body:FsExpr;
	public final env:FsEnv;

	public function new(param:FsParam, body:FsExpr, env:FsEnv)
	{
		this.param = param;
		this.body = body;
		this.env = env;
	}
}

/** Una función de la biblioteca (List.map...), que se puede aplicar de a un argumento. */
class FsNative
{
	public final name:String;
	public final arity:Int;
	public final fn:Array<Dynamic>->Dynamic;
	public final args:Array<Dynamic>;

	public function new(name:String, arity:Int, fn:Array<Dynamic>->Dynamic, args:Array<Dynamic>)
	{
		this.name = name;
		this.arity = arity;
		this.fn = fn;
		this.args = args;
	}
}

class FsTypeToken
{
	public final name:String;

	public function new(name:String)
		this.name = name;
}

/** Ref.create: una caja que se puede cambiar. */
class FsRef
{
	public var value:Dynamic;

	public function new(value:Dynamic)
		this.value = value;
}

/** Una tarea (Task.spawn): en Flux corre en el momento, así que ya tiene su resultado. */
class FsTask
{
	public final value:Dynamic;

	public function new(value:Dynamic)
		this.value = value;
}

class FsMailbox
{
	public final handler:Dynamic;
	public var state:Dynamic;
	public var finished:Bool = false;

	public function new(handler:Dynamic, state:Dynamic)
	{
		this.handler = handler;
		this.state = state;
	}
}

/** Una llamada en posición de cola: el intérprete la sigue sin crecer la pila. */
class FsTailCall
{
	public final fn:Dynamic;
	public final arg:Dynamic;
	public final line:Int;

	public function new(fn:Dynamic, arg:Dynamic, line:Int)
	{
		this.fn = fn;
		this.arg = arg;
		this.line = line;
	}
}

/**
 * Las variables locales: una cadena de nombres que termina en la raíz del módulo
 * (name == null), que tiene las globales del archivo.
 */
class FsEnv
{
	public final name:String;
	public var value:Dynamic;
	public final next:FsEnv;
	public final mutable:Bool;
	public final module:FsModule;

	public function new(name:String, value:Dynamic, next:FsEnv, mutable:Bool = false, ?module:FsModule)
	{
		this.name = name;
		this.value = value;
		this.next = next;
		this.mutable = mutable;
		this.module = module;
	}
}

/** Un archivo .fss: sus globales, sus tipos y sus `let mutable`. */
class FsModule
{
	public var file:String;
	public final globals:Map<String, Dynamic> = new Map();
	public final types:Map<String, FsTypeDef> = new Map();
	public final mutables:Map<String, Bool> = new Map();
	public final root:FsEnv;

	public function new(file:String)
	{
		this.file = file;
		root = new FsEnv(null, null, null, false, this);
	}
}
