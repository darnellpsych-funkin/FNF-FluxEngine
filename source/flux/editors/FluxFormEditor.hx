package flux.editors;

import backend.ui.PsychUIInputText;
import flixel.input.keyboard.FlxKey;
import flux.input.FluxCursor;
import states.editors.MasterEditorMenu;

enum FluxFieldKind
{
	TEXT;
	NUMBER;
	CHOICE;
	BOOL;
	ACTION;
}

/** Una cosa que se puede cambiar de lo que está elegido en la lista. */
typedef FluxField =
{
	var label:String;
	var kind:FluxFieldKind;
	@:optional var help:String;
	/** Lo que se muestra (en una ACTION, si no hay, va una flecha). */
	@:optional var get:Void->Dynamic;
	@:optional var set:Dynamic->Void;
	@:optional var choices:Void->Array<String>;
	@:optional var min:Float;
	@:optional var max:Float;
	@:optional var step:Float;
	@:optional var run:Void->Void;
}

/** Un renglón de la lista de la izquierda. */
typedef FluxRow =
{
	var id:String;
	var label:String;
	@:optional var color:FlxColor;
}

/**
 * Flux Engine: la base de los editores de SKEngine con una lista a la izquierda y lo que se puede cambiar a la derecha (el de
 * mixes y el de logros). Se usa con el teclado o con el mouse.
 *
 * Una clase que la extiende dice qué va en la lista (`listRows`), qué se puede cambiar de cada cosa (`rowFields`) y cómo se
 * guarda (`save`).
 */
class FluxFormEditor extends MusicBeatState
{
	// Dónde va cada parte: un editor lo puede cambiar antes de super.create()
	var listX:Int = 16;
	var listY:Int = 52;
	var listWidth:Int = 440;
	var listHeight:Int = 604;
	var listRow:Int = 26;
	/** Cuántos renglones de la lista entran. */
	var listLines:Int = 21;

	var fieldX:Int = 472;
	var fieldY:Int = 52;
	var fieldWidth:Int = 792;
	var fieldHeight:Int = 604;
	var fieldRow:Int = 42;
	var labelWidth:Int = 290;
	var fieldSize:Int = 20;
	/** Cuántos renglones de lo que se cambia entran (lo de abajo queda libre para dibujar algo). */
	var fieldRows:Int = 11;

	var pickX:Int = 340;
	var pickWidth:Int = 600;
	static inline var PICK_ROWS:Int = 15;

	/** El título de arriba. */
	var heading:String = '';
	/** Lo que se aprieta con la lista, además de lo de siempre. */
	var extraHelp:Array<String> = [];

	var rows:Array<FluxRow> = [];
	var fields:Array<FluxField> = [];
	var selected:Int = 0;
	var field:Int = 0;
	var inFields:Bool = false;
	var unsaved:Bool = false;

	var listTop:Int = 0;
	var fieldTop:Int = 0;
	var listTexts:Array<FlxText> = [];
	var labelTexts:Array<FlxText> = [];
	var valueTexts:Array<FlxText> = [];
	var listMark:FlxSprite;
	var fieldMark:FlxSprite;
	var pathText:FlxText;
	var statusText:FlxText;
	var helpText:FlxText;
	var countText:FlxText;
	var search:PsychUIInputText;

	var valueWidth(get, never):Int;
	function get_valueWidth():Int
		return fieldWidth - labelWidth - 40;

	// escribir un texto o un número
	var input:PsychUIInputText;
	var editing:FluxField = null;

	// la ventana para elegir de una lista larga
	var pickBack:FlxSprite;
	var pickInput:PsychUIInputText;
	var pickTexts:Array<FlxText> = [];
	var pickTitle:FlxText;
	var picking:FluxField = null;
	var pickOptions:Array<String> = [];
	var pickShown:Array<String> = [];
	var pickIndex:Int = 0;
	var pickTop:Int = 0;

	var heldKey:FlxKey = NONE;
	var heldTime:Float = 0;

	// ------------------------------------------------------------------
	// Lo que cambia cada editor
	// ------------------------------------------------------------------

	function listRows():Array<FluxRow>
		return [];

	function rowFields(row:FluxRow):Array<FluxField>
		return [];

	/** Guarda y devuelve true si se pudo. */
	function save():Bool
		return false;

	/** El archivo donde se guarda. */
	function filePath():String
		return '';

	/** Después de elegir otra cosa de la lista o de cambiar algo. */
	function onRefresh():Void {}

	/** Teclas propias de cada editor, cuando no se está escribiendo. */
	function onKeys():Void {}

	/** Teclas propias con Ctrl. */
	function onControl():Void {}

	/** Shift + Arriba / Abajo en la lista: cambiar el orden. */
	function moveRow(by:Int):Void {}

	// ------------------------------------------------------------------
	// Armar la pantalla
	// ------------------------------------------------------------------

	override function create()
	{
		#if DISCORD_ALLOWED
		DiscordClient.changePresence(heading, null);
		#end
		persistentUpdate = persistentDraw = true;
		FlxG.camera.bgColor = FlxColor.BLACK;

		var bg:FlxSprite = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
		bg.color = 0xFF2B2236;
		bg.screenCenter();
		add(bg);

		box(0, 0, FlxG.width, 44, FlxColor.BLACK, 0.7);
		makeText(130, 9, 430, 24, heading); // (a la izquierda está el contador de FPS)
		pathText = makeText(560, 14, 704, 16, '');
		pathText.alignment = RIGHT;
		pathText.color = 0xFFB8B0C4;

		box(listX, listY, listWidth, listHeight, FlxColor.BLACK, 0.55);
		box(fieldX, fieldY, fieldWidth, fieldHeight, FlxColor.BLACK, 0.55);

		makeText(listX + 10, listY + 8, 80, 16, 'Buscar:').color = 0xFFB8B0C4;
		search = new PsychUIInputText(listX + 90, listY + 7, listWidth - 190, '', 14);
		search.onChange = function(_, _) refreshList(true);
		add(search);
		countText = makeText(listX + listWidth - 90, listY + 8, 80, 16, '');
		countText.alignment = RIGHT;
		countText.color = 0xFFB8B0C4;

		listMark = box(listX + 2, 0, listWidth - 4, listRow, 0xFFEA71FD, 0.45);
		for (i in 0...listLines) listTexts.push(makeText(listX + 10, listY + 36 + (listRow - 18) * 0.5 + i * listRow, listWidth - 20, 18, '', false));

		fieldMark = box(fieldX + 2, 0, fieldWidth - 4, fieldRow - 4, 0xFFEA71FD, 0.45);
		for (i in 0...fieldRows)
		{
			var middle:Float = fieldY + 13 + i * fieldRow + (fieldRow - 4) * 0.5;
			var label:FlxText = makeText(fieldX + 16, middle - (fieldSize - 2) * 0.66, labelWidth, fieldSize - 2, '', false);
			label.color = 0xFFD8D0E4;
			labelTexts.push(label);
			valueTexts.push(makeText(fieldX + labelWidth + 22, middle - fieldSize * 0.66, valueWidth, fieldSize, '', false));
		}

		box(0, 664, FlxG.width, 56, FlxColor.BLACK, 0.7);
		statusText = makeText(16, 668, FlxG.width - 32, 18, '');
		helpText = makeText(16, 694, FlxG.width - 32, 15, '', false);
		helpText.color = 0xFFB8B0C4;

		makeInput();
		makePicker();
		makeMore();

		refreshList(true);
		FlxG.mouse.visible = true;
		super.create();
	}

	/** Para agregar cosas a la pantalla, abajo de las ventanas. */
	function makeMore():Void {}

	function box(x:Float, y:Float, width:Float, height:Float, color:FlxColor, alpha:Float):FlxSprite
	{
		var sprite:FlxSprite = new FlxSprite(x, y).makeGraphic(1, 1, FlxColor.WHITE);
		sprite.scale.set(width, height);
		sprite.updateHitbox();
		sprite.color = color;
		sprite.alpha = alpha;
		add(sprite);
		return sprite;
	}

	function makeText(x:Float, y:Float, width:Float, size:Int, text:String, wrap:Bool = true):FlxText
	{
		var object:FlxText = new FlxText(x, y, width, text, size);
		object.setFormat(Paths.font('vcr.ttf'), size, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		object.wordWrap = wrap;
		add(object);
		return object;
	}

	function makeInput():Void
	{
		input = new PsychUIInputText(0, 0, 400, '', fieldSize - 2);
		input.visible = input.active = false;
		add(input);
	}

	function makePicker():Void
	{
		pickBack = box(pickX, 70, pickWidth, 574, 0xFF120C18, 0.97);
		pickTitle = makeText(pickX + 20, 82, pickWidth - 40, 20, '');
		pickInput = new PsychUIInputText(pickX + 20, 112, pickWidth - 40, '', 18);
		pickInput.onChange = function(_, _) filterPicker();
		add(pickInput);
		for (i in 0...PICK_ROWS) pickTexts.push(makeText(pickX + 24, 148 + i * 32, pickWidth - 48, 20, '', false));
		showPicker(false);
	}

	function showPicker(show:Bool):Void
	{
		pickBack.visible = pickTitle.visible = show;
		pickInput.visible = pickInput.active = show;
		for (text in pickTexts) text.visible = show;
	}

	// ------------------------------------------------------------------
	// Mostrar
	// ------------------------------------------------------------------

	/** Arma la lista de nuevo (con lo que se está buscando). */
	function refreshList(filter:Bool = false):Void
	{
		var old:String = rows[selected] != null ? rows[selected].id : null;
		var wanted:String = search.text.toLowerCase().trim();
		rows = [for (row in listRows()) if (wanted.length < 1 || row.label.toLowerCase().contains(wanted)) row];
		var found:Int = -1;
		for (i => row in rows) if (row.id == old) found = i;
		selected = found > -1 ? found : Std.int(Math.max(0, Math.min(selected, rows.length - 1)));
		showList();
		refreshFields(found < 0);
	}

	/** Elige en la lista lo que tenga ese id. */
	function select(id:String):Void
	{
		for (i => row in rows)
			if (row.id == id)
			{
				selected = i;
				showList();
				refreshFields(true);
			}
	}

	function showList():Void
	{
		if (selected < listTop) listTop = selected;
		if (selected >= listTop + listLines) listTop = selected - listLines + 1;
		listTop = Std.int(Math.max(0, Math.min(listTop, rows.length - listLines)));
		for (i => text in listTexts)
		{
			var row:FluxRow = rows[listTop + i];
			setText(text, row != null ? row.label : '', listWidth - 20);
			if (row != null) text.color = row.color != null ? row.color : FlxColor.WHITE;
		}
		listMark.visible = rows.length > 0;
		listMark.y = listY + 36 + (selected - listTop) * listRow;
		listMark.alpha = inFields ? 0.2 : 0.5;
		countText.text = '${rows.length}';
	}

	function refreshFields(reset:Bool = false):Void
	{
		fields = rows[selected] != null ? rowFields(rows[selected]) : [];
		if (reset) field = fieldTop = 0;
		field = Std.int(Math.max(0, Math.min(field, fields.length - 1)));
		if (fields.length < 1) inFields = false;
		showFields();
		onRefresh();
	}

	function showFields():Void
	{
		if (field < fieldTop) fieldTop = field;
		if (field >= fieldTop + fieldRows) fieldTop = field - fieldRows + 1;
		fieldTop = Std.int(Math.max(0, Math.min(fieldTop, fields.length - fieldRows)));
		for (i => label in labelTexts)
		{
			var item:FluxField = fields[fieldTop + i];
			var active:Bool = inFields && fieldTop + i == field;
			setText(label, item != null ? item.label : '', labelWidth);
			var value:FlxText = valueTexts[i];
			value.color = FlxColor.WHITE;
			if (item == null) value.text = '';
			else
			{
				var text:String = (item.kind == ACTION && item.get == null) ? '>' : display(item);
				if (text.length < 1)
				{
					text = '(vacío)';
					value.color = 0xFF8A8296;
				}
				if (active && (item.kind == CHOICE || item.kind == NUMBER || item.kind == BOOL)) text = '< $text >';
				setText(value, text, valueWidth);
			}
		}
		fieldMark.visible = fields.length > 0;
		fieldMark.y = fieldY + 13 + (field - fieldTop) * fieldRow;
		fieldMark.alpha = inFields ? 0.5 : 0.12;
		listMark.alpha = inFields ? 0.2 : 0.5;
		pathText.text = (unsaved ? '* ' : '') + filePath();
		showHelp();
	}

	// en un solo renglón: lo que no entra se corta
	static function setText(object:FlxText, text:String, width:Float):Void
	{
		text = text.split('\n').join(' ');
		object.fieldWidth = 0;
		object.text = text;
		while (object.width > width && text.length > 4)
		{
			text = text.substr(0, Std.int(Math.max(4, Math.min(text.length - 1, text.length * width / object.width))));
			object.text = text + '...';
			if (text.length <= 4) break;
		}
	}

	function display(item:FluxField):String
	{
		var value:Dynamic = item.get != null ? item.get() : null;
		if (item.kind == BOOL) return value == true ? 'Sí' : 'No';
		return value == null ? '' : Std.string(value);
	}

	function showHelp():Void
	{
		var item:FluxField = inFields ? fields[field] : null;
		if (item != null && item.help != null) say(item.help);
		else if (!inFields) say('');
		helpText.text = helpKeys().join('    ');
	}

	/** El último renglón: qué se puede apretar. */
	function helpKeys():Array<String>
		return inFields ?
			['Arriba / Abajo: elegir', 'Izquierda / Derecha: cambiar', 'Enter: escribir o elegir', 'Esc: volver a la lista', 'Ctrl+S: guardar'] :
			['Enter: cambiar', 'Ctrl+F: buscar'].concat(extraHelp).concat(['Ctrl+S: guardar', 'Esc: salir']);

	var asked:String = null;
	var askedTime:Float = 0;

	/** Para lo que no se puede deshacer: la primera vez lo pregunta; si se aprieta lo mismo enseguida, devuelve true. */
	function confirm(what:String, message:String):Bool
	{
		var now:Float = haxe.Timer.stamp();
		if (asked == what && now - askedTime < 5)
		{
			asked = null;
			return true;
		}
		asked = what;
		askedTime = now;
		say(message, 0xFFFFB347);
		FlxG.sound.play(Paths.sound('cancelMenu'), 0.4);
		return false;
	}

	/** El renglón de abajo. */
	function say(message:String, color:FlxColor = FlxColor.WHITE):Void
	{
		statusText.size = 18;
		statusText.text = message.split('\n').join(' ');
		if (statusText.height > 30) statusText.size = 15; // lo largo entra con la letra más chica
		statusText.color = color;
	}

	// ------------------------------------------------------------------
	// Cambiar
	// ------------------------------------------------------------------

	function put(item:FluxField, value:Dynamic):Void
	{
		if (item.set == null) return;
		item.set(value);
		touched();
	}

	/** Después de cambiar algo. */
	function touched():Void
	{
		unsaved = true;
		refreshList();
	}

	function change(item:FluxField, direction:Int, fast:Bool):Void
	{
		switch (item.kind)
		{
			case BOOL:
				put(item, item.get() != true);
			case NUMBER:
				var step:Float = (item.step != null ? item.step : 1) * (fast ? 10 : 1);
				var value:Float = Std.parseFloat(Std.string(item.get()));
				if (Math.isNaN(value)) value = 0;
				put(item, limit(item, value + step * direction));
			case CHOICE:
				var list:Array<String> = item.choices();
				if (list.length < 1) return;
				put(item, list[FlxMath.wrap(list.indexOf(Std.string(item.get())) + direction, 0, list.length - 1)]);
			default:
				return;
		}
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.3);
	}

	static function limit(item:FluxField, value:Float):Float
	{
		if (item.min != null) value = Math.max(item.min, value);
		if (item.max != null) value = Math.min(item.max, value);
		return FlxMath.roundDecimal(value, 4);
	}

	function activate(item:FluxField):Void
	{
		if (item == null) return;
		switch (item.kind)
		{
			case ACTION:
				if (item.run != null) item.run();
			case BOOL:
				change(item, 1, false);
			case CHOICE:
				openPicker(item);
			case TEXT, NUMBER:
				var row:Int = field - fieldTop;
				editing = item;
				input.fieldWidth = valueWidth;
				input.setPosition(fieldX + labelWidth + 18, valueTexts[row].y - 2);
				input.text = display(item);
				input.visible = input.active = true;
				valueTexts[row].visible = false;
				focus(input);
		}
	}

	function focus(text:PsychUIInputText):Void
	{
		PsychUIInputText.focusOn = text;
		if (text == null) return;
		text.caretIndex = text.text.length;
	}

	function endInput(keep:Bool):Void
	{
		var item:FluxField = editing;
		editing = null;
		input.visible = input.active = false;
		for (text in valueTexts) text.visible = true;
		focus(null);
		if (!keep || item == null || input.text == display(item))
		{
			showFields();
			return;
		}
		if (item.kind == NUMBER)
		{
			var value:Float = Std.parseFloat(input.text.replace(',', '.'));
			if (Math.isNaN(value)) showFields();
			else put(item, limit(item, value));
		}
		else put(item, input.text);
	}

	function openPicker(item:FluxField):Void
	{
		picking = item;
		pickOptions = item.choices();
		pickTitle.text = item.label;
		pickInput.text = '';
		showPicker(true);
		filterPicker();
		var now:Int = pickShown.indexOf(Std.string(item.get()));
		if (now > -1) pickIndex = now;
		placePicker();
		focus(pickInput);
	}

	function filterPicker():Void
	{
		var wanted:String = pickInput.text.toLowerCase().trim();
		pickShown = [for (option in pickOptions) if (wanted.length < 1 || option.toLowerCase().contains(wanted)) option];
		pickIndex = pickTop = 0;
		placePicker();
	}

	function placePicker():Void
	{
		if (pickIndex < pickTop) pickTop = pickIndex;
		if (pickIndex >= pickTop + PICK_ROWS) pickTop = pickIndex - PICK_ROWS + 1;
		for (i => text in pickTexts)
		{
			var option:String = pickShown[pickTop + i];
			setText(text, option != null ? option : '', pickWidth - 48);
			text.color = (pickTop + i == pickIndex) ? 0xFFEA71FD : FlxColor.WHITE;
		}
	}

	function endPicker(keep:Bool):Void
	{
		var item:FluxField = picking;
		picking = null;
		showPicker(false);
		focus(null);
		if (keep && pickShown[pickIndex] != null) put(item, pickShown[pickIndex]);
		else showFields();
	}

	function trySave():Void
	{
		if (!save())
		{
			FlxG.sound.play(Paths.sound('cancelMenu'), 0.6);
			return;
		}
		unsaved = false;
		FlxG.sound.play(Paths.sound('confirmMenu'), 0.4);
		showFields();
		say('Guardado en ${filePath()}', 0xFF7CFC9A);
	}

	/** Escribe un archivo (con su carpeta). Devuelve false y avisa si no se pudo. */
	function write(file:String, text:String):Bool
	{
		#if sys
		try
		{
			var folder:String = haxe.io.Path.directory(file);
			if (folder.length > 0 && !FileSystem.exists(folder)) FileSystem.createDirectory(folder);
			File.saveContent(file, text);
			return true;
		}
		catch (e:Dynamic)
		{
			say('No se pudo guardar $file: $e', FlxColor.RED);
		}
		#end
		return false;
	}

	// ------------------------------------------------------------------
	// Teclas y mouse
	// ------------------------------------------------------------------

	/** Una tecla que se repite si se deja apretada. */
	function repeated(key:FlxKey, elapsed:Float):Bool
	{
		if (FlxG.keys.checkStatus(key, JUST_PRESSED))
		{
			heldKey = key;
			heldTime = 0;
			return true;
		}
		if (heldKey != key || !FlxG.keys.checkStatus(key, PRESSED)) return false;
		heldTime += elapsed;
		if (heldTime < 0.45) return false;
		heldTime -= 0.045;
		return true;
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if (FlxG.sound.music != null && FlxG.sound.music.volume < 0.5) FlxG.sound.music.volume += 0.3 * elapsed;
		var writing:Bool = PsychUIInputText.focusOn != null;
		ClientPrefs.toggleVolumeKeys(!writing);

		pointer();

		if (editing != null)
		{
			if (FlxG.keys.justPressed.ESCAPE) endInput(false);
			else if (FlxG.keys.justPressed.ENTER || (FlxG.mouse.justPressed && !FlxG.mouse.overlaps(input, camera))) endInput(true);
			else if (!writing) focus(input);
			return;
		}
		if (picking != null)
		{
			updatePicker(elapsed);
			return;
		}
		if (writing)
		{
			if (FlxG.keys.justPressed.ESCAPE || FlxG.keys.justPressed.ENTER || FlxG.keys.justPressed.DOWN) focus(null);
			return;
		}

		if (FlxG.keys.pressed.CONTROL)
		{
			if (FlxG.keys.justPressed.S) trySave();
			else if (FlxG.keys.justPressed.F) focus(search);
			else onControl();
			return;
		}
		if (FlxG.mouse.justPressed && click()) return;
		if (FlxG.mouse.wheel != 0)
		{
			if (over(listX, listY, listWidth, listHeight)) moveList(-FlxG.mouse.wheel * 3);
			else if (over(fieldX, fieldY, fieldWidth, fieldHeight)) moveField(-FlxG.mouse.wheel);
		}

		if (inFields) updateFields(elapsed);
		else updateList(elapsed);
	}

	function updateList(elapsed:Float):Void
	{
		var order:Bool = FlxG.keys.pressed.SHIFT;
		if (repeated(UP, elapsed)) order ? moveRow(-1) : moveList(-1);
		if (repeated(DOWN, elapsed)) order ? moveRow(1) : moveList(1);
		if (repeated(PAGEUP, elapsed)) moveList(-listLines);
		if (repeated(PAGEDOWN, elapsed)) moveList(listLines);
		if (FlxG.keys.justPressed.HOME) moveList(-rows.length);
		if (FlxG.keys.justPressed.END) moveList(rows.length);
		if ((FlxG.keys.justPressed.ENTER || FlxG.keys.justPressed.RIGHT) && fields.length > 0)
		{
			inFields = true;
			showFields();
			return;
		}
		if (FlxG.keys.justPressed.ESCAPE) leave();
		else onKeys();
	}

	function updateFields(elapsed:Float):Void
	{
		if (repeated(UP, elapsed)) moveField(-1);
		if (repeated(DOWN, elapsed)) moveField(1);
		var item:FluxField = fields[field];
		if (item != null)
		{
			if (repeated(LEFT, elapsed)) change(item, -1, FlxG.keys.pressed.SHIFT);
			else if (repeated(RIGHT, elapsed)) change(item, 1, FlxG.keys.pressed.SHIFT);
			else if (FlxG.keys.justPressed.ENTER)
			{
				activate(item);
				return;
			}
		}
		if (FlxG.keys.justPressed.ESCAPE)
		{
			inFields = false;
			showFields();
		}
	}

	function moveList(by:Int):Void
	{
		if (rows.length < 1) return;
		var to:Int = (by == 1 || by == -1) ? FlxMath.wrap(selected + by, 0, rows.length - 1) : Std.int(Math.max(0, Math.min(rows.length - 1, selected + by)));
		if (to == selected) return;
		selected = to;
		showList();
		refreshFields(true);
	}

	function moveField(by:Int):Void
	{
		if (fields.length < 1) return;
		inFields = true;
		field = FlxMath.wrap(field + by, 0, fields.length - 1);
		showFields();
	}

	/** El cursor: una mano sobre lo que se puede tocar. */
	function pointer():Void
	{
		var y:Float = FlxG.mouse.screenY;
		var touch:Bool = false;
		if (picking != null) touch = over(pickX, 144, pickWidth, PICK_ROWS * 32) && pickShown[pickTop + Math.floor((y - 144) / 32)] != null;
		else if (editing != null) return;
		else if (over(listX, listY + 36, listWidth, listLines * listRow)) touch = rows[listTop + Math.floor((y - listY - 36) / listRow)] != null;
		else if (over(fieldX, fieldY + 13, fieldWidth, fieldRows * fieldRow)) touch = fields[fieldTop + Math.floor((y - fieldY - 13) / fieldRow)] != null;
		if (touch) FluxCursor.want(FluxCursor.HAND);
	}

	static function over(x:Float, y:Float, width:Float, height:Float):Bool
		return FlxG.mouse.screenX >= x && FlxG.mouse.screenX < x + width && FlxG.mouse.screenY >= y && FlxG.mouse.screenY < y + height;

	/** Devuelve true si se tocó algo. */
	function click():Bool
	{
		var y:Float = FlxG.mouse.screenY;
		if (over(listX, listY, listWidth, listHeight))
		{
			var row:Int = Math.floor((y - listY - 36) / listRow);
			if (y < listY + 36 || row >= listLines || rows[listTop + row] == null) return false;
			inFields = false;
			selected = listTop + row;
			showList();
			refreshFields(true);
			return true;
		}
		if (over(fieldX, fieldY, fieldWidth, fieldHeight))
		{
			var row:Int = Math.floor((y - fieldY - 13) / fieldRow);
			if (y < fieldY + 13 || row >= fieldRows || fields[fieldTop + row] == null) return false;
			inFields = true;
			field = fieldTop + row;
			showFields();
			activate(fields[field]);
			return true;
		}
		return false;
	}

	function updatePicker(elapsed:Float):Void
	{
		if (PsychUIInputText.focusOn != pickInput) focus(pickInput);
		var by:Int = (repeated(DOWN, elapsed) ? 1 : 0) - (repeated(UP, elapsed) ? 1 : 0) - FlxG.mouse.wheel;
		if (by != 0 && pickShown.length > 0)
		{
			pickIndex = FlxMath.wrap(pickIndex + by, 0, pickShown.length - 1);
			placePicker();
		}
		if (FlxG.mouse.justPressed)
		{
			var x:Float = FlxG.mouse.screenX, y:Float = FlxG.mouse.screenY;
			var row:Int = Math.floor((y - 144) / 32);
			if (x < pickX || x > pickX + pickWidth || y < 70 || y > 644) endPicker(false);
			else if (y >= 144 && row < PICK_ROWS && pickShown[pickTop + row] != null)
			{
				pickIndex = pickTop + row;
				endPicker(true);
			}
			return;
		}
		if (FlxG.keys.justPressed.ENTER) endPicker(true);
		else if (FlxG.keys.justPressed.ESCAPE) endPicker(false);
	}

	function leave():Void
	{
		if (!unsaved || confirm('salir', 'Hay cambios sin guardar. Esc otra vez: salir sin guardarlos. Ctrl+S: guardar.')) goBack();
	}

	function goBack():Void
	{
		FlxG.mouse.visible = false;
		MusicBeatState.switchState(new MasterEditorMenu());
		FlxG.sound.playMusic(Paths.music('freakyMenu'));
	}

	override function destroy()
	{
		PsychUIInputText.focusOn = null;
		ClientPrefs.toggleVolumeKeys(true);
		super.destroy();
	}
}
