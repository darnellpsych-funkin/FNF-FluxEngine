package flux.luaslice;

#if FLUX_LUASLICE
import flixel.util.FlxSave;
import options.Option;

using StringTools;

/** Una opción de una página de LuaSlice (casilla, número o lista). */
typedef LuaSliceOptionItem =
{
	var kind:String;
	var key:String;
	var label:String;
	var description:String;
	var defaultValue:Dynamic;
	@:optional var min:Float;
	@:optional var max:Float;
	@:optional var step:Float;
	@:optional var precision:Int;
	@:optional var values:Dynamic;
}

/** Una página de opciones que armó un script (createLuaOptionPage / options.page). */
typedef LuaSliceOptionPage =
{
	var id:String;
	var title:String;
	var position:Int;
	var items:Array<LuaSliceOptionItem>;
	var owner:FluxLuaSlice;
}

/**
 * Las opciones y los datos guardados de los scripts de LuaSlice (defineLuaOption,
 * getLuaOption, save.get...) y sus páginas en el menú de opciones de Psych:
 * los scripts de `scripts/options` arman páginas (createLuaOptionPage, addLuaCheckbox,
 * addLuaNumber, addLuaEnum u options.page) y cada una aparece en Opciones con su título.
 * Al cambiar algo se llama a onLuaOptionChanged(página, clave, valor).
 */
class FluxLuaSliceOptions
{
	/** Los ids de página que LuaSlice no deja usar. */
	static final RESERVED:Array<String> = ['options', 'controls', 'preferences', 'offsets', 'savedata', 'colors', 'mods'];

	static var save:FlxSave = null;

	/** Las páginas que están en el menú de opciones abierto (título -> página). */
	static var shown:Map<String, LuaSliceOptionPage> = new Map<String, LuaSliceOptionPage>();

	static function store():FlxSave
	{
		if (save == null)
		{
			save = new FlxSave();
			save.bind('luaslice', CoolUtil.getSavePath());
			if (save.data.options == null)
				save.data.options = {};
			if (save.data.lua == null)
				save.data.lua = {};
		}
		return save;
	}

	static inline function optionData():Dynamic
		return store().data.options;

	static inline function saveData():Dynamic
		return store().data.lua;

	// ----- Opciones (defineLuaOption...) -----

	public static function define(key:String, defaultValue:Dynamic):Dynamic
	{
		if (key == null || key.length == 0)
			return defaultValue;
		var data:Dynamic = optionData();
		if (!Reflect.hasField(data, key))
		{
			Reflect.setField(data, key, defaultValue);
			flush();
		}
		return Reflect.field(data, key);
	}

	public static function get(key:String, fallback:Dynamic):Dynamic
	{
		if (key == null || key.length == 0)
			return fallback;
		var data:Dynamic = optionData();
		return Reflect.hasField(data, key) ? Reflect.field(data, key) : fallback;
	}

	public static function set(key:String, value:Dynamic, flushNow:Bool = true):Bool
	{
		if (key == null || key.length == 0)
			return false;
		Reflect.setField(optionData(), key, value);
		if (flushNow)
			flush();
		return true;
	}

	public static function has(key:String):Bool
		return key != null && key.length > 0 && Reflect.hasField(optionData(), key);

	public static function remove(key:String, flushNow:Bool = true):Bool
	{
		if (!has(key))
			return false;
		Reflect.deleteField(optionData(), key);
		if (flushNow)
			flush();
		return true;
	}

	/** Una copia de todas las opciones. */
	public static function all():Dynamic
	{
		var copy:Dynamic = FluxLuaSlice.plain(optionData());
		return copy != null ? copy : {};
	}

	// ----- Datos guardados (save.get / save.set) -----

	public static function getSave(key:String, fallback:Dynamic):Dynamic
	{
		if (key == null || key.length == 0)
			return fallback;
		var data:Dynamic = saveData();
		return Reflect.hasField(data, key) ? Reflect.field(data, key) : fallback;
	}

	public static function setSave(key:String, value:Dynamic):Bool
	{
		if (key == null || key.length == 0)
			return false;
		Reflect.setField(saveData(), key, value);
		return true;
	}

	public static function flush():Void
	{
		try
		{
			store().flush();
		}
		catch (e:Dynamic)
		{
			trace('[LuaSlice] No se pudieron guardar las opciones: $e');
		}
	}

	// ----- Páginas -----

	static function pageOf(ls:FluxLuaSlice, id:String):LuaSliceOptionPage
	{
		for (page in ls.optionPages)
			if (page.id == id)
				return page;
		return null;
	}

	public static function createPage(ls:FluxLuaSlice, id:String, title:String, position:Int = -1):Bool
	{
		if (ls == null || id == null || id.length == 0)
			return false;
		var page:LuaSliceOptionPage = pageOf(ls, id);
		if (page == null)
			ls.optionPages.push({
				id: id,
				title: (title == null || title.length == 0) ? id : title,
				position: position,
				items: [],
				owner: ls
			});
		else
		{
			page.title = (title == null || title.length == 0) ? id : title;
			page.position = position;
		}
		return true;
	}

	public static function addItem(ls:FluxLuaSlice, pageId:String, item:LuaSliceOptionItem):Bool
	{
		if (ls == null || pageId == null || pageId.length == 0 || item == null || item.key == null || item.key.length == 0)
			return false;
		if (pageOf(ls, pageId) == null)
			createPage(ls, pageId, pageId, -1);
		var page:LuaSliceOptionPage = pageOf(ls, pageId);
		if (item.label == null || item.label.length == 0)
			item.label = item.key;
		define(item.key, item.kind == 'enum' ? enumValueOf(item.values, item.defaultValue) : item.defaultValue);
		for (i in 0...page.items.length)
			if (page.items[i].key == item.key)
			{
				page.items[i] = item;
				return true;
			}
		page.items.push(item);
		return true;
	}

	// ----- El menú de opciones de Psych -----

	/**
	 * Lo llama OptionsState.create antes de armar la lista: carga `scripts/options` y agrega
	 * el título de cada página a `options` (en su posición, o al final).
	 */
	public static function prepare(state:flixel.FlxState, options:Array<String>):Void
	{
		shown = new Map<String, LuaSliceOptionPage>();
		var manager:FluxLuaSlice = FluxLuaSliceStates.start(state, 'options', FluxLuaSliceMods.stateScripts('options'), 'onCreate');
		if (manager == null || options == null)
			return;
		for (page in manager.optionPages)
		{
			if (page.items.length == 0 || RESERVED.contains(page.id.toLowerCase()))
				continue;
			var label:String = page.title;
			if (options.contains(label))
				label = '$label (${page.id})';
			shown.set(label, page);
			if (page.position < 0 || page.position >= options.length)
				options.push(label);
			else
				options.insert(page.position, label);
		}
	}

	/** Lo llama OptionsState.openSelectedSubstate: true si era una página de LuaSlice. */
	public static function open(state:flixel.FlxState, label:String):Bool
	{
		var page:LuaSliceOptionPage = shown.get(label);
		if (page == null || state == null)
			return false;
		state.openSubState(new FluxLuaSliceOptionsMenu(page));
		return true;
	}

	/** Una opción de Psych que lee y guarda en las opciones de LuaSlice. */
	public static function makeOption(page:LuaSliceOptionPage, item:LuaSliceOptionItem):Option
	{
		var type:OptionType = switch (item.kind)
		{
			case 'checkbox': BOOL;
			case 'number': (item.precision == null || item.precision <= 0) && isWhole(item.step) ? INT : FLOAT;
			case 'enum': STRING;
			default: null;
		};
		if (type == null)
			return null;
		var labels:Array<String> = null;
		var values:Array<Dynamic> = null;
		if (type == STRING)
		{
			labels = [];
			values = [];
			enumEntries(item.values, labels, values);
			if (labels.length == 0)
				return null;
		}

		var option:Option = new Option(item.label, item.description != null ? item.description : '', 'luaslice:' + item.key, type, labels);
		var key:String = item.key;
		switch (type)
		{
			case BOOL:
				option.defaultValue = item.defaultValue == true;
				option.getValue = () -> get(key, item.defaultValue) == true;
				option.setValue = function(value:Dynamic) {
					set(key, value == true);
					return value;
				};
			case INT | FLOAT:
				var min:Float = item.min != null ? item.min : 0;
				var max:Float = item.max != null ? item.max : 1;
				var step:Float = (item.step != null && item.step > 0) ? item.step : (type == INT ? 1 : 0.1);
				option.minValue = type == INT ? Std.int(min) : min;
				option.maxValue = type == INT ? Std.int(max) : max;
				option.changeValue = type == INT ? Std.int(Math.max(1, step)) : step;
				option.decimals = item.precision != null ? item.precision : 1;
				option.scrollSpeed = Math.max(step * 10, (max - min) / 2);
				option.defaultValue = number(item.defaultValue, min);
				option.getValue = () -> number(get(key, item.defaultValue), min);
				option.setValue = function(value:Dynamic) {
					set(key, value);
					return value;
				};
			case STRING:
				option.defaultValue = labelOf(labels, values, item.defaultValue);
				option.getValue = () -> labelOf(labels, values, get(key, item.defaultValue));
				option.setValue = function(value:Dynamic) {
					var index:Int = labels.indexOf(Std.string(value));
					set(key, index >= 0 ? values[index] : value);
					return value;
				};
				option.curOption = Std.int(Math.max(0, labels.indexOf(option.getValue())));
			default:
		}
		option.onChange = function() {
			var value:Dynamic = get(key, item.defaultValue);
			if (page.owner != null && !page.owner.destroyed)
				page.owner.callHook('onLuaOptionChanged', [page.id, key, value]);
		};
		return option;
	}

	static function isWhole(step:Null<Float>):Bool
		return step == null || step == Math.ffloor(step);

	static function number(value:Dynamic, fallback:Float):Float
	{
		if (Std.isOfType(value, Int) || Std.isOfType(value, Float))
			return value;
		var parsed:Float = Std.parseFloat(Std.string(value));
		return Math.isNaN(parsed) ? fallback : parsed;
	}

	/** Las entradas de una lista: {'a', 'b'} (el texto es el valor) o {Texto = valor}. */
	static function enumEntries(source:Dynamic, labels:Array<String>, values:Array<Dynamic>):Void
	{
		if (source == null)
			return;
		if (Std.isOfType(source, Array))
		{
			for (value in (source : Array<Dynamic>))
			{
				labels.push(Std.string(value));
				values.push(value);
			}
			return;
		}
		var fields:Array<String> = Reflect.fields(source);
		fields.sort(function(a:String, b:String):Int return a < b ? -1 : (a > b ? 1 : 0));
		for (field in fields)
		{
			labels.push(field);
			values.push(Reflect.field(source, field));
		}
	}

	static function labelOf(labels:Array<String>, values:Array<Dynamic>, value:Dynamic):String
	{
		for (i in 0...values.length)
			if (Std.string(values[i]) == Std.string(value))
				return labels[i];
		var index:Int = labels.indexOf(Std.string(value));
		return index >= 0 ? labels[index] : (labels.length > 0 ? labels[0] : '');
	}

	/** El valor guardado de una lista (el texto por defecto puede ser el de una etiqueta). */
	static function enumValueOf(source:Dynamic, value:Dynamic):Dynamic
	{
		var labels:Array<String> = [];
		var values:Array<Dynamic> = [];
		enumEntries(source, labels, values);
		for (v in values)
			if (Std.string(v) == Std.string(value))
				return v;
		var index:Int = labels.indexOf(Std.string(value));
		if (index >= 0)
			return values[index];
		return values.length > 0 && (value == null || Std.string(value).length == 0) ? values[0] : value;
	}
}

/** Una página de opciones de LuaSlice en el estilo de las de Psych. */
class FluxLuaSliceOptionsMenu extends options.BaseOptionsMenu
{
	public function new(page:LuaSliceOptionPage)
	{
		title = page.title;
		rpcTitle = page.title;
		for (item in page.items)
		{
			var option:Option = FluxLuaSliceOptions.makeOption(page, item);
			if (option != null)
				addOption(option);
		}
		super();
	}
}
#end
