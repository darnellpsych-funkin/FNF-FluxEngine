package flux.accessibility;

import options.BaseOptionsMenu;
import options.Option;

/**
 * Flux Engine: la página Opciones > Accesibilidad (daltonismo, letra para dislexia y tamaño del HUD).
 * Lo que hace cada opción está en `FluxAccessibility`.
 */
class AccessibilitySubState extends BaseOptionsMenu
{
	public function new()
	{
		title = Language.getPhrase('accessibility_menu', 'Accesibilidad');
		rpcTitle = 'Accessibility Menu'; // Discord Rich Presence

		var option:Option = new Option('Daltonismo:',
			"Corrige los colores de todo el juego para que se distingan mejor.\nProtanopia y deuteranopia: rojo y verde. Tritanopia: azul y amarillo.",
			'colorblindMode',
			STRING,
			FluxAccessibility.COLORBLIND_MODES);
		addOption(option);
		option.onChange = FluxAccessibility.applyColorblind;

		var option:Option = new Option('Intensidad del filtro',
			'Cuánto corrige los colores el filtro de daltonismo.',
			'colorblindIntensity',
			INT);
		option.displayFormat = '%v%';
		option.minValue = 10;
		option.maxValue = 100;
		option.changeValue = 10;
		option.scrollSpeed = 40;
		addOption(option);
		option.onChange = FluxAccessibility.applyColorblind;

		var option:Option = new Option('Letra para dislexia',
			'Los textos usan la letra OpenDyslexic, más fácil de leer con dislexia.\nLas letras grandes de los menús son dibujos y no cambian.',
			'dyslexicFont',
			BOOL);
		addOption(option);
		option.onChange = onChangeFont;

		var option:Option = new Option('Tamaño del HUD',
			'Agranda la barra de vida, los íconos, el puntaje y la barra de tiempo en las canciones.',
			'hudScale',
			INT);
		option.displayFormat = '%v%';
		option.minValue = 100;
		option.maxValue = 150;
		option.changeValue = 5;
		option.scrollSpeed = 30;
		addOption(option);

		super();
	}

	// la descripción cambia de letra en el momento, para ver cómo queda
	function onChangeFont()
	{
		descText.font = Paths.font('vcr.ttf');
		descText.screenCenter(Y);
		descText.y += 270;
		descBox.setPosition(descText.x - 10, descText.y - 10);
		descBox.setGraphicSize(Std.int(descText.width + 20), Std.int(descText.height + 25));
		descBox.updateHitbox();
	}
}
