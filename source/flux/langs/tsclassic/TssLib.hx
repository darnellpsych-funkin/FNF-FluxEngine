package flux.langs.tsclassic;

import flux.langs.tsclassic.TssInterp;

/**
 * Las funciones del sistema de TScript clásico (TSFDExt.tsh, TSFDUsr.tsh, string.tsh y
 * array.tsh): DisplayString, GetChar, Quit, Suspend, Random, IntToString, StringToInt,
 * los métodos de string y los arrays de 1, 2 y 3 dimensiones.
 */
class TssLib
{
	static inline function arg(args:Array<Dynamic>, i:Int):Dynamic
		return i < args.length ? args[i] : null;

	public static function install(interp:TssInterp):Void
	{
		var n:Map<String, Array<Dynamic>->Dynamic> = interp.natives;

		n.set('DisplayString', function(args) {
			interp.print(TssInterp.toStr(arg(args, 0)));
			return null;
		});
		n.set('GetChar', function(args) {
			interp.warnOnce('GetChar', 'GetChar() no puede esperar una tecla en el juego (lo trabaría): devuelve -1. Usa los callbacks del juego');
			return -1;
		});
		n.set('Quit', function(args):Dynamic {
			var text:String = TssInterp.toStr(arg(args, 0));
			if (text.length > 0)
				interp.print(text);
			return interp.quit();
		});
		n.set('Suspend', function(args) return null);
		n.set('Random', function(args) {
			var range:Int = interp.toInt(arg(args, 0), 0);
			return range > 0 ? Std.random(range) : 0;
		});
		n.set('TSVMExtFuncDemo', function(args) return 0);
		// Flux Engine: TScript clásico no tiene diccionarios; esto da un objeto vacío de Haxe
		// para llenarlo con "o.alpha = 0;" y pasarlo al juego (tween, Json...)
		n.set('NewObject', function(args):Dynamic return {});
		n.set('IntToString', function(args) return Std.string(interp.toInt(arg(args, 0), 0)));
		n.set('StringToInt', function(args) {
			var text:String = StringTools.trim(TssInterp.toStr(arg(args, 0)));
			var value:Null<Int> = Std.parseInt(text);
			return value != null ? value : 0;
		});

		// array.tsh: los arrays de int (por valor: los SetAt devuelven el array cambiado)
		var make = function(dims:Array<Int>, fn:String):TssArray {
			var total:Int = 1;
			for (d in dims)
			{
				if (d <= 0)
					throw 'Error: array subscript out of range ( $fn, size = $d < 0 )';
				total *= d;
			}
			return new TssArray(dims, [for (i in 0...total) 0]);
		};
		var index = function(a:Dynamic, idx:Array<Int>, fn:String):Int {
			if (a == null || !Std.isOfType(a, TssArray))
				throw 'Error: array uninitialized ( $fn )';
			var arr:TssArray = cast a;
			if (arr.dims.length != idx.length)
				throw 'Error: $fn es para un array de ${idx.length} dimensión(es), y este tiene ${arr.dims.length}';
			var flat:Int = 0;
			for (i in 0...idx.length)
			{
				if (idx[i] < 0 || idx[i] >= arr.dims[i])
					throw 'Error: array subscript out of range ( $fn, ${idx[i]}[0-${arr.dims[i] - 1}] )';
				flat = flat * arr.dims[i] + idx[i];
			}
			return flat;
		};
		var ints = function(args:Array<Dynamic>, from:Int, count:Int):Array<Int> return [for (i in from...from + count) interp.toInt(arg(args, i), 0)];
		for (d in 1...4)
		{
			var prefix:String = 'Array${d}D_';
			n.set('NewArray${d}D', function(args) return make(ints(args, 0, d), 'NewArray${d}D'));
			n.set(prefix + 'GetAt', function(args) {
				var a:TssArray = arg(args, 0);
				return a.data[index(a, ints(args, 1, d), prefix + 'GetAt')];
			});
			n.set(prefix + 'SetAt', function(args) {
				var a:TssArray = arg(args, 0);
				var at:Int = index(a, ints(args, 1, d), prefix + 'SetAt');
				var copy:TssArray = a.copy();
				copy.data[at] = interp.toInt(arg(args, d + 1), 0);
				return copy;
			});
			n.set(prefix + 'SetAllElement', function(args) {
				var a:Dynamic = arg(args, 0);
				if (a == null || !Std.isOfType(a, TssArray))
					throw 'Error: array uninitialized ( ${prefix}SetAllElement )';
				var value:Int = interp.toInt(arg(args, 1), 0);
				var copy:TssArray = (cast a : TssArray).copy();
				for (i in 0...copy.data.length)
					copy.data[i] = value;
				return copy;
			});
		}
	}

	static function isSpace(c:Int):Bool
		return c == ' '.code || c == '\t'.code || c == '\n'.code || c == '\r'.code;

	/**
	 * Un método de string. `value` es el texto nuevo si el método lo cambia (Append,
	 * MakeUpper...), o null si no.
	 */
	public static function stringMethod(interp:TssInterp, s:String, name:String, args:Array<Dynamic>, line:Int):{value:String, result:Dynamic}
	{
		inline function str(i:Int):String
			return TssInterp.toStr(arg(args, i));
		inline function int(i:Int):Int
			return interp.toInt(arg(args, i), line);
		inline function change(value:String, ?result:Dynamic):{value:String, result:Dynamic}
			return {value: value, result: result};
		inline function same(result:Dynamic):{value:String, result:Dynamic}
			return {value: null, result: result};

		switch (name)
		{
			case 'Append':
				return change(s + str(0));
			case 'GetLength':
				return same(s.length);
			case 'IsEmpty':
				return same(s.length == 0);
			case 'Empty':
				return change('');
			case 'GetAt':
				var i:Int = int(0);
				if (i < 0 || i >= s.length)
					interp.fail('string::GetAt: el índice $i está fuera del texto (tiene ${s.length})', line);
				return same(StringTools.fastCodeAt(s, i));
			case 'SetAt':
				var i:Int = int(0);
				if (i < 0 || i >= s.length)
					interp.fail('string::SetAt: el índice $i está fuera del texto (tiene ${s.length})', line);
				return change(s.substr(0, i) + String.fromCharCode(int(1) & 0xFF) + s.substr(i + 1));
			case 'Compare':
				var other:String = str(0);
				return same(s == other ? 0 : (s > other ? 1 : -1));
			case 'CompareNoCase':
				var a:String = s.toLowerCase();
				var b:String = str(0).toLowerCase();
				return same(a == b ? 0 : (a > b ? 1 : -1));
			case 'Mid':
				var first:Int = int(0);
				if (first < 0)
					first = 0;
				return same(args.length > 1 ? s.substr(first, int(1)) : s.substr(first));
			case 'Left':
				return same(s.substr(0, int(0)));
			case 'Right':
				var count:Int = int(0);
				return same(count >= s.length ? s : s.substr(s.length - count));
			case 'SpanIncluding':
				var set:String = str(0);
				var i:Int = 0;
				while (i < s.length && set.indexOf(s.charAt(i)) >= 0)
					i++;
				return same(s.substr(0, i));
			case 'SpanExcluding':
				var set:String = str(0);
				var i:Int = 0;
				while (i < s.length && set.indexOf(s.charAt(i)) < 0)
					i++;
				return same(s.substr(0, i));
			case 'MakeUpper':
				return change(s.toUpperCase());
			case 'MakeLower':
				return change(s.toLowerCase());
			case 'MakeReverse':
				var chars:Array<String> = s.split('');
				chars.reverse();
				return change(chars.join(''));
			case 'Replace':
				var old:String = str(0);
				if (old.length == 0)
					return same(0);
				var count:Int = s.split(old).length - 1;
				return change(StringTools.replace(s, old, str(1)), count);
			case 'Remove':
				var ch:String = String.fromCharCode(int(0));
				var count:Int = s.split(ch).length - 1;
				return change(StringTools.replace(s, ch, ''), count);
			case 'Insert':
				var i:Int = int(0);
				if (i < 0)
					i = 0;
				if (i > s.length)
					i = s.length;
				var text:String = s.substr(0, i) + str(1) + s.substr(i);
				return change(text, text.length);
			case 'Delete':
				var i:Int = int(0);
				var count:Int = args.length > 1 ? int(1) : 1;
				if (i < 0 || i >= s.length || count <= 0)
					return same(s.length);
				var text:String = s.substr(0, i) + s.substr(i + count);
				return change(text, text.length);
			case 'TrimLeft':
				var i:Int = 0;
				while (i < s.length && isSpace(StringTools.fastCodeAt(s, i)))
					i++;
				return change(s.substr(i));
			case 'TrimRight':
				var i:Int = s.length;
				while (i > 0 && isSpace(StringTools.fastCodeAt(s, i - 1)))
					i--;
				return change(s.substr(0, i));
			case 'Find':
				var sub:String = TssInterp.isInt(arg(args, 0)) ? String.fromCharCode(arg(args, 0)) : str(0);
				var start:Int = args.length > 1 ? int(1) : 0;
				// como string::Find de TScript: si nStart no es 0, esa letra no cuenta
				if (start > 0)
					start++;
				return same(s.indexOf(sub, start));
			case 'ReverseFind':
				var ch:String = TssInterp.isInt(arg(args, 0)) ? String.fromCharCode(arg(args, 0)) : str(0);
				return same(s.lastIndexOf(ch));
			case 'FindOneOf':
				var set:String = str(0);
				for (i in 0...s.length)
					if (set.indexOf(s.charAt(i)) >= 0)
						return same(i);
				return same(-1);
			case 'Resize':
				var size:Int = int(0);
				if (size < 0)
					size = 0;
				var text:String = s.length >= size ? s.substr(0, size) : s + StringTools.rpad('', '.', size - s.length);
				return change(text);
			default:
				interp.fail('string no tiene la función "$name"', line);
				return null;
		}
	}
}
