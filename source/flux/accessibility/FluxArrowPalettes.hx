package flux.accessibility;

import objects.Note;
import shaders.RGBPalette;

/**
 * Flux Engine: colores de las flechas para daltónicos (SK Options > Accesibilidad > Colores de flechas).
 *
 * Cambian los colores de Note Colors por otros que se distinguen con cada tipo de daltonismo. Sirven solos o junto con
 * el filtro de `FluxAccessibility`, que corrige los colores de todo el juego.
 *
 * La idea (reemplazar los colores de los carriles y que se vea en el momento) viene de Cheetah Engine
 * (https://github.com/Cheetahbrawl291/FNFCheetahEngine, licencia Apache 2.0, source/backend/Accessibility.hx), de Cheetah
 * e IamDanteDev. Qué cambió: los colores son otros, elegidos para que los cuatro queden lo más lejos posible entre sí en la
 * simulación de Machado et al. (2009), con y sin el filtro puesto, y parecidos a los de siempre para no tener que
 * aprenderlos de nuevo; y las canciones de más de 4 teclas tienen los suyos.
 */
class FluxArrowPalettes
{
	/** Valores de la opción (el primero es con los colores de Note Colors). */
	public static final MODES:Array<String> = ['No', 'Protanopia', 'Deuteranopia', 'Tritanopia'];

	/** Relleno de izquierda, abajo, arriba y derecha. */
	static final FILL:Map<String, Array<Int>> = [
		'Protanopia' => [0xFFAE00BC, 0xFF00FFFF, 0xFF97FF37, 0xFFCA0007],
		'Deuteranopia' => [0xFF614CDA, 0xFF02FFFF, 0xFFFCFF02, 0xFFBD2731],
		'Tritanopia' => [0xFF6A32FF, 0xFFF1BD97, 0xFF00FB42, 0xFFF8383D]
	];

	/** Mientras está abierto Note Colors, para ver ahí los colores que se están cambiando. */
	public static var paused:Bool = false;

	/** true si las flechas usan estos colores en vez de los de Note Colors. */
	public static var active(get, never):Bool;

	static function get_active():Bool
		return !paused && ClientPrefs.data != null && FILL.exists(ClientPrefs.data.arrowPalette);

	/**
	 * Colores (relleno, brillo, borde) de un slot de color de `FluxKeys`, o null si van los de siempre.
	 * Los slots 4 a 7 (la otra mano, con más de 4 teclas) repiten los cuatro colores con el dibujo de adentro en negro.
	 */
	public static function colors(slot:Int):Array<FlxColor>
	{
		if (slot < 0 || slot > 7 || !active) return null;
		var fill:FlxColor = FILL.get(ClientPrefs.data.arrowPalette)[slot % 4];
		var dark:FlxColor = FlxColor.fromRGBFloat(fill.redFloat * 0.34, fill.greenFloat * 0.34, fill.blueFloat * 0.34);
		return slot < 4 ? [fill, FlxColor.WHITE, dark] : [fill, 0xFF101010, dark];
	}

	/**
	 * Vuelve a pintar las notas y las flechas que ya están en la pantalla (comparten sus colores).
	 * Las notas especiales, que tienen colores propios, no cambian.
	 */
	public static function refresh():Void
	{
		for (slot in 0...Note.globalRgbShaders.length)
		{
			var palette:RGBPalette = Note.globalRgbShaders[slot];
			var list:Array<FlxColor> = (palette == null) ? null : flux.keys.FluxKeys.slotColors(slot, PlayState.isPixelStage);
			if (list == null) continue;
			palette.r = list[0];
			palette.g = list[1];
			palette.b = list[2];
		}
	}
}
