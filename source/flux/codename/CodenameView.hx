package flux.codename;

#if FLUX_CODENAME
/**
 * Flux Engine: un objeto de Codename Engine que en Psych no existe (una `StrumLine`, `Conductor`, `Options`...), como lo ven los
 * scripts: cada campo sale de `getMember`.
 */
class CodenameView #if FLUX_CODENAME_SCRIPTS implements flux.vendor.hsimproved.IHScriptCustomBehaviour #end
{
	public function new() {}

	public function getMember(name:String):Dynamic
		return null;

	/** Devuelve false si ese campo no se puede cambiar. */
	public function setMember(name:String, value:Dynamic):Bool
		return false;

	public function hget(name:String):Dynamic
		return getMember(name);

	public function hset(name:String, value:Dynamic):Dynamic
	{
		setMember(name, value);
		return value;
	}
}

/** Una lista con `members`, `length` y `forEach`, como un `FlxTypedGroup`. */
class CodenameList extends CodenameView
{
	public var members:Array<Dynamic>;

	public function new(members:Array<Dynamic>)
	{
		super();
		this.members = members;
	}

	/** `for (strumLine in strumLines)` */
	@:keep
	public function iterator():Iterator<Dynamic>
		return members.iterator();

	override public function getMember(name:String):Dynamic
	{
		return switch (name)
		{
			case 'members': members;
			case 'length': members.length;
			case 'iterator': iterator;
			case 'forEach' | 'forEachAlive' | 'forEachExists' | 'forEachOfType': forEach;
			case 'indexOf': function(member:Dynamic):Int return members.indexOf(member);
			case 'getFirstAlive' | 'getFirstExisting': function():Dynamic return members[0];
			case 'countLiving': function():Int return members.length;
			case 'sort': function(?_:Dynamic, ?_:Dynamic) {}; // ya vienen ordenadas
			default: null;
		}
	}

	function forEach(a:Dynamic, ?b:Dynamic):Void
	{
		var work:Dynamic = Reflect.isFunction(a) ? a : b;
		if (work == null) return;
		for (member in members.copy())
			if (member != null) Reflect.callMethod(null, work, [member]);
	}
}

/** `onHit` y `onMiss` de una `strumLine`: funciones que se llaman con el evento. */
@:keep
class CodenameSignal
{
	var listeners:Array<Dynamic> = [];

	public function new() {}

	public function add(listener:Dynamic):Void
		if (listener != null) listeners.push(listener);

	public function addOnce(listener:Dynamic):Void
	{
		var once:Dynamic = null;
		once = function(event:Dynamic) {
			remove(once);
			Reflect.callMethod(null, listener, [event]);
		};
		add(once);
	}

	public function remove(listener:Dynamic):Void
		listeners = [for (other in listeners) if (!Reflect.compareMethods(other, listener)) other];

	public function removeAll():Void
		listeners = [];

	public function dispatch(event:Dynamic):Void
	{
		if (listeners.length == 0) return;
		for (listener in listeners.copy()) Reflect.callMethod(null, listener, [event]);
	}
}
#end
