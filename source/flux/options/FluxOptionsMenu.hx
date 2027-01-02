package flux.options;

import flux.accessibility.FluxAccessibility;
import flux.accessibility.FluxArrowPalettes;
import flux.graphics.FluxShaderQuality;
import objects.Note;
import options.BaseOptionsMenu;
import options.Option;

/**
 * Flux Engine: Flux Options (Opciones > Flux Options), las opciones propias de Flux, con subcategorías.
 *
 * Cada página es una categoría. Una fila con ">" abre una subcategoría, que a su vez puede tener otras
 * (no hay límite de niveles). Para sumar una opción o una subcategoría, agrega un `case` en `fill` y,
 * si la opción guarda algo, su variable en `SaveVariables` (backend/ClientPrefs.hx). Una opción sin variable
 * (`variable = null`) usa sus propios `getValue`/`setValue`, como Pantalla completa.
 *
 * Optimización: las opciones vienen de las de JS Engine de JordanSantiago
 * (https://github.com/JordanSantiagoYT/FNF-JS-Engine, licencia Apache 2.0, source/options/OptimizationSubState.hx),
 * con los mismos nombres de variable. Qué cambió: los textos están en español y agrupados en subcategorías,
 * y cada opción está hecha de nuevo sobre el PlayState de Psych 1.0 (JS Engine parte de Psych 0.6 y tiene otro
 * manejo de notas). No están las que dependen de cosas propias de JS Engine (las notas que se saltean y el popup de ms).
 */
class FluxOptionsMenu extends BaseOptionsMenu
{
	/** Las filas que abren una subcategoría y el id de esa subcategoría. */
	var subcategories:Map<Option, String> = new Map();

	public function new(category:String = '')
	{
		title = titleOf(category);
		rpcTitle = 'SK Options'; // Discord Rich Presence
		fill(category);
		super();
	}

	static function titleOf(category:String):String
	{
		return switch (category)
		{
			case 'splashes': 'Splashes y holds';
			case 'ayudas': 'Ayudas para tocar';
			case 'optimizacion': 'Optimización';
			case 'optimizacion/graficos': 'Optimización > Gráficos';
			case 'optimizacion/notas': 'Optimización > Notas';
			case 'optimizacion/scripts': 'Optimización > Scripts';
			case 'optimizacion/memoria': 'Optimización > Memoria';
			case 'accesibilidad': 'Accesibilidad';
			case 'archivos': 'Archivos de los mods';
			case 'freeplay': 'Freeplay y menús';
			case 'pantalla': 'Pantalla';
			case 'ventana': 'Ventana y escritorio';
			case 'control': 'Control';
			default: 'SK Options';
		}
	}

	function fill(category:String):Void
	{
		switch (category)
		{
			case 'splashes':
				addBool('Splashes de notas', 'El destello de las flechas al pegar una nota muy bien.\nSu estilo y su transparencia se cambian en Visuals.', 'noteSplashes');
				addBool('Splashes de holds', 'El brillo de las flechas mientras mantienes una nota larga.', 'holdSplashes');
				var skins:Array<String> = Mods.mergeAllTextsNamed('images/holdCovers/list.txt');
				if(skins.length > 1)
				{
					if(!skins.contains(ClientPrefs.data.holdSkin)) ClientPrefs.data.holdSkin = ClientPrefs.defaultData.holdSkin;
					addOption(new Option('Estilo de los holds:', 'Cómo se ve el brillo de las notas largas.', 'holdSkin', STRING, skins));
				}
				var option:Option = new Option('Opacidad de los holds', 'Cuánto se ve el brillo de las notas largas.', 'holdSplashAlpha', PERCENT);
				option.scrollSpeed = 1.6;
				option.minValue = 0.1;
				option.maxValue = 1;
				option.changeValue = 0.1;
				option.decimals = 1;
				addOption(option);

			case 'ayudas':
				var option:Option = new Option('Fondo de los carriles', 'Una franja negra detrás de las flechas, para ver bien las notas aunque el escenario tenga muchos colores. Con 0% no se ve.', 'laneAlpha', PERCENT);
				option.scrollSpeed = 1.6;
				option.minValue = 0;
				option.maxValue = 1;
				option.changeValue = 0.1;
				option.decimals = 1;
				addOption(option);
				addChoice('Carriles:', 'Si la franja va solo detrás de tus flechas o también detrás de las del oponente.', 'lanesOf', ['Los tuyos', 'Todos'], ['mine', 'all']);
				addBool('Cuenta antes de tu turno', 'En los descansos de más de 4 segundos sale, al lado de tus flechas, cuántos segundos faltan para tu próxima nota.', 'turnCountdown');

			case 'optimizacion':
				addCategory('Gráficos', 'La resolución, los shaders y lo que se dibuja en las canciones: personajes, escenario y calificaciones.', 'optimizacion/graficos');
				addCategory('Notas', 'Cuántas notas hay a la vez en la pantalla, y el botplay.', 'optimizacion/notas');
				addCategory('Scripts', 'Las llamadas a los scripts de los mods en cada nota.', 'optimizacion/scripts');
				addCategory('Memoria', 'El recolector de basura durante las canciones.', 'optimizacion/memoria');

			case 'optimizacion/graficos':
				addChoice('Resolución de dibujo:', 'El juego se dibuja más chico y se agranda al tamaño de la ventana. Con menos resolución corre más rápido y se ve más borroso.', 'renderHeight', FluxShaderQuality.GAME_NAMES, FluxShaderQuality.GAME_HEIGHTS).onChange = FluxShaderQuality.apply;
				addChoice('Calidad de los shaders:', 'Solo baja la resolución de las cámaras con efectos (shaders). En Automática, baja sola si la canción va lenta por los efectos y vuelve a subir cuando puede.', 'shaderHeight', FluxShaderQuality.SHADER_NAMES, FluxShaderQuality.SHADER_HEIGHTS).onChange = FluxShaderQuality.apply;
				addBool('Personajes y escenario', 'Si lo apagas, en las canciones solo se ve el HUD: no se dibujan los personajes ni el escenario.', 'charsAndBG');
				addBool('Mostrar calificaciones', 'Los Sick!!, Good, Bad y Shit al pegar una nota.', 'ratingPopups');
				addBool('Mostrar números de combo', 'Los números del combo al pegar una nota.', 'comboPopups');
				addBool('Luz en las flechas del oponente', 'Si lo apagas, las flechas del oponente no se iluminan cuando canta.', 'opponentLightStrum');
				addBool('Luz en tus flechas', 'Si lo apagas, tus flechas no se iluminan al pegar una nota.', 'playerLightStrum');
				addBool('Luz en las flechas con botplay', 'Si lo apagas, con botplay tus flechas no se iluminan.', 'botLightStrum');

			case 'optimizacion/notas':
				var option:Option = new Option('Máximo de notas en pantalla',
					'Cuántas notas puede haber a la vez en la pantalla (0 = sin límite).\nSirve para los charts con miles de notas: las que sobran aparecen cuando hay lugar.',
					'maxNotes', INT);
				option.displayFormat = '%v';
				option.minValue = 0;
				option.maxValue = 10000;
				option.changeValue = 50;
				option.scrollSpeed = 1000;
				addOption(option);
				addBool('Menos lag con botplay', 'Con botplay no salen las calificaciones, el combo ni los splashes de las notas.\nEl puntaje se cuenta igual.', 'lessBotLag');

			case 'optimizacion/scripts':
				addBool('Sin onSpawnNote en los scripts', 'Los scripts no reciben onSpawnNote cuando aparece cada nota.\nDéjalo apagado si un mod lo usa.', 'noSpawnFunc');
				addBool('Sin eventos de notas en los scripts', 'Los scripts no reciben goodNoteHit ni opponentNoteHit (ni los Pre).\nMuchos mods los usan para sus mecánicas.', 'noHitFuncs');

			case 'optimizacion/memoria':
				addBool('Recolector de basura en canciones', 'Si lo apagas, el juego no libera memoria durante la canción: evita tirones,\npero usa más RAM. Al salir de la canción vuelve a prenderse.', 'enableGC');

			case 'accesibilidad':
				var option:Option = new Option('Daltonismo:',
					"Corrige los colores de todo el juego para que se distingan mejor.\nProtanopia y deuteranopia: rojo y verde. Tritanopia: azul y amarillo.",
					'colorblindMode', STRING, FluxAccessibility.COLORBLIND_MODES);
				addOption(option);
				option.onChange = FluxAccessibility.applyColorblind;

				var option:Option = new Option('Intensidad del filtro', 'Cuánto corrige los colores el filtro de daltonismo.', 'colorblindIntensity', INT);
				option.displayFormat = '%v%';
				option.minValue = 10;
				option.maxValue = 100;
				option.changeValue = 10;
				option.scrollSpeed = 40;
				addOption(option);
				option.onChange = FluxAccessibility.applyColorblind;

				arrowOption = new Option('Colores de flechas:',
					'Flechas con colores para daltónicos, solos o junto con el filtro. Reemplazan a los de Note Colors.\nLas notas de los mods que traen sus propios dibujos no cambian.',
					'arrowPalette', STRING, FluxArrowPalettes.MODES);
				addOption(arrowOption);
				arrowOption.onChange = FluxArrowPalettes.refresh;

				var option:Option = new Option('Temblor de la cámara', 'Cuánto tiembla la pantalla en las canciones, también con los scripts de los mods.\nEn 0% no tiembla nada.', 'cameraShake', INT);
				option.displayFormat = '%v%';
				option.minValue = 0;
				option.maxValue = 100;
				option.changeValue = 10;
				option.scrollSpeed = 60;
				addOption(option);
				option.onChange = onChangeShake;

				var option:Option = new Option('Letras de los menús', 'El tamaño de las letras de los menús.', 'menuTextScale', INT);
				option.displayFormat = '%v%';
				option.minValue = 80;
				option.maxValue = 130;
				option.changeValue = 5;
				option.scrollSpeed = 30;
				addOption(option);
				option.onChange = onChangeTextScale;

				var option:Option = addBool('Letra para dislexia',
					'Los textos usan la letra OpenDyslexic, más fácil de leer con dislexia.\nLas letras grandes de los menús son dibujos y no cambian.', 'dyslexicFont');
				option.onChange = onChangeFont;

				var option:Option = new Option('Tamaño del HUD', 'Agranda la barra de vida, los íconos, el puntaje y la barra de tiempo en las canciones.', 'hudScale', INT);
				option.displayFormat = '%v%';
				option.minValue = 100;
				option.maxValue = 150;
				option.changeValue = 5;
				option.scrollSpeed = 30;
				addOption(option);

			case 'freeplay':
				addBool('Juntar los mixes', 'Las dificultades de la versión Erect salen con las de su canción, y los Pico Mix, BF Mix y los demás\nse eligen con TAB. Si lo apagas, cada mix sale como una canción aparte.', 'groupMixes');
				addBool('Menús de los mods', 'Un mod puede cambiar el menú principal (fondo, opciones, botones) y poner dibujos, sonidos y música\nen los otros. Si lo apagas, los menús quedan como siempre.', 'modMenus');

			case 'archivos':
				addBool('Modo seguro', 'Los scripts de los mods solo guardan y borran adentro de la carpeta mods, leen los archivos del juego\ny no abren programas. Apágalo solo si un mod lo necesita y confías en quien lo hizo.', 'safeMode');
				var rest:String = '\nSolo cuenta con el modo seguro apagado.';
				addBool('Archivos de datos', 'Si los scripts pueden tocar los .txt, .json, .xml, .csv, shaders...' + rest, 'fileAccessData');
				addBool('Scripts', 'Si los scripts pueden tocar otros scripts (.lua, .hx, .flux, .luaj...).' + rest, 'fileAccessScripts');
				addBool('Imágenes', 'Si los scripts pueden tocar las imágenes (.png, .jpg, .astc...).' + rest, 'fileAccessImages');
				addBool('Audios', 'Si los scripts pueden tocar los audios (.ogg, .mp3, .wav, .flac).' + rest, 'fileAccessAudio');
				addBool('Otros archivos', 'Si los scripts pueden tocar cualquier otro tipo de archivo.' + rest, 'fileAccessOther');
				for (option in optionsArray) option.onChange = flux.safety.FluxFileGuard.apply;

			case 'pantalla':
				var option:Option = new Option('Pantalla completa',
					'Pone o saca la pantalla completa. También con F11 (en algunas laptops, Fn+F11) o Alt+Enter.', null, BOOL);
				option.getValue = function() return FlxG.fullscreen;
				option.setValue = function(value:Dynamic) { FluxFullscreen.set(value == true); return value; };
				addOption(option);

				var option:Option = new Option('Cursor del sistema', 'Usa el cursor de tu computadora en vez del de SKEngine.', 'systemCursor', BOOL);
				option.onChange = flux.input.FluxCursor.apply;
				addOption(option);

				var option:Option = new Option('Tamaño del cursor', 'El tamaño del cursor del mouse de SKEngine.', 'cursorSize', INT);
				option.displayFormat = '%v%';
				option.minValue = 75;
				option.maxValue = 250;
				option.changeValue = 25;
				option.scrollSpeed = 50;
				option.onChange = flux.input.FluxCursor.apply;
				addOption(option);

				#if FLUX3DRTX_ALLOWED
				var names:Array<String> = ['Automática', 'Baja', 'Media', 'Alta', 'RTX', 'RTX Ultra'];
				var values:Array<String> = ['auto', 'low', 'medium', 'high', 'rtx', 'ultra'];
				var option:Option = new Option('Calidad 3D (RTX):',
					'Las escenas en 3D de los mods (Flux3DRTXEngine). RTX calcula la luz con rayos: necesita una placa de video potente.\nSi un mod elige su calidad, gana la del mod.',
					null, STRING, names);
				option.getValue = function() return names[Std.int(Math.max(0, values.indexOf(ClientPrefs.data.rtxQuality)))];
				option.setValue = function(value:Dynamic) { ClientPrefs.data.rtxQuality = values[Std.int(Math.max(0, names.indexOf(value)))]; return value; };
				option.curOption = names.indexOf(option.getValue()); // (sin variable, la opción no lo busca sola)
				addOption(option);

				var noteNames:Array<String> = ['No', 'Flechas 3D', 'Mis notas en 3D'];
				var noteValues:Array<String> = ['no', 'arrows', 'skin'];
				var option:Option = new Option('Notas en 3D:',
					'Dibuja las notas de todas las canciones en 3D. "Mis notas en 3D" recorta tu Note Skin (o la del mod).\nLos modcharts también las mueven. Si un mod pone las suyas, ganan las del mod.',
					null, STRING, noteNames);
				option.getValue = function() return noteNames[Std.int(Math.max(0, noteValues.indexOf(ClientPrefs.data.rtxNotes)))];
				option.setValue = function(value:Dynamic) { ClientPrefs.data.rtxNotes = noteValues[Std.int(Math.max(0, noteNames.indexOf(value)))]; return value; };
				option.curOption = noteNames.indexOf(option.getValue());
				addOption(option);
				#end

			case 'control':
				var option:Option = new Option('Zona muerta de las palancas',
					'Cuánto hay que mover una palanca del control para que cuente.\nSúbela si las flechas se aprietan solas.', 'stickDeadZone', INT);
				option.displayFormat = '%v%';
				option.minValue = 5;
				option.maxValue = 60;
				option.changeValue = 5;
				option.scrollSpeed = 30;
				addOption(option);
				option.onChange = flux.input.FluxGamepadSticks.applySettings;
				addBool('Diagonales con las palancas', 'En las canciones, mover una palanca en diagonal aprieta dos flechas a la vez.\nEn los menús nunca cuentan.', 'stickDiagonals');
				addBool('Tocar notas con las palancas', 'En las canciones de 4 teclas, las dos palancas del control también tocan las flechas.', 'stickNotes');

			case 'ventana':
				addBool('Eventos de la ventana', 'Una canción puede cambiar la ventana del juego: el título, los colores, hacerla temblar o transparente,\ny poner efectos en toda la pantalla del juego. Al salir de la canción vuelve a como estaba.', 'windowEvents');
				#if windows
				var back:String = '\nAl salir de la canción vuelve a como estaba.';
				addBool('Barra de tareas e íconos', 'Una canción puede esconder la barra de tareas y los íconos del escritorio, o correrlos.' + back, 'windowDesktop');
				addBool('Fondo de pantalla', 'Una canción puede cambiar el fondo de pantalla de tu computadora.' + back, 'windowWallpaper');
				addBool('Fotos de la pantalla', 'Una canción puede sacarle una foto a toda tu pantalla y guardarla en la carpeta del juego.\nPuede salir algo privado: préndelo solo con mods en los que confías.', 'windowScreen');
				for (option in optionsArray) option.onChange = flux.safety.FluxFileGuard.apply;
				addBool('Borrar las fotos al salir', 'Al cerrar el juego se borran las fotos de la pantalla que sacaron las canciones.', 'windowCleanPhotos');
				#end

			default: // Flux Options
				addCategory('Splashes y holds', 'El destello de las notas y el brillo de las notas largas: se apagan por separado.', 'splashes');
				addCategory('Ayudas para tocar', 'El fondo de los carriles y la cuenta antes de tu turno.', 'ayudas');
				addCategory('Optimización', 'Opciones para que SKEngine corra más rápido en computadoras y celulares lentos.', 'optimizacion');
				addCategory('Accesibilidad', 'Daltonismo, temblor de la cámara, y el tamaño de las letras y del HUD.', 'accesibilidad');
				addCategory('Freeplay y menús', 'Cómo salen las canciones en la lista, y los menús propios de los mods.', 'freeplay');
				addCategory('Archivos de los mods', 'El modo seguro: qué archivos de la computadora pueden tocar los scripts de los mods.', 'archivos');
				addCategory('Pantalla', 'La pantalla completa, el cursor del mouse y la calidad de las escenas en 3D.', 'pantalla');
				addCategory('Ventana y escritorio', 'Qué pueden cambiar las canciones de la ventana del juego y de tu escritorio.', 'ventana');
				addCategory('Control', 'Las palancas del control: zona muerta, diagonales y si tocan las notas.', 'control');
		}
	}

	/** Una fila que abre una subcategoría (con Enter). */
	function addCategory(name:String, description:String, id:String):Option
	{
		var option:Option = new Option(name, description, null, STRING, ['>']);
		option.getValue = function() return '>';
		option.setValue = function(value:Dynamic) return value;
		subcategories.set(option, id);
		return addOption(option);
	}

	/** Una opción de la que se ve un nombre y se guarda otra cosa (un número, un texto corto). */
	function addChoice(name:String, description:String, variable:String, names:Array<String>, values:Array<Dynamic>):Option
	{
		var option:Option = new Option(name, description, null, STRING, names);
		option.getValue = function() return names[Std.int(Math.max(0, values.indexOf(Reflect.getProperty(ClientPrefs.data, variable))))];
		option.setValue = function(value:Dynamic) { Reflect.setProperty(ClientPrefs.data, variable, values[Std.int(Math.max(0, names.indexOf(value)))]); return value; };
		option.curOption = names.indexOf(option.getValue()); // (sin variable, la opción no lo busca sola)
		option.defaultValue = names[Std.int(Math.max(0, values.indexOf(Reflect.getProperty(ClientPrefs.defaultData, variable))))];
		return addOption(option);
	}

	function addBool(name:String, description:String, variable:String):Option
		return addOption(new Option(name, description, variable, BOOL));

	override function update(elapsed:Float)
	{
		if (!bindingKey && nextAccept <= 0 && curOption != null && subcategories.exists(curOption) && controls.ACCEPT)
		{
			FlxG.sound.play(Paths.sound('scrollMenu'));
			openSubState(new FluxOptionsMenu(subcategories.get(curOption)));
			return;
		}
		super.update(elapsed);
	}

	// la descripción cambia de letra en el momento, para ver cómo queda la letra para dislexia
	function onChangeFont()
	{
		descText.font = Paths.font('vcr.ttf');
		placeDescription();
	}

	/** El tamaño con el que están escritas las letras ahora. */
	var shownTextScale:Float = FluxAccessibility.textScale;

	function onChangeTextScale()
	{
		var scale:Float = FluxAccessibility.textScale;
		FluxAccessibility.applyTextScale(shownTextScale, scale);
		shownTextScale = scale;
	}

	/** Un temblor de prueba, igual de fuerte que el de una canción. */
	function onChangeShake()
		FlxG.camera.shake(0.02, 0.35);

	// las cuatro notas de arriba, para ver los colores mientras se eligen
	var arrows:FlxTypedGroup<Note> = null;
	var arrowOption:Option = null;
	var arrowTweens:Array<FlxTween> = [];

	function showArrows(show:Bool):Void
	{
		if (arrows == null)
		{
			if (!show) return;
			arrows = new FlxTypedGroup<Note>();
			for (i in 0...Note.colArray.length)
			{
				var arrow:Note = new Note(0, i, null, false, true);
				arrow.setPosition(370 + (560 / Note.colArray.length) * i, -200);
				arrows.add(arrow);
			}
			add(arrows);
		}
		for (tween in arrowTweens) tween.cancel();
		arrowTweens = [for (arrow in arrows) FlxTween.tween(arrow, {y: show ? 90 : -200}, 0.35, {ease: FlxEase.quadInOut})];
	}

	override function changeSelection(change:Int = 0)
	{
		super.changeSelection(change);
		if (arrowOption != null) showArrows(curOption == arrowOption);
	}

	override function destroy()
	{
		for (tween in arrowTweens) tween.cancel();
		if (arrows != null) Note.globalRgbShaders = [];
		super.destroy();
	}
}
