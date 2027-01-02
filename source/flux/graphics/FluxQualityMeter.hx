package flux.graphics;

/**
 * SKEngine: decide cuándo bajar o subir la calidad de los shaders, mirando cuánto tarda cada cuadro (la calidad "Automática").
 * No usa nada del juego, así se puede probar aparte.
 *
 * - Si en un segundo el juego va lento y hay shaders, baja un escalón (dos si va muy lento).
 * - Si al bajar no mejoró, el problema no eran los shaders: vuelve a la mejor calidad y no insiste por un rato.
 * - Si va bien por un rato, prueba subir. Si al subir se vuelve lento, baja y la próxima vez espera el doble.
 */
class FluxQualityMeter
{
	/** El alto de cada escalón (0 = el de la ventana). */
	public var steps(default, null):Array<Int>;

	/** El escalón de ahora: 0 es la mejor calidad. */
	public var step(default, null):Int = 0;

	var frames:Int = 0;
	var time:Float = 0;
	var shaders:Bool = false;

	/** Cuánto tardaba un cuadro antes de bajar (0 = no se está mirando si sirvió). */
	var before:Float = 0;
	var from:Int = 0;
	var useless:Int = 0;
	/** Cuánto se espera para volver a probar si bajar no sirvió. */
	var giveUp:Float = 30;
	/** Segundos sin tocar nada. */
	var rest:Float = 1;
	/** Segundos seguidos en los que fue bien. */
	var good:Float = 0;
	/** Cuánto tiene que ir bien para probar subir. */
	var patience:Float = 5;
	/** Segundos desde que se subió (-1 = no se subió). */
	var raised:Float = -1;

	public function new(steps:Array<Int>)
		this.steps = steps;

	public var height(get, never):Int;
	inline function get_height():Int
		return steps[step];

	/**
	 * Un cuadro. Devuelve si hay que cambiar la calidad.
	 * @param dt Lo que tardó, en segundos.
	 * @param target Lo que tendría que tardar.
	 * @param withShaders Si se dibujó algo con shaders.
	 */
	public function frame(dt:Float, target:Float, withShaders:Bool):Bool
	{
		if (dt <= 0 || dt > 1) return false;
		// un tirón suelto (cargar algo, el recolector de basura) no cuenta entero
		time += Math.min(dt, .08);
		frames++;
		if (withShaders) shaders = true;
		if (time < 1) return false;

		var average:Float = time / frames;
		var seconds:Float = time;
		var any:Bool = shaders;
		time = 0;
		frames = 0;
		shaders = false;
		if (raised >= 0) raised += seconds;
		if (rest > 0)
		{
			rest -= seconds;
			return false;
		}
		if (!any)
		{
			good = 0;
			before = 0;
			return false;
		}

		if (before > 0)
		{
			var helped:Bool = average < before * .94;
			before = 0;
			if (helped) useless = 0;
			else if (average > target / .85 && ++useless >= 2)
			{
				// con menos calidad va igual de lento: no son los shaders
				useless = 0;
				rest = giveUp;
				giveUp *= 2;
				good = 0;
				return move(from);
			}
		}

		if (average > target / .85)
		{
			good = 0;
			if (raised >= 0 && raised < 8) patience = Math.min(80, patience * 2);
			raised = -1;
			if (step >= steps.length - 1) return false;
			if (useless == 0) from = step;
			before = average;
			rest = .5;
			return move(step + (average > target / .58 ? 2 : 1));
		}
		if (average > target / .96 || step == 0)
		{
			good = 0;
			return false;
		}
		good += seconds;
		if (good < patience) return false;
		good = 0;
		raised = 0;
		rest = .5;
		return move(step - 1);
	}

	function move(to:Int):Bool
	{
		to = Std.int(Math.max(0, Math.min(steps.length - 1, to)));
		if (to == step) return false;
		step = to;
		return true;
	}
}
