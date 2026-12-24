package luaj;

/**
 * Las funciones de `haxe/luaj_haxe.h` (el puente con la VM). En JavaScript usa la VM compilada con
 * Emscripten (`globalThis.LuaJModule`, ver `herramientas/web.sh`).
 */
#if cpp
typedef LuaJState = cpp.RawPointer<cpp.Void>;

@:build(luaj.LuaJBuild.inject())
@:headerInclude('luaj_haxe.h')
@:keep
class LuaJNative
{
	public static inline function newState(id:Int, dialect:Int):LuaJState
		return untyped __cpp__('luaj_newstate({0}, {1})', id, dialect);

	public static inline function isNull(L:LuaJState):Bool
		return untyped __cpp__('({0} == NULL)', L);

	public static inline function close(L:LuaJState):Void
		untyped __cpp__('luaj_close({0})', L);

	public static inline function scriptId(L:LuaJState):Int
		return untyped __cpp__('luaj_scriptid({0})', L);

	public static function version():String
		return untyped __cpp__('::String::create(luaj_version())');

	public static function dialectOf(file:String):Int
		return untyped __cpp__('luaj_dialectof({0}.utf8_str())', file);

	public static function load(L:LuaJState, chunkname:String, source:String, mode:String):Int
		return untyped __cpp__('luaj_load({0}, {1}.utf8_str(), {2}.utf8_str(), -1, {3}.utf8_str())', L, chunkname, source, mode);

	public static inline function loadPrelude(L:LuaJState):Int
		return untyped __cpp__('luaj_loadprelude({0})', L);

	public static inline function pcall(L:LuaJState, nargs:Int, nresults:Int):Int
		return untyped __cpp__('luaj_pcall({0}, {1}, {2})', L, nargs, nresults);

	public static inline function newCall(L:LuaJState):Void
		untyped __cpp__('luaj_newcall({0})', L);

	public static inline function timeout(L:LuaJState, seconds:Float):Void
		untyped __cpp__('luaj_timeout({0}, {1})', L, seconds);

	public static inline function getTop(L:LuaJState):Int
		return untyped __cpp__('luaj_gettop({0})', L);

	public static inline function setTop(L:LuaJState, idx:Int):Void
		untyped __cpp__('luaj_settop({0}, {1})', L, idx);

	public static inline function absIndex(L:LuaJState, idx:Int):Int
		return untyped __cpp__('luaj_absindex({0}, {1})', L, idx);

	public static inline function checkStack(L:LuaJState, size:Int):Void
		untyped __cpp__('luaj_checkstack({0}, {1})', L, size);

	public static inline function type(L:LuaJState, idx:Int):Int
		return untyped __cpp__('luaj_type({0}, {1})', L, idx);

	public static inline function toBoolean(L:LuaJState, idx:Int):Bool
		return untyped __cpp__('(luaj_toboolean({0}, {1}) != 0)', L, idx);

	public static inline function toNumber(L:LuaJState, idx:Int):Float
		return untyped __cpp__('luaj_tonumber({0}, {1})', L, idx);

	public static function toText(L:LuaJState, idx:Int):String
	{
		var length:Int = -1;
		var chars:cpp.RawConstPointer<cpp.Char> = untyped __cpp__('luaj_tolstring({0}, {1}, &{2})', L, idx, length);
		if (length < 0)
			return null;
		return untyped __cpp__('::String::create({0}, {1})', chars, length);
	}

	public static inline function objectId(L:LuaJState, idx:Int):Int
		return untyped __cpp__('luaj_objectid({0}, {1})', L, idx);

	public static inline function functionId(L:LuaJState, idx:Int):Int
		return untyped __cpp__('luaj_functionid({0}, {1})', L, idx);

	public static inline function pushNil(L:LuaJState):Void
		untyped __cpp__('luaj_pushnil({0})', L);

	public static inline function pushBoolean(L:LuaJState, value:Bool):Void
		untyped __cpp__('luaj_pushboolean({0}, {1} ? 1 : 0)', L, value);

	public static inline function pushInteger(L:LuaJState, value:Int):Void
		untyped __cpp__('luaj_pushinteger({0}, {1})', L, value);

	public static inline function pushNumber(L:LuaJState, value:Float):Void
		untyped __cpp__('luaj_pushnumber({0}, {1})', L, value);

	public static function pushText(L:LuaJState, value:String):Void
		untyped __cpp__('luaj_pushstring({0}, {1}.utf8_str())', L, value);

	public static inline function pushValue(L:LuaJState, idx:Int):Void
		untyped __cpp__('luaj_pushvalue({0}, {1})', L, idx);

	public static inline function pushObject(L:LuaJState, id:Int):Void
		untyped __cpp__('luaj_pushobject({0}, {1})', L, id);

	public static inline function pushFunction(L:LuaJState, id:Int):Void
		untyped __cpp__('luaj_pushfunction({0}, {1})', L, id);

	public static inline function pushCached(L:LuaJState, id:Int):Bool
		return untyped __cpp__('(luaj_pushcached({0}, {1}) != 0)', L, id);

	public static function getGlobal(L:LuaJState, name:String):Int
		return untyped __cpp__('luaj_getglobal({0}, {1}.utf8_str())', L, name);

	public static function setGlobal(L:LuaJState, name:String):Void
		untyped __cpp__('luaj_setglobal({0}, {1}.utf8_str())', L, name);

	public static inline function ref(L:LuaJState, idx:Int):Int
		return untyped __cpp__('luaj_ref({0}, {1})', L, idx);

	public static inline function getRef(L:LuaJState, id:Int):Void
		untyped __cpp__('luaj_getref({0}, {1})', L, id);

	public static inline function unref(L:LuaJState, id:Int):Void
		untyped __cpp__('luaj_unref({0}, {1})', L, id);

	public static inline function newTable(L:LuaJState, narr:Int, nrec:Int):Void
		untyped __cpp__('luaj_newtable({0}, {1}, {2})', L, narr, nrec);

	public static inline function rawGetI(L:LuaJState, idx:Int, n:Int):Int
		return untyped __cpp__('luaj_rawgeti({0}, {1}, {2})', L, idx, n);

	public static inline function rawSetI(L:LuaJState, idx:Int, n:Int):Void
		untyped __cpp__('luaj_rawseti({0}, {1}, {2})', L, idx, n);

	public static function rawGetField(L:LuaJState, idx:Int, name:String):Int
		return untyped __cpp__('luaj_rawgetfield({0}, {1}, {2}.utf8_str())', L, idx, name);

	public static function rawSetField(L:LuaJState, idx:Int, name:String):Void
		untyped __cpp__('luaj_rawsetfield({0}, {1}, {2}.utf8_str())', L, idx, name);

	/** Si no hay, no deja nada en la pila y devuelve `LuaJ.TNIL`. */
	public static function getMetaField(L:LuaJState, idx:Int, name:String):Int
		return untyped __cpp__('luaj_getmetafield({0}, {1}, {2}.utf8_str())', L, idx, name);

	public static inline function rawLen(L:LuaJState, idx:Int):Int
		return untyped __cpp__('luaj_rawlen({0}, {1})', L, idx);

	public static inline function next(L:LuaJState, idx:Int):Bool
		return untyped __cpp__('(luaj_next({0}, {1}) != 0)', L, idx);

	public static inline function collect(L:LuaJState):Void
		untyped __cpp__('luaj_collect({0})', L);

	public static inline function memoryKB(L:LuaJState):Int
		return untyped __cpp__('luaj_memorykb({0})', L);
}
#elseif js
typedef LuaJState = Int;

class LuaJNative
{
	static var module(get, never):Dynamic;

	static inline function get_module():Dynamic
		return js.Lib.global.LuaJModule;

	/** Pasa un texto a la memoria de la VM mientras corre `f`. */
	static function withText<T>(texts:Array<String>, f:Array<Int>->T):T
	{
		var m:Dynamic = module;
		var pointers:Array<Int> = [];
		for (text in texts)
		{
			if (text == null)
			{
				pointers.push(0);
				continue;
			}
			var size:Int = m.lengthBytesUTF8(text) + 1;
			var pointer:Int = m._malloc(size);
			m.stringToUTF8(text, pointer, size);
			pointers.push(pointer);
		}
		var result:T = f(pointers);
		for (pointer in pointers)
			if (pointer != 0) m._free(pointer);
		return result;
	}

	public static function setCallbacks():Void
	{
		var m:Dynamic = module;
		m._luaj_setcallbacks(m.addFunction(@:privateAccess LuaJ.nativeDispatch, 'iiii'), m.addFunction(@:privateAccess LuaJ.nativeRelease, 'vii'));
	}

	public static function newState(id:Int, dialect:Int):LuaJState
		return module._luaj_newstate(id, dialect);

	public static inline function isNull(L:LuaJState):Bool
		return L == 0;

	public static function close(L:LuaJState):Void
		module._luaj_close(L);

	public static function scriptId(L:LuaJState):Int
		return module._luaj_scriptid(L);

	public static function version():String
		return module.UTF8ToString(module._luaj_version());

	public static function dialectOf(file:String):Int
		return withText([file], p -> module._luaj_dialectof(p[0]));

	public static function load(L:LuaJState, chunkname:String, source:String, mode:String):Int
		return withText([chunkname, source, mode], p -> module._luaj_load(L, p[0], p[1], -1, p[2]));

	public static function loadPrelude(L:LuaJState):Int
		return module._luaj_loadprelude(L);

	public static function pcall(L:LuaJState, nargs:Int, nresults:Int):Int
		return module._luaj_pcall(L, nargs, nresults);

	public static function newCall(L:LuaJState):Void
		module._luaj_newcall(L);

	public static function timeout(L:LuaJState, seconds:Float):Void
		module._luaj_timeout(L, seconds);

	public static function getTop(L:LuaJState):Int
		return module._luaj_gettop(L);

	public static function setTop(L:LuaJState, idx:Int):Void
		module._luaj_settop(L, idx);

	public static function absIndex(L:LuaJState, idx:Int):Int
		return module._luaj_absindex(L, idx);

	public static function checkStack(L:LuaJState, size:Int):Void
		module._luaj_checkstack(L, size);

	public static function type(L:LuaJState, idx:Int):Int
		return module._luaj_type(L, idx);

	public static function toBoolean(L:LuaJState, idx:Int):Bool
		return module._luaj_toboolean(L, idx) != 0;

	public static function toNumber(L:LuaJState, idx:Int):Float
		return module._luaj_tonumber(L, idx);

	public static function toText(L:LuaJState, idx:Int):String
	{
		var m:Dynamic = module;
		var size:Int = m._malloc(4);
		var chars:Int = m._luaj_tolstring(L, idx, size);
		var length:Int = m.getValue(size, 'i32');
		m._free(size);
		return length < 0 ? null : m.UTF8ToString(chars, length);
	}

	public static function objectId(L:LuaJState, idx:Int):Int
		return module._luaj_objectid(L, idx);

	public static function functionId(L:LuaJState, idx:Int):Int
		return module._luaj_functionid(L, idx);

	public static function pushNil(L:LuaJState):Void
		module._luaj_pushnil(L);

	public static function pushBoolean(L:LuaJState, value:Bool):Void
		module._luaj_pushboolean(L, value ? 1 : 0);

	public static function pushInteger(L:LuaJState, value:Int):Void
		module._luaj_pushinteger(L, value);

	public static function pushNumber(L:LuaJState, value:Float):Void
		module._luaj_pushnumber(L, value);

	public static function pushText(L:LuaJState, value:String):Void
		withText([value], p -> module._luaj_pushstring(L, p[0]));

	public static function pushValue(L:LuaJState, idx:Int):Void
		module._luaj_pushvalue(L, idx);

	public static function pushObject(L:LuaJState, id:Int):Void
		module._luaj_pushobject(L, id);

	public static function pushFunction(L:LuaJState, id:Int):Void
		module._luaj_pushfunction(L, id);

	public static function pushCached(L:LuaJState, id:Int):Bool
		return module._luaj_pushcached(L, id) != 0;

	public static function getGlobal(L:LuaJState, name:String):Int
		return withText([name], p -> module._luaj_getglobal(L, p[0]));

	public static function setGlobal(L:LuaJState, name:String):Void
		withText([name], p -> module._luaj_setglobal(L, p[0]));

	public static function ref(L:LuaJState, idx:Int):Int
		return module._luaj_ref(L, idx);

	public static function getRef(L:LuaJState, id:Int):Void
		module._luaj_getref(L, id);

	public static function unref(L:LuaJState, id:Int):Void
		module._luaj_unref(L, id);

	public static function newTable(L:LuaJState, narr:Int, nrec:Int):Void
		module._luaj_newtable(L, narr, nrec);

	public static function rawGetI(L:LuaJState, idx:Int, n:Int):Int
		return module._luaj_rawgeti(L, idx, n);

	public static function rawSetI(L:LuaJState, idx:Int, n:Int):Void
		module._luaj_rawseti(L, idx, n);

	public static function rawGetField(L:LuaJState, idx:Int, name:String):Int
		return withText([name], p -> module._luaj_rawgetfield(L, idx, p[0]));

	public static function rawSetField(L:LuaJState, idx:Int, name:String):Void
		withText([name], p -> module._luaj_rawsetfield(L, idx, p[0]));

	public static function getMetaField(L:LuaJState, idx:Int, name:String):Int
		return withText([name], p -> module._luaj_getmetafield(L, idx, p[0]));

	public static function rawLen(L:LuaJState, idx:Int):Int
		return module._luaj_rawlen(L, idx);

	public static function next(L:LuaJState, idx:Int):Bool
		return module._luaj_next(L, idx) != 0;

	public static function collect(L:LuaJState):Void
		module._luaj_collect(L);

	public static function memoryKB(L:LuaJState):Int
		return module._luaj_memorykb(L);
}
#end
