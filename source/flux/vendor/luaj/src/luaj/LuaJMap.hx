package luaj;

/**
 * Un mapa con objetos como claves.
 *
 * En JavaScript no es el de Haxe porque ese anota un número en cada objeto, y una clase que extiende a
 * otra encuentra el número de la de arriba (`FlxText` sería `FlxSprite`).
 */
#if js
class LuaJMap<V>
{
	var map:js.lib.Map<Dynamic, V> = new js.lib.Map();

	public function new() {}

	public inline function get(key:Dynamic):Null<V>
		return map.get(key);

	public inline function set(key:Dynamic, value:V):Void
		map.set(key, value);

	public inline function exists(key:Dynamic):Bool
		return map.has(key);

	public inline function remove(key:Dynamic):Bool
		return map.delete(key);
}
#else
typedef LuaJMap<V> = haxe.ds.ObjectMap<Dynamic, V>;
#end
