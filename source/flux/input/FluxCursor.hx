package flux.input;

import openfl.display.BitmapData;
import openfl.ui.Mouse;
import openfl.ui.MouseCursor;

/**
 * Flux Engine: el cursor del mouse cambia según lo que hay abajo: una mano sobre los botones, un puño al arrastrar, la barra de
 * escribir en los textos, una lupa al acercar o alejar en los editores, un reloj de arena mientras carga.
 *
 * Lo que está abajo del mouse avisa en cada cuadro con `FluxCursor.want(FluxCursor.HAND)` o `FluxCursor.over(sprite, camera)`;
 * si nadie dice nada, es la flecha. Un script también puede: `want('hand')`.
 *
 * Los dibujos están en `images/cursor/` y son de SKEngine; un mod los cambia con los suyos (40 x 40, el mismo nombre). En SK
 * Options > Pantalla se elige su tamaño, o usar los cursores del sistema.
 *
 * La idea viene de Cheetah Engine (https://github.com/Cheetahbrawl291/FNFCheetahEngine, licencia Apache 2.0,
 * source/backend/CursorManager.hx), de Cheetah e IamDanteDev. Está hecho de nuevo, con otros dibujos.
 */
class FluxCursor
{
	public static inline var NORMAL:String = 'normal';
	public static inline var HAND:String = 'hand';
	public static inline var GRAB:String = 'grab';
	public static inline var TEXT:String = 'text';
	public static inline var WAIT:String = 'wait';
	public static inline var BLOCKED:String = 'blocked';
	public static inline var ZOOM_IN:String = 'zoomIn';
	public static inline var ZOOM_OUT:String = 'zoomOut';
	public static inline var MOVE:String = 'move';

	/** De menor a mayor: si en un cuadro piden varios, vale el último de esta lista. */
	static final ORDER:Array<String> = [NORMAL, HAND, TEXT, BLOCKED, MOVE, GRAB, ZOOM_IN, ZOOM_OUT, WAIT];
	/** El punto de cada dibujo que marca dónde está el mouse. */
	static final SPOTS:Map<String, Array<Int>> = [
		NORMAL => [4, 3], HAND => [16, 3], GRAB => [19, 18], TEXT => [20, 20], WAIT => [20, 20], BLOCKED => [20, 20], ZOOM_IN => [16, 16], ZOOM_OUT => [16, 16], MOVE => [20, 20]
	];
	static final SYSTEM:Map<String, String> = [NORMAL => 'arrow', HAND => 'button', GRAB => 'hand', TEXT => 'ibeam', WAIT => 'wait', MOVE => 'move'];

	static var wanted:String = NORMAL;
	static var shown:String = null;
	static var zoomStyle:String = null;
	static var zoomTime:Float = 0;
	static var lastZoom:Float = -1;
	static var lastState:flixel.FlxState = null;

	public static function init():Void
		FlxG.signals.postUpdate.add(update);

	/** Pide un cursor para este cuadro. */
	public static function want(style:String):Void
		if (ORDER.indexOf(style) > ORDER.indexOf(wanted)) wanted = style;

	/** Pide un cursor si el mouse está sobre un objeto. Devuelve si está. */
	public static function over(object:flixel.FlxBasic, ?camera:FlxCamera, style:String = HAND):Bool
	{
		if (!FlxG.mouse.visible || object == null || !object.visible || !FlxG.mouse.overlaps(object, camera)) return false;
		want(style);
		return true;
	}

	/** Se acercó o se alejó algo: la lupa queda un momento. */
	public static function zoomed(closer:Bool):Void
	{
		zoomStyle = closer ? ZOOM_IN : ZOOM_OUT;
		zoomTime = 0.25;
	}

	/** SK Options > Pantalla: otro tamaño, o los del sistema. */
	public static function apply():Void
	{
		shown = null;
		FlxG.mouse.useSystemCursor = ClientPrefs.data.systemCursor;
		update();
	}

	static function update():Void
	{
		var state:flixel.FlxState = FlxG.state;
		if (state != lastState)
		{
			// un mod puede tener los suyos, y Paths puede haber borrado el dibujo
			lastState = state;
			lastZoom = -1;
			shown = null;
			if (FlxG.mouse.useSystemCursor != ClientPrefs.data.systemCursor) FlxG.mouse.useSystemCursor = ClientPrefs.data.systemCursor;
		}
		if (!FlxG.mouse.visible)
		{
			wanted = NORMAL;
			return;
		}

		if (Std.isOfType(state, states.LoadingState)) want(WAIT);
		watchZoom(state);
		if (zoomTime > 0)
		{
			zoomTime -= FlxG.elapsed;
			want(zoomStyle);
		}
		if (wanted != shown) show(wanted);
		wanted = NORMAL;
	}

	// los editores de Psych acercan la cámara principal
	static function watchZoom(state:flixel.FlxState):Void
	{
		var zoom:Float = FlxG.camera != null ? FlxG.camera.zoom : 1;
		if (lastZoom > 0 && Math.abs(zoom - lastZoom) > 0.0005 && Type.getClassName(Type.getClass(state)).startsWith('states.editors.')) zoomed(zoom > lastZoom);
		lastZoom = zoom;
	}

	static function show(style:String):Void
	{
		shown = style;
		if (ClientPrefs.data.systemCursor)
		{
			var cursor:MouseCursor = SYSTEM.exists(style) ? SYSTEM.get(style) : 'arrow';
			Mouse.cursor = cursor;
			return;
		}
		// (con la textura en la placa de video no se puede dibujar: allowGPU en false)
		var graphic = Paths.image('cursor/$style', null, false);
		var picture:BitmapData = graphic != null ? graphic.bitmap : null;
		if (picture == null) return;
		var size:Float = Math.max(50, Math.min(300, ClientPrefs.data.cursorSize)) / 100;
		var spot:Array<Int> = SPOTS.get(style);
		FlxG.mouse.load(picture.clone(), size, -Std.int(spot[0] * size), -Std.int(spot[1] * size));
		@:privateAccess if (FlxG.mouse.cursor != null) FlxG.mouse.cursor.smoothing = size != 1;
	}
}
