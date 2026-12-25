package flux.vm;

import flux.scripting.FluxFields;
import flux.vm.FluxVMHost.FluxVMModule;
import flux.vm.FluxVMLink.IFluxVMObject;
import flux.vm.FluxVMNative.FluxVMState;
import haxe.Constraints.IMap;
import haxe.ds.IntMap;

/**
 * Un script con su propia máquina virtual: JavaScript (QuickJS-ng), Python (pocketpy) o, en el engine del juego base,
 * AngelScript. El puente en C está en `native/` (`fluxvm_api.h` explica cómo se hablan).
 *
 * Los objetos del juego no se copian: cada vez que el script lee, cambia o llama algo de uno, la máquina virtual se lo
 * pide a esta clase. Las listas `[1, 2]` y los objetos `{x: 1}` del script sí se copian al pasar al juego.
 *
 * Esta clase no depende de Flixel a propósito, así los lenguajes se pueden probar solos.
 */
@:keep
@:cppInclude('fluxvm_api.h')
class FluxVM
{
	// lenguajes
	public static inline var JAVASCRIPT:Int = 1;
	public static inline var PYTHON:Int = 2;
	public static inline var ANGELSCRIPT:Int = 3;

	// qué es el código de `run`
	public static inline var SCRIPT:Int = 0;
	public static inline var EXPRESSION:Int = 1;
	public static inline var MODULE:Int = 2;

	// tipos de los valores del script
	static inline var TNONE:Int = -1;
	static inline var TNULL:Int = 0;
	static inline var TBOOL:Int = 1;
	static inline var TINT:Int = 2;
	static inline var TNUMBER:Int = 3;
	static inline var TSTRING:Int = 4;
	static inline var TLIST:Int = 5;
	static inline var TMAP:Int = 6;
	static inline var TFUNCTION:Int = 7;
	static inline var TOBJECT:Int = 8;
	static inline var THOSTFUNCTION:Int = 9;

	// clases de objetos de Haxe para el script
	static inline var OOBJECT:Int = 0;
	static inline var OCLASS:Int = 1;
	static inline var OFUNCTION:Int = 2;
	static inline var OLIST:Int = 3;
	static inline var OMAP:Int = 4;

	/** Lo que devuelve `FluxVMHost.vmGlobal` si no existe (null también es un valor). */
	public static final UNKNOWN:Dynamic = new FluxVMUnknown();

	/** Segundos que puede tardar una llamada: un `while (true)` no cuelga el juego. */
	public static var timeout:Float = 10;

	static var scripts:IntMap<FluxVM> = new IntMap();
	static var nextId:Int = 0;
	static var ready:Bool = false;

	public var host(default, null):FluxVMHost;
	public var language(default, null):Int;
	public var closed(default, null):Bool = false;

	/** Lo que devolvió lo último que corrió. */
	public var result(default, null):Dynamic = null;

	var state:FluxVMState;
	var scriptId:Int;
	var depth:Int = 0;
	var pendingClose:Bool = false;

	/** Los objetos de Haxe que tiene el script, por su número (el 0 no se usa y los que se sueltan se vuelven a usar). */
	var objects:Array<Dynamic> = [null];

	var freeIds:Array<Int> = [];
	var ids:FluxVMMap = new FluxVMMap();

	/** Lo que tiene Haxe del script: las funciones (envueltas) y los FluxVMValue, por su número. */
	var values:IntMap<Dynamic> = new IntMap();

	var refs:FluxVMMap = new FluxVMMap();

	public function new(language:Int, host:FluxVMHost)
	{
		this.language = language;
		this.host = host;
		if (!ready)
		{
			ready = true;
			#if cpp
			untyped __cpp__('fluxvm_setcallbacks((fluxvm_Dispatch)&::flux::vm::FluxVM_obj::nativeDispatch, (fluxvm_Release)&::flux::vm::FluxVM_obj::nativeRelease)');
			#elseif js
			FluxVMNative.setCallbacks();
			#end
		}
		scriptId = ++nextId;
		scripts.set(scriptId, this);
		state = FluxVMNative.create(language, scriptId);
		if (FluxVMNative.isNull(state))
		{
			closed = true;
			scripts.remove(scriptId);
			throw 'este juego se compiló sin ese lenguaje';
		}
		FluxVMNative.timeout(state, timeout);
	}

	public static function version(language:Int):String
		return FluxVMNative.version(language);

	// ------------------------------------------------------------------
	// Correr cosas del script
	// ------------------------------------------------------------------

	/** Corre código; lo que devolvió queda en `result`. false si hubo un error (que ya se avisó). */
	public function run(name:String, source:String, ?mode:Int = 0, ?where:String):Bool
	{
		if (closed)
			return false;
		var top:Int = FluxVMNative.getTop(state);
		depth++;
		var status:Int = FluxVMNative.run(state, name, source, mode);
		return finish(top, status, where);
	}

	/** El script tiene una función con ese nombre. */
	public function hasFunction(name:String):Bool
	{
		if (closed || name == null)
			return false;
		var top:Int = FluxVMNative.getTop(state);
		var type:Int = FluxVMNative.getGlobal(state, name);
		FluxVMNative.setTop(state, top);
		return type == TFUNCTION;
	}

	/** Llama a una función del script; lo que devolvió queda en `result`. false si no la tiene o si hubo un error. */
	public function callGlobal(name:String, args:Array<Dynamic>, ?where:String):Bool
	{
		result = null;
		if (closed)
			return false;
		var top:Int = FluxVMNative.getTop(state);
		if (FluxVMNative.getGlobal(state, name) != TFUNCTION)
		{
			FluxVMNative.setTop(state, top);
			return false;
		}
		var count:Int = pushArgs(args);
		depth++;
		return finish(top, FluxVMNative.call(state, count), where);
	}

	/** Una función del script que tenía el juego (el `onComplete` de un tween...). */
	function callRef(ref:Int, args:Array<Dynamic>, ?where:String):Dynamic
	{
		if (closed)
			return null;
		var top:Int = FluxVMNative.getTop(state);
		FluxVMNative.getRef(state, ref);
		var count:Int = pushArgs(args);
		depth++;
		return finish(top, FluxVMNative.call(state, count), where) ? result : null;
	}

	/** Lo que quedó pendiente (las promesas de JavaScript). */
	public function jobs():Void
	{
		if (closed || depth > 0)
			return;
		depth++;
		FluxVMNative.jobs(state);
		depth--;
		if (pendingClose)
			close();
	}

	function finish(top:Int, status:Int, where:String):Bool
	{
		var ok:Bool = status == 0;
		if (ok)
			result = toHaxe(-1, 0);
		else
		{
			result = null;
			var trace:String = FluxVMNative.toText(state, -1);
			var message:String = FluxVMNative.toText(state, -2);
			host.vmError(message, trace, where);
		}
		FluxVMNative.setTop(state, top);
		depth--;
		if (depth == 0 && pendingClose)
			close();
		return ok;
	}

	function pushArgs(args:Array<Dynamic>):Int
	{
		if (args == null)
			return 0;
		for (arg in args)
			push(arg);
		return args.length;
	}

	/** Una variable del script. `UNKNOWN` si no la tiene. */
	public function get(name:String):Dynamic
	{
		if (closed || name == null)
			return UNKNOWN;
		var top:Int = FluxVMNative.getTop(state);
		var value:Dynamic = FluxVMNative.getGlobal(state, name) == TNONE ? UNKNOWN : toHaxe(-1, 0);
		FluxVMNative.setTop(state, top);
		return value;
	}

	public function set(name:String, value:Dynamic):Void
	{
		if (closed || name == null)
			return;
		push(value);
		FluxVMNative.setGlobal(state, name);
	}

	/** Cierra la máquina virtual (si hay algo del script corriendo, cuando termine). */
	public function destroy():Void
	{
		if (depth > 0)
			pendingClose = true;
		else
			close();
	}

	function close():Void
	{
		if (closed)
			return;
		pendingClose = false;
		closed = true;
		FluxVMNative.close(state);
		scripts.remove(scriptId);
		objects = [null];
		freeIds = [];
		ids = new FluxVMMap();
		values = new IntMap();
		refs = new FluxVMMap();
		result = null;
	}

	public function memoryKB():Int
		return closed ? 0 : FluxVMNative.memoryKB(state);

	/** Suelta ya los objetos que el script no usa más. */
	public function collect():Void
		if (!closed)
			FluxVMNative.collect(state);

	// ------------------------------------------------------------------
	// Objetos del script que tiene Haxe
	// ------------------------------------------------------------------

	@:allow(flux.vm.FluxVMValue)
	function fieldOfRef(ref:Int, name:String):Dynamic
	{
		if (closed)
			return null;
		var top:Int = FluxVMNative.getTop(state);
		FluxVMNative.getRef(state, ref);
		var value:Dynamic = FluxVMNative.getKey(state, -1, name) == TNONE ? null : toHaxe(-1, 0);
		FluxVMNative.setTop(state, top);
		return value;
	}

	@:allow(flux.vm.FluxVMValue)
	function setFieldOfRef(ref:Int, name:String, value:Dynamic):Void
	{
		if (closed)
			return;
		var top:Int = FluxVMNative.getTop(state);
		FluxVMNative.getRef(state, ref);
		push(value);
		FluxVMNative.setKey(state, -2, name);
		FluxVMNative.setTop(state, top);
	}

	@:allow(flux.vm.FluxVMValue)
	@:allow(flux.vm.FluxVMLink)
	function callMethodOfRef(ref:Int, name:String, args:Array<Dynamic>):Dynamic
	{
		if (closed)
			return null;
		var top:Int = FluxVMNative.getTop(state);
		FluxVMNative.getRef(state, ref);
		var count:Int = pushArgs(args);
		depth++;
		return finish(top, FluxVMNative.callMethod(state, name, count), name) ? result : null;
	}

	@:allow(flux.vm.FluxVMValue)
	function textOfRef(ref:Int):String
		return closed ? '(cerrado)' : Std.string(callMethodOfRef(ref, language == PYTHON ? '__str__' : 'toString', []));

	@:allow(flux.vm.FluxVMLink)
	function freeRef(ref:Int):Void
	{
		if (closed)
			return;
		var value:Dynamic = values.get(ref);
		if (value != null)
			return; // Haxe todavía lo tiene
		FluxVMNative.unref(state, ref);
	}

	// ------------------------------------------------------------------
	// Haxe -> script
	// ------------------------------------------------------------------

	function push(value:Dynamic):Void
	{
		switch (Type.typeof(value))
		{
			case TNull:
				FluxVMNative.pushNull(state);
			case TBool:
				FluxVMNative.pushBoolean(state, value);
			case TInt:
				FluxVMNative.pushInteger(state, value);
			case TFloat:
				FluxVMNative.pushNumber(state, value);
			case TClass(c) if (c == String):
				FluxVMNative.pushText(state, value);
			case TFunction:
				var ref:Null<Int> = refs.get(value); // una función de este script que volvió
				if (ref != null)
					FluxVMNative.getRef(state, ref);
				else
					pushObject(value, OFUNCTION);
			default:
				if (Std.isOfType(value, FluxVMValue) && (value : FluxVMValue).vm == this)
					FluxVMNative.getRef(state, (value : FluxVMValue).ref);
				else
					pushObject(value, kindOf(value));
		}
	}

	static function kindOf(value:Dynamic):Int
	{
		if (isType(value))
			return OCLASS;
		if (Std.isOfType(value, Array))
			return OLIST;
		return Std.isOfType(value, IMap) ? OMAP : OOBJECT;
	}

	function pushObject(value:Dynamic, kind:Int):Void
	{
		var id:Null<Int> = ids.get(value);
		if (id != null)
		{
			if (FluxVMNative.pushCached(state, id))
				return;
			release(id);
		}
		var next:Int = freeIds.length > 0 ? freeIds.pop() : objects.length;
		objects[next] = value;
		ids.set(value, next);
		FluxVMNative.pushObject(state, next, kind);
	}

	function release(id:Int):Void
	{
		var value:Dynamic = objects[id];
		if (value == null)
			return;
		objects[id] = null;
		if (ids.get(value) == id)
			ids.remove(value);
		freeIds.push(id);
	}

	// ------------------------------------------------------------------
	// Script -> Haxe
	// ------------------------------------------------------------------

	function toHaxe(idx:Int, level:Int):Dynamic
	{
		switch (FluxVMNative.type(state, idx))
		{
			case TNONE | TNULL:
				return null;
			case TBOOL:
				return FluxVMNative.toBoolean(state, idx);
			case TINT | TNUMBER:
				return numberToHaxe(FluxVMNative.toNumber(state, idx));
			case TSTRING:
				return FluxVMNative.toText(state, idx);
			case TOBJECT | THOSTFUNCTION:
				return objects[FluxVMNative.objectId(state, idx)];
			case TFUNCTION:
				return scriptFunction(idx);
			case TLIST:
				return level > 32 ? null : listToHaxe(idx, level + 1);
			case TMAP:
				return level > 32 ? null : mapToHaxe(idx, level + 1);
			default:
				var ref:Int = FluxVMNative.ref(state, idx);
				var value:Dynamic = values.get(ref);
				if (value == null)
				{
					value = new FluxVMValue(this, ref);
					values.set(ref, value);
				}
				return value;
		}
	}

	/** Los números enteros pasan como `Int` (0xFFFF0000 queda como el color, igual que en el Lua de Psych). */
	static function numberToHaxe(n:Float):Dynamic
	{
		if (n == Math.ffloor(n))
		{
			if (n >= -2147483648.0 && n <= 2147483647.0)
				return Std.int(n);
			if (n > 2147483647.0 && n <= 4294967295.0)
				return Std.int(n - 4294967296.0);
		}
		return n;
	}

	function scriptFunction(idx:Int):Dynamic
	{
		var ref:Int = FluxVMNative.ref(state, idx);
		var fn:Dynamic = values.get(ref);
		if (fn == null)
		{
			fn = Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic return callRef(ref, args));
			values.set(ref, fn);
			refs.set(fn, ref);
		}
		return fn;
	}

	function listToHaxe(idx:Int, level:Int):Array<Dynamic>
	{
		FluxVMNative.pushValue(state, idx); // arriba, para que los índices no se muevan
		var length:Int = FluxVMNative.length(state, -1);
		var list:Array<Dynamic> = [];
		for (i in 0...length)
		{
			FluxVMNative.getIndex(state, -1, i);
			list.push(toHaxe(-1, level));
			FluxVMNative.setTop(state, -2);
		}
		FluxVMNative.setTop(state, -2);
		return list;
	}

	function mapToHaxe(idx:Int, level:Int):Dynamic
	{
		var object:Dynamic = {};
		FluxVMNative.pushValue(state, idx);
		FluxVMNative.keys(state, -1);
		var length:Int = FluxVMNative.length(state, -1);
		for (i in 0...length)
		{
			FluxVMNative.getIndex(state, -1, i);
			var key:String = FluxVMNative.toText(state, -1);
			FluxVMNative.setTop(state, -2);
			if (key == null)
				continue;
			if (FluxVMNative.getKey(state, -2, key) == TNONE)
			{
				Reflect.setField(object, key, null);
				continue;
			}
			Reflect.setField(object, key, toHaxe(-1, level));
			FluxVMNative.setTop(state, -2);
		}
		FluxVMNative.setTop(state, -3);
		return object;
	}

	function collectArgs(from:Int):Array<Dynamic>
	{
		var top:Int = FluxVMNative.getTop(state);
		var args:Array<Dynamic> = [];
		var i:Int = from;
		while (i <= top)
		{
			args.push(toHaxe(i, 0));
			i++;
		}
		return args;
	}

	// ------------------------------------------------------------------
	// El script le pide algo a Haxe (los números son los FVM_K de fluxvm_api.h)
	// ------------------------------------------------------------------

	@:keep @:noCompletion @:allow(flux.vm.FluxVMNative)
	static function nativeDispatch(vm:FluxVMState, kind:Int, id:Int):Int
	{
		var script:FluxVM = scripts.get(FluxVMNative.scriptId(vm));
		if (script == null || script.closed)
			return 0;
		script.depth++;
		var count:Int = -1;
		try
			count = script.handle(kind, id)
		catch (e:Dynamic)
		{
			count = -1;
			FluxVMNative.pushText(vm, errorText(e));
		}
		script.depth--;
		return count;
	}

	@:keep @:noCompletion @:allow(flux.vm.FluxVMNative)
	static function nativeRelease(vm:FluxVMState, id:Int):Void
	{
		var script:FluxVM = scripts.get(FluxVMNative.scriptId(vm));
		if (script != null && !script.closed)
			script.release(id);
	}

	function handle(kind:Int, id:Int):Int
	{
		switch (kind)
		{
			case 0: // función(...) o Clase(...)
				var target:Dynamic = objects[id];
				var args:Array<Dynamic> = collectArgs(1);
				if (isType(target))
					push(create(target, args));
				else if (Reflect.isFunction(target))
					push(Reflect.callMethod(null, target, args));
				else
					throw '${describe(target)} no se puede llamar como una función';
				return 1;

			case 1: // objeto[clave]
				return getField(objects[id], toHaxe(1, 0));

			case 2: // objeto[clave] = valor
				return setField(objects[id], toHaxe(1, 0), toHaxe(2, 0)) ? 1 : 0;

			case 3: // objeto.metodo(...)
				push(callMethod(objects[id], FluxVMNative.toText(state, 1), collectArgs(2)));
				return 1;

			case 4:
				FluxVMNative.pushText(state, textOf(objects[id]));
				return 1;

			case 5:
				FluxVMNative.pushInteger(state, lengthOf(objects[id]));
				return 1;

			case 6:
				var other:Dynamic = toHaxe(1, 0);
				var target:Dynamic = objects[id];
				FluxVMNative.pushBoolean(state, target == other
					|| (Reflect.isEnumValue(target) && Reflect.isEnumValue(other) && Type.enumEq(target, other)));
				return 1;

			case 7: // for (const nota of notes)
				pushList(itemsOf(objects[id]));
				return 1;

			case 8: // una variable que el script no definió
				var name:String = FluxVMNative.toText(state, 1);
				var value:Dynamic = name != null ? host.vmGlobal(name) : UNKNOWN;
				if (value == UNKNOWN)
					return 0;
				push(value);
				return host.vmIsFixed(name, value) ? 3 : 1;

			case 9:
				return host.vmAssign(FluxVMNative.toText(state, 1), toHaxe(2, 0)) ? 1 : 0;

			case 10:
				pushList(id > 0 ? keysOf(objects[id]) : []);
				return 1;

			case 11: // super.metodo(...)
				var target:Dynamic = objects[id];
				var name:String = FluxVMNative.toText(state, 1);
				var args:Array<Dynamic> = collectArgs(2);
				push(Std.isOfType(target, IFluxVMObject) ? (target : IFluxVMObject).__fluxSuper(name, args) : callMethod(target, name, args));
				return 1;

			case 12: // class Jefe extends FlxSprite
				var args:Array<Dynamic> = collectArgs(1);
				push(extend(objects[id], args.shift(), args));
				return 1;

			case 13:
				var target:Dynamic = objects[id];
				if (Std.isOfType(target, IFluxVMObject))
				{
					var link:FluxVMLink = (target : IFluxVMObject).__fluxLink;
					if (link != null && link.vm == this)
						link.ref = FluxVMNative.ref(state, 1);
				}
				return 0;

			case 14:
				var text:String = FluxVMNative.toText(state, 1);
				if (id == 3)
					host.vmError(text, FluxVMNative.toText(state, 2), null);
				else
					host.vmPrint(id, text);
				return 0;

			case 15:
				var module:FluxVMModule = host.vmModule(FluxVMNative.toText(state, 1), FluxVMNative.toText(state, 2));
				if (module == null)
					return 0;
				FluxVMNative.pushText(state, module.path);
				FluxVMNative.pushText(state, module.code);
				return 2;

			case 16:
				if (id == 0)
				{
					var name:String = FluxVMNative.toText(state, 1);
					return name != null && host.vmGlobal(name) != UNKNOWN ? 1 : 0;
				}
				return hasKey(objects[id], toHaxe(1, 0)) ? 1 : 0;

			case 17:
				var cls:Dynamic = objects[id];
				return cls != null && Type.getInstanceFields(cls).contains(FluxVMNative.toText(state, 1)) ? 1 : 0;

			case 18: // valor instanceof Clase
				var value:Dynamic = toHaxe(1, 0);
				return value != null && isType(objects[id]) && !isEnum(objects[id]) && Std.isOfType(value, objects[id]) ? 1 : 0;

			case 19:
				host.vmListen(FluxVMNative.toText(state, 1));
				return 0;

			case 20:
				FluxVMNative.pushText(state, describe(objects[id]));
				return 1;
		}
		throw 'operación desconocida ($kind)';
	}

	/** Una lista nueva del script. */
	function pushList(items:Array<Dynamic>):Void
	{
		FluxVMNative.newList(state);
		for (item in items)
		{
			push(item);
			FluxVMNative.append(state, -2);
		}
	}

	// ------------------------------------------------------------------
	// Clases del script que heredan de una del juego
	// ------------------------------------------------------------------

	/** Las clases que se pueden heredar: nombre de la del juego -> la que la hereda por el script (ver FluxVMBridgeMacro). */
	public static var bridges:Map<String, Class<Dynamic>> = new Map();

	function extend(cls:Dynamic, methods:Array<Dynamic>, args:Array<Dynamic>):Dynamic
	{
		var name:String = isType(cls) ? Type.getClassName(cls) : null;
		var bridge:Class<Dynamic> = name != null ? bridges.get(name) : null;
		if (bridge == null)
			throw 'una clase del script no puede heredar de ${describe(cls)}';
		var link:FluxVMLink = new FluxVMLink(this, methods);
		var object:IFluxVMObject = Type.createInstance(bridge, args);
		object.__fluxLink = link;
		return object;
	}

	// ------------------------------------------------------------------
	// Campos y métodos
	// ------------------------------------------------------------------

	/** Deja el valor en la pila: 1. Si no lo tiene: 0. Si es un método: 2 (y se llama con el objeto). */
	function getField(target:Dynamic, key:Dynamic):Int
	{
		if (target == null || key == null)
			return 0;
		if (Std.isOfType(target, Array))
		{
			var list:Dynamic = target; // Dynamic: convertir un Array<Int> a Array<Dynamic> en C++ hace una copia
			var length:Int = list.length;
			if (Std.isOfType(key, Int))
			{
				var index:Int = key;
				if (index < 0 || index >= length)
					return 0;
				push(list[index]);
				return 1;
			}
			if (key != 'length')
				return LIST_METHODS.contains(key) ? 2 : 0;
			FluxVMNative.pushInteger(state, length);
			return 1;
		}
		if (Std.isOfType(target, IMap))
		{
			if (Std.isOfType(key, String) && MAP_METHODS.contains(key))
				return 2;
			var map:IMap<Dynamic, Dynamic> = target;
			var mapKey:Dynamic = keyFor(map, key);
			if (!map.exists(mapKey))
				return 0;
			push(map.get(mapKey));
			return 1;
		}
		var name:String = Std.string(key);
		if (isEnum(target))
		{
			var value:Dynamic = enumField(target, name);
			if (value == null)
				return 0;
			push(value);
			return 1;
		}
		if (Std.isOfType(target, FluxVMValue)) // un objeto de otro script
		{
			var value:Dynamic = (target : FluxVMValue).get(name);
			if (value == null)
				return 0;
			if (Reflect.isFunction(value))
				return 2;
			push(value);
			return 1;
		}
		var value:Dynamic = FluxFields.get(target, name);
		if (value == null)
		{
			if (!hasField(target, name))
				return 0;
			FluxVMNative.pushNull(state);
			return 1;
		}
		if (Reflect.isFunction(value) && refs.get(value) == null)
			return 2;
		push(value);
		return 1;
	}

	function setField(target:Dynamic, key:Dynamic, value:Dynamic):Bool
	{
		if (target == null || key == null)
			return false;
		if (Std.isOfType(target, Array))
		{
			var list:Dynamic = target;
			if (Std.isOfType(key, Int))
				list[(key : Int)] = value;
			else if (key == 'length')
				list.resize(value);
			else
				return false;
			return true;
		}
		if (Std.isOfType(target, IMap))
		{
			var map:IMap<Dynamic, Dynamic> = target;
			map.set(keyFor(map, key), value);
			return true;
		}
		var name:String = Std.string(key);
		if (Std.isOfType(target, FluxVMValue))
		{
			(target : FluxVMValue).set(name, value);
			return true;
		}
		if (hasField(target, name))
		{
			FluxFields.set(target, name, value);
			return true;
		}
		if (FluxFields.setter != null && FluxFields.setter(target, name, value))
			return true;
		if (isType(target) || Type.getClass(target) != null || Reflect.isEnumValue(target))
			return false; // no es suyo: queda en el script
		Reflect.setField(target, name, value);
		return true;
	}

	function hasKey(target:Dynamic, key:Dynamic):Bool
	{
		if (target == null || key == null)
			return false;
		if (Std.isOfType(target, Array))
		{
			var list:Dynamic = target;
			return key == 'length' || (Std.isOfType(key, Int) && (key : Int) >= 0 && (key : Int) < list.length);
		}
		if (Std.isOfType(target, IMap))
		{
			var map:IMap<Dynamic, Dynamic> = target;
			return map.exists(keyFor(map, key)) || (Std.isOfType(key, String) && MAP_METHODS.contains(key));
		}
		var name:String = Std.string(key);
		if (isEnum(target))
			return Type.getEnumConstructs(target).contains(name);
		return hasField(target, name) || FluxFields.get(target, name) != null;
	}

	static var fieldCache:Map<String, Map<String, Bool>> = new Map();

	/** El campo es de la clase del objeto (aunque esté en null). */
	static function hasField(target:Dynamic, name:String):Bool
	{
		var type:Bool = isType(target);
		var cls:Class<Dynamic> = type ? target : Type.getClass(target);
		if (cls == null)
			return Reflect.hasField(target, name);
		var key:String = (type ? 'class ' : '') + Type.getClassName(cls);
		var names:Map<String, Bool> = fieldCache.get(key);
		if (names == null)
		{
			names = new Map();
			var fields:Array<String> = type ? Type.getClassFields(cls) : Type.getInstanceFields(cls);
			for (field in fields)
				names.set(field, true);
			fieldCache.set(key, names);
		}
		// un campo que solo tiene get (get, never) aparece como get_nombre
		return names.exists(name) || names.exists('get_' + name) || names.exists('set_' + name);
	}

	function callMethod(target:Dynamic, name:String, args:Array<Dynamic>):Dynamic
	{
		if (Std.isOfType(target, Array))
			return callList(target, name, args);
		if (Std.isOfType(target, IMap))
			return callMap(target, name, args);
		if (Std.isOfType(target, FluxVMValue))
			return (target : FluxVMValue).call(name, args);
		if (isType(target) && name == 'new')
			return create(target, args);
		var fn:Dynamic = target != null ? FluxFields.get(target, name) : null;
		if (fn == null || !Reflect.isFunction(fn))
			throw '${describe(target)} no tiene la función "$name"';
		return Reflect.callMethod(target, fn, args);
	}

	function create(cls:Dynamic, args:Array<Dynamic>):Dynamic
	{
		if (isEnum(cls))
			throw '${describe(cls)} no se puede crear con new';
		return FluxFields.create(cls, args);
	}

	static function callList(target:Dynamic, name:String, args:Array<Dynamic>):Dynamic
	{
		#if js
		var list:Array<Dynamic> = target;
		switch (name) // en JavaScript estos no son métodos del Array: los agrega el compilador de Haxe
		{
			case 'remove':
				return list.remove(args[0]);
			case 'contains':
				return list.contains(args[0]);
			case 'copy':
				return list.copy();
			case 'insert':
				list.insert(args[0], args[1]);
				return null;
			case 'resize':
				list.resize(args[0]);
				return null;
			default:
		}
		#end
		var fn:Dynamic = Reflect.field(target, name);
		if (fn == null)
			throw 'una lista no tiene la función "$name"';
		return Reflect.callMethod(target, fn, args);
	}

	static final LIST_METHODS:Array<String> = [
		'push', 'pop', 'shift', 'unshift', 'splice', 'slice', 'concat', 'join', 'reverse', 'sort', 'remove', 'contains', 'insert', 'copy', 'resize',
		'indexOf', 'lastIndexOf', 'map', 'filter', 'toString'
	];

	static final MAP_METHODS:Array<String> = ['get', 'set', 'exists', 'has', 'remove', 'delete', 'keys', 'values', 'copy', 'toString', 'clear'];

	/** Los Map no se pueden usar con Reflect en C++. */
	static function callMap(map:IMap<Dynamic, Dynamic>, name:String, args:Array<Dynamic>):Dynamic
	{
		switch (name)
		{
			case 'get':
				return map.get(keyFor(map, args[0]));
			case 'set':
				map.set(keyFor(map, args[0]), args[1]);
				return map;
			case 'exists' | 'has':
				return map.exists(keyFor(map, args[0]));
			case 'remove' | 'delete':
				return map.remove(keyFor(map, args[0]));
			case 'keys':
				return [for (key in map.keys()) key];
			case 'values':
				return [for (value in map) value];
			case 'copy':
				return map.copy();
			case 'clear':
				map.clear();
				return null;
			case 'toString':
				return map.toString();
			default:
				throw 'un Map no tiene la función "$name"';
		}
	}

	/** La clave como la usa ese Map: en JavaScript, `mapa[5]` y `mapa['5']` son lo mismo. */
	static function keyFor(map:IMap<Dynamic, Dynamic>, key:Dynamic):Dynamic
	{
		if (Std.isOfType(map, haxe.ds.StringMap))
			return Std.string(key);
		if (Std.isOfType(map, haxe.ds.IntMap) && Std.isOfType(key, String))
			return Std.parseInt(key);
		return key;
	}

	/** Lo que recorre un `for`: los de una lista, un grupo de Flixel, un Map (como `[clave, valor]`) o un iterador. */
	public static function itemsOf(target:Dynamic):Array<Dynamic>
	{
		if (Std.isOfType(target, Array))
		{
			var list:Dynamic = target;
			return [for (i in 0...(list.length : Int)) list[i]];
		}
		if (Std.isOfType(target, IMap))
		{
			var map:IMap<Dynamic, Dynamic> = target;
			var pairs:Array<Dynamic> = [];
			for (key in map.keys())
				pairs.push([key, map.get(key)]);
			return pairs;
		}
		var members:Dynamic = Type.getClass(target) != null ? Reflect.getProperty(target, 'members') : null;
		if (Std.isOfType(members, Array))
			return [for (i in 0...(members.length : Int)) if (members[i] != null) members[i]];
		var iterator:Dynamic = target;
		if (!Reflect.isFunction(Reflect.field(iterator, 'hasNext')))
		{
			var make:Dynamic = Reflect.field(target, 'iterator');
			iterator = Reflect.isFunction(make) ? Reflect.callMethod(target, make, []) : null;
		}
		if (iterator == null)
			throw 'no se puede recorrer ${describe(target)}';
		var items:Array<Dynamic> = [];
		while (iterator.hasNext() && items.length < 1000000)
			items.push(iterator.next());
		return items;
	}

	/** Los nombres de sus campos (sin los métodos). */
	public static function keysOf(target:Dynamic):Array<Dynamic>
	{
		if (Std.isOfType(target, Array))
		{
			var list:Dynamic = target;
			return [for (i in 0...(list.length : Int)) Std.string(i)];
		}
		if (Std.isOfType(target, IMap))
			return [for (key in (target : IMap<Dynamic, Dynamic>).keys()) key];
		if (isEnum(target))
			return cast Type.getEnumConstructs(target);
		if (isType(target))
			return [
				for (name in Type.getClassFields(target)) if (!Reflect.isFunction(Reflect.field(target, name))) name
			];
		var cls:Class<Dynamic> = Type.getClass(target);
		if (cls == null)
			return cast Reflect.fields(target);
		return [
			for (name in Type.getInstanceFields(cls)) if (!Reflect.isFunction(Reflect.field(target, name))) name
		];
	}

	/** `FlxTextBorderStyle.OUTLINE`, o una función si el valor lleva parámetros. */
	static function enumField(type:Enum<Dynamic>, name:String):Dynamic
	{
		if (!Type.getEnumConstructs(type).contains(name))
			return null;
		try
			return Type.createEnum(type, name)
		catch (e:Dynamic)
			return Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic return Type.createEnum(type, name, args));
	}

	public static function isType(value:Dynamic):Bool
		return value != null && (Std.isOfType(value, Class) || Std.isOfType(value, Enum));

	static function isEnum(value:Dynamic):Bool
	{
		if (value == null || !Std.isOfType(value, Enum))
			return false;
		#if cpp // en hxcpp una clase también "es" un Enum
		var type:Class<Dynamic> = value;
		return untyped type.__IsEnum();
		#else
		return true;
		#end
	}

	static function lengthOf(target:Dynamic):Int
	{
		if (Std.isOfType(target, Array))
		{
			var list:Dynamic = target;
			return list.length;
		}
		if (Std.isOfType(target, IMap))
		{
			var count:Int = 0;
			for (key in (target : IMap<Dynamic, Dynamic>).keys())
				count++;
			return count;
		}
		var length:Dynamic = target != null ? Reflect.getProperty(target, 'length') : null;
		return Std.isOfType(length, Int) ? length : 0;
	}

	public static function describe(value:Dynamic):String
	{
		if (value == null)
			return 'null';
		if (isEnum(value))
			return Type.getEnumName(value);
		if (Std.isOfType(value, Class))
			return Type.getClassName(value);
		if (Std.isOfType(value, Array))
			return 'una lista';
		var cls:Class<Dynamic> = Type.getClass(value);
		return cls != null ? Type.getClassName(cls) : 'un objeto';
	}

	static function textOf(value:Dynamic):String
	{
		if (isType(value))
			return describe(value);
		if (Reflect.isFunction(value))
			return '[función del juego]';
		return Std.string(value);
	}

	public static function errorText(e:Dynamic):String
		return Std.isOfType(e, haxe.Exception) ? (e : haxe.Exception).message : Std.string(e);
}

private class FluxVMUnknown
{
	public function new() {}

	public function toString():String
		return 'UNKNOWN';
}
