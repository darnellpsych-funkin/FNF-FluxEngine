package flux.vslice.api;

#if FLUX_VSLICE_SCRIPTS
import flixel.FlxG;
import flixel.FlxObject;
import flux.vslice.modules.FluxVSliceModules;
import options.BaseOptionsMenu;
import options.Option;
import options.OptionsState;

using StringTools;

/*
 * El menú de opciones de V-Slice para los módulos .hxc. En V-Slice un módulo agrega sus opciones así:
 *
 *   override function onStateChangeEnd(event) {
 *     if (!(event.targetState is OptionsState)) return;
 *     var codex = event.targetState.optionsCodex;
 *     var page = codex.addPage('miMod', new PreferencesMenu());
 *     page.items.clear();
 *     page.createPrefItemCheckbox('Mi opción', 'Qué hace', valor -> ..., false);
 *     codex.pages.get('options').createItem('MI MOD', () -> codex.switchPage('miMod'));
 *   }
 *
 * Estas clases guardan lo que pide el módulo y Flux lo muestra con sus propias pantallas:
 * Opciones > V-Slice Mods, y ahí una fila por cada página (y las opciones que agregaron a "Preferences").
 */
/** Una señal como las de Flixel (add, addOnce, remove, removeAll, dispatch), para onExit, onSwitch y onChange. */
@:keep
class VSSignal
{
	/** Llama a todos con lo que le pasen. */
	public var dispatch(default, null):Dynamic;

	var listeners:Array<Dynamic> = [];
	var once:Array<Dynamic> = [];

	public function new()
		dispatch = Reflect.makeVarArgs(fire);

	public function add(listener:Dynamic):Void
	{
		if (listener != null && !listeners.contains(listener))
			listeners.push(listener);
	}

	public function addOnce(listener:Dynamic):Void
	{
		add(listener);
		if (listener != null && !once.contains(listener))
			once.push(listener);
	}

	public function remove(listener:Dynamic):Void
	{
		listeners.remove(listener);
		once.remove(listener);
	}

	public function removeAll():Void
	{
		listeners = [];
		once = [];
	}

	public function has(listener:Dynamic):Bool
		return listeners.contains(listener);

	function fire(args:Array<Dynamic>):Dynamic
	{
		for (listener in listeners.copy())
		{
			if (once.remove(listener))
				listeners.remove(listener);
			FluxVSliceOptions.run(listener, args);
		}
		return null;
	}
}

/** Lo que tienen de un grupo de Flixel las listas de los menús (members, add, remove, clear, forEach...). */
@:keep
class VSMenuGroup
{
	public var members(default, null):Array<Dynamic> = [];
	public var length(get, never):Int;

	public function new() {}

	function get_length():Int
		return members.length;

	/** Como en Flixel: ocupa el primer lugar vacío que haya. */
	public function add(item:Dynamic):Dynamic
	{
		if (item == null || members.contains(item))
			return item;
		var empty:Int = members.indexOf(null);
		if (empty >= 0)
			members[empty] = item;
		else
			members.push(item);
		return item;
	}

	public function insert(position:Int, item:Dynamic):Dynamic
	{
		if (item != null && !members.contains(item))
			members.insert(position, item);
		return item;
	}

	public function remove(item:Dynamic, splice:Bool = false):Dynamic
	{
		var index:Int = members.indexOf(item);
		if (index < 0)
			return null;
		if (splice)
			members.splice(index, 1);
		else
			members[index] = null;
		return item;
	}

	public function clear():Void
		members.resize(0);

	public function contains(item:Dynamic):Bool
		return members.contains(item);

	public function iterator():Iterator<Dynamic>
		return [for (member in members) if (member != null) member].iterator();

	public function forEach(fn:Dynamic, recurse:Bool = false):Void
		for (member in members.copy())
			if (member != null)
				Reflect.callMethod(null, fn, [member]);

	public function forEachAlive(fn:Dynamic, recurse:Bool = false):Void
		forEach(fn, recurse);

	public function forEachExists(fn:Dynamic, recurse:Bool = false):Void
		forEach(fn, recurse);

	public function destroy():Void
		clear();
}

/** El texto de una fila (`item.label.text`, `page.itemDesc.text`). */
@:keep
class VSMenuText
{
	public var text:String = '';
	public var x:Float = 0;
	public var y:Float = 0;
	public var alpha:Float = 1;
	public var visible:Bool = true;
	public var width(get, never):Float;
	public var height(default, never):Float = 70;

	public function new(text:String = '')
		this.text = text;

	function get_width():Float
		return text != null ? text.length * 40 : 0;

	public function getWidth():Int
		return Std.int(width);

	public function setPosition(x:Float = 0, y:Float = 0):Void
	{
		this.x = x;
		this.y = y;
	}

	public function setFormat(?font:Dynamic, ?size:Dynamic, ?color:Dynamic, ?align:Dynamic, ?border:Dynamic, ?borderColor:Dynamic, ?embedded:Dynamic):Dynamic
		return this;

	public function screenCenter(?axes:Dynamic):Dynamic
		return this;

	public function updateHitbox():Void {}

	public function destroy():Void {}
}

/** Una fila de un menú: un botón, una casilla, un número o una lista. */
@:keep
class VSMenuItem
{
	/** 'text', 'checkbox', 'number' o 'enum'. */
	public var kind(default, null):String;

	/** true: una de las que V-Slice ya trae (Preferences, Controls...). */
	public var builtin:Bool = false;

	/** El mod que la agregó. */
	public var mod(default, null):String;

	/** Qué hace al elegirla (solo los botones). */
	public var callback:Dynamic;

	/** A quién avisarle cuando cambia el valor. */
	public var onChangeCallback:Dynamic;

	public var currentValue(default, set):Dynamic;
	public var min:Float = 0;
	public var max:Float = 1;
	public var step:Float = 1;
	public var precision:Int = 0;
	public var valueFormatter:Dynamic;

	/** De las listas: texto -> valor. */
	public var map:Map<String, Dynamic>;

	public var keys:Array<String> = [];
	public var currentKey:String;

	public var label(default, null):VSMenuText;
	public var lefthandText(default, null):VSMenuText = new VSMenuText();
	public var available:Bool = true;
	public var fireInstantly:Bool = false;
	public var selected:Bool = false;
	public var x:Float = 0;
	public var y:Float = 0;
	public var alpha:Float = 1;
	public var visible:Bool = true;
	public var active:Bool = true;
	public var exists:Bool = true;
	public var alive:Bool = true;
	public var ID:Int = 0;
	public var zIndex:Int = 0;
	public var width(get, never):Float;
	public var height(default, never):Float = 70;

	public var name(get, set):String;

	public function new(kind:String, name:String, x:Float = 0, y:Float = 0)
	{
		this.kind = kind;
		mod = FluxVSliceModules.scriptMod;
		label = new VSMenuText(name);
		this.x = x;
		this.y = y;
	}

	function get_name():String
		return label.text;

	function set_name(value:String):String
		return label.text = value;

	function get_width():Float
		return label.width;

	function set_currentValue(value:Dynamic):Dynamic
		return currentValue = value;

	/** El jugador cambió el valor. */
	public function change(value:Dynamic):Void
	{
		if (kind == 'enum')
		{
			currentKey = value;
			// hasta la 0.7 a la función solo le llegaba el valor
			FluxVSliceOptions.run(onChangeCallback, [currentKey, map != null ? map.get(currentKey) : null], true);
			return;
		}
		currentValue = value;
		FluxVSliceOptions.run(onChangeCallback, [value]);
	}

	/** Eligieron la fila. */
	public function press():Void
		FluxVSliceOptions.run(callback, []);

	public function setItem(name:String, ?callback:Dynamic):Void
	{
		this.name = name;
		if (callback != null)
			this.callback = callback;
	}

	public function setPosition(x:Float = 0, y:Float = 0):Void
	{
		this.x = x;
		this.y = y;
	}

	public function screenCenter(?axes:Dynamic):Dynamic
		return this;

	public function select():Void {}

	public function idle():Void {}

	public function updateHitbox():Void {}

	public function kill():Void
		exists = alive = false;

	public function revive():Void
		exists = alive = true;

	public function destroy():Void {}
}

/** TextMenuList: las filas de una página. */
@:keep
class VSTextMenuList extends VSMenuGroup
{
	public var selectedIndex(default, null):Int = 0;
	public var selectedItem(get, never):Dynamic;
	public var onChange(default, null):VSSignal = new VSSignal();
	public var onAcceptPress(default, null):VSSignal = new VSSignal();
	public var enabled:Bool = true;
	public var busy:Bool = false;

	function get_selectedItem():Dynamic
		return members[selectedIndex];

	public function createItem(x:Float = 0, y:Float = 0, name:String = '', ?font:Dynamic, ?callback:Dynamic, fireInstantly:Bool = false,
			available:Bool = true):VSMenuItem
	{
		var item:VSMenuItem = new VSMenuItem('text', name, x, y);
		item.callback = callback;
		item.fireInstantly = fireInstantly;
		item.available = available;
		return addItem(name, item);
	}

	public function addItem(name:String, item:VSMenuItem):VSMenuItem
	{
		add(item);
		return item;
	}

	public function resetItem(oldName:String, newName:String, ?callback:Dynamic):VSMenuItem
	{
		var item:VSMenuItem = getItem(oldName);
		if (item != null)
			item.setItem(newName, callback);
		return item;
	}

	public function has(name:String):Bool
		return getItem(name) != null;

	public function getItem(name:String):VSMenuItem
	{
		for (member in members)
			if (member != null && member.name == name)
				return member;
		return null;
	}

	public function selectItem(index:Int):Void
		selectedIndex = Std.int(Math.max(0, Math.min(index, members.length - 1)));

	/** El jugador se movió a esa fila en el menú de Flux. */
	public function highlight(item:VSMenuItem):Void
	{
		var index:Int = members.indexOf(item);
		if (index < 0)
			return;
		for (member in members)
			if (member != null)
				member.selected = member == item;
		if (index == selectedIndex)
			return;
		selectedIndex = index;
		onChange.dispatch(item);
	}
}

/** Page: una página del menú de opciones. */
@:keep
class VSPage
{
	public var codex:VSCodex;
	public var items(default, null):VSTextMenuList = new VSTextMenuList();
	public var onSwitch(default, null):VSSignal = new VSSignal();
	public var onExit(default, null):VSSignal = new VSSignal();
	public var enabled:Bool = true;
	public var canExit:Bool = true;
	public var visible:Bool = true;
	public var active:Bool = true;

	/** En V-Slice las siguen las cámaras del menú. */
	public var camFollow(default, null):FlxObject = new FlxObject(0, 0, 140, 70);

	public var camFocusPoint(get, never):FlxObject;

	function get_camFocusPoint():FlxObject
		return camFollow;

	public function new() {}

	public function switchPage(name:String):Void
		onSwitch.dispatch(name);

	public function exit():Void
		onExit.dispatch();

	/** Los dibujos que un módulo le pone a su página no se ven en el menú de Flux. */
	public function add(object:Dynamic):Dynamic
		return object;

	public function remove(object:Dynamic, splice:Bool = false):Dynamic
		return object;

	public function destroy():Void
		items.clear();
}

/** OptionsMenu: la primera página, con los botones de cada una. */
@:keep
class VSOptionsMenu extends VSPage
{
	public function new()
	{
		super();
		// las de V-Slice: los módulos acomodan las suyas contando con que están
		addBuiltin('PREFERENCES', 'Gameplay');
		addBuiltin('CONTROLS', 'Controls');
		addBuiltin('LAG ADJUSTMENT', 'Adjust Delay and Combo');
		addBuiltin('EXIT', null);
	}

	function addBuiltin(name:String, psychName:String):Void
		createItem(name, function() if (psychName != null && OptionsState.instance != null)
			@:privateAccess OptionsState.instance.openSelectedSubstate(psychName)).builtin = true;

	public function createItem(name:String, ?callback:Dynamic, fireInstantly:Bool = false):VSMenuItem
		return items.createItem(0, 100 + items.length * 100, name, 'bold', callback, fireInstantly);

	public function hasMultipleOptions():Bool
		return items.length > 2;
}

/** PreferencesMenu: una página con casillas, números y listas. */
@:keep
class VSPreferencesMenu extends VSPage
{
	/** Las casillas y los números que van al lado de cada nombre. */
	public var preferenceItems(default, null):VSMenuGroup = new VSMenuGroup();

	/** La descripción de cada fila. */
	public var preferenceDesc:Array<String> = [];

	public var itemDesc(default, null):VSMenuText = new VSMenuText();
	public var itemDescBox(default, null):VSMenuText = new VSMenuText();

	public function createPrefItems():Void {}

	public function createPrefDescription():Void {}

	public function createPrefItemCheckbox(prefName:String, prefDesc:String, onChange:Dynamic, defaultValue:Bool = false, available:Bool = true):VSMenuItem
	{
		var item:VSMenuItem = new VSMenuItem('checkbox', prefName, 0, rowY());
		item.currentValue = defaultValue == true;
		item.onChangeCallback = onChange;
		item.available = available != false;
		return addRow(item, prefDesc);
	}

	public function createPrefItemNumber(prefName:String, prefDesc:String, onChange:Dynamic, ?valueFormatter:Dynamic, defaultValue:Float = 0, min:Float = 0,
			max:Float = 1, step:Float = 0.1, precision:Int = 0):VSMenuItem
	{
		var item:VSMenuItem = new VSMenuItem('number', prefName, 0, rowY());
		item.currentValue = defaultValue;
		item.onChangeCallback = onChange;
		item.valueFormatter = valueFormatter;
		item.min = min;
		item.max = max;
		item.step = step > 0 ? step : 0.1;
		item.precision = precision;
		return addRow(item, prefDesc);
	}

	public function createPrefItemPercentage(prefName:String, prefDesc:String, onChange:Dynamic, defaultValue:Int = 0, min:Int = 0, max:Int = 100):VSMenuItem
	{
		return createPrefItemNumber(prefName, prefDesc, function(value:Dynamic) FluxVSliceOptions.run(onChange, [Std.int(value)]),
			function(value:Dynamic):String return '$value%', defaultValue, min, max, 10, 0);
	}

	public function createPrefItemEnum(prefName:String, prefDesc:String, values:Dynamic, onChange:Dynamic, ?defaultKey:Dynamic):VSMenuItem
	{
		var item:VSMenuItem = new VSMenuItem('enum', prefName, 0, rowY());
		item.map = new Map<String, Dynamic>();
		if (Std.isOfType(values, haxe.Constraints.IMap))
		{
			var map:haxe.Constraints.IMap<Dynamic, Dynamic> = cast values;
			for (key in map.keys())
				item.map.set(Std.string(key), map.get(key));
		}
		else if (Std.isOfType(values, Array))
			for (value in (values : Array<Dynamic>))
				item.map.set(Std.string(value), value);
		else if (values != null)
			for (key in Reflect.fields(values))
				item.map.set(key, Reflect.field(values, key));
		item.keys = [for (key in item.map.keys()) key];
		item.keys.sort(function(a:String, b:String):Int return a < b ? -1 : (a > b ? 1 : 0)); // un Map no guarda el orden
		item.currentKey = defaultKey != null ? Std.string(defaultKey) : item.keys[0];
		item.onChangeCallback = onChange;
		return addRow(item, prefDesc);
	}

	function rowY():Float
		return 120 * items.length + 30;

	function addRow(item:VSMenuItem, description:String):VSMenuItem
	{
		items.addItem(item.name, item);
		preferenceItems.add(item);
		preferenceDesc.push(description != null ? description : '');
		return item;
	}

	/** La descripción de una fila (van en el mismo orden que las filas). */
	public function descriptionOf(item:VSMenuItem):String
	{
		var index:Int = items.members.indexOf(item);
		var text:String = index >= 0 && preferenceDesc != null ? preferenceDesc[index] : null;
		return text != null ? text : '';
	}
}

/** Codex: las páginas del menú de opciones, por nombre. */
@:keep
class VSCodex
{
	public var pages(default, null):Map<String, VSPage> = new Map<String, VSPage>();
	public var currentName:String = 'options';
	public var currentPage(get, never):VSPage;

	public function new()
	{
		addPage('options', new VSOptionsMenu());
		addPage('preferences', new VSPreferencesMenu());
		addPage('controls', new VSPage());
	}

	function get_currentPage():VSPage
		return pages.get(currentName);

	public function addPage(name:String, page:Dynamic):Dynamic
	{
		if (!Std.isOfType(page, VSPage))
			return page;
		var added:VSPage = cast page;
		added.codex = this;
		added.onSwitch.add(switchPage);
		pages.set(name, added);
		return added;
	}

	public function setPage(name:String):Void
		switchPage(name);

	public function switchPage(name:String):Void
	{
		currentName = name;
		FluxVSliceOptions.show(this, name);
	}

	/** Las filas que agregaron los módulos a "Options" y a "Preferences". */
	public function addedRows():Array<VSMenuItem>
	{
		var rows:Array<VSMenuItem> = [];
		for (name in ['options', 'preferences'])
		{
			var page:VSPage = pages.get(name);
			if (page != null)
				for (item in page.items.members)
					if (item != null && item.exists && !item.builtin)
						rows.push(item);
		}
		return rows;
	}
}

/** Une todo eso con el menú de opciones de Flux. */
@:access(options.OptionsState)
class FluxVSliceOptions
{
	/** El nombre de la entrada en Opciones. */
	public static inline var LABEL:String = 'V-Slice Mods';

	/** La página abierta (la de más arriba). */
	public static var menu:FluxVSliceOptionsMenu = null;

	/** Se está cerrando una página: su onExit pide volver a la anterior, que ya está abierta. */
	static var closing:Bool = false;

	static var exitTo:String = null;

	/** Lo llama OptionsState en cada cuadro: agrega la entrada cuando un módulo ya puso sus opciones. */
	public static function update(state:OptionsState):Void
	{
		if (state.vsliceCodex == null || state.options.contains(LABEL) || state.vsliceCodex.addedRows().length == 0)
			return;
		state.options.push(LABEL);
		state.regenOptions();
	}

	/** Eligieron una entrada del menú de opciones: true si era la de los módulos. */
	public static function open(state:OptionsState, label:String):Bool
	{
		if (label != LABEL || state.vsliceCodex == null)
			return false;
		menu = null;
		state.openSubState(new FluxVSliceOptionsMenu(state.vsliceCodex, 'options', null));
		return true;
	}

	/** Un módulo cambió de página (codex.switchPage). */
	public static function show(codex:VSCodex, name:String):Void
	{
		if (closing)
		{
			exitTo = name;
			return;
		}
		if (menu == null || menu.pageName == name || !codex.pages.exists(name))
			return;
		if (name == 'options') // un botón propio para volver
			menu.close();
		else
			menu.openSubState(new FluxVSliceOptionsMenu(codex, name, menu));
	}

	/** Una página se cerró: se avisa a su onExit, como cuando en V-Slice se aprieta Atrás. */
	public static function closed(page:FluxVSliceOptionsMenu):Void
	{
		menu = page.previous;
		var codex:VSCodex = page.codex;
		var target:String = page.previous != null ? page.previous.pageName : 'options';
		codex.currentName = target;
		closing = true;
		exitTo = null;
		if (page.pageName != 'options' && codex.pages.exists(page.pageName))
			codex.pages.get(page.pageName).exit();
		closing = false;
		// el módulo mandó a otra página, no a la de antes
		if (exitTo != null && exitTo != target && exitTo != 'options')
			show(codex, exitTo);
		codex.currentName = exitTo != null && exitTo != 'options' ? exitTo : target;
	}

	/** Llama a una función de un módulo; si falla, avisa y el menú sigue. */
	public static function run(fn:Dynamic, args:Array<Dynamic>, lastOnly:Bool = false):Dynamic
	{
		if (fn == null || !Reflect.isFunction(fn))
			return null;
		try
		{
			return Reflect.callMethod(null, fn, args);
		}
		catch (e:Dynamic)
		{
			var message:String = Std.string(e);
			if (lastOnly && args.length > 1 && message.indexOf('number of parameters') >= 0)
				return run(fn, [args[args.length - 1]]);
			FluxVSliceModules.reportError('menú de opciones', message);
			return null;
		}
	}
}

/** Una página de opciones de V-Slice con el estilo de las de Psych. */
class FluxVSliceOptionsMenu extends BaseOptionsMenu
{
	public var pageName(default, null):String;
	public var codex(default, null):VSCodex;

	/** La página desde la que se abrió. */
	public var previous(default, null):FluxVSliceOptionsMenu;

	var rows:Map<Option, VSMenuItem> = new Map<Option, VSMenuItem>();

	public function new(codex:VSCodex, name:String, previous:FluxVSliceOptionsMenu)
	{
		this.codex = codex;
		this.pageName = name;
		this.previous = previous;
		title = name == 'options' ? FluxVSliceOptions.LABEL : titleOf(codex, name);
		rpcTitle = title;

		if (name == 'options')
			for (item in codex.addedRows())
				addRow(item);
		else
			for (item in codex.pages.get(name).items.members)
				if (item != null && (item : VSMenuItem).exists)
					addRow(item);
		if (optionsArray == null)
			addRow(new VSMenuItem('text', 'Vacío')); // una página sin nada
		super();

		// los nombres largos se achican para que entren
		for (i => text in grpOptions.members)
		{
			var limit:Float = optionsArray[i].type == BOOL ? 900 : 780;
			if (text.width <= limit)
				continue;
			text.scaleX = limit / text.width;
			for (value in grpTexts.members)
				if (value != null && value.ID == i)
					value.offsetX = text.width + 60;
		}
		FluxVSliceOptions.menu = this;
	}

	/** El nombre del botón que abre la página (o el de la página, si no se sabe). */
	static function titleOf(codex:VSCodex, name:String):String
	{
		var menu:FluxVSliceOptionsMenu = FluxVSliceOptions.menu;
		if (menu != null && menu.pressed != null)
			return menu.pressed.name;
		return name;
	}

	/** El último botón que se apretó en esta página. */
	var pressed:VSMenuItem = null;

	function addRow(item:VSMenuItem):Void
	{
		var option:Option = makeOption(item);
		rows.set(option, item);
		addOption(option);
	}

	function descriptionOf(item:VSMenuItem):String
	{
		for (name in [pageName, 'preferences'])
		{
			var page:VSPage = codex.pages.get(name);
			if (Std.isOfType(page, VSPreferencesMenu) && page.items.members.contains(item))
				return (cast page : VSPreferencesMenu).descriptionOf(item);
		}
		if (pageName == 'options' && item.mod != null)
			return 'Las opciones del mod "${item.mod}".';
		return '';
	}

	function makeOption(item:VSMenuItem):Option
	{
		var description:String = descriptionOf(item);
		var option:Option;
		switch (item.kind)
		{
			case 'checkbox':
				option = new Option(item.name, description, null, BOOL);
				option.defaultValue = item.currentValue == true;
				option.getValue = () -> item.currentValue == true;
			case 'number':
				var whole:Bool = item.precision <= 0 && item.step == Math.ffloor(item.step);
				option = new Option(item.name, description, null, whole ? INT : FLOAT);
				option.minValue = item.min;
				option.maxValue = item.max;
				option.changeValue = item.step;
				option.decimals = whole ? 0 : Std.int(Math.max(1, item.precision));
				option.scrollSpeed = item.step / 0.08; // lo que avanza V-Slice al dejar apretado
				option.defaultValue = item.currentValue;
				option.getValue = () -> item.currentValue;
			case 'enum':
				option = new Option(item.name, description, null, STRING, item.keys.length > 0 ? item.keys : ['']);
				option.curOption = Std.int(Math.max(0, item.keys.indexOf(item.currentKey)));
				option.defaultValue = item.currentKey;
				option.getValue = () -> item.currentKey;
			default:
				option = new Option(item.name, description, null, STRING, ['>']);
				option.getValue = () -> '>';
				option.setValue = value -> value;
				return option;
		}
		option.setValue = function(value:Dynamic) {
			if (item.available)
				item.change(value);
			return value;
		};
		return option;
	}

	override function updateTextFrom(option:Option)
	{
		var item:VSMenuItem = rows.get(option);
		if (item != null && item.kind == 'number' && item.valueFormatter != null)
		{
			var text:Dynamic = FluxVSliceOptions.run(item.valueFormatter, [item.currentValue]);
			option.text = text != null ? Std.string(text) : Std.string(item.currentValue);
			return;
		}
		super.updateTextFrom(option);
	}

	override function changeSelection(change:Int = 0)
	{
		super.changeSelection(change);
		var item:VSMenuItem = rows.get(curOption);
		if (item == null)
			return;
		for (name in [pageName, 'preferences'])
			if (codex.pages.exists(name))
				codex.pages.get(name).items.highlight(item);
	}

	override function update(elapsed:Float)
	{
		if (!bindingKey && nextAccept <= 0 && curOption != null && controls.ACCEPT)
		{
			var item:VSMenuItem = rows.get(curOption);
			if (item != null && item.kind == 'text')
			{
				FlxG.sound.play(Paths.sound('scrollMenu'));
				pressed = item;
				FluxVSliceOptions.menu = this;
				if (item.available)
					item.press();
				return;
			}
		}
		super.update(elapsed);
	}

	/** Al volver de otra página: los valores pueden haber cambiado. */
	override function closeSubState()
	{
		super.closeSubState();
		nextAccept = 2;
		for (option in optionsArray)
			if (option.type != BOOL)
				updateTextFrom(option);
		reloadCheckboxes();
	}

	override public function close()
	{
		super.close();
		FluxVSliceOptions.closed(this);
	}
}
#end
