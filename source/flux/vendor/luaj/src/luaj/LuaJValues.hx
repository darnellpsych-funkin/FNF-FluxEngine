package luaj;

/** Una función de Haxe devuelve uno de estos para que el script reciba varios valores: `local a, b = f()`. */
class LuaJValues
{
	public var list:Array<Dynamic>;

	public function new(list:Array<Dynamic>)
		this.list = list;
}
