package flux.langs.gdscript;

import flux.langs.gdscript.GdClass;
import flux.langs.gdscript.GdValues;

/** GDScript para Flux: las operaciones con los valores (sumar, comparar, pasar a texto, llamar...). */
class GdOps
{
	// ---------- cosas adentro de sí mismas ----------

	/** Las listas y los diccionarios que se están recorriendo ahora: uno puede tenerse a sí mismo adentro. */
	static var open:Array<Dynamic> = [];

	/** Empieza a recorrer `v` (después va rise). Devuelve false si ya se lo estaba recorriendo. */
	public static function dive(v:Dynamic):Bool
	{
		if (open.length >= 100)
			return false;
		for (other in open)
			if (other == v)
				return false;
		open.push(v);
		return true;
	}

	public static inline function rise():Void
		open.pop();

	/** El máximo de letras de un texto o de elementos de una lista: más que esto es un bucle que se fue de las manos. */
	public static inline var MAX_SIZE:Int = 50000000;

	public static function checkSize(size:Float, what:String):Void
		if (size > MAX_SIZE)
			throw '$what queda demasiado largo (${num(size)}): ¿un bucle que no debía seguir?';

	// ---------- tipos ----------

	public static inline function isInt(v:Dynamic):Bool
		return #if cpp untyped __cpp__('({0}.mPtr && {0}.mPtr->__GetType() == vtInt)', v) #else v != null && Type.typeof(v) == TInt #end;

	/** (en C++, un Float sin decimales de -1 a 255 llega como Int) */
	public static inline function isFloat(v:Dynamic):Bool
		return #if cpp untyped __cpp__('({0}.mPtr && {0}.mPtr->__GetType() == vtFloat)', v) #else v != null && Type.typeof(v) == TFloat #end;

	public static inline function isNumber(v:Dynamic):Bool
		return isInt(v) || isFloat(v);

	public static inline function isString(v:Dynamic):Bool
		return Std.isOfType(v, String);

	public static inline function isArray(v:Dynamic):Bool
		return Std.isOfType(v, Array);

	public static inline function isMap(v:Dynamic):Bool
		return Std.isOfType(v, haxe.Constraints.IMap);

	/** Un objeto anónimo de Haxe (la sección de un chart, por ejemplo). */
	public static function isAnonymous(v:Dynamic):Bool
		return v != null && Type.typeof(v) == TObject && !Std.isOfType(v, Class) && !Std.isOfType(v, Enum);

	/** Lo que devuelve `x is Tipo`, con los nombres de Godot (y los de Haxe para los objetos del juego). */
	public static function typeName(v:Dynamic):String
	{
		if (v == null)
			return 'null';
		if (Std.isOfType(v, GdInstance))
			return (cast v : GdInstance).cls.name;
		if (Std.isOfType(v, GdValue))
			return (cast v : GdValue).typeName();
		if (isString(v))
			return 'String';
		if (isArray(v))
			return 'Array';
		return switch (Type.typeof(v))
		{
			case TInt: 'int';
			case TFloat: 'float';
			case TBool: 'bool';
			case TFunction: 'Callable';
			default:
				var name:String = GdHost.platform.typeName(v);
				name != null ? name : LangHost.typeName(v);
		}
	}

	/** Los números de typeof(): los TYPE_* de Godot. */
	public static function typeId(v:Dynamic):Int
	{
		return switch (typeName(v))
		{
			case 'null': 0;
			case 'bool': 1;
			case 'int': 2;
			case 'float': 3;
			case 'String': 4;
			case 'Vector2': 5;
			case 'Vector2i': 6;
			case 'Rect2': 7;
			case 'Vector3': 9;
			case 'Vector3i': 10;
			case 'Color': 20;
			case 'Callable': 25;
			case 'Signal': 26;
			case 'Dictionary': 27;
			case 'Array': 28;
			default: 24;
		}
	}

	public static final TYPE_NAMES:Array<String> = [
		'Nil', 'bool', 'int', 'float', 'String', 'Vector2', 'Vector2i', 'Rect2', 'Rect2i', 'Vector3', 'Vector3i', 'Transform2D', 'Vector4', 'Vector4i',
		'Plane', 'Quaternion', 'AABB', 'Basis', 'Transform3D', 'Projection', 'Color', 'StringName', 'NodePath', 'RID', 'Object', 'Callable', 'Signal',
		'Dictionary', 'Array'
	];

	// ---------- conversiones ----------

	public static function toFloat(v:Dynamic):Float
	{
		if (isNumber(v))
			return v;
		if (Std.isOfType(v, Bool))
			return v ? 1 : 0;
		if (isString(v))
			return parseFloat(v);
		throw 'Tenía que ser un número y es ${typeName(v)}';
	}

	public static function toInt(v:Dynamic):Int
	{
		if (isInt(v))
			return v;
		if (isFloat(v))
			return truncInt(v);
		if (Std.isOfType(v, Bool))
			return v ? 1 : 0;
		if (isString(v))
			return truncInt(parseFloat(v));
		throw 'Tenía que ser un número y es ${typeName(v)}';
	}

	/** Un número al principio del texto (0 si no hay), como String.to_float(). */
	static function parseFloat(text:String):Float
	{
		var n:Float = Std.parseFloat(StringTools.trim(text));
		return Math.isNaN(n) ? 0 : n;
	}

	/** Sin los decimales, sin pasar por Int (para los números grandes). */
	public static inline function truncate(v:Float):Float
		return v < 0 ? Math.fceil(v) : Math.ffloor(v);

	static function truncInt(v:Float):Int
	{
		if (Math.isNaN(v))
			return 0;
		return v >= 2147483647 ? 2147483647 : v <= -2147483648.0 ? -2147483648 : Std.int(v);
	}

	/** Un número entero: Int si entra en 32 bits, si no queda como Float (los enteros de Godot tienen 64). */
	public static function whole(v:Float):Dynamic
	{
		if (v >= -2147483648.0 && v <= 2147483647)
			return Std.int(v);
		return truncate(v);
	}

	/** En un if: 0, "", [], {} y null son falsos. */
	public static function truthy(v:Dynamic):Bool
	{
		if (v == null)
			return false;
		if (Std.isOfType(v, Bool))
			return v;
		if (isNumber(v))
			return (v : Float) != 0;
		if (isString(v))
			return (v : String).length > 0;
		if (isArray(v))
			return (v : Array<Dynamic>).length > 0;
		if (Std.isOfType(v, GdValue))
			return (cast v : GdValue).truthy();
		return true;
	}

	// ---------- cuentas ----------

	static function badOperands(op:String, a:Dynamic, b:Dynamic):String
		return 'No se puede hacer ${typeName(a)} $op ${typeName(b)}';

	/** El resultado de una cuenta entre dos Int, que puede no entrar en 32 bits. */
	static inline function intResult(v:Float):Dynamic
		return v >= -2147483648.0 && v <= 2147483647 ? (Std.int(v) : Dynamic) : v;

	public static function add(a:Dynamic, b:Dynamic):Dynamic
	{
		if (isInt(a) && isInt(b))
			return intResult(0.0 + (a : Int) + (b : Int));
		if (isNumber(a) && isNumber(b))
			return (a : Float) + (b : Float);
		if (isString(a) || isString(b)) // en Godot los dos tienen que ser textos; acá también se puede sumar un número
		{
			var x:String = str(a);
			var y:String = str(b);
			checkSize(0.0 + x.length + y.length, 'El texto');
			return x + y;
		}
		if (isArray(a) && isArray(b))
		{
			checkSize(0.0 + (a : Array<Dynamic>).length + (b : Array<Dynamic>).length, 'La lista');
			return (a : Array<Dynamic>).concat(b);
		}
		return structs('+', a, b);
	}

	public static function sub(a:Dynamic, b:Dynamic):Dynamic
	{
		if (isInt(a) && isInt(b))
			return intResult(0.0 + (a : Int) - (b : Int));
		if (isNumber(a) && isNumber(b))
			return (a : Float) - (b : Float);
		return structs('-', a, b);
	}

	public static function mul(a:Dynamic, b:Dynamic):Dynamic
	{
		if (isInt(a) && isInt(b))
			return intResult(1.0 * (a : Int) * (b : Int));
		if (isNumber(a) && isNumber(b))
			return (a : Float) * (b : Float);
		return structs('*', a, b);
	}

	/**
	 * a / b cuando no se sabe si los dos son enteros. En C++ el zoom 1.0 de una cámara llega como el entero 1, así que
	 * acá la división siempre puede dar decimales. Cuando el compilador sabe que los dos son enteros usa divInt.
	 */
	public static function div(a:Dynamic, b:Dynamic):Dynamic
	{
		if (isNumber(a) && isNumber(b))
		{
			if (isInt(a) && isInt(b))
			{
				if ((b : Int) == 0)
					throw 'No se puede dividir por cero';
				if ((a : Int) % (b : Int) == 0)
					return Std.int((a : Int) / (b : Int));
			}
			return (a : Float) / (b : Float);
		}
		return structs('/', a, b);
	}

	/** Entre dos que el compilador sabe que son enteros: 5 / 2 es 2. */
	public static function divInt(a:Dynamic, b:Dynamic):Dynamic
	{
		if (isInt(a) && isInt(b))
		{
			if ((b : Int) == 0)
				throw 'No se puede dividir por cero';
			return whole((a : Int) / (b : Int));
		}
		return divFloat(a, b); // otro script le puso un decimal
	}

	public static function divFloat(a:Dynamic, b:Dynamic):Dynamic
	{
		if (isNumber(a) && isNumber(b))
			return (a : Float) / (b : Float);
		return structs('/', a, b);
	}

	public static function mod(a:Dynamic, b:Dynamic):Dynamic
	{
		if (isString(a))
			return format(a, b);
		if (isInt(a) && isInt(b))
		{
			if ((b : Int) == 0)
				throw 'No se puede dividir por cero';
			return (a : Int) % (b : Int);
		}
		if (isNumber(a) && isNumber(b))
			return (a : Float) % (b : Float); // (en Godot es fmod(a, b))
		return structs('%', a, b);
	}

	public static function pow(a:Dynamic, b:Dynamic):Dynamic
	{
		if (!isNumber(a) || !isNumber(b))
			throw badOperands('**', a, b);
		var result:Float = Math.pow(a, b);
		return isInt(a) && isInt(b) && (b : Int) >= 0 ? intResult(result) : result;
	}

	/** Las cuentas con Vector2, Color... */
	static function structs(op:String, a:Dynamic, b:Dynamic):Dynamic
	{
		var result:GdStruct = null;
		if (Std.isOfType(a, GdStruct))
		{
			if (Std.isOfType(b, GdStruct))
				result = (cast a : GdStruct).combine(op, cast b);
			else if (isNumber(b) && op != '+' && op != '-')
				result = (cast a : GdStruct).scaleBy(op, b);
		}
		else if (isNumber(a) && Std.isOfType(b, GdStruct) && (op == '*' || op == '/'))
			result = (cast b : GdStruct).scaleFrom(op, a);
		if (result == null)
			throw badOperands(op, a, b);
		return result;
	}

	public static function neg(v:Dynamic):Dynamic
	{
		if (isInt(v))
			return -(v : Int);
		if (isFloat(v))
			return -(v : Float);
		if (Std.isOfType(v, GdStruct))
			return (cast v : GdStruct).scaleBy('*', -1);
		throw 'No se puede hacer -${typeName(v)}';
	}

	public static function bits(op:String, a:Dynamic, b:Dynamic):Dynamic
	{
		if (Std.isOfType(a, Bool) && Std.isOfType(b, Bool))
		{
			return switch (op)
			{
				case '&': a && b;
				case '|': a || b;
				default: a != b;
			}
		}
		if (!isNumber(a) || !isNumber(b))
			throw badOperands(op, a, b);
		var x:Int = toInt(a);
		var y:Int = toInt(b);
		return switch (op)
		{
			case '&': x & y;
			case '|': x | y;
			case '^': x ^ y;
			case '<<': x << y;
			default: x >> y;
		}
	}

	// ---------- comparaciones ----------

	/** a == b: las listas, los diccionarios y los vectores se comparan por lo que tienen. */
	public static function equal(a:Dynamic, b:Dynamic):Bool
	{
		if (a == null || b == null)
			return a == b;
		if (isNumber(a))
			return isNumber(b) && (a : Float) == (b : Float);
		if (isString(a))
			return isString(b) && (a : String) == (b : String);
		if (Std.isOfType(a, Bool))
			return Std.isOfType(b, Bool) && (a : Bool) == (b : Bool);
		if (isArray(a))
			return isArray(b) && equalLists(a, b);
		if (Std.isOfType(a, GdValue))
			return (cast a : GdValue).equals(b);
		if (Std.isOfType(b, GdValue))
			return (cast b : GdValue).equals(a);
		if (Reflect.isFunction(a) && Reflect.isFunction(b))
			return Reflect.compareMethods(a, b);
		if (Reflect.isEnumValue(a) && Reflect.isEnumValue(b))
			return Type.enumEq(a, b);
		return a == b;
	}

	static function equalLists(x:Array<Dynamic>, y:Array<Dynamic>):Bool
	{
		if (x == y)
			return true;
		if (x.length != y.length)
			return false;
		if (!dive(x)) // ya se están comparando más afuera
			return true;
		var same:Bool = true;
		try
		{
			for (i in 0...x.length)
				if (!equal(x[i], y[i]))
				{
					same = false;
					break;
				}
		}
		catch (e:Dynamic)
		{
			rise();
			throw e;
		}
		rise();
		return same;
	}

	/** Menor que cero si a va antes que b. */
	public static function compare(a:Dynamic, b:Dynamic, op:String = '<'):Int
	{
		if (isNumber(a) && isNumber(b))
		{
			var x:Float = a;
			var y:Float = b;
			return x < y ? -1 : x > y ? 1 : 0;
		}
		if (isString(a) && isString(b))
			return (a : String) < (b : String) ? -1 : (a : String) > (b : String) ? 1 : 0;
		if (Std.isOfType(a, Bool) && Std.isOfType(b, Bool))
			return ((a : Bool) ? 1 : 0) - ((b : Bool) ? 1 : 0);
		if (Std.isOfType(a, GdStruct) && Std.isOfType(b, GdStruct))
			return compareLists((cast a : GdStruct).numbers(), (cast b : GdStruct).numbers());
		if (isArray(a) && isArray(b))
			return compareLists(a, b);
		throw 'No se puede comparar ${typeName(a)} $op ${typeName(b)}';
	}

	static function compareLists(a:Array<Dynamic>, b:Array<Dynamic>):Int
	{
		if (!dive(a))
			return 0;
		var count:Int = a.length < b.length ? a.length : b.length;
		var order:Int = 0;
		try
		{
			for (i in 0...count)
			{
				order = compare(a[i], b[i]);
				if (order != 0)
					break;
			}
		}
		catch (e:Dynamic)
		{
			rise();
			throw e;
		}
		rise();
		return order != 0 ? order : a.length - b.length;
	}

	public static function less(a:Dynamic, b:Dynamic):Bool
		return isNumber(a) && isNumber(b) ? (a : Float) < (b : Float) : compare(a, b, '<') < 0;

	public static function lessEqual(a:Dynamic, b:Dynamic):Bool
		return isNumber(a) && isNumber(b) ? (a : Float) <= (b : Float) : compare(a, b, '<=') <= 0;

	/** a in b */
	public static function contains(b:Dynamic, a:Dynamic):Bool
	{
		if (isArray(b))
		{
			for (item in (b : Array<Dynamic>))
				if (equal(item, a))
					return true;
			return false;
		}
		if (isString(b))
			return (b : String).indexOf(str(a)) >= 0;
		if (Std.isOfType(b, GdDict))
			return (cast b : GdDict).has(a);
		if (isMap(b))
			return (cast b : haxe.Constraints.IMap<Dynamic, Dynamic>).exists(a);
		if (Std.isOfType(b, GdInstance))
			return isString(a) && (cast b : GdInstance).hasField(a);
		if (b == null)
			throw 'No se puede usar "in" con null';
		if (isString(a)) // una propiedad de un objeto
			return Reflect.hasField(b, a) || GdHost.getField(b, a) != null;
		throw 'No se puede usar "in" con ${typeName(b)}';
	}

	// ---------- texto ----------

	/** Un número como lo escribe Godot (hasta 14 decimales, sin ceros de más). */
	public static function num(v:Float):String
	{
		if (Math.isNaN(v))
			return 'nan';
		if (!Math.isFinite(v))
			return v > 0 ? 'inf' : '-inf';
		if (v == 0)
			return '0';
		var text:String = Std.string(v);
		if (text.length > 15 && text.indexOf('e') < 0 && text.indexOf('.') >= 0)
		{
			var size:Float = Math.abs(v);
			var decimals:Int = size > 10 ? 14 - Math.floor(Math.log(size) / Math.log(10)) : 14;
			if (decimals > 0)
				text = fixed(v, decimals, true);
		}
		return StringTools.endsWith(text, '.0') ? text.substr(0, text.length - 2) : text;
	}

	/** Con esa cantidad de decimales. `trim`: sin los ceros del final. */
	public static function fixed(v:Float, decimals:Int, trim:Bool = false):String
	{
		if (Math.isNaN(v) || !Math.isFinite(v))
			return num(v);
		var negative:Bool = v < 0;
		var size:Float = Math.abs(v);
		var base:Float = Math.ffloor(size);
		var scale:Float = Math.pow(10, decimals);
		var rest:Float = Math.fround((size - base) * scale);
		if (rest >= scale)
		{
			base += 1;
			rest -= scale;
		}
		var text:String = big(base);
		if (decimals > 0)
		{
			var tail:String = StringTools.lpad(big(rest), '0', decimals);
			if (trim)
			{
				var end:Int = tail.length;
				while (end > 0 && tail.charAt(end - 1) == '0')
					end--;
				tail = tail.substr(0, end);
			}
			if (tail.length > 0)
				text += '.$tail';
		}
		return negative && (base != 0 || rest != 0) ? '-$text' : text;
	}

	/** Un Float entero sin notación científica. */
	static function big(v:Float):String
	{
		if (v < 1e9)
			return Std.string(Std.int(v));
		if (v >= 1e18)
			return Std.string(v);
		var high:Float = Math.ffloor(v / 1e9);
		return big(high) + StringTools.lpad(Std.string(Std.int(v - high * 1e9)), '0', 9);
	}

	/** str(v) */
	public static function str(v:Dynamic):String
	{
		if (v == null)
			return '<null>';
		if (isString(v))
			return v;
		if (isInt(v))
			return Std.string(v);
		if (isFloat(v))
			return num(v);
		if (Std.isOfType(v, Bool))
			return v ? 'true' : 'false';
		if (isArray(v))
			return inside(v, function() return '[' + [for (item in (v : Array<Dynamic>)) repr(item)].join(', ') + ']', '[...]');
		if (Reflect.isFunction(v))
			return 'Callable';
		return Std.string(v);
	}

	/** El texto de una lista o un diccionario, o `again` si está adentro de sí mismo. */
	public static function inside(v:Dynamic, make:Void->String, again:String):String
	{
		if (!dive(v))
			return again;
		var text:String;
		try
			text = make()
		catch (e:Dynamic)
		{
			rise();
			throw e;
		}
		rise();
		return text;
	}

	/** Adentro de una lista o de un diccionario los textos van entre comillas. */
	public static function repr(v:Dynamic):String
		return isString(v) ? '"$v"' : str(v);

	/** "texto %s" % valor */
	public static function format(text:String, values:Dynamic):String
	{
		var list:Array<Dynamic> = isArray(values) ? values : [values];
		var out:StringBuf = new StringBuf();
		var at:Int = 0;
		var i:Int = 0;
		function next():Dynamic
		{
			if (at >= list.length)
				throw 'Al texto "$text" le faltan valores después del %';
			return list[at++];
		}
		while (i < text.length)
		{
			var c:String = text.charAt(i++);
			if (c != '%')
			{
				out.add(c);
				continue;
			}
			var left:Bool = false;
			var plus:Bool = false;
			var zeros:Bool = false;
			var width:Int = 0;
			var decimals:Int = -1;
			var dot:Bool = false;
			while (true)
			{
				if (i >= text.length)
					throw 'Al texto "$text" le falta algo después del %';
				c = text.charAt(i++);
				if (c == '-')
					left = true;
				else if (c == '+')
					plus = true;
				else if (c == '*')
				{
					var size:Int = toInt(next());
					if (dot)
						decimals = size;
					else
						width = size;
				}
				else if (c == '.')
				{
					dot = true;
					decimals = 0;
				}
				else if (c >= '0' && c <= '9')
				{
					if (dot)
						decimals = decimals * 10 + Std.parseInt(c);
					else if (c == '0' && width == 0)
						zeros = true;
					else
						width = width * 10 + Std.parseInt(c);
				}
				else
					break;
			}
			if (c == '%')
			{
				out.add('%');
				continue;
			}
			var piece:String;
			switch (c)
			{
				case 's':
					piece = str(next());
					zeros = false;
				case 'c':
					var v:Dynamic = next();
					piece = isNumber(v) ? String.fromCharCode(toInt(v)) : str(v);
					zeros = false;
				case 'd':
					piece = str(whole(toFloat(next())));
				case 'f':
					piece = fixed(toFloat(next()), decimals >= 0 ? decimals : 6);
				case 'x':
					piece = StringTools.hex(toInt(next())).toLowerCase();
				case 'X':
					piece = StringTools.hex(toInt(next()));
				case 'o':
					piece = octal(toInt(next()));
				case 'v':
					var v:Dynamic = next();
					piece = Std.isOfType(v,
						GdStruct) ? '(' + [for (n in (cast v : GdStruct).numbers()) fixed(n, decimals >= 0 ? decimals : 6)].join(', ') + ')' : str(v);
				default:
					throw 'En el texto "$text", "%$c" no existe (son %s, %d, %f, %x, %c...)';
			}
			if (plus && c != 's' && c != 'c' && piece.charAt(0) != '-')
				piece = '+$piece';
			if (left)
				piece = StringTools.rpad(piece, ' ', width);
			else if (zeros && (piece.charAt(0) == '-' || piece.charAt(0) == '+'))
				piece = piece.charAt(0) + StringTools.lpad(piece.substr(1), '0', width - 1);
			else
				piece = StringTools.lpad(piece, zeros ? '0' : ' ', width);
			out.add(piece);
		}
		if (at < list.length && isArray(values))
			throw 'Al texto "$text" le sobran valores después del %';
		return out.toString();
	}

	static function octal(v:Int):String
	{
		if (v == 0)
			return '0';
		var negative:Bool = v < 0;
		var out:String = '';
		var n:Int = negative ? -v : v;
		while (n > 0)
		{
			out = (n & 7) + out;
			n >>= 3;
		}
		return negative ? '-$out' : out;
	}

	// ---------- listas ----------

	public static function duplicate(v:Dynamic, deep:Bool = false):Dynamic
	{
		var isDict:Bool = Std.isOfType(v, GdDict);
		if (!isDict && !isArray(v))
			return v;
		if (!deep)
			return isDict ? (cast v : GdDict).copy() : (v : Array<Dynamic>).copy();
		if (!dive(v))
			throw 'No se puede duplicar entero: tiene demasiadas cosas adentro, o se tiene a sí mismo';
		var copy:Dynamic;
		try
			copy = isDict ? (cast v : GdDict).copy(true) : [for (item in (v : Array<Dynamic>)) duplicate(item, true)]
		catch (e:Dynamic)
		{
			rise();
			throw e;
		}
		rise();
		return copy;
	}

	/** El lugar de verdad de `lista[i]`: los negativos cuentan desde el final. */
	public static function position(index:Dynamic, length:Int, what:String):Int
	{
		if (!isNumber(index))
			throw 'El índice de $what tiene que ser un entero (hay ${typeName(index)})';
		var i:Int = toInt(index);
		var at:Int = i < 0 ? i + length : i;
		if (at < 0 || at >= length)
			throw 'El índice $i no existe: $what tiene $length elementos';
		return at;
	}

	// ---------- funciones ----------

	public static function isCallable(v:Dynamic):Bool
		return Std.isOfType(v, GdCallable) || (v != null && Reflect.isFunction(v));

	public static function sameFunction(a:Dynamic, b:Dynamic):Bool
		return equal(a, b);

	/** Llama a una función de GDScript o de Haxe. */
	public static function call(fn:Dynamic, args:Array<Dynamic>):Dynamic
	{
		if (Std.isOfType(fn, GdCallable))
			return (cast fn : GdCallable).call(args);
		if (fn == null)
			throw 'No se puede llamar a null';
		if (Reflect.isFunction(fn) || Std.isOfType(fn, Class))
			return LangHost.call(fn, argsToHaxe(args));
		if (Std.isOfType(fn, GdClass))
			return (cast fn : GdClass).create(args);
		throw 'No es una función: ${typeName(fn)}';
	}

	/** Lo mismo, pero si falla avisa y sigue (para lo que llama el juego solo). */
	public static function callSafe(fn:Dynamic, args:Array<Dynamic>, what:String):Dynamic
	{
		try
		{
			return call(fn, args);
		}
		catch (e:Dynamic)
		{
			var interp:GdInterp = Std.isOfType(fn, GdCallable) ? (cast fn : GdCallable).interp : null;
			if (interp == null)
				interp = GdInterp.current;
			if (interp == null || interp.errorHandler == null)
				throw e;
			interp.errorHandler('Error en $what: ' + LangError.text(e));
		}
		return null;
	}

	// ---------- hacia el juego ----------

	/** Lo que se está pasando al juego y lo que ya se hizo de eso: así un diccionario que se tiene a sí mismo queda igual. */
	static var sources:Array<Dynamic> = [];

	static var results:Array<Dynamic> = [];

	/** Lo que recibe el juego: un Color es un FlxColor, un Dictionary un objeto, una función una de Haxe... */
	public static function toHaxe(v:Dynamic):Dynamic
	{
		if (v == null)
			return null;
		var isDict:Bool = Std.isOfType(v, GdDict);
		if (!isDict && Std.isOfType(v, GdValue))
			return (cast v : GdValue).toHaxe();
		if (!isDict && !(isArray(v) && hasGdValues(v))) // si no, es la misma lista: lo que el juego le cambie también se ve en el script
			return v;
		for (i in 0...sources.length)
			if (sources[i] == v)
				return results[i];
		if (sources.length >= 100)
			throw 'Hay demasiadas cosas una adentro de otra para pasarlas al juego';
		var made:Dynamic = isDict ? {} : [];
		sources.push(v);
		results.push(made);
		try
		{
			if (isDict)
			{
				var dict:GdDict = cast v;
				for (i in 0...dict.size)
					Reflect.setField(made, str(dict.keys[i]), toHaxe(dict.values[i]));
			}
			else
				for (item in (v : Array<Dynamic>))
					(made : Array<Dynamic>).push(toHaxe(item));
		}
		catch (e:Dynamic)
		{
			sources.pop();
			results.pop();
			throw e;
		}
		sources.pop();
		results.pop();
		return made;
	}

	static function hasGdValues(list:Array<Dynamic>, level:Int = 0):Bool
	{
		if (level >= 8 || !dive(list))
			return false;
		var found:Bool = false;
		for (item in list)
			if (item != null && (Std.isOfType(item, GdValue) || (isArray(item) && hasGdValues(item, level + 1))))
			{
				found = true;
				break;
			}
		rise();
		return found;
	}

	public static function argsToHaxe(args:Array<Dynamic>):Array<Dynamic>
		return [for (arg in args) toHaxe(arg)];
}
