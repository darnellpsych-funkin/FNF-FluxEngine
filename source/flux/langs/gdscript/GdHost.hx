package flux.langs.gdscript;

import flux.langs.gdscript.GdClass;
import flux.langs.gdscript.GdTree;
import flux.langs.gdscript.GdValues;
import flux.scripting.FluxFields;

/**
 * GDScript para Flux: lo que el lenguaje le pide al juego. Acá no hay nada de Flixel (así se puede probar solo):
 * los nodos y lo demás del engine lo conecta FluxGDNodes.
 */
class GdHost
{
	/** Lo que hace el engine. */
	public static var platform:GdPlatform = new GdPlatform();

	/** Nombres del juego que siempre son enteros (para dividirlos como en Godot). */
	public static var intNames:Map<String, Bool> = [
		for (name in ['curBeat', 'curStep', 'curSection', 'cur_beat', 'cur_step', 'cur_section', 'songScore', 'songMisses', 'songHits', 'screenWidth', 'screenHeight'])
			name => true
	];

	/** Los campos y las funciones de cada clase, para saber si un null es de verdad un campo. */
	static var members:Map<String, Map<String, Bool>> = new Map();

	static var camels:Map<String, String> = new Map();

	/** play_anim -> playAnim (null si no cambia) */
	public static function camel(name:String):String
	{
		if (camels.exists(name))
			return camels.get(name);
		var out:String = null;
		if (name.indexOf('_') > 0)
		{
			var parts:Array<String> = name.split('_');
			var lead:String = '';
			while (parts.length > 1 && parts[0] == '')
			{
				lead += '_';
				parts.shift();
			}
			var made:String = lead + parts[0] + [for (i in 1...parts.length) parts[i].charAt(0).toUpperCase() + parts[i].substr(1)].join('');
			if (made != name && parts[0].toLowerCase() == parts[0])
				out = made;
		}
		camels.set(name, out);
		return out;
	}

	/** playAnim -> play_anim */
	public static function snake(name:String):String
	{
		var out:StringBuf = new StringBuf();
		for (i in 0...name.length)
		{
			var c:String = name.charAt(i);
			var low:String = c.toLowerCase();
			if (c != low && i > 0 && name.charAt(i - 1) != '_')
				out.add('_');
			out.add(low);
		}
		return out.toString();
	}

	/** Los nombres que tiene un objeto (o una clase) del juego. */
	public static function membersOf(obj:Dynamic):Map<String, Bool>
	{
		var isStatic:Bool = Std.isOfType(obj, Class);
		var cls:Class<Dynamic> = isStatic ? cast obj : Type.getClass(obj);
		if (cls == null)
			return [for (field in Reflect.fields(obj)) field => true];
		var key:String = (isStatic ? 'static ' : '') + Type.getClassName(cls);
		var names:Map<String, Bool> = members.get(key);
		if (names == null)
		{
			names = new Map();
			for (name in (isStatic ? Type.getClassFields(cls) : Type.getInstanceFields(cls)))
			{
				names.set(name, true);
				if (StringTools.startsWith(name, 'get_') || StringTools.startsWith(name, 'set_'))
					names.set(name.substr(4), true);
			}
			members.set(key, names);
		}
		return names;
	}

	/** Lo que llega del juego: un FlxPoint es un Vector2. */
	public static inline function fromHaxe(v:Dynamic):Dynamic
		return v == null || GdOps.isNumber(v) || Std.isOfType(v, String) ? v : convertPoint(v);

	static function convertPoint(v:Dynamic):Dynamic
	{
		var point:GdVector2 = platform.toVector(v);
		return point != null ? point : v;
	}

	/** El campo tal cual, o NONE si no lo tiene. */
	static function plainField(obj:Dynamic, name:String):Dynamic
	{
		if (FluxFields.getter != null)
		{
			var value:Dynamic = FluxFields.getter(obj, name);
			if (value != FluxFields.UNHANDLED)
				return value;
		}
		var value:Dynamic = Reflect.getProperty(obj, name);
		if (value != null)
			return value;
		return membersOf(obj).exists(name) ? null : GdValue.NONE;
	}

	/** `obj.name` en un objeto del juego, o NONE si no lo tiene. */
	public static function readField(obj:Dynamic, name:String):Dynamic
	{
		var value:Dynamic = GdValue.NONE;
		if (platform.godotFirst(name))
		{
			value = platform.extraField(obj, name);
			if (value != GdValue.NONE)
				return value;
		}
		value = plainField(obj, name);
		if (value != GdValue.NONE)
			return fromHaxe(value);
		value = platform.extraField(obj, name);
		if (value != GdValue.NONE)
			return value;
		var other:String = camel(name);
		if (other != null)
		{
			value = plainField(obj, other);
			if (value != GdValue.NONE)
				return fromHaxe(value);
		}
		var signal:GdSignal = platform.signalOf(obj, name);
		return signal != null ? signal : GdValue.NONE;
	}

	/** Lo mismo, con null si no lo tiene. */
	public static function getField(obj:Dynamic, name:String):Dynamic
	{
		var value:Dynamic = readField(obj, name);
		return value == GdValue.NONE ? null : value;
	}

	static function writePlain(obj:Dynamic, name:String, value:Dynamic):Bool
	{
		if (Std.isOfType(value, GdVector2)) // scale, scroll, offset... son objetos: cambia el que está
		{
			var current:Dynamic = plainField(obj, name);
			if (current != null && current != GdValue.NONE && platform.toVector(current) != null)
			{
				platform.setVector(current, cast value);
				return true;
			}
		}
		if (FluxFields.setter != null && FluxFields.setter(obj, name, GdOps.toHaxe(value)))
			return true;
		if (!GdOps.isAnonymous(obj) && !membersOf(obj).exists(name))
			return false;
		Reflect.setProperty(obj, name, GdOps.toHaxe(value));
		return true;
	}

	/** `obj.name = value`. Devuelve false si no lo tiene. */
	public static function writeField(obj:Dynamic, name:String, value:Dynamic):Bool
	{
		if (platform.godotFirst(name) && platform.setExtraField(obj, name, value))
			return true;
		if (GdOps.isAnonymous(obj))
			return writePlain(obj, name, value);
		if (writePlain(obj, name, value))
			return true;
		if (platform.setExtraField(obj, name, value))
			return true;
		var other:String = camel(name);
		if (other != null && writePlain(obj, other, value))
			return true;
		// una clase de un mod (Polymod) puede tener campos que no están en la lista
		if (plainField(obj, name) != GdValue.NONE)
		{
			Reflect.setProperty(obj, name, GdOps.toHaxe(value));
			return true;
		}
		return false;
	}

	/** Los elementos de algo del juego que se puede recorrer, o null. */
	public static function items(obj:Dynamic):Array<Dynamic>
	{
		if (obj == null)
			return null;
		if (GdOps.isMap(obj))
			return [for (key in (cast obj : haxe.Constraints.IMap<Dynamic, Dynamic>).keys()) key];
		if (GdOps.isAnonymous(obj) && !Reflect.isFunction(Reflect.field(obj, 'next')) && !Reflect.isFunction(Reflect.field(obj, 'iterator')))
			return cast Reflect.fields(obj);
		var list:Array<Dynamic> = platform.itemsOf(obj);
		if (list != null)
			return list;
		// un iterador (IntIterator, map.iterator()...) o algo que da uno
		if (!Reflect.isFunction(Reflect.field(obj, 'next')))
		{
			var make:Dynamic = Reflect.field(obj, 'iterator');
			if (!Reflect.isFunction(make))
				return null;
			obj = Reflect.callMethod(obj, make, []);
		}
		list = [];
		while (Reflect.callMethod(obj, Reflect.field(obj, 'hasNext'), []) == true)
			list.push(fromHaxe(Reflect.callMethod(obj, Reflect.field(obj, 'next'), [])));
		return list;
	}

	// ---------- errores ----------

	/** El nombre más parecido, para el "¿quisiste decir...?" (o null). */
	public static function closest(name:String, names:Iterator<String>):String
	{
		var best:String = null;
		var low:String = StringTools.replace(name.toLowerCase(), '_', '');
		var limit:Int = low.length <= 4 ? 1 : low.length <= 9 ? 2 : 3;
		var bestDistance:Int = limit + 1;
		for (other in names)
		{
			if (Math.abs(other.length - name.length) > limit + 2 || StringTools.startsWith(other, 'get_') || StringTools.startsWith(other, 'set_')
				|| StringTools.startsWith(other, '@'))
				continue;
			var d:Int = distance(low, StringTools.replace(other.toLowerCase(), '_', ''), bestDistance);
			if (d < bestDistance)
			{
				bestDistance = d;
				best = other;
			}
		}
		return best;
	}

	/** Cuántas letras hay que cambiar. */
	static function distance(a:String, b:String, max:Int):Int
	{
		var row:Array<Int> = [for (i in 0...b.length + 1) i];
		for (i in 1...a.length + 1)
		{
			var corner:Int = row[0];
			row[0] = i;
			var min:Int = i;
			for (j in 1...b.length + 1)
			{
				var up:Int = row[j];
				var cost:Int = a.charAt(i - 1) == b.charAt(j - 1) ? corner : corner + 1;
				if (up + 1 < cost)
					cost = up + 1;
				if (row[j - 1] + 1 < cost)
					cost = row[j - 1] + 1;
				row[j] = cost;
				corner = up;
				if (cost < min)
					min = cost;
			}
			if (min >= max)
				return max;
		}
		return row[b.length];
	}

	public static function suggestion(name:String, names:Iterator<String>):String
	{
		var other:String = closest(name, names);
		return other != null && other != name ? ' ¿Quisiste decir "$other"?' : '';
	}

	/** El error de un campo o una función que no existe. */
	public static function missing(obj:Dynamic, name:String, isMethod:Bool = false):String
	{
		if (obj == null)
			return isMethod ? 'No se puede llamar a $name() de null' : 'No se puede leer "$name" de null';
		var names:Array<String> = [];
		if (Std.isOfType(obj, GdInstance))
		{
			var instance:GdInstance = cast obj;
			names = instance.cls.memberNames();
			if (instance.native != null)
				names = names.concat([for (n in membersOf(instance.native).keys()) n]);
		}
		else if (Std.isOfType(obj, GdClass))
			names = (cast obj : GdClass).memberNames();
		else if (Std.isOfType(obj, GdDict))
			names = [for (key in (cast obj : GdDict).keys) if (Std.isOfType(key, String)) key];
		else if (!Std.isOfType(obj, GdValue) && !GdOps.isString(obj) && !GdOps.isArray(obj) && !GdOps.isNumber(obj) && !Std.isOfType(obj, Bool))
			names = [for (n in membersOf(obj).keys()) n];
		if (isMethod)
			names = names.concat(GdLib.methodNames(obj));
		var what:String = isMethod ? 'la función "$name()"' : '"$name"';
		return 'No existe $what en ${GdOps.typeName(obj)}.' + suggestion(name, names.iterator());
	}
}

/** Lo que hace el engine. Así como está (sin engine) alcanza para probar el lenguaje solo. */
class GdPlatform
{
	public function new() {}

	// ---------- valores ----------

	/** Un Vector2 para el juego (un FlxPoint). */
	public function vectorToHaxe(v:GdVector2):Dynamic
		return {x: v.x, y: v.y};

	/** El Vector2 de un FlxPoint, o null si no es uno. */
	public function toVector(v:Dynamic):GdVector2
		return null;

	/** Pone un Vector2 en un FlxPoint. */
	public function setVector(point:Dynamic, v:GdVector2):Void {}

	// ---------- objetos del juego ----------

	/** Los campos que se llaman igual pero en Godot son otra cosa (`frame` es un número): van antes que los del objeto. */
	public function godotFirst(name:String):Bool
		return false;

	/** Los campos de Godot que no tiene el objeto del juego (position, modulate...), o NONE. */
	public function extraField(obj:Dynamic, name:String):Dynamic
		return GdValue.NONE;

	/** Cambia uno de esos. Devuelve false si no lo tiene. */
	public function setExtraField(obj:Dynamic, name:String, value:Dynamic):Bool
		return false;

	/** Una función de Godot de un objeto del juego (play, show, set_text...), o NONE si no la tiene. */
	public function callExtra(interp:GdInterp, obj:Dynamic, name:String, args:Array<Dynamic>):Dynamic
		return GdValue.NONE;

	/** Una señal de un objeto del juego (animation_finished, pressed...), o null. */
	public function signalOf(obj:Dynamic, name:String):GdSignal
		return null;

	/** La clase de Godot de un nodo que hizo el script (Label, Sprite2D...), o null. */
	public function typeName(obj:Dynamic):String
		return null;

	/** Si a un objeto del juego ya se le hizo destroy(). */
	public function isDestroyed(obj:Dynamic):Bool
		return false;

	/** Los elementos de un objeto que se puede recorrer (un FlxGroup), o null. */
	public function itemsOf(obj:Dynamic):Array<Dynamic>
		return null;

	/** Espera a algo del juego (un FlxTween, un FlxTimer...). Devuelve false si eso no se puede esperar. */
	public function awaitable(v:Dynamic, resume:Dynamic->Void):Bool
		return false;

	// ---------- nombres y archivos ----------

	/** Una clase del juego o de Godot por su nombre (FlxSprite, Sprite2D...): una de Haxe, un GdNodeClass o null. */
	public function findClass(name:String):Dynamic
		return null;

	/** Un objeto por el nombre con el que se guardó (`makeLuaSprite('fondo')`), o NONE. */
	public function findObject(interp:GdInterp, name:String):Dynamic
		return GdValue.NONE;

	/** load("res://..."): lo que tiene el archivo, o NONE si no se encontró. */
	public function loadFile(interp:GdInterp, path:String):Dynamic
		return GdValue.NONE;

	/** El texto de un archivo del mod (o null) y dónde está de verdad. `from`: el script que lo pide. */
	public function readFile(path:String, from:String):{file:String, code:String}
		return null;

	/** El archivo que tiene `class_name name`, si no es ninguno de los que ya se cargaron (o null). */
	public function findScript(interp:GdInterp, name:String):{file:String, code:String}
		return null;

	// ---------- nodos ----------

	/** El padre de todos: el estado del juego. */
	public function root():Dynamic
		return null;

	/** Pone un objeto en el juego. `child`: el nodo (el objeto mismo, o el del script que lo tiene). */
	public function addNode(interp:GdInterp, obj:Dynamic, child:Dynamic, node:GdNode):Void {}

	/** Si un objeto del juego ya está puesto en el juego (boyfriend, un makeLuaSprite...). */
	public function isInGame(obj:Dynamic):Bool
		return false;

	/** Lo saca del juego. `destroy`: no se va a usar más. */
	public function removeNode(interp:GdInterp, obj:Dynamic, node:GdNode, destroy:Bool):Void {}

	/** Cambió su z_index, o su lugar entre los hijos. */
	public function sortNode(interp:GdInterp, obj:Dynamic, node:GdNode):Void {}

	/** Cada cuadro, después de los _process, los timers y los tweens. */
	public function update(interp:GdInterp, delta:Float):Void {}

	/** El script se cerró. */
	public function forget(interp:GdInterp):Void {}

	public function reloadScene():Void {}

	public function changeScene(path:String):Void {}

	public function quit():Void {}

	public function isPaused():Bool
		return false;

	public function setPaused(paused:Bool):Void {}

	// ---------- pantalla, teclado y mouse ----------

	public function screenSize():GdVector2
		return new GdVector2(1280, 720);

	/** Dónde está el mouse en la cámara de ese objeto (null: en la pantalla). */
	public function mousePosition(node:Dynamic):GdVector2
		return new GdVector2(0, 0);

	/** what: 'pressed', 'just_pressed' o 'just_released'. */
	public function action(name:String, what:String):Bool
		return false;

	/** Si esa tecla (KEY_*) es de esa acción. Si no se puede saber, true. */
	public function actionHasKey(name:String, code:Int):Bool
		return true;

	/** Las teclas van con los números de Godot (KEY_*). */
	public function key(code:Int, what:String):Bool
		return false;

	public function mouseButton(button:Int, what:String):Bool
		return false;

	/** Lo que se apretó o se soltó en este cuadro (GdInputEvent), para _input(event). */
	public function inputEvents():Array<Dynamic>
		return [];

	public function osName():String
		return #if sys Sys.systemName() #else 'Web' #end;

	public function hasFeature(name:String):Bool
		return name == #if js 'web' #else 'pc' #end;

	public function framesPerSecond():Float
		return 60;

	public function timeScale():Float
		return 1;

	public function setTimeScale(value:Float):Void {}
}
