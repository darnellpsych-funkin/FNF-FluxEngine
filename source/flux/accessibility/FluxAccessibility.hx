package flux.accessibility;

import objects.Bar;
import openfl.filters.BitmapFilter;
import openfl.filters.ColorMatrixFilter;

/**
 * Flux Engine: accesibilidad (Flux Options > Accesibilidad).
 *
 * - **Daltonismo**: un filtro de color sobre todo el juego (`FlxG.game`) para protanopia, deuteranopia y tritanopia,
 *   con intensidad. No tapa los filtros de las cámaras que ponen los escenarios y los mods.
 * - **Letra para dislexia**: los textos que piden su letra con `Paths.font` usan OpenDyslexic
 *   (Abbie Gonzalez, SIL Open Font License 1.1, en `assets/fonts`).
 * - **Tamaño del HUD**: agranda la barra de vida, los íconos, el puntaje, la barra de tiempo y el texto de botplay,
 *   desde el borde de la pantalla más cercano para que nada se salga.
 * - **Colores de flechas** para daltónicos (FluxArrowPalettes), **temblor de la cámara** (FluxShakeMacro) y **letras de los menús**:
 *   las ideas vienen de Cheetah Engine (https://github.com/Cheetahbrawl291/FNFCheetahEngine, licencia Apache 2.0), de
 *   Cheetah e IamDanteDev.
 */
class FluxAccessibility
{
	/** Letra para dislexia (en `assets/fonts`; un mod puede traer la suya con el mismo nombre). */
	public static inline var DYSLEXIC_FONT:String = 'OpenDyslexic-Regular.otf';

	/** Valores de la opción Daltonismo (el primero es sin filtro). */
	public static final COLORBLIND_MODES:Array<String> = ['Ninguno', 'Protanopia', 'Deuteranopia', 'Tritanopia'];

	/**
	 * Correcciones en RGB (fila = canal de salida), con los grises iguales (cada fila suma 1).
	 * Ajustadas para que los colores de las flechas y de las barras de vida del juego base se distingan mejor
	 * en la simulación de Machado et al. (2009), sin sumar confusiones entre colores al azar.
	 */
	static final MATRICES:Map<String, Array<Array<Float>>> = [
		'Protanopia' => [[0.7581, 0.2149, 0.0270], [-0.2461, 1.3194, -0.0733], [-0.3964, 0.1459, 1.2505]],
		'Deuteranopia' => [[0.8491, 0.8005, -0.6496], [-0.3222, 1.8110, -0.4888], [-0.4220, 0.6521, 0.7699]],
		'Tritanopia' => [[0.8181, 0.6602, -0.4783], [-0.1988, 1.3832, -0.1844], [0.0020, -0.1800, 1.1780]]
	];

	static var filter:ColorMatrixFilter = null;
	static var started:Bool = false;

	/** Desde Main, después de crear el juego. */
	public static function init():Void
	{
		if (started) return;
		started = true;
		// un estado nuevo (o un mod) puede cambiar los filtros del juego: el de daltonismo vuelve a ponerse
		FlxG.signals.postStateSwitch.add(applyColorblind);
		applyColorblind();
	}

	/** Matriz de 4x5 de `ColorMatrixFilter` para un modo e intensidad (0-100), o null si no corrige nada. */
	public static function colorMatrix(mode:String, intensity:Float):Array<Float>
	{
		var m:Array<Array<Float>> = MATRICES.get(mode);
		var t:Float = Math.max(0, Math.min(100, intensity)) / 100;
		if (m == null || t <= 0) return null;
		var out:Array<Float> = [];
		for (row in 0...3)
		{
			for (col in 0...3)
			{
				var identity:Float = (row == col) ? 1 : 0;
				out.push(identity + (m[row][col] - identity) * t);
			}
			out.push(0); // alfa
			out.push(0); // desplazamiento
		}
		out = out.concat([0, 0, 0, 1, 0]);
		return out;
	}

	/** Pone, cambia o saca el filtro de daltonismo según las opciones. */
	public static function applyColorblind():Void
	{
		if (FlxG.game == null || ClientPrefs.data == null) return;
		var matrix:Array<Float> = colorMatrix(ClientPrefs.data.colorblindMode, ClientPrefs.data.colorblindIntensity);

		@:privateAccess var current:Array<BitmapFilter> = FlxG.game._filters;
		var list:Array<BitmapFilter> = (current != null) ? current.copy() : [];
		if (filter != null) list.remove(filter);

		if (matrix != null)
		{
			if (filter == null) filter = new ColorMatrixFilter(matrix);
			else filter.matrix = matrix;
			list.push(filter);
		}
		FlxG.game.setFilters(list.length > 0 ? list : null);
	}

	/** Fuerza de un temblor de la cámara según las opciones (lo llama `FlxCamera.shake`, ver FluxShakeMacro). */
	public static function shakeIntensity(intensity:Float):Float
	{
		if (ClientPrefs.data == null) return intensity;
		return intensity * Math.max(0, Math.min(100, ClientPrefs.data.cameraShake)) / 100;
	}

	/** Tamaño de las letras de los menús (1 = normal). */
	public static var textScale(get, never):Float;

	static function get_textScale():Float
	{
		var value:Float = (ClientPrefs.data != null) ? ClientPrefs.data.menuTextScale / 100 : 1;
		return Math.max(0.8, Math.min(1.3, value));
	}

	/** Para los menús con poco lugar: las letras no pasan de `max` veces su tamaño normal. */
	public static function limitText(text:Alphabet, max:Float):Void
	{
		if (text != null && text.scaleY > max) text.setScale(max);
	}

	/** Achica a lo ancho un texto de los menús si pasa de `width`. */
	public static function fitWidth(text:Alphabet, width:Float):Void
	{
		if (text != null && width > 0 && text.width > width) text.scaleX *= width / text.width;
	}

	/** Cambia el tamaño de las letras de los menús que ya están abiertos (las que un menú puso de otro tamaño no cambian). */
	public static function applyTextScale(from:Float, to:Float):Void
	{
		if (from <= 0 || to <= 0 || from == to) return;
		var state:flixel.FlxState = FlxG.state;
		while (state != null)
		{
			scaleLetters(state, from, to);
			if (Std.isOfType(state, options.OptionsState)) @:privateAccess (cast state : options.OptionsState).regenOptions();
			if (Std.isOfType(state, options.BaseOptionsMenu)) @:privateAccess (cast state : options.BaseOptionsMenu).fitTexts();
			state = state.subState;
		}
	}

	static function scaleLetters(object:flixel.FlxBasic, from:Float, to:Float):Void
	{
		if (Std.isOfType(object, Alphabet))
		{
			var text:Alphabet = cast object;
			if (Math.abs(text.scaleY - from) < 0.001) text.setScale(text.scaleX * to / from, to);
			return;
		}
		if (!Std.isOfType(object, FlxTypedGroup)) return;
		var members:Array<flixel.FlxBasic> = (cast object : FlxTypedGroup<flixel.FlxBasic>).members;
		if (members == null) return;
		for (member in members)
			if (member != null) scaleLetters(member, from, to);
	}

	/** Tamaño del HUD (1 = normal). */
	public static var hudScale(get, never):Float;

	static function get_hudScale():Float
	{
		var value:Float = (ClientPrefs.data != null) ? ClientPrefs.data.hudScale / 100 : 1;
		return Math.max(1, Math.min(1.5, value));
	}

	/**
	 * Agranda el HUD de PlayState (al crearlo). Cada cosa se agranda desde el borde de arriba o de abajo,
	 * el que tenga más cerca, y desde el centro de la pantalla a lo ancho.
	 */
	public static function scaleHud(game:states.PlayState):Void
	{
		var s:Float = hudScale;
		if (s == 1 || game == null) return;

		scaleBar(game.healthBar, s);
		scaleText(game.scoreTxt, s);
		scaleText(game.botplayTxt, s);

		// los íconos quedan centrados en el borde de arriba de la barra, como en Psych (la escala base la usan
		// updateIconsScale, updateIconsPosition y el rebote de cada beat)
		game.iconsScale = s;
		for (icon in [game.iconP1, game.iconP2])
		{
			if (icon == null) continue;
			icon.scale.set(s, s);
			icon.updateHitbox();
			icon.y = game.healthBar.y - 75 * s;
		}

		// la barra de tiempo se acomoda al texto, como en Psych
		@:privateAccess var timeTxt:FlxText = game.timeTxt;
		scaleText(timeTxt, s);
		if (game.timeBar != null && timeTxt != null)
		{
			game.timeBar.setBarScale(s);
			game.timeBar.screenCenter(X);
			game.timeBar.y = timeTxt.y + (timeTxt.height / 4);
			game.timeBar.updateBar();
		}
	}

	static function scaleY(y:Float, s:Float):Float
	{
		// más cerca de abajo: se mide desde el borde de abajo
		return (y > FlxG.height / 2) ? FlxG.height - (FlxG.height - y) * s : y * s;
	}

	static function scaleBar(bar:Bar, s:Float):Void
	{
		if (bar == null) return;
		var y:Float = scaleY(bar.y, s);
		bar.setBarScale(s);
		bar.screenCenter(X);
		bar.y = y;
		bar.updateBar(); // barCenter en el lugar nuevo
	}

	static function scaleText(text:FlxText, s:Float):Void
	{
		if (text == null) return;
		var center:Float = text.x + text.width / 2;
		var y:Float = scaleY(text.y, s);
		if (text.fieldWidth > 0)
		{
			// a lo ancho se agranda desde el centro de la pantalla, sin pasarse del borde
			var width:Float = Math.min(FlxG.width, text.fieldWidth * s);
			text.fieldWidth = width;
			center = FlxG.width / 2 + (center - FlxG.width / 2) * s;
			text.x = Math.max(0, Math.min(FlxG.width - width, center - width / 2));
		}
		text.size = Math.round(text.size * s);
		text.borderSize *= s;
		text.y = y;
	}
}
