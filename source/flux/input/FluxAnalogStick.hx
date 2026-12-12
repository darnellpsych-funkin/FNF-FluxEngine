package flux.input;

/**
 * Flux Engine: convierte los dos ejes de una palanca del control en direcciones de flechas, con una
 * zona muerta redonda, ocho o cuatro sectores y un margen (en la distancia y en el ángulo) para que una
 * palanca quieta cerca de un borde no salte entre dos direcciones.
 *
 * Adaptado de source/funkin/input/AnalogStick.hx de MultiSlice
 * (https://github.com/MultiSliceCrew/MultiSlice, commit db50b9a, "Read controller sticks with a round
 * dead zone and sectors in gameplay"), de BrenoCooler98 y StefanDeluxe93, licencia Apache 2.0 (ver
 * source/flux/gamebanana/LICENSE-MultiSlice.txt).
 * Cambios: comentarios en español y sin setX ni setY, que Flux no usa; la lógica es la misma.
 */
class FluxAnalogStick
{
	/** El lugar de cada dirección en `pressed`: izquierda, abajo, arriba y derecha (como las flechas). */
	public static inline final LEFT:Int = 0;

	public static inline final DOWN:Int = 1;

	public static inline final UP:Int = 2;

	public static inline final RIGHT:Int = 3;

	/** Cuánto hay que alejarse del centro (de 0 a 1) para que la palanca cuente. */
	public var deadZone:Float = 0.25;

	/** Desde qué distancia la palanca cuenta como empujada del todo. */
	public var outerZone:Float = 0.95;

	/** Si las diagonales aprietan dos direcciones a la vez. */
	public var diagonals:Bool = true;

	/** Cuánto más cerca del centro hay que volver para soltar, como parte de `deadZone`. */
	public var releaseHysteresis:Float = 0.25;

	/** Cuántos grados hay que pasar el borde de un sector para cambiar de sector. */
	public var angleHysteresis:Float = 8;

	public var x(default, null):Float = 0;

	public var y(default, null):Float = 0;

	/** Las direcciones apretadas, en el orden de `LEFT`, `DOWN`, `UP` y `RIGHT`. */
	public var pressed(default, null):Array<Bool> = [false, false, false, false];

	/** El sector actual: 0 es la derecha y siguen al revés del reloj; -1 con la palanca en el centro. */
	public var sector(default, null):Int = -1;

	public function new(deadZone:Float = 0.25, diagonals:Bool = true)
	{
		this.deadZone = deadZone;
		this.diagonals = diagonals;
	}

	/** Qué tan empujada está, de 0 a 1, ya sin la zona muerta. */
	public var magnitude(get, never):Float;

	function get_magnitude():Float
	{
		final length:Float = rawLength();
		if (length <= deadZone)
			return 0;
		final span:Float = Math.max(0.0001, outerZone - deadZone);
		return Math.min(1, (length - deadZone) / span);
	}

	/** El ángulo en grados: 0 es la derecha y 90 arriba. */
	public var angle(get, never):Float;

	function get_angle():Float
	{
		var degrees:Float = Math.atan2(-y, x) * 180 / Math.PI;
		if (degrees < 0)
			degrees += 360;
		return degrees;
	}

	public inline function rawLength():Float
		return Math.sqrt(x * x + y * y);

	/** La posición ya sin la zona muerta (el borde de la zona muerta es 0), con `curve` aplicada a la distancia. */
	public function scaled(curve:Float = 1):{x:Float, y:Float}
	{
		final length:Float = rawLength();
		final amount:Float = Math.pow(magnitude, curve);
		if (length <= 0 || amount <= 0)
			return {x: 0, y: 0};
		return {x: x / length * amount, y: y / length * amount};
	}

	/** Mueve la palanca. Devuelve las direcciones que cambiaron. */
	public function set(newX:Float, newY:Float):Array<Int>
	{
		x = clamp(newX);
		y = clamp(newY);
		final next:Int = computeSector();
		if (next == sector)
			return [];
		sector = next;
		final wanted:Array<Bool> = directionsOf(next);
		final changed:Array<Int> = [];
		for (i in 0...4)
		{
			if (wanted[i] != pressed[i])
			{
				pressed[i] = wanted[i];
				changed.push(i);
			}
		}
		return changed;
	}

	public function reset():Array<Int>
		return set(0, 0);

	function computeSector():Int
	{
		final length:Float = rawLength();
		final releaseAt:Float = deadZone * (1 - releaseHysteresis);
		if (sector < 0 ? length < deadZone : length < releaseAt)
			return -1;

		final size:Float = diagonals ? 45 : 90;
		final current:Float = angle;
		if (sector >= 0 && (diagonals || sector % 2 == 0))
		{
			if (Math.abs(angleDifference(current, sector * 45)) <= size / 2 + angleHysteresis)
				return sector;
		}
		final index:Int = Math.round(current / size) % (diagonals ? 8 : 4);
		return diagonals ? index : index * 2;
	}

	static function angleDifference(a:Float, b:Float):Float
	{
		var difference:Float = (a - b) % 360;
		if (difference > 180)
			difference -= 360;
		if (difference < -180)
			difference += 360;
		return difference;
	}

	/** Las direcciones de cada uno de los ocho sectores (0 es la derecha). */
	public static function directionsOf(value:Int):Array<Bool>
	{
		final result:Array<Bool> = [false, false, false, false];
		switch (value)
		{
			case 0:
				result[RIGHT] = true;
			case 1:
				result[RIGHT] = true;
				result[UP] = true;
			case 2:
				result[UP] = true;
			case 3:
				result[UP] = true;
				result[LEFT] = true;
			case 4:
				result[LEFT] = true;
			case 5:
				result[LEFT] = true;
				result[DOWN] = true;
			case 6:
				result[DOWN] = true;
			case 7:
				result[DOWN] = true;
				result[RIGHT] = true;
			default:
		}
		return result;
	}

	static inline function clamp(value:Float):Float
		return Math.isNaN(value) ? 0 : Math.max(-1, Math.min(1, value));
}
