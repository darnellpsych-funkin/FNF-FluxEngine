package flux.langs.mscript;

import flux.langs.mscript.MsValues;

/*
 * mscript (https://github.com/chrisrink10/mscript), de Chris Rink, licencia Apache 2.0:
 * ver LICENSE-mscript.txt en esta carpeta.
 *
 * Flux Engine: las $funciones. El original reservaba `$nombre` para las funciones de
 * mscript pero no trajo ninguna (OPC_CALL_BUILTIN era "not implemented"): estas son de
 * Flux. La lista con ejemplos está en el README.
 */
class MsLib
{
	public static function install(interp:MsInterp):Void
	{
		var b:Map<String, MsCell> = interp.builtins;
		function fn(name:String, f:Array<Dynamic>->Dynamic)
			b.set(name, new MsCell(new MsNative(name, f)));
		function const(name:String, value:Dynamic)
			b.set(name, new MsCell(value));

		// ---------- constantes ----------
		const('pi', MsValues.mkFloat(Math.PI));
		const('e', MsValues.mkFloat(Math.exp(1)));
		const('inf', MsValues.mkFloat(Math.POSITIVE_INFINITY));
		const('nan', MsValues.mkFloat(Math.NaN));
		const('maxInt', 2147483647);
		const('minInt', -2147483647 - 1);

		// ---------- básicas ----------
		fn('print', function(a):Dynamic {
			var text:String = [for (v in a) MsValues.show(v)].join(' ');
			if (interp.printHandler != null)
				interp.printHandler(text);
			else
				trace(text);
			return null;
		});
		fn('type', a -> MsValues.typeName(arg(a, 0)));
		fn('str', a -> MsValues.show(arg(a, 0)));
		fn('repr', a -> MsValues.repr(arg(a, 0), 0));
		fn('bool', a -> MsValues.truthy(arg(a, 0)));
		fn('int', function(a):Dynamic {
			var v:Dynamic = arg(a, 0);
			if (Std.isOfType(v, String))
			{
				var s:String = StringTools.trim(v);
				if (~/^[+-]?(0[xX][0-9a-fA-F]+|[0-9]+)$/.match(s) && s.length < 11)
				{
					var i:Null<Int> = Std.parseInt(s.charAt(0) == '+' ? s.substr(1) : s);
					if (i != null)
						return i;
				}
				var f:Float = Std.parseFloat(s);
				return Math.isNaN(f) ? null : MsValues.mkInt(f >= 0 ? Math.ffloor(f) : Math.fceil(f));
			}
			if (MsValues.isNum(v))
			{
				var f:Float = MsValues.toFloat(v);
				if (!Math.isFinite(f))
					throw '$$int no puede convertir ${MsValues.show(v)}';
				return MsValues.mkInt(f >= 0 ? Math.ffloor(f) : Math.fceil(f));
			}
			return null;
		});
		fn('float', function(a):Dynamic {
			var v:Dynamic = arg(a, 0);
			if (Std.isOfType(v, String))
			{
				var f:Float = Std.parseFloat(StringTools.trim(v));
				return Math.isNaN(f) ? null : MsValues.mkFloat(f);
			}
			return MsValues.isNum(v) ? MsValues.mkFloat(MsValues.toFloat(v)) : null;
		});
		fn('len', function(a):Dynamic {
			var v:Dynamic = arg(a, 0);
			if (Std.isOfType(v, String))
				return (v : String).length;
			if (Std.isOfType(v, Array))
				return (v : Array<Dynamic>).length;
			if (Std.isOfType(v, MsObject))
				return (v : MsObject).count();
			if (Std.isOfType(v, haxe.Constraints.IMap))
			{
				var n:Int = 0;
				for (_ in (v : haxe.Constraints.IMap<Dynamic, Dynamic>).keys())
					n++;
				return n;
			}
			if (v != null)
			{
				var n:Dynamic = flux.scripting.FluxFields.get(v, 'length');
				if (MsValues.isNum(n))
					return n;
			}
			throw '$$len no sabe el largo de ${MsValues.typeName(v)}';
		});
		fn('error', function(a):Dynamic {
			throw new LangError(MsValues.show(arg(a, 0)));
		});
		fn('call', function(a):Dynamic {
			var args:Dynamic = arg(a, 1);
			return interp.callValue(arg(a, 0), Std.isOfType(args, Array) ? args : [], 0);
		});
		fn('copy', function(a):Dynamic {
			var v:Dynamic = arg(a, 0);
			if (Std.isOfType(v, Array))
				return (v : Array<Dynamic>).copy();
			if (Std.isOfType(v, MsObject))
			{
				var o:MsObject = new MsObject();
				for (k in (v : MsObject).keys)
					o.set(k, (v : MsObject).get(k));
				return o;
			}
			return v;
		});

		// ---------- objetos ----------
		fn('keys', function(a):Dynamic {
			var v:Dynamic = arg(a, 0);
			if (Std.isOfType(v, MsObject))
				return (v : MsObject).keys.copy();
			if (Std.isOfType(v, haxe.Constraints.IMap))
				return [for (k in (v : haxe.Constraints.IMap<Dynamic, Dynamic>).keys()) k];
			if (v != null && Reflect.isObject(v) && !Std.isOfType(v, String))
				return Reflect.fields(v);
			throw '$$keys necesita un objeto';
		});
		fn('values', function(a):Dynamic {
			var v:Dynamic = arg(a, 0);
			if (Std.isOfType(v, MsObject))
				return [for (k in (v : MsObject).keys) (v : MsObject).get(k)];
			if (Std.isOfType(v, haxe.Constraints.IMap))
				return [for (x in (v : haxe.Constraints.IMap<Dynamic, Dynamic>).iterator()) MsValues.fromHost(x)];
			if (v != null && Reflect.isObject(v) && !Std.isOfType(v, String))
				return [for (f in Reflect.fields(v)) MsValues.fromHost(Reflect.field(v, f))];
			throw '$$values necesita un objeto';
		});
		fn('has', function(a):Dynamic {
			var v:Dynamic = arg(a, 0);
			var k:Dynamic = arg(a, 1);
			if (Std.isOfType(v, MsObject))
				return (v : MsObject).exists(MsValues.show(k));
			if (Std.isOfType(v, Array))
				return indexOf(v, k) >= 0;
			if (Std.isOfType(v, String))
				return (v : String).indexOf(MsValues.show(k)) >= 0;
			if (Std.isOfType(v, haxe.Constraints.IMap))
				return (v : haxe.Constraints.IMap<Dynamic, Dynamic>).exists(k);
			return v != null && Std.isOfType(k, String) && Reflect.hasField(v, k);
		});

		// ---------- listas ----------
		fn('push', function(a):Dynamic {
			var arr:Array<Dynamic> = list(a, 'push');
			for (i in 1...a.length)
				arr.push(a[i]);
			return arr.length;
		});
		fn('pop', a -> list(a, 'pop').pop());
		fn('insert', function(a):Dynamic {
			var arr:Array<Dynamic> = list(a, 'insert');
			arr.insert(position(arg(a, 1), arr.length + 1), arg(a, 2));
			return arr.length;
		});
		fn('remove', function(a):Dynamic {
			var arr:Array<Dynamic> = list(a, 'remove');
			var i:Int = position(arg(a, 1), arr.length);
			if (i < 0 || i >= arr.length)
				throw '$$remove: índice fuera de la lista';
			return arr.splice(i, 1)[0];
		});
		fn('indexOf', function(a):Dynamic {
			var v:Dynamic = arg(a, 0);
			if (Std.isOfType(v, String))
				return (v : String).indexOf(MsValues.show(arg(a, 1)));
			return indexOf(list(a, 'indexOf'), arg(a, 1));
		});
		fn('slice', function(a):Dynamic {
			var v:Dynamic = arg(a, 0);
			var len:Int = Std.isOfType(v, String) ? (v : String).length : list(a, 'slice').length;
			var start:Int = clampIndex(arg(a, 1), len, 0);
			var end:Int = clampIndex(arg(a, 2), len, len);
			if (end < start)
				end = start;
			if (Std.isOfType(v, String))
				return (v : String).substring(start, end);
			return (v : Array<Dynamic>).slice(start, end);
		});
		fn('reverse', function(a):Dynamic {
			var v:Dynamic = arg(a, 0);
			if (Std.isOfType(v, String))
			{
				var chars:Array<String> = (v : String).split('');
				chars.reverse();
				return chars.join('');
			}
			var copy:Array<Dynamic> = list(a, 'reverse').copy();
			copy.reverse();
			return copy;
		});
		fn('sort', function(a):Dynamic {
			var arr:Array<Dynamic> = list(a, 'sort');
			var cmp:Dynamic = arg(a, 1);
			if (cmp != null)
				arr.sort((x, y) -> Std.int(sign(interp.callValue(cmp, [x, y], 0))));
			else
				arr.sort(compare);
			return arr;
		});
		fn('join', function(a):Dynamic {
			var sep:Dynamic = arg(a, 1);
			return [for (v in list(a, 'join')) MsValues.show(v)].join(sep != null ? MsValues.show(sep) : '');
		});
		fn('map', function(a):Dynamic {
			var f:Dynamic = arg(a, 1);
			return [for (v in list(a, 'map')) interp.callValue(f, [v], 0)];
		});
		fn('filter', function(a):Dynamic {
			var f:Dynamic = arg(a, 1);
			return [for (v in list(a, 'filter')) if (MsValues.truthy(interp.callValue(f, [v], 0))) v];
		});
		fn('reduce', function(a):Dynamic {
			var f:Dynamic = arg(a, 1);
			var acc:Dynamic = arg(a, 2);
			for (v in list(a, 'reduce'))
				acc = interp.callValue(f, [acc, v], 0);
			return acc;
		});
		fn('range', function(a):Dynamic {
			// $range(n) es 0..n-1; $range(a, b) y $range(a, b, paso) incluyen b, como el for
			if (a.length == 1)
				return [for (i in 0...MsValues.toInt(arg(a, 0))) i];
			var start:Float = MsValues.toFloat(arg(a, 0));
			var end:Float = MsValues.toFloat(arg(a, 1));
			var step:Float = a.length > 2 ? MsValues.toFloat(arg(a, 2)) : 1;
			if (step == 0)
				throw '$$range: el paso no puede ser 0';
			var isFloat:Bool = MsValues.isFloat(arg(a, 0)) || MsValues.isFloat(arg(a, 1)) || (a.length > 2 && MsValues.isFloat(arg(a, 2)));
			var out:Array<Dynamic> = [];
			var x:Float = start;
			while (step > 0 ? x <= end : x >= end)
			{
				if (out.length > 1000000)
					throw '$$range: demasiados números';
				out.push(isFloat ? MsValues.mkFloat(x) : MsValues.mkInt(x));
				x += step;
			}
			return out;
		});

		// ---------- textos ----------
		fn('upper', a -> text(a, 'upper').toUpperCase());
		fn('lower', a -> text(a, 'lower').toLowerCase());
		fn('trim', a -> StringTools.trim(text(a, 'trim')));
		fn('split', a -> text(a, 'split').split(a.length > 1 ? MsValues.show(arg(a, 1)) : ''));
		fn('replace', a -> StringTools.replace(text(a, 'replace'), MsValues.show(arg(a, 1)), MsValues.show(arg(a, 2))));
		fn('startsWith', a -> StringTools.startsWith(text(a, 'startsWith'), MsValues.show(arg(a, 1))));
		fn('endsWith', a -> StringTools.endsWith(text(a, 'endsWith'), MsValues.show(arg(a, 1))));
		fn('repeat', function(a):Dynamic {
			var s:String = text(a, 'repeat');
			var n:Int = MsValues.toInt(arg(a, 1));
			var buf:StringBuf = new StringBuf();
			for (_ in 0...n)
				buf.add(s);
			return buf.toString();
		});
		fn('chr', function(a):Dynamic {
			var buf:StringBuf = new StringBuf();
			buf.addChar(MsValues.toInt(arg(a, 0)));
			return buf.toString();
		});
		fn('ord', function(a):Dynamic {
			var s:String = text(a, 'ord');
			return s.length > 0 ? StringTools.fastCodeAt(s, 0) : null;
		});

		// ---------- matemática ----------
		fn('abs', a -> num1(a, 'abs', Math.abs, true));
		fn('floor', a -> MsValues.mkInt(Math.ffloor(number(a, 0, 'floor'))));
		fn('ceil', a -> MsValues.mkInt(Math.fceil(number(a, 0, 'ceil'))));
		fn('round', a -> MsValues.mkInt(Math.fround(number(a, 0, 'round'))));
		fn('sqrt', a -> MsValues.mkFloat(Math.sqrt(number(a, 0, 'sqrt'))));
		fn('sin', a -> MsValues.mkFloat(Math.sin(number(a, 0, 'sin'))));
		fn('cos', a -> MsValues.mkFloat(Math.cos(number(a, 0, 'cos'))));
		fn('tan', a -> MsValues.mkFloat(Math.tan(number(a, 0, 'tan'))));
		fn('asin', a -> MsValues.mkFloat(Math.asin(number(a, 0, 'asin'))));
		fn('acos', a -> MsValues.mkFloat(Math.acos(number(a, 0, 'acos'))));
		fn('atan', a -> MsValues.mkFloat(Math.atan(number(a, 0, 'atan'))));
		fn('atan2', a -> MsValues.mkFloat(Math.atan2(number(a, 0, 'atan2'), number(a, 1, 'atan2'))));
		fn('exp', a -> MsValues.mkFloat(Math.exp(number(a, 0, 'exp'))));
		fn('log', a -> MsValues.mkFloat(Math.log(number(a, 0, 'log'))));
		fn('pow', a -> interp.binaryOp('**', arg(a, 0), arg(a, 1), 0));
		fn('sign', a -> MsValues.mkInt(sign(arg(a, 0))));
		fn('min', a -> pick(a, 'min', (x, y) -> y < x));
		fn('max', a -> pick(a, 'max', (x, y) -> y > x));
		fn('clamp', function(a):Dynamic {
			var v:Dynamic = arg(a, 0);
			var lo:Dynamic = arg(a, 1);
			var hi:Dynamic = arg(a, 2);
			var f:Float = number(a, 0, 'clamp');
			if (f < number(a, 1, 'clamp'))
				return lo;
			if (f > number(a, 2, 'clamp'))
				return hi;
			return v;
		});
		fn('lerp', function(a):Dynamic {
			var x:Float = number(a, 0, 'lerp');
			return MsValues.mkFloat(x + (number(a, 1, 'lerp') - x) * number(a, 2, 'lerp'));
		});
		fn('random', function(a):Dynamic {
			// $random() es un float de 0 a 1; $random(n) un int de 0 a n-1; $random(a, b) un int de a a b
			if (a.length == 0)
				return MsValues.mkFloat(Math.random());
			if (a.length == 1)
				return Std.random(MsValues.toInt(arg(a, 0)));
			var lo:Int = MsValues.toInt(arg(a, 0));
			var hi:Int = MsValues.toInt(arg(a, 1));
			return lo + Std.random(hi - lo + 1);
		});
		fn('time', a -> MsValues.mkFloat(haxe.Timer.stamp()));
		fn('date', a -> Date.now().toString());

		// ---------- JSON ----------
		fn('json', a -> MsJson.encode(arg(a, 0)));
		fn('parseJson', a -> MsJson.decode(text(a, 'parseJson')));

		// ---------- @globales ----------
		fn('globals', a -> interp.store.names());
		fn('save', function(a):Dynamic {
			interp.store.flush();
			return null;
		});

		// ---------- Haxe (el juego) ----------
		fn('class', function(a):Dynamic {
			var name:String = text(a, 'class');
			var cls:Dynamic = Type.resolveClass(name);
			return cls != null ? cls : Type.resolveEnum(name);
		});
		fn('new', function(a):Dynamic {
			var cls:Dynamic = arg(a, 0);
			if (Std.isOfType(cls, String))
				cls = Type.resolveClass(cls);
			if (cls == null || !Std.isOfType(cls, Class))
				throw '$$new necesita una clase';
			return MsValues.fromHost(flux.scripting.FluxFields.create(cls, [for (i in 1...a.length) interp.toHost(a[i])]));
		});
		fn('field', a -> MsValues.fromHost(LangHost.getField(arg(a, 0), text(a, 'field', 1))));
		fn('setField', function(a):Dynamic {
			LangHost.setField(arg(a, 0), text(a, 'setField', 1), interp.toHost(arg(a, 2)));
			return null;
		});
		fn('hasField', a -> arg(a, 0) != null && Reflect.hasField(arg(a, 0), text(a, 'hasField', 1)));
	}

	static inline function arg(a:Array<Dynamic>, i:Int):Dynamic
		return i < a.length ? a[i] : null;

	static function list(a:Array<Dynamic>, name:String):Array<Dynamic>
	{
		var v:Dynamic = arg(a, 0);
		if (!Std.isOfType(v, Array))
			throw '$$$name necesita una lista y recibió ${MsValues.typeName(v)}';
		return v;
	}

	static function text(a:Array<Dynamic>, name:String, i:Int = 0):String
	{
		var v:Dynamic = arg(a, i);
		if (!Std.isOfType(v, String))
			throw '$$$name necesita un texto y recibió ${MsValues.typeName(v)}';
		return v;
	}

	static function number(a:Array<Dynamic>, i:Int, name:String):Float
	{
		var v:Dynamic = arg(a, i);
		if (!MsValues.isNum(v))
			throw '$$$name necesita un número y recibió ${MsValues.typeName(v)}';
		return MsValues.toFloat(v);
	}

	static function num1(a:Array<Dynamic>, name:String, f:Float->Float, keepInt:Bool):Dynamic
	{
		var v:Dynamic = arg(a, 0);
		var r:Float = f(number(a, 0, name));
		return keepInt && !MsValues.isFloat(v) ? MsValues.mkInt(r) : MsValues.mkFloat(r);
	}

	static function pick(a:Array<Dynamic>, name:String, better:(Float, Float) -> Bool):Dynamic
	{
		var values:Array<Dynamic> = a.length == 1 && Std.isOfType(a[0], Array) ? a[0] : a;
		if (values.length == 0)
			throw '$$$name necesita al menos un número';
		var best:Dynamic = values[0];
		for (v in values)
		{
			if (!MsValues.isNum(v))
				throw '$$$name necesita números y recibió ${MsValues.typeName(v)}';
			if (better(MsValues.toFloat(best), MsValues.toFloat(v)))
				best = v;
		}
		return best;
	}

	static function sign(v:Dynamic):Float
	{
		if (!MsValues.isNum(v))
			throw 'se esperaba un número y es ${MsValues.typeName(v)}';
		var f:Float = MsValues.toFloat(v);
		return f > 0 ? 1 : (f < 0 ? -1 : 0);
	}

	static function position(v:Dynamic, length:Int):Int
	{
		if (!MsValues.isNum(v))
			throw 'el índice tiene que ser un número';
		var i:Int = MsValues.toInt(v);
		return i < 0 ? length + i : i;
	}

	static function clampIndex(v:Dynamic, length:Int, fallback:Int):Int
	{
		if (v == null)
			return fallback;
		var i:Int = position(v, length);
		return i < 0 ? 0 : (i > length ? length : i);
	}

	static function indexOf(arr:Array<Dynamic>, v:Dynamic):Int
	{
		for (i in 0...arr.length)
			if (MsValues.equals(arr[i], v))
				return i;
		return -1;
	}

	/** El orden de $sort sin función: números por valor, textos por texto, y si no por tipo. */
	public static function compare(x:Dynamic, y:Dynamic):Int
	{
		if (MsValues.isNum(x) && MsValues.isNum(y))
			return Reflect.compare(MsValues.toFloat(x), MsValues.toFloat(y));
		if (Std.isOfType(x, String) && Std.isOfType(y, String))
			return Reflect.compare((x : String), (y : String));
		return Reflect.compare(MsValues.typeName(x), MsValues.typeName(y));
	}
}

/** JSON que no pierde el orden de las claves ni si un número es float ($json, $parseJson y las @globales). */
class MsJson
{
	public static function encode(v:Dynamic):String
	{
		var buf:StringBuf = new StringBuf();
		write(buf, v, 0);
		return buf.toString();
	}

	static function write(buf:StringBuf, v:Dynamic, depth:Int):Void
	{
		if (depth > 64)
			throw 'JSON demasiado anidado';
		if (v == null || Std.isOfType(v, MsClosure) || Std.isOfType(v, MsNative) || Reflect.isFunction(v))
		{
			buf.add('null');
			return;
		}
		if (Std.isOfType(v, Bool))
		{
			buf.add((v : Bool) ? 'true' : 'false');
			return;
		}
		if (MsValues.isNum(v))
		{
			var f:Float = MsValues.toFloat(v);
			buf.add(Math.isFinite(f) ? MsValues.showNum(v) : 'null');
			return;
		}
		if (Std.isOfType(v, String))
		{
			buf.add(MsValues.quote(v));
			return;
		}
		if (Std.isOfType(v, Array))
		{
			buf.addChar('['.code);
			var first:Bool = true;
			for (x in (v : Array<Dynamic>))
			{
				if (!first)
					buf.addChar(','.code);
				first = false;
				write(buf, x, depth + 1);
			}
			buf.addChar(']'.code);
			return;
		}
		var keys:Array<String>;
		var get:String->Dynamic;
		if (Std.isOfType(v, MsObject))
		{
			var o:MsObject = v;
			keys = o.keys;
			get = o.get;
		}
		else if (Reflect.isObject(v) && Type.getClass(v) == null)
		{
			keys = Reflect.fields(v);
			get = k -> Reflect.field(v, k);
		}
		else
		{
			buf.add('null');
			return;
		}
		buf.addChar('{'.code);
		var first:Bool = true;
		for (k in keys)
		{
			if (!first)
				buf.addChar(','.code);
			first = false;
			buf.add(MsValues.quote(k));
			buf.addChar(':'.code);
			write(buf, get(k), depth + 1);
		}
		buf.addChar('}'.code);
	}

	public static function decode(s:String):Dynamic
	{
		var p:MsJsonParser = new MsJsonParser(s);
		var v:Dynamic = p.value();
		p.space();
		if (p.pos < s.length)
			throw 'JSON con algo de más en la posición ${p.pos}';
		return v;
	}
}

private class MsJsonParser
{
	public var pos:Int = 0;

	var s:String;

	public function new(s:String)
		this.s = s;

	public function space():Void
	{
		while (pos < s.length)
		{
			var c:Int = StringTools.fastCodeAt(s, pos);
			if (c != ' '.code && c != '\t'.code && c != '\n'.code && c != '\r'.code)
				break;
			pos++;
		}
	}

	function fail():Dynamic
		throw 'JSON mal escrito en la posición $pos';

	public function value():Dynamic
	{
		space();
		if (pos >= s.length)
			return fail();
		var c:Int = StringTools.fastCodeAt(s, pos);
		switch (c)
		{
			case '{'.code:
				pos++;
				var o:MsObject = new MsObject();
				space();
				if (peek() == '}'.code)
				{
					pos++;
					return o;
				}
				while (true)
				{
					space();
					if (peek() != '"'.code)
						return fail();
					var k:String = string();
					space();
					if (peek() != ':'.code)
						return fail();
					pos++;
					o.set(k, value());
					space();
					if (peek() == ','.code)
					{
						pos++;
						continue;
					}
					if (peek() == '}'.code)
					{
						pos++;
						return o;
					}
					return fail();
				}
			case '['.code:
				pos++;
				var arr:Array<Dynamic> = [];
				space();
				if (peek() == ']'.code)
				{
					pos++;
					return arr;
				}
				while (true)
				{
					arr.push(value());
					space();
					if (peek() == ','.code)
					{
						pos++;
						continue;
					}
					if (peek() == ']'.code)
					{
						pos++;
						return arr;
					}
					return fail();
				}
			case '"'.code:
				return string();
			default:
				if (s.substr(pos, 4) == 'true')
				{
					pos += 4;
					return true;
				}
				if (s.substr(pos, 5) == 'false')
				{
					pos += 5;
					return false;
				}
				if (s.substr(pos, 4) == 'null')
				{
					pos += 4;
					return null;
				}
				var start:Int = pos;
				var isFloat:Bool = false;
				while (pos < s.length)
				{
					var d:Int = StringTools.fastCodeAt(s, pos);
					if (d == '.'.code || d == 'e'.code || d == 'E'.code)
						isFloat = true;
					else if (!(d >= '0'.code && d <= '9'.code) && d != '-'.code && d != '+'.code)
						break;
					pos++;
				}
				if (pos == start)
					return fail();
				var f:Float = Std.parseFloat(s.substring(start, pos));
				if (Math.isNaN(f))
					return fail();
				return isFloat ? MsValues.mkFloat(f) : MsValues.mkInt(f);
		}
	}

	inline function peek():Int
		return pos < s.length ? StringTools.fastCodeAt(s, pos) : -1;

	function string():String
	{
		pos++;
		var buf:StringBuf = new StringBuf();
		while (true)
		{
			if (pos >= s.length)
				return fail();
			var c:Int = StringTools.fastCodeAt(s, pos++);
			if (c == '"'.code)
				break;
			if (c != '\\'.code)
			{
				buf.addChar(c);
				continue;
			}
			var e:Int = StringTools.fastCodeAt(s, pos++);
			switch (e)
			{
				case 'n'.code:
					buf.addChar('\n'.code);
				case 't'.code:
					buf.addChar('\t'.code);
				case 'r'.code:
					buf.addChar('\r'.code);
				case 'b'.code:
					buf.addChar(8);
				case 'f'.code:
					buf.addChar(12);
				case 'u'.code:
					buf.addChar(Std.parseInt('0x' + s.substr(pos, 4)));
					pos += 4;
				default:
					buf.addChar(e);
			}
		}
		return buf.toString();
	}
}
