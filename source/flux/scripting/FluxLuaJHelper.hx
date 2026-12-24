package flux.scripting;

#if LUAJ_ALLOWED
/**
 * De acá salen las funciones y las clases que un script de LuaJ comparte con los otros lenguajes
 * (`makeSprite`, `make3DScene`, `FlxColor`...): es un FluxScript vacío con el preset del engine.
 *
 * Lo que esas funciones le avisan al script (onTweenCompleted, onTimerCompleted...) le llega al de LuaJ.
 */
class FluxLuaJHelper extends fluxscript.FluxScript
{
	public var owner(default, null):FluxLuaJ;

	public function new(owner:FluxLuaJ)
	{
		super('', owner.origin, null, false);
		this.owner = owner;
		modFolder = owner.modFolder;
		onError = message -> owner.showError(message);
		onWarning = message -> owner.warning(message);
		onPrint = message -> FluxLuaJHooks.showText(owner, message, 0xFFFFFFFF);
	}

	override public function call(name:String, ?args:Array<Dynamic>):Dynamic
		return owner == null ? null : owner.call(name, args);

	override public function exists(name:String):Bool
		return owner != null && owner.exists(name);
}
#end
