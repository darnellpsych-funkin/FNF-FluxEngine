package luaj;

import haxe.Constraints.IMap;
import haxe.ds.IntMap;
import luaj.LuaJNative.LuaJState;

using StringTools;

/**
 * Un script de LuaJ (`.luaj`, `.luajx`, `.lua`...), con su propia VM.
 *
 * ```haxe
 * var script = new LuaJ('scripts/algo.luaj', sys.io.File.getContent('scripts/algo.luaj'));
 * script.contexts.push(() -> PlayState.instance); // sus campos se usan directo: bf.alpha = 0.5
 * script.set('curBeat', 0);
 * script.execute();
 * script.call('onCreate');
 * script.update(elapsed);  // en cada cuadro: mueve esperar(), cada()...
 * script.destroy();
 * ```
 *
 * Los objetos del juego se usan directo desde el script:
 *
 * ```lua
 * local spr = FlxSprite(100, 100)
 * spr:makeGraphic(50, 50, 0xFFFF0000)
 * spr.alpha = 0.5
 * FlxTween.tween(spr, {x = 400}, 1, {ease = FlxEase.quadOut, onComplete = () -> spr:kill()})
 * for i, nota in notes.members do ... end   -- las listas de Haxe empiezan en 1
 * ```
 *
 * Esta clase no depende de Flixel ni de ningún engine: lo que cambia de uno a otro (dónde están los
 * archivos, cómo se buscan las clases, dónde se escriben los mensajes) se conecta en las funciones
 * `static` de abajo o en una clase que la extienda.
 */
@:keep
@:cppInclude('luaj_haxe.h')
class LuaJ
{
	// tipos de los valores de Lua (LuaJNative.type)
	public static inline var TNIL:Int = 0;
	public static inline var TBOOLEAN:Int = 1;
	public static inline var TNUMBER:Int = 2;
	public static inline var TSTRING:Int = 3;
	public static inline var TTABLE:Int = 4;
	public static inline var TFUNCTION:Int = 5;
	public static inline var TOBJECT:Int = 6;
	public static inline var TOTHER:Int = 7;
	public static inline var TINTEGER:Int = 8;

	// dialectos (se pueden sumar)
	public static inline var SYNTAX:Int = 1;
	public static inline var X:Int = 2;
	public static inline var COMPAT:Int = 4;

	/** Las extensiones de LuaJ. Las que tienen `g` son para scripts globales y `.luajxx` trae más cosas listas. */
	public static var EXTENSIONS:Array<String> = ['.luaj', '.luajx', '.luajxx', '.luajg', '.luajgx'];

	// ------------------------------------------------------------------
	// Lo que conecta el engine
	// ------------------------------------------------------------------

	/** Lo que hace `print()`. */
	public static var onPrint:(script:LuaJ, text:String) -> Void = (script, text) -> trace(text);

	/** Un error del script (ya traducido y con el archivo y la línea). */
	public static var onError:(script:LuaJ, message:String) -> Void = (script, message) -> trace(message);

	/** Avisos que no cortan el script. */
	public static var onWarning:(script:LuaJ, message:String) -> Void = (script, message) -> trace(message);

	/** Busca una clase por su nombre (`FlxSprite` o `flixel.FlxSprite`). `null` si no hay. */
	public static var importer:(name:String) -> Dynamic = name -> resolveType(name);

	/** Busca el archivo de un módulo para `require`. `null` si no está. */
	public static var fileFinder:(script:LuaJ, name:String) -> String = (script, name) -> null;

	/** Lee un archivo. */
	public static var fileReader:(path:String) -> String = path -> #if sys sys.io.File.getContent(path) #else null #end;

	/** Lo que devuelve un módulo de otro lenguaje (`require('algo.luau')`). `null` si no se puede. */
	public static var otherModule:(script:LuaJ, path:String) -> Dynamic = null;

	/** Cómo se leen, se cambian y se crean los objetos. */
	public static var readField:(obj:Dynamic, name:String) -> Dynamic = (obj, name) -> Reflect.getProperty(obj, name);

	public static var writeField:(obj:Dynamic, name:String, value:Dynamic) -> Void = (obj, name, value) -> Reflect.setProperty(obj, name, value);
	public static var createObject:(cls:Dynamic, args:Array<Dynamic>) -> Dynamic = (cls, args) -> Type.createInstance(cls, args);

	/** Los campos de un objeto que el script usa directo. */
	public static var fieldsOf:(obj:Dynamic) -> Array<String> = obj -> {
		var cls:Class<Dynamic> = Type.getClass(obj);
		return cls != null ? Type.getInstanceFields(cls) : Reflect.fields(obj);
	};

	/** Para los modcharts de los `.luajxx`: el Manager de FunkinModchart, o `null` si todavía no hay flechas. */
	public static var modchart:(script:LuaJ) -> Dynamic = null;

	/** Una función de ease por su nombre (`quadOut`), para los modcharts. */
	public static var easeOf:(name:String) -> Dynamic = null;

	/** Lo que devuelve `chart(archivo, dificultad)` en los `.luajxx`; sin archivo es el chart de la canción. */
	public static var chartReader:(script:LuaJ, path:String, difficulty:String) -> Dynamic = null;

	/** Las funciones 3D del engine por su nombre (`make3DScene`, `make3DCube`...), para `escena3D` (haxe/escena3d.luajx). */
	public static var function3D:(name:String) -> Dynamic = null;

	/** Idioma de los mensajes de error: `'es'` o `'en'`. */
	public static var language:String = 'es';

	/** Segundos que puede tardar cada llamada a un script (0: sin límite). */
	public static var timeout:Float = 10;

	// ------------------------------------------------------------------

	public var origin(default, null):String;
	public var code(default, null):String;

	/** Suma de `SYNTAX`, `X` y `COMPAT`: sale de la extensión del archivo. */
	public var dialect(default, null):Int;

	public var active:Bool = true;

	/** Lo que devolvió el script con `return`. */
	public var returnValue:Dynamic = null;

	/** Objetos que tienen campos que el script usa directo (el PlayState, por ejemplo). Los primeros van primero. */
	public var contexts:Array<Void->Dynamic> = [];

	/** Otros nombres para esos campos: `bf` es `boyfriend`. */
	public var shortcuts:Map<String, String> = new Map();

	static var scripts:IntMap<LuaJ> = new IntMap();
	static var nextScriptId:Int = 0;
	static var callbacksReady:Bool = false;

	var state:LuaJState;
	var current:LuaJState;
	var scriptId:Int = 0;
	var closed:Bool = false;
	var pendingClose:Bool = false;
	var depth:Int = 0;

	var objects:IntMap<Dynamic> = new IntMap();
	var objectIds:LuaJMap<Int> = new LuaJMap();
	var owners:IntMap<Dynamic> = new IntMap(); // función que salió de un campo -> su objeto
	var nextObjectId:Int = 0;
	var newObjects:Int = 0;
	var luaValues:IntMap<Dynamic> = new IntMap(); // referencia -> función o LuaJTable
	var luaRefs:LuaJMap<Int> = new LuaJMap();
	var constructors:LuaJMap<Dynamic> = new LuaJMap();
	var shadowed:Map<String, Bool> = new Map();
	var handlers:Map<String, Bool> = new Map(); // eventos que tienen funciones de on()
	var tableFunctions:LuaJMap<Bool> = new LuaJMap();

	/** Las listas, los mapas y los objetos anónimos pasan como tablas. */
	var tables:Bool = false;

	var runRef:Int = -1;
	var updateRef:Int = -1;
	var signalRef:Int = -1;
	var resetRef:Int = -1;
	var translateRef:Int = -1;
	var fireRef:Int = -1;

	/**
	 * @param origin  El archivo: aparece en los mensajes de error y dice qué sintaxis usa
	 * @param code    El código (se puede dar después, con `runCode`)
	 * @param dialect Para no usar el de la extensión
	 */
	public function new(origin:String, ?code:String, ?dialect:Int)
	{
		this.origin = origin;
		this.code = code;

		if (!callbacksReady)
		{
			callbacksReady = true;
			#if cpp
			untyped __cpp__('luaj_setcallbacks((luaj_Dispatch)&::luaj::LuaJ_obj::nativeDispatch, (luaj_Release)&::luaj::LuaJ_obj::nativeRelease)');
			#else
			LuaJNative.setCallbacks();
			#end
		}
		if (dialect == null)
		{
			dialect = LuaJNative.dialectOf(origin);
			if (dialect < 0)
				dialect = SYNTAX | COMPAT;
		}
		this.dialect = dialect;

		scriptId = ++nextScriptId;
		state = LuaJNative.newState(scriptId, dialect);
		if (LuaJNative.isNull(state))
			throw 'LuaJ: no se pudo crear la VM';
		current = state;
		scripts.set(scriptId, this);
		LuaJNative.timeout(state, timeout);
		openPrelude();
		if (origin != null && origin.toLowerCase().endsWith('.luajxx'))
			openModchart();
	}

	/** El archivo es de LuaJ? (`.luaj`, `.luajx`...; `.lua` no cuenta) */
	public static function isLuaJ(file:String):Bool
	{
		if (file == null)
			return false;
		var name:String = file.toLowerCase();
		for (extension in EXTENSIONS)
			if (name.endsWith(extension)) return true;
		return false;
	}

	/** Suma de `SYNTAX`, `X` y `COMPAT` que le toca a un archivo (-1 si no es de LuaJ ni `.lua`). */
	public static function dialectOf(file:String):Int
		return LuaJNative.dialectOf(file);

	public static function version():String
		return LuaJNative.version();

	function openPrelude():Void
	{
		var L:LuaJState = state;
		if (LuaJNative.loadPrelude(L) != 0)
			throw 'LuaJ: ' + popError(L, 0);
		var functions:Array<Dynamic> = [
			(text:String) -> onPrint(this, text),
			(message:String) -> error(message),
			(name:String) -> globalValue(name),
			(name:String) -> isGameField(name),
			(name:String) -> warnShadow(name),
			(name:String) -> findModule(name),
			(path:String) -> fileReader(path),
			(path:String) -> otherModule == null ? null : otherModule(this, path),
			(name:String) -> importType(name),
			(obj:Dynamic, name:String) -> hasField(obj, name),
			(name:String, some:Bool) -> some ? handlers.set(name, true) : handlers.remove(name),
			tableFunction(() -> knownNames())
		];
		LuaJNative.checkStack(L, functions.length + 8);
		for (f in functions)
			push(L, f);
		if (LuaJNative.pcall(L, functions.length, 6) != 0)
			throw 'LuaJ: ' + popError(L, 0);
		runRef = LuaJNative.ref(L, 1);
		updateRef = LuaJNative.ref(L, 2);
		signalRef = LuaJNative.ref(L, 3);
		resetRef = LuaJNative.ref(L, 4);
		translateRef = LuaJNative.ref(L, 5);
		fireRef = LuaJNative.ref(L, 6);
		LuaJNative.setTop(L, 0);
		if (language != 'es')
			setLanguage(language);
	}

	/** Lo de los `.luajxx` (haxe/modchart.luajx). */
	function openModchart():Void
	{
		var L:LuaJState = state;
		LuaJNative.checkStack(L, 8);
		if (LuaJNative.load(L, '=modchart', LuaJBuild.text('haxe/modchart.luajx'), 'tx') != 0)
			throw 'LuaJ: ' + popError(L, 0);
		push(L, () -> modchart == null ? null : modchart(this));
		push(L, (name:String) -> easeOf == null ? null : easeOf(name));
		push(L, tableFunction((?path:String, ?difficulty:String) -> chartReader == null ? null : chartReader(this, path, difficulty)));
		if (LuaJNative.pcall(L, 3, 0) != 0)
			throw 'LuaJ: ' + popError(L, 0);
		LuaJNative.setTop(L, 0);
	}

	/** Lo que se carga la primera vez que un script lo usa (haxe/escena3d.luajx). */
	static final NAMES_3D:Array<String> = ['escena3D', 'scene3D', 'girar3D', 'turn3D'];

	var opened3D:Bool = false;

	function open3D():Void
	{
		opened3D = true;
		var L:LuaJState = current;
		var top:Int = LuaJNative.getTop(L);
		LuaJNative.checkStack(L, 8);
		if (LuaJNative.load(L, '=escena3d', LuaJBuild.text('haxe/escena3d.luajx'), 'tx') != 0)
			throw 'LuaJ: ' + popError(L, top);
		push(L, function(name:String):Dynamic {
			var found:Dynamic = function3D == null ? null : function3D(name);
			return found != null ? tableFunction(found) : null;
		});
		push(L, (name:String) -> importType(name));
		push(L, (name:String) -> easeOf == null ? null : easeOf(name));
		push(L, (name:String) -> findGlobal(name));
		if (LuaJNative.pcall(L, 4, 0) != 0)
			throw 'LuaJ: ' + popError(L, top);
		LuaJNative.setTop(L, top);
	}

	function setLanguage(value:String):Void
	{
		var L:LuaJState = state;
		LuaJNative.getGlobal(L, 'LuaJ');
		LuaJNative.pushText(L, value);
		LuaJNative.rawSetField(L, -2, 'language');
		LuaJNative.setTop(L, 0);
	}

	// ------------------------------------------------------------------
	// Usar el script
	// ------------------------------------------------------------------

	/** Ejecuta el código del script. `false` si falló (el error ya se avisó). */
	public function execute():Bool
		return runCode(code, '@' + origin);

	/** Ejecuta código en el script. Lo que devuelve queda en `returnValue`. */
	public function runCode(source:String, ?chunkname:String, ?mode:String):Bool
	{
		if (closed || !active || source == null)
			return false;
		var L:LuaJState = current;
		var top:Int = LuaJNative.getTop(L);
		LuaJNative.checkStack(L, 8);
		LuaJNative.getRef(L, runRef);
		if (LuaJNative.load(L, chunkname == null ? '=código' : chunkname, source, mode == null ? '' : mode) != 0)
		{
			error(translate(popError(L, top)));
			return false;
		}
		return invoke(L, top, 1, value -> returnValue = value);
	}

	/** El script tiene esa función? */
	public function exists(name:String):Bool
	{
		if (closed || !active)
			return false;
		if (handlers.exists(name))
			return true;
		var L:LuaJState = current;
		var type:Int = LuaJNative.getGlobal(L, name);
		LuaJNative.setTop(L, -2);
		return type == TFUNCTION;
	}

	/** Llama a una función del script. `null` si no existe, si falló o si no devolvió nada. */
	public function call(name:String, ?args:Array<Dynamic>):Dynamic
	{
		if (closed || !active)
			return null;
		var L:LuaJState = current;
		var top:Int = LuaJNative.getTop(L);
		LuaJNative.checkStack(L, 8);
		LuaJNative.getRef(L, runRef);
		var result:Dynamic = null;
		if (LuaJNative.getGlobal(L, name) == TFUNCTION)
			invoke(L, top, pushArgs(L, args) + 1, value -> result = value);
		else
			LuaJNative.setTop(L, top);
		if (handlers.exists(name) && !closed) // las de on()
		{
			LuaJNative.checkStack(L, 8);
			LuaJNative.getRef(L, fireRef);
			LuaJNative.pushText(L, name);
			if (protectedCall(L, top, pushArgs(L, args) + 1, 1) && result == null)
				result = toHaxe(L, -1);
			finish(L, top);
		}
		return result;
	}

	/** Pone una variable global. */
	public function set(name:String, value:Dynamic):Void
	{
		if (closed)
			return;
		var L:LuaJState = current;
		LuaJNative.checkStack(L, 8);
		push(L, value);
		LuaJNative.setGlobal(L, name);
	}

	/** Lee una variable global del script. */
	public function get(name:String):Dynamic
	{
		if (closed)
			return null;
		var L:LuaJState = current;
		LuaJNative.checkStack(L, 8);
		LuaJNative.getGlobal(L, name);
		var value:Dynamic = toHaxe(L, -1);
		LuaJNative.setTop(L, -2);
		return value;
	}

	/** Hay que llamarla en cada cuadro: mueve `esperar()`, `cada()`, `despues()`... */
	public function update(elapsed:Float):Void
	{
		if (closed || !active)
			return;
		var L:LuaJState = current;
		LuaJNative.checkStack(L, 4);
		var top:Int = LuaJNative.getTop(L);
		LuaJNative.getRef(L, updateRef);
		LuaJNative.pushNumber(L, elapsed);
		protectedCall(L, top, 1, 0);
		finish(L, top);
	}

	/** Avisa que pasó algo: `signal('beat', curBeat)` sigue los `esperarBeat()` y `hastaBeat()`. */
	public function signal(name:String, ?value:Dynamic):Void
	{
		if (closed || !active)
			return;
		var L:LuaJState = current;
		LuaJNative.checkStack(L, 8);
		var top:Int = LuaJNative.getTop(L);
		LuaJNative.getRef(L, signalRef);
		LuaJNative.pushText(L, name);
		push(L, value);
		protectedCall(L, top, 2, 0);
		finish(L, top);
	}

	/** Olvida todas las tareas que estaban esperando. */
	public function resetTasks():Void
	{
		if (closed)
			return;
		var L:LuaJState = current;
		var top:Int = LuaJNative.getTop(L);
		LuaJNative.getRef(L, resetRef);
		protectedCall(L, top, 0, 0);
		finish(L, top);
	}

	public function destroy():Void
	{
		if (closed)
			return;
		active = false;
		if (depth > 0) // se cerró desde adentro: se cierra al volver
		{
			pendingClose = true;
			return;
		}
		close();
	}

	/** Se cerró (ya no se puede usar). */
	public var destroyed(get, never):Bool;

	inline function get_destroyed():Bool
		return closed || pendingClose;

	/** Avisa un error del script. */
	public function error(message:String):Void
		onError(this, message);

	public function warning(message:String):Void
		onWarning(this, message);

	// ------------------------------------------------------------------
	// Lo que puede cambiar una clase que la extienda
	// ------------------------------------------------------------------

	/**
	 * Busca una variable que el script no tiene. Lo normal es buscarla en `contexts` y después una clase
	 * con ese nombre. Con `fixed(valor)` el script la recuerda (para lo que no cambia, como una función).
	 */
	function findGlobal(name:String):Dynamic
	{
		var value:Dynamic = contextValue(name);
		return value != null ? value : classValue(name);
	}

	/** Un campo de alguno de los `contexts` (`bf`, `health`...). */
	function contextValue(name:String):Dynamic
	{
		var field:String = shortcuts.exists(name) ? shortcuts.get(name) : name;
		for (context in contexts)
		{
			var obj:Dynamic = context();
			if (obj != null && hasContextField(obj, field))
				return bound(obj, readField(obj, field));
		}
		return null;
	}

	/** Una clase por su nombre (`FlxSprite`). */
	function classValue(name:String):Dynamic
	{
		var cls:Dynamic = isClassName(name) ? importer(name) : null;
		return cls != null ? fixed(cls) : null;
	}

	/** En JavaScript un método que se guarda pierde su objeto. */
	static inline function bound(obj:Dynamic, value:Dynamic):Dynamic
	{
		#if js
		if (Reflect.isFunction(value))
			return Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic return Reflect.callMethod(obj, value, args));
		#end
		return value;
	}

	/** Nombres de las funciones del engine, para los "¿quisiste decir...?" de los errores. */
	function knownNames():Array<String>
		return [];

	/** Lo que devuelve esta función llega al script como tablas (las listas, los mapas y los objetos anónimos). */
	function tableFunction(fn:Dynamic):Dynamic
	{
		tableFunctions.set(fn, true);
		return fn;
	}

	var isFixed:Bool = false;

	function fixed(value:Dynamic):Dynamic
	{
		isFixed = true;
		return value;
	}

	function globalValue(name:String):Dynamic
	{
		isFixed = false;
		if (!opened3D && NAMES_3D.contains(name))
		{
			open3D();
			return new LuaJValues([get(name), false]);
		}
		var value:Dynamic = findGlobal(name);
		return new LuaJValues([value, isFixed]);
	}

	/** Es un campo de alguno de los `contexts`? */
	function isGameField(name:String):Bool
	{
		for (context in contexts)
		{
			var obj:Dynamic = context();
			if (obj != null && hasContextField(obj, name))
				return true;
		}
		return false;
	}

	/** El script puso una variable con el nombre de un campo del juego (que no cambia). */
	function warnShadow(name:String):Void
	{
		if (shadowed.exists(name))
			return;
		shadowed.set(name, true);
		warning(language == 'es' ? '"$name" quedó como variable del script. Para cambiar la del juego se usa game.$name'
			: '"$name" is now a variable of the script. Use game.$name to change the one of the game');
	}

	/** El archivo de `require(name)`. */
	function findModule(name:String):String
	{
		if (name == null || name.length == 0)
			return null;
		var names:Array<String> = [name];
		var last:String = name.substr(name.lastIndexOf('/') + 1);
		if (last.indexOf('.') <= 0)
		{
			names = [for (extension in ['.luajx', '.luaj', '.luajxx', '.lua', '.luau', '.luauc', '.tss']) name + extension];
			// como en Lua: require('carpeta.archivo')
			if (name.indexOf('/') < 0 && name.indexOf('.') > 0)
				for (extension in ['.luajx', '.luaj', '.lua']) names.push(name.replace('.', '/') + extension);
			names.push(name);
		}
		else if (name.indexOf('/') < 0)
			for (extension in ['.luajx', '.luaj', '.lua', '.luau']) names.push(name.replace('.', '/') + extension);
		for (file in names)
		{
			var found:String = fileFinder(this, file);
			if (found != null)
				return found;
		}
		return null;
	}

	function importType(name:String):Dynamic
	{
		return name == null ? null : importer(name);
	}

	// ------------------------------------------------------------------
	// Llamadas
	// ------------------------------------------------------------------

	/** La pila tiene `run`, la función y sus valores. */
	function invoke(L:LuaJState, top:Int, count:Int, result:Dynamic->Void):Bool
	{
		var ok:Bool = protectedCall(L, top, count, -1);
		if (ok)
		{
			// true, resultados... o false, error, corrutina
			if (LuaJNative.toBoolean(L, top + 1))
			{
				if (LuaJNative.getTop(L) > top + 1)
					result(toHaxe(L, top + 2));
			}
			else
			{
				ok = false;
				if (!closed)
					error(textOf(toHaxe(L, top + 2)));
			}
		}
		finish(L, top);
		return ok;
	}

	function protectedCall(L:LuaJState, top:Int, nargs:Int, nresults:Int):Bool
	{
		if (depth == 0)
			LuaJNative.newCall(L); // el tiempo máximo se cuenta desde acá
		depth++;
		var status:Int = LuaJNative.pcall(L, nargs, nresults);
		depth--;
		if (status == 0)
			return true;
		var message:String = popError(L, top);
		if (!closed)
			error(translate(message));
		return false;
	}

	function finish(L:LuaJState, top:Int):Void
	{
		if (!closed)
			LuaJNative.setTop(L, top);
		if (depth > 0)
			return;
		if (pendingClose)
			close();
		else if (!closed && newObjects >= COLLECT_EVERY)
			collectGarbage();
	}

	/**
	 * Lua no sabe cuánta memoria de Haxe sostiene cada objeto, así que cada tantos objetos nuevos se
	 * suelta todo lo que el script ya no usa.
	 */
	static inline var COLLECT_EVERY:Int = 8192;

	public function collectGarbage():Void
	{
		if (closed)
			return;
		newObjects = 0;
		LuaJNative.collect(state);
	}

	/** Memoria que usa el script, en KB. */
	public function memoryKB():Int
		return closed ? 0 : LuaJNative.memoryKB(state);

	function popError(L:LuaJState, top:Int):String
	{
		var message:String = textOf(toHaxe(L, -1));
		LuaJNative.setTop(L, top);
		return message;
	}

	/** Un mensaje de la VM en el idioma elegido. */
	public function translate(message:String):String
	{
		if (closed || translateRef < 0)
			return message;
		var L:LuaJState = current;
		var top:Int = LuaJNative.getTop(L);
		LuaJNative.checkStack(L, 4);
		LuaJNative.getRef(L, translateRef);
		LuaJNative.pushText(L, message);
		if (LuaJNative.pcall(L, 1, 1) == 0)
		{
			var text:String = LuaJNative.toText(L, -1);
			if (text != null)
				message = text;
		}
		LuaJNative.setTop(L, top);
		return message;
	}

	function pushArgs(L:LuaJState, args:Array<Dynamic>):Int
	{
		if (args == null)
			return 0;
		LuaJNative.checkStack(L, args.length + 4);
		for (arg in args)
			push(L, arg);
		return args.length;
	}

	function close():Void
	{
		if (closed)
			return;
		closed = true;
		pendingClose = false;
		LuaJNative.close(state);
		scripts.remove(scriptId);
		objects = new IntMap();
		objectIds = new LuaJMap();
		owners = new IntMap();
		luaValues = new IntMap();
		luaRefs = new LuaJMap();
		constructors = new LuaJMap();
		tableFunctions = new LuaJMap();
		handlers = new Map();
		contexts = [];
	}

	/** Llama a un valor del script que se guardó en Haxe (el `onComplete` de un tween, una señal...). */
	@:allow(luaj.LuaJTable)
	function callRef(ref:Int, args:Array<Dynamic>):Dynamic
	{
		if (closed || !active)
			return null;
		var L:LuaJState = current;
		var top:Int = LuaJNative.getTop(L);
		LuaJNative.checkStack(L, 8);
		LuaJNative.getRef(L, runRef);
		LuaJNative.getRef(L, ref);
		var result:Dynamic = null;
		invoke(L, top, pushArgs(L, args) + 1, value -> result = value);
		return result;
	}

	// ------------------------------------------------------------------
	// Haxe -> Lua
	// ------------------------------------------------------------------

	function push(L:LuaJState, value:Dynamic):Void
		pushValue(L, value, 0);

	function pushValue(L:LuaJState, value:Dynamic, level:Int):Void
	{
		switch (Type.typeof(value))
		{
			case TNull:
				LuaJNative.pushNil(L);
			case TBool:
				LuaJNative.pushBoolean(L, value);
			case TInt:
				LuaJNative.pushInteger(L, value);
			case TFloat:
				LuaJNative.pushNumber(L, value);
			case TFunction:
				pushFunction(L, value, null);
			case TClass(c) if (c == String):
				LuaJNative.pushText(L, value);
			default:
				if (Std.isOfType(value, LuaJTable))
				{
					var table:LuaJTable = value;
					if (table.script == this)
						LuaJNative.getRef(L, table.ref);
					else
						pushObject(L, value);
				}
				else if (!tables || level > 16 || !pushTable(L, value, level))
					pushObject(L, value);
		}
	}

	/** Una lista, un mapa o un objeto anónimo como tabla. `false` si no es ninguno de esos. */
	function pushTable(L:LuaJState, value:Dynamic, level:Int):Bool
	{
		if (Std.isOfType(value, Array))
		{
			var list:Dynamic = value; // Dynamic: convertir un Array<Int> a Array<Dynamic> en C++ hace una copia
			var length:Int = list.length;
			LuaJNative.checkStack(L, 4);
			LuaJNative.newTable(L, length, 0);
			for (i in 0...length)
			{
				pushValue(L, list[i], level + 1);
				LuaJNative.rawSetI(L, -2, i + 1);
			}
			return true;
		}
		if (Std.isOfType(value, IMap))
		{
			var map:IMap<Dynamic, Dynamic> = value;
			LuaJNative.checkStack(L, 4);
			LuaJNative.newTable(L, 0, 0);
			var keys:Iterator<Dynamic> = map.keys();
			while (keys.hasNext())
			{
				var key:Dynamic = keys.next(); // Dynamic: si no, hxcpp pasa las claves de texto a Int
				pushValue(L, map.get(key), level + 1);
				if (Std.isOfType(key, Int))
					LuaJNative.rawSetI(L, -2, key);
				else
					LuaJNative.rawSetField(L, -2, Std.string(key));
			}
			return true;
		}
		if (Type.typeof(value) == TObject && !isType(value))
		{
			LuaJNative.checkStack(L, 4);
			LuaJNative.newTable(L, 0, 0);
			for (field in Reflect.fields(value))
			{
				pushValue(L, Reflect.field(value, field), level + 1);
				LuaJNative.rawSetField(L, -2, field);
			}
			return true;
		}
		return false;
	}

	function pushObject(L:LuaJState, value:Dynamic):Void
	{
		var id:Null<Int> = objectIds.get(value);
		if (id != null && LuaJNative.pushCached(L, id))
			return;
		LuaJNative.pushObject(L, register(value));
	}

	/** `owner` es el objeto del que salió la función. */
	function pushFunction(L:LuaJState, fn:Dynamic, owner:Dynamic):Void
	{
		var ref:Null<Int> = luaRefs.get(fn); // una función de este script que volvió
		if (ref != null)
		{
			LuaJNative.getRef(L, ref);
			return;
		}
		var id:Null<Int> = objectIds.get(fn);
		if (id != null && LuaJNative.pushCached(L, id))
			return;
		id = register(fn);
		if (owner != null)
			owners.set(id, owner);
		LuaJNative.pushFunction(L, id);
	}

	function register(value:Dynamic):Int
	{
		do
		{
			nextObjectId++;
			if (nextObjectId > 0x7FFFFFF0)
				nextObjectId = 1;
		}
		while (objects.exists(nextObjectId));
		objects.set(nextObjectId, value);
		objectIds.set(value, nextObjectId);
		newObjects++;
		return nextObjectId;
	}

	function release(id:Int):Void
	{
		if (!objects.exists(id))
			return;
		var value:Dynamic = objects.get(id);
		objects.remove(id);
		owners.remove(id);
		if (value != null && objectIds.get(value) == id)
			objectIds.remove(value);
	}

	// ------------------------------------------------------------------
	// Lua -> Haxe
	// ------------------------------------------------------------------

	function toHaxe(L:LuaJState, idx:Int, level:Int = 0):Dynamic
	{
		switch (LuaJNative.type(L, idx))
		{
			case TBOOLEAN:
				return LuaJNative.toBoolean(L, idx);
			case TINTEGER | TNUMBER:
				return numberToHaxe(LuaJNative.toNumber(L, idx));
			case TSTRING:
				return LuaJNative.toText(L, idx);
			case TTABLE:
				return level > 32 ? null : tableToHaxe(L, LuaJNative.absIndex(L, idx), level + 1);
			case TFUNCTION:
				var id:Int = LuaJNative.functionId(L, idx);
				return id >= 0 ? objects.get(id) : luaFunction(L, idx);
			case TOBJECT:
				return objects.get(LuaJNative.objectId(L, idx));
			default:
				return null;
		}
	}

	/** Los números enteros pasan como `Int` (0xFFFF0000 queda como el color, igual que en el Lua de Psych). */
	static function numberToHaxe(n:Float):Dynamic
	{
		if (n == Math.ffloor(n))
		{
			if (n >= -2147483648.0 && n <= 2147483647.0)
				return Std.int(n);
			if (n > 2147483647.0 && n <= 4294967295.0)
				return Std.int(n - 4294967296.0);
		}
		return n;
	}

	/** `{1, 2, 3}` -> `Array`, `{x = 1}` -> objeto anónimo, `{}` -> `Array` vacío. */
	function tableToHaxe(L:LuaJState, idx:Int, level:Int):Dynamic
	{
		LuaJNative.checkStack(L, 8);

		// un objeto de una clase del script: si tiene adentro uno de Haxe es ese; si no, vuelve tal cual
		if (LuaJNative.getMetaField(L, idx, '__class') != TNIL)
		{
			LuaJNative.setTop(L, -2);
			var native:Dynamic = LuaJNative.rawGetField(L, idx, '__obj') == TOBJECT ? toHaxe(L, -1) : null;
			LuaJNative.setTop(L, -2);
			return native != null ? native : luaTable(L, idx);
		}

		var length:Int = LuaJNative.rawLen(L, idx);
		var count:Int = 0;
		var isArray:Bool = true;
		LuaJNative.pushNil(L);
		while (LuaJNative.next(L, idx))
		{
			count++;
			if (isArray)
			{
				if (LuaJNative.type(L, -2) != TINTEGER)
					isArray = false;
				else
				{
					var key:Float = LuaJNative.toNumber(L, -2);
					if (key < 1 || key > length)
						isArray = false;
				}
			}
			LuaJNative.setTop(L, -2);
		}

		if (isArray && count == length)
		{
			var list:Array<Dynamic> = [];
			for (i in 1...length + 1)
			{
				LuaJNative.rawGetI(L, idx, i);
				list.push(toHaxe(L, -1, level));
				LuaJNative.setTop(L, -2);
			}
			return list;
		}

		var object:Dynamic = {};
		LuaJNative.pushNil(L);
		while (LuaJNative.next(L, idx))
		{
			var key:Dynamic = toHaxe(L, -2, level);
			Reflect.setField(object, Std.string(key), toHaxe(L, -1, level));
			LuaJNative.setTop(L, -2);
		}
		return object;
	}

	function luaFunction(L:LuaJState, idx:Int):Dynamic
	{
		var ref:Int = LuaJNative.ref(L, idx);
		var fn:Dynamic = luaValues.get(ref);
		if (fn == null)
		{
			var script:LuaJ = this;
			fn = Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic return script.callRef(ref, args));
			luaValues.set(ref, fn);
			luaRefs.set(fn, ref);
		}
		return fn;
	}

	function luaTable(L:LuaJState, idx:Int):LuaJTable
	{
		var ref:Int = LuaJNative.ref(L, idx);
		var table:LuaJTable = luaValues.get(ref);
		if (table == null)
		{
			table = new LuaJTable(this, ref);
			luaValues.set(ref, table);
		}
		return table;
	}

	function collectArgs(L:LuaJState, from:Int, to:Int):Array<Dynamic>
	{
		var args:Array<Dynamic> = [];
		var i:Int = from;
		while (i <= to)
		{
			args.push(toHaxe(L, i));
			i++;
		}
		return args;
	}

	// ------------------------------------------------------------------
	// El script le pide algo a Haxe (los números son los LUAJ_K de luaj_haxe.h)
	// ------------------------------------------------------------------

	@:keep @:noCompletion @:allow(luaj.LuaJNative)
	static function nativeDispatch(L:LuaJState, kind:Int, id:Int):Int
	{
		var script:LuaJ = scripts.get(LuaJNative.scriptId(L));
		if (script == null || script.closed)
		{
			LuaJNative.pushText(L, 'el script ya está cerrado');
			return -1;
		}
		return script.dispatch(L, kind, id);
	}

	@:keep @:noCompletion @:allow(luaj.LuaJNative)
	static function nativeRelease(L:LuaJState, id:Int):Void
	{
		var script:LuaJ = scripts.get(LuaJNative.scriptId(L));
		if (script != null)
			script.release(id);
	}

	function dispatch(L:LuaJState, kind:Int, id:Int):Int
	{
		var previous:LuaJState = current;
		current = L;
		depth++;
		var result:Int = -1;
		try
		{
			result = handle(L, kind, id);
		}
		catch (e:Dynamic)
		{
			result = -1;
			LuaJNative.checkStack(L, 2);
			LuaJNative.pushText(L, errorText(e));
		}
		depth--;
		current = previous;
		return result;
	}

	function handle(L:LuaJState, kind:Int, id:Int):Int
	{
		switch (kind)
		{
			case 0: // función(...), Clase(...)
				return callObject(L, id);

			case 1: // objeto[clave]
				var target:Dynamic = objectOf(id);
				var value:Dynamic = getField(target, toHaxe(L, 2));
				if (value != null && Reflect.isFunction(value))
					pushFunction(L, value, isType(target) ? null : target);
				else
					push(L, value);
				return 1;

			case 2: // objeto[clave] = valor
				setField(objectOf(id), toHaxe(L, 2), toHaxe(L, 3));
				return 0;

			case 3: // objeto:metodo(...)
				var top:Int = LuaJNative.getTop(L);
				var name:String = LuaJNative.toText(L, top);
				return pushResult(L, callMethod(objectOf(id), name, collectArgs(L, 2, top - 1)));

			case 4:
				LuaJNative.pushText(L, textOf(objectOf(id)));
				return 1;

			case 5:
				LuaJNative.pushInteger(L, lengthOf(objectOf(id)));
				return 1;

			case 6:
				var a:Dynamic = toHaxe(L, 1);
				var b:Dynamic = toHaxe(L, 2);
				LuaJNative.pushBoolean(L, a == b || (Reflect.isEnumValue(a) && Reflect.isEnumValue(b) && Type.enumEq(a, b)));
				return 1;

			case 7: // for ... in objeto
				var iterator:LuaJIterator = LuaJIterator.of(objectOf(id));
				if (iterator == null)
					throw language == 'es' ? 'no se puede recorrer con for ${describe(objectOf(id))}' : 'cannot iterate over ${describe(objectOf(id))}';
				pushObject(L, iterator);
				return 1;

			case 8:
				LuaJNative.pushText(L, textOf(toHaxe(L, 1)) + textOf(toHaxe(L, 2)));
				return 1;
		}
		throw 'LuaJ: operación desconocida $kind';
	}

	function callObject(L:LuaJState, id:Int):Int
	{
		var target:Dynamic = objectOf(id);
		if (Std.isOfType(target, LuaJIterator)) // un paso de un for
		{
			var iterator:LuaJIterator = target;
			if (!iterator.advance())
			{
				LuaJNative.pushNil(L);
				return 1;
			}
			push(L, iterator.key);
			push(L, iterator.value);
			return 2;
		}
		var args:Array<Dynamic> = collectArgs(L, 1, LuaJNative.getTop(L));
		if (isType(target))
			return pushResult(L, create(target, args));
		if (!Reflect.isFunction(target))
			throw language == 'es' ? '${describe(target)} no se puede llamar como una función' : 'attempt to call ${describe(target)}';
		var owner:Dynamic = owners.get(id);
		if (owner != null && args.length > 0 && args[0] == owner) // objeto.metodo(objeto, ...)
			args.shift();
		var result:Dynamic = Reflect.callMethod(owner, target, args);
		if (!tableFunctions.exists(target))
			return pushResult(L, result);
		var previous:Bool = tables;
		tables = true;
		var count:Int = pushResult(L, result);
		tables = previous;
		return count;
	}

	function pushResult(L:LuaJState, value:Dynamic):Int
	{
		if (Std.isOfType(value, LuaJValues))
		{
			var values:Array<Dynamic> = (value : LuaJValues).list;
			LuaJNative.checkStack(L, values.length + 4);
			for (v in values)
				push(L, v);
			return values.length;
		}
		push(L, value);
		return 1;
	}

	function objectOf(id:Int):Dynamic
	{
		if (!objects.exists(id))
			throw 'LuaJ: objeto perdido ($id)';
		return objects.get(id);
	}

	// ------------------------------------------------------------------
	// Campos y métodos
	// ------------------------------------------------------------------

	function getField(target:Dynamic, key:Dynamic):Dynamic
	{
		if (key == null)
			return null;
		if (Std.isOfType(key, Float))
		{
			if (Std.isOfType(target, Array))
			{
				var list:Dynamic = target;
				var index:Int = Std.int(key) - 1;
				return (index >= 0 && index < list.length) ? list[index] : null;
			}
			if (Std.isOfType(target, IMap))
				return (target : IMap<Dynamic, Dynamic>).get(key);
		}

		var name:String = Std.string(key);
		if (Std.isOfType(target, IMap))
		{
			var map:IMap<Dynamic, Dynamic> = target;
			if (MAP_METHODS.contains(name))
				return Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic return callMapMethod(map, name, args));
			return map.get(key);
		}
		if (isType(target))
		{
			if (name == 'new')
				return constructorOf(target);
			if (isEnum(target))
				return enumField(target, name);
		}
		if (Std.isOfType(target, LuaJTable))
			return (target : LuaJTable).get(name);
		return readField(target, name);
	}

	/** `FlxTextBorderStyle.OUTLINE`, o una función si el valor lleva parámetros. */
	static function enumField(type:Enum<Dynamic>, name:String):Dynamic
	{
		if (Type.getEnumConstructs(type).indexOf(name) < 0)
			return null;
		try
		{
			return Type.createEnum(type, name);
		}
		catch (e:Dynamic)
			return Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic return Type.createEnum(type, name, args));
	}

	function setField(target:Dynamic, key:Dynamic, value:Dynamic):Void
	{
		if (key == null)
			throw 'index is nil';
		if (Std.isOfType(key, Float) && Std.isOfType(target, Array))
		{
			var list:Dynamic = target;
			var length:Int = list.length;
			var index:Int = Std.int(key) - 1;
			if (index < 0 || index > length)
				throw language == 'es' ? 'la posición $key no está en la lista (tiene $length)' : 'index $key out of range (length is $length)';
			list[index] = value;
			return;
		}
		if (Std.isOfType(target, IMap))
		{
			(target : IMap<Dynamic, Dynamic>).set(key, value);
			return;
		}
		var name:String = Std.string(key);
		if (Std.isOfType(target, LuaJTable))
		{
			(target : LuaJTable).set(name, value);
			return;
		}
		try
		{
			writeField(target, name, value);
		}
		catch (e:Dynamic)
		{
			var what:String = describe(target);
			throw language == 'es' ? 'no se puede cambiar "$name" en $what (${errorText(e)})' : 'cannot set "$name" in $what (${errorText(e)})';
		}
	}

	function callMethod(target:Dynamic, name:String, args:Array<Dynamic>):Dynamic
	{
		if (Std.isOfType(target, IMap) && MAP_METHODS.contains(name)) // los Map no se pueden usar con Reflect en C++
			return callMapMethod(target, name, args);
		if (isType(target) && name == 'new')
			return create(target, args);
		var fn:Dynamic = getField(target, name);
		if (fn == null || !Reflect.isFunction(fn))
			throw language == 'es' ? 'el método "$name" no existe en ${describe(target)}' : 'method "$name" does not exist in ${describe(target)}';
		return Reflect.callMethod(target, fn, args);
	}

	function create(cls:Dynamic, args:Array<Dynamic>):Dynamic
	{
		if (isEnum(cls))
			throw language == 'es' ? '${describe(cls)} no se puede crear' : 'cannot create ${describe(cls)}';
		return createObject(cls, args);
	}

	function constructorOf(cls:Dynamic):Dynamic
	{
		var fn:Dynamic = constructors.get(cls);
		if (fn == null)
		{
			fn = Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic return create(cls, args));
			constructors.set(cls, fn);
		}
		return fn;
	}

	static var fieldCache:Map<String, Map<String, Bool>> = new Map();

	/** El objeto tiene ese campo? */
	static function hasContextField(obj:Dynamic, name:String):Bool
	{
		var cls:Class<Dynamic> = Type.getClass(obj);
		if (cls == null)
			return Reflect.hasField(obj, name);
		var className:String = Type.getClassName(cls);
		var names:Map<String, Bool> = fieldCache.get(className);
		if (names == null)
		{
			names = new Map();
			for (field in fieldsOf(obj))
				names.set(field, true);
			fieldCache.set(className, names);
		}
		// un campo que solo tiene get (get, never) aparece como get_nombre
		return names.exists(name) || names.exists('get_' + name) || Reflect.hasField(obj, name);
	}

	function hasField(obj:Dynamic, name:String):Bool
		return obj != null && name != null && !isType(obj) && hasContextField(obj, name);

	static function isClassName(name:String):Bool
	{
		var c:Int = name.fastCodeAt(0);
		return (c >= 'A'.code && c <= 'Z'.code) || name.indexOf('.') > 0;
	}

	public static function resolveType(name:String):Dynamic
	{
		if (name == null)
			return null;
		var type:Dynamic = Type.resolveClass(name);
		return type != null ? type : Type.resolveEnum(name);
	}

	static var MAP_METHODS:Array<String> = ['get', 'set', 'exists', 'remove', 'keys', 'values', 'iterator', 'copy', 'toString', 'clear'];

	static function callMapMethod(map:IMap<Dynamic, Dynamic>, name:String, args:Array<Dynamic>):Dynamic
	{
		switch (name)
		{
			case 'get':
				return map.get(args[0]);
			case 'set':
				map.set(args[0], args[1]);
				return null;
			case 'exists':
				return map.exists(args[0]);
			case 'remove':
				return map.remove(args[0]);
			case 'keys':
				return [for (k in map.keys()) k];
			case 'values' | 'iterator':
				return [for (v in map) v];
			case 'copy':
				return map.copy();
			case 'clear':
				map.clear();
				return null;
			default:
				return map.toString();
		}
	}

	static function isType(value:Dynamic):Bool
		return value != null && (Std.isOfType(value, Class) || Std.isOfType(value, Enum));

	static function isEnum(value:Dynamic):Bool
	{
		if (value == null || !Std.isOfType(value, Enum))
			return false;
		#if cpp // en hxcpp una clase también "es" un Enum
		var type:Class<Dynamic> = value;
		return untyped type.__IsEnum();
		#else
		return true;
		#end
	}

	static function lengthOf(value:Dynamic):Int
	{
		if (Std.isOfType(value, Array))
		{
			var list:Dynamic = value;
			return list.length;
		}
		if (Std.isOfType(value, IMap))
		{
			var count:Int = 0;
			for (k in (value : IMap<Dynamic, Dynamic>).keys())
				count++;
			return count;
		}
		var length:Dynamic = readField(value, 'length');
		return Std.isOfType(length, Int) ? length : 0;
	}

	static function describe(value:Dynamic):String
	{
		if (value == null)
			return 'nil';
		if (isEnum(value))
			return Type.getEnumName(value);
		if (Std.isOfType(value, Class))
			return Type.getClassName(value);
		var cls:Class<Dynamic> = Type.getClass(value);
		if (cls != null)
			return Type.getClassName(cls);
		return language == 'es' ? 'un objeto' : 'an object';
	}

	static function textOf(value:Dynamic):String
	{
		if (value == null)
			return 'nil';
		if (isType(value))
			return describe(value);
		return Std.string(value);
	}

	static function errorText(e:Dynamic):String
	{
		if (Std.isOfType(e, haxe.Exception))
			return (e : haxe.Exception).message;
		return Std.string(e);
	}
}
