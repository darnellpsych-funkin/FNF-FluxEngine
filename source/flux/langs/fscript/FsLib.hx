package flux.langs.fscript;

import flux.langs.fscript.FsAst;
import flux.langs.fscript.FsValues;

/**
 * La biblioteca de FScript (docs/specs/stdlib-functions.md): List, Option, Map, String,
 * Int, Float, Bool, Ref, Task, Mailbox, Console, Json, Regex, Hash, Guid, Path, Glob,
 * SemVer, Encoding y Env.
 *
 * En Flux las tareas (Task.spawn) y los mailbox corren en el momento (el juego no usa
 * hilos para los scripts), Console.readLine no puede esperar una línea y no están Fs,
 * Xml ni Process. Además hay `not`, `string`, `int` y `float`, como en F#.
 */
class FsLib
{
	// ---------- mostrar y comparar ----------

	/** Cómo se ve un valor en un $"..." (como el valueToInterpolationString del original). */
	public static function show(v:Dynamic):String
	{
		if (v == null)
			return 'null';
		if (Std.isOfType(v, FsUnit))
			return '()';
		if (FsInterp.isBool(v))
			return (v : Bool) ? 'true' : 'false';
		if (FsInterp.isInt(v))
			return Std.string(v);
		if (FsInterp.isFloat(v))
			return floatString(FsInterp.num(v));
		if (Std.isOfType(v, String))
			return v;
		if (Std.isOfType(v, FsList))
			return '[' + [for (item in (v : FsList)) show(item)].join(';') + ']';
		if (Std.isOfType(v, Array))
			return '[' + [for (item in (v : Array<Dynamic>)) show(item)].join(';') + ']';
		if (Std.isOfType(v, FsTuple))
			return '(' + [for (item in (v : FsTuple).items) show(item)].join(', ') + ')';
		if (Std.isOfType(v, FsRecord))
		{
			var r:FsRecord = v;
			return '{ ' + [for (i in 0...r.keys.length) r.keys[i] + ' = ' + show(r.values[i])].join('; ') + ' }';
		}
		if (Std.isOfType(v, FsMap))
		{
			var m:FsMap = v;
			return 'map { ' + [for (i in 0...m.length) keyString(m.keys[i]) + ' => ' + show(m.values[i])].join('; ') + ' }';
		}
		if (Std.isOfType(v, FsOption))
		{
			var o:FsOption = v;
			return o.isSome ? 'Some ' + show(o.value) : 'None';
		}
		if (Std.isOfType(v, FsUnion))
		{
			var u:FsUnion = v;
			return u.hasPayload ? u.caseName + ' ' + show(u.payload) : u.caseName;
		}
		if (Std.isOfType(v, FsTypeToken))
			return '<type ' + (v : FsTypeToken).name + '>';
		if (Std.isOfType(v, FsTask))
			return '<task>';
		if (Std.isOfType(v, FsClosure))
			return '<fun>';
		if (Std.isOfType(v, FsCtor))
			return '<ctor ' + (v : FsCtor).caseName + '>';
		if (Std.isOfType(v, FsNative))
			return '<extern>';
		if (Std.isOfType(v, FsRef))
			return '<ref>';
		if (Std.isOfType(v, FsMailbox))
			return '<mailbox>';
		return Std.string(v);
	}

	static function keyString(key:Dynamic):String
	{
		if (Std.isOfType(key, String))
			return '"' + key + '"';
		if (Std.isOfType(key, FsUnion))
			return (key : FsUnion).typeName + '.' + (key : FsUnion).caseName;
		return show(key);
	}

	public static function floatString(f:Float):String
	{
		if (Math.isNaN(f))
			return 'NaN';
		if (!Math.isFinite(f))
			return f > 0 ? 'Infinity' : '-Infinity';
		if (f == Math.ffloor(f) && Math.abs(f) < 2147483648.0)
			return Std.string(Std.int(f));
		return Std.string(f);
	}

	/** El tipo de un valor, para los errores. */
	public static function describe(v:Dynamic):String
	{
		if (v == null)
			return 'null';
		if (Std.isOfType(v, FsUnit))
			return 'unit ()';
		if (FsInterp.isBool(v))
			return 'un bool';
		if (FsInterp.isInt(v))
			return 'un int';
		if (FsInterp.isFloat(v))
			return 'un float';
		if (Std.isOfType(v, String))
			return 'un string';
		if (Std.isOfType(v, FsList))
			return 'una lista';
		if (Std.isOfType(v, FsTuple))
			return 'una tupla';
		if (Std.isOfType(v, FsRecord))
			return 'un record';
		if (Std.isOfType(v, FsMap))
			return 'un map';
		if (Std.isOfType(v, FsOption))
			return 'un option';
		if (Std.isOfType(v, FsUnion))
			return 'un ' + (v : FsUnion).typeName;
		if (Std.isOfType(v, FsClosure) || Std.isOfType(v, FsNative) || Std.isOfType(v, FsCtor))
			return 'una función';
		if (Std.isOfType(v, FsTypeToken))
			return 'un tipo';
		if (Std.isOfType(v, FsRef))
			return 'un Ref';
		if (Std.isOfType(v, FsTask))
			return 'una tarea';
		if (Std.isOfType(v, FsMailbox))
			return 'un mailbox';
		return 'un ' + flux.langs.LangHost.typeName(v);
	}

	/** La igualdad de FScript (=): por valor, también en listas, tuplas, records, maps y uniones. */
	public static function equals(a:Dynamic, b:Dynamic):Bool
	{
		if (a == null || b == null)
			return a == null && b == null;
		if (FsInterp.isBool(a) || FsInterp.isBool(b))
			return FsInterp.isBool(a) && FsInterp.isBool(b) && (a : Bool) == (b : Bool);
		if (FsInterp.isNumber(a) || FsInterp.isNumber(b))
			return FsInterp.isNumber(a) && FsInterp.isNumber(b) && FsInterp.num(a) == FsInterp.num(b);
		if (Std.isOfType(a, String) || Std.isOfType(b, String))
			return Std.isOfType(a, String) && Std.isOfType(b, String) && (a : String) == (b : String);
		if (a == b)
			return true;
		if (Std.isOfType(a, FsList) || Std.isOfType(b, FsList))
		{
			var x:FsList = FsInterp.listOf(a);
			var y:FsList = FsInterp.listOf(b);
			if (x == null || y == null || x.length != y.length)
				return false;
			while (x.length > 0)
			{
				if (!equals(x.head, y.head))
					return false;
				x = x.tail;
				y = y.tail;
			}
			return true;
		}
		if (Std.isOfType(a, FsTuple) && Std.isOfType(b, FsTuple))
			return arraysEqual((a : FsTuple).items, (b : FsTuple).items);
		if (Std.isOfType(a, FsRecord) && Std.isOfType(b, FsRecord))
		{
			var x:FsRecord = a;
			var y:FsRecord = b;
			return x.keys.join('\x00') == y.keys.join('\x00') && arraysEqual(x.values, y.values);
		}
		if (Std.isOfType(a, FsMap) && Std.isOfType(b, FsMap))
		{
			var x:FsMap = a;
			var y:FsMap = b;
			return arraysEqual(x.keys, y.keys) && arraysEqual(x.values, y.values);
		}
		if (Std.isOfType(a, FsOption) && Std.isOfType(b, FsOption))
		{
			var x:FsOption = a;
			var y:FsOption = b;
			return x.isSome == y.isSome && (!x.isSome || equals(x.value, y.value));
		}
		if (Std.isOfType(a, FsUnion) && Std.isOfType(b, FsUnion))
		{
			var x:FsUnion = a;
			var y:FsUnion = b;
			return x.typeName == y.typeName && x.caseName == y.caseName && x.hasPayload == y.hasPayload
				&& (!x.hasPayload || equals(x.payload, y.payload));
		}
		if (Std.isOfType(a, FsTypeToken) && Std.isOfType(b, FsTypeToken))
			return (a : FsTypeToken).name == (b : FsTypeToken).name;
		return false;
	}

	static function arraysEqual(x:Array<Dynamic>, y:Array<Dynamic>):Bool
	{
		if (x.length != y.length)
			return false;
		for (i in 0...x.length)
			if (!equals(x[i], y[i]))
				return false;
		return true;
	}

	public static function compareStrings(a:String, b:String):Int
	{
		var n:Int = a.length < b.length ? a.length : b.length;
		for (i in 0...n)
		{
			var x:Int = StringTools.fastCodeAt(a, i);
			var y:Int = StringTools.fastCodeAt(b, i);
			if (x != y)
				return x < y ? -1 : 1;
		}
		return a.length == b.length ? 0 : (a.length < b.length ? -1 : 1);
	}

	/** <, >, List.sortBy: números, strings, bool o unit. */
	public static function compare(a:Dynamic, b:Dynamic):Int
	{
		if (FsInterp.isNumber(a) && FsInterp.isNumber(b))
		{
			var x:Float = FsInterp.num(a);
			var y:Float = FsInterp.num(b);
			return x < y ? -1 : (x > y ? 1 : 0);
		}
		if (Std.isOfType(a, String) && Std.isOfType(b, String))
			return compareStrings(a, b);
		if (FsInterp.isBool(a) && FsInterp.isBool(b))
			return (a : Bool) == (b : Bool) ? 0 : ((a : Bool) ? 1 : -1);
		if (Std.isOfType(a, FsUnit) && Std.isOfType(b, FsUnit))
			return 0;
		throw 'solo se comparan números, strings o bool (y recibió ${describe(a)} y ${describe(b)})';
	}

	/** Si puede ser la clave de un map: string, int, bool o un caso sin datos. */
	public static function isKey(v:Dynamic):Bool
	{
		return Std.isOfType(v, String) || FsInterp.isInt(v) || FsInterp.isBool(v)
			|| (Std.isOfType(v, FsUnion) && !(v : FsUnion).hasPayload);
	}

	static function keyKind(v:Dynamic):Int
	{
		if (Std.isOfType(v, String))
			return 0;
		if (FsInterp.isInt(v))
			return 1;
		if (FsInterp.isBool(v))
			return 2;
		return 3;
	}

	/** El orden de las claves de un map (como el Map de F#). */
	public static function compareKeys(a:Dynamic, b:Dynamic):Int
	{
		var ka:Int = keyKind(a);
		var kb:Int = keyKind(b);
		if (ka != kb)
			return ka < kb ? -1 : 1;
		return switch (ka)
		{
			case 0: compareStrings(a, b);
			case 1: (a : Int) < (b : Int) ? -1 : ((a : Int) > (b : Int) ? 1 : 0);
			case 2: (a : Bool) == (b : Bool) ? 0 : ((a : Bool) ? 1 : -1);
			default:
				var x:FsUnion = a;
				var y:FsUnion = b;
				var c:Int = compareStrings(x.typeName, y.typeName);
				c != 0 ? c : compareStrings(x.caseName, y.caseName);
		}
	}

	// ---------- argumentos ----------

	static function asStr(v:Dynamic):String
	{
		if (!Std.isOfType(v, String))
			throw 'necesita un string, y recibió ${describe(v)}';
		return v;
	}

	static function asInt(v:Dynamic):Int
	{
		if (!FsInterp.isInt(v))
			throw 'necesita un int, y recibió ${describe(v)}';
		return v;
	}

	static function asFloat(v:Dynamic):Float
	{
		if (!FsInterp.isNumber(v))
			throw 'necesita un float, y recibió ${describe(v)}';
		return FsInterp.num(v);
	}

	/** log10 exacto para las potencias de 10 (Math.log(x) / Math.LN10 da 2.9999999999999996 para 1000). */
	static function log10(x:Float):Float
	{
		var r:Float = Math.log(x) / Math.log(10);
		var rounded:Float = Math.fround(r);
		return Math.abs(r - rounded) < 1e-12 && Math.pow(10, rounded) == x ? rounded : r;
	}

	static function asBool(v:Dynamic):Bool
	{
		if (!FsInterp.isBool(v))
			throw 'necesita un bool, y recibió ${describe(v)}';
		return v;
	}

	static function asList(v:Dynamic):FsList
	{
		var l:FsList = FsInterp.listOf(v);
		if (l == null)
			throw 'necesita una lista, y recibió ${describe(v)}';
		return l;
	}

	static function asMap(v:Dynamic):FsMap
	{
		if (!Std.isOfType(v, FsMap))
			throw 'necesita un map, y recibió ${describe(v)}';
		return v;
	}

	static function asOption(v:Dynamic):FsOption
	{
		if (!Std.isOfType(v, FsOption))
			throw 'necesita un option (Some/None), y recibió ${describe(v)}';
		return v;
	}

	static function asKey(v:Dynamic):Dynamic
	{
		if (!isKey(v))
			throw 'las claves de un map son string, int, bool o un caso sin datos (y recibió ${describe(v)})';
		return v;
	}

	static function asCount(v:Dynamic):Int
	{
		var n:Int = asInt(v);
		if (n < 0)
			throw 'la cantidad tiene que ser 0 o más, y es $n';
		return n;
	}

	static inline function list(items:Array<Dynamic>):FsList
		return FsList.fromArray(items);

	static function pair(a:Dynamic, b:Dynamic):FsTuple
		return new FsTuple([a, b]);

	static function stableSort(items:Array<Dynamic>, cmp:(Dynamic, Dynamic) -> Int):Array<Dynamic>
	{
		var copy:Array<Dynamic> = items.copy();
		haxe.ds.ArraySort.sort(copy, cmp);
		return copy;
	}

	public static function setScriptName(interp:FsInterp, origin:String):Void
		interp.base.set('Env', FsRecord.make(['ScriptName', 'Arguments'], [FsOption.some(origin), FsList.NIL]));

	// ---------- todo ----------

	public static function install(interp:FsInterp):Void
	{
		var base:Map<String, Dynamic> = interp.base;
		function def(name:String, arity:Int, fn:Array<Dynamic>->Dynamic)
			base.set(name, new FsNative(name, arity, fn, []));
		inline function call(f:Dynamic, x:Dynamic):Dynamic
			return interp.apply(f, x, 0);
		inline function call2(f:Dynamic, a:Dynamic, b:Dynamic):Dynamic
			return interp.apply2(f, a, b, 0);
		function test(f:Dynamic, x:Dynamic):Bool
		{
			var r:Dynamic = call(f, x);
			if (!FsInterp.isBool(r))
				throw 'la función tiene que devolver bool, y devolvió ${describe(r)}';
			return r;
		}
		function test2(f:Dynamic, a:Dynamic, b:Dynamic):Bool
		{
			var r:Dynamic = call2(f, a, b);
			if (!FsInterp.isBool(r))
				throw 'la función tiene que devolver bool, y devolvió ${describe(r)}';
			return r;
		}
		var UNIT:FsUnit = FsUnit.UNIT;
		var NONE:FsOption = FsOption.NONE;
		inline function some(v:Dynamic):FsOption
			return FsOption.some(v);

		// ---------- básico ----------
		def('ignore', 1, a -> UNIT);
		setScriptName(interp, 'script.fss');
		interp.baseTypes.set('Environment', new FsTypeDef('Environment', [], false, [
			{name: 'ScriptName', type: TRPostfix(TRName('string'), 'option')},
			{name: 'Arguments', type: TRPostfix(TRName('string'), 'list')}
		], [], 0));
		def('Env.setExitCode', 1, a -> {
			asInt(a[0]);
			UNIT;
		});
		// de Flux, como en F#
		def('not', 1, a -> !asBool(a[0]));
		def('string', 1, a -> show(a[0]));
		def('int', 1, function(a):Dynamic {
			var v:Dynamic = a[0];
			if (FsInterp.isInt(v))
				return v;
			if (FsInterp.isFloat(v))
				return Std.int(Math.isFinite(FsInterp.num(v)) ? FsInterp.num(v) : 0);
			if (Std.isOfType(v, String))
			{
				var parsed:FsOption = parseInt(v);
				if (!parsed.isSome)
					throw '"$v" no es un int';
				return parsed.value;
			}
			throw 'no se puede pasar ${describe(v)} a int';
		});
		def('float', 1, function(a):Dynamic {
			var v:Dynamic = a[0];
			if (FsInterp.isNumber(v))
				return FsInterp.float(FsInterp.num(v));
			if (Std.isOfType(v, String))
			{
				var parsed:FsOption = parseFloat(v);
				if (!parsed.isSome)
					throw '"$v" no es un float';
				return parsed.value;
			}
			throw 'no se puede pasar ${describe(v)} a float';
		});

		// ---------- Int, Float, Bool ----------
		def('Int.tryParse', 1, a -> parseInt(asStr(a[0])));
		def('Int.toString', 1, a -> Std.string(asInt(a[0])));
		def('Int.toFloat', 1, a -> FsInterp.float(asInt(a[0])));
		def('Int.abs', 1, function(a):Dynamic {
			var v:Int = asInt(a[0]);
			if (v == -2147483647 - 1)
				throw 'el valor absoluto no entra en un int';
			return v < 0 ? -v : v;
		});
		def('Int.sign', 1, a -> {
			var v:Int = asInt(a[0]);
			v < 0 ? -1 : (v > 0 ? 1 : 0);
		});
		def('Int.min', 2, a -> {
			var x:Int = asInt(a[0]);
			var y:Int = asInt(a[1]);
			x < y ? x : y;
		});
		def('Int.max', 2, a -> {
			var x:Int = asInt(a[0]);
			var y:Int = asInt(a[1]);
			x > y ? x : y;
		});
		def('Int.clamp', 3, function(a):Dynamic {
			var lo:Int = asInt(a[0]);
			var hi:Int = asInt(a[1]);
			var v:Int = asInt(a[2]);
			if (lo > hi)
				throw 'el mínimo ($lo) es mayor que el máximo ($hi)';
			return v < lo ? lo : (v > hi ? hi : v);
		});
		def('Float.tryParse', 1, a -> parseFloat(asStr(a[0])));
		def('Float.toString', 1, a -> floatString(asFloat(a[0])));
		def('Float.tryToInt', 1, function(a):Dynamic {
			var v:Float = asFloat(a[0]);
			if (Math.isNaN(v) || v <= -2147483649.0 || v >= 2147483648.0)
				return NONE;
			return some(Std.int(v));
		});
		def('Float.abs', 1, a -> FsInterp.float(Math.abs(asFloat(a[0]))));
		def('Float.sign', 1, function(a):Dynamic {
			var v:Float = asFloat(a[0]);
			if (Math.isNaN(v))
				throw 'NaN no tiene signo';
			return v < 0 ? -1 : (v > 0 ? 1 : 0);
		});
		def('Float.min', 2, a -> FsInterp.float(Math.min(asFloat(a[0]), asFloat(a[1]))));
		def('Float.max', 2, a -> FsInterp.float(Math.max(asFloat(a[0]), asFloat(a[1]))));
		def('Float.clamp', 3, function(a):Dynamic {
			var lo:Float = asFloat(a[0]);
			var hi:Float = asFloat(a[1]);
			var v:Float = asFloat(a[2]);
			if (lo > hi)
				throw 'el mínimo ($lo) es mayor que el máximo ($hi)';
			return FsInterp.float(v < lo ? lo : (v > hi ? hi : v));
		});
		def('Float.floor', 1, a -> FsInterp.float(Math.ffloor(asFloat(a[0]))));
		def('Float.ceil', 1, a -> FsInterp.float(Math.fceil(asFloat(a[0]))));
		def('Float.round', 1, a -> FsInterp.float(roundEven(asFloat(a[0]))));
		def('Float.truncate', 1, a -> {
			var v:Float = asFloat(a[0]);
			FsInterp.float(v < 0 ? Math.fceil(v) : Math.ffloor(v));
		});
		def('Float.sqrt', 1, a -> FsInterp.float(Math.sqrt(asFloat(a[0]))));
		def('Float.log', 1, a -> FsInterp.float(Math.log(asFloat(a[0]))));
		def('Float.log10', 1, a -> FsInterp.float(log10(asFloat(a[0]))));
		def('Float.exp', 1, a -> FsInterp.float(Math.exp(asFloat(a[0]))));
		def('Float.sin', 1, a -> FsInterp.float(Math.sin(asFloat(a[0]))));
		def('Float.cos', 1, a -> FsInterp.float(Math.cos(asFloat(a[0]))));
		def('Float.tan', 1, a -> FsInterp.float(Math.tan(asFloat(a[0]))));
		def('Float.asin', 1, a -> FsInterp.float(Math.asin(asFloat(a[0]))));
		def('Float.acos', 1, a -> FsInterp.float(Math.acos(asFloat(a[0]))));
		def('Float.atan', 1, a -> FsInterp.float(Math.atan(asFloat(a[0]))));
		def('Float.pow', 2, a -> FsInterp.float(Math.pow(asFloat(a[0]), asFloat(a[1]))));
		def('Float.atan2', 2, a -> FsInterp.float(Math.atan2(asFloat(a[0]), asFloat(a[1]))));
		def('Float.isNaN', 1, a -> Math.isNaN(asFloat(a[0])));
		def('Float.isInfinity', 1, a -> {
			var v:Float = asFloat(a[0]);
			!Math.isNaN(v) && !Math.isFinite(v);
		});
		def('Float.isFinite', 1, a -> Math.isFinite(asFloat(a[0])));
		base.set('Float.pi', FsInterp.float(Math.PI));
		def('Bool.tryParse', 1, function(a):Dynamic {
			var text:String = StringTools.trim(asStr(a[0])).toLowerCase();
			return text == 'true' ? some(true) : (text == 'false' ? some(false) : NONE);
		});
		def('Bool.toString', 1, a -> asBool(a[0]) ? 'true' : 'false');

		// ---------- String ----------
		def('String.replace', 3, a -> {
			var old:String = asStr(a[0]);
			var by:String = asStr(a[1]);
			var source:String = asStr(a[2]);
			old.length == 0 ? source : StringTools.replace(source, old, by);
		});
		def('String.indexOf', 2, function(a):Dynamic {
			var at:Int = asStr(a[1]).indexOf(asStr(a[0]));
			return at >= 0 ? some(at) : NONE;
		});
		def('String.toLower', 1, a -> asStr(a[0]).toLowerCase());
		def('String.toUpper', 1, a -> asStr(a[0]).toUpperCase());
		def('String.substring', 3, function(a):Dynamic {
			var start:Int = asInt(a[0]);
			var length:Int = asInt(a[1]);
			var source:String = asStr(a[2]);
			if (start < 0 || length < 0 || start > source.length || start + length > source.length)
				return NONE;
			return some(source.substr(start, length));
		});
		def('String.concat', 2, a -> {
			var sep:String = asStr(a[0]);
			[for (item in asList(a[1])) asStr(item)].join(sep);
		});
		def('String.split', 2, a -> {
			var sep:String = asStr(a[0]);
			var source:String = asStr(a[1]);
			list(sep.length == 0 ? [source] : cast source.split(sep));
		});
		def('String.endsWith', 2, a -> StringTools.endsWith(asStr(a[1]), asStr(a[0])));
		def('String.startsWith', 2, a -> StringTools.startsWith(asStr(a[1]), asStr(a[0])));
		def('String.contains', 2, a -> asStr(a[1]).indexOf(asStr(a[0])) >= 0);
		def('String.length', 1, a -> asStr(a[0]).length);
		def('String.isEmpty', 1, a -> asStr(a[0]).length == 0);
		def('String.isWhiteSpace', 1, a -> trimText(asStr(a[0]), true, false).length == 0);
		def('String.trim', 1, a -> trimText(asStr(a[0]), true, true));
		def('String.trimStart', 1, a -> trimText(asStr(a[0]), true, false));
		def('String.trimEnd', 1, a -> trimText(asStr(a[0]), false, true));
		def('String.splitLines', 1, a -> {
			var text:String = StringTools.replace(StringTools.replace(asStr(a[0]), '\r\n', '\n'), '\r', '\n');
			list(cast text.split('\n'));
		});
		def('String.padLeft', 2, a -> {
			var n:Int = asCount(a[0]);
			var s:String = asStr(a[1]);
			s.length >= n ? s : StringTools.lpad(s, ' ', n);
		});
		def('String.padRight', 2, a -> {
			var n:Int = asCount(a[0]);
			var s:String = asStr(a[1]);
			s.length >= n ? s : StringTools.rpad(s, ' ', n);
		});
		def('String.repeat', 2, a -> {
			var n:Int = asCount(a[0]);
			var s:String = asStr(a[1]);
			var buf = new StringBuf();
			for (_ in 0...n)
				buf.add(s);
			buf.toString();
		});
		def('String.compare', 2, a -> compareStrings(asStr(a[0]), asStr(a[1])));

		// ---------- List ----------
		base.set('List.empty', FsList.NIL);
		def('List.map', 2, a -> list([for (x in asList(a[1])) call(a[0], x)]));
		def('List.mapi', 2, a -> {
			var i:Int = 0;
			list([for (x in asList(a[1])) call2(a[0], i++, x)]);
		});
		def('List.iter', 2, a -> {
			for (x in asList(a[1]))
				call(a[0], x);
			UNIT;
		});
		def('List.choose', 2, function(a):Dynamic {
			var out:Array<Dynamic> = [];
			for (x in asList(a[1]))
			{
				var r:Dynamic = call(a[0], x);
				if (!Std.isOfType(r, FsOption))
					throw 'la función tiene que devolver un option';
				if ((r : FsOption).isSome)
					out.push((r : FsOption).value);
			}
			return list(out);
		});
		def('List.collect', 2, function(a):Dynamic {
			var out:Array<Dynamic> = [];
			for (x in asList(a[1]))
				for (y in asList(call(a[0], x)))
					out.push(y);
			return list(out);
		});
		def('List.exists', 2, function(a):Dynamic {
			for (x in asList(a[1]))
				if (test(a[0], x))
					return true;
			return false;
		});
		def('List.forall', 2, function(a):Dynamic {
			for (x in asList(a[1]))
				if (!test(a[0], x))
					return false;
			return true;
		});
		def('List.contains', 2, function(a):Dynamic {
			// como en FScript: solo valores simples (para lo demás, List.exists)
			var needle:Dynamic = a[0];
			for (x in asList(a[1]))
				if ((Std.isOfType(x, FsUnit) || FsInterp.isNumber(x) || FsInterp.isBool(x) || Std.isOfType(x, String)) && equals(x, needle))
					return true;
			return false;
		});
		def('List.rev', 1, function(a):Dynamic {
			var out:FsList = FsList.NIL;
			for (x in asList(a[0]))
				out = FsList.cons(x, out);
			return out;
		});
		def('List.distinct', 1, function(a):Dynamic {
			var out:Array<Dynamic> = [];
			for (x in asList(a[0]))
			{
				var seen:Bool = false;
				for (y in out)
					if (equals(x, y))
					{
						seen = true;
						break;
					}
				if (!seen)
					out.push(x);
			}
			return list(out);
		});
		def('List.fold', 3, function(a):Dynamic {
			var state:Dynamic = a[1];
			for (x in asList(a[2]))
				state = call2(a[0], state, x);
			return state;
		});
		def('List.scan', 3, function(a):Dynamic {
			var state:Dynamic = a[1];
			var out:Array<Dynamic> = [state];
			for (x in asList(a[2]))
				out.push(state = call2(a[0], state, x));
			return list(out);
		});
		def('List.filter', 2, a -> list([for (x in asList(a[1])) if (test(a[0], x)) x]));
		def('List.length', 1, a -> asList(a[0]).length);
		def('List.isEmpty', 1, a -> asList(a[0]).length == 0);
		def('List.tryFind', 2, function(a):Dynamic {
			for (x in asList(a[1]))
				if (test(a[0], x))
					return some(x);
			return NONE;
		});
		def('List.tryGet', 2, function(a):Dynamic {
			var i:Int = 0;
			for (x in asList(a[1]))
			{
				if (test(a[0], x))
					return some(i);
				i++;
			}
			return NONE;
		});
		def('List.tryItem', 2, function(a):Dynamic {
			var index:Int = asInt(a[0]);
			var l:FsList = asList(a[1]);
			if (index < 0 || index >= l.length)
				return NONE;
			while (index-- > 0)
				l = l.tail;
			return some(l.head);
		});
		def('List.tryHead', 1, a -> {
			var l:FsList = asList(a[0]);
			l.length > 0 ? some(l.head) : NONE;
		});
		def('List.tail', 1, function(a):Dynamic {
			var l:FsList = asList(a[0]);
			if (l.length == 0)
				throw 'la lista está vacía';
			return l.tail;
		});
		def('List.append', 2, a -> {
			var right:FsList = asList(a[1]);
			var out:FsList = right;
			var items:Array<Dynamic> = asList(a[0]).toArray();
			var i:Int = items.length - 1;
			while (i >= 0)
				out = FsList.cons(items[i--], out);
			out;
		});
		def('List.indexed', 1, a -> {
			var i:Int = 0;
			list([for (x in asList(a[0])) pair(i++, x)]);
		});
		def('List.init', 2, a -> {
			var n:Int = asCount(a[0]);
			list([for (i in 0...n) call(a[1], i)]);
		});
		def('List.take', 2, function(a):Dynamic {
			var n:Int = asCount(a[0]);
			var items:Array<Dynamic> = asList(a[1]).toArray();
			if (n > items.length)
				throw 'pide $n y la lista tiene ${items.length}';
			return list(items.slice(0, n));
		});
		def('List.skip', 2, function(a):Dynamic {
			var n:Int = asCount(a[0]);
			var l:FsList = asList(a[1]);
			if (n > l.length)
				throw 'pide $n y la lista tiene ${l.length}';
			while (n-- > 0)
				l = l.tail;
			return l;
		});
		def('List.takeWhile', 2, function(a):Dynamic {
			var out:Array<Dynamic> = [];
			for (x in asList(a[1]))
			{
				if (!test(a[0], x))
					break;
				out.push(x);
			}
			return list(out);
		});
		def('List.skipWhile', 2, function(a):Dynamic {
			var l:FsList = asList(a[1]);
			while (l.length > 0 && test(a[0], l.head))
				l = l.tail;
			return l;
		});
		def('List.partition', 2, function(a):Dynamic {
			var yes:Array<Dynamic> = [];
			var no:Array<Dynamic> = [];
			for (x in asList(a[1]))
				(test(a[0], x) ? yes : no).push(x);
			return pair(list(yes), list(no));
		});
		def('List.zip', 2, function(a):Dynamic {
			var x:Array<Dynamic> = asList(a[0]).toArray();
			var y:Array<Dynamic> = asList(a[1]).toArray();
			if (x.length != y.length)
				throw 'las listas tienen distinto largo (${x.length} y ${y.length})';
			return list([for (i in 0...x.length) pair(x[i], y[i])]);
		});
		def('List.unzip', 1, function(a):Dynamic {
			var left:Array<Dynamic> = [];
			var right:Array<Dynamic> = [];
			for (p in asList(a[0]))
			{
				if (!Std.isOfType(p, FsTuple) || (p : FsTuple).items.length != 2)
					throw 'necesita una lista de pares';
				left.push((p : FsTuple).items[0]);
				right.push((p : FsTuple).items[1]);
			}
			return pair(list(left), list(right));
		});
		def('List.chunkBySize', 2, function(a):Dynamic {
			var size:Int = asInt(a[0]);
			if (size <= 0)
				throw 'el tamaño tiene que ser 1 o más';
			var items:Array<Dynamic> = asList(a[1]).toArray();
			var out:Array<Dynamic> = [];
			var i:Int = 0;
			while (i < items.length)
			{
				out.push(list(items.slice(i, i + size)));
				i += size;
			}
			return list(out);
		});
		def('List.sortWith', 2, a -> list(stableSort(asList(a[1]).toArray(), function(x, y) {
			var r:Dynamic = call2(a[0], x, y);
			if (!FsInterp.isInt(r))
				throw 'la función de comparar tiene que devolver un int';
			return (r : Int) < 0 ? -1 : ((r : Int) > 0 ? 1 : 0);
		})));
		def('List.sortBy', 2, function(a):Dynamic {
			var keyed:Array<Dynamic> = [];
			for (x in asList(a[1]))
			{
				var key:Dynamic = call(a[0], x);
				if (!(FsInterp.isNumber(key) || FsInterp.isBool(key) || Std.isOfType(key, String) || Std.isOfType(key, FsUnit)))
					throw 'la clave tiene que ser un número, string o bool (para lo demás usa List.sortWith)';
				keyed.push(pair(key, x));
			}
			var sorted:Array<Dynamic> = stableSort(keyed, (p, q) -> compare((p : FsTuple).items[0], (q : FsTuple).items[0]));
			return list([for (p in sorted) (p : FsTuple).items[1]]);
		});
		function groups(f:Dynamic, values:Dynamic):Array<{key:Dynamic, items:Array<Dynamic>}>
		{
			var out:Array<{key:Dynamic, items:Array<Dynamic>}> = [];
			for (x in asList(values))
			{
				var key:Dynamic = call(f, x);
				var found:Bool = false;
				for (g in out)
					if (equals(g.key, key))
					{
						g.items.push(x);
						found = true;
						break;
					}
				if (!found)
					out.push({key: key, items: [x]});
			}
			return out;
		}
		def('List.distinctBy', 2, a -> list([for (g in groups(a[0], a[1])) g.items[0]]));
		def('List.groupBy', 2, a -> list([for (g in groups(a[0], a[1])) pair(g.key, list(g.items))]));
		def('List.countBy', 2, a -> list([for (g in groups(a[0], a[1])) pair(g.key, g.items.length)]));

		// ---------- Option ----------
		def('Option.defaultValue', 2, a -> {
			var o:FsOption = asOption(a[1]);
			o.isSome ? o.value : a[0];
		});
		def('Option.defaultWith', 2, a -> {
			var o:FsOption = asOption(a[1]);
			o.isSome ? o.value : call(a[0], UNIT);
		});
		def('Option.isNone', 1, a -> !asOption(a[0]).isSome);
		def('Option.isSome', 1, a -> asOption(a[0]).isSome);
		def('Option.map', 2, a -> {
			var o:FsOption = asOption(a[1]);
			o.isSome ? some(call(a[0], o.value)) : NONE;
		});
		def('Option.bind', 2, function(a):Dynamic {
			var o:FsOption = asOption(a[1]);
			return o.isSome ? asOption(call(a[0], o.value)) : NONE;
		});
		def('Option.flatten', 1, function(a):Dynamic {
			var o:FsOption = asOption(a[0]);
			return o.isSome ? asOption(o.value) : NONE;
		});
		def('Option.filter', 2, a -> {
			var o:FsOption = asOption(a[1]);
			o.isSome && test(a[0], o.value) ? o : NONE;
		});
		def('Option.orElse', 2, a -> {
			var o:FsOption = asOption(a[1]);
			o.isSome ? o : asOption(a[0]);
		});
		def('Option.orElseWith', 2, a -> {
			var o:FsOption = asOption(a[1]);
			o.isSome ? o : asOption(call(a[0], UNIT));
		});
		def('Option.map2', 3, a -> {
			var x:FsOption = asOption(a[1]);
			var y:FsOption = asOption(a[2]);
			x.isSome && y.isSome ? some(call2(a[0], x.value, y.value)) : NONE;
		});
		def('Option.toList', 1, a -> {
			var o:FsOption = asOption(a[0]);
			o.isSome ? FsList.cons(o.value, FsList.NIL) : FsList.NIL;
		});

		// ---------- Map ----------
		base.set('Map.empty', FsMap.EMPTY);
		def('Map.tryGet', 2, a -> {
			var m:FsMap = asMap(a[1]);
			var at:Int = m.find(asKey(a[0]));
			at >= 0 ? some(m.values[at]) : NONE;
		});
		def('Map.containsKey', 2, a -> asMap(a[1]).has(asKey(a[0])));
		def('Map.add', 3, a -> asMap(a[2]).set(asKey(a[0]), a[1]));
		def('Map.remove', 2, a -> asMap(a[1]).remove(asKey(a[0])));
		def('Map.ofList', 1, function(a):Dynamic {
			var m:FsMap = FsMap.EMPTY;
			for (p in asList(a[0]))
			{
				if (!Std.isOfType(p, FsTuple) || (p : FsTuple).items.length != 2)
					throw 'necesita una lista de pares (clave, valor)';
				m = m.set(asKey((p : FsTuple).items[0]), (p : FsTuple).items[1]);
			}
			return m;
		});
		def('Map.fold', 3, function(a):Dynamic {
			var m:FsMap = asMap(a[2]);
			var state:Dynamic = a[1];
			for (i in 0...m.length)
				state = interp.apply(call2(a[0], state, m.keys[i]), m.values[i], 0);
			return state;
		});
		def('Map.count', 1, a -> asMap(a[0]).length);
		def('Map.filter', 2, function(a):Dynamic {
			var m:FsMap = asMap(a[1]);
			var keys:Array<Dynamic> = [];
			var values:Array<Dynamic> = [];
			for (i in 0...m.length)
				if (test2(a[0], m.keys[i], m.values[i]))
				{
					keys.push(m.keys[i]);
					values.push(m.values[i]);
				}
			return new FsMap(keys, values);
		});
		def('Map.choose', 2, function(a):Dynamic {
			var m:FsMap = asMap(a[1]);
			var keys:Array<Dynamic> = [];
			var values:Array<Dynamic> = [];
			for (i in 0...m.length)
			{
				var r:FsOption = asOption(call2(a[0], m.keys[i], m.values[i]));
				if (r.isSome)
				{
					keys.push(m.keys[i]);
					values.push(r.value);
				}
			}
			return new FsMap(keys, values);
		});
		def('Map.map', 2, a -> {
			var m:FsMap = asMap(a[1]);
			new FsMap(m.keys, [for (v in m.values) call(a[0], v)]);
		});
		def('Map.iter', 2, a -> {
			var m:FsMap = asMap(a[1]);
			for (i in 0...m.length)
				call2(a[0], m.keys[i], m.values[i]);
			UNIT;
		});
		def('Map.keys', 1, a -> list(asMap(a[0]).keys.copy()));
		def('Map.values', 1, a -> list(asMap(a[0]).values.copy()));
		def('Map.toList', 1, a -> {
			var m:FsMap = asMap(a[0]);
			list([for (i in 0...m.length) pair(m.keys[i], m.values[i])]);
		});
		def('Map.exists', 2, function(a):Dynamic {
			var m:FsMap = asMap(a[1]);
			for (i in 0...m.length)
				if (test2(a[0], m.keys[i], m.values[i]))
					return true;
			return false;
		});
		def('Map.forall', 2, function(a):Dynamic {
			var m:FsMap = asMap(a[1]);
			for (i in 0...m.length)
				if (!test2(a[0], m.keys[i], m.values[i]))
					return false;
			return true;
		});
		def('Map.update', 3, function(a):Dynamic {
			var key:Dynamic = asKey(a[0]);
			var m:FsMap = asMap(a[2]);
			var at:Int = m.find(key);
			var next:FsOption = asOption(call(a[1], at >= 0 ? some(m.values[at]) : NONE));
			return next.isSome ? m.set(key, next.value) : m.remove(key);
		});
		def('Map.mergeWith', 3, function(a):Dynamic {
			var result:FsMap = asMap(a[1]);
			var right:FsMap = asMap(a[2]);
			for (i in 0...right.length)
			{
				var at:Int = result.find(right.keys[i]);
				var value:Dynamic = at >= 0 ? interp.apply(call2(a[0], right.keys[i], result.values[at]), right.values[i], 0) : right.values[i];
				result = result.set(right.keys[i], value);
			}
			return result;
		});

		installPure(interp, def);

		// ---------- Ref ----------
		def('Ref.create', 1, a -> new FsRef(a[0]));
		def('Ref.get', 1, function(a):Dynamic {
			if (!Std.isOfType(a[0], FsRef))
				throw 'necesita un Ref (de Ref.create)';
			return (a[0] : FsRef).value;
		});
		def('Ref.set', 2, function(a):Dynamic {
			if (!Std.isOfType(a[1], FsRef))
				throw 'necesita un Ref (de Ref.create)';
			(a[1] : FsRef).value = a[0];
			return UNIT;
		});

		// ---------- Task y Mailbox (en el momento) ----------
		function task(v:Dynamic):FsTask
		{
			if (!Std.isOfType(v, FsTask))
				throw 'necesita una tarea, y recibió ${describe(v)}';
			return v;
		}
		def('Task.spawn', 1, a -> new FsTask(call(a[0], UNIT)));
		def('Task.await', 1, a -> task(a[0]).value);
		def('Task.fromResult', 1, a -> new FsTask(a[0]));
		def('Task.delay', 1, a -> {
			asInt(a[0]);
			interp.warnOnce('Task.delay', 'Task.delay no espera en SKEngine (lo trabaría): para esperar usa timer o los callbacks del juego');
			new FsTask(UNIT);
		});
		def('Task.continueWith', 2, a -> new FsTask(call(a[0], task(a[1]).value)));
		def('Task.whenAll', 2, a -> new FsTask(call(a[0], list([for (t in asList(a[1])) task(t).value]))));
		def('Task.whenAny', 2, function(a):Dynamic {
			var tasks:FsList = asList(a[1]);
			if (tasks.length == 0)
				throw 'necesita al menos una tarea';
			return new FsTask(call(a[0], task(tasks.head).value));
		});
		def('Task.awaitAll', 1, a -> list([for (t in asList(a[0])) task(t).value]));
		function mailbox(v:Dynamic):FsMailbox
		{
			if (!Std.isOfType(v, FsMailbox))
				throw 'necesita un mailbox (de Mailbox.start)';
			return v;
		}
		def('Mailbox.start', 3, a -> {
			asInt(a[0]);
			new FsMailbox(a[1], a[2]);
		});
		def('Mailbox.post', 2, function(a):Dynamic {
			var box:FsMailbox = mailbox(a[1]);
			if (box.finished)
				throw 'el mailbox ya terminó (Mailbox.finish)';
			box.state = call2(box.handler, box.state, a[0]);
			return UNIT;
		});
		def('Mailbox.finish', 1, a -> {
			var box:FsMailbox = mailbox(a[0]);
			box.finished = true;
			box.state;
		});

		// ---------- Console ----------
		def('Console.writeLine', 1, a -> {
			interp.print(Std.isOfType(a[0], String) ? a[0] : show(a[0]));
			UNIT;
		});
		def('Console.readLine', 1, a -> {
			interp.warnOnce('Console.readLine', 'Console.readLine no puede esperar que escribas en el juego: devuelve None');
			NONE;
		});

		// ---------- Json, Regex, Hash, Guid ----------
		def('Json.serialize', 1, function(a):Dynamic {
			var buf = new StringBuf();
			return writeJson(a[0], buf) ? some(buf.toString()) : NONE;
		});
		var deserialize:Array<Dynamic>->Dynamic = null;
		deserialize = function(a:Array<Dynamic>):Dynamic {
			// Json.deserialize (typeof Tipo) texto también sirve: el tipo no se usa
			if (Std.isOfType(a[0], FsTypeToken))
				return new FsNative('Json.deserialize', 1, deserialize, []);
			var text:String = asStr(a[0]);
			try
			{
				return some(fromJson(haxe.Json.parse(text)));
			}
			catch (e:Dynamic)
				return NONE;
		};
		def('Json.deserialize', 1, deserialize);
		def('Regex.matchGroups', 2, function(a):Dynamic {
			var pattern:String = asStr(a[0]);
			var input:String = asStr(a[1]);
			try
			{
				var re = new EReg(pattern, '');
				if (!re.match(input))
					return NONE;
				// los grupos 1, 2... (EReg no dice cuántos hay: hasta que falle)
				var groups:Array<Dynamic> = [];
				var i:Int = 1;
				var more:Bool = true;
				while (more && i < 100)
				{
					var g:String = null;
					try
						g = re.matched(i)
					catch (e:Dynamic)
						more = false;
					if (more)
					{
						groups.push(g == null ? '' : g);
						i++;
					}
				}
				return some(list(groups));
			}
			catch (e:Dynamic)
				return NONE;
		});
		def('Hash.md5', 1, a -> some(haxe.crypto.Md5.encode(asStr(a[0]))));
		def('Hash.sha256', 1, a -> some(haxe.crypto.Sha256.encode(asStr(a[0]))));
		def('Guid.new', 1, a -> {
			var hex:String = '0123456789abcdef';
			var out = new StringBuf();
			for (i in 0...36)
			{
				if (i == 8 || i == 13 || i == 18 || i == 23)
					out.add('-');
				else if (i == 14)
					out.add('4');
				else if (i == 19)
					out.add(hex.charAt(8 + Std.random(4)));
				else
					out.add(hex.charAt(Std.random(16)));
			}
			some(out.toString());
		});
	}

	// ---------- Path, Glob, SemVer y Encoding (funciones puras, como en SupportLibrary.fs) ----------

	static function isWhite(c:Int):Bool
	{
		return (c >= 0x09 && c <= 0x0D) || c == 0x20 || c == 0x85 || c == 0xA0 || c == 0x1680 || (c >= 0x2000 && c <= 0x200A) || c == 0x2028
			|| c == 0x2029 || c == 0x202F || c == 0x205F || c == 0x3000;
	}

	static function trimText(text:String, left:Bool, right:Bool):String
	{
		var start:Int = 0;
		var finish:Int = text.length;
		if (left)
			while (start < finish && isWhite(text.charCodeAt(start)))
				start++;
		if (right)
			while (finish > start && isWhite(text.charCodeAt(finish - 1)))
				finish--;
		return text.substring(start, finish);
	}

	public static function normalizePath(path:String):String
	{
		var absolute:Bool = StringTools.startsWith(path, '/');
		var acc:Array<String> = [];
		for (part in path.split('/'))
		{
			if (part == '' || part == '.')
				continue;
			if (part == '..' && acc.length > 0 && acc[acc.length - 1] != '..')
			{
				acc.pop();
				continue;
			}
			if (part == '..' && absolute)
				continue;
			acc.push(part);
		}
		var text:String = acc.join('/');
		return absolute ? '/' + text : (text == '' ? '.' : text);
	}

	static function fileName(path:String):String
	{
		var p:String = path;
		while (StringTools.endsWith(p, '/'))
			p = p.substr(0, p.length - 1);
		return p.substr(p.lastIndexOf('/') + 1);
	}

	static function relativePath(basis:String, target:String):FsOption
	{
		var b:String = normalizePath(basis);
		var t:String = normalizePath(target);
		if (StringTools.startsWith(b, '/') != StringTools.startsWith(t, '/'))
			return FsOption.NONE;
		var parts = (path:String) -> [for (p in path.split('/')) if (p != '' && p != '.') p];
		var left:Array<String> = parts(b);
		var right:Array<String> = parts(t);
		while (left.length > 0 && right.length > 0 && left[0] == right[0])
		{
			left.shift();
			right.shift();
		}
		// un ".." que queda en la base no dice cuál es la carpeta de arriba
		if (left.contains('..'))
			return FsOption.NONE;
		return FsOption.some(normalizePath([for (_ in left) '..'].concat(right).join('/')));
	}

	static function segmentMatch(pattern:String, text:String):Bool
	{
		var previous:Array<Bool> = [for (i in 0...text.length + 1) i == 0];
		for (ti in 0...pattern.length)
		{
			var token:Int = pattern.charCodeAt(ti);
			var current:Array<Bool> = [for (_ in 0...text.length + 1) false];
			if (token == '*'.code)
				current[0] = previous[0];
			for (index in 1...text.length + 1)
				current[index] = token == '*'.code ? (previous[index] || current[index - 1]) : (previous[index - 1]
					&& (token == '?'.code || token == text.charCodeAt(index - 1)));
			previous = current;
		}
		return previous[text.length];
	}

	static function globMatch(pattern:String, path:String):Bool
	{
		var tokens:Array<String> = pattern.split('/');
		var parts:Array<String> = path.split('/');
		for (token in tokens)
			if (token.indexOf('**') >= 0 && token != '**')
				throw 'en un glob, ** tiene que ser una parte entera de la ruta (como a/**/b)';
		var previous:Array<Bool> = [for (i in 0...parts.length + 1) i == 0];
		for (token in tokens)
		{
			var current:Array<Bool> = [for (_ in 0...parts.length + 1) false];
			if (token == '**')
				current[0] = previous[0];
			for (index in 1...parts.length + 1)
				current[index] = token == '**' ? (previous[index] || (current[index - 1] && parts[index - 1] != '')) : (previous[index - 1]
					&& segmentMatch(token, parts[index - 1]));
			previous = current;
		}
		return previous[parts.length];
	}

	static function digits(text:String):Bool
	{
		if (text.length == 0)
			return false;
		for (i in 0...text.length)
		{
			var c:Int = text.charCodeAt(i);
			if (c < '0'.code || c > '9'.code)
				return false;
		}
		return true;
	}

	static function numericIdentifier(text:String):Bool
		return digits(text) && (text == '0' || !StringTools.startsWith(text, '0'));

	static function validIdentifiers(allowLeadingZeros:Bool, text:String):Bool
	{
		for (part in text.split('.'))
		{
			if (part.length == 0)
				return false;
			for (i in 0...part.length)
			{
				var c:Int = part.charCodeAt(i);
				if (!((c >= '0'.code && c <= '9'.code) || (c >= 'a'.code && c <= 'z'.code) || (c >= 'A'.code && c <= 'Z'.code) || c == '-'.code))
					return false;
			}
			if (!allowLeadingZeros && digits(part) && !numericIdentifier(part))
				return false;
		}
		return true;
	}

	/** [mayor, menor, parche, prerelease, build], o null si no es una versión. */
	static function parseVersion(text:String):Array<String>
	{
		function splitOnce(sep:String, value:String):Array<String>
		{
			var at:Int = value.indexOf(sep);
			return at < 0 ? [value, ''] : [value.substr(0, at), value.substr(at + 1)];
		}
		var a:Array<String> = splitOnce('+', text);
		var b:Array<String> = splitOnce('-', a[0]);
		var numbers:Array<String> = b[0].split('.');
		if (numbers.length != 3 || !numericIdentifier(numbers[0]) || !numericIdentifier(numbers[1]) || !numericIdentifier(numbers[2]))
			return null;
		if ((text.indexOf('+') >= 0 && !validIdentifiers(true, a[1])) || (a[0].indexOf('-') >= 0 && !validIdentifiers(false, b[1])))
			return null;
		return [numbers[0], numbers[1], numbers[2], b[1], a[1]];
	}

	static function compareVersions(left:Array<String>, right:Array<String>):Int
	{
		var ordinal = (x:String, y:String) -> compareStrings(x, y);
		var number = (x:String, y:String) -> x.length == y.length ? ordinal(x, y) : (x.length < y.length ? -1 : 1);
		function parts(cmp:(String, String) -> Int, l:Array<String>, r:Array<String>):Int
		{
			var i:Int = 0;
			while (true)
			{
				if (i >= l.length && i >= r.length)
					return 0;
				if (i >= l.length)
					return -1;
				if (i >= r.length)
					return 1;
				var c:Int = cmp(l[i], r[i]);
				if (c != 0)
					return c;
				i++;
			}
		}
		var core:Int = parts(number, left.slice(0, 3), right.slice(0, 3));
		if (core != 0)
			return core;
		if (left[3] == right[3])
			return 0;
		if (left[3] == '')
			return 1;
		if (right[3] == '')
			return -1;
		return parts(function(x, y) {
			var dx:Bool = digits(x);
			var dy:Bool = digits(y);
			return dx && dy ? number(x, y) : (dx ? -1 : (dy ? 1 : ordinal(x, y)));
		}, left[3].split('.'), right[3].split('.'));
	}

	static var VERSION_FIELDS:Array<String> = ['Major', 'Minor', 'Patch', 'PreRelease', 'Build'];

	static function bytesOf(v:Dynamic):haxe.io.Bytes
	{
		var items:Array<Dynamic> = asList(v).toArray();
		var bytes:haxe.io.Bytes = haxe.io.Bytes.alloc(items.length);
		for (i in 0...items.length)
		{
			var b:Dynamic = items[i];
			if (!FsInterp.isInt(b) || (b : Int) < 0 || (b : Int) > 255)
				return null;
			bytes.set(i, b);
		}
		return bytes;
	}

	static function byteList(bytes:haxe.io.Bytes):FsList
		return FsList.fromArray([for (i in 0...bytes.length) bytes.get(i)]);

	/** Si el string no tiene surrogates sueltos (para pasarlo a UTF-8 sin perder nada). */
	static function wellFormed(text:String):Bool
	{
		var i:Int = 0;
		while (i < text.length)
		{
			var c:Int = text.charCodeAt(i);
			if (c >= 0xD800 && c <= 0xDBFF)
			{
				var d:Null<Int> = text.charCodeAt(i + 1);
				if (d == null || d < 0xDC00 || d > 0xDFFF)
					return false;
				i++;
			}
			else if (c >= 0xDC00 && c <= 0xDFFF)
				return false;
			i++;
		}
		return true;
	}

	/** Si los bytes son UTF-8 correcto. */
	static function validUtf8(bytes:haxe.io.Bytes):Bool
	{
		var i:Int = 0;
		var n:Int = bytes.length;
		while (i < n)
		{
			var c:Int = bytes.get(i);
			var extra:Int;
			var min:Int;
			if (c < 0x80)
			{
				i++;
				continue;
			}
			else if (c >= 0xC2 && c <= 0xDF)
			{
				extra = 1;
				min = 0x80;
			}
			else if (c >= 0xE0 && c <= 0xEF)
			{
				extra = 2;
				min = 0x800;
			}
			else if (c >= 0xF0 && c <= 0xF4)
			{
				extra = 3;
				min = 0x10000;
			}
			else
				return false;
			var code:Int = c & (0x3F >> extra);
			for (k in 1...extra + 1)
			{
				if (i + k >= n)
					return false;
				var d:Int = bytes.get(i + k);
				if (d & 0xC0 != 0x80)
					return false;
				code = (code << 6) | (d & 0x3F);
			}
			if (code < min || code > 0x10FFFF || (code >= 0xD800 && code <= 0xDFFF))
				return false;
			i += extra + 1;
		}
		return true;
	}

	static function hexOf(bytes:haxe.io.Bytes):String
		return bytes.toHex().toLowerCase();

	static function installPure(interp:FsInterp, def:(String, Int, Array<Dynamic>->Dynamic) -> Void):Void
	{
		var NONE:FsOption = FsOption.NONE;
		def('Path.normalize', 1, a -> normalizePath(asStr(a[0])));
		def('Path.isAbsolute', 1, a -> StringTools.startsWith(asStr(a[0]), '/'));
		def('Path.combine', 2, a -> {
			var left:String = asStr(a[0]);
			var right:String = asStr(a[1]);
			normalizePath(StringTools.startsWith(right, '/') ? right : (left == '' ? right : left + '/' + right));
		});
		def('Path.fileName', 1, a -> fileName(asStr(a[0])));
		def('Path.extension', 1, function(a):Dynamic {
			var name:String = fileName(asStr(a[0]));
			var dot:Int = name.lastIndexOf('.');
			return dot <= 0 || dot == name.length - 1 ? NONE : FsOption.some(name.substr(dot));
		});
		def('Path.fileNameWithoutExtension', 1, a -> {
			var name:String = fileName(asStr(a[0]));
			var dot:Int = name.lastIndexOf('.');
			dot <= 0 ? name : name.substr(0, dot);
		});
		def('Path.parent', 1, function(a):Dynamic {
			var normalized:String = normalizePath(asStr(a[0]));
			var slash:Int = normalized.lastIndexOf('/');
			if (normalized == '/' || normalized == '.')
				return NONE;
			if (slash < 0)
				return FsOption.some('.');
			return FsOption.some(slash == 0 ? '/' : normalized.substr(0, slash));
		});
		def('Path.relative', 2, a -> relativePath(asStr(a[0]), asStr(a[1])));
		def('Glob.isMatch', 2, a -> globMatch(asStr(a[0]), asStr(a[1])));
		def('Glob.filter', 2, function(a):Dynamic {
			var pattern:String = asStr(a[0]);
			globMatch(pattern, '');
			return FsList.fromArray([for (p in asList(a[1])) if (Std.isOfType(p, String) && globMatch(pattern, p)) p]);
		});
		def('SemVer.tryParse', 1, function(a):Dynamic {
			var parts:Array<String> = parseVersion(asStr(a[0]));
			return parts == null ? NONE : FsOption.some(FsRecord.make(VERSION_FIELDS, cast parts));
		});
		def('SemVer.format', 1, function(a):Dynamic {
			if (!Std.isOfType(a[0], FsRecord))
				throw 'necesita un record de versión (Major, Minor, Patch, PreRelease, Build)';
			var r:FsRecord = a[0];
			var parts:Array<String> = [];
			for (f in VERSION_FIELDS)
			{
				var at:Int = r.indexOf(f);
				if (at < 0 || !Std.isOfType(r.values[at], String))
					throw 'la versión no tiene el campo $f';
				parts.push(r.values[at]);
			}
			var text:String = parts.slice(0, 3).join('.') + (parts[3] == '' ? '' : '-' + parts[3]) + (parts[4] == '' ? '' : '+' + parts[4]);
			if (parseVersion(text) == null)
				throw 'no es una versión válida: $text';
			return text;
		});
		def('SemVer.compare', 2, function(a):Dynamic {
			var left:Array<String> = parseVersion(asStr(a[0]));
			var right:Array<String> = parseVersion(asStr(a[1]));
			return left == null || right == null ? NONE : FsOption.some(compareVersions(left, right));
		});
		def('Encoding.utf8Encode', 1, function(a):Dynamic {
			var text:String = asStr(a[0]);
			return wellFormed(text) ? FsOption.some(byteList(haxe.io.Bytes.ofString(text))) : NONE;
		});
		def('Encoding.utf8Decode', 1, function(a):Dynamic {
			var bytes:haxe.io.Bytes = bytesOf(a[0]);
			return bytes == null || !validUtf8(bytes) ? NONE : FsOption.some(bytes.getString(0, bytes.length));
		});
		def('Encoding.base64Encode', 1, function(a):Dynamic {
			var bytes:haxe.io.Bytes = bytesOf(a[0]);
			return bytes == null ? NONE : FsOption.some(haxe.crypto.Base64.encode(bytes, true));
		});
		def('Encoding.base64Decode', 1, function(a):Dynamic {
			var text:String = ~/\s/g.replace(asStr(a[0]), '');
			if (text.length % 4 != 0 || !~/^[A-Za-z0-9+\/]*={0,2}$/.match(text))
				return NONE;
			try
				return FsOption.some(byteList(haxe.crypto.Base64.decode(text, true)))
			catch (e:Dynamic)
				return NONE;
		});
		def('Encoding.hexEncode', 1, function(a):Dynamic {
			var bytes:haxe.io.Bytes = bytesOf(a[0]);
			return bytes == null ? NONE : FsOption.some(hexOf(bytes));
		});
		def('Encoding.hexDecode', 1, function(a):Dynamic {
			var text:String = asStr(a[0]);
			if (text.length % 2 != 0 || !~/^[0-9A-Fa-f]*$/.match(text))
				return NONE;
			return FsOption.some(FsList.fromArray([for (i in 0...Std.int(text.length / 2)) Std.parseInt('0x' + text.substr(i * 2, 2))]));
		});
		def('Encoding.uriEncode', 1, function(a):Dynamic {
			var text:String = asStr(a[0]);
			if (!wellFormed(text))
				return NONE;
			var bytes:haxe.io.Bytes = haxe.io.Bytes.ofString(text);
			var out = new StringBuf();
			for (i in 0...bytes.length)
			{
				var c:Int = bytes.get(i);
				if ((c >= 'A'.code && c <= 'Z'.code) || (c >= 'a'.code && c <= 'z'.code) || (c >= '0'.code && c <= '9'.code) || c == '-'.code
					|| c == '_'.code || c == '.'.code || c == '~'.code)
					out.addChar(c);
				else
					out.add('%' + StringTools.hex(c, 2));
			}
			return FsOption.some(out.toString());
		});
		def('Encoding.uriDecode', 1, function(a):Dynamic {
			var text:String = asStr(a[0]);
			var src:haxe.io.Bytes = haxe.io.Bytes.ofString(text);
			var out = new haxe.io.BytesBuffer();
			var i:Int = 0;
			while (i < src.length)
			{
				var c:Int = src.get(i);
				if (c == '%'.code && i + 2 < src.length && ~/^[0-9A-Fa-f]{2}$/.match(src.getString(i + 1, 2)))
				{
					out.addByte(Std.parseInt('0x' + src.getString(i + 1, 2)));
					i += 3;
				}
				else
				{
					out.addByte(c);
					i++;
				}
			}
			var bytes:haxe.io.Bytes = out.getBytes();
			return validUtf8(bytes) ? FsOption.some(bytes.getString(0, bytes.length)) : NONE;
		});
		def('Hash.sha256Bytes', 1, function(a):Dynamic {
			var bytes:haxe.io.Bytes = bytesOf(a[0]);
			return bytes == null ? NONE : FsOption.some(hexOf(haxe.crypto.Sha256.make(bytes)));
		});
	}

	static function roundEven(x:Float):Float
	{
		if (!Math.isFinite(x))
			return x;
		var f:Float = Math.ffloor(x);
		var diff:Float = x - f;
		if (diff > 0.5)
			return f + 1;
		if (diff < 0.5)
			return f;
		return f % 2 == 0 ? f : f + 1;
	}

	static function parseInt(text:String):FsOption
	{
		var t:String = StringTools.trim(text);
		if (!~/^[+-]?[0-9]+$/.match(t))
			return FsOption.NONE;
		if (StringTools.startsWith(t, '+'))
			t = t.substr(1);
		var big:Float = Std.parseFloat(t);
		if (big > 2147483647 || big < -2147483648.0)
			return FsOption.NONE;
		return FsOption.some(Std.parseInt(t));
	}

	static function parseFloat(text:String):FsOption
	{
		var t:String = StringTools.trim(text);
		switch (t)
		{
			case 'NaN':
				return FsOption.some(Math.NaN);
			case 'Infinity' | '+Infinity' | '∞':
				return FsOption.some(Math.POSITIVE_INFINITY);
			case '-Infinity' | '-∞':
				return FsOption.some(Math.NEGATIVE_INFINITY);
			default:
		}
		if (!~/^[+-]?([0-9]+(\.[0-9]*)?|\.[0-9]+)([eE][+-]?[0-9]+)?$/.match(t))
			return FsOption.NONE;
		var v:Float = Std.parseFloat(StringTools.startsWith(t, '+') ? t.substr(1) : t);
		return FsOption.some(FsInterp.float(v));
	}

	// ---------- JSON ----------

	static function writeJson(v:Dynamic, buf:StringBuf):Bool
	{
		if (v == null || Std.isOfType(v, FsUnit))
		{
			buf.add('null');
			return true;
		}
		if (FsInterp.isBool(v))
		{
			buf.add((v : Bool) ? 'true' : 'false');
			return true;
		}
		if (FsInterp.isInt(v))
		{
			buf.add(Std.string(v));
			return true;
		}
		if (FsInterp.isFloat(v))
		{
			if (!Math.isFinite(v))
				return false;
			buf.add(floatString(FsInterp.num(v)));
			return true;
		}
		if (Std.isOfType(v, String))
		{
			writeJsonString(v, buf);
			return true;
		}
		if (Std.isOfType(v, FsOption))
			return writeJson((v : FsOption).isSome ? (v : FsOption).value : null, buf);
		var items:Array<Dynamic> = null;
		if (Std.isOfType(v, FsList))
			items = (v : FsList).toArray();
		else if (Std.isOfType(v, FsTuple))
			items = (v : FsTuple).items;
		if (items != null)
		{
			buf.add('[');
			for (i in 0...items.length)
			{
				if (i > 0)
					buf.add(',');
				if (!writeJson(items[i], buf))
					return false;
			}
			buf.add(']');
			return true;
		}
		var keys:Array<String> = null;
		var values:Array<Dynamic> = null;
		if (Std.isOfType(v, FsRecord))
		{
			keys = (v : FsRecord).keys;
			values = (v : FsRecord).values;
		}
		else if (Std.isOfType(v, FsMap))
		{
			var m:FsMap = v;
			keys = [];
			for (k in m.keys)
			{
				if (Std.isOfType(k, FsUnion))
					return false;
				keys.push(show(k));
			}
			values = m.values;
		}
		if (keys != null)
		{
			buf.add('{');
			for (i in 0...keys.length)
			{
				if (i > 0)
					buf.add(',');
				writeJsonString(keys[i], buf);
				buf.add(':');
				if (!writeJson(values[i], buf))
					return false;
			}
			buf.add('}');
			return true;
		}
		return false;
	}

	static function writeJsonString(s:String, buf:StringBuf):Void
	{
		buf.add('"');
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
				case '\r'.code:
					buf.add('\\r');
				case '\t'.code:
					buf.add('\\t');
				default:
					if (c < 32)
						buf.add('\\u' + StringTools.hex(c, 4));
					else
						buf.addChar(c);
			}
		}
		buf.add('"');
	}

	/** Lo de Json.parse como valores de FScript (los objetos como records). */
	static function fromJson(v:Dynamic):Dynamic
	{
		if (v == null)
			return FsOption.NONE;
		if (FsInterp.isBool(v) || FsInterp.isNumber(v) || Std.isOfType(v, String))
			return v;
		if (Std.isOfType(v, Array))
			return FsList.fromArray([for (item in (v : Array<Dynamic>)) fromJson(item)]);
		var names:Array<String> = Reflect.fields(v);
		return FsRecord.make(names, [for (n in names) fromJson(Reflect.field(v, n))]);
	}
}
