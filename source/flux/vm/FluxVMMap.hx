package flux.vm;

/** Un mapa por identidad: dos objetos iguales pero distintos son dos claves (también con funciones, clases y listas). */
class FluxVMMap
{
	#if js
	var map:js.lib.Map<Dynamic, Int> = new js.lib.Map();

	public function new() {}

	public function get(key:Dynamic):Null<Int>
		return map.get(key);

	public function set(key:Dynamic, value:Int):Void
		map.set(key, value);

	public function remove(key:Dynamic):Void
		map.delete(key);
	#else
	var map:haxe.ds.ObjectMap<Dynamic, Int> = new haxe.ds.ObjectMap();

	public function new() {}

	public function get(key:Dynamic):Null<Int>
		return map.get(key);

	public function set(key:Dynamic, value:Int):Void
		map.set(key, value);

	public function remove(key:Dynamic):Void
		map.remove(key);
	#end
}
