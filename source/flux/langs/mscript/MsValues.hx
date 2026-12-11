package flux.langs.mscript;

import flux.langs.mscript.MsAst;

/*
 * mscript (https://github.com/chrisrink10/mscript), de Chris Rink, licencia Apache 2.0:
 * ver LICENSE-mscript.txt en esta carpeta.
 *
 * Flux Engine: los valores de mscript. Los números siguen obj.c del original (int y
 * float; los bool cuentan como 0 y 1 en las cuentas), pero los int son de 32 bits como
 * en Haxe: una cuenta que no entra pasa a ser float.
 *
 *   null, true/false, Int, Float (o MsFloat), String
 *   Array<Dynamic>  -> las listas [1, 2, 3]
 *   MsObject        -> los objetos {"a": 1} (las claves quedan en orden)
 *   MsClosure       -> las funciones del script
 *   MsNative        -> las $funciones de MsLib
 *   cualquier otra cosa es un objeto de Haxe (el juego)
 */

/**
 * Un float de mscript. Todos van en una caja:
 * - hxcpp y JavaScript guardan 2.0 adentro de un Dynamic como el Int 2;
 * - en hxcpp, una lista (Array<Dynamic>) o un Map con Int pasa todos sus Int a Float
 *   apenas se le mete un Float de verdad ([512, 0.5] quedaría [512.0, 0.5]).
 * Con la caja, en las listas solo hay Int y objetos, y cada número sigue siendo lo que era.
 */
class MsFloat
{
	public final value:Float;

	public function new(value:Float)
		this.value = value;

	public function toString():String
		return MsValues.show(this);
}

/**
 * Un valor guardado en un Map. En hxcpp, un Map<String, Dynamic> que tiene solo Int los
 * convierte a todos en Float cuando se le mete un Float (y 512 pasaría a ser 512.0): con
 * la celda el Map guarda objetos y cada número sigue siendo lo que era.
 */
class MsCell
{
	public var value:Dynamic;

	public inline function new(value:Dynamic)
		this.value = value;
}

/** Un objeto de mscript: claves de texto en el orden en que se agregaron. */
class MsObject
{
	public var keys(default, null):Array<String> = [];

	var map:haxe.ds.StringMap<MsCell> = new haxe.ds.StringMap();

	public function new() {}

	public inline function exists(key:String):Bool
		return map.exists(key);

	public function get(key:String):Dynamic
	{
		var cell:MsCell = map.get(key);
		return cell != null ? cell.value : null;
	}

	public function set(key:String, value:Dynamic):Void
	{
		var cell:MsCell = map.get(key);
		if (cell != null)
			cell.value = value;
		else
		{
			keys.push(key);
			map.set(key, new MsCell(value));
		}
	}

	public function remove(key:String):Bool
	{
		if (!map.remove(key))
			return false;
		keys.remove(key);
		return true;
	}

	public inline function count():Int
		return keys.length;

	public function toString():String
		return MsValues.show(this);
}

/** Una función del script, con las variables de donde se creó. */
class MsClosure
{
	public var def(default, null):MsFuncDef;
	public var scope(default, null):MsScope;
	/** El archivo donde está (para los errores) */
	public var file(default, null):String;

	public function new(def:MsFuncDef, scope:MsScope, file:String)
	{
		this.def = def;
		this.scope = scope;
		this.file = file;
	}

	public function toString():String
		return def.name != null ? '<func ${def.name}>' : '<func>';
}

/** Una $función hecha en Haxe (MsLib). */
class MsNative
{
	public var name(default, null):String;
	public var fn(default, null):Array<Dynamic>->Dynamic;

	public function new(name:String, fn:Array<Dynamic>->Dynamic)
	{
		this.name = name;
		this.fn = fn;
	}

	public function toString():String
		return '<func $$$name>';
}

/** Las variables de un bloque (o de una función, o del archivo). */
class MsScope
{
	public var parent(default, null):MsScope;

	/** El scope de un archivo: ahí se puede volver a declarar (al cargar el código otra vez). */
	public var top:Bool = false;

	var vars:haxe.ds.StringMap<MsCell>;

	public function new(?parent:MsScope)
		this.parent = parent;

	public inline function has(name:String):Bool
		return vars != null && vars.exists(name);

	public inline function get(name:String):Dynamic
		return vars.get(name).value;

	public function declare(name:String, value:Dynamic):Void
	{
		if (vars == null)
			vars = new haxe.ds.StringMap();
		vars.set(name, new MsCell(value));
	}

	public inline function assign(name:String, value:Dynamic):Void
		vars.get(name).value = value;

	public function remove(name:String):Bool
		return vars != null && vars.remove(name);

	/** El scope donde está declarada la variable, o null. */
	public function find(name:String):MsScope
	{
		var s:MsScope = this;
		while (s != null)
		{
			if (s.vars != null && s.vars.exists(name))
				return s;
			s = s.parent;
		}
		return null;
	}

	public function names():Array<String>
		return vars == null ? [] : [for (k in vars.keys()) k];
}

class MsValues
{
	public static inline var INT_MAX:Float = 2147483647;
	public static inline var INT_MIN:Float = -2147483648;

	/** Un float de mscript (en su caja, ver MsFloat). */
	public static inline function mkFloat(f:Float):Dynamic
		return new MsFloat(f);

	/** Un valor que llega del juego: los Float van a su caja (ver MsFloat). */
	public static function fromHost(v:Dynamic):Dynamic
	{
		if (v != null && Type.typeof(v) == TFloat)
			return new MsFloat(v);
		return v;
	}

	/** Un int de mscript, o un float si no entra en 32 bits. */
	public static function mkInt(f:Float):Dynamic
	{
		if (f >= INT_MIN && f <= INT_MAX && Math.ffloor(f) == f)
			return Std.int(f);
		return mkFloat(f);
	}

	/** Si es un número de mscript (los bool también cuentan, como en el original). */
	public static function isNum(v:Dynamic):Bool
	{
		if (v == null)
			return false;
		if (Std.isOfType(v, MsFloat))
			return true;
		return switch (Type.typeof(v))
		{
			case TInt | TFloat | TBool: true;
			default: false;
		}
	}

	public static function isFloat(v:Dynamic):Bool
		return v != null && (Std.isOfType(v, MsFloat) || Type.typeof(v) == TFloat);

	/** Un int o un bool (lo que va con los operadores de bits y \) */
	public static function isIntLike(v:Dynamic):Bool
	{
		if (v == null)
			return false;
		return switch (Type.typeof(v))
		{
			case TInt | TBool: true;
			default: false;
		}
	}

	public static function toFloat(v:Dynamic):Float
	{
		if (Std.isOfType(v, MsFloat))
			return (v : MsFloat).value;
		if (Std.isOfType(v, Bool))
			return (v : Bool) ? 1 : 0;
		// * 1.0: en algunos targets un Int adentro de un Dynamic sigue siendo Int (y 2147483647 + 1 da la vuelta)
		if (Type.typeof(v) == TInt)
			return (v : Int) * 1.0;
		return (v : Float);
	}

	public static function toInt(v:Dynamic):Int
	{
		if (Std.isOfType(v, Bool))
			return (v : Bool) ? 1 : 0;
		if (Std.isOfType(v, MsFloat) || Type.typeof(v) == TFloat)
		{
			var f:Float = toFloat(v);
			if (!Math.isFinite(f))
				return 0;
			return Std.int(f);
		}
		return (v : Int);
	}

	public static function negate(v:Dynamic):Dynamic
	{
		if (isFloat(v))
			return mkFloat(-toFloat(v));
		return mkInt(-toFloat(v));
	}

	/** El valor para Haxe: los MsFloat se vuelven Float. */
	public static inline function unbox(v:Dynamic):Dynamic
		return Std.isOfType(v, MsFloat) ? (v : MsFloat).value : v;

	/** Verdadero o falso, como en Python: null, false, 0, "", [] y {} son falsos. */
	public static function truthy(v:Dynamic):Bool
	{
		if (v == null)
			return false;
		if (Std.isOfType(v, Bool))
			return (v : Bool);
		if (Std.isOfType(v, MsFloat))
			return (v : MsFloat).value != 0;
		switch (Type.typeof(v))
		{
			case TInt:
				return (v : Int) != 0;
			case TFloat:
				return (v : Float) != 0;
			default:
		}
		if (Std.isOfType(v, String))
			return (v : String).length > 0;
		if (Std.isOfType(v, Array))
			return (v : Array<Dynamic>).length > 0;
		if (Std.isOfType(v, MsObject))
			return (v : MsObject).count() > 0;
		return true;
	}

	/** `==`: los números por valor (1 == 1.0), los textos por texto y lo demás por referencia. */
	public static function equals(a:Dynamic, b:Dynamic):Bool
	{
		if (a == null || b == null)
			return a == null && b == null;
		if (isNum(a) && isNum(b))
			return toFloat(a) == toFloat(b);
		if (Std.isOfType(a, String) && Std.isOfType(b, String))
			return (a : String) == (b : String);
		if (Std.isOfType(a, MsFloat) || Std.isOfType(b, MsFloat))
			return false;
		return a == b;
	}

	/** El nombre del tipo, como lo devuelve $type(...) */
	public static function typeName(v:Dynamic):String
	{
		if (v == null)
			return 'null';
		if (Std.isOfType(v, Bool))
			return 'bool';
		if (isFloat(v))
			return 'float';
		if (Type.typeof(v) == TInt)
			return 'int';
		if (Std.isOfType(v, String))
			return 'str';
		if (Std.isOfType(v, Array))
			return 'array';
		if (Std.isOfType(v, MsObject))
			return 'object';
		if (Std.isOfType(v, MsClosure) || Std.isOfType(v, MsNative) || Reflect.isFunction(v))
			return 'func';
		return LangHost.typeName(v);
	}

	/** Un número como texto: los float enteros con .0 (3.0), como en Python. */
	public static function showNum(v:Dynamic):String
	{
		if (!isFloat(v))
			return Std.string(toInt(v));
		var f:Float = toFloat(v);
		if (Math.isNaN(f))
			return 'nan';
		if (!Math.isFinite(f))
			return f > 0 ? 'inf' : '-inf';
		if (Math.ffloor(f) == f && Math.abs(f) < 1e15)
		{
			var s:String = Std.string(f);
			return s.indexOf('.') < 0 && s.indexOf('e') < 0 ? s + '.0' : s;
		}
		return Std.string(f);
	}

	/** El texto de un valor ($str, $print): los textos van sin comillas. */
	public static function show(v:Dynamic):String
	{
		if (Std.isOfType(v, String))
			return v;
		return repr(v, 0);
	}

	/** Como show, pero los textos de adentro de listas y objetos van entre comillas. */
	public static function repr(v:Dynamic, depth:Int):String
	{
		if (v == null)
			return 'null';
		if (depth > 20)
			return '...';
		if (Std.isOfType(v, Bool))
			return (v : Bool) ? 'true' : 'false';
		if (isNum(v))
			return showNum(v);
		if (Std.isOfType(v, String))
			return quote(v);
		if (Std.isOfType(v, Array))
			return '[' + [for (x in (v : Array<Dynamic>)) repr(x, depth + 1)].join(', ') + ']';
		if (Std.isOfType(v, MsObject))
		{
			var o:MsObject = v;
			return '{' + [for (k in o.keys) quote(k) + ': ' + repr(o.get(k), depth + 1)].join(', ') + '}';
		}
		if (Std.isOfType(v, MsClosure) || Std.isOfType(v, MsNative))
			return Std.string(v);
		return Std.string(v);
	}

	public static function quote(s:String):String
	{
		var buf:StringBuf = new StringBuf();
		buf.addChar('"'.code);
		for (i in 0...s.length)
		{
			var c:Int = StringTools.fastCodeAt(s, i);
			switch (c)
			{
				case '"'.code:
					buf.add('\\"');
				case '\\'.code:
					buf.add('\\\\');
				case '\n'.code:
					buf.add('\\n');
				case '\t'.code:
					buf.add('\\t');
				case '\r'.code:
					buf.add('\\r');
				default:
					buf.addChar(c);
			}
		}
		buf.addChar('"'.code);
		return buf.toString();
	}
}
