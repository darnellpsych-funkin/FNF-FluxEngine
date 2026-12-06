package flux.options;

import openfl.events.KeyboardEvent;
import openfl.ui.Keyboard;

/**
 * Flux Engine: pantalla completa.
 *
 * - **F11** en cualquier menú o canción. La tecla se escucha en el stage (no con `FlxG.keys`), así funciona aunque
 *   un estado apague el teclado de Flixel, y mantenerla apretada no la prende y apaga varias veces.
 * - **Flux Options > Pantalla > Pantalla completa**, para los teclados de laptop donde F11 necesita Fn.
 * - **Alt+Enter** ya lo hace Lime en Windows y Linux.
 *
 * Se guarda para la próxima vez en `FlxG.save.data.fullscreen`, como en Psych.
 */
class FluxFullscreen
{
	static var keyDown:Bool = false;
	static var wasMaximized:Bool = false;

	/** Desde Main, después de crear el juego. */
	public static function init():Void
	{
		#if desktop
		FlxG.stage.addEventListener(KeyboardEvent.KEY_DOWN, function(event:KeyboardEvent)
		{
			if (event.keyCode != Keyboard.F11 || keyDown) return;
			keyDown = true;
			toggle();
		});
		FlxG.stage.addEventListener(KeyboardEvent.KEY_UP, function(event:KeyboardEvent)
		{
			if (event.keyCode == Keyboard.F11) keyDown = false;
		});
		#end
	}

	public static function toggle():Void
		set(!FlxG.fullscreen);

	public static function set(value:Bool):Void
	{
		#if desktop
		var window:lime.ui.Window = FlxG.stage.window;
		// en Windows, desde la ventana maximizada la pantalla completa no tapaba toda la pantalla: primero se restaura
		if (value && window != null && window.maximized)
		{
			wasMaximized = true;
			window.maximized = false;
		}
		#end

		FlxG.fullscreen = value;

		#if desktop
		if (!value && wasMaximized && window != null)
		{
			wasMaximized = false;
			window.maximized = true;
		}
		#end

		if (FlxG.save.data != null)
		{
			FlxG.save.data.fullscreen = value;
			FlxG.save.flush();
		}
	}
}
