package flux.pslice;

#if FLUX_PSLICE
import flux.pslice.PSliceClasses;
import flixel.FlxObject;
#if LUA_ALLOWED
import psychlua.FunkinLua;
#end
import psychlua.LuaUtils;

/**
 * Las funciones de celular de P-Slice (`touchJustPressed`, `addTouchPad`, `extraHintPressed`, `vibrate`...), para los mods que
 * también se hicieron para el teléfono. En la PC tocar la pantalla es hacer clic, los botones de pantalla no están (nunca están
 * apretados) y vibrar no hace nada: el mod sigue con el teclado en vez de fallar.
 */
class PSliceMobile
{
	/** Funciones que en la PC no hacen nada. */
	static final NOTHING:Array<String> = ['addTouchPad', 'removeTouchPad', 'addTouchPadCamera', 'vibrate'];

	/** Botones que solo están en la pantalla del celular: nunca apretados. */
	static final NEVER:Array<String> = [
		'extraHintPressed', 'extraHintJustPressed', 'extraHintJustReleased', 'extraButtonPressed', 'extraButtonJustPressed', 'extraButtonJustReleased',
		'touchPadPressed', 'touchPadJustPressed', 'touchPadJustReleased'
	];

	/** ...y siempre sueltos. */
	static final ALWAYS:Array<String> = ['extraHintReleased', 'extraButtonReleased', 'touchPadReleased'];

	static function each(set:String->Dynamic->Void):Void
	{
		for (name in NOTHING)
			set(name, Reflect.makeVarArgs(function(_:Array<Dynamic>):Dynamic return null));
		for (name in NEVER)
			set(name, function(?button:Dynamic):Bool return false);
		for (name in ALWAYS)
			set(name, function(?button:Dynamic):Bool return true);
	}

	/** Las de los `.hx` y los scripts de Flux (P-Slice solo pone las de los botones). */
	public static function presetFor(set:String->Dynamic->Void):Void
	{
		each(set);
		set('StorageUtil', PSliceStorage);
		set('TouchUtil', PSliceTouch);
	}

	#if LUA_ALLOWED
	public static function implement(funk:FunkinLua):Void
	{
		each(function(name:String, value:Dynamic) funk.addLocalCallback(name, value));
		funk.set('mobileC', false);
		funk.set('mobileControlsMode', 'hitbox');

		funk.addLocalCallback('touchJustPressed', function():Bool return PSliceTouch.justPressed);
		funk.addLocalCallback('touchPressed', function():Bool return PSliceTouch.pressed);
		funk.addLocalCallback('touchJustReleased', function():Bool return PSliceTouch.justReleased);
		funk.addLocalCallback('touchReleased', function():Bool return PSliceTouch.released);

		var states:Map<String, Void->Bool> = [
			'touchJustPressed' => () -> PSliceTouch.justPressed,
			'touchPressed' => () -> PSliceTouch.pressed,
			'touchJustReleased' => () -> PSliceTouch.justReleased,
			'touchReleased' => () -> PSliceTouch.released,
			'touchOverlaps' => () -> true
		];
		for (name => state in states)
		{
			funk.addLocalCallback(name + 'Object', function(object:String, ?camera:String):Bool return over(name + 'Object', object, camera, false) && state());
			funk.addLocalCallback(name + 'ObjectComplex', function(object:String, ?camera:String):Bool return over(name + 'ObjectComplex', object, camera, true) && state());
		}
	}

	static function over(func:String, name:String, camera:String, complex:Bool):Bool
	{
		var object:Dynamic = LuaUtils.getObjectDirectly(name);
		if (!Std.isOfType(object, FlxObject))
		{
			FunkinLua.luaTrace('$func: $name does not exist.');
			return false;
		}
		var view:FlxCamera = camera != null && camera.length > 0 ? LuaUtils.cameraFromString(camera) : null;
		return complex ? PSliceTouch.overlapsComplex(object, view) : PSliceTouch.overlaps(object, view);
	}
	#end
}
#end
