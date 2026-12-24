package flux.langs.gdscript;

import flux.langs.gdscript.GdValues;

/** Las funciones de los textos. */
class GdText
{
	public static final NAMES:Array<String> = [
		'length', 'is_empty', 'to_upper', 'to_lower', 'capitalize', 'to_camel_case', 'to_pascal_case', 'to_snake_case', 'to_kebab_case', 'begins_with',
		'ends_with', 'contains', 'containsn', 'find', 'findn', 'rfind', 'rfindn', 'count', 'countn', 'replace', 'replacen', 'split', 'rsplit', 'split_floats',
		'join', 'substr', 'left', 'right', 'strip_edges', 'lstrip', 'rstrip', 'trim_prefix', 'trim_suffix', 'to_int', 'to_float', 'is_valid_int',
		'is_valid_float', 'is_valid_identifier', 'is_valid_html_color', 'pad_zeros', 'pad_decimals', 'lpad', 'rpad', 'repeat', 'reverse', 'insert', 'erase',
		'hash', 'md5_text', 'sha1_text', 'sha256_text', 'get_file', 'get_base_dir', 'get_basename', 'get_extension', 'path_join', 'unicode_at', 'format',
		'match', 'matchn', 'casecmp_to', 'nocasecmp_to', 'naturalcasecmp_to', 'naturalnocasecmp_to', 'get_slice', 'get_slice_count', 'indent', 'dedent',
		'c_escape', 'c_unescape', 'uri_encode', 'uri_decode', 'xml_escape', 'json_escape', 'hex_to_int', 'bin_to_int', 'similarity', 'is_absolute_path',
		'is_relative_path'
	];

	/** Los que devuelven siempre un int, para dividirlos como en Godot. */
	public static final INTS:Array<String> = [
		'find', 'findn', 'rfind', 'rfindn', 'count', 'countn', 'to_int', 'hash', 'unicode_at', 'casecmp_to', 'nocasecmp_to', 'get_slice_count', 'hex_to_int',
		'bin_to_int', 'size', 'get_child_count', 'get_index', 'get_frame', 'randi', 'randi_range', 'get_ticks_msec'
	];

	static inline function str(v:Dynamic):String
		return GdOps.str(v);

	static inline function int(v:Dynamic):Int
		return GdOps.toInt(v);

	static function compareText(a:String, b:String):Int
		return a < b ? -1 : a > b ? 1 : 0;

	static function isDigit(c:String):Bool
		return c >= '0' && c <= '9' && c.length == 1;

	/** "nota10" va después de "nota9" */
	static function natural(a:String, b:String):Int
	{
		var i:Int = 0;
		var j:Int = 0;
		while (i < a.length && j < b.length)
		{
			if (isDigit(a.charAt(i)) && isDigit(b.charAt(j)))
			{
				var x:Float = 0;
				var y:Float = 0;
				while (isDigit(a.charAt(i)))
					x = x * 10 + Std.parseInt(a.charAt(i++));
				while (isDigit(b.charAt(j)))
					y = y * 10 + Std.parseInt(b.charAt(j++));
				if (x != y)
					return x < y ? -1 : 1;
				continue;
			}
			var order:Int = compareText(a.charAt(i++), b.charAt(j++));
			if (order != 0)
				return order;
		}
		return (a.length - i) < (b.length - j) ? -1 : (a.length - i) > (b.length - j) ? 1 : 0;
	}

	static function count(text:String, what:String):Int
		return what.length == 0 ? 0 : text.split(what).length - 1;

	static function words(text:String):Array<String>
	{
		var out:Array<String> = [];
		var word:String = '';
		for (i in 0...text.length)
		{
			var c:String = text.charAt(i);
			var prev:String = i > 0 ? text.charAt(i - 1) : '';
			if (c == '_' || c == ' ' || c == '-')
			{
				if (word != '')
					out.push(word);
				word = '';
				continue;
			}
			var isUpper:Bool = c != c.toLowerCase();
			var wasUpper:Bool = prev != prev.toLowerCase();
			if (word != '' && ((isUpper && !wasUpper) || (isDigit(c) != isDigit(prev) && !isUpper && isDigit(prev))))
			{
				out.push(word);
				word = '';
			}
			word += c;
		}
		if (word != '')
			out.push(word);
		return out;
	}

	static function title(word:String):String
		return word.charAt(0).toUpperCase() + word.substr(1).toLowerCase();

	static function split(text:String, by:String, empty:Bool, max:Int):Array<Dynamic>
	{
		var parts:Array<String> = text.split(by);
		if (max > 0 && by != '' && parts.length > max + 1)
			parts = parts.slice(0, max).concat([parts.slice(max).join(by)]);
		return [for (part in parts) if (empty || part.length > 0) part];
	}

	public static function strip(text:String, chars:String, left:Bool, right:Bool):String
	{
		var from:Int = 0;
		var to:Int = text.length;
		if (left)
			while (from < to && chars.indexOf(text.charAt(from)) >= 0)
				from++;
		if (right)
			while (to > from && chars.indexOf(text.charAt(to - 1)) >= 0)
				to--;
		return text.substring(from, to);
	}

	static function replaceIgnoreCase(text:String, what:String, by:String):String
	{
		if (what == '')
			return text;
		var low:String = text.toLowerCase();
		what = what.toLowerCase();
		var out:String = '';
		var at:Int = 0;
		while (true)
		{
			var next:Int = low.indexOf(what, at);
			if (next < 0)
				return out + text.substr(at);
			out += text.substring(at, next) + by;
			at = next + what.length;
		}
	}

	/** "Hola {nombre}".format({"nombre": "Pico"}) */
	static function format(text:String, values:Dynamic, placeholder:String):String
	{
		function put(key:String, value:Dynamic):Void
			text = StringTools.replace(text, StringTools.replace(placeholder, '_', key), str(value));
		if (GdOps.isArray(values))
		{
			var list:Array<Dynamic> = values;
			for (i in 0...list.length)
			{
				if (GdOps.isArray(list[i]) && (list[i] : Array<Dynamic>).length == 2)
					put(str(list[i][0]), list[i][1]);
				else
					put('$i', list[i]);
			}
		}
		else if (Std.isOfType(values, GdDict))
			for (i in 0...(cast values : GdDict).size)
				put(str((cast values : GdDict).keys[i]), (cast values : GdDict).values[i]);
		return text;
	}

	/** Cuántas letras de a dos comparten: de 0 a 1 */
	static function similarity(a:String, b:String):Float
	{
		if (a == b)
			return 1;
		if (a.length < 2 || b.length < 2)
			return 0;
		var hits:Int = 0;
		for (i in 0...a.length - 1)
			if (b.indexOf(a.substr(i, 2)) >= 0)
				hits++;
		return 2 * hits / (a.length - 1 + b.length - 1);
	}

	static function zeros(text:String, digits:Int):String
	{
		var negative:Bool = StringTools.startsWith(text, '-');
		if (negative)
			text = text.substr(1);
		var dot:Int = text.indexOf('.');
		var whole:String = dot >= 0 ? text.substr(0, dot) : text;
		return (negative ? '-' : '') + StringTools.lpad(whole, '0', digits) + (dot >= 0 ? text.substr(dot) : '');
	}

	static function decimals(text:String, digits:Int):String
	{
		var dot:Int = text.indexOf('.');
		var whole:String = dot >= 0 ? text.substr(0, dot) : text;
		if (digits <= 0)
			return whole;
		return whole + '.' + StringTools.rpad((dot >= 0 ? text.substr(dot + 1) : '').substr(0, digits), '0', digits);
	}

	static function parseBase(text:String, base:Int):Dynamic
	{
		text = text.toLowerCase();
		var negative:Bool = StringTools.startsWith(text, '-');
		if (negative)
			text = text.substr(1);
		if (StringTools.startsWith(text, base == 16 ? '0x' : '0b'))
			text = text.substr(2);
		var out:Float = 0;
		for (i in 0...text.length)
		{
			var digit:Int = '0123456789abcdef'.indexOf(text.charAt(i));
			if (digit < 0 || digit >= base)
				return 0;
			out = out * base + digit;
		}
		return GdOps.whole(negative ? -out : out);
	}

	public static function call(text:String, name:String, args:Array<Dynamic>):Dynamic
	{
		var a:String = args.length > 0 && GdOps.isString(args[0]) ? args[0] : null;
		function need():String
		{
			if (a == null)
				throw '$name() necesita un texto' + (args.length > 0 ? ' (hay ${GdOps.typeName(args[0])})' : '');
			return a;
		}
		switch (name)
		{
			case 'length':
				return text.length;
			case 'is_empty' | 'empty':
				return text.length == 0;
			case 'to_upper':
				return text.toUpperCase();
			case 'to_lower':
				return text.toLowerCase();
			case 'capitalize':
				return [for (word in words(text)) title(word)].join(' ');
			case 'to_pascal_case':
				return [for (word in words(text)) title(word)].join('');
			case 'to_camel_case':
				var pascal:String = [for (word in words(text)) title(word)].join('');
				return pascal.charAt(0).toLowerCase() + pascal.substr(1);
			case 'to_snake_case':
				return words(text).join('_').toLowerCase();
			case 'to_kebab_case':
				return words(text).join('-').toLowerCase();
			case 'begins_with':
				return StringTools.startsWith(text, need());
			case 'ends_with':
				return StringTools.endsWith(text, need());
			case 'contains':
				return text.indexOf(need()) >= 0;
			case 'containsn':
				return text.toLowerCase().indexOf(need().toLowerCase()) >= 0;
			case 'find':
				return text.indexOf(need(), args.length > 1 ? int(args[1]) : 0);
			case 'findn':
				return text.toLowerCase().indexOf(need().toLowerCase(), args.length > 1 ? int(args[1]) : 0);
			case 'rfind':
				return args.length > 1 && int(args[1]) >= 0 ? text.lastIndexOf(need(), int(args[1])) : text.lastIndexOf(need());
			case 'rfindn':
				return text.toLowerCase().lastIndexOf(need().toLowerCase());
			case 'count':
				return count(text, need());
			case 'countn':
				return count(text.toLowerCase(), need().toLowerCase());
			case 'replace':
				return StringTools.replace(text, need(), str(args[1]));
			case 'replacen':
				return replaceIgnoreCase(text, need(), str(args[1]));
			case 'split':
				return split(text, a != null ? a : '', args.length < 2 || GdOps.truthy(args[1]), args.length > 2 ? int(args[2]) : 0);
			case 'rsplit':
				var parts:Array<Dynamic> = split(text, need(), args.length < 2 || GdOps.truthy(args[1]), 0);
				var max:Int = args.length > 2 ? int(args[2]) : 0;
				if (max > 0 && parts.length > max + 1)
					parts = ([parts.slice(0, parts.length - max).join(a)] : Array<Dynamic>).concat(parts.slice(parts.length - max));
				return parts;
			case 'split_floats':
				var out:Array<Dynamic> = [for (part in text.split(need())) GdOps.toFloat(part)];
				return out;
			case 'join':
				if (!GdOps.isArray(args[0]))
					throw '", ".join(lista) necesita una lista (hay ${GdOps.typeName(args[0])})';
				return [for (item in (args[0] : Array<Dynamic>)) str(item)].join(text);
			case 'substr':
				var from:Int = int(args[0]);
				var size:Int = args.length > 1 ? int(args[1]) : -1;
				return from < 0 || from >= text.length ? '' : size < 0 ? text.substr(from) : text.substr(from, size);
			case 'left':
				var size:Int = int(args[0]);
				return text.substr(0, size < 0 ? (text.length + size > 0 ? text.length + size : 0) : size);
			case 'right':
				var size:Int = int(args[0]);
				size = size < 0 ? text.length + size : size;
				return size <= 0 ? '' : size >= text.length ? text : text.substr(text.length - size);
			case 'strip_edges':
				return strip(text, ' \t\r\n', args.length < 1 || GdOps.truthy(args[0]), args.length < 2 || GdOps.truthy(args[1]));
			case 'lstrip':
				return strip(text, need(), true, false);
			case 'rstrip':
				return strip(text, need(), false, true);
			case 'trim_prefix':
				return StringTools.startsWith(text, need()) ? text.substr(a.length) : text;
			case 'trim_suffix':
				return StringTools.endsWith(text, need()) ? text.substr(0, text.length - a.length) : text;
			case 'to_int':
				var digits:EReg = ~/[0-9]+/;
				return digits.match(text) ? GdOps.whole(Std.parseFloat((~/^\s*-/.match(text) ? '-' : '') + digits.matched(0))) : 0;
			case 'to_float':
				return GdOps.toFloat(text);
			case 'is_valid_int' | 'is_valid_integer':
				return ~/^[+-]?[0-9]+$/.match(text);
			case 'is_valid_float':
				return ~/^[+-]?([0-9]+\.?[0-9]*|\.[0-9]+)([eE][+-]?[0-9]+)?$/.match(text);
			case 'is_valid_identifier':
				return ~/^[A-Za-z_][A-Za-z0-9_]*$/.match(text);
			case 'is_valid_html_color':
				return ~/^#?([0-9a-fA-F]{3,4}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/.match(text);
			case 'pad_zeros':
				return zeros(text, int(args[0]));
			case 'pad_decimals':
				return decimals(text, int(args[0]));
			case 'lpad':
				return StringTools.lpad(text, args.length > 1 ? str(args[1]) : ' ', int(args[0]));
			case 'rpad':
				return StringTools.rpad(text, args.length > 1 ? str(args[1]) : ' ', int(args[0]));
			case 'repeat':
				GdOps.checkSize(1.0 * text.length * int(args[0]), 'El texto');
				return [for (_ in 0...int(args[0])) text].join('');
			case 'reverse':
				var letters:Array<String> = text.split('');
				letters.reverse();
				return letters.join('');
			case 'insert':
				return text.substr(0, int(args[0])) + str(args[1]) + text.substr(int(args[0]));
			case 'erase':
				return text.substr(0, int(args[0])) + text.substr(int(args[0]) + (args.length > 1 ? int(args[1]) : 1));
			case 'hash':
				return GdLib.hash(text);
			case 'md5_text':
				return haxe.crypto.Md5.encode(text);
			case 'sha1_text':
				return haxe.crypto.Sha1.encode(text);
			case 'sha256_text':
				return haxe.crypto.Sha256.encode(text);
			case 'get_file':
				return text.substr(lastSlash(text) + 1);
			case 'get_base_dir':
				return text.substr(0, lastSlash(text) < 0 ? 0 : lastSlash(text));
			case 'get_extension':
				var dot:Int = text.lastIndexOf('.');
				return dot > lastSlash(text) ? text.substr(dot + 1) : '';
			case 'get_basename':
				var dot:Int = text.lastIndexOf('.');
				return dot > lastSlash(text) ? text.substr(0, dot) : text;
			case 'path_join' | 'plus_file':
				return text == '' ? need() : strip(text, '/', false, true) + '/' + strip(need(), '/', true, false);
			case 'unicode_at' | 'ord_at':
				var code:Null<Int> = text.charCodeAt(int(args[0]));
				return code != null ? code : 0;
			case 'format':
				return format(text, args[0], args.length > 1 ? str(args[1]) : '{_}');
			case 'match':
				return GdLib.globMatch(text, need());
			case 'matchn':
				return GdLib.globMatch(text, need(), true);
			case 'casecmp_to':
				return compareText(text, need());
			case 'nocasecmp_to':
				return compareText(text.toLowerCase(), need().toLowerCase());
			case 'naturalcasecmp_to':
				return natural(text, need());
			case 'naturalnocasecmp_to':
				return natural(text.toLowerCase(), need().toLowerCase());
			case 'get_slice':
				var part:String = text.split(need())[int(args[1])];
				return part != null ? part : '';
			case 'get_slice_count':
				return text.split(need()).length;
			case 'indent':
				return [for (line in text.split('\n')) line == '' ? line : need() + line].join('\n');
			case 'dedent':
				var lines:Array<String> = text.split('\n');
				var min:Int = -1;
				for (line in lines)
					if (StringTools.trim(line) != '')
					{
						var size:Int = line.length - StringTools.ltrim(line).length;
						min = min < 0 || size < min ? size : min;
					}
				return min <= 0 ? text : [for (line in lines) StringTools.trim(line) == '' ? '' : line.substr(min)].join('\n');
			case 'c_escape':
				return StringTools.replace(StringTools.replace(StringTools.replace(StringTools.replace(text, '\\', '\\\\'), '\n', '\\n'), '\t', '\\t'), '"',
					'\\"');
			case 'c_unescape':
				return StringTools.replace(StringTools.replace(StringTools.replace(StringTools.replace(text, '\\n', '\n'), '\\t', '\t'), '\\"', '"'), '\\\\',
					'\\');
			case 'json_escape':
				var out:String = haxe.Json.stringify(text);
				return out.substr(1, out.length - 2);
			case 'uri_encode':
				return StringTools.urlEncode(text);
			case 'uri_decode':
				return StringTools.urlDecode(text);
			case 'xml_escape':
				return StringTools.htmlEscape(text, args.length > 0 && GdOps.truthy(args[0]));
			case 'hex_to_int':
				return parseBase(text, 16);
			case 'bin_to_int':
				return parseBase(text, 2);
			case 'similarity':
				return similarity(text, need());
			case 'is_absolute_path':
				return StringTools.startsWith(text, '/') || text.indexOf('://') > 0 || text.charAt(1) == ':';
			case 'is_relative_path':
				return !call(text, 'is_absolute_path', []);
			case 'to_string':
				return text;
			default:
				return GdValue.NONE;
		}
	}

	static function lastSlash(path:String):Int
	{
		var a:Int = path.lastIndexOf('/');
		var b:Int = path.lastIndexOf('\\');
		return a > b ? a : b;
	}
}

/** Las funciones de las listas. */
class GdList
{
	public static final NAMES:Array<String> = [
		'append', 'push_back', 'append_array', 'push_front', 'pop_back', 'pop_front', 'pop_at', 'insert', 'remove_at', 'erase', 'clear', 'size', 'is_empty',
		'has', 'find', 'rfind', 'find_custom', 'count', 'front', 'back', 'slice', 'duplicate', 'reverse', 'sort', 'sort_custom', 'shuffle', 'pick_random',
		'map', 'filter', 'reduce', 'any', 'all', 'min', 'max', 'resize', 'fill', 'hash', 'bsearch', 'get', 'set', 'assign'
	];

	static function index(list:Array<Dynamic>, v:Dynamic, from:Int = 0):Int
	{
		for (i in from...list.length)
			if (GdOps.equal(list[i], v))
				return i;
		return -1;
	}

	public static function sort(list:Array<Dynamic>, order:(a:Dynamic, b:Dynamic) -> Int):Void
	{
		// se ordena una copia: si la función falla, la lista queda como estaba
		var copy:Array<Dynamic> = list.copy();
		haxe.ds.ArraySort.sort(copy, order);
		for (i in 0...copy.length)
			list[i] = copy[i];
	}

	static function custom(fn:Dynamic):(a:Dynamic, b:Dynamic) -> Int
		return function(a, b) return GdOps.truthy(GdOps.call(fn, [a, b])) ? -1 : GdOps.truthy(GdOps.call(fn, [b, a])) ? 1 : 0;

	static function callable(name:String, v:Dynamic):Dynamic
	{
		if (!GdOps.isCallable(v))
			throw '$name() necesita una función (hay ${GdOps.typeName(v)})';
		return v;
	}

	static function notEmpty(list:Array<Dynamic>, name:String):Void
		if (list.length == 0)
			throw '$name(): la lista está vacía';

	public static function call(list:Array<Dynamic>, name:String, args:Array<Dynamic>):Dynamic
	{
		switch (name)
		{
			case 'append' | 'push_back':
				list.push(args[0]);
				return null;
			case 'append_array':
				GdOps.checkSize(0.0 + list.length + (args[0] : Array<Dynamic>).length, 'La lista');
				for (item in (args[0] : Array<Dynamic>).copy())
					list.push(item);
				return null;
			case 'push_front':
				list.unshift(args[0]);
				return null;
			case 'pop_back':
				return list.pop();
			case 'pop_front':
				return list.shift();
			case 'pop_at':
				if (list.length == 0)
					return null;
				var at:Int = GdOps.position(args.length > 0 ? args[0] : -1, list.length, 'la lista');
				return list.splice(at, 1)[0];
			case 'insert':
				var at:Int = GdOps.toInt(args[0]);
				if (at < 0)
					at += list.length;
				if (at < 0 || at > list.length)
					throw 'insert(): el lugar ${args[0]} no existe (la lista tiene ${list.length} elementos)';
				list.insert(at, args[1]);
				return 0;
			case 'remove_at' | 'remove':
				list.splice(GdOps.position(args[0], list.length, 'la lista'), 1);
				return null;
			case 'erase':
				var at:Int = index(list, args[0]);
				if (at >= 0)
					list.splice(at, 1);
				return null;
			case 'clear':
				list.splice(0, list.length);
				return null;
			case 'size':
				return list.length;
			case 'is_empty' | 'empty':
				return list.length == 0;
			case 'has':
				return index(list, args[0]) >= 0;
			case 'find':
				return index(list, args[0], args.length > 1 ? GdOps.toInt(args[1]) : 0);
			case 'rfind':
				var i:Int = list.length;
				while (--i >= 0)
					if (GdOps.equal(list[i], args[0]))
						return i;
				return -1;
			case 'find_custom':
				for (i in 0...list.length)
					if (GdOps.truthy(GdOps.call(callable(name, args[0]), [list[i]])))
						return i;
				return -1;
			case 'count':
				var total:Int = 0;
				for (item in list)
					if (GdOps.equal(item, args[0]))
						total++;
				return total;
			case 'front':
				notEmpty(list, name);
				return list[0];
			case 'back':
				notEmpty(list, name);
				return list[list.length - 1];
			case 'get':
				return list[GdOps.position(args[0], list.length, 'la lista')];
			case 'set':
				list[GdOps.position(args[0], list.length, 'la lista')] = args[1];
				return null;
			case 'slice':
				var out:Array<Dynamic> = [];
				var size:Int = list.length;
				var step:Int = args.length > 2 ? GdOps.toInt(args[2]) : 1;
				if (step == 0)
					throw 'slice(): el paso no puede ser 0';
				var from:Int = GdOps.toInt(args[0]);
				from = from < 0 ? from + size : from;
				from = from < 0 ? 0 : from > size ? size : from;
				if (step < 0 && from == size)
					from--;
				var to:Int = args.length > 1 ? GdOps.toInt(args[1]) : size;
				to = to < 0 ? to + size : to;
				to = to < -1 ? -1 : to > size ? size : to;
				while (step > 0 ? from < to : from > to)
				{
					out.push(list[from]);
					from += step;
				}
				return args.length > 3 && GdOps.truthy(args[3]) ? GdOps.duplicate(out, true) : out;
			case 'duplicate':
				return GdOps.duplicate(list, args.length > 0 && GdOps.truthy(args[0]));
			case 'reverse' | 'invert':
				list.reverse();
				return null;
			case 'sort':
				sort(list, function(a, b) return GdOps.compare(a, b));
				return null;
			case 'sort_custom':
				if (args.length > 1 && !GdOps.isCallable(args[0])) // Godot 3: sort_custom(objeto, "función")
					sort(list, custom(GdInterp.current.methodCallable(args[0], GdOps.str(args[1]))));
				else
					sort(list, custom(callable(name, args[0])));
				return null;
			case 'shuffle':
				var i:Int = list.length;
				while (--i > 0)
				{
					var j:Int = GdRandomPick.below(i + 1);
					var other:Dynamic = list[i];
					list[i] = list[j];
					list[j] = other;
				}
				return null;
			case 'pick_random':
				return list.length > 0 ? list[GdRandomPick.below(list.length)] : null;
			case 'map':
				var fn:Dynamic = callable(name, args[0]);
				var out:Array<Dynamic> = [for (item in list) GdOps.call(fn, [item])];
				return out;
			case 'filter':
				var fn:Dynamic = callable(name, args[0]);
				var out:Array<Dynamic> = [for (item in list) if (GdOps.truthy(GdOps.call(fn, [item]))) item];
				return out;
			case 'reduce':
				var fn:Dynamic = callable(name, args[0]);
				var from:Int = 0;
				var value:Dynamic = args[1];
				if (value == null && list.length > 0)
					value = list[from++];
				for (i in from...list.length)
					value = GdOps.call(fn, [value, list[i]]);
				return value;
			case 'any':
				for (item in list)
					if (GdOps.truthy(GdOps.call(callable(name, args[0]), [item])))
						return true;
				return false;
			case 'all':
				for (item in list)
					if (!GdOps.truthy(GdOps.call(callable(name, args[0]), [item])))
						return false;
				return true;
			case 'min' | 'max':
				if (list.length == 0)
					return null;
				var best:Dynamic = list[0];
				for (item in list)
					if (GdOps.compare(item, best) * (name == 'min' ? -1 : 1) > 0)
						best = item;
				return best;
			case 'resize':
				var size:Int = GdOps.toInt(args[0]);
				if (size < 0)
					throw 'resize(): el tamaño no puede ser menor que 0';
				GdOps.checkSize(size, 'La lista');
				if (size < list.length)
					list.splice(size, list.length - size);
				while (list.length < size)
					list.push(null);
				return 0;
			case 'fill':
				for (i in 0...list.length)
					list[i] = args[0];
				return null;
			case 'assign':
				var other:Array<Dynamic> = (args[0] : Array<Dynamic>).copy();
				list.splice(0, list.length);
				for (item in other)
					list.push(item);
				return null;
			case 'bsearch':
				var low:Int = 0;
				var high:Int = list.length;
				while (low < high)
				{
					var mid:Int = (low + high) >> 1;
					if (GdOps.compare(list[mid], args[0]) < 0)
						low = mid + 1;
					else
						high = mid;
				}
				return low;
			case 'join': // (de Godot 3: PoolStringArray.join)
				return [for (item in list) GdOps.str(item)].join(GdOps.str(args[0]));
			case 'hash':
				return GdLib.hash(list);
			case 'is_read_only' | 'is_typed':
				return false;
			case 'make_read_only':
				return null;
			default:
				return GdValue.NONE;
		}
	}
}

class GdRandomPick
{
	/** Un entero de 0 a count - 1 */
	public static inline function below(count:Int):Int
		return GdLib.GdRandom.global.int(0, count - 1);
}

/** Las funciones de los diccionarios. */
class GdDictLib
{
	public static final NAMES:Array<String> = [
		'size', 'is_empty', 'has', 'has_all', 'keys', 'values', 'get', 'get_or_add', 'set', 'erase', 'clear', 'duplicate', 'merge', 'merged', 'find_key',
		'hash', 'sort', 'assign'
	];

	public static function call(dict:GdDict, name:String, args:Array<Dynamic>):Dynamic
	{
		switch (name)
		{
			case 'size':
				return dict.size;
			case 'is_empty' | 'empty':
				return dict.size == 0;
			case 'has':
				return dict.has(args[0]);
			case 'has_all':
				for (key in (args[0] : Array<Dynamic>))
					if (!dict.has(key))
						return false;
				return true;
			case 'keys':
				return dict.keys.copy();
			case 'values':
				return dict.values.copy();
			case 'get':
				return dict.get(args[0], args[1]);
			case 'get_or_add':
				if (!dict.has(args[0]))
					dict.set(args[0], args[1]);
				return dict.get(args[0]);
			case 'set':
				dict.set(args[0], args[1]);
				return true;
			case 'erase':
				return dict.erase(args[0]);
			case 'clear':
				dict.clear();
				return null;
			case 'duplicate':
				return dict.copy(args.length > 0 && GdOps.truthy(args[0]));
			case 'merge' | 'merged':
				var out:GdDict = name == 'merge' ? dict : dict.copy();
				var other:GdDict = Std.isOfType(args[0], GdDict) ? cast args[0] : GdDict.fromHaxe(args[0]);
				var overwrite:Bool = args.length > 1 && GdOps.truthy(args[1]);
				for (i in 0...other.size)
					if (overwrite || !out.has(other.keys[i]))
						out.set(other.keys[i], other.values[i]);
				return name == 'merge' ? null : out;
			case 'find_key':
				for (i in 0...dict.size)
					if (GdOps.equal(dict.values[i], args[0]))
						return dict.keys[i];
				return null;
			case 'sort':
				var keys:Array<Dynamic> = dict.keys.copy();
				GdList.sort(keys, function(a, b) return GdOps.compare(a, b));
				var values:Array<Dynamic> = [for (key in keys) dict.get(key)];
				dict.clear();
				for (i in 0...keys.length)
					dict.set(keys[i], values[i]);
				return null;
			case 'assign':
				var other:GdDict = (cast args[0] : GdDict).copy();
				dict.clear();
				for (i in 0...other.size)
					dict.set(other.keys[i], other.values[i]);
				return null;
			case 'hash':
				return GdLib.hash(dict);
			case 'is_read_only' | 'is_typed':
				return false;
			case 'make_read_only':
				return null;
			default:
				return GdValue.NONE;
		}
	}
}
