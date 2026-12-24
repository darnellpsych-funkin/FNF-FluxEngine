package luaj;

import haxe.Constraints.IMap;

/** El estado de un `for k, v in objetoDeHaxe do`. */
@:keep
class LuaJIterator
{
	public var key:Dynamic = null;
	public var value:Dynamic = null;

	var list:Dynamic = null; // Dynamic: así no se copia un Array<Int> o Array<FlxSprite>
	var keys:Array<Dynamic> = null;
	var values:Array<Dynamic> = null;
	var iterator:Dynamic = null;
	var position:Int = 0;

	function new() {}

	/** `null` si no se puede recorrer. */
	public static function of(target:Dynamic):LuaJIterator
	{
		if (target == null || Std.isOfType(target, Class) || Std.isOfType(target, Enum))
			return null;
		var it:LuaJIterator = new LuaJIterator();
		if (Std.isOfType(target, Array))
		{
			it.list = target;
			return it;
		}
		if (Std.isOfType(target, IMap))
		{
			var map:IMap<Dynamic, Dynamic> = target;
			it.keys = [];
			it.values = [];
			for (k in map.keys())
			{
				it.keys.push(k);
				it.values.push(map.get(k));
			}
			return it;
		}
		var members:Dynamic = Type.getClass(target) == null ? null : Reflect.getProperty(target, 'members');
		if (members != null && Std.isOfType(members, Array)) // un grupo de Flixel: los que hay
		{
			var all:Dynamic = members;
			var found:Array<Dynamic> = [];
			var length:Int = all.length;
			for (i in 0...length)
				if (all[i] != null) found.push(all[i]);
			it.list = found;
			return it;
		}
		var iteratorFn:Dynamic = Reflect.getProperty(target, 'iterator');
		if (iteratorFn != null && Reflect.isFunction(iteratorFn))
		{
			it.iterator = Reflect.callMethod(target, iteratorFn, []);
			return it;
		}
		if (Reflect.hasField(target, 'hasNext') && Reflect.hasField(target, 'next'))
		{
			it.iterator = target;
			return it;
		}
		if (Type.getClass(target) == null && Type.typeof(target) == TObject)
		{
			it.keys = [];
			it.values = [];
			for (field in Reflect.fields(target))
			{
				it.keys.push(field);
				it.values.push(Reflect.field(target, field));
			}
			return it;
		}
		return null;
	}

	/** Pasa al siguiente. `false` si no hay más. */
	public function advance():Bool
	{
		if (list != null)
		{
			var length:Int = list.length;
			if (position >= length)
				return false;
			value = list[position];
			position++;
			key = position;
			return true;
		}
		if (iterator != null)
		{
			if (!iterator.hasNext())
				return false;
			value = iterator.next();
			position++;
			key = position;
			return true;
		}
		if (position >= keys.length)
			return false;
		key = keys[position];
		value = values[position];
		position++;
		return true;
	}
}
