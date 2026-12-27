package flux.vslice;

using StringTools;

/**
 * JSON Patch (RFC 6902) para los parches de la carpeta `_merge` de los mods de V-Slice:
 *
 *   [
 *     {"op": "replace", "path": "/renderType", "value": "multianimateatlas"},
 *     {"op": "add", "path": "/animations/-", "value": {"name": "hey", ...}},
 *     {"op": "replace", "path": "$.animations[?(@.name=='shrug')].assetPath", "value": "..."}
 *   ]
 *
 * Operaciones: add, remove, replace, move, copy y test. El `path` puede ser un JSON Pointer ("/animations/0/name") o un
 * JSONPath, que empieza con $ ("$.animations[0].name", "$['a']", "[*]", "..campo", "[?(@.name=='x' && @.fps > 10)]"),
 * como acepta V-Slice. Un parche se aplica entero o nada: si una operación falla (o un "test" no se cumple), los datos
 * quedan como estaban.
 */
class FluxJsonPatch
{
	/** Aplica un parche, o una lista de parches (ahí, si uno falla, siguen los otros). Devuelve los datos nuevos. */
	public static function apply(data:Dynamic, patch:Array<Dynamic>, ?onError:String->Void):Dynamic
	{
		if (patch == null || patch.length == 0)
			return data;
		var batch:Array<Array<Dynamic>> = Std.isOfType(patch[0], Array) ? cast patch : [patch];
		for (operations in batch)
		{
			var copy:Dynamic = clone(data);
			try
			{
				for (operation in operations)
					copy = run(copy, operation);
				data = copy;
			}
			catch (e:Dynamic)
			{
				if (onError != null)
					onError(Std.string(e));
			}
		}
		return data;
	}

	public static function clone(value:Dynamic):Dynamic
		return value == null ? null : haxe.Json.parse(haxe.Json.stringify(value));

	static function run(root:Dynamic, operation:Dynamic):Dynamic
	{
		var op:String = operation.op;
		if (operation.path == null)
			throw 'a la operación "$op" le falta el "path"';
		var path:String = Std.string(operation.path);
		var box:Dynamic = {root: root}; // así también se puede cambiar el documento entero ("path": "")
		switch (op)
		{
			case 'add':
				for (target in targets(box, path, true))
					add(box, target, clone(operation.value));
			case 'replace':
				for (target in targets(box, path, true))
					set(box, target, clone(operation.value));
			case 'remove':
				// de atrás para adelante, así no se corren los lugares de las listas
				var list:Array<Array<String>> = targets(box, path, false);
				list.reverse();
				for (target in list)
					remove(box, target);
			case 'move' | 'copy':
				if (operation.from == null)
					throw 'a la operación "$op" le falta el "from"';
				for (source in targets(box, Std.string(operation.from), false))
				{
					var value:Dynamic = clone(get(box, source));
					if (op == 'move')
						remove(box, source);
					for (target in targets(box, path, true))
						add(box, target, value);
				}
			case 'test':
				var list:Array<Array<String>> = targets(box, path, false);
				var hasValue:Bool = Reflect.hasField(operation, 'value');
				var passed:Bool = list.length > 0;
				for (target in list)
					if (hasValue && !equals(get(box, target), operation.value))
						passed = false;
				if (passed == (operation.inverse == true))
					throw 'no se cumplió el "test" de $path';
			default:
				throw 'la operación "$op" no existe';
		}
		return box.root;
	}

	/** Los lugares a los que apunta el `path`, como listas de campos. `create`: el último campo puede no existir. */
	static function targets(box:Dynamic, path:String, create:Bool):Array<Array<String>>
	{
		if (path.startsWith('$'))
		{
			var found:Array<Array<String>> = new JsonPathReader(path.substr(1)).find(box, create);
			if (found.length == 0)
				throw 'no hay nada en $path';
			return found;
		}
		var keys:Array<String> = ['root'];
		if (path.length > 0 && path != '/')
			for (part in (path.startsWith('/') ? path.substr(1) : path).split('/'))
				keys.push(part.replace('~1', '/').replace('~0', '~'));
		if (!create && !has(box, keys))
			throw 'no existe $path';
		return [keys];
	}

	// ----- leer y cambiar un lugar -----

	static function parentOf(box:Dynamic, keys:Array<String>):Dynamic
	{
		var value:Dynamic = box;
		for (i in 0...keys.length - 1)
			value = child(value, keys[i]);
		if (value == null)
			throw 'no existe ' + show(keys.slice(0, keys.length - 1));
		return value;
	}

	static function child(value:Dynamic, key:String):Dynamic
	{
		if (Std.isOfType(value, Array))
		{
			var list:Array<Dynamic> = value;
			return list[index(list, key)];
		}
		return value != null && Reflect.isObject(value) && !Std.isOfType(value, String) ? Reflect.field(value, key) : null;
	}

	static function index(list:Array<Dynamic>, key:String):Int
	{
		if (key == '-')
			return list.length;
		var number:Null<Int> = Std.parseInt(key);
		if (number == null || Std.string(number) != key)
			throw '"$key" no es un lugar de una lista';
		return number < 0 ? list.length + number : number;
	}

	static function has(box:Dynamic, keys:Array<String>):Bool
	{
		var value:Dynamic = box;
		for (key in keys)
		{
			if (Std.isOfType(value, Array))
			{
				var list:Array<Dynamic> = value;
				var place:Int = index(list, key);
				if (place < 0 || place >= list.length)
					return false;
				value = list[place];
			}
			else if (value != null && !Std.isOfType(value, String) && Reflect.hasField(value, key))
				value = Reflect.field(value, key);
			else
				return false;
		}
		return true;
	}

	static function get(box:Dynamic, keys:Array<String>):Dynamic
	{
		var value:Dynamic = box;
		for (key in keys)
			value = child(value, key);
		return value;
	}

	static function add(box:Dynamic, keys:Array<String>, value:Dynamic):Void
	{
		var parent:Dynamic = parentOf(box, keys);
		var key:String = keys[keys.length - 1];
		if (Std.isOfType(parent, Array))
		{
			var list:Array<Dynamic> = parent;
			var place:Int = index(list, key);
			if (place < 0 || place > list.length)
				throw 'el lugar $key está fuera de la lista ' + show(keys.slice(0, keys.length - 1));
			list.insert(place, value);
		}
		else
			Reflect.setField(parent, key, value);
	}

	static function set(box:Dynamic, keys:Array<String>, value:Dynamic):Void
	{
		var parent:Dynamic = parentOf(box, keys);
		var key:String = keys[keys.length - 1];
		if (Std.isOfType(parent, Array))
		{
			var list:Array<Dynamic> = parent;
			var place:Int = index(list, key);
			if (place < 0 || place >= list.length)
				throw 'el lugar $key está fuera de la lista ' + show(keys.slice(0, keys.length - 1));
			list[place] = value;
		}
		else
			Reflect.setField(parent, key, value);
	}

	static function remove(box:Dynamic, keys:Array<String>):Void
	{
		var parent:Dynamic = parentOf(box, keys);
		var key:String = keys[keys.length - 1];
		if (Std.isOfType(parent, Array))
		{
			var list:Array<Dynamic> = parent;
			list.splice(index(list, key), 1);
		}
		else
			Reflect.deleteField(parent, key);
	}

	static function show(keys:Array<String>):String
		return keys.length <= 1 ? 'el documento' : '/' + keys.slice(1).join('/');

	public static function equals(a:Dynamic, b:Dynamic):Bool
	{
		if (a == b)
			return true;
		if (a == null || b == null)
			return false;
		if (Std.isOfType(a, Array) && Std.isOfType(b, Array))
		{
			var x:Array<Dynamic> = a;
			var y:Array<Dynamic> = b;
			if (x.length != y.length)
				return false;
			for (i in 0...x.length)
				if (!equals(x[i], y[i]))
					return false;
			return true;
		}
		if (isPlain(a) && isPlain(b))
		{
			var fields:Array<String> = Reflect.fields(a);
			if (fields.length != Reflect.fields(b).length)
				return false;
			for (field in fields)
				if (!Reflect.hasField(b, field) || !equals(Reflect.field(a, field), Reflect.field(b, field)))
					return false;
			return true;
		}
		return false;
	}

	static function isPlain(value:Dynamic):Bool
		return Type.typeof(value) == TObject;
}

/** Lo que JSON Patch usa de JSONPath (RFC 9535): campos, listas, [*], .., rangos, varios a la vez y filtros. */
private class JsonPathReader
{
	var text:String;
	var i:Int = 0;

	public function new(text:String)
		this.text = text;

	/** Todos los lugares que coinciden, como listas de campos (el primero es siempre "root"). */
	public function find(box:Dynamic, create:Bool):Array<Array<String>>
	{
		var places:Array<{keys:Array<String>, value:Dynamic}> = [{keys: ['root'], value: box.root}];
		while (i < text.length)
		{
			var deep:Bool = false;
			if (text.substr(i, 2) == '..')
			{
				deep = true;
				i += 2;
			}
			else if (text.charAt(i) == '.')
				i++;
			if (deep)
				places = descendants(places);

			var next:Array<{keys:Array<String>, value:Dynamic}> = [];
			if (text.charAt(i) == '[')
			{
				var selectors:Array<String> = splitSelectors(readBrackets());
				for (place in places)
					for (selector in selectors)
						select(place, selector, next, create && i >= text.length && !deep);
			}
			else
			{
				var name:String = readName();
				for (place in places)
					if (name == '*')
						for (key in keysOf(place.value))
							next.push({keys: place.keys.concat([key]), value: child(place.value, key)});
					else
						field(place, name, next, create && i >= text.length && !deep);
			}
			places = next;
		}
		return [for (place in places) place.keys];
	}

	function readName():String
	{
		var start:Int = i;
		while (i < text.length && text.charAt(i) != '.' && text.charAt(i) != '[')
			i++;
		if (i == start)
			throw 'el JSONPath "$' + text + '" está mal escrito';
		return text.substring(start, i);
	}

	/** Lo que hay entre corchetes (que pueden tener otros adentro, o textos). */
	function readBrackets():String
	{
		var start:Int = ++i;
		var depth:Int = 1;
		while (i < text.length)
		{
			var c:String = text.charAt(i);
			if (c == '"' || c == "'")
			{
				i++;
				while (i < text.length && text.charAt(i) != c)
					i += text.charAt(i) == '\\' ? 2 : 1;
			}
			else if (c == '[')
				depth++;
			else if (c == ']' && --depth == 0)
				return text.substring(start, i++).trim();
			i++;
		}
		throw 'al JSONPath "$' + text + '" le falta un ]';
	}

	/** "'a', 0, 2:4" -> cada uno por separado. */
	static function splitSelectors(inside:String):Array<String>
	{
		if (inside.startsWith('?'))
			return [inside];
		var result:Array<String> = [];
		var quote:String = null;
		var current:String = '';
		for (k in 0...inside.length)
		{
			var c:String = inside.charAt(k);
			if (quote != null)
			{
				if (c == quote)
					quote = null;
			}
			else if (c == '"' || c == "'")
				quote = c;
			else if (c == ',')
			{
				result.push(current.trim());
				current = '';
				continue;
			}
			current += c;
		}
		result.push(current.trim());
		return result;
	}

	static function select(place:{keys:Array<String>, value:Dynamic}, selector:String, out:Array<{keys:Array<String>, value:Dynamic}>, create:Bool):Void
	{
		var list:Array<Dynamic> = Std.isOfType(place.value, Array) ? place.value : null;
		if (selector == '*')
		{
			for (key in keysOf(place.value))
				out.push({keys: place.keys.concat([key]), value: child(place.value, key)});
		}
		else if (selector.startsWith('?'))
		{
			for (key in keysOf(place.value))
			{
				var value:Dynamic = child(place.value, key);
				if (new JsonPathFilter(selector.substr(1)).test(value))
					out.push({keys: place.keys.concat([key]), value: value});
			}
		}
		else if (selector.startsWith("'") || selector.startsWith('"'))
			field(place, selector.substring(1, selector.length - 1).replace('\\', ''), out, create);
		else if (list != null && selector.indexOf(':') >= 0)
		{
			var parts:Array<String> = selector.split(':');
			var step:Null<Int> = parts.length > 2 ? Std.parseInt(parts[2].trim()) : null;
			if (step == null || step < 1)
				step = 1;
			var from:Null<Int> = Std.parseInt(parts[0].trim());
			var to:Null<Int> = Std.parseInt(parts[1].trim());
			var at:Int = from == null ? 0 : (from < 0 ? list.length + from : from);
			var end:Int = to == null ? list.length : (to < 0 ? list.length + to : to);
			while (at < end && at < list.length)
			{
				if (at >= 0)
					out.push({keys: place.keys.concat([Std.string(at)]), value: list[at]});
				at += step;
			}
		}
		else if (list != null)
		{
			var number:Null<Int> = Std.parseInt(selector);
			if (number == null)
				throw '"[$selector]" no es un lugar de una lista';
			if (number < 0)
				number += list.length;
			if (number >= 0 && (number < list.length || (create && number == list.length)))
				out.push({keys: place.keys.concat([Std.string(number)]), value: list[number]});
		}
	}

	static function field(place:{keys:Array<String>, value:Dynamic}, name:String, out:Array<{keys:Array<String>, value:Dynamic}>, create:Bool):Void
	{
		if (Std.isOfType(place.value, Array))
		{
			if (name == '-' && create)
				out.push({keys: place.keys.concat(['-']), value: null});
			return;
		}
		if (place.value == null || Type.typeof(place.value) != TObject)
			return;
		if (create || Reflect.hasField(place.value, name))
			out.push({keys: place.keys.concat([name]), value: Reflect.field(place.value, name)});
	}

	static function descendants(places:Array<{keys:Array<String>, value:Dynamic}>):Array<{keys:Array<String>, value:Dynamic}>
	{
		var result:Array<{keys:Array<String>, value:Dynamic}> = [];
		function visit(place:{keys:Array<String>, value:Dynamic}):Void
		{
			result.push(place);
			for (key in keysOf(place.value))
				visit({keys: place.keys.concat([key]), value: child(place.value, key)});
		}
		for (place in places)
			visit(place);
		return result;
	}

	static function keysOf(value:Dynamic):Array<String>
	{
		if (Std.isOfType(value, Array))
			return [for (k in 0...(value : Array<Dynamic>).length) Std.string(k)];
		return value != null && Type.typeof(value) == TObject ? Reflect.fields(value) : [];
	}

	static function child(value:Dynamic, key:String):Dynamic
		return Std.isOfType(value, Array) ? (value : Array<Dynamic>)[Std.parseInt(key)] : Reflect.field(value, key);
}

/** Los filtros: `(@.name=='shrug')`, `@.fps > 10 && !@.looped`, `(@.tipo == "a" || @.tipo == "b")`. */
private class JsonPathFilter
{
	var tokens:Array<String> = [];
	var i:Int = 0;

	public function new(text:String)
	{
		var token:EReg = ~/^\s*(&&|\|\||==|!=|<=|>=|<|>|!|\(|\)|'(?:[^'\\]|\\.)*'|"(?:[^"\\]|\\.)*"|-?\d+(?:\.\d+)?|@(?:\.[\w$-]+|\[(?:\d+|'[^']*'|"[^"]*")\])*|\w+)/;
		while (text.trim().length > 0)
		{
			if (!token.match(text))
				throw 'el filtro "$text" está mal escrito';
			tokens.push(token.matched(1));
			text = token.matchedRight();
		}
	}

	public function test(value:Dynamic):Bool
	{
		i = 0;
		return either(value);
	}

	function either(value:Dynamic):Bool
	{
		var result:Bool = both(value);
		while (tokens[i] == '||')
		{
			i++;
			result = both(value) || result;
		}
		return result;
	}

	function both(value:Dynamic):Bool
	{
		var result:Bool = one(value);
		while (tokens[i] == '&&')
		{
			i++;
			result = one(value) && result;
		}
		return result;
	}

	function one(value:Dynamic):Bool
	{
		if (tokens[i] == '!')
		{
			i++;
			return !one(value);
		}
		if (tokens[i] == '(')
		{
			i++;
			var inside:Bool = either(value);
			if (tokens[i] == ')')
				i++;
			return inside;
		}
		var exists:Bool = tokens[i] != null && tokens[i].startsWith('@') ? Reflect.compare(read(value, true), MISSING) != 0 : true;
		var left:Dynamic = read(value);
		var op:String = tokens[i];
		if (!['==', '!=', '<', '>', '<=', '>='].contains(op))
			return exists; // solo pregunta si está
		i++;
		var right:Dynamic = read(value);
		return switch (op)
		{
			case '==': FluxJsonPatch.equals(left, right);
			case '!=': !FluxJsonPatch.equals(left, right);
			default:
				if (left == null || right == null || Std.isOfType(left, String) != Std.isOfType(right, String))
					false;
				else
				{
					var order:Int = Reflect.compare(left, right);
					switch (op)
					{
						case '<': order < 0;
						case '>': order > 0;
						case '<=': order <= 0;
						default: order >= 0;
					}
				}
		}
	}

	static inline var MISSING:String = '\x00nada';

	/** Un valor escrito en el filtro o un campo de @. `peek`: sin avanzar, y MISSING si el campo no está. */
	function read(value:Dynamic, peek:Bool = false):Dynamic
	{
		var token:String = tokens[i];
		if (token == null)
			throw 'al filtro le falta un valor';
		if (!peek)
			i++;
		var first:String = token.charAt(0);
		if (first == "'" || first == '"')
			return token.substring(1, token.length - 1).replace('\\', '');
		if (first == '@')
		{
			var part:EReg = ~/^(?:\.([\w$-]+)|\[(?:(\d+)|'([^']*)'|"([^"]*)")\])/;
			var rest:String = token.substr(1);
			var current:Dynamic = value;
			while (part.match(rest))
			{
				var key:String = null;
				for (group in 1...5)
					if (part.matched(group) != null && part.matched(group).length > 0)
						key = part.matched(group);
				var list:Bool = Std.isOfType(current, Array);
				var found:Bool = list ? Std.parseInt(key) < (current : Array<Dynamic>).length : current != null && Type.typeof(current) == TObject
					&& Reflect.hasField(current, key);
				if (!found)
					return peek ? MISSING : null;
				current = list ? (current : Array<Dynamic>)[Std.parseInt(key)] : Reflect.field(current, key);
				rest = part.matchedRight();
			}
			return peek && Std.isOfType(current, Float) ? 0 : (peek && !Std.isOfType(current, String) ? 0 : current);
		}
		return switch (token)
		{
			case 'true': true;
			case 'false': false;
			case 'null': null;
			default: Std.parseFloat(token);
		}
	}
}
