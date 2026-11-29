package flux.langs.tscript;

import flux.langs.LangHost;
import flux.langs.tscript.TsRuntime;

/**
 * La biblioteca de TScript: print, assert, error, deepcopy, time, setEventHandler,
 * los datos guardados (save/load), el namespace math y los tipos (Integer, String,
 * Array...) con sus métodos.
 */
class TsLib
{
	/** Los datos de save/load/exists/listKeys (el engine los guarda en el disco). */
	public static var storage:Map<String, Dynamic> = new Map<String, Dynamic>();

	/** Se llama después de cada save(...) (Flux guarda los datos en su archivo). */
	public static var onSave:Void->Void = null;

	static inline function arg(args:Array<Dynamic>, i:Int):Dynamic
		return i < args.length ? args[i] : null;

	static function native(scope:TsScope, name:String, fn:Array<Dynamic>->Dynamic):Void
		scope.vars.set(name, TsFunction.makeNative(name, fn));

	public static function install(interp:TsInterp):Void
	{
		var b:TsScope = interp.builtins;

		native(b, 'print', function(args) {
			interp.print(interp.toStr(arg(args, 0)));
			return null;
		});
		native(b, 'alert', function(args) {
			interp.print(interp.toStr(arg(args, 0)));
			return null;
		});
		native(b, 'confirm', function(args) {
			interp.print(interp.toStr(arg(args, 0)));
			interp.warnOnce('confirm', 'confirm() no puede preguntar en el juego: siempre devuelve true');
			return true;
		});
		native(b, 'prompt', function(args) {
			interp.print(interp.toStr(arg(args, 0)));
			interp.warnOnce('prompt', 'prompt() no puede preguntar en el juego: siempre devuelve null');
			return null;
		});
		native(b, 'assert', function(args) {
			if (arg(args, 0) != true)
				throw 'Falló assert: ' + interp.toStr(arg(args, 1));
			return null;
		});
		native(b, 'error', function(args):Dynamic {
			throw interp.toStr(arg(args, 0));
		});
		native(b, 'terminate', function(args):Dynamic {
			throw new TsTerminate();
		});
		native(b, 'same', function(args) {
			var a:Dynamic = arg(args, 0);
			var c:Dynamic = arg(args, 1);
			if (TsInterp.isNum(a) && TsInterp.isNum(c))
				return Type.typeof(a) == Type.typeof(c) && (a : Float) == (c : Float);
			return a == c;
		});
		native(b, 'version', function(args) {
			var d:TsDict = new TsDict();
			d.set('type', 'flux');
			d.set('major', 1);
			d.set('minor', 0);
			d.set('patch', 0);
			d.set('day', 28);
			d.set('month', 11);
			d.set('year', 2026);
			d.set('full', 'TScript para Flux Engine 1.0');
			return d;
		});
		native(b, 'wait', function(args) {
			interp.warnOnce('wait', 'wait(ms) no se puede usar en el juego (lo trabaría). Usa setEventHandler("timer", función) o los callbacks como onUpdate');
			return null;
		});
		native(b, 'time', function(args) return Date.now().getTime());
		native(b, 'localtime', function(args) {
			var now:Date = Date.now();
			return now.getTime() - now.getTimezoneOffset() * 60000.0;
		});
		native(b, 'exists', function(args) return storage.exists(interp.toStr(arg(args, 0))));
		native(b, 'load', function(args) {
			var key:String = interp.toStr(arg(args, 0));
			if (!storage.exists(key))
				throw 'load: no hay nada guardado con la clave "$key"';
			return fromJson(haxe.Json.parse(storage.get(key)));
		});
		native(b, 'save', function(args) {
			storage.set(interp.toStr(arg(args, 0)), haxe.Json.stringify(toJson(interp, arg(args, 1))));
			if (onSave != null)
				onSave();
			return null;
		});
		native(b, 'listKeys', function(args) return [for (k in storage.keys()) k]);
		native(b, 'deepcopy', function(args) return deepcopy(interp, arg(args, 0)));
		native(b, 'setEventHandler', function(args) {
			var event:String = interp.toStr(arg(args, 0));
			var handler:Dynamic = arg(args, 1);
			if (handler == null)
				interp.events.remove(event);
			else
				interp.events.set(event, handler);
			return null;
		});
		native(b, 'enterEventMode', function(args) return null);
		native(b, 'quitEventMode', function(args) return null);

		installMath(interp);
		installTypes(interp);
	}

	// ------------------------------------------------------------------
	// math
	// ------------------------------------------------------------------

	static function num(interp:TsInterp, v:Dynamic, fn:String):Float
	{
		if (!TsInterp.isNum(v))
			throw 'math.$fn necesita un número, y recibió ${interp.typeName(v)}';
		return v;
	}

	static function installMath(interp:TsInterp):Void
	{
		var scope:TsScope = new TsScope(KNamespace, interp.builtins);
		var ns:TsNamespace = new TsNamespace('math', scope);
		interp.builtins.vars.set('math', ns);
		var one = function(name:String, f:Float->Float) {
			native(scope, name, function(args) return f(num(interp, arg(args, 0), name)));
		};
		native(scope, 'pi', function(args) return Math.PI);
		native(scope, 'e', function(args) return Math.exp(1));
		native(scope, 'abs', function(args):Dynamic {
			var v:Dynamic = arg(args, 0);
			if (TsInterp.isInt(v))
			{
				var i:Int = v;
				return i < 0 ? -i : i;
			}
			return Math.abs(num(interp, v, 'abs'));
		});
		one('sqrt', Math.sqrt);
		one('cbrt', function(x) return x < 0 ? -Math.pow(-x, 1 / 3) : Math.pow(x, 1 / 3));
		one('floor', Math.ffloor);
		one('round', Math.fround);
		one('ceil', Math.fceil);
		one('sin', Math.sin);
		one('cos', Math.cos);
		one('tan', Math.tan);
		one('sinh', function(x) return (Math.exp(x) - Math.exp(-x)) / 2);
		one('cosh', function(x) return (Math.exp(x) + Math.exp(-x)) / 2);
		one('tanh', function(x) {
			var a:Float = Math.exp(x);
			var c:Float = Math.exp(-x);
			return (a - c) / (a + c);
		});
		one('asin', Math.asin);
		one('acos', Math.acos);
		one('atan', Math.atan);
		one('asinh', function(x) return Math.log(x + Math.sqrt(x * x + 1)));
		one('acosh', function(x) return Math.log(x + Math.sqrt(x * x - 1)));
		one('atanh', function(x) return 0.5 * Math.log((1 + x) / (1 - x)));
		one('exp', Math.exp);
		one('log', Math.log);
		one('log2', function(x) return Math.log(x) / Math.log(2));
		one('log10', function(x) return Math.log(x) / Math.log(10));
		native(scope, 'atan2', function(args) return Math.atan2(num(interp, arg(args, 0), 'atan2'), num(interp, arg(args, 1), 'atan2')));
		native(scope, 'pow', function(args) return Math.pow(num(interp, arg(args, 0), 'pow'), num(interp, arg(args, 1), 'pow')));
		native(scope, 'sign', function(args):Dynamic {
			var v:Dynamic = arg(args, 0);
			if (TsInterp.isInt(v))
			{
				var i:Int = v;
				return i > 0 ? 1 : (i < 0 ? -1 : 0);
			}
			var f:Float = num(interp, v, 'sign');
			return f > 0 ? 1.0 : (f < 0 ? -1.0 : 0.0);
		});
		native(scope, 'min', function(args) return interp.compare(arg(args, 0), arg(args, 1), 0) <= 0 ? arg(args, 0) : arg(args, 1));
		native(scope, 'max', function(args) return interp.compare(arg(args, 0), arg(args, 1), 0) >= 0 ? arg(args, 0) : arg(args, 1));
		native(scope, 'random', function(args) return Math.random());
	}

	// ------------------------------------------------------------------
	// tipos
	// ------------------------------------------------------------------

	static function makeType(interp:TsInterp, name:String, ?ctor:Array<Dynamic>->Dynamic):TsType
	{
		var t:TsType = new TsType(name);
		t.ctor = ctor;
		interp.types.set(name, t);
		interp.builtins.vars.set(name, t);
		return t;
	}

	static function staticFn(t:TsType, name:String, fn:Array<Dynamic>->Dynamic):Void
		t.statics.set(name, TsFunction.makeNative(t.name + '.' + name, fn));

	static function installTypes(interp:TsInterp):Void
	{
		makeType(interp, 'Null', function(args) return null);
		makeType(interp, 'Boolean', function(args) {
			var v:Dynamic = arg(args, 0);
			if (args.length == 0)
				return false;
			if (!Std.isOfType(v, Bool))
				throw 'Boolean(...) necesita un Boolean, y recibió ${interp.typeName(v)}';
			return v;
		});
		makeType(interp, 'Integer', function(args) {
			var v:Dynamic = arg(args, 0);
			if (args.length == 0)
				return 0;
			if (TsInterp.isInt(v))
				return v;
			if (TsInterp.isReal(v))
			{
				var f:Float = v;
				if (Math.isNaN(f) || !Math.isFinite(f))
					throw 'Integer(...) no puede convertir $f';
				return Std.int(Math.ffloor(f));
			}
			if (Std.isOfType(v, String))
			{
				var parsed:Null<Int> = Std.parseInt(StringTools.trim(v));
				if (parsed == null)
					throw 'Integer(...) no puede convertir "$v"';
				return parsed;
			}
			if (Std.isOfType(v, Bool))
				return (v : Bool) ? 1 : 0;
			throw 'Integer(...) no puede convertir ${interp.typeName(v)}';
		});
		var real:TsType = makeType(interp, 'Real', function(args) {
			var v:Dynamic = arg(args, 0);
			if (args.length == 0)
				return 0.0;
			if (TsInterp.isNum(v))
				return (v : Float) * 1.0;
			if (Std.isOfType(v, String))
			{
				var f:Float = Std.parseFloat(StringTools.trim(v));
				if (Math.isNaN(f))
					throw 'Real(...) no puede convertir "$v"';
				return f;
			}
			if (Std.isOfType(v, Bool))
				return (v : Bool) ? 1.0 : 0.0;
			throw 'Real(...) no puede convertir ${interp.typeName(v)}';
		});
		staticFn(real, 'inf', function(args) return Math.POSITIVE_INFINITY);
		staticFn(real, 'nan', function(args) return Math.NaN);
		var string:TsType = makeType(interp, 'String', function(args) return args.length == 0 ? '' : interp.toStr(arg(args, 0)));
		staticFn(string, 'fromUnicode', function(args) {
			var v:Dynamic = arg(args, 0);
			if (TsInterp.isInt(v))
				return String.fromCharCode(v);
			if (Std.isOfType(v, Array))
			{
				var buf:StringBuf = new StringBuf();
				for (c in (cast v : Array<Dynamic>))
					buf.addChar(c);
				return buf.toString();
			}
			throw 'String.fromUnicode necesita un Integer o un Array de Integer';
		});
		staticFn(string, 'join', function(args) {
			var list:Array<Dynamic> = arg(args, 0);
			if (!Std.isOfType(list, Array))
				throw 'String.join necesita un Array';
			var sep:String = args.length > 1 ? interp.toStr(arg(args, 1)) : '';
			return [for (item in list) interp.toStr(item)].join(sep);
		});
		var array:TsType = makeType(interp, 'Array', function(args) {
			var v:Dynamic = arg(args, 0);
			if (args.length == 0)
				return [];
			if (Std.isOfType(v, Array))
				return (cast v : Array<Dynamic>).copy();
			if (Std.isOfType(v, TsRange))
			{
				var r:TsRange = cast v;
				return [for (i in r.begin...r.end) (i : Dynamic)];
			}
			if (TsInterp.isInt(v))
			{
				var value:Dynamic = arg(args, 1);
				return [for (i in 0...(v : Int)) value];
			}
			throw 'Array(...) necesita un tamaño, un Array o un Range';
		});
		staticFn(array, 'concat', function(args) {
			var a:Array<Dynamic> = arg(args, 0);
			var c:Array<Dynamic> = arg(args, 1);
			if (!Std.isOfType(a, Array) || !Std.isOfType(c, Array))
				throw 'Array.concat necesita dos Array';
			return a.concat(c);
		});
		var dict:TsType = makeType(interp, 'Dictionary', function(args) {
			var v:Dynamic = arg(args, 0);
			if (v == null)
				return new TsDict();
			if (Std.isOfType(v, TsDict))
				return (cast v : TsDict).copy();
			throw 'Dictionary(...) necesita otro Dictionary';
		});
		staticFn(dict, 'merge', function(args) {
			var a:TsDict = arg(args, 0);
			var c:TsDict = arg(args, 1);
			if (!Std.isOfType(a, TsDict) || !Std.isOfType(c, TsDict))
				throw 'Dictionary.merge necesita dos Dictionary';
			var d:TsDict = a.copy();
			for (k in c.keys)
				d.set(k, c.get(k));
			return d;
		});
		makeType(interp, 'Function', function(args) {
			var v:Dynamic = arg(args, 0);
			if (!interp.isCallable(v))
				throw 'Function(...) necesita una función';
			return v;
		});
		makeType(interp, 'Range', function(args) {
			if (!TsInterp.isInt(arg(args, 0)) || !TsInterp.isInt(arg(args, 1)))
				throw 'Range(inicio, fin) necesita dos Integer';
			return new TsRange(arg(args, 0), arg(args, 1));
		});
		var type:TsType = makeType(interp, 'Type', function(args) return typeOf(interp, arg(args, 0)));
		staticFn(type, 'superclass', function(args) {
			var t:Dynamic = arg(args, 0);
			if (Std.isOfType(t, TsClass))
			{
				var c:TsClass = cast t;
				interp.resolveClass(c, 0);
				return c.superClass;
			}
			return null;
		});
		staticFn(type, 'isOfType', function(args) return isOfType(interp, arg(args, 0), arg(args, 1)));
		staticFn(type, 'isDerivedFrom', function(args) {
			var a:Dynamic = arg(args, 0);
			var c:Dynamic = arg(args, 1);
			if (Std.isOfType(a, TsClass) && Std.isOfType(c, TsClass))
				return (cast a : TsClass).isSubclassOf(cast c);
			return a == c;
		});
	}

	/** `Type(valor)`: su tipo (un TsType, o la clase del script). */
	public static function typeOf(interp:TsInterp, v:Dynamic):Dynamic
	{
		if (Std.isOfType(v, TsObject))
			return (cast v : TsObject).cls;
		var name:String = interp.typeName(v);
		if (name == 'null')
			name = 'Null';
		var t:TsType = interp.types.get(name);
		if (t == null)
		{
			// un tipo de Haxe (FlxSprite...)
			t = new TsType(name);
			interp.types.set(name, t);
		}
		return t;
	}

	public static function isOfType(interp:TsInterp, v:Dynamic, type:Dynamic):Bool
	{
		if (Std.isOfType(type, TsClass))
			return Std.isOfType(v, TsObject) && (cast v : TsObject).cls.isSubclassOf(cast type);
		if (Std.isOfType(type, Class))
			return v != null && Std.isOfType(v, type);
		return typeOf(interp, v) == type;
	}

	// ------------------------------------------------------------------
	// métodos de los tipos
	// ------------------------------------------------------------------

	static function bound(name:String, fn:Array<Dynamic>->Dynamic):TsFunction
		return TsFunction.makeNative(name, fn);

	/** El método `name` de un String, Array, Dictionary o Range (null si no es uno de TScript). */
	public static function method(interp:TsInterp, obj:Dynamic, name:String):Dynamic
	{
		if (Std.isOfType(obj, String))
			return stringMethod(interp, cast obj, name);
		if (Std.isOfType(obj, Array))
			return arrayMethod(interp, cast obj, name);
		if (Std.isOfType(obj, TsDict))
			return dictMethod(interp, cast obj, name);
		if (Std.isOfType(obj, TsRange))
		{
			var r:TsRange = cast obj;
			return switch (name)
			{
				case 'size': bound(name, function(args) return r.size());
				case 'begin': bound(name, function(args) return r.begin);
				case 'end': bound(name, function(args) return r.end);
				default: null;
			}
		}
		return null;
	}

	static function stringMethod(interp:TsInterp, s:String, name:String):TsFunction
	{
		return switch (name)
		{
			case 'size':
				bound(name, function(args) return s.length);
			case 'find':
				bound(name, function(args) {
					var term:String = interp.toStr(arg(args, 0));
					var start:Null<Int> = arg(args, 1);
					var backward:Bool = arg(args, 2) == true;
					var found:Int = backward ? s.lastIndexOf(term, start != null ? start : s.length) : s.indexOf(term, start != null ? start : 0);
					return found >= 0 ? found : null;
				});
			case 'split':
				bound(name, function(args) return cast s.split(interp.toStr(arg(args, 0))));
			case 'toLowerCase':
				bound(name, function(args) return s.toLowerCase());
			case 'toUpperCase':
				bound(name, function(args) return s.toUpperCase());
			case 'replace':
				bound(name, function(args) return StringTools.replace(s, interp.toStr(arg(args, 0)), interp.toStr(arg(args, 1))));
			default:
				null;
		}
	}

	static function arrayMethod(interp:TsInterp, a:Array<Dynamic>, name:String):TsFunction
	{
		return switch (name)
		{
			case 'size':
				bound(name, function(args) return a.length);
			case 'push':
				bound(name, function(args) {
					a.push(arg(args, 0));
					return null;
				});
			case 'pop':
				bound(name, function(args) {
					if (a.length == 0)
						throw 'pop() de un Array vacío';
					return a.pop();
				});
			case 'insert':
				bound(name, function(args) {
					var i:Int = arg(args, 0);
					if (!TsInterp.isInt(arg(args, 0)) || i < 0 || i > a.length)
						throw 'insert: la posición tiene que estar entre 0 y ${a.length}';
					a.insert(i, arg(args, 1));
					return null;
				});
			case 'remove':
				bound(name, function(args) {
					var v:Dynamic = arg(args, 0);
					var begin:Int;
					var end:Int;
					if (Std.isOfType(v, TsRange))
					{
						begin = (cast v : TsRange).begin;
						end = (cast v : TsRange).end;
					}
					else if (TsInterp.isInt(v))
					{
						begin = v;
						end = begin + 1;
					}
					else
						throw 'remove necesita un Integer o un Range';
					if (begin < 0 || end > a.length || begin > end)
						throw 'remove: $begin:$end está fuera del Array (tiene ${a.length})';
					a.splice(begin, end - begin);
					return null;
				});
			case 'sort':
				bound(name, function(args) {
					var comparator:Dynamic = arg(args, 0);
					var less:Dynamic->Dynamic->Bool = comparator == null ? function(x, y) return interp.compare(x, y, 0) < 0 : function(x,
							y) return interp.callValue(comparator, [x, y], null, 0) == true;
					haxe.ds.ArraySort.sort(a, function(x, y) return less(x, y) ? -1 : (less(y, x) ? 1 : 0));
					return null;
				});
			case 'keys':
				bound(name, function(args) return new TsRange(0, a.length));
			case 'values':
				bound(name, function(args) return a.copy());
			case 'slice':
				bound(name, function(args) {
					var begin:Int = arg(args, 0);
					var end:Int = args.length > 1 ? arg(args, 1) : a.length;
					return a.slice(begin, end);
				});
			default:
				null;
		}
	}

	static function dictMethod(interp:TsInterp, d:TsDict, name:String):TsFunction
	{
		return switch (name)
		{
			case 'size':
				bound(name, function(args) return d.keys.length);
			case 'has':
				bound(name, function(args) return d.has(interp.toStr(arg(args, 0))));
			case 'remove':
				bound(name, function(args) {
					var key:String = interp.toStr(arg(args, 0));
					if (!d.remove(key))
						throw 'remove: el diccionario no tiene la clave "$key"';
					return null;
				});
			case 'keys':
				bound(name, function(args) return cast d.keys.copy());
			case 'values':
				bound(name, function(args) return [for (k in d.keys) d.get(k)]);
			default:
				null;
		}
	}

	// ------------------------------------------------------------------
	// deepcopy y JSON
	// ------------------------------------------------------------------

	public static function deepcopy(interp:TsInterp, v:Dynamic, depth:Int = 0):Dynamic
	{
		if (depth > 100)
			throw 'deepcopy: la estructura se contiene a sí misma';
		if (Std.isOfType(v, Array))
			return [for (item in (cast v : Array<Dynamic>)) deepcopy(interp, item, depth + 1)];
		if (Std.isOfType(v, TsDict))
		{
			var d:TsDict = cast v;
			var copy:TsDict = new TsDict();
			for (k in d.keys)
				copy.set(k, deepcopy(interp, d.get(k), depth + 1));
			return copy;
		}
		if (Std.isOfType(v, TsObject))
			throw 'deepcopy no copia objetos';
		if (Std.isOfType(v, TsFunction) && (cast v : TsFunction).isLambda)
			throw 'deepcopy no copia funciones anónimas';
		return v;
	}

	static function toJson(interp:TsInterp, v:Dynamic, depth:Int = 0):Dynamic
	{
		if (depth > 100)
			throw 'save: la estructura se contiene a sí misma';
		if (v == null || Std.isOfType(v, Bool) || TsInterp.isNum(v) || Std.isOfType(v, String))
			return v;
		if (Std.isOfType(v, Array))
			return [for (item in (cast v : Array<Dynamic>)) toJson(interp, item, depth + 1)];
		if (Std.isOfType(v, TsDict))
		{
			var d:TsDict = cast v;
			var o:Dynamic = {};
			for (k in d.keys)
				Reflect.setField(o, k, toJson(interp, d.get(k), depth + 1));
			return o;
		}
		throw 'save solo guarda null, Boolean, Integer, Real, String, Array y Dictionary (y recibió ${interp.typeName(v)})';
	}

	static function fromJson(v:Dynamic):Dynamic
	{
		if (v == null || Std.isOfType(v, Bool) || TsInterp.isNum(v) || Std.isOfType(v, String))
			return v;
		if (Std.isOfType(v, Array))
			return [for (item in (cast v : Array<Dynamic>)) fromJson(item)];
		var d:TsDict = new TsDict();
		for (k in Reflect.fields(v))
			d.set(k, fromJson(Reflect.field(v, k)));
		return d;
	}
}
