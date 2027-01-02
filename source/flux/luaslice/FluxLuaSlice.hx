package flux.luaslice;

#if FLUX_LUASLICE
import flixel.FlxBasic;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.FlxState;
import flixel.sound.FlxSound;
import flixel.text.FlxText;
import flixel.tweens.FlxTween;
import flixel.util.FlxTimer;
import flux.vslice.api.ScriptEvent;
import flux.vslice.modules.FluxVSliceModules;
import flux.vslice.modules.VSliceAdapter;
import llua.Lua;
import llua.LuaL;
import llua.State;

using StringTools;

/** Un script de LuaSlice cargado (`.lua` con sus propias variables o `.luag` compartido). */
class FluxLuaSliceScript
{
	public var path(default, null):String;
	public var mod(default, null):String;
	public var global(default, null):Bool;

	/** La tabla de variables del script (`.lua`), en el registro de Lua; -1 en los `.luag`. */
	public var env:Int = -1;

	/** Las funciones del script (onCreate, onBeatHit...): nombre -> referencia de Lua. */
	public var hooks(default, null):Map<String, Int> = new Map<String, Int>();

	public var disabled(default, null):Map<String, Bool> = new Map<String, Bool>();
	public var priority:Int = 0;
	public var order(default, null):Int;
	public var stopped:Bool = false;

	public function new(path:String, mod:String, global:Bool, order:Int)
	{
		this.path = path;
		this.mod = mod;
		this.global = global;
		this.order = order;
	}

	/** "MiMod/scripts/algo.lua" para los mensajes. */
	public var name(get, never):String;

	function get_name():String
	{
		var p:String = path.replace('\\', '/');
		var mods:String = Paths.mods();
		return p.startsWith(mods) ? p.substr(mods.length) : p;
	}
}

/**
 * Los scripts de Lua de los mods de LuaSlice (el fork de V-Slice con Lua de Fla-man-Max:
 * github.com/Fla-man-Max/LuaSlice), con su API, como su LuaScriptManager:
 *
 *  - Un estado de Lua (LuaJIT) por pantalla: la canción (PlayState) o un menú.
 *  - `.lua`: cada script tiene sus variables (las globales se leen por detrás);
 *    `.luag`: comparten las variables globales.
 *  - Las funciones del script (onCreate, onUpdate, onBeatHit, onNoteHit...) se anotan al
 *    cargarlo y se llaman en orden de prioridad (script.setPriority). Si una falla, se
 *    avisa y esa función de ese script no se vuelve a llamar.
 *  - Los eventos de V-Slice (los mismos que reciben los módulos .hxc) llegan como tablas
 *    (onEvent, onNoteHit(event)...) y se pueden cancelar con cancelEvent().
 *
 * La API (debugPrint, setProperty, sprite.create, tween.to, save.get, options.page...) está
 * en FluxLuaSliceApi y FluxLuaSlicePrelude.
 */
class FluxLuaSlice
{
	/** Las funciones de un script de LuaSlice (LuaHookCatalog). */
	public static final HOOKS:Array<String> = [
		'onCreate', 'onReload', 'onUpdate', 'onStepHit', 'onBeatHit', 'onSectionHit', 'onDestroy', 'onEvent', 'onCustom', 'onCreateEvent',
		'onStateCreate', 'onDestroyEvent', 'onAdded', 'onUpdateEvent', 'onCountdownStart', 'onCountdownStep', 'onCountdownEnd', 'onSongStart',
		'onSongEnd', 'onPause', 'onResume', 'onGameOver', 'onNoteIncoming', 'onNoteHit', 'onNoteMiss', 'onNoteHoldDrop', 'onGhostMiss',
		'onNoteGhostMiss', 'onSongEvent', 'onSongLoaded', 'onSongRetry', 'onKeyDown', 'onKeyUp', 'onStateChangeBegin', 'onStateChangeEnd',
		'onSubStateOpenBegin', 'onSubStateOpenEnd', 'onSubStateCloseBegin', 'onSubStateCloseEnd', 'onFocusGained', 'onFocusLost',
		'onDialogueStart', 'onDialogueLine', 'onDialogueCompleteLine', 'onDialogueSkip', 'onDialogueEnd', 'onTweenCompleted', 'onTimerCompleted',
		'onLuaMenuChange', 'onLuaMenuAccept', 'onLuaMenuCancel', 'onLuaMainMenuAccept', 'onPauseMenuCreate', 'onLuaPauseMenuAccept',
		'onLuaOptionChanged', 'onFreeplayCreate', 'onFreeplayUpdate', 'onFreeplayClose', 'onStoryCreate', 'onStoryUpdate', 'onStoryClose',
		'onResultsCreate', 'onResultsUpdate', 'onResultsClose'
	];

	/** Los que están vivos (para psychlua.CallbackHandler). */
	public static var instances(default, null):Array<FluxLuaSlice> = [];

	/** El de la canción que se está jugando (null fuera de PlayState). */
	public static var gameplay(default, null):FluxLuaSlice = null;

	public var lua(default, null):State = null;

	/**
	 * El hilo de Lua que está llamando a Haxe ahora: una coroutine (task.run) o el principal.
	 * Las funciones de los scripts se llaman en ese hilo.
	 */
	var running:State = null;

	var L(get, never):State;

	inline function get_L():State
		return running != null ? running : lua;

	/** Para reconocer las coroutines de este estado (el registro es el mismo). */
	var id:Int = 0;

	static var nextId:Int = 1;

	/** Dónde agrega sus sprites (la canción o el menú). */
	public var owner(default, null):FlxState;

	/** 'gameplay', 'menu', 'options', 'freeplay', 'story' o 'state'. */
	public var kind(default, null):String;

	public var scripts(default, null):Array<FluxLuaSliceScript> = [];
	public var callbacks(default, null):Map<String, Array<Dynamic>->Dynamic> = new Map<String, Array<Dynamic>->Dynamic>();

	/** El script que está corriendo ahora (getCurrentLuaScriptPath, script.stop...). */
	public var current(default, null):FluxLuaSliceScript = null;

	/** El evento de V-Slice que se está mandando (cancelEvent, getEventField...). */
	public var currentEvent(default, null):ScriptEvent = null;

	// lo que crearon los scripts (se borra al recargar o al salir)
	public var sprites(default, null):Map<String, FlxSprite> = new Map<String, FlxSprite>();
	public var texts(default, null):Map<String, FlxText> = new Map<String, FlxText>();
	public var objects(default, null):Map<String, Dynamic> = new Map<String, Dynamic>();
	public var sounds(default, null):Map<String, FlxSound> = new Map<String, FlxSound>();
	public var tweens(default, null):Map<String, FlxTween> = new Map<String, FlxTween>();
	public var timers(default, null):Map<String, FlxTimer> = new Map<String, FlxTimer>();
	public var shaders(default, null):Map<String, Dynamic> = new Map<String, Dynamic>();

	/** Las páginas de opciones que armaron los scripts de esta pantalla. */
	public var optionPages(default, null):Array<FluxLuaSliceOptions.LuaSliceOptionPage> = [];

	public var destroyed(default, null):Bool = false;

	/** Lo que agregaron los scripts a la pantalla, en orden (para acomodarlos por zIndex). */
	var added:Array<FlxBasic> = [];

	var globalDisabled:Map<String, Bool> = new Map<String, Bool>();

	/** Las funciones que tienen ayudantes de Lua (song.atBeat -> onBeatHit, timer.after -> onTimerCompleted...). */
	var helpers:Map<String, Bool> = new Map<String, Bool>();

	var ordered:Array<FluxLuaSliceScript> = null;
	var depth:Int = 0;
	var traceback:Int = -1;
	var warned:Map<String, Bool> = new Map<String, Bool>();

	public function new(owner:FlxState, kind:String)
	{
		this.owner = owner;
		this.kind = kind;
		instances.push(this);
		open();
	}

	/** Un estado de Lua nuevo con la API y los ayudantes de LuaSlice. */
	function open():Void
	{
		lua = LuaL.newstate();
		LuaL.openlibs(lua);
		flux.safety.FluxSafeLua.apply(lua);
		id = nextId++;
		Lua.pushinteger(lua, id);
		Lua.setfield(lua, Lua.LUA_REGISTRYINDEX, '__fluxLuaSlice');
		callbacks = new Map<String, Array<Dynamic>->Dynamic>();
		globalDisabled = new Map<String, Bool>();
		helpers = new Map<String, Bool>();
		add('__fluxHelperAdded', function(a) {
			if (a.length > 0 && a[0] != null)
				helpers.set(Std.string(a[0]), true);
			return null;
		});
		FluxLuaSliceApi.register(this);
		run(FluxLuaSlicePrelude.SOURCE, 'LuaSlice');
		Lua.getglobal(lua, '__fluxTraceback');
		traceback = Lua.type(lua, -1) == Lua.LUA_TFUNCTION ? LuaL.ref(lua, Lua.LUA_REGISTRYINDEX) : -1;
		if (traceback < 0)
			Lua.pop(lua, 1);
		setPackagePath();
	}

	/** El de este estado de Lua (null si no es de LuaSlice). */
	public static function ofState(l:State):FluxLuaSlice
	{
		if (instances.length == 0)
			return null;
		for (manager in instances)
			if (manager.lua == l)
				return manager;
		// una coroutine (task.run) de uno de nuestros estados
		Lua.getfield(l, Lua.LUA_REGISTRYINDEX, '__fluxLuaSlice');
		var found:Int = Lua.type(l, -1) == Lua.LUA_TNUMBER ? Std.int(Lua.tonumber(l, -1)) : -1;
		Lua.pop(l, 1);
		if (found > 0)
			for (manager in instances)
				if (manager.id == found && manager.lua != null)
					return manager;
		return null;
	}

	/** Si hay scripts de LuaSlice que reciben los eventos de V-Slice. */
	public static function hasScripts():Bool
	{
		for (manager in instances)
			if (manager.scripts.length > 0 && !manager.destroyed)
				return true;
		return false;
	}

	/** Manda un evento de V-Slice a todos (los timed: onBeatHit... llegan aparte). */
	public static function dispatchEvent(event:ScriptEvent):Void
	{
		if (event == null)
			return;
		for (manager in instances.copy())
		{
			if (!event.shouldPropagate)
				return;
			if (manager.owner == null || manager.owner == FlxG.state)
				manager.callEvent(event);
		}
	}

	// ----- Funciones de Lua -----

	/** Agrega una función que los scripts pueden llamar. `fn` recibe la lista de argumentos. */
	public function add(name:String, fn:Array<Dynamic>->Dynamic):Void
	{
		if (lua == null)
			return;
		callbacks.set(name, fn);
		Lua.add_callback_function(lua, name);
	}

	/** Lua llamó a una de nuestras funciones (desde psychlua.CallbackHandler). */
	public function handleCallback(l:State, name:String):Int
	{
		var fn:Array<Dynamic>->Dynamic = callbacks.get(name);
		if (fn == null)
			return 0;
		var args:Array<Dynamic> = [for (i in 0...Lua.gettop(l)) readValue(l, i + 1)];
		var result:Dynamic = null;
		var failure:String = null;
		var previous:State = running;
		running = l;
		try
		{
			result = fn(args);
		}
		catch (e:Dynamic)
		{
			failure = errorText(e);
		}
		running = previous;
		if (failure != null)
		{
			// luaL_error usa el texto como formato: un "%s" suelto lo haría crashear
			LuaL.error(l, '$name: $failure'.split('%').join('%%'));
			return 0;
		}
		if (result == null)
			return 0;
		pushValue(l, result);
		return 1;
	}

	// ----- Scripts -----

	/** Carga un script (true si corrió bien). `mod`: el mod del archivo, para buscar sus imágenes. */
	public function load(path:String, ?mod:String):Bool
	{
		if (lua == null || destroyed || path == null)
			return false;
		for (script in scripts)
			if (script.path == path)
				return true;
		if (!sys.FileSystem.exists(path) || sys.FileSystem.isDirectory(path))
		{
			report(null, path, 'load', 'no existe');
			return false;
		}
		var global:Bool = path.toLowerCase().endsWith('.luag');
		var script:FluxLuaSliceScript = new FluxLuaSliceScript(path, mod, global, scripts.length);
		var previousRunning:State = running;
		running = null; // se carga en el hilo principal
		var top:Int = Lua.gettop(lua);
		updateGlobals();

		// .luag: qué funciones globales había antes, para saber cuáles define este script
		var snapshot:Int = global ? snapshotHooks() : -1;
		if (!global)
			script.env = newEnvironment();

		var failure:String = null;
		if (LuaL.loadfile(lua, path) != Lua.LUA_OK)
			failure = popError();
		else
		{
			if (!global)
			{
				Lua.rawgeti(lua, Lua.LUA_REGISTRYINDEX, script.env);
				Lua.lua_setfenv(lua, -2);
			}
			var previous:FluxLuaSliceScript = current;
			var previousMod:String = FluxVSliceModules.swapCurrentMod(mod);
			current = script;
			depth++;
			var status:Int = protectedCall(0);
			depth--;
			current = previous;
			FluxVSliceModules.swapCurrentMod(previousMod);
			if (status != Lua.LUA_OK)
				failure = popError();
		}

		if (failure != null)
		{
			report(script, script.name, 'load', failure);
			if (snapshot >= 0)
			{
				restoreHooks(snapshot); // como LuaSlice: un .luag roto no deja funciones a medias
				LuaL.unref(lua, Lua.LUA_REGISTRYINDEX, snapshot);
			}
			if (script.env >= 0)
				LuaL.unref(lua, Lua.LUA_REGISTRYINDEX, script.env);
			Lua.settop(lua, top);
			running = previousRunning;
			return false;
		}

		if (global)
			captureGlobalHooks(script, snapshot);
		else
			captureEnvHooks(script);
		if (snapshot >= 0)
			LuaL.unref(lua, Lua.LUA_REGISTRYINDEX, snapshot);
		Lua.settop(lua, top);
		running = previousRunning;
		scripts.push(script);
		ordered = null;
		trace('[LuaSlice] ${script.name} (${global ? 'global' : 'aislado'}): ${[for (name in script.hooks.keys()) name].join(', ')}');
		return true;
	}

	/** Una tabla de variables que lee las globales por detrás (como LuaSlice). */
	function newEnvironment():Int
	{
		Lua.newtable(lua);
		Lua.newtable(lua);
		Lua.pushvalue(lua, Lua.LUA_GLOBALSINDEX);
		Lua.setfield(lua, -2, '__index');
		Lua.setmetatable(lua, -2);
		return LuaL.ref(lua, Lua.LUA_REGISTRYINDEX);
	}

	function snapshotHooks():Int
	{
		Lua.createtable(lua, 0, HOOKS.length);
		for (name in HOOKS)
		{
			Lua.getglobal(lua, name);
			Lua.setfield(lua, -2, name);
		}
		return LuaL.ref(lua, Lua.LUA_REGISTRYINDEX);
	}

	function restoreHooks(snapshot:Int):Void
	{
		Lua.rawgeti(lua, Lua.LUA_REGISTRYINDEX, snapshot);
		for (name in HOOKS)
		{
			Lua.getfield(lua, -1, name);
			Lua.setglobal(lua, name);
		}
		Lua.pop(lua, 1);
	}

	function captureEnvHooks(script:FluxLuaSliceScript):Void
	{
		Lua.rawgeti(lua, Lua.LUA_REGISTRYINDEX, script.env);
		for (name in HOOKS)
		{
			Lua.pushstring(lua, name);
			Lua.rawget(lua, -2);
			if (Lua.type(lua, -1) == Lua.LUA_TFUNCTION)
				script.hooks.set(name, LuaL.ref(lua, Lua.LUA_REGISTRYINDEX));
			else
				Lua.pop(lua, 1);
		}
		Lua.pop(lua, 1);
	}

	/** Las funciones globales que este `.luag` definió (o cambió) al cargarse. */
	function captureGlobalHooks(script:FluxLuaSliceScript, snapshot:Int):Void
	{
		for (name in HOOKS)
		{
			Lua.getglobal(lua, name);
			if (Lua.type(lua, -1) != Lua.LUA_TFUNCTION)
			{
				Lua.pop(lua, 1);
				continue;
			}
			var changed:Bool = true;
			if (snapshot >= 0)
			{
				Lua.rawgeti(lua, Lua.LUA_REGISTRYINDEX, snapshot);
				Lua.getfield(lua, -1, name);
				changed = Lua.rawequal(lua, -1, -3) == 0;
				Lua.pop(lua, 2);
			}
			if (changed)
				script.hooks.set(name, LuaL.ref(lua, Lua.LUA_REGISTRYINDEX));
			else
				Lua.pop(lua, 1);
		}
	}

	/** Los scripts por prioridad (más alta primero) y después en el orden en que se cargaron. */
	function sortedScripts():Array<FluxLuaSliceScript>
	{
		if (ordered == null)
		{
			ordered = scripts.copy();
			haxe.ds.ArraySort.sort(ordered, function(a, b) return a.priority != b.priority ? b.priority - a.priority : a.order - b.order);
		}
		return ordered;
	}

	public function setPriority(script:FluxLuaSliceScript, priority:Int):Void
	{
		if (script == null)
			return;
		script.priority = priority;
		ordered = null;
	}

	// ----- Llamadas -----

	/** Si algún script (o una función global) tiene esa función. */
	public function hasHook(name:String):Bool
	{
		if (lua == null || destroyed)
			return false;
		for (script in scripts)
			if (!script.stopped && script.hooks.exists(name) && !script.disabled.exists(name))
				return true;
		if (helpers.exists(name))
			return true;
		if (globalDisabled.exists(name))
			return false;
		Lua.getglobal(L, name);
		var found:Bool = Lua.type(L, -1) == Lua.LUA_TFUNCTION;
		Lua.pop(L, 1);
		return found;
	}

	/** Llama a una función de todos los scripts (como LuaScriptManager.callHook). */
	public function callHook(name:String, ?args:Array<Dynamic>):Void
	{
		if (lua == null || destroyed || scripts.length == 0)
			return;
		if (args == null)
			args = [];
		if (name == 'onUpdate')
			callGlobal('__luaTaskUpdate', [args.length > 0 ? args[0] : FlxG.elapsed]);
		if (!hasHook(name))
			return;
		updateGlobals();

		var list:Array<FluxLuaSliceScript> = sortedScripts();
		var captured:Int = 0;
		for (script in list)
		{
			if (!script.global || script.stopped || !script.hooks.exists(name))
				continue;
			captured++;
			callRef(script, name, script.hooks.get(name), args);
			if (stopped())
				return;
		}
		// sin un .luag que la tenga: la función global
		if (captured == 0 && !globalDisabled.exists(name))
		{
			Lua.getglobal(L, name);
			if (Lua.type(L, -1) == Lua.LUA_TFUNCTION)
				callTop(null, name, args);
			else
				Lua.pop(L, 1);
			if (stopped())
				return;
		}
		// los ayudantes: song.atBeat, event.on, timer.after, el onComplete de tween.to...
		if (helpers.exists(name))
		{
			Lua.getglobal(L, '__fluxRunHelpers');
			if (Lua.type(L, -1) == Lua.LUA_TFUNCTION)
			{
				Lua.pushstring(L, name);
				for (arg in args)
					pushValue(L, arg);
				depth++;
				var status:Int = protectedCall(args.length + 1);
				depth--;
				if (status != Lua.LUA_OK)
					report(null, 'LuaSlice', name, popError());
				if (depth == 0 && destroyed)
				{
					close();
					return;
				}
			}
			else
				Lua.pop(L, 1);
			if (stopped())
				return;
		}
		for (script in list)
		{
			if (script.global || script.stopped || !script.hooks.exists(name))
				continue;
			callRef(script, name, script.hooks.get(name), args);
			if (stopped())
				return;
		}
	}

	inline function stopped():Bool
		return destroyed || lua == null || (currentEvent != null && !currentEvent.shouldPropagate);

	function callRef(script:FluxLuaSliceScript, name:String, ref:Int, args:Array<Dynamic>):Void
	{
		if (script.disabled.exists(name))
			return;
		Lua.rawgeti(L, Lua.LUA_REGISTRYINDEX, ref);
		callTop(script, name, args);
	}

	/** Llama a la función que está arriba de la pila. */
	function callTop(script:FluxLuaSliceScript, name:String, args:Array<Dynamic>):Void
	{
		for (arg in args)
			pushValue(L, arg);
		var previous:FluxLuaSliceScript = current;
		var previousMod:String = FluxVSliceModules.swapCurrentMod(script != null ? script.mod : null);
		current = script;
		depth++;
		var status:Int = protectedCall(args.length);
		depth--;
		current = previous;
		FluxVSliceModules.swapCurrentMod(previousMod);
		if (status != Lua.LUA_OK)
		{
			var message:String = popError();
			if (script != null)
				script.disabled.set(name, true);
			else
				globalDisabled.set(name, true);
			report(script, script != null ? script.name : 'global', name + ' (no se vuelve a llamar)', message);
		}
		if (depth == 0 && destroyed)
			close();
	}

	/** pcall con el traceback de Lua en el mensaje de error. La función y sus argumentos están arriba. */
	function protectedCall(nargs:Int):Int
	{
		if (traceback < 0)
			return Lua.pcall(L, nargs, 0, 0);
		var base:Int = Lua.gettop(L) - nargs;
		Lua.rawgeti(L, Lua.LUA_REGISTRYINDEX, traceback);
		Lua.insert(L, base);
		var status:Int = Lua.pcall(L, nargs, 0, base);
		Lua.remove(L, base);
		return status;
	}

	/** Llama a una función de Lua que no es de los scripts (task.update, los helpers). */
	public function callGlobal(name:String, args:Array<Dynamic>):Void
	{
		if (lua == null || destroyed)
			return;
		Lua.getglobal(L, name);
		if (Lua.type(L, -1) != Lua.LUA_TFUNCTION)
		{
			Lua.pop(L, 1);
			return;
		}
		for (arg in args)
			pushValue(L, arg);
		depth++;
		var status:Int = protectedCall(args.length);
		depth--;
		if (status != Lua.LUA_OK)
			report(null, 'LuaSlice', name, popError());
		if (depth == 0 && destroyed)
			close();
	}

	// ----- Eventos de V-Slice -----

	/**
	 * Un evento de V-Slice como tabla: onEvent(tipo, datos) y su función (onNoteHit(event),
	 * onSongStart()...). Los de tiempo (beat, step, foco) llegan aparte con sus números.
	 */
	public function callEvent(event:ScriptEvent):Void
	{
		if (lua == null || destroyed || scripts.length == 0 || event == null)
			return;
		// UPDATE llega cada cuadro: solo si alguien lo quiere (onUpdate(elapsed) llega aparte)
		if (event.type == 'UPDATE' && !hasHook('onEvent') && !hasHook('onUpdateEvent'))
			return;
		var previous:ScriptEvent = currentEvent;
		currentEvent = event;
		var payload:Dynamic = payloadOf(event);
		callHook('onEvent', [event.type, payload]);
		if (event.shouldPropagate && !destroyed)
		{
			Reflect.setField(payload, 'eventCanceled', event.eventCanceled);
			switch (event.type)
			{
				case 'CREATE':
					callHook('onCreateEvent', [payload]);
				case 'STATE_CREATE':
					callHook('onStateCreate', [payload]);
				case 'DESTROY':
					callHook('onDestroyEvent', [payload]);
				case 'ADDED':
					callHook('onAdded', [payload]);
				case 'UPDATE':
					callHook('onUpdateEvent', [payload]);
				case 'COUNTDOWN_START':
					callHook('onCountdownStart', []);
				case 'COUNTDOWN_STEP':
					callHook('onCountdownStep', [Reflect.field(payload, 'step'), payload]);
				case 'COUNTDOWN_END':
					callHook('onCountdownEnd', []);
				case 'SONG_START':
					callHook('onSongStart', []);
				case 'SONG_END':
					callHook('onSongEnd', []);
				case 'PAUSE':
					callHook('onPause', [payload]);
				case 'RESUME':
					callHook('onResume', [payload]);
				case 'GAME_OVER':
					callHook('onGameOver', []);
				case 'NOTE_INCOMING':
					callHook('onNoteIncoming', [payload]);
				case 'NOTE_HIT':
					callHook('onNoteHit', [payload]);
				case 'NOTE_MISS':
					callHook('onNoteMiss', [payload]);
				case 'NOTE_HOLD_DROP':
					callHook('onNoteHoldDrop', [payload]);
				case 'NOTE_GHOST_MISS':
					callHook('onGhostMiss', [payload]);
					callHook('onNoteGhostMiss', [payload]);
				case 'SONG_EVENT':
					callHook('onSongEvent', [payload]);
				case 'SONG_LOADED':
					callHook('onSongLoaded', [payload]);
				case 'SONG_RETRY':
					callHook('onSongRetry', [payload]);
				case 'KEY_DOWN':
					callHook('onKeyDown', [payload]);
				case 'KEY_UP':
					callHook('onKeyUp', [payload]);
				case 'STATE_CHANGE_BEGIN':
					callHook('onStateChangeBegin', [payload]);
				case 'STATE_CHANGE_END':
					callHook('onStateChangeEnd', [payload]);
				case 'SUBSTATE_OPEN_BEGIN':
					callHook('onSubStateOpenBegin', [payload]);
				case 'SUBSTATE_OPEN_END':
					callHook('onSubStateOpenEnd', [payload]);
				case 'SUBSTATE_CLOSE_BEGIN':
					callHook('onSubStateCloseBegin', [payload]);
				case 'SUBSTATE_CLOSE_END':
					callHook('onSubStateCloseEnd', [payload]);
				default:
			}
		}
		currentEvent = previous;
	}

	/** Los datos del evento como tabla de Lua (copias, no los objetos del juego). */
	public static function payloadOf(event:ScriptEvent):Dynamic
	{
		var payload:Dynamic = {type: event.type, cancelable: event.cancelable, eventCanceled: event.eventCanceled};
		var fields:Array<String> = [];
		try
		{
			fields = Reflect.fields(event);
		}
		catch (e:Dynamic) {}
		for (field in fields)
		{
			if (field == 'type' || field == 'cancelable' || field == 'eventCanceled' || field == 'shouldPropagate')
				continue;
			var value:Dynamic = null;
			try
			{
				value = Reflect.getProperty(event, field);
			}
			catch (e:Dynamic) {}
			if (field == 'note' && value != null)
				Reflect.setField(payload, 'note', noteOf(value));
			else if (field == 'holdNote' && value != null)
				Reflect.setField(payload, 'holdNote', holdOf(value));
			else if (field == 'eventData' && value != null)
				Reflect.setField(payload, 'eventData', {
					eventKind: Std.string(Reflect.getProperty(value, 'eventKind')),
					value: valueText(Reflect.getProperty(value, 'value')),
					time: Reflect.getProperty(value, 'time')
				});
			else
				Reflect.setField(payload, field, plain(value));
		}
		return payload;
	}

	/** Como en LuaSlice: strumTime, direction, noteData y kind (los tres últimos como texto). */
	static function noteOf(note:Dynamic):Dynamic
	{
		var direction:Dynamic = VSliceAdapter.getField(note, 'direction');
		var kind:Dynamic = VSliceAdapter.getField(note, 'kind');
		if (direction == VSliceAdapter.UNHANDLED)
			direction = Reflect.getProperty(note, 'direction');
		if (kind == VSliceAdapter.UNHANDLED)
			kind = Reflect.getProperty(note, 'kind');
		var lane:Dynamic = Std.isOfType(note, objects.Note) ? (cast note : objects.Note).noteData : Reflect.getProperty(note, 'noteData');
		return {
			strumTime: Reflect.getProperty(note, 'strumTime'),
			direction: direction != null ? Std.string(direction) : null,
			noteData: lane != null ? Std.string(lane) : null,
			kind: (kind != null && Std.string(kind).length > 0) ? Std.string(kind) : null
		};
	}

	/** La nota larga de NOTE_HOLD_DROP (como en LuaSlice). */
	static function holdOf(hold:Dynamic):Dynamic
	{
		if (!Std.isOfType(hold, objects.Note))
			return plain(hold);
		var note:objects.Note = cast hold;
		var data = new flux.vslice.modules.VSliceProxies.VSNoteData(note);
		return {
			strumTime: note.strumTime,
			direction: note.noteData,
			sustainLength: note.sustainLength,
			fullSustainLength: note.sustainLength,
			noteData: {
				time: data.time,
				data: data.data,
				length: data.length,
				kind: (data.kind != null && data.kind.length > 0) ? data.kind : null
			},
			hitNote: note.wasGoodHit,
			missedNote: note.tooLate
		};
	}

	static function valueText(value:Dynamic):String
	{
		if (value == null)
			return 'null';
		if (Std.isOfType(value, String))
			return value;
		try
		{
			return haxe.Json.stringify(value);
		}
		catch (e:Dynamic)
		{
			return Std.string(value);
		}
	}

	/** Solo datos: números, textos, listas y tablas (los objetos del juego quedan en nil). */
	public static function plain(value:Dynamic, depth:Int = 0):Dynamic
	{
		if (value == null || depth > 16)
			return null;
		if (Std.isOfType(value, String) || Std.isOfType(value, Bool) || Std.isOfType(value, Int) || Std.isOfType(value, Float))
			return value;
		if (Std.isOfType(value, Array))
			return [for (item in (value : Array<Dynamic>)) plain(item, depth + 1)];
		if (Std.isOfType(value, haxe.ds.StringMap))
		{
			var result:Dynamic = {};
			var map:haxe.ds.StringMap<Dynamic> = cast value;
			for (key in map.keys())
				Reflect.setField(result, key, plain(map.get(key), depth + 1));
			return result;
		}
		if (Type.typeof(value) != TObject || Std.isOfType(value, Class) || Std.isOfType(value, Enum))
			return null;
		var result:Dynamic = {};
		for (field in Reflect.fields(value))
			Reflect.setField(result, field, plain(Reflect.field(value, field), depth + 1));
		return result;
	}

	// ----- Variables globales -----

	function updateGlobals():Void
	{
		var game:states.PlayState = FluxLuaSliceApi.game(this);
		setGlobal('luaSupportVersion', '1.0');
		setGlobal('luaScriptCount', scripts.length);
		var globals:Int = 0;
		for (script in scripts)
			if (script.global)
				globals++;
		setGlobal('luaGlobalScriptCount', globals);
		setGlobal('luaIsolatedScriptCount', scripts.length - globals);
		var song:String = states.PlayState.SONG != null ? states.PlayState.SONG.song : '';
		setGlobal('songName', game != null ? song : '');
		setGlobal('songId', game != null ? Paths.formatToSongPath(song) : '');
		setGlobal('difficultyName', game != null ? FluxLuaSliceApi.difficultyId() : '');
		setGlobal('variationName', game != null ? FluxLuaSliceApi.variationId() : '');
		setGlobal('stageId', game != null ? states.PlayState.curStage : '');
		setGlobal('curBeat', FluxLuaSliceApi.beatNow(this));
		setGlobal('curStep', FluxLuaSliceApi.stepNow(this));
		setGlobal('songPosition', backend.Conductor.songPosition);
		setGlobal('health', game != null ? game.health : 0);
		setGlobal('score', game != null ? game.songScore : 0);
		setGlobal('combo', game != null ? game.combo : 0);
		setGlobal('botPlay', game != null && game.cpuControlled);
		setGlobal('practice', game != null && game.practiceMode);
	}

	public function setGlobal(name:String, value:Dynamic):Void
	{
		if (lua == null)
			return;
		pushValue(L, value);
		Lua.setglobal(L, name);
	}

	// ----- Objetos de los scripts en la pantalla -----

	/** Agrega algo a la pantalla, ordenado por su zIndex entre lo que agregaron los scripts. */
	public function addToState(object:FlxBasic):Void
	{
		if (object == null || owner == null)
			return;
		if (!added.contains(object))
			added.push(object);
		refresh();
	}

	public function removeFromState(object:FlxBasic):Void
	{
		if (object == null)
			return;
		added.remove(object);
		if (owner != null && owner.members != null && owner.members.indexOf(object) >= 0)
			owner.remove(object, true);
	}

	/**
	 * El zIndex de V-Slice: lo de zIndex negativo va detrás de todo el escenario y lo demás
	 * delante (como en LuaSlice, donde los sprites de Lua están fuera del escenario).
	 */
	public function refresh():Void
	{
		if (owner == null || owner.members == null)
			return;
		var list:Array<FlxBasic> = [for (object in added) if (object != null && object.exists) object];
		added = list.copy();
		for (object in list)
			if (owner.members.indexOf(object) >= 0)
				owner.remove(object, true);
		haxe.ds.ArraySort.sort(list, function(a, b) return VSliceAdapter.getZIndex(a) - VSliceAdapter.getZIndex(b));
		var front:Int = 0;
		for (object in list)
		{
			if (VSliceAdapter.getZIndex(object) < 0)
				owner.insert(front++, object);
			else
				owner.add(object);
		}
	}

	// ----- Recargar y cerrar -----

	/** reloadLuaScripts(): onDestroy, se borra todo y se cargan los mismos scripts. */
	public function reload():Bool
	{
		if (lua == null || destroyed || scripts.length == 0)
			return false;
		var list:Array<{path:String, mod:String}> = [for (script in scripts) {path: script.path, mod: script.mod}];
		callHook('onDestroy');
		if (destroyed)
			return false;
		clearObjects();
		scripts = [];
		ordered = null;
		Lua.close(lua);
		lua = null;
		open();
		var loaded:Bool = false;
		for (entry in list)
			if (load(entry.path, entry.mod))
				loaded = true;
		if (loaded)
		{
			callHook('onCreate');
			callHook('onReload');
		}
		return loaded;
	}

	/** Borra lo que crearon los scripts (sprites, textos, sonidos, tweens, timers). */
	public function clearObjects():Void
	{
		for (tween in tweens)
			if (tween != null)
				tween.cancel();
		for (timer in timers)
			if (timer != null)
				timer.cancel();
		for (sound in sounds)
			if (sound != null)
			{
				sound.stop();
				FlxG.sound.list.remove(sound, true);
				sound.destroy();
			}
		for (object in added.copy())
			removeFromState(object);
		for (sprite in sprites)
			if (sprite != null)
				sprite.destroy();
		for (text in texts)
			if (text != null)
				text.destroy();
		tweens.clear();
		timers.clear();
		sounds.clear();
		sprites.clear();
		texts.clear();
		objects.clear();
		shaders.clear();
		added = [];
	}

	/** onDestroy y se cierra (si un script está corriendo, al terminar). */
	public function destroy():Void
	{
		if (destroyed)
			return;
		callHook('onDestroy');
		destroyed = true;
		clearObjects();
		if (gameplay == this)
			gameplay = null;
		if (depth == 0)
			close();
	}

	function close():Void
	{
		instances.remove(this);
		if (lua != null)
		{
			Lua.close(lua);
			lua = null;
		}
		scripts = [];
		ordered = null;
	}

	// ----- La canción -----

	/** Lo llama PlayState.create: los scripts de LuaSlice de la canción y su onCreate. */
	public static function startGameplay(game:states.PlayState):FluxLuaSlice
	{
		if (gameplay != null)
			gameplay.destroy();
		gameplay = null;
		var song:String = states.PlayState.SONG != null ? Paths.formatToSongPath(states.PlayState.SONG.song) : '';
		var files:Array<FluxLuaSliceMods.LuaSliceFile> = FluxLuaSliceMods.gameplayScripts(song, states.PlayState.curStage, characterIds(game));
		if (files.length == 0)
			return null;
		var manager:FluxLuaSlice = new FluxLuaSlice(game, 'gameplay');
		gameplay = manager;
		for (file in files)
			manager.load(file.path, file.mod);
		manager.callHook('onCreate');
		return manager;
	}

	static function characterIds(game:states.PlayState):Array<String>
	{
		var list:Array<String> = [];
		for (character in [game.boyfriend, game.dad, game.gf])
			if (character != null && character.curCharacter != null && !list.contains(character.curCharacter))
				list.push(character.curCharacter);
		return list;
	}

	/** Lo llama PlayState.destroy. */
	public static function endGameplay(game:states.PlayState):Void
	{
		if (gameplay != null && gameplay.owner == game)
			gameplay.destroy();
	}

	/**
	 * Los callbacks de Psych que PlayState manda a sus scripts (callOnScripts), pasados a
	 * los de LuaSlice: onUpdate(elapsed), onBeatHit(beat), onStepHit(step), onSectionHit,
	 * onFocusGained / onFocusLost. Lo demás (notas, pausa...) llega como evento de V-Slice.
	 */
	public static function psychCallback(game:states.PlayState, name:String, args:Array<Dynamic>):Void
	{
		var manager:FluxLuaSlice = gameplay;
		if (manager == null || manager.owner != game)
			return;
		switch (name)
		{
			case 'onUpdate':
				manager.callHook('onUpdate', [args != null && args.length > 0 ? args[0] : FlxG.elapsed]);
			case 'onBeatHit':
				manager.callHook('onBeatHit', [@:privateAccess game.curBeat]);
			case 'onStepHit':
				manager.callHook('onStepHit', [@:privateAccess game.curStep]);
			case 'onSectionHit':
				manager.callHook('onSectionHit', [@:privateAccess game.curSection]);
			case 'onFocus':
				manager.callHook('onFocusGained');
			case 'onFocusLost':
				manager.callHook('onFocusLost');
			default:
		}
	}

	// ----- Ayudas -----

	/** Corre código de Lua (el prelude). */
	public function run(code:String, name:String):Bool
	{
		if (lua == null)
			return false;
		var top:Int = Lua.gettop(lua);
		var status:Int = LuaL.loadbuffer(lua, code, haxe.io.Bytes.ofString(code).length, '@' + name);
		if (status == Lua.LUA_OK)
			status = Lua.pcall(lua, 0, 0, 0);
		if (status != Lua.LUA_OK)
		{
			report(null, name, 'load', popError());
			Lua.settop(lua, top);
			return false;
		}
		Lua.settop(lua, top);
		return true;
	}

	/** `require` busca en las carpetas de los mods de LuaSlice (como en LuaSlice). */
	function setPackagePath():Void
	{
		var paths:Array<String> = [];
		var folder = function(dir:String) {
			for (pattern in ['?.lua', '?.luag', '?/init.lua', '?/init.luag'])
				paths.push('$dir/$pattern');
		};
		for (root in FluxLuaSliceMods.roots())
		{
			folder(root);
			folder('$root/script');
			folder('$root/scripts');
			for (category in FluxLuaSliceMods.SCRIPT_FOLDERS)
			{
				if (category != 'luag')
				{
					paths.push('$root/scripts/$category/?.lua');
					paths.push('$root/scripts/$category/?/init.lua');
				}
				if (category != 'lua')
				{
					paths.push('$root/scripts/$category/?.luag');
					paths.push('$root/scripts/$category/?/init.luag');
				}
			}
		}
		Lua.getglobal(lua, 'package');
		if (Lua.type(lua, -1) == Lua.LUA_TTABLE)
		{
			Lua.getfield(lua, -1, 'path');
			var existing:String = Lua.type(lua, -1) == Lua.LUA_TSTRING ? Lua.tostring(lua, -1) : '';
			Lua.pop(lua, 1);
			Lua.pushstring(lua, existing + ';' + paths.join(';'));
			Lua.setfield(lua, -2, 'path');
		}
		Lua.pop(lua, 1);
	}

	/** Un aviso una sola vez por cosa (funciones que Flux todavía no tiene). */
	public function warnOnce(key:String, message:String):Void
	{
		if (warned.exists(key))
			return;
		warned.set(key, true);
		report(current, current != null ? current.name : 'LuaSlice', key, message);
	}

	public function report(script:FluxLuaSliceScript, where:String, hook:String, message:String):Void
	{
		if (message == null)
			message = 'error';
		// el traceback completo en la consola; en la pantalla solo la primera parte
		var cut:Int = message.indexOf('\nstack traceback:');
		if (cut >= 0)
		{
			trace('[LuaSlice] $where: $message');
			message = message.substr(0, cut);
		}
		FluxVSliceModules.reportError('LuaSlice $where', hook != null && hook.length > 0 ? '$hook: $message' : message);
	}

	function popError():String
	{
		var l:State = L;
		var message:String = Lua.type(l, -1) == Lua.LUA_TSTRING || Lua.type(l, -1) == Lua.LUA_TNUMBER ? Lua.tostring(l, -1) : null;
		Lua.pop(l, 1);
		return (message == null || message.length == 0) ? 'error' : message;
	}

	public static function errorText(e:Dynamic):String
	{
		if (Std.isOfType(e, haxe.Exception))
			return (e : haxe.Exception).message;
		return Std.string(e);
	}

	// ----- Valores entre Haxe y Lua -----

	/** Mete un valor en la pila de Lua (siempre uno). Lo que Lua no entiende llega como nil. */
	public static function pushValue(l:State, value:Dynamic, level:Int = 0):Void
	{
		if (value == null || level > 16 || Lua.checkstack(l, 4) == 0)
		{
			Lua.pushnil(l);
			return;
		}
		switch (Type.typeof(value))
		{
			case TBool:
				Lua.pushboolean(l, value);
			case TInt:
				Lua.pushinteger(l, value);
			case TFloat:
				Lua.pushnumber(l, value);
			case TClass(String):
				Lua.pushstring(l, value);
			case TClass(Array):
				var list:Array<Dynamic> = value;
				Lua.createtable(l, list.length, 0);
				for (i in 0...list.length)
				{
					pushValue(l, list[i], level + 1);
					Lua.rawseti(l, -2, i + 1);
				}
			case TClass(haxe.ds.StringMap) | TClass(haxe.ds.ObjectMap) | TClass(haxe.ds.IntMap):
				var map:haxe.Constraints.IMap<Dynamic, Dynamic> = value;
				Lua.createtable(l, 0, 0);
				for (key in map.keys())
				{
					Lua.pushstring(l, Std.string(key));
					pushValue(l, map.get(key), level + 1);
					Lua.rawset(l, -3);
				}
			case TObject if (!Std.isOfType(value, Class) && !Std.isOfType(value, Enum)):
				var fields:Array<String> = Reflect.fields(value);
				Lua.createtable(l, 0, fields.length);
				for (field in fields)
				{
					Lua.pushstring(l, field);
					pushValue(l, Reflect.field(value, field), level + 1);
					Lua.rawset(l, -3);
				}
			default:
				Lua.pushnil(l);
		}
	}

	/** Lee un valor de la pila sin sacarlo. Las funciones llegan como null. */
	public static function readValue(l:State, index:Int, level:Int = 0):Dynamic
	{
		if (index < 0)
			index = Lua.gettop(l) + index + 1;
		switch (Lua.type(l, index))
		{
			case Lua.LUA_TBOOLEAN:
				return Lua.toboolean(l, index);
			case Lua.LUA_TNUMBER:
				var number:Float = Lua.tonumber(l, index);
				if (Math.abs(number) < 2147483647)
				{
					var whole:Int = Std.int(number);
					if (whole == number)
						return whole;
				}
				return number;
			case Lua.LUA_TSTRING:
				return Lua.tostring(l, index);
			case Lua.LUA_TTABLE if (level <= 16 && Lua.checkstack(l, 4) != 0):
				return readTable(l, index, level);
			default:
				return null;
		}
	}

	static function readTable(l:State, index:Int, level:Int):Dynamic
	{
		var count:Int = 0;
		var isList:Bool = true;
		var maxKey:Float = 0;
		Lua.pushnil(l);
		while (Lua.next(l, index) != 0)
		{
			count++;
			if (isList)
			{
				if (Lua.type(l, -2) != Lua.LUA_TNUMBER)
					isList = false;
				else
				{
					var key:Float = Lua.tonumber(l, -2);
					if (key < 1 || key > 2147483646 || Std.int(key) != key)
						isList = false;
					else if (key > maxKey)
						maxKey = key;
				}
			}
			Lua.pop(l, 1);
		}
		if (count > 0 && isList && maxKey <= count * 2 + 16)
		{
			var list:Array<Dynamic> = [];
			Lua.pushnil(l);
			while (Lua.next(l, index) != 0)
			{
				list[Std.int(Lua.tonumber(l, -2)) - 1] = readValue(l, -1, level + 1);
				Lua.pop(l, 1);
			}
			return list;
		}
		var object:haxe.DynamicAccess<Dynamic> = {};
		if (count == 0)
			return object;
		Lua.pushnil(l);
		while (Lua.next(l, index) != 0)
		{
			switch (Lua.type(l, -2))
			{
				case Lua.LUA_TSTRING:
					object.set(Lua.tostring(l, -2), readValue(l, -1, level + 1));
				case Lua.LUA_TNUMBER:
					var key:Float = Lua.tonumber(l, -2);
					var whole:Bool = Math.abs(key) < 2147483647 && Std.int(key) == key;
					object.set(whole ? Std.string(Std.int(key)) : Std.string(key), readValue(l, -1, level + 1));
				default:
			}
			Lua.pop(l, 1);
		}
		return object;
	}
}
#end
