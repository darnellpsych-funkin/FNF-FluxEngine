package flux.vm;

/**
 * Las funciones de `native/fluxvm_api.h` (el puente con las máquinas virtuales de JavaScript, Python y AngelScript). En el
 * navegador usa la versión compilada con Emscripten (`globalThis.FluxVMModule`, ver `native/web.sh`).
 */
#if cpp
typedef FluxVMState = cpp.RawPointer<cpp.Void>;

@:build(flux.vm.FluxVMBuild.inject())
@:headerInclude('fluxvm_api.h')
@:keep
class FluxVMNative
{
	public static inline function create(language:Int, id:Int):FluxVMState
		return untyped __cpp__('fluxvm_new({0}, {1})', language, id);

	public static inline function isNull(vm:FluxVMState):Bool
		return untyped __cpp__('({0} == NULL)', vm);

	public static function version(language:Int):String
		return untyped __cpp__('::String::create(fluxvm_version({0}))', language);

	public static function toText(vm:FluxVMState, idx:Int):String
	{
		var length:Int = -1;
		var chars:cpp.RawConstPointer<cpp.Char> = untyped __cpp__('fluxvm_tostring({0}, {1}, &{2})', vm, idx, length);
		if (length < 0)
			return null;
		return untyped __cpp__('::String::create({0}, {1})', chars, length);
	}

	public static inline function close(vm:FluxVMState):Void
		untyped __cpp__('fluxvm_close({0})', vm);

	public static inline function scriptId(vm:FluxVMState):Int
		return untyped __cpp__('fluxvm_scriptid({0})', vm);

	public static inline function timeout(vm:FluxVMState, seconds:Float):Void
		untyped __cpp__('fluxvm_timeout({0}, {1})', vm, seconds);

	/** 0: bien, con el resultado arriba; si no, el mensaje y por dónde pasó. */
	public static function run(vm:FluxVMState, name:String, source:String, mode:Int):Int
		return untyped __cpp__('fluxvm_run({0}, {1}.utf8_str(), {2}.utf8_str(), {3})', vm, name, source, mode);

	public static inline function call(vm:FluxVMState, nargs:Int):Int
		return untyped __cpp__('fluxvm_call({0}, {1})', vm, nargs);

	public static function callMethod(vm:FluxVMState, name:String, nargs:Int):Int
		return untyped __cpp__('fluxvm_callmethod({0}, {1}.utf8_str(), {2})', vm, name, nargs);

	public static inline function jobs(vm:FluxVMState):Void
		untyped __cpp__('fluxvm_jobs({0})', vm);

	public static inline function getTop(vm:FluxVMState):Int
		return untyped __cpp__('fluxvm_gettop({0})', vm);

	public static inline function setTop(vm:FluxVMState, idx:Int):Void
		untyped __cpp__('fluxvm_settop({0}, {1})', vm, idx);

	public static inline function type(vm:FluxVMState, idx:Int):Int
		return untyped __cpp__('fluxvm_type({0}, {1})', vm, idx);

	public static inline function toBoolean(vm:FluxVMState, idx:Int):Bool
		return untyped __cpp__('(fluxvm_toboolean({0}, {1}) != 0)', vm, idx);

	public static inline function toNumber(vm:FluxVMState, idx:Int):Float
		return untyped __cpp__('fluxvm_tonumber({0}, {1})', vm, idx);

	public static inline function objectId(vm:FluxVMState, idx:Int):Int
		return untyped __cpp__('fluxvm_objectid({0}, {1})', vm, idx);

	public static inline function pushNull(vm:FluxVMState):Void
		untyped __cpp__('fluxvm_pushnull({0})', vm);

	public static inline function pushBoolean(vm:FluxVMState, value:Bool):Void
		untyped __cpp__('fluxvm_pushboolean({0}, {1} ? 1 : 0)', vm, value);

	public static inline function pushInteger(vm:FluxVMState, value:Int):Void
		untyped __cpp__('fluxvm_pushinteger({0}, {1})', vm, value);

	public static inline function pushNumber(vm:FluxVMState, value:Float):Void
		untyped __cpp__('fluxvm_pushnumber({0}, {1})', vm, value);

	public static function pushText(vm:FluxVMState, value:String):Void
		untyped __cpp__('fluxvm_pushstring({0}, {1}.utf8_str())', vm, value);

	public static inline function pushValue(vm:FluxVMState, idx:Int):Void
		untyped __cpp__('fluxvm_pushvalue({0}, {1})', vm, idx);

	public static inline function pushObject(vm:FluxVMState, id:Int, kind:Int):Void
		untyped __cpp__('fluxvm_pushobject({0}, {1}, {2})', vm, id, kind);

	public static inline function pushCached(vm:FluxVMState, id:Int):Bool
		return untyped __cpp__('(fluxvm_pushcached({0}, {1}) != 0)', vm, id);

	public static function getGlobal(vm:FluxVMState, name:String):Int
		return untyped __cpp__('fluxvm_getglobal({0}, {1}.utf8_str())', vm, name);

	public static function setGlobal(vm:FluxVMState, name:String):Void
		untyped __cpp__('fluxvm_setglobal({0}, {1}.utf8_str())', vm, name);

	public static inline function ref(vm:FluxVMState, idx:Int):Int
		return untyped __cpp__('fluxvm_ref({0}, {1})', vm, idx);

	public static inline function getRef(vm:FluxVMState, id:Int):Void
		untyped __cpp__('fluxvm_getref({0}, {1})', vm, id);

	public static inline function unref(vm:FluxVMState, id:Int):Void
		untyped __cpp__('fluxvm_unref({0}, {1})', vm, id);

	public static inline function newList(vm:FluxVMState):Void
		untyped __cpp__('fluxvm_newlist({0})', vm);

	public static inline function newMap(vm:FluxVMState):Void
		untyped __cpp__('fluxvm_newmap({0})', vm);

	public static inline function length(vm:FluxVMState, idx:Int):Int
		return untyped __cpp__('fluxvm_length({0}, {1})', vm, idx);

	public static inline function getIndex(vm:FluxVMState, idx:Int, i:Int):Void
		untyped __cpp__('fluxvm_geti({0}, {1}, {2})', vm, idx, i);

	public static inline function append(vm:FluxVMState, idx:Int):Void
		untyped __cpp__('fluxvm_append({0}, {1})', vm, idx);

	public static function getKey(vm:FluxVMState, idx:Int, key:String):Int
		return untyped __cpp__('fluxvm_getkey({0}, {1}, {2}.utf8_str())', vm, idx, key);

	public static function setKey(vm:FluxVMState, idx:Int, key:String):Void
		untyped __cpp__('fluxvm_setkey({0}, {1}, {2}.utf8_str())', vm, idx, key);

	public static inline function keys(vm:FluxVMState, idx:Int):Void
		untyped __cpp__('fluxvm_keys({0}, {1})', vm, idx);

	public static inline function collect(vm:FluxVMState):Void
		untyped __cpp__('fluxvm_collect({0})', vm);

	public static inline function memoryKB(vm:FluxVMState):Int
		return untyped __cpp__('fluxvm_memorykb({0})', vm);
}
#elseif js
typedef FluxVMState = Int;

class FluxVMNative
{
	static var module(get, never):Dynamic;

	static inline function get_module():Dynamic
		return js.Lib.global.FluxVMModule;

	public static function available():Bool
		return module != null;

	/** Pasa un texto a la memoria de la máquina virtual mientras corre `f`. */
	static function withText<T>(texts:Array<String>, f:Array<Int>->T):T
	{
		var m:Dynamic = module;
		var pointers:Array<Int> = [];
		for (text in texts)
		{
			var size:Int = m.lengthBytesUTF8(text) + 1;
			var pointer:Int = m._malloc(size);
			m.stringToUTF8(text, pointer, size);
			pointers.push(pointer);
		}
		var result:T = f(pointers);
		for (pointer in pointers)
			m._free(pointer);
		return result;
	}

	public static function setCallbacks():Void
	{
		var m:Dynamic = module;
		m._fluxvm_setcallbacks(m.addFunction(@:privateAccess FluxVM.nativeDispatch, 'iiii'), m.addFunction(@:privateAccess FluxVM.nativeRelease, 'vii'));
	}

	public static function create(language:Int, id:Int):FluxVMState
		return module._fluxvm_new(language, id);

	public static inline function isNull(vm:FluxVMState):Bool
		return vm == 0;

	public static function version(language:Int):String
		return module.UTF8ToString(module._fluxvm_version(language));

	public static function toText(vm:FluxVMState, idx:Int):String
	{
		var m:Dynamic = module;
		var size:Int = m._malloc(4);
		var chars:Int = m._fluxvm_tostring(vm, idx, size);
		var length:Int = m.getValue(size, 'i32');
		m._free(size);
		return length < 0 ? null : m.UTF8ToString(chars, length);
	}

	public static function close(vm:FluxVMState):Void
		module._fluxvm_close(vm);

	public static function scriptId(vm:FluxVMState):Int
		return module._fluxvm_scriptid(vm);

	public static function timeout(vm:FluxVMState, seconds:Float):Void
		module._fluxvm_timeout(vm, seconds);

	public static function run(vm:FluxVMState, name:String, source:String, mode:Int):Int
		return withText([name, source], p -> module._fluxvm_run(vm, p[0], p[1], mode));

	public static function call(vm:FluxVMState, nargs:Int):Int
		return module._fluxvm_call(vm, nargs);

	public static function callMethod(vm:FluxVMState, name:String, nargs:Int):Int
		return withText([name], p -> module._fluxvm_callmethod(vm, p[0], nargs));

	public static function jobs(vm:FluxVMState):Void
		module._fluxvm_jobs(vm);

	public static function getTop(vm:FluxVMState):Int
		return module._fluxvm_gettop(vm);

	public static function setTop(vm:FluxVMState, idx:Int):Void
		module._fluxvm_settop(vm, idx);

	public static function type(vm:FluxVMState, idx:Int):Int
		return module._fluxvm_type(vm, idx);

	public static function toBoolean(vm:FluxVMState, idx:Int):Bool
		return module._fluxvm_toboolean(vm, idx) != 0;

	public static function toNumber(vm:FluxVMState, idx:Int):Float
		return module._fluxvm_tonumber(vm, idx);

	public static function objectId(vm:FluxVMState, idx:Int):Int
		return module._fluxvm_objectid(vm, idx);

	public static function pushNull(vm:FluxVMState):Void
		module._fluxvm_pushnull(vm);

	public static function pushBoolean(vm:FluxVMState, value:Bool):Void
		module._fluxvm_pushboolean(vm, value ? 1 : 0);

	public static function pushInteger(vm:FluxVMState, value:Int):Void
		module._fluxvm_pushinteger(vm, value);

	public static function pushNumber(vm:FluxVMState, value:Float):Void
		module._fluxvm_pushnumber(vm, value);

	public static function pushText(vm:FluxVMState, value:String):Void
		withText([value], p -> module._fluxvm_pushstring(vm, p[0]));

	public static function pushValue(vm:FluxVMState, idx:Int):Void
		module._fluxvm_pushvalue(vm, idx);

	public static function pushObject(vm:FluxVMState, id:Int, kind:Int):Void
		module._fluxvm_pushobject(vm, id, kind);

	public static function pushCached(vm:FluxVMState, id:Int):Bool
		return module._fluxvm_pushcached(vm, id) != 0;

	public static function getGlobal(vm:FluxVMState, name:String):Int
		return withText([name], p -> module._fluxvm_getglobal(vm, p[0]));

	public static function setGlobal(vm:FluxVMState, name:String):Void
		withText([name], p -> module._fluxvm_setglobal(vm, p[0]));

	public static function ref(vm:FluxVMState, idx:Int):Int
		return module._fluxvm_ref(vm, idx);

	public static function getRef(vm:FluxVMState, id:Int):Void
		module._fluxvm_getref(vm, id);

	public static function unref(vm:FluxVMState, id:Int):Void
		module._fluxvm_unref(vm, id);

	public static function newList(vm:FluxVMState):Void
		module._fluxvm_newlist(vm);

	public static function newMap(vm:FluxVMState):Void
		module._fluxvm_newmap(vm);

	public static function length(vm:FluxVMState, idx:Int):Int
		return module._fluxvm_length(vm, idx);

	public static function getIndex(vm:FluxVMState, idx:Int, i:Int):Void
		module._fluxvm_geti(vm, idx, i);

	public static function append(vm:FluxVMState, idx:Int):Void
		module._fluxvm_append(vm, idx);

	public static function getKey(vm:FluxVMState, idx:Int, key:String):Int
		return withText([key], p -> module._fluxvm_getkey(vm, idx, p[0]));

	public static function setKey(vm:FluxVMState, idx:Int, key:String):Void
		withText([key], p -> module._fluxvm_setkey(vm, idx, p[0]));

	public static function keys(vm:FluxVMState, idx:Int):Void
		module._fluxvm_keys(vm, idx);

	public static function collect(vm:FluxVMState):Void
		module._fluxvm_collect(vm);

	public static function memoryKB(vm:FluxVMState):Int
		return module._fluxvm_memorykb(vm);
}
#end
