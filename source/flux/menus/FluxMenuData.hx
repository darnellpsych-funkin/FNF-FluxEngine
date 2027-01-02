package flux.menus;

/**
 * Flux Engine: lo que un mod cambia de los menús. Son dos archivos en la carpeta `data/` del mod, los mismos que usa Cheetah
 * Engine, así que un menú hecho allá también sirve acá:
 *
 * `data/mainmenu.json`, el menú principal:
 * ```json
 * {
 *   "items": ["story_mode", "freeplay", "mods"], "leftOption": "achievements", "rightOption": "options",
 *   "bgImage": "miFondo", "bgScrollSpeed": 0.25,
 *   "positions": {"freeplay": {"x": 100, "y": 300, "scale": 0.8}},
 *   "customButtons": [{"image": "mainmenu/menu_secreto", "label": "Secreto", "action": "song", "song": "Milf", "x": 800, "y": 90, "scale": 1}]
 * }
 * ```
 *
 * `data/menu_custom.json`, para cada menú (ver MENUS): dibujos, sonidos y transición.
 * ```json
 * {
 *   "editor": "SKEngine",
 *   "freeplay": {
 *     "layers": [{"image": "humo", "x": 0, "y": 500, "alpha": 0.5, "move": "slide", "behindUI": true}],
 *     "sounds": {"scroll": "miScroll", "music": "miMenu", "bpm": 120},
 *     "transition": {"enabled": true, "color": "2B2236", "duration": 0.4}
 *   }
 * }
 * ```
 *
 * Los escribe el editor de menús (FluxMenuEditor) y los dibuja FluxMenuLook.
 *
 * La idea y los nombres de los archivos vienen de Cheetah Engine (https://github.com/Cheetahbrawl291/FNFCheetahEngine, licencia
 * Apache 2.0, source/backend/MainMenuConfig.hx y MenuCustomization.hx), de Cheetah e IamDanteDev. Qué cambió: está hecho de
 * nuevo; los botones propios se pueden elegir, los sonidos y la transición valen para todo el menú, y se agregaron el tamaño de
 * las opciones, los botones de letras o que abren una canción, los textos y los dibujos animados o que se mueven.
 */
class FluxMenuData
{
	public static inline var MAIN_FILE:String = 'data/mainmenu.json';
	public static inline var DECOR_FILE:String = 'data/menu_custom.json';

	/** Las opciones del menú principal que trae el juego. */
	public static final OPTIONS:Array<String> = ['story_mode', 'freeplay', 'mods', 'credits', 'achievements', 'options'];

	/** Los menús que se pueden decorar (los 5 primeros, los de Cheetah Engine) y su clase. */
	public static final MENUS:Array<String> = ['mainmenu', 'storymenu', 'freeplay', 'options', 'credits', 'mods', 'achievements'];
	static final CLASSES:Array<String> = ['MainMenuState', 'StoryMenuState', 'FreeplayState', 'OptionsState', 'CreditsState', 'ModsMenuState', 'AchievementsMenuState'];

	/** `mainmenu.json`; null: el menú principal de siempre. */
	public var main:Dynamic = null;
	/** `menu_custom.json`; null: sin decorar. */
	public var decor:Dynamic = null;
	/** La carpeta del mod de donde sale ('' para `mods/`). */
	public var mod:String = '';

	public function new() {}

	/** El nombre de MENUS de un estado, o null si no es uno de ellos. */
	public static function menuOf(state:flixel.FlxState):String
	{
		if (state == null) return null;
		return MENUS[CLASSES.indexOf(Type.getClassName(Type.getClass(state)).split('.').pop())];
	}

	// ------------------------------------------------------------------
	// Leer
	// ------------------------------------------------------------------

	/** Lo del mod de arriba de la lista, o si no de los mods globales; null si ninguno cambia los menús. */
	public static function load():FluxMenuData
	{
		#if MODS_ALLOWED
		var data:FluxMenuData = new FluxMenuData();
		data.mod = Mods.currentModDirectory;
		data.main = read(Paths.modFolders(MAIN_FILE));
		data.decor = read(Paths.modFolders(DECOR_FILE));
		if (data.main != null || data.decor != null) return data;
		#end
		return null;
	}

	/** Lo de una carpeta sola, para el editor. */
	public static function of(mod:String):FluxMenuData
	{
		var data:FluxMenuData = new FluxMenuData();
		data.mod = mod != null ? mod : '';
		#if MODS_ALLOWED
		data.main = read(data.path(MAIN_FILE));
		data.decor = read(data.path(DECOR_FILE));
		#end
		return data;
	}

	public function path(file:String):String
		return Paths.mods((mod.length > 0 ? '$mod/' : '') + file);

	static function read(file:String):Dynamic
	{
		#if sys
		if (!FileSystem.exists(file)) return null;
		try
		{
			var data:Dynamic = tjson.TJSON.parse(File.getContent(file));
			if (Reflect.isObject(data) && !Std.isOfType(data, Array) && !Std.isOfType(data, String)) return data;
			trace('[SK] $file: no es un menú');
		}
		catch (e:Dynamic)
		{
			trace('[SK] $file: $e');
		}
		#end
		return null;
	}

	/** Lo que dice `menu_custom.json` de un menú; null si no dice nada. */
	public function menu(name:String):Dynamic
		return decor != null ? Reflect.field(decor, name) : null;

	/** Si lo escribió el editor de SKEngine (en los de Cheetah Engine los dibujos de atrás se mueven siempre con el fondo). */
	public var own(get, never):Bool;
	function get_own():Bool
		return decor != null && Reflect.hasField(decor, 'editor');

	// ------------------------------------------------------------------
	// El menú principal
	// ------------------------------------------------------------------

	/** Las opciones del medio (siempre hay una por lo menos). */
	public function items():Array<String>
	{
		var found:Array<String> = [];
		var list:Array<Dynamic> = array(main, 'items');
		if (list == null) return ['story_mode', 'freeplay', 'mods', 'credits'];
		for (one in list)
		{
			var name:String = Std.string(one);
			if (!found.contains(name) && exists(name)) found.push(name);
		}
		return found.length > 0 ? found : ['story_mode'];
	}

	/** La opción de un costado ('leftOption' o 'rightOption'), o null. */
	public function side(field:String):String
	{
		var name:String = string(main, field, field == 'leftOption' ? 'achievements' : 'options');
		return name.length > 0 && exists(name) ? name : null;
	}

	/** Un dibujo de `mainmenu.json`, o el de siempre si falta. */
	public function image(field:String, other:String):String
	{
		var name:String = string(main, field, other);
		return name.length > 0 && Paths.fileExists('images/$name.png', IMAGE) ? name : other;
	}

	/** Si tiene dibujo (una opción nueva necesita `images/mainmenu/menu_<nombre>.png`, y un script que la abra). */
	static function exists(name:String):Bool
	{
		#if !MODS_ALLOWED if (name == 'mods') return false; #end
		#if !ACHIEVEMENTS_ALLOWED if (name == 'achievements') return false; #end
		return OPTIONS.contains(name) || Paths.fileExists('images/mainmenu/menu_$name.png', IMAGE);
	}

	/** Dónde va una opción si el mod la movió ('leftItem' y 'rightItem' para los costados); null si va en su lugar. */
	public function position(key:String):Dynamic
	{
		var all:Dynamic = main != null ? Reflect.field(main, 'positions') : null;
		var place:Dynamic = all != null ? Reflect.field(all, key) : null;
		return place != null && Reflect.hasField(place, 'x') ? place : null;
	}

	/** Si las opciones no están en la columna de siempre: ahí las flechas van al botón más cercano de ese lado. */
	public function free():Bool
	{
		var all:Dynamic = main != null ? Reflect.field(main, 'positions') : null;
		return (all != null && Reflect.fields(all).length > 0) || buttons().length > 0;
	}

	public function buttons():Array<Dynamic>
	{
		var list:Array<Dynamic> = array(main, 'customButtons');
		return list != null ? [for (one in list) if (one != null) one] : [];
	}

	// ------------------------------------------------------------------
	// Leer un campo del JSON, aunque falte o esté escrito de otra forma
	// ------------------------------------------------------------------

	public static function array(object:Dynamic, name:String):Array<Dynamic>
	{
		var value:Dynamic = object != null ? Reflect.field(object, name) : null;
		return Std.isOfType(value, Array) ? value : null;
	}

	public static function number(object:Dynamic, name:String, other:Float):Float
	{
		var value:Dynamic = object != null ? Reflect.field(object, name) : null;
		if (value == null) return other;
		var number:Float = Std.parseFloat(Std.string(value));
		return Math.isNaN(number) ? other : number;
	}

	public static function string(object:Dynamic, name:String, other:String = ''):String
	{
		if (object == null || !Reflect.hasField(object, name)) return other;
		var value:Dynamic = Reflect.field(object, name);
		return value == null ? '' : Std.string(value);
	}

	public static function bool(object:Dynamic, name:String, other:Bool):Bool
	{
		var value:Dynamic = object != null ? Reflect.field(object, name) : null;
		return value == null ? other : value == true;
	}

	/** Un color escrito como "FF00AA" o "#FF00AA". */
	public static function color(text:String, other:FlxColor):FlxColor
	{
		if (text == null || text.trim().length < 1) return other;
		text = text.trim();
		if (!text.startsWith('#') && !text.startsWith('0x')) text = '#$text';
		var found:Null<FlxColor> = FlxColor.fromString(text);
		return found != null ? found : other;
	}
}
