package flux.menus;

import backend.ui.PsychUIInputText;
import backend.WeekData;
import flixel.FlxCamera;
import flixel.FlxState;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.math.FlxPoint;
import flux.editors.FluxFormEditor;
import flux.input.FluxCursor;

/**
 * Flux Engine: el editor de menús (menú de editores, tecla 7 > Menu Editor). Cambia el menú principal del mod elegido abajo en el
 * menú de editores (el fondo, las opciones y sus lugares, botones propios) y pone dibujos, textos, sonidos, música y transición
 * en ese y en los otros. Todo se ve mientras se cambia, se arrastra con el mouse, y con P se prueba de verdad sin guardar.
 *
 * Guarda `data/mainmenu.json` y `data/menu_custom.json` (ver FluxMenuData).
 *
 * La idea viene del Main Menu Editor de Cheetah Engine (https://github.com/Cheetahbrawl291/FNFCheetahEngine, licencia Apache
 * 2.0), de Cheetah e IamDanteDev. Está hecho de nuevo.
 */
class FluxMenuEditor extends FluxFormEditor
{
	static inline var ZOOM:Float = 0.65;
	static inline var PINK:FlxColor = 0xFFEA71FD;
	static inline var USUAL:String = '(el de siempre)';
	static inline var LETTERS:String = '(letras)';
	static inline var NONE_NAME:String = '(ninguna)';
	static inline var WHICH:String = 'Qué menú';

	static final MENU_NAMES:Array<String> = ['Principal', 'Story Mode', 'Freeplay', 'Options', 'Credits', 'Mods', 'Achievements'];
	static final OPTION_NAMES:Array<String> = ['Story Mode', 'Freeplay', 'Mods', 'Credits', 'Achievements', 'Options'];
	static final MOVE_NAMES:Array<String> = ['Quieto', 'Sube y baja', 'De lado a lado', 'Gira', 'Late con la música', 'Se desliza', 'Mosaico en diagonal'];
	static final ACTION_NAMES:Array<String> = ['Abrir una página', 'Abrir un menú', 'Jugar una canción'];

	// un esquema de los otros menús, para saber qué tapan los dibujos: x, y, ancho, alto
	static final SKETCHES:Map<String, Array<Dynamic>> = [
		'storymenu' => [[0, 0, 1280, 56, 'Puntaje'], [0, 56, 1280, 386, 'Fondo de la semana y personajes'], [70, 500, 320, 200, 'Canciones'], [410, 470, 460, 240, 'Semanas'], [890, 480, 330, 90, 'Dificultad']],
		'freeplay' => [[60, 90, 760, 560, 'Canciones'], [860, 0, 420, 66, 'Puntaje y dificultad'], [0, 694, 1280, 26, 'Ayuda']],
		'options' => [[390, 60, 500, 600, 'Opciones']],
		'credits' => [[300, 40, 700, 540, 'Nombres'], [140, 600, 1000, 90, 'Descripción']],
		'mods' => [[40, 40, 340, 440, 'Lista'], [40, 500, 340, 180, 'Botones'], [400, 40, 840, 180, 'Mod elegido'], [400, 230, 840, 450, 'Descripción']],
		'achievements' => [[140, 60, 1000, 480, 'Logros'], [0, 570, 1280, 150, 'Nombre y descripción']]
	];
	static final COLORS:Map<String, FlxColor> = ['storymenu' => 0xFF101010, 'freeplay' => 0xFF9271FD, 'options' => 0xFFEA71FD, 'credits' => 0xFF71FD92, 'mods' => 0xFF665AFF, 'achievements' => 0xFF7D8BFF];

	// lo que se estaba editando, para cuando se vuelve de probar
	static var draft:{data:FluxMenuData, menu:String, row:String, unsaved:Bool, undo:Array<String>} = null;

	var data:FluxMenuData;
	var menu:String = 'mainmenu';
	var songs:Array<String> = [];

	var camPreview:FlxCamera;
	var camTop:FlxCamera;
	var preview:FlxTypedGroup<FlxSprite>;
	var shown:Array<{id:String, sprite:FlxSprite}> = [];
	var outline:Array<FlxSprite> = [];
	var guides:Array<FlxSprite> = [];
	var dirty:Bool = true;
	var wantRow:String = null;

	var undo:Array<String> = [];
	var last:String = '';

	// lo que se está arrastrando
	var held:{id:String, sprite:FlxSprite} = null;
	var grabX:Float = 0;
	var grabY:Float = 0;
	var startX:Float = 0;
	var startY:Float = 0;
	var moving:Bool = false;
	var mousePoint:FlxPoint = FlxPoint.get();

	/** Al salir del menú que se está probando, se vuelve al editor (MusicBeatState.switchState). */
	public static function backFromTest(next:FlxState):FlxState
	{
		if (FluxMenuLook.testing == null || FluxMenuLook.menu == null || Std.isOfType(next, FluxMenuEditor)) return next;
		return new FluxMenuEditor();
	}

	override function create()
	{
		heading = 'Editor de menús';
		listX = fieldX = 860;
		listWidth = fieldWidth = 404;
		listHeight = 236;
		listRow = 24;
		listLines = 8;
		fieldY = 296;
		fieldHeight = 360;
		fieldRow = 31;
		fieldSize = 16;
		labelWidth = 158;
		pickX = 860;
		pickWidth = 404;

		FluxMenuLook.testing = null;
		if (draft != null)
		{
			data = draft.data;
			menu = draft.menu;
			undo = draft.undo;
			unsaved = draft.unsaved;
			wantRow = draft.row;
			Mods.currentModDirectory = data.mod;
			draft = null;
		}
		else
		{
			data = FluxMenuData.of(Mods.currentModDirectory);
			clean();
		}
		last = snapshot();

		WeekData.reloadWeekFiles(false);
		for (name in WeekData.weeksList)
		{
			var week:WeekData = WeekData.weeksLoaded.get(name);
			if (week != null && week.songs != null)
				for (song in week.songs) if (!songs.contains(Std.string(song[0]))) songs.push(Std.string(song[0]));
		}
		Mods.currentModDirectory = data.mod;

		initPsychCamera();
		camPreview = new FlxCamera(16, 52, 832, 468);
		camPreview.zoom = ZOOM;
		camPreview.bgColor = FlxColor.BLACK;
		camPreview.scroll.set((FlxG.width - 832) * 0.5, (FlxG.height - 468) * 0.5); // se ve la pantalla entera
		FlxG.cameras.add(camPreview, false);
		camTop = new FlxCamera();
		camTop.bgColor.alpha = 0;
		FlxG.cameras.add(camTop, false);

		super.create();
		if (wantRow != null) select(wantRow);
		wantRow = null;
	}

	override function makeMore():Void
	{
		preview = new FlxTypedGroup<FlxSprite>();
		preview.cameras = [camPreview];
		add(preview);
		for (i in 0...6)
		{
			var line:FlxSprite = new FlxSprite().makeGraphic(1, 1, FlxColor.WHITE);
			line.color = i < 4 ? PINK : 0xFF7CFC9A;
			line.cameras = [camPreview];
			line.visible = false;
			add(line);
			(i < 4 ? outline : guides).push(line);
		}
		stretch(guides[0], FlxG.width * 0.5 - 1, 0, 2, FlxG.height);
		stretch(guides[1], 0, FlxG.height * 0.5 - 1, FlxG.width, 2);

		box(16, 528, 832, 128, FlxColor.BLACK, 0.55);
		var tips:FlxText = makeText(30, 536, 804, 15,
			'Mouse: arrastra cualquier cosa del menú para moverla (en el medio se pega).\nRueda: cambiar el tamaño.   Clic derecho: volver a su lugar.\n\n' +
			'N: agregar una opción, un botón, un dibujo o un texto.   Supr: quitar.   Ctrl+D: duplicar.\nP: probar el menú de verdad, sin guardar.   Ctrl+Z: deshacer.');
		tips.color = 0xFFD8D0E4;
	}

	override function helpKeys():Array<String>
		return inFields ? super.helpKeys() : ['Enter: cambiar', 'N: agregar', 'Supr: quitar', 'Shift+Arriba / Abajo: mover', 'P: probar', 'Ctrl+S: guardar', 'Esc: salir'];

	// ------------------------------------------------------------------
	// Los datos
	// ------------------------------------------------------------------

	/** Ordena lo que se leyó, para no tener que mirarlo cada vez. */
	function clean():Void
	{
		for (name in ['items', 'customButtons'])
		{
			var list:Array<Dynamic> = FluxMenuData.array(data.main, name);
			if (list != null) Reflect.setField(data.main, name, [for (one in list) if (one != null) one]);
			else if (data.main != null) Reflect.deleteField(data.main, name);
		}
		if (data.decor == null) return;
		var ours:Bool = data.own;
		for (name in FluxMenuData.MENUS)
		{
			var one:Dynamic = data.menu(name);
			var list:Array<Dynamic> = FluxMenuData.array(one, 'layers');
			if (list == null) continue;
			Reflect.setField(one, 'layers', [for (layer in list) if (layer != null) layer]);
			if (ours || name != 'mainmenu') continue;
			// en Cheetah Engine los de atrás se mueven siempre con el fondo; acá va escrito en cada uno
			for (layer in list)
				if (layer != null && FluxMenuData.bool(layer, 'behindUI', true))
				{
					layer.scrollX = 0;
					layer.scrollY = FluxMenuData.number(data.main, 'bgScrollSpeed', 0.25);
				}
		}
		Reflect.setField(data.decor, 'editor', 'SKEngine');
	}

	function mainData():Dynamic
	{
		if (data.main == null) data.main = {};
		return data.main;
	}

	function readMenu():Dynamic
		return data.menu(menu);

	/** Lo del menú elegido, para cambiarlo. */
	function menuData():Dynamic
	{
		if (data.decor == null) data.decor = {editor: 'SKEngine'};
		if (data.menu(menu) == null) Reflect.setField(data.decor, menu, {});
		return data.menu(menu);
	}

	function part(name:String):Dynamic
	{
		var all:Dynamic = menuData();
		if (Reflect.field(all, name) == null) Reflect.setField(all, name, {});
		return Reflect.field(all, name);
	}

	function layers():Array<Dynamic>
	{
		var list:Array<Dynamic> = FluxMenuData.array(readMenu(), 'layers');
		return list != null ? list : [];
	}

	function addTo(object:Dynamic, name:String, what:Dynamic):Int
	{
		var list:Array<Dynamic> = FluxMenuData.array(object, name);
		if (list == null)
		{
			list = [];
			Reflect.setField(object, name, list);
		}
		list.push(what);
		return list.length - 1;
	}

	function snapshot():String
		return haxe.Json.stringify({main: data.main, decor: data.decor});

	override function put(item:FluxField, value:Dynamic):Void
	{
		if (item.label != WHICH)
		{
			super.put(item, value);
			return;
		}
		menu = FluxMenuData.MENUS[MENU_NAMES.indexOf(Std.string(value))]; // (no cambia nada del mod)
		dirty = true;
		refreshList();
	}

	override function touched():Void
	{
		undo.push(last);
		if (undo.length > 200) undo.shift();
		last = snapshot();
		dirty = true;
		super.touched();
		if (wantRow == null) return;
		select(wantRow);
		wantRow = null;
		inFields = true;
		showFields();
	}

	function goUndo():Void
	{
		if (undo.length < 1) return;
		last = undo.pop();
		var old:Dynamic = haxe.Json.parse(last);
		data.main = old.main;
		data.decor = old.decor;
		dirty = unsaved = true;
		refreshList();
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.3);
	}

	override function filePath():String
		return data.path(menu == 'mainmenu' ? FluxMenuData.MAIN_FILE : FluxMenuData.DECOR_FILE);

	override function save():Bool
	{
		if (!keep(FluxMenuData.MAIN_FILE, data.main)) return false;
		if (data.decor != null)
			for (name in FluxMenuData.MENUS)
				if (data.menu(name) != null && Reflect.fields(data.menu(name)).length < 1) Reflect.deleteField(data.decor, name);
		return keep(FluxMenuData.DECOR_FILE, data.decor);
	}

	// un menú que vuelve a ser el de siempre no necesita su archivo
	function keep(file:String, what:Dynamic):Bool
	{
		var empty:Bool = what == null || Lambda.count(Reflect.fields(what), name -> name != 'editor') < 1;
		if (!empty) return write(data.path(file), haxe.Json.stringify(what, '\t'));
		#if sys
		try
		{
			if (FileSystem.exists(data.path(file))) FileSystem.deleteFile(data.path(file));
		}
		catch (e:Dynamic)
		{
			say('No se pudo borrar ${data.path(file)}: $e', FlxColor.RED);
			return false;
		}
		#end
		return true;
	}

	override function trySave():Void
	{
		super.trySave();
		if (unsaved || data.main == null || data.items().contains('mods') || data.side('leftOption') == 'mods' || data.side('rightOption') == 'mods') return;
		say('Guardado. Ojo: este menú no tiene Mods, así que quien lo use no va a poder apagar el mod desde el juego.', 0xFFFFB347);
	}

	// ------------------------------------------------------------------
	// La lista y lo que se puede cambiar
	// ------------------------------------------------------------------

	static function optionName(name:String):String
	{
		var index:Int = FluxMenuData.OPTIONS.indexOf(name);
		return index > -1 ? OPTION_NAMES[index] : name;
	}

	static function optionOf(name:String):String
	{
		var index:Int = OPTION_NAMES.indexOf(name);
		return index > -1 ? FluxMenuData.OPTIONS[index] : name;
	}

	static function short(text:String):String
		return text.split('\n').join(' ').split('/').pop();

	override function listRows():Array<FluxRow>
	{
		var list:Array<FluxRow> = [{id: 'menu', label: 'Menú: ${MENU_NAMES[FluxMenuData.MENUS.indexOf(menu)]}', color: 0xFFFFE08A}];
		if (menu == 'mainmenu')
		{
			list.push({id: 'bg', label: 'Fondo'});
			list.push({id: 'flash', label: 'Destello al elegir'});
			for (i => name in data.items()) list.push({id: 'item:$i', label: '${i + 1}. ${optionName(name)}'});
			for (side in ['left', 'right'])
			{
				var name:String = data.side('${side}Option');
				list.push({id: side, label: (side == 'left' ? 'Izquierda: ' : 'Derecha: ') + (name != null ? optionName(name) : NONE_NAME)});
			}
			for (i => button in data.buttons())
			{
				var label:String = FluxMenuData.string(button, 'label');
				list.push({id: 'button:$i', label: 'Botón: ' + (label.length > 0 ? label : short(FluxMenuData.string(button, 'image')))});
			}
		}
		for (i => layer in layers())
		{
			var text:String = FluxMenuData.string(layer, 'text');
			list.push({
				id: 'layer:$i', label: (isText(layer) ? 'Texto: $text' : 'Dibujo: ${short(FluxMenuData.string(layer, 'image'))}'),
				color: FluxMenuData.bool(layer, 'visible', true) ? FlxColor.WHITE : 0xFF8A8296
			});
		}
		list.push({id: 'sounds', label: 'Sonidos y música'});
		list.push({id: 'transition', label: 'Transición'});
		return list;
	}

	static function isText(layer:Dynamic):Bool
		return Reflect.hasField(layer, 'text');

	static function kindOf(id:String):String
		return id.split(':')[0];

	static function indexOf(id:String):Int
		return Std.parseInt(id.split(':')[1]);

	override function rowFields(row:FluxRow):Array<FluxField>
	{
		return switch (kindOf(row.id))
		{
			case 'menu': menuFields();
			case 'bg': [
				image('Dibujo', mainRead, mainData, 'bgImage', 'menuBG'),
				number('Se mueve', mainRead, mainData, 'bgScrollSpeed', 0.25, 0.05, 0, 1, 'Cuánto se mueve el fondo al cambiar de opción. 0: queda quieto.')
			];
			case 'flash': [
				image('Dibujo', mainRead, mainData, 'flashImage', 'menuDesat'),
				text('Color', mainRead, mainData, 'flashColor', 'FD719B', 'El color con el que titila el fondo al elegir una opción, por ejemplo FD719B.')
			];
			case 'item': itemFields(indexOf(row.id));
			case 'left', 'right': sideFields(row.id);
			case 'button': buttonFields(indexOf(row.id));
			case 'layer': layerFields(indexOf(row.id));
			case 'sounds': soundFields();
			case 'transition': [
				bool('Propia', () -> Reflect.field(readMenu(), 'transition'), () -> part('transition'), 'enabled', false, 'La cortina que tapa la pantalla al entrar y al salir de este menú.'),
				text('Color', () -> Reflect.field(readMenu(), 'transition'), () -> part('transition'), 'color', '000000', 'Por ejemplo 2B2236.'),
				number('Segundos', () -> Reflect.field(readMenu(), 'transition'), () -> part('transition'), 'duration', 0.5, 0.05, 0.05, 5)
			];
			default: [];
		}
	}

	function mainRead():Dynamic
		return data.main;

	function menuFields():Array<FluxField>
	{
		var list:Array<FluxField> = [{
			label: WHICH, kind: CHOICE, choices: () -> MENU_NAMES, help: 'En todos se pueden poner dibujos, textos, sonidos, música y transición. En el principal, también cambiar las opciones.',
			get: () -> MENU_NAMES[FluxMenuData.MENUS.indexOf(menu)]
		}];
		list.push({label: 'Agregar...', kind: ACTION, help: 'Una opción, un botón propio, un dibujo o un texto (N).', run: openAdd});
		list.push({label: 'Probar', kind: ACTION, help: 'Abre este menú como lo van a ver los jugadores, sin guardar. Al salir se vuelve acá (P).', run: test});
		if (menu == 'mainmenu') list.push(bool('Versiones abajo', mainRead, mainData, 'showVersion', true, 'Los textos de abajo a la izquierda con la versión del engine.'));
		list.push({
			label: 'Restaurar', kind: ACTION, help: 'Saca todo lo que este mod cambia de este menú. Se puede deshacer.', run: function()
			{
				if (menu == 'mainmenu') data.main = null;
				if (data.decor != null) Reflect.deleteField(data.decor, menu);
				touched();
			}
		});
		return list;
	}

	function itemFields(index:Int):Array<FluxField>
	{
		var items:Array<String> = data.items();
		var name:String = items[index];
		if (name == null) return [];
		var fields:Array<FluxField> = [{
			label: 'Opción', kind: CHOICE, choices: () -> [for (one in FluxMenuData.OPTIONS) if (one == name || !items.contains(one)) optionName(one)],
			get: () -> optionName(name), set: function(v:Dynamic)
			{
				items[index] = optionOf(Std.string(v));
				mainData().items = items;
			}
		}];
		return fields.concat(placeFields(name));
	}

	function sideFields(side:String):Array<FluxField>
	{
		var name:String = data.side('${side}Option');
		var fields:Array<FluxField> = [{
			label: 'Opción', kind: CHOICE, choices: () -> [NONE_NAME].concat(OPTION_NAMES), get: () -> name != null ? optionName(name) : NONE_NAME,
			set: function(v:Dynamic) Reflect.setField(mainData(), '${side}Option', v == NONE_NAME ? '' : optionOf(Std.string(v)))
		}];
		return name != null ? fields.concat(placeFields('${side}Item')) : fields;
	}

	/** Dónde va una opción de las del juego. `key`: su nombre en `positions`. */
	function placeFields(key:String):Array<FluxField>
	{
		var read:Void->Dynamic = () -> data.position(key);
		var write:Void->Dynamic = () -> placeOf(key);
		var sprite:FlxSprite = spriteOf(rowOf(key));
		return [
			number('X', read, write, 'x', sprite != null ? Math.round(sprite.x) : 0, 1, null, null, 'Shift: de a 10.'),
			number('Y', read, write, 'y', sprite != null ? Math.round(sprite.y) : 0, 1, null, null, 'Shift: de a 10.'),
			number('Tamaño', read, write, 'scale', sprite != null ? sprite.scale.x : 1, 0.05, 0.1, 5),
			{
				label: 'Volver a su lugar', kind: ACTION, run: function()
				{
					if (data.position(key) == null) return;
					Reflect.deleteField(data.main.positions, key);
					touched();
				}
			}
		];
	}

	/** El renglón de una opción de `positions`. */
	function rowOf(key:String):String
		return switch (key)
		{
			case 'leftItem': 'left';
			case 'rightItem': 'right';
			default: 'item:${data.items().indexOf(key)}';
		}

	function keyOf(id:String):String
		return switch (kindOf(id))
		{
			case 'item': data.items()[indexOf(id)];
			case 'left': 'leftItem';
			case 'right': 'rightItem';
			default: null;
		}

	/** El lugar propio de una opción, para cambiarlo: si no tenía, empieza donde está. */
	function placeOf(key:String):Dynamic
	{
		var main:Dynamic = mainData();
		if (main.positions == null) main.positions = {};
		var place:Dynamic = data.position(key);
		if (place != null) return place;
		var sprite:FlxSprite = spriteOf(rowOf(key));
		place = {x: sprite != null ? Math.round(sprite.x) : 0, y: sprite != null ? Math.round(sprite.y) : 0, scale: sprite != null ? FlxMath.roundDecimal(sprite.scale.x, 3) : 1};
		Reflect.setField(main.positions, key, place);
		return place;
	}

	function buttonFields(index:Int):Array<FluxField>
	{
		var button:Dynamic = data.buttons()[index];
		if (button == null) return [];
		var own:Void->Dynamic = () -> button;
		var action:Int = Std.int(Math.max(0, FluxMenuButton.ACTIONS.indexOf(FluxMenuData.string(button, 'action'))));
		var fields:Array<FluxField> = [
			{
				label: 'Dibujo', kind: CHOICE, choices: () -> [LETTERS].concat(files('images', ['.png', '.astc'])),
				help: 'Si tiene un .xml con animaciones "idle" y "selected", las usa. (letras): escribe el nombre con las letras de FNF.',
				get: () -> FluxMenuData.string(button, 'image').length > 0 ? button.image : LETTERS, set: function(v:Dynamic) button.image = v == LETTERS ? '' : v
			},
			text('Nombre', own, own, 'label', '', 'Lo que dice si no tiene dibujo.'),
			{
				label: 'Qué hace', kind: CHOICE, choices: () -> ACTION_NAMES, get: () -> ACTION_NAMES[action],
				set: function(v:Dynamic) button.action = FluxMenuButton.ACTIONS[ACTION_NAMES.indexOf(Std.string(v))]
			}
		];
		switch (action)
		{
			case 0:
				fields.push(text('Página', own, own, 'url', 'https://', 'La dirección completa, con https://'));
			case 1:
				fields.push({
					label: 'Cuál', kind: CHOICE, choices: () -> OPTION_NAMES.concat(stateList()), help: 'Un menú del juego, o uno hecho con un script en states/.',
					get: () -> optionName(FluxMenuData.string(button, 'targetState')), set: function(v:Dynamic) button.targetState = optionOf(Std.string(v))
				});
			default:
				fields.push({label: 'Canción', kind: CHOICE, choices: () -> songList(), get: () -> FluxMenuData.string(button, 'song'), set: function(v:Dynamic) button.song = v});
				fields.push(text('Dificultad', own, own, 'difficulty', '', 'Vacío: Normal, o la última que tenga.'));
		}
		fields.push(number('X', own, own, 'x', 0, 1, null, null, 'Shift: de a 10.'));
		fields.push(number('Y', own, own, 'y', 0, 1, null, null, 'Shift: de a 10.'));
		fields.push(number('Tamaño', own, own, 'scale', 1, 0.05, 0.05, 10));
		fields.push(bool('Suavizado', own, own, 'antialiasing', true, 'Apágalo para los dibujos pixelados.'));
		return fields;
	}

	function layerFields(index:Int):Array<FluxField>
	{
		var layer:Dynamic = layers()[index];
		if (layer == null) return [];
		var own:Void->Dynamic = () -> layer;
		var fields:Array<FluxField> = [];
		if (isText(layer))
		{
			fields.push(text('Texto', own, own, 'text', '', 'Con \\n va en otro renglón.'));
			fields[0].get = () -> Std.string(layer.text).split('\n').join('\\n');
			fields[0].set = function(v:Dynamic) layer.text = Std.string(v).split('\\n').join('\n');
			fields.push(number('Tamaño de letra', own, own, 'size', 24, 1, 4, 300));
			fields.push({
				label: 'Letra', kind: CHOICE, choices: () -> files('fonts', ['.ttf', '.otf'], true), get: () -> FluxMenuData.string(layer, 'font', 'vcr.ttf'),
				set: function(v:Dynamic) layer.font = v
			});
			fields.push(text('Color', own, own, 'color', 'FFFFFF', 'Por ejemplo FFE08A.'));
		}
		else
		{
			fields.push(image('Dibujo', own, own, 'image', ''));
			var sprite:FluxMenuLayer = cast spriteOf('layer:$index');
			var names:Array<String> = sprite != null && sprite.found ? FluxMenuLayer.animationsOf(sprite) : [];
			if (names.length > 0 && sprite.animation.exists('move'))
			{
				fields.push({label: 'Animación', kind: CHOICE, choices: () -> names, get: () -> names.contains(layer.anim) ? layer.anim : names[0], set: function(v:Dynamic) layer.anim = v});
				fields.push(number('Cuadros por seg.', own, own, 'fps', 24, 1, 1, 120));
			}
		}
		fields.push(number('X', own, own, 'x', 0, 1, null, null, 'Shift: de a 10.'));
		fields.push(number('Y', own, own, 'y', 0, 1, null, null, 'Shift: de a 10.'));
		fields.push({
			label: 'Tamaño', kind: NUMBER, step: 0.05, min: 0.02, max: 50, get: () -> FluxMenuData.number(layer, 'scaleX', 1), set: function(v:Dynamic) resize(layer, v)
		});
		fields.push(number('Estirar a lo alto', own, own, 'scaleY', FluxMenuData.number(layer, 'scaleX', 1), 0.05, 0.02, 50, 'El tamaño a lo alto, si es distinto del ancho.'));
		fields.push(number('Transparencia', own, own, 'alpha', 1, 0.05, 0, 1, '1: se ve entero. 0: no se ve.'));
		fields.push(number('Ángulo', own, own, 'angle', 0, 1, -360, 360));
		if (!isText(layer)) fields.push(text('Color', own, own, 'color', 'FFFFFF', 'Tiñe el dibujo. FFFFFF: como es.'));
		fields.push({
			label: 'Movimiento', kind: CHOICE, choices: () -> MOVE_NAMES, get: () -> MOVE_NAMES[Std.int(Math.max(0, FluxMenuLayer.MOVES.indexOf(FluxMenuData.string(layer, 'move'))))],
			set: function(v:Dynamic)
			{
				layer.move = FluxMenuLayer.MOVES[MOVE_NAMES.indexOf(Std.string(v))];
				Reflect.deleteField(layer, 'amount');
			}
		});
		var move:Int = Std.int(Math.max(0, FluxMenuLayer.MOVES.indexOf(FluxMenuData.string(layer, 'move'))));
		if (move > 0 && FluxMenuLayer.MOVES[move] != 'beat') fields.push(number('Velocidad', own, own, 'speed', 1, 0.1, -20, 20, 'Con menos de 0 va para el otro lado.'));
		if (FluxMenuLayer.AMOUNTS[move] > 0) fields.push(number('Cuánto se mueve', own, own, 'amount', FluxMenuLayer.AMOUNTS[move], 1, 0, 1000));
		if (menu == 'mainmenu')
		{
			fields.push(number('Sigue al fondo', own, own, 'scrollY', 0, 0.05, 0, 2, 'Cuánto se mueve al cambiar de opción. El fondo de siempre usa 0.25; con más parece que está más cerca.'));
		}
		fields.push({
			label: 'Delante de todo', kind: BOOL, help: 'No: queda entre el fondo y las opciones.', get: () -> !FluxMenuData.bool(layer, 'behindUI', true),
			set: function(v:Dynamic) layer.behindUI = v != true
		});
		fields.push(bool('Dar vuelta', own, own, 'flipX', false));
		fields.push(bool('Suavizado', own, own, 'antialiasing', true, 'Apágalo para los dibujos pixelados.'));
		fields.push(bool('Se ve', own, own, 'visible', true));
		return fields;
	}

	static function resize(layer:Dynamic, size:Float):Void
	{
		var oldX:Float = FluxMenuData.number(layer, 'scaleX', 1);
		var oldY:Float = FluxMenuData.number(layer, 'scaleY', oldX);
		layer.scaleY = oldX == 0 ? size : FlxMath.roundDecimal(size * oldY / oldX, 3);
		layer.scaleX = FlxMath.roundDecimal(size, 3);
	}

	function soundFields():Array<FluxField>
	{
		var read:Void->Dynamic = () -> Reflect.field(readMenu(), 'sounds');
		var fields:Array<FluxField> = [];
		for (one in [['Al moverse', 'scroll'], ['Al elegir', 'confirm'], ['Al volver', 'cancel'], ['Música', 'music']])
		{
			var name:String = one[1];
			var usual:String = name == 'music' ? 'freakyMenu' : '${name}Menu';
			fields.push({
				label: one[0], kind: CHOICE, choices: () -> [USUAL].concat(files(name == 'music' ? 'music' : 'sounds', ['.ogg', '.mp3', '.wav', '.flac'])),
				help: name == 'music' ? 'De la carpeta music/ del mod. Suena mientras este menú está abierto.' : 'De la carpeta sounds/ del mod.',
				get: function():Dynamic
				{
					var now:String = FluxMenuData.string(read(), name);
					return now.length > 0 && now != usual ? now : USUAL;
				},
				set: function(v:Dynamic)
				{
					var file:String = v == USUAL ? null : Std.string(v);
					if (file != null) Reflect.setField(part('sounds'), name, file);
					else if (read() != null) Reflect.deleteField(read(), name);
					if (name == 'music') FlxG.sound.playMusic(Paths.music(file != null ? file : usual), 0.5);
					else FlxG.sound.play(Paths.sound(file != null ? file : usual), 0.6);
				}
			});
		}
		fields.push(number('BPM de la música', read, () -> part('sounds'), 'bpm', 102, 1, 1, 999, 'Para los dibujos que laten con la música.'));
		return fields;
	}

	// renglones de un campo del JSON: `read` da el objeto (puede ser null) y `write` lo crea si falta
	static function number(label:String, read:Void->Dynamic, write:Void->Dynamic, name:String, other:Float, step:Float, ?min:Float, ?max:Float, ?help:String):FluxField
		return {
			label: label, kind: NUMBER, step: step, min: min, max: max, help: help, get: () -> FlxMath.roundDecimal(FluxMenuData.number(read(), name, other), 3),
			set: function(v:Dynamic) Reflect.setField(write(), name, v)
		};

	static function text(label:String, read:Void->Dynamic, write:Void->Dynamic, name:String, other:String, ?help:String):FluxField
		return {label: label, kind: TEXT, help: help, get: () -> FluxMenuData.string(read(), name, other), set: function(v:Dynamic) Reflect.setField(write(), name, v)};

	static function bool(label:String, read:Void->Dynamic, write:Void->Dynamic, name:String, other:Bool, ?help:String):FluxField
		return {label: label, kind: BOOL, help: help, get: () -> FluxMenuData.bool(read(), name, other), set: function(v:Dynamic) Reflect.setField(write(), name, v)};

	function image(label:String, read:Void->Dynamic, write:Void->Dynamic, name:String, other:String):FluxField
		return {
			label: label, kind: CHOICE, choices: () -> files('images', ['.png', '.astc']), help: 'Un .png de la carpeta images/ del mod o del juego.',
			get: () -> FluxMenuData.string(read(), name, other), set: function(v:Dynamic) Reflect.setField(write(), name, v)
		};

	// ------------------------------------------------------------------
	// Los archivos para elegir
	// ------------------------------------------------------------------

	var known:Map<String, {time:Float, list:Array<String>}> = [];

	/** Los archivos de una carpeta, primero los del mod. */
	function files(folder:String, ends:Array<String>, withEnd:Bool = false):Array<String>
	{
		var old = known.get(folder);
		if (old != null && haxe.Timer.stamp() - old.time < 5)
		{
			old.time = haxe.Timer.stamp();
			return old.list;
		}
		var found:Array<String> = [];
		var roots:Array<String> = [data.path(folder)];
		#if MODS_ALLOWED
		for (mod in Mods.getGlobalMods()) roots.push(Paths.mods('$mod/$folder'));
		roots.push(Paths.mods(folder));
		#end
		roots.push(folder == 'fonts' ? 'assets/fonts' : Paths.getSharedPath(folder));
		for (root in roots) scan(root, '', ends, withEnd, found, 0);
		known.set(folder, {time: haxe.Timer.stamp(), list: found});
		return found;
	}

	static function scan(root:String, inside:String, ends:Array<String>, withEnd:Bool, found:Array<String>, depth:Int):Void
	{
		#if sys
		var folder:String = inside.length > 0 ? '$root/$inside' : root;
		if (depth > 6 || !FileSystem.exists(folder) || !FileSystem.isDirectory(folder)) return;
		var names:Array<String> = FileSystem.readDirectory(folder);
		names.sort(Reflect.compare);
		for (name in names)
		{
			var path:String = inside.length > 0 ? '$inside/$name' : name;
			if (FileSystem.isDirectory('$root/$path'))
			{
				scan(root, path, ends, withEnd, found, depth + 1);
				continue;
			}
			for (end in ends)
				if (name.toLowerCase().endsWith(end))
				{
					var entry:String = withEnd ? path : path.substr(0, path.length - end.length);
					if (!found.contains(entry)) found.push(entry);
				}
		}
		#end
	}

	/** Los menús hechos con scripts en `states/` (los que se llaman como uno del juego son para cambiar ese). */
	function stateList():Array<String>
	{
		var found:Array<String> = [];
		#if (sys && MODS_ALLOWED)
		for (folder in [data.path('states'), Paths.mods('states')])
			if (FileSystem.exists(folder) && FileSystem.isDirectory(folder))
				for (name in FileSystem.readDirectory(folder))
				{
					var base:String = name.split('.')[0];
					if (base.length > 0 && !base.endsWith('State') && !found.contains(base)) found.push(base);
				}
		#end
		return found;
	}

	/** Las canciones de las semanas y las que están sueltas en `data/` del mod. */
	function songList():Array<String>
	{
		var found:Array<String> = songs.copy();
		#if (sys && MODS_ALLOWED)
		var folder:String = data.path('data');
		if (FileSystem.exists(folder) && FileSystem.isDirectory(folder))
			for (name in FileSystem.readDirectory(folder))
				if (FileSystem.isDirectory('$folder/$name') && !Lambda.exists(found, song -> Paths.formatToSongPath(song) == name)) found.push(name);
		#end
		return found;
	}

	// ------------------------------------------------------------------
	// La vista previa
	// ------------------------------------------------------------------

	override function refreshFields(reset:Bool = false):Void
	{
		if (dirty) rebuild();
		super.refreshFields(reset);
	}

	override function onRefresh():Void
	{
		showSelection();
		var id:String = rows[selected] != null ? rows[selected].id : '';
		var sprite:FlxSprite = kindOf(id) == 'layer' ? spriteOf(id) : null;
		if (sprite != null && !(cast sprite : FluxMenuLayer).found) say('Falta su dibujo: images/${FluxMenuData.string(dataOf(id), 'image')}.png', 0xFFFFB347);
	}

	function spriteOf(id:String):FlxSprite
	{
		for (one in shown) if (one.id == id) return one.sprite;
		return null;
	}

	function show(id:String, sprite:FlxSprite):FlxSprite
	{
		sprite.scrollFactor.set(1, 1); // (la cámara de la vista previa está corrida)
		shown.push({id: id, sprite: sprite});
		preview.add(sprite);
		return sprite;
	}

	function rebuild():Void
	{
		dirty = false;
		held = null;
		for (one in shown) one.sprite.destroy();
		shown = [];
		preview.clear();

		if (menu == 'mainmenu') show('bg', backdrop(data.image('bgImage', 'menuBG')));
		else sketch();
		var all:Array<FluxMenuLayer> = FluxMenuLook.layers(data, menu);
		for (i => layer in all) if (FluxMenuData.bool(layer.data, 'behindUI', true)) showLayer(i, layer);
		if (menu == 'mainmenu') showMain();
		for (i => layer in all) if (!FluxMenuData.bool(layer.data, 'behindUI', true)) showLayer(i, layer);
	}

	static function backdrop(image:String):FlxSprite
	{
		var bg:FlxSprite = new FlxSprite().loadGraphic(Paths.image(image));
		bg.antialiasing = ClientPrefs.data.antialiasing;
		bg.setGraphicSize(Std.int(bg.width * 1.175));
		bg.updateHitbox();
		bg.screenCenter();
		return bg;
	}

	function showLayer(index:Int, layer:FluxMenuLayer):Void
	{
		if (!layer.visible)
		{
			layer.visible = true;
			layer.alpha *= 0.3;
		}
		show('layer:$index', layer);
	}

	function showMain():Void
	{
		var flash:FlxSprite = show('flash', backdrop(data.image('flashImage', 'menuDesat')));
		flash.color = FluxMenuData.color(FluxMenuData.string(data.main, 'flashColor'), 0xFFFD719B);
		flash.visible = false;

		var items:Array<String> = data.items();
		for (i => name in items) FluxMenuLook.place(data, show('item:$i', option(name)), name, i, items.length);
		for (i => button in data.buttons()) show('button:$i', FluxMenuButton.make(button));
		for (side in ['left', 'right'])
		{
			var name:String = data.side('${side}Option');
			if (name != null) FluxMenuLook.place(data, show(side, option(name)), '${side}Item', -1, 0);
		}
		if (!FluxMenuData.bool(data.main, 'showVersion', true)) return;
		var version:FlxText = new FlxText(12, FlxG.height - 64, 0, '${flux.FluxInfo.NAME} v${flux.FluxInfo.VERSION}\nPsych Engine v${states.MainMenuState.psychEngineVersion}\nFriday Night Funkin\'', 16);
		version.setFormat(Paths.font('vcr.ttf'), 16, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		show('menu', version);
	}

	static function option(name:String):FlxSprite
	{
		var sprite:FlxSprite = new FlxSprite();
		sprite.frames = Paths.getSparrowAtlas('mainmenu/menu_$name');
		sprite.animation.addByPrefix('idle', '$name idle', 24, true);
		sprite.animation.addByPrefix('selected', '$name selected', 24, true);
		sprite.animation.play('idle');
		sprite.updateHitbox();
		sprite.antialiasing = ClientPrefs.data.antialiasing;
		return sprite;
	}

	/** Los otros menús: un esquema con los lugares que ocupa cada cosa. */
	function sketch():Void
	{
		var bg:FlxSprite = show('menu', backdrop('menuDesat'));
		bg.color = COLORS.get(menu);
		for (part in SKETCHES.get(menu))
		{
			var area:FlxSprite = new FlxSprite().makeGraphic(1, 1, FlxColor.BLACK);
			stretch(area, part[0], part[1], part[2], part[3]);
			area.alpha = 0.35;
			show('menu', area);
			var name:FlxText = new FlxText(part[0], part[1] + part[3] * 0.5 - 14, part[2], part[4], 24);
			name.setFormat(Paths.font('vcr.ttf'), 24, FlxColor.WHITE, CENTER);
			name.alpha = 0.7;
			show('menu', name);
		}
	}

	static function stretch(sprite:FlxSprite, x:Float, y:Float, width:Float, height:Float):Void
	{
		sprite.scale.set(Math.max(1, width), Math.max(1, height));
		sprite.updateHitbox();
		sprite.setPosition(x, y);
	}

	function showSelection():Void
	{
		var id:String = rows[selected] != null ? rows[selected].id : '';
		for (one in shown)
			switch (kindOf(one.id))
			{
				case 'item', 'left', 'right', 'button': FluxMenuButton.select(one.sprite, one.id == id);
				case 'flash': one.sprite.visible = id == 'flash';
			}
		placeOutline();
	}

	function placeOutline():Void
	{
		var id:String = rows[selected] != null ? rows[selected].id : '';
		var sprite:FlxSprite = ['menu', 'bg', 'flash'].contains(id) ? null : spriteOf(id);
		for (line in outline) line.visible = sprite != null;
		if (sprite == null) return;
		stretch(outline[0], sprite.x, sprite.y, sprite.width, 3);
		stretch(outline[1], sprite.x, sprite.y + sprite.height - 3, sprite.width, 3);
		stretch(outline[2], sprite.x, sprite.y, 3, sprite.height);
		stretch(outline[3], sprite.x + sprite.width - 3, sprite.y, 3, sprite.height);
	}

	// ------------------------------------------------------------------
	// Agregar, quitar, ordenar y probar
	// ------------------------------------------------------------------

	static inline var NEW_BUTTON:String = 'Un botón propio';
	static inline var NEW_IMAGE:String = 'Un dibujo';
	static inline var NEW_TEXT:String = 'Un texto';
	static inline var NEW_OPTION:String = 'Opción: ';

	function openAdd():Void
	{
		openPicker({
			label: 'Agregar', kind: CHOICE, get: () -> '', set: addNew, choices: function()
			{
				var list:Array<String> = menu == 'mainmenu' ? [NEW_BUTTON, NEW_IMAGE, NEW_TEXT] : [NEW_IMAGE, NEW_TEXT];
				if (menu == 'mainmenu')
					for (name in FluxMenuData.OPTIONS) if (!data.items().contains(name)) list.push(NEW_OPTION + optionName(name));
				return list;
			}
		});
	}

	function addNew(what:Dynamic):Void
	{
		search.text = '';
		switch (Std.string(what))
		{
			case NEW_BUTTON:
				wantRow = 'button:' + addTo(mainData(), 'customButtons', {
					id: 'custom_${Std.int(haxe.Timer.stamp() * 1000) % 1000000}', image: '', label: 'Botón', action: 'url', url: 'https://gamebanana.com/', targetState: '', x: 780, y: 120, scale: 0.8, antialiasing: true
				});
			case NEW_IMAGE, NEW_TEXT:
				var layer:Dynamic = {x: 480, y: 300, scaleX: 1, scaleY: 1, alpha: 1, angle: 0, scrollX: 0, scrollY: 0, antialiasing: true, visible: true, behindUI: what == NEW_IMAGE};
				if (what == NEW_IMAGE) layer.image = 'funkay';
				else
				{
					layer.text = 'Texto';
					layer.size = 32;
				}
				wantRow = 'layer:' + addTo(menuData(), 'layers', layer);
			default:
				var items:Array<String> = data.items();
				items.push(optionOf(Std.string(what).substr(NEW_OPTION.length)));
				mainData().items = items;
				wantRow = 'item:${items.length - 1}';
		}
	}

	override function onKeys():Void
	{
		if (FlxG.keys.justPressed.N) openAdd();
		else if (FlxG.keys.justPressed.DELETE) removeRow();
	}

	override function onControl():Void
	{
		if (FlxG.keys.justPressed.Z) goUndo();
		else if (FlxG.keys.justPressed.D) duplicate();
	}

	function removeRow():Void
	{
		if (rows[selected] == null) return;
		var id:String = rows[selected].id;
		switch (kindOf(id))
		{
			case 'item':
				var items:Array<String> = data.items();
				if (items.length < 2)
				{
					say('Tiene que quedar una opción por lo menos.', 0xFFFFB347);
					return;
				}
				items.splice(indexOf(id), 1);
				mainData().items = items;
			case 'left', 'right':
				Reflect.setField(mainData(), '${id}Option', '');
			case 'button':
				FluxMenuData.array(data.main, 'customButtons').splice(indexOf(id), 1);
			case 'layer':
				layers().splice(indexOf(id), 1);
			default:
				return;
		}
		touched();
		FlxG.sound.play(Paths.sound('cancelMenu'), 0.4);
	}

	function duplicate():Void
	{
		if (rows[selected] == null) return;
		var id:String = rows[selected].id;
		var list:Array<Dynamic> = kindOf(id) == 'button' ? FluxMenuData.array(data.main, 'customButtons') : kindOf(id) == 'layer' ? layers() : null;
		if (list == null) return;
		var copy:Dynamic = haxe.Json.parse(haxe.Json.stringify(list[indexOf(id)]));
		copy.x = FluxMenuData.number(copy, 'x', 0) + 30;
		copy.y = FluxMenuData.number(copy, 'y', 0) + 30;
		list.push(copy);
		wantRow = '${kindOf(id)}:${list.length - 1}';
		touched();
	}

	override function moveRow(by:Int):Void
	{
		if (rows[selected] == null || search.text.length > 0) return;
		var id:String = rows[selected].id;
		var list:Array<Dynamic> = switch (kindOf(id))
		{
			case 'item': cast data.items();
			case 'button': FluxMenuData.array(data.main, 'customButtons');
			case 'layer': layers();
			default: null;
		}
		if (list == null) return;
		var from:Int = indexOf(id), to:Int = from + by;
		if (to < 0 || to >= list.length) return;
		var one:Dynamic = list[from];
		list[from] = list[to];
		list[to] = one;
		if (kindOf(id) == 'item') mainData().items = list;
		touched();
		select('${kindOf(id)}:$to');
	}

	function test():Void
	{
		draft = {data: data, menu: menu, row: rows[selected] != null ? rows[selected].id : 'menu', unsaved: unsaved, undo: undo};
		FluxMenuLook.testing = data;
		FlxG.mouse.visible = false;
		var state:FlxState = switch (menu)
		{
			case 'storymenu': new states.StoryMenuState();
			case 'freeplay': new states.FreeplayState();
			case 'options': new options.OptionsState();
			case 'credits': new states.CreditsState();
			#if MODS_ALLOWED case 'mods': new states.ModsMenuState(); #end
			#if ACHIEVEMENTS_ALLOWED case 'achievements': new states.AchievementsMenuState(); #end
			default: new states.MainMenuState();
		}
		options.OptionsState.onPlayState = false;
		MusicBeatState.switchState(state);
	}

	// ------------------------------------------------------------------
	// El mouse en la vista previa
	// ------------------------------------------------------------------

	override function update(elapsed:Float)
	{
		var busy:Bool = editing != null || picking != null || PsychUIInputText.focusOn != null;
		super.update(elapsed);
		if (busy || editing != null || picking != null || PsychUIInputText.focusOn != null) return;
		if (FlxG.keys.justPressed.P && !FlxG.keys.pressed.CONTROL)
		{
			test();
			return;
		}
		updateMouse();
		placeOutline();
	}

	function updateMouse():Void
	{
		FlxG.mouse.getWorldPosition(camPreview, mousePoint);
		if (held != null)
		{
			drag();
			return;
		}
		if (!FluxFormEditor.over(16, 52, 832, 468)) return;
		var below = under();
		if (below != null && !['bg', 'flash', 'menu'].contains(below.id)) FluxCursor.want(FluxCursor.HAND);
		if (FlxG.mouse.wheel != 0) scaleBy(FlxG.mouse.wheel > 0 ? 1 : -1);
		if (!FlxG.mouse.justPressed && !FlxG.mouse.justPressedRight) return;

		var one = under();
		if (one == null) return;
		if (rows[selected] == null || rows[selected].id != one.id)
		{
			search.text = '';
			refreshList();
			select(one.id);
		}
		if (FlxG.mouse.justPressedRight)
		{
			var key:String = keyOf(one.id);
			if (key == null || data.position(key) == null) return;
			Reflect.deleteField(data.main.positions, key);
			touched();
			return;
		}
		if (['bg', 'flash', 'menu'].contains(one.id)) return;
		held = one;
		moving = false;
		startX = mousePoint.x;
		startY = mousePoint.y;
		grabX = mousePoint.x - one.sprite.x;
		grabY = mousePoint.y - one.sprite.y;
	}

	/** Lo que está abajo del mouse: si lo elegido está ahí, ese; si no, lo de más adelante. */
	function under():{id:String, sprite:FlxSprite}
	{
		var found = null;
		for (one in shown)
		{
			if (!one.sprite.visible || !inside(one.sprite)) continue;
			found = one;
		}
		if (rows[selected] != null)
			for (one in shown)
				if (one.id == rows[selected].id && !['bg', 'flash', 'menu'].contains(one.id) && inside(one.sprite)) return one;
		return found;
	}

	function inside(sprite:FlxSprite):Bool
		return mousePoint.x >= sprite.x && mousePoint.x < sprite.x + sprite.width && mousePoint.y >= sprite.y && mousePoint.y < sprite.y + sprite.height;

	function drag():Void
	{
		if (!FlxG.mouse.pressed)
		{
			for (guide in guides) guide.visible = false;
			held = null;
			if (!moving) return;
			moving = false;
			touched();
			return;
		}
		if (!moving && Math.abs(mousePoint.x - startX) + Math.abs(mousePoint.y - startY) < 5) return;
		moving = true;
		FluxCursor.want(FluxCursor.GRAB);
		var sprite:FlxSprite = held.sprite;
		var x:Float = mousePoint.x - grabX, y:Float = mousePoint.y - grabY;
		var middleX:Bool = Math.abs(x + sprite.width * 0.5 - FlxG.width * 0.5) < 10;
		var middleY:Bool = Math.abs(y + sprite.height * 0.5 - FlxG.height * 0.5) < 10;
		guides[0].visible = middleX;
		guides[1].visible = middleY;
		if (middleX) x = (FlxG.width - sprite.width) * 0.5;
		if (middleY) y = (FlxG.height - sprite.height) * 0.5;

		var key:String = keyOf(held.id);
		var target:Dynamic = key != null ? placeOf(key) : dataOf(held.id);
		if (target == null) return;
		target.x = Math.round(x);
		target.y = Math.round(y);
		if (Std.isOfType(sprite, FluxMenuLayer)) (cast sprite : FluxMenuLayer).place();
		else sprite.setPosition(target.x, target.y);
		showFields();
	}

	function dataOf(id:String):Dynamic
		return switch (kindOf(id))
		{
			case 'button': data.buttons()[indexOf(id)];
			case 'layer': layers()[indexOf(id)];
			default: null;
		}

	function scaleBy(steps:Int):Void
	{
		if (rows[selected] == null) return;
		var id:String = rows[selected].id;
		var key:String = keyOf(id);
		var target:Dynamic = key != null ? (spriteOf(id) != null ? placeOf(key) : null) : dataOf(id);
		if (target == null) return;
		if (kindOf(id) == 'layer') resize(target, Math.max(0.02, FluxMenuData.number(target, 'scaleX', 1) * Math.pow(1.05, steps)));
		else target.scale = FlxMath.roundDecimal(Math.max(0.05, FluxMenuData.number(target, 'scale', 1) * Math.pow(1.05, steps)), 3);
		touched();
	}

	override function goBack():Void
	{
		draft = null;
		super.goBack();
	}

	override function destroy()
	{
		mousePoint.put();
		super.destroy();
	}
}
