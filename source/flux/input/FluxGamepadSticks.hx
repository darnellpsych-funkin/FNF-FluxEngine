package flux.input;

import flixel.input.FlxInput.FlxInputState;
import flixel.input.gamepad.FlxGamepad;
import flixel.input.gamepad.FlxGamepadAnalogStick;
import flixel.input.gamepad.FlxGamepadButton;
import flixel.input.gamepad.FlxGamepadInputID;

/**
 * Flux Engine: las palancas del control con una zona muerta redonda, diagonales y un margen para que no
 * salten entre direcciones (Flux Options > Control).
 *
 * Flixel convierte cada eje de una palanca en botones digitales (LEFT_STICK_DIGITAL_LEFT...) por
 * separado y con un umbral fijo. Acá eso se apaga y, antes de cada cuadro, Flux calcula las
 * direcciones de cada palanca con FluxAnalogStick y aprieta o suelta esos botones. Así los menús, los
 * controles configurados y las notas los ven igual. En las canciones, con la opción, las dos palancas
 * también tocan las cuatro flechas (ver Controls) y las diagonales tocan dos a la vez; en los menús,
 * las diagonales nunca cuentan, para que no se muevan dos cosas a la vez.
 *
 * Para los scripts: stick, strength, angle y trigger (en Lua: getStick, getStickStrength, getStickAngle
 * y getTrigger).
 *
 * Adaptado de MultiSlice (https://github.com/MultiSliceCrew/MultiSlice), de BrenoCooler98 y StefanDeluxe93,
 * licencia Apache 2.0 (ver source/flux/gamebanana/LICENSE-MultiSlice.txt): GamepadAnalog.hx y las opciones
 * de zona muerta y diagonales (commit fa558f7), la lectura de las palancas en PreciseInputManager.hx
 * (commit db50b9a) y las funciones de Lua (commit 49329f5).
 * Cambios: funciona con los controles de Psych (Controls y los botones digitales de Flixel) en vez de
 * su PreciseInputManager; las palancas tocan las notas aunque no estén en los controles configurados;
 * en los menús no hay diagonales; las opciones están en ClientPrefs.
 */
@:access(flixel.input.gamepad.FlxGamepad)
class FluxGamepadSticks
{
	static final NOTES:Array<String> = ['note_left', 'note_down', 'note_up', 'note_right'];

	static final LEFT_STICK:Array<FlxGamepadInputID> = [
		LEFT_STICK_DIGITAL_LEFT,
		LEFT_STICK_DIGITAL_DOWN,
		LEFT_STICK_DIGITAL_UP,
		LEFT_STICK_DIGITAL_RIGHT
	];

	static final RIGHT_STICK:Array<FlxGamepadInputID> = [
		RIGHT_STICK_DIGITAL_LEFT,
		RIGHT_STICK_DIGITAL_DOWN,
		RIGHT_STICK_DIGITAL_UP,
		RIGHT_STICK_DIGITAL_RIGHT
	];

	static var started:Bool = false;
	static var appliedDeadZone:Int = -1;
	static final sticks:Map<Int, Array<FluxAnalogStick>> = new Map();
	static final active:Array<FlxGamepad> = [];

	public static function init():Void
	{
		if (started)
			return;
		started = true;
		FlxG.gamepads.deviceConnected.add(setup);
		FlxG.gamepads.deviceDisconnected.add(function(gamepad:FlxGamepad) {
			if (gamepad != null)
				sticks.remove(gamepad.id);
		});
		FlxG.signals.preUpdate.add(update);
		applySettings();
	}

	/** Vuelve a poner la zona muerta de las opciones en los controles conectados. */
	public static function applySettings():Void
	{
		if (FlxG.gamepads == null)
			return;
		appliedDeadZone = deadZonePercent();
		for (gamepad in FlxG.gamepads.getActiveGamepads())
			setup(gamepad);
	}

	static function setup(gamepad:FlxGamepad):Void
	{
		if (gamepad == null || gamepad.mapping == null)
			return;
		// la zona muerta redonda también para lo que lee Flixel (getXAxis, analog...)
		gamepad.deadZoneMode = CIRCULAR;
		gamepad.deadZone = deadZonePercent() / 100;
		// los botones digitales de las palancas los aprieta Flux (ver update), no Flixel: cada control
		// recibe su copia de las palancas sin eso (las de Flixel son las mismas para todos los controles
		// de un modelo)
		gamepad.mapping.leftStick = onlyAnalog(gamepad.mapping.leftStick);
		gamepad.mapping.rightStick = onlyAnalog(gamepad.mapping.rightStick);
	}

	static function onlyAnalog(stick:Null<FlxGamepadAnalogStick>):Null<FlxGamepadAnalogStick>
	{
		if (stick == null || stick.mode == ONLY_ANALOG)
			return stick;
		return new FlxGamepadAnalogStick(stick.x, stick.y, {
			up: stick.rawUp,
			down: stick.rawDown,
			left: stick.rawLeft,
			right: stick.rawRight,
			threshold: stick.digitalThreshold,
			mode: ONLY_ANALOG
		});
	}

	static function needsSetup(gamepad:FlxGamepad):Bool
	{
		final left = gamepad.mapping.leftStick;
		final right = gamepad.mapping.rightStick;
		return (left != null && left.mode != ONLY_ANALOG) || (right != null && right.mode != ONLY_ANALOG);
	}

	static inline function deadZonePercent():Int
		return Std.int(Math.max(5, Math.min(60, ClientPrefs.data.stickDeadZone)));

	/** En la canción misma (no en la pausa ni en el game over, que son menús). */
	static function inSong():Bool
		return Std.isOfType(FlxG.state, states.PlayState) && FlxG.state.subState == null;

	/** Antes de cada cuadro: las direcciones de cada palanca, como botones digitales. */
	static function update():Void
	{
		if (FlxG.gamepads == null || FlxG.gamepads.numActiveGamepads == 0)
			return;
		if (deadZonePercent() != appliedDeadZone)
			applySettings();
		final deadZone:Float = deadZonePercent() / 100;
		final diagonals:Bool = ClientPrefs.data.stickDiagonals && inSong();
		active.resize(0);
		for (gamepad in FlxG.gamepads.getActiveGamepads(active))
		{
			if (gamepad == null || gamepad.mapping == null)
				continue;
			if (needsSetup(gamepad)) // un control nuevo, o Flixel le cambió el modelo
				setup(gamepad);
			var pair:Null<Array<FluxAnalogStick>> = sticks.get(gamepad.id);
			if (pair == null)
			{
				pair = [new FluxAnalogStick(), new FluxAnalogStick()];
				sticks.set(gamepad.id, pair);
			}
			for (side in 0...2)
			{
				final mapped:Null<FlxGamepadAnalogStick> = side == 0 ? gamepad.mapping.leftStick : gamepad.mapping.rightStick;
				if (mapped == null)
					continue;
				final stick:FluxAnalogStick = pair[side];
				final x:Float = gamepad.getAxisValue(mapped.x);
				final y:Float = gamepad.getAxisValue(mapped.y);
				if (x != stick.x || y != stick.y || deadZone != stick.deadZone || diagonals != stick.diagonals)
				{
					stick.deadZone = deadZone;
					stick.diagonals = diagonals;
					stick.set(x, y);
				}
				// cada cuadro (y no solo cuando cambia), porque al cambiar de menú Flixel suelta todos los botones:
				// así una palanca que se sigue empujando vuelve a contar, como un botón que se sigue apretando.
				// Primero lo que se suelta y después lo que se aprieta.
				for (direction in 0...4)
					if (!stick.pressed[direction])
						setButton(gamepad, rawButton(mapped, direction), false);
				for (direction in 0...4)
					if (stick.pressed[direction])
						setButton(gamepad, rawButton(mapped, direction), true);
			}
		}
	}

	static function rawButton(stick:FlxGamepadAnalogStick, direction:Int):Int
	{
		if (direction == FluxAnalogStick.LEFT)
			return stick.rawLeft;
		if (direction == FluxAnalogStick.DOWN)
			return stick.rawDown;
		if (direction == FluxAnalogStick.UP)
			return stick.rawUp;
		return stick.rawRight;
	}

	static function setButton(gamepad:FlxGamepad, rawID:Int, down:Bool):Void
	{
		if (rawID < 0)
			return;
		final button:Null<FlxGamepadButton> = gamepad.getButton(rawID);
		if (button == null || button.pressed == down)
			return;
		if (down)
			button.press();
		else
			button.release();
	}

	/**
	 * Para Controls: si una de las dos palancas está en la dirección de esta flecha (`note_left`,
	 * `note_down`, `note_up` o `note_right`) en ese estado. Con la opción apagada, siempre false.
	 */
	public static function noteCheck(key:String, state:FlxInputState):Bool
	{
		if (!ClientPrefs.data.stickNotes || FlxG.gamepads == null)
			return false;
		final lane:Int = NOTES.indexOf(key);
		if (lane < 0)
			return false;
		return switch (state)
		{
			case JUST_PRESSED: FlxG.gamepads.anyJustPressed(LEFT_STICK[lane]) || FlxG.gamepads.anyJustPressed(RIGHT_STICK[lane]);
			case JUST_RELEASED: FlxG.gamepads.anyJustReleased(LEFT_STICK[lane]) || FlxG.gamepads.anyJustReleased(RIGHT_STICK[lane]);
			case PRESSED: FlxG.gamepads.anyPressed(LEFT_STICK[lane]) || FlxG.gamepads.anyPressed(RIGHT_STICK[lane]);
			default: false;
		}
	}

	// ---------------- Para los scripts ----------------

	static function target(?id:Int):Null<FlxGamepad>
	{
		if (FlxG.gamepads == null)
			return null;
		if (id != null)
			return FlxG.gamepads.getByID(id);
		return FlxG.gamepads.lastActive != null ? FlxG.gamepads.lastActive : FlxG.gamepads.getFirstActiveGamepad();
	}

	/** La palanca izquierda o derecha, de -1 a 1 en cada eje (abajo y derecha son positivos), sin la zona muerta. */
	public static function stick(left:Bool = true, ?gamepadID:Int, curve:Float = 1):{x:Float, y:Float}
	{
		final gamepad:Null<FlxGamepad> = target(gamepadID);
		if (gamepad == null || gamepad.mapping == null)
			return {x: 0, y: 0};
		final mapped:Null<FlxGamepadAnalogStick> = left ? gamepad.mapping.leftStick : gamepad.mapping.rightStick;
		if (mapped == null)
			return {x: 0, y: 0};
		final reading:FluxAnalogStick = new FluxAnalogStick(deadZonePercent() / 100, ClientPrefs.data.stickDiagonals);
		reading.set(gamepad.getAxisValue(mapped.x), gamepad.getAxisValue(mapped.y));
		return reading.scaled(curve);
	}

	/** Qué tan empujada está la palanca, de 0 a 1, sin la zona muerta. */
	public static function strength(left:Bool = true, ?gamepadID:Int):Float
	{
		final value = stick(left, gamepadID);
		return Math.min(1, Math.sqrt(value.x * value.x + value.y * value.y));
	}

	/** El ángulo de la palanca en grados (0 es la derecha y 90 arriba), o NaN con la palanca en el centro. */
	public static function angle(left:Bool = true, ?gamepadID:Int):Float
	{
		final value = stick(left, gamepadID);
		if (value.x == 0 && value.y == 0)
			return Math.NaN;
		var degrees:Float = Math.atan2(-value.y, value.x) * 180 / Math.PI;
		if (degrees < 0)
			degrees += 360;
		return degrees;
	}

	/** Qué tan apretado está un gatillo, de 0 a 1. */
	public static function trigger(left:Bool = true, ?gamepadID:Int):Float
	{
		final gamepad:Null<FlxGamepad> = target(gamepadID);
		if (gamepad == null)
			return 0;
		return Math.max(0, Math.min(1, gamepad.getAxis(left ? LEFT_TRIGGER : RIGHT_TRIGGER)));
	}
}
