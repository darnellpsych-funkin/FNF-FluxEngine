package flux.options;

/**
 * Flux Engine: la cuenta del calibrador de retraso (`FluxOffsetLane`), sin nada de Flixel para poder probarla aparte.
 *
 * El jugador toca una tecla con cada golpe y acá sale cuánto tarda en llegarle el sonido (o la imagen). La idea de sacar
 * el retraso con la mediana de los toques viene de Cheetah Engine (https://github.com/Cheetahbrawl291/FNFCheetahEngine,
 * licencia Apache 2.0, source/backend/OffsetCalibrator.hx), de Cheetah e IamDanteDev. Qué cambió: entran retrasos más
 * largos (los de los audífonos Bluetooth), no se confunde cuando los toques caen a los dos lados del corte entre un golpe
 * y el siguiente, y si los toques salen muy distintos entre sí lo dice en vez de poner un número cualquiera.
 */
class FluxOffsetMath
{
	/** Un toque puede adelantarse al golpe hasta esto (ms); más que eso es un toque tarde del golpe anterior. */
	public static inline var EARLY:Float = 150;

	/** Con los toques más separados entre sí que esto (ms, en promedio) no se puede confiar en el resultado. */
	public static inline var MAX_SPREAD:Float = 40;

	/** Mínimo de toques parecidos entre sí. */
	public static inline var MIN_TAPS:Int = 5;

	/** Cuánto después (o antes, en negativo) del golpe cayó un toque, entre -EARLY e `interval` - EARLY. */
	public static function delta(tap:Float, interval:Float):Float
	{
		var phase:Float = (tap + EARLY) % interval;
		if (phase < 0) phase += interval;
		return phase - EARLY;
	}

	/**
	 * El retraso (ms) que sale de los toques.
	 * @param taps cuándo fue cada toque (ms desde un golpe cualquiera)
	 * @param interval cuánto hay entre un golpe y el siguiente (ms)
	 * @return null si hay pocos toques o salieron muy distintos
	 */
	public static function suggest(taps:Array<Float>, interval:Float):Null<Int>
	{
		if (taps == null || interval <= EARLY || taps.length < MIN_TAPS) return null;

		// dirección promedio de los toques en el círculo de un golpe: no importa dónde está el corte
		var x:Float = 0, y:Float = 0;
		for (tap in taps)
		{
			var angle:Float = tap / interval * Math.PI * 2;
			x += Math.cos(angle);
			y += Math.sin(angle);
		}
		var center:Float = Math.atan2(y, x) / (Math.PI * 2) * interval;

		// cada toque como distancia a ese promedio; los que quedaron lejos (se apretó sin querer) no cuentan
		var near:Array<Float> = [for (tap in taps) wrap(tap - center, interval)];
		var middle:Float = median(near);
		near = [for (value in near) if (Math.abs(value - middle) <= interval * 0.2) value];
		if (near.length < MIN_TAPS || near.length < taps.length * 0.7) return null;
		middle = median(near);

		var spread:Float = 0;
		for (value in near) spread += Math.abs(value - middle);
		if (spread / near.length > MAX_SPREAD) return null;

		return Math.round(delta(center + middle, interval));
	}

	/** Promedio de una lista (0 si está vacía). */
	public static function average(values:Array<Float>):Float
	{
		if (values.length < 1) return 0;
		var total:Float = 0;
		for (value in values) total += value;
		return total / values.length;
	}

	static function wrap(value:Float, interval:Float):Float
	{
		value = value % interval;
		if (value > interval / 2) value -= interval;
		if (value < -interval / 2) value += interval;
		return value;
	}

	static function median(values:Array<Float>):Float
	{
		if (values.length < 1) return 0;
		var sorted:Array<Float> = values.copy();
		sorted.sort((a, b) -> a < b ? -1 : (a > b ? 1 : 0));
		var half:Int = sorted.length >> 1;
		return sorted.length % 2 == 1 ? sorted[half] : (sorted[half - 1] + sorted[half]) / 2;
	}
}
