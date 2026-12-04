package flux.langs.escript;

import flux.langs.escript.EsValues;

/** toJSON y parseJSON de EScript (E_Libs/ext/JSON.cpp). */
class EsJson
{
	static final ESCAPES:Array<{find:String, replace:String}> = [
		{find: '"', replace: '\\"'},
		{find: String.fromCharCode(8), replace: '\\b'},
		{find: String.fromCharCode(12), replace: '\\f'},
		{find: '\n', replace: '\\n'},
		{find: '\r', replace: '\\r'},
		{find: '\t', replace: '\\t'},
		{find: String.fromCharCode(0), replace: '\\0'},
		{find: '\\', replace: '\\\\'}
	];

	public static function escape(s:String):String
		return EsLib.replaceMultiple(s, ESCAPES, -1);

	public static function toJSON(vm:EsVM, v:Dynamic, formatted:Bool):String
	{
		var b:StringBuf = new StringBuf();
		write(vm, b, v, formatted, 0, 0);
		return b.toString();
	}

	static function indent(b:StringBuf, n:Int):Void
		for (_ in 0...n)
			b.add('\t');

	static function write(vm:EsVM, b:StringBuf, v:Dynamic, formatted:Bool, level:Int, depth:Int):Void
	{
		if (depth > 64)
		{
			b.add('null');
			return;
		}
		if (v == null)
			b.add('null');
		else if (Std.isOfType(v, Bool))
			b.add((v : Bool) ? 'true' : 'false');
		else if (Std.isOfType(v, Float))
			b.add(EsVM.numToStr(haxe.io.FPHelper.i32ToFloat(haxe.io.FPHelper.floatToI32(v))));
		else if (Std.isOfType(v, String))
			b.add('"' + escape(v) + '"');
		else if (Std.isOfType(v, Array) || Std.isOfType(v, EsMap))
		{
			var isArr:Bool = Std.isOfType(v, Array);
			b.add(isArr ? '[' : '{');
			if (formatted)
				b.add('\n');
			var first:Bool = true;
			inline function item(key:Dynamic, value:Dynamic):Void
			{
				if (first)
					first = false;
				else
				{
					b.add(',');
					if (formatted)
						b.add('\n');
				}
				if (formatted)
					indent(b, level + 1);
				if (!isArr)
					b.add('"' + vm.toStr(key) + '":');
				write(vm, b, value, formatted, level + 1, depth + 1);
			}
			if (isArr)
			{
				for (x in (v : Array<Dynamic>))
					item(null, x);
			}
			else
			{
				var m:EsMap = cast v;
				for (k in m.keys())
				{
					var e:EsMapEntry = m.getEntry(k);
					item(e.key, e.value);
				}
			}
			if (formatted)
			{
				b.add('\n');
				indent(b, level);
			}
			b.add(isArr ? ']' : '}');
		}
		else
			b.add('"' + escape(vm.toStr(v)) + '"');
	}

	public static function parse(vm:EsVM, s:String):Dynamic
	{
		var p:JsonReader = new JsonReader(vm, s);
		p.skip();
		if (p.pos >= s.length)
			return null;
		return p.value();
	}
}

private class JsonReader
{
	var vm:EsVM;
	var s:String;

	public var pos:Int = 0;

	public function new(vm:EsVM, s:String)
	{
		this.vm = vm;
		this.s = s;
	}

	inline function at(i:Int):Int
		return i < s.length ? StringTools.fastCodeAt(s, i) : -1;

	public function skip():Void
	{
		while (pos < s.length)
		{
			var c:Int = at(pos);
			if (c == ' '.code || c == '\t'.code || c == '\n'.code || c == '\r'.code)
				pos++;
			else
				break;
		}
	}

	function fail():Dynamic
	{
		vm.warn('parseJSON: syntax error near position ' + pos + '.');
		return null;
	}

	public function value():Dynamic
	{
		skip();
		var c:Int = at(pos);
		if (c == '{'.code)
		{
			pos++;
			var m:EsValues.EsMap = new EsValues.EsMap();
			skip();
			if (at(pos) == '}'.code)
			{
				pos++;
				return m;
			}
			while (true)
			{
				skip();
				var k:Int = at(pos);
				if (k != '"'.code && k != "'".code)
					return fail();
				var key:String = string();
				skip();
				if (at(pos) != ':'.code)
					return fail();
				pos++;
				var v:Dynamic = value();
				m.set(key, key, v);
				skip();
				var d:Int = at(pos);
				pos++;
				if (d == ','.code)
					continue;
				if (d == '}'.code)
					return m;
				return fail();
			}
		}
		if (c == '['.code)
		{
			pos++;
			var a:Array<Dynamic> = [];
			skip();
			if (at(pos) == ']'.code)
			{
				pos++;
				return a;
			}
			while (true)
			{
				a.push(value());
				skip();
				var d:Int = at(pos);
				pos++;
				if (d == ','.code)
					continue;
				if (d == ']'.code)
					return a;
				return fail();
			}
		}
		if (c == '"'.code || c == "'".code)
			return string();
		if (c == '-'.code || (c >= '0'.code && c <= '9'.code))
		{
			var start:Int = pos;
			pos++;
			while (pos < s.length)
			{
				var d:Int = at(pos);
				if ((d >= '0'.code && d <= '9'.code) || d == '.'.code || d == 'e'.code || d == 'E'.code || d == '+'.code || d == '-'.code)
					pos++;
				else
					break;
			}
			var f:Float = Std.parseFloat(s.substring(start, pos));
			return Math.isNaN(f) ? 0.0 : f;
		}
		if (StringTools.startsWith(s.substr(pos), 'true'))
		{
			pos += 4;
			return true;
		}
		if (StringTools.startsWith(s.substr(pos), 'false'))
		{
			pos += 5;
			return false;
		}
		if (StringTools.startsWith(s.substr(pos), 'null'))
		{
			pos += 4;
			return null;
		}
		if (StringTools.startsWith(s.substr(pos), 'void'))
		{
			pos += 4;
			return null;
		}
		return fail();
	}

	function string():String
	{
		var quote:Int = at(pos);
		pos++;
		var b:StringBuf = new StringBuf();
		while (pos < s.length)
		{
			var c:Int = at(pos);
			pos++;
			if (c == quote)
				return b.toString();
			if (c == '\\'.code)
			{
				var e:Int = at(pos);
				pos++;
				switch (e)
				{
					case '0'.code:
						b.addChar(0);
					case 'a'.code:
						b.addChar(7);
					case 'b'.code:
						b.addChar(8);
					case 'f'.code:
						b.addChar(12);
					case 'n'.code:
						b.addChar(10);
					case 'r'.code:
						b.addChar(13);
					case 't'.code:
						b.addChar(9);
					case 'u'.code:
						var hex:String = s.substr(pos, 4);
						var code:Null<Int> = Std.parseInt('0x' + hex);
						pos += 4;
						if (code != null)
							b.addChar(code);
					default:
						b.addChar(e);
				}
				continue;
			}
			b.addChar(c);
		}
		return b.toString();
	}
}
