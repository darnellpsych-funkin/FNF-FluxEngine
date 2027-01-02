package flux.graphics;

/**
 * SKEngine: SK Options > Optimización > Gráficos: pone la resolución de dibujo y la calidad de los shaders (FluxRenderQuality)
 * según las opciones, y cuida la automática durante las canciones.
 */
@:access(states.PlayState)
class FluxShaderQuality
{
	public static final GAME_NAMES:Array<String> = ['Completa', '900p', '720p', '540p', '480p', '360p'];
	public static final GAME_HEIGHTS:Array<Int> = [0, 900, 720, 540, 480, 360];

	public static final SHADER_NAMES:Array<String> = ['Completa', '720p', '480p', '360p', '240p', 'Automática'];
	public static final SHADER_HEIGHTS:Array<Int> = [0, 720, 480, 360, 240, AUTO];
	public static inline final AUTO:Int = -1;

	static var meter:FluxQualityMeter = null;
	static var last:Float = 0;
	static var ready:Bool = false;

	/** Las opciones cambiaron (o recién se cargaron). */
	public static function apply():Void
	{
		if (ClientPrefs.data == null) return;
		if (!ready)
		{
			ready = true;
			FlxG.signals.postDraw.add(frame);
			FlxG.signals.preStateSwitch.add(reset);
		}
		FluxRenderQuality.wholeGame = FlxG.game;
		FluxRenderQuality.gameHeight = ClientPrefs.data.renderHeight;
		reset();
	}

	/** Cada pantalla empieza con la mejor calidad (en un teléfono, con 720p). */
	static function reset():Void
	{
		meter = null;
		last = 0;
		FluxRenderQuality.shaderHeight = ClientPrefs.data.shaderHeight == AUTO ? 0 : ClientPrefs.data.shaderHeight;
	}

	static function frame():Void
	{
		if (ClientPrefs.data.shaderHeight != AUTO) return;
		var game:PlayState = PlayState.instance;
		if (game == null || game.subState != null || game.paused || !game.startedCountdown || game.endingSong)
		{
			last = 0;
			return;
		}
		var now:Float = haxe.Timer.stamp();
		var dt:Float = now - last;
		var first:Bool = last <= 0;
		last = now;
		if (first) return;
		if (meter == null)
		{
			var window:Int = FlxG.stage.stageHeight;
			if (FluxRenderQuality.gameHeight > 0 && FluxRenderQuality.gameHeight < window) window = FluxRenderQuality.gameHeight;
			// los escalones que de verdad achican algo en esta ventana
			meter = new FluxQualityMeter([#if mobile 720 #else 0 #end].concat([720, 540, 480, 360, 240].filter(height -> height < #if mobile 720 #else window #end)));
		}
		var used:Bool = FluxRenderQuality.usedShaders;
		FluxRenderQuality.usedShaders = false;
		meter.frame(dt, 1 / Math.max(30, Math.min(60, ClientPrefs.data.framerate)), used);
		FluxRenderQuality.shaderHeight = meter.height;
	}
}
