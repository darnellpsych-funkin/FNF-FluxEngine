package flux.scripting.custom;

#if FLUX_SCRIPTS_ALLOWED
import backend.ui.PsychUIInputText;
import flixel.group.FlxGroup;
import flixel.util.FlxSpriteUtil;
import flixel.util.FlxStringUtil;

using StringTools;

/** Algo que se puede elegir en la pantalla, con el teclado o con el mouse. */
private typedef FluxCustomButton =
{
	var x:Float;
	var y:Float;
	var width:Float;
	var height:Float;
	var press:Void->Void;
}

/**
 * Opciones > Custom Scripts: los scripts de la carpeta `custom_scripts/`. Se prenden y se apagan, y se crean nuevos: un add-on
 * (de 1 a 3 lenguajes de Flux) o un lenguaje desde cero, con un ejemplo que ya funciona (FluxCustomTemplates).
 */
class FluxCustomMenu extends MusicBeatSubstate
{
	static inline var ACCENT:FlxColor = 0xFF46D9C0;
	static inline var GRAY:FlxColor = 0xFFB4BCC8;
	static inline var RED:FlxColor = 0xFFFF7A7A;
	static inline var MARGIN:Int = 28;
	static inline var ROW_HEIGHT:Int = 58;
	static inline var ROWS:Int = 9;
	static inline var LIST_WIDTH:Int = 772;

	static var selected:Int = 0;

	/** Las filas: un script, o un tipo que tiene un problema. */
	var rows:Array<{file:String, language:FluxCustomLanguage}> = [];
	var scroll:Int = 0;

	/** Lo que se dibuja de nuevo cada vez que cambia algo. */
	var page:FlxTypedGroup<FlxSprite>;
	var buttons:Array<FluxCustomButton> = [];
	var cursor:FlxSprite;
	var current:Int = 0;

	/** Dónde está el asistente: 'list', 'kind', 'languages', 'types', 'name' o 'done'. */
	var step:String = 'list';

	// lo que se está creando
	var chosen:Array<String> = [];
	var isAddon:Bool = false;
	var type:FluxCustomLanguage = null; // otro script de este tipo
	var nameInput:PsychUIInputText;
	var extensionInput:PsychUIInputText;
	var extensionTouched:Bool = false;
	var warning:FlxText;
	var created:String = null;

	var hadMouse:Bool = false;

	override function create():Void
	{
		hadMouse = FlxG.mouse.visible;
		FlxG.mouse.visible = true;
		var bg:FlxSprite = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
		bg.antialiasing = ClientPrefs.data.antialiasing;
		bg.color = 0xFF1E6B66;
		bg.screenCenter();
		add(bg);
		add(box(0, 0, FlxG.width, FlxG.height, FlxColor.BLACK, 0.45));
		add(box(0, 0, FlxG.width, 56, FlxColor.BLACK, 0.65));
		add(label(0, 12, FlxG.width, 28, 'CUSTOM SCRIPTS', ACCENT, CENTER));
		add(box(0, FlxG.height - 40, FlxG.width, 40, FlxColor.BLACK, 0.65));

		page = new FlxTypedGroup<FlxSprite>();
		add(page);
		cursor = new FlxSprite();
		add(cursor);

		nameInput = new PsychUIInputText(0, 0, 420, '', 22);
		nameInput.maxLength = 24;
		nameInput.onChange = function(old:String, now:String) onType(true);
		extensionInput = new PsychUIInputText(0, 0, 200, '', 22);
		extensionInput.maxLength = 16;
		extensionInput.onChange = function(old:String, now:String) onType(false);
		for (input in [nameInput, extensionInput])
		{
			input.textObj.font = Paths.font('vcr.ttf');
			input.visible = input.active = false;
			add(input);
		}

		FluxCustomLanguages.reload();
		show('list');
		cameras = [FlxG.cameras.list[FlxG.cameras.list.length - 1]];
		super.create();
		FlxG.signals.focusGained.add(onFocusGained);
	}

	/** Al volver de la carpeta o del editor de texto: puede haber scripts nuevos. */
	function onFocusGained():Void
	{
		if (step != 'list')
			return;
		FluxCustomLanguages.reload();
		show('list', true);
	}

	override function destroy():Void
	{
		FlxG.signals.focusGained.remove(onFocusGained);
		FlxG.mouse.visible = hadMouse;
		PsychUIInputText.focusOn = null;
		super.destroy();
	}

	// ----- Dibujar -----

	function box(x:Float, y:Float, width:Int, height:Int, color:FlxColor, alpha:Float, radius:Float = 0):FlxSprite
	{
		var sprite:FlxSprite = new FlxSprite(x, y);
		if (radius > 0)
		{
			sprite.makeGraphic(width, height, FlxColor.TRANSPARENT, true);
			FlxSpriteUtil.drawRoundRect(sprite, 0, 0, width, height, radius, radius, color);
		}
		else
			sprite.makeGraphic(width, height, color);
		sprite.alpha = alpha;
		return sprite;
	}

	function label(x:Float, y:Float, width:Float, size:Int, text:String, color:FlxColor, ?align:FlxTextAlign):FlxText
	{
		var result:FlxText = new FlxText(x, y, width, text, size);
		result.setFormat(Paths.font('vcr.ttf'), size, color, align != null ? align : LEFT, OUTLINE, FlxColor.BLACK);
		result.borderSize = 1.25;
		result.antialiasing = ClientPrefs.data.antialiasing;
		return result;
	}

	/** Un botón: una caja con texto (y una explicación abajo, si tiene). */
	function button(x:Float, y:Float, width:Int, height:Int, text:String, press:Void->Void, ?detail:String, color:FlxColor = 0xFF16323A, size:Int = 20):Void
	{
		page.add(box(x, y, width, height, color, 0.92, 14));
		var title:FlxText = label(x + 14, y, width - 28, size, text, FlxColor.WHITE, detail == null ? CENTER : LEFT);
		title.y = detail == null ? y + (height - title.height) / 2 : y + 14;
		page.add(title);
		if (detail != null)
			page.add(label(x + 14, title.y + title.height + 6, width - 28, 16, detail, GRAY));
		buttons.push({x: x, y: y, width: width, height: height, press: press});
	}

	function hint(text:String):Void
		page.add(label(MARGIN, FlxG.height - 30, FlxG.width - MARGIN * 2, 16, text, GRAY));

	/** Dibuja una página. `keep`: el cursor queda donde estaba. */
	function show(next:String, keep:Bool = false):Void
	{
		step = next;
		for (sprite in page.members)
			if (sprite != null)
				sprite.destroy();
		page.clear();
		buttons = [];
		warning = null;
		var typing:Bool = step == 'name';
		nameInput.visible = nameInput.active = typing;
		extensionInput.visible = extensionInput.active = typing && type == null;
		if (!typing)
			PsychUIInputText.focusOn = null;
		if (!keep)
			current = 0;

		switch (step)
		{
			case 'list':
				drawList();
			case 'kind':
				drawKind();
			case 'languages':
				drawLanguages();
			case 'types':
				drawTypes();
			case 'name':
				drawName();
			case 'done':
				drawDone();
		}
		moveCursor(0, true);
	}

	// ----- La lista -----

	static inline var LIST_BUTTONS:Int = 3;

	function drawList():Void
	{
		rows = [for (language in FluxCustomLanguages.all()) if (language.problem != null) {file: null, language: language}];
		for (file in FluxCustomScripts.files())
			rows.push({file: file, language: null});
		selected = Std.int(FlxMath.bound(selected, 0, Math.max(0, rows.length - 1)));
		scroll = Std.int(FlxMath.bound(scroll, Math.max(0, selected - ROWS + 1), selected));

		page.add(box(MARGIN - 8, 72, LIST_WIDTH + 16, ROWS * ROW_HEIGHT + 16, FlxColor.BLACK, 0.5, 14));
		for (i in 0...ROWS)
		{
			var row = rows[scroll + i];
			if (row == null)
				break;
			drawRow(row, 80 + i * ROW_HEIGHT);
			var index:Int = scroll + i;
			buttons.push({x: MARGIN, y: 80 + i * ROW_HEIGHT, width: LIST_WIDTH, height: ROW_HEIGHT - 6, press: function() toggle(index)});
		}
		if (rows.length == 0)
			page.add(label(MARGIN, 280, LIST_WIDTH, 22, 'Todavía no hay scripts.\nElige "Crear" para hacer el primero, o copia\nlos tuyos en la carpeta custom_scripts.', GRAY, CENTER));
		else if (rows.length > ROWS)
			page.add(label(MARGIN, 80 + ROWS * ROW_HEIGHT + 14, LIST_WIDTH, 16, '${scroll + 1} a ${Std.int(Math.min(scroll + ROWS, rows.length))} de ${rows.length}', GRAY, RIGHT));

		var x:Float = MARGIN + LIST_WIDTH + 28;
		var width:Int = Std.int(FlxG.width - MARGIN - x);
		button(x, 72, width, 84, 'Crear', function() startCreating(), 'Add-on, desde cero u otro script.', 0xFF1C7A6C, 24);
		button(x, 168, width, 56, 'Abrir la carpeta', openFolder);
		button(x, 236, width, 56, 'Volver a leer', function()
		{
			FluxCustomLanguages.reload();
			FluxStateScripts.reloadSoon();
			FlxG.sound.play(Paths.sound('confirmMenu'), 0.5);
			show('list', true);
		});
		page.add(label(x, 316, width, 18,
			'Los scripts de custom_scripts corren en todas las canciones, sin hacer un mod.\n\nLos cambios se ven al empezar o reiniciar una canción.\n\nLos que terminan con una "g" (.bfg, .luag...) corren también en los menús. Si cambias uno de esos, elige "Volver a leer".',
			GRAY));

		hint('Flechas: moverse   Enter: prender, apagar o elegir   Esc: volver');
		if (current < 0 || current >= buttons.length)
			current = 0;
	}

	function drawRow(row:{file:String, language:FluxCustomLanguage}, y:Float):Void
	{
		if (row.file == null)
		{
			page.add(box(MARGIN, y, LIST_WIDTH, ROW_HEIGHT - 6, 0xFF3A1518, 0.85, 10));
			page.add(label(MARGIN + 14, y + 6, LIST_WIDTH - 28, 18, row.language.folder, RED));
			page.add(label(MARGIN + 14, y + 29, LIST_WIDTH - 28, 14, shorten(row.language.problem, 88), GRAY));
			return;
		}
		var on:Bool = FluxCustomScripts.isOn(row.file);
		page.add(box(MARGIN, y, LIST_WIDTH, ROW_HEIGHT - 6, 0xFF10262C, 0.85, 10));
		page.add(box(MARGIN + 12, y + 13, 54, 26, on ? 0xFF1FAF7A : 0xFF50585F, 1, 26));
		page.add(box(MARGIN + (on ? 42 : 14), y + 15, 22, 22, FlxColor.WHITE, 1, 22));

		var name:String = row.file.substr(FluxCustomLanguages.FOLDER.length);
		var title:FlxText = label(MARGIN + 82, y + 6, LIST_WIDTH - 96, 20, shorten(name, 52), on ? FlxColor.WHITE : GRAY);
		page.add(title);
		var detail:String = FluxCustomScripts.languageOf(row.file);
		for (language in FluxCustomLanguages.all())
			if (language.problem == null && language.name == detail)
				detail += ' (' + language.describe() + (language.author.length > 0 ? ', de ${language.author}' : '') + ')';
		if (FluxScriptHandler.isGlobalScript(row.file))
			detail += ' - también en los menús';
		page.add(label(MARGIN + 82, y + 30, LIST_WIDTH - 96, 14, shorten(detail, 78), GRAY));
	}

	static function shorten(text:String, max:Int):String
		return text.length > max ? text.substr(0, max - 3) + '...' : text;

	function toggle(index:Int):Void
	{
		selected = index;
		var row = rows[index];
		if (row.file == null) // un tipo con un problema: el texto entero
		{
			FlxG.sound.play(Paths.sound('cancelMenu'), 0.6);
			return;
		}
		var on:Bool = !FluxCustomScripts.isOn(row.file);
		FluxCustomScripts.setOn(row.file, on);
		FlxG.sound.play(Paths.sound(on ? 'confirmMenu' : 'cancelMenu'), 0.5);
		show('list', true);
	}

	function openFolder():Void
	{
		if (!FileSystem.exists(FluxCustomLanguages.FOLDER))
			FileSystem.createDirectory(FluxCustomLanguages.FOLDER);
		CoolUtil.openFolder(FluxCustomLanguages.FOLDER.substr(0, FluxCustomLanguages.FOLDER.length - 1));
	}

	// ----- Crear -----

	function usableTypes():Array<FluxCustomLanguage>
		return FluxCustomLanguages.all().filter(language -> language.problem == null && language.folder.startsWith(FluxCustomLanguages.FOLDER));

	function startCreating():Void
	{
		chosen = [];
		type = null;
		created = null;
		extensionTouched = false;
		nameInput.text = '';
		extensionInput.text = '';
		show('kind');
	}

	static inline var PANEL_X:Int = 190;
	static inline var PANEL_WIDTH:Int = 900;

	function panel(title:String, height:Int, ?subtitle:String):Float
	{
		var y:Float = 56 + (FlxG.height - 96 - height) / 2;
		page.add(box(PANEL_X, y, PANEL_WIDTH, height, FlxColor.BLACK, 0.72, 18));
		page.add(label(PANEL_X, y + 22, PANEL_WIDTH, 28, title, ACCENT, CENTER));
		if (subtitle != null)
			page.add(label(PANEL_X + 30, y + 62, PANEL_WIDTH - 60, 18, subtitle, GRAY, CENTER));
		return y;
	}

	function drawKind():Void
	{
		var types:Array<FluxCustomLanguage> = usableTypes();
		var y:Float = panel('¿Qué quieres crear?', types.length > 0 ? 400 : 300) + 84;
		var width:Int = PANEL_WIDTH - 80;
		button(PANEL_X + 40, y, width, 88, 'Un add-on', function()
		{
			isAddon = true;
			show('languages');
		}, 'Junta de 1 a ${FluxCustomLanguage.MAX_LANGUAGES} lenguajes de SKEngine, con tu extensión, tus palabras y tus comandos.', 0xFF16323A, 24);
		button(PANEL_X + 40, y + 100, width, 88, 'Un script desde cero', function()
		{
			isAddon = false;
			chosen = [];
			show('name');
		}, 'Un lenguaje tuyo, en español, con tus palabras, tus eventos y tus comandos.', 0xFF16323A, 24);
		if (types.length > 0)
			button(PANEL_X + 40, y + 200, width, 88, 'Otro script', function()
			{
				if (types.length == 1)
				{
					type = types[0];
					show('name');
				}
				else
					show('types');
			}, 'Un script más de un tipo que ya creaste.', 0xFF16323A, 24);
		hint('Flechas: moverse   Enter: elegir   Esc: volver');
	}

	static inline var COLUMNS:Int = 4;

	function drawLanguages():Void
	{
		var bases = FluxCustomLanguages.bases();
		var lines:Int = Math.ceil(bases.length / COLUMNS);
		var y:Float = panel('Elige los lenguajes de tu add-on', 190 + lines * 58,
			'De 1 a ${FluxCustomLanguage.MAX_LANGUAGES}. El primero que elijas es el principal.   (${chosen.length} de ${FluxCustomLanguage.MAX_LANGUAGES})') + 100;
		var width:Int = Std.int((PANEL_WIDTH - 60 - 10 * (COLUMNS - 1)) / COLUMNS);
		for (i in 0...bases.length)
		{
			var base = bases[i];
			var order:Int = chosen.indexOf(base.id);
			var x:Float = PANEL_X + 30 + (i % COLUMNS) * (width + 10);
			var top:Float = y + Std.int(i / COLUMNS) * 58;
			button(x, top, width, 48, (order >= 0 ? '${order + 1}. ' : '') + base.name, function() choose(base.id), null, order >= 0 ? 0xFF1C7A6C : 0xFF16323A, 17);
		}
		button(PANEL_X + PANEL_WIDTH / 2 - 130, y + lines * 58 + 14, 260, 52, 'Seguir', function()
		{
			if (chosen.length == 0)
			{
				FlxG.sound.play(Paths.sound('cancelMenu'), 0.6);
				return;
			}
			show('name');
		}, null, chosen.length > 0 ? 0xFF1C7A6C : 0xFF3A4248);
		hint('Flechas: moverse   Enter: elegir o sacar   Esc: volver');
	}

	function choose(id:String):Void
	{
		if (!chosen.remove(id))
		{
			if (chosen.length >= FluxCustomLanguage.MAX_LANGUAGES)
			{
				FlxG.sound.play(Paths.sound('cancelMenu'), 0.6);
				return;
			}
			chosen.push(id);
		}
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.6);
		show('languages', true);
	}

	function drawTypes():Void
	{
		var types:Array<FluxCustomLanguage> = usableTypes().slice(0, 7);
		var y:Float = panel('¿De qué tipo?', 110 + types.length * 62) + 84;
		for (i in 0...types.length)
		{
			var item:FluxCustomLanguage = types[i];
			button(PANEL_X + 40, y + i * 62, PANEL_WIDTH - 80, 54, '${item.name} (${item.extension})', function()
			{
				type = item;
				show('name');
			});
		}
		hint('Flechas: moverse   Enter: elegir   Esc: volver');
	}

	function drawName():Void
	{
		var names:String = [for (id in chosen) FluxCustomLanguages.base(id).name].join(' + ');
		var y:Float = panel(type != null ? 'Otro script de ${type.name}' : (isAddon ? 'Tu add-on' : 'Tu lenguaje'), 340,
			type != null ? 'Escribe el nombre del archivo.' : (isAddon ? names : 'Escribe cómo se llama y con qué termina el nombre de sus archivos.'));
		page.add(label(PANEL_X + 120, y + 116, 160, 22, 'Nombre', FlxColor.WHITE));
		nameInput.setPosition(PANEL_X + 290, y + 112);
		if (type == null)
		{
			page.add(label(PANEL_X + 120, y + 168, 160, 22, 'Extensión', FlxColor.WHITE));
			page.add(label(PANEL_X + 272, y + 168, 20, 22, '.', FlxColor.WHITE));
			extensionInput.setPosition(PANEL_X + 290, y + 164);
		}
		warning = label(PANEL_X + 30, y + 212, PANEL_WIDTH - 60, 18, '', GRAY, CENTER);
		page.add(warning);
		button(PANEL_X + PANEL_WIDTH / 2 - 130, y + 258, 260, 56, 'Crear', finish, null, 0xFF1C7A6C, 24);
		hint(type == null ? 'Tab: pasar de un dato al otro   Enter: crear   Esc: volver' : 'Enter: crear   Esc: volver');
		write(nameInput);
		check();
	}

	/** Pasa a escribir en ese dato. */
	static function write(input:PsychUIInputText):Void
	{
		PsychUIInputText.focusOn = input;
		input.caretIndex = input.text.length;
		input.updateCaret();
	}

	/** Al escribir el nombre, la extensión se propone sola (hasta que el jugador escribe la suya). */
	function onType(isName:Bool):Void
	{
		if (step != 'name')
			return;
		if (!isName)
			extensionTouched = extensionInput.text.length > 0;
		else if (type == null && !extensionTouched)
			extensionInput.text = suggest(nameInput.text);
		check();
	}

	/** "Mi Script" -> "miscript"; si es de Flux o ya está, le suma un número. */
	static function suggest(name:String):String
	{
		var text:String = ~/[^a-z0-9]/g.replace(FluxCustomWords.normalize(name), '').substr(0, 10);
		if (text.length == 0)
			return '';
		var free:String = text;
		var i:Int = 2;
		while (problemOf('.$free') != null && i < 20)
			free = text + i++;
		return free;
	}

	static function problemOf(extension:String):String
	{
		var problem:String = FluxCustomLanguages.checkExtension(extension);
		if (problem != null)
			return problem;
		var other:FluxCustomLanguage = FluxCustomLanguages.byExtension(extension);
		return other != null ? 'la extensión "$extension" ya es de "${other.name}"' : null;
	}

	/** Revisa los datos y dice qué se va a crear. Devuelve si está todo bien. */
	function check():Bool
	{
		var name:String = nameInput.text.trim();
		var problem:String = null;
		if (FluxCustomCommands.identifier(name).replace('_', '').length == 0)
			problem = name.length == 0 ? '' : 'el nombre necesita alguna letra o número';
		else if (type == null)
			problem = problemOf('.' + extensionInput.text.trim().toLowerCase());
		if (warning != null)
		{
			warning.color = problem != null ? RED : GRAY;
			warning.text = problem != null ? problem : 'Se va a crear ' + (type != null ? FluxCustomTemplates.scriptPath(type, name) : FluxCustomTemplates.folderPath(name));
		}
		return problem == null;
	}

	function finish():Void
	{
		if (!check())
		{
			FlxG.sound.play(Paths.sound('cancelMenu'), 0.6);
			write(type == null && nameInput.text.trim().length > 0 ? extensionInput : nameInput);
			return;
		}
		var name:String = nameInput.text.trim();
		try
		{
			created = type != null ? FluxCustomTemplates.createScript(type, name)
				: FluxCustomTemplates.create(name, '.' + extensionInput.text.trim().toLowerCase(), isAddon ? chosen : null);
		}
		catch (e:Dynamic)
		{
			warning.color = RED;
			warning.text = 'no se pudo crear: $e';
			return;
		}
		FlxG.sound.play(Paths.sound('confirmMenu'), 0.6);
		show('done');
	}

	function drawDone():Void
	{
		var folder:String = created.substr(0, created.lastIndexOf('/') + 1);
		var y:Float = panel('¡Listo!', 340);
		var text:String = type != null ? 'Se creó $created y ya está prendido.'
			: 'En $folder están:\n\n${created.substr(folder.length)}: tu primer script, que ya funciona\nlenguaje.json: tus palabras y tus comandos\nLEEME.txt: todo lo que puedes escribir';
		page.add(label(PANEL_X + 60, y + 74, PANEL_WIDTH - 120, 20, text, FlxColor.WHITE));
		page.add(label(PANEL_X + 60, y + 214, PANEL_WIDTH - 120, 18, 'Se abren con el Bloc de notas. Pruébalo en cualquier canción.', GRAY));
		button(PANEL_X + PANEL_WIDTH / 2 - 290, y + 262, 280, 54, 'Abrir la carpeta', function() CoolUtil.openFolder(folder.substr(0, folder.length - 1)));
		button(PANEL_X + PANEL_WIDTH / 2 + 10, y + 262, 280, 54, 'Volver a la lista', function() show('list'), null, 0xFF1C7A6C);
		current = 1;
		hint('Flechas: moverse   Enter: elegir   Esc: volver');
	}

	// ----- Moverse -----

	/** El botón más cerca en esa dirección (0, 0: solo dibuja el cursor). */
	function moveCursor(dx:Int, ?quiet:Bool = false, dy:Int = 0):Void
	{
		if (buttons.length == 0)
		{
			cursor.visible = false;
			return;
		}
		var from:FluxCustomButton = buttons[current];
		if (dx != 0 || dy != 0)
		{
			var best:Int = -1;
			var bestScore:Float = Math.POSITIVE_INFINITY;
			for (i in 0...buttons.length)
			{
				var to:FluxCustomButton = buttons[i];
				var ahead:Float = dx != 0 ? (to.x + to.width / 2 - from.x - from.width / 2) * dx : (to.y + to.height / 2 - from.y - from.height / 2) * dy;
				var side:Float = dx != 0 ? Math.abs(to.y + to.height / 2 - from.y - from.height / 2) : Math.abs(to.x + to.width / 2 - from.x - from.width / 2);
				if (i == current || ahead < 2)
					continue;
				var score:Float = ahead + side * 2;
				if (score < bestScore)
				{
					bestScore = score;
					best = i;
				}
			}
			if (best >= 0)
				current = best;
		}
		var target:FluxCustomButton = buttons[current];
		cursor.visible = true;
		cursor.makeGraphic(Std.int(target.width + 8), Std.int(target.height + 8), FlxColor.TRANSPARENT, true);
		FlxSpriteUtil.drawRoundRect(cursor, 2, 2, target.width + 4, target.height + 4, 16, 16, FlxColor.TRANSPARENT, {thickness: 3, color: ACCENT});
		cursor.setPosition(target.x - 4, target.y - 4);
		if (step == 'list' && current < listRows())
			selected = scroll + current;
		if (!quiet)
			FlxG.sound.play(Paths.sound('scrollMenu'), 0.5);
	}

	/** Cuántas filas se ven (los primeros botones de la lista). */
	inline function listRows():Int
		return buttons.length - LIST_BUTTONS;

	function back():Void
	{
		FlxG.sound.play(Paths.sound('cancelMenu'), 0.6);
		switch (step)
		{
			case 'list':
				close();
			case 'kind' | 'done':
				show('list');
			case 'name':
				if (type != null)
					show(usableTypes().length > 1 ? 'types' : 'kind');
				else
					show(isAddon ? 'languages' : 'kind');
				type = null;
			default:
				show('kind');
		}
	}

	var ignoreKeys:Bool = true; // el Enter que abrió el menú

	override function update(elapsed:Float):Void
	{
		super.update(elapsed);
		if (ignoreKeys)
		{
			ignoreKeys = false;
			return;
		}

		// escribiendo el nombre
		if (PsychUIInputText.focusOn != null)
		{
			if (FlxG.keys.justPressed.ESCAPE)
				back();
			else if (FlxG.keys.justPressed.ENTER)
				finish();
			else if (FlxG.keys.justPressed.TAB && type == null)
				write(PsychUIInputText.focusOn == nameInput ? extensionInput : nameInput);
			else if (FlxG.mouse.justPressed)
				click();
			return;
		}

		if (controls.BACK)
		{
			back();
			return;
		}
		if (step == 'list' && current < listRows() && rows.length > ROWS)
		{
			// la lista sigue más allá de lo que se ve
			if (controls.UI_DOWN_P && current == listRows() - 1 && scroll + ROWS < rows.length)
			{
				scrollList(1);
				return;
			}
			if (controls.UI_UP_P && current == 0 && scroll > 0)
			{
				scrollList(-1);
				return;
			}
		}
		if (step == 'list' && FlxG.mouse.wheel != 0 && rows.length > ROWS)
			scrollList(FlxG.mouse.wheel > 0 ? -1 : 1);

		if (controls.UI_LEFT_P)
			moveCursor(-1);
		else if (controls.UI_RIGHT_P)
			moveCursor(1);
		else if (controls.UI_UP_P)
			moveCursor(0, false, -1);
		else if (controls.UI_DOWN_P)
			moveCursor(0, false, 1);
		else if (controls.ACCEPT && buttons.length > 0)
			buttons[current].press();
		else if (FlxG.mouse.justPressed)
			click();
		else if (buttonAt() >= 0)
			flux.input.FluxCursor.want(flux.input.FluxCursor.HAND);
		if (FlxG.mouse.justMoved && !FlxG.mouse.justPressed)
		{
			var over:Int = buttonAt();
			if (over >= 0 && over != current)
			{
				current = over;
				moveCursor(0, true);
			}
		}
	}

	function scrollList(change:Int):Void
	{
		var next:Int = Std.int(FlxMath.bound(scroll + change, 0, rows.length - ROWS));
		if (next == scroll)
			return;
		scroll = next;
		selected = Std.int(FlxMath.bound(selected + change, scroll, scroll + ROWS - 1));
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.5);
		show('list', true);
	}

	function buttonAt():Int
	{
		var point:FlxPoint = FlxG.mouse.getScreenPosition(cameras[0]);
		var found:Int = -1;
		for (i in 0...buttons.length)
		{
			var item:FluxCustomButton = buttons[i];
			if (point.x >= item.x && point.x <= item.x + item.width && point.y >= item.y && point.y <= item.y + item.height)
				found = i;
		}
		point.put();
		return found;
	}

	function click():Void
	{
		var over:Int = buttonAt();
		if (over < 0)
			return;
		current = over;
		moveCursor(0, true);
		buttons[current].press();
	}
}
#end
