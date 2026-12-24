package flux.langs.gdscript;

import flux.langs.gdscript.GdAst;
import flux.langs.gdscript.GdClass;
import flux.langs.gdscript.GdLib;
import flux.langs.gdscript.GdMethods;
import flux.langs.gdscript.GdNodes;
import flux.langs.gdscript.GdTree;
import flux.langs.gdscript.GdType;
import flux.langs.gdscript.GdValues;

/** Las funciones del script que atienden un evento del juego, y su señal. */
private class GdEvent
{
	public var fns:Array<GdFunc> = [];
	public var signal:GdSignal;

	public function new(signal:GdSignal)
		this.signal = signal;
}

/**
 * GDScript para Flux: el intérprete de un archivo `.gd`. El archivo es una clase, como en Godot, y el script es un
 * objeto de esa clase.
 *
 * Los eventos del juego (onBeatHit, onUpdate...) llaman a la función con ese nombre, o con los de Godot: `_ready`,
 * `_process`, `on_beat_hit`, `_on_beat_hit`. También son señales: `beat_hit.connect(...)`, `await beat_hit`.
 */
class GdInterp implements LangEngine
{
	/** El script que está corriendo ahora. */
	public static var current:GdInterp = null;

	public var parent:Dynamic;
	public var printHandler:String->Void;
	public var errorHandler:String->Void;
	public var warningHandler:String->Void;

	/** Cuánta pila de C++ pueden usar las funciones una adentro de otra antes de cortar con un error. */
	public static inline var MAX_STACK:Float = 384 * 1024;

	/** Sin poder medir la pila (fuera de C++): cuántas llamadas una adentro de otra. */
	public static inline var MAX_DEPTH:Int = #if js 400 #else 100 #end;

	/** Cuántos segundos puede tardar un bucle antes de pensar que no termina. */
	public static var loopLimit:Float = 10;

	/** El objeto del script */
	public var main(default, null):GdInstance = null;

	public var tree(default, null):GdTree;
	public var disposed(default, null):Bool = false;

	/** queue_free() del script: el que lo tiene lo cierra */
	public var closeRequested:Bool = false;

	/** El script del engine que lo usa */
	public var owner:Dynamic = null;

	/** Las clases con class_name que se cargaron */
	var globals:Map<String, GdClass> = new Map();

	/** Los archivos ya cargados */
	var scripts:Map<String, GdClass> = new Map();

	/** Lo que pone el juego (game, FlxG, las funciones de Psych...) */
	var cells:Map<String, GdCell> = new Map();

	var events:Map<String, GdEvent> = new Map();

	/** Los que esperan a un beat: until_beat(32) */
	var waits:Array<{name:String, value:Float, signal:GdSignal}> = [];

	var mainFile:String = 'script.gd';
	var depth:Int = 0;
	var stackBase:Float = 0;
	var startTime:Float = 0;
	var loopCount:Int = 0;

	public function new()
	{
		GdLib.install();
		tree = new GdTree(this);
	}

	// ---------- LangEngine ----------

	public function run(code:String, origin:String):Dynamic
	{
		var saved:GdInterp = current;
		current = this;
		if (origin != null)
			mainFile = origin;
		var result:Dynamic = null;
		try
		{
			if (main == null)
			{
				var def:GdClassDef = GdParser.parseAny(code);
				var loose:Bool = isLoose(def);
				main = new GdInstance(compile(loose ? GdParser.parseFile('') : def, mainFile));
				main.node.inTree = true;
				setUp(main, []);
				if (loose)
					result = GdOps.toHaxe(runMore(def));
			}
			else
				result = GdOps.toHaxe(runMore(GdParser.parseAny(code)));
		}
		catch (e:Dynamic)
		{
			current = saved;
			throw Std.isOfType(e, LangError) ? (cast e : LangError).withFile(mainFile) : new LangError(LangError.text(e), 0, mainFile);
		}
		current = saved;
		return result;
	}

	/** Más código para el script que ya está andando (runGDScript de Lua): lo de antes se mantiene. */
	function runMore(def:GdClassDef):Dynamic
	{
		var cls:GdClass = GdCompiler.declare(this, def, mainFile, null);
		if (def.parent == null && def.parentPath == null)
			cls.parent = main.cls;
		GdCompiler.define(this, cls);
		if (isLoose(def))
			return callFunc(cls.methods.get('_run'), main, []);
		start(cls);
		main.become(cls);
		events = new Map();
		if (cls.init != null)
			callFunc(cls.init, main, []);
		if (main.node.ready)
		{
			if (cls.ready != null)
				callFunc(cls.ready, main, []);
			if (cls.methods.exists('_ready'))
				callFunc(cls.methods.get('_ready'), main, []);
		}
		return null;
	}

	static function isLoose(def:GdClassDef):Bool
		return def.funcs.length == 1 && def.funcs[0].name == '_run';

	function compileFile(code:String, file:String):GdClass
	{
		try
			return compile(GdParser.parseFile(code), file)
		catch (e:LangError)
			throw e.withFile(file);
	}

	/** Un archivo entero: la clase que es. */
	function compile(def:GdClassDef, file:String):GdClass
	{
		var cls:GdClass = GdCompiler.declare(this, def, file, null);
		scripts.set(key(file), cls);
		if (def.name != null)
			globals.set(def.name, cls);
		GdCompiler.define(this, cls);
		start(cls);
		return cls;
	}

	static function key(file:String):String
		return haxe.io.Path.normalize(file).toLowerCase();

	/** Sus variables static y _static_init(). */
	function start(cls:GdClass):Void
	{
		if (cls.started)
			return;
		cls.started = true;
		if (cls.parent != null)
			start(cls.parent);
		if (cls.staticInit != null)
			callFunc(cls.staticInit, null, []);
		var fn:GdFunc = cls.methods.get('_static_init');
		if (fn != null)
			callFunc(fn, null, []);
		for (inner in cls.def.classes)
			start(cls.classes.get(inner.name));
	}

	public function setGlobal(name:String, value:Dynamic):Void
	{
		// como en Lua: setOnScripts cambia la variable del script si ya la tiene
		if (main != null)
		{
			var member:GdMember = main.cls.memberByName.get(name);
			if (member != null)
			{
				setMemberValue(main, member, GdHost.fromHaxe(value));
				return;
			}
			var own:GdCell = main.cls.findCell(name);
			if (own != null)
			{
				own.value = convert(own.type, value);
				return;
			}
		}
		var cell:GdCell = cell(name);
		cell.value = value;
		cell.defined = true;
	}

	public function getGlobal(name:String):Dynamic
	{
		if (main != null)
		{
			var own:Dynamic = main.getOwn(name);
			if (own != GdValue.NONE)
				return GdOps.toHaxe(own);
		}
		var cell:GdCell = cells.get(name);
		return cell != null && cell.defined ? cell.value : null;
	}

	/** onUpdate siempre: mueve los timers, los tweens y los nodos. */
	public function hasFunction(name:String):Bool
	{
		if (main == null || disposed)
			return false;
		switch (name)
		{
			case 'onUpdate' | 'onCreate' | 'onCreatePost' | 'onDestroy':
				return true;
			default:
		}
		var event:GdEvent = eventOf(name);
		return event.fns.length > 0 || event.signal.connections.length > 0 || (waits.length > 0 && (name == 'onBeatHit' || name == 'onStepHit'));
	}

	/** onBeatHit -> beat_hit */
	public static function signalName(event:String):String
	{
		var base:String = event.length > 2 && StringTools.startsWith(event, 'on') && event.charAt(2) != event.charAt(2).toLowerCase() ? event.substr(2) : event;
		return GdHost.snake(base);
	}

	/** Las funciones que atienden un evento. */
	function eventOf(name:String):GdEvent
	{
		var event:GdEvent = events.get(name);
		if (event != null)
			return event;
		var signal:String = signalName(name);
		event = new GdEvent(eventSignal(signal, true));
		var names:Array<String> = [name, GdHost.snake(name), 'on_$signal', '_on_$signal'];
		if (!StringTools.startsWith(name, 'on'))
			names.push('_$signal'); // _good_note_hit
		switch (name)
		{
			case 'onUpdate':
				names.push('_process');
				names.push('_physics_process');
			case 'onUpdatePost':
				names.push('_process_post');
			default:
		}
		for (i in 0...names.length)
			if (names.indexOf(names[i]) == i)
			{
				var fn:GdFunc = main.cls.findMethod(names[i]);
				if (fn != null)
					event.fns.push(fn);
			}
		events.set(name, event);
		return event;
	}

	var signals:Map<String, GdSignal> = new Map();

	/** La señal de un evento (beat_hit). `make`: crearla aunque nadie la haya usado todavía. */
	public function eventSignal(name:String, make:Bool = false):GdSignal
	{
		var signal:GdSignal = signals.get(name);
		if (signal == null && (make || KNOWN_EVENTS.exists(name)))
		{
			signal = new GdSignal(name, main);
			signals.set(name, signal);
		}
		return signal;
	}

	/** Los eventos que se pueden usar como señal sin que hayan pasado nunca. */
	public static final KNOWN_EVENTS:Map<String, Bool> = [
		for (name in [
			'onCreate', 'onCreatePost', 'onUpdate', 'onUpdatePost', 'onDestroy', 'onBeatHit', 'onStepHit', 'onSectionHit', 'onSongStart', 'onStartCountdown',
			'onCountdownStarted', 'onCountdownTick', 'onEndSong', 'onPause', 'onResume', 'onGameOver', 'onGameOverStart', 'onGameOverConfirm', 'onSpawnNote',
			'onEvent', 'onMoveCamera', 'onKeyPress', 'onKeyRelease', 'onGhostTap', 'onUpdateScore', 'onRecalculateRating', 'goodNoteHit', 'opponentNoteHit',
			'noteMiss', 'noteMissPress', 'goodNoteHitPre', 'opponentNoteHitPre', 'onTimerCompleted', 'onTweenCompleted', 'onSoundFinished', 'onNextDialogue',
			'onSkipDialogue', 'onSongEvent', 'onNoteHit', 'onNoteMiss', 'onSongRetry', 'onSongEnd', 'onSongLoaded', 'onCountdownStep', 'onCountdownEnd'
		])
			signalName(name) => true
	];

	public function callFunction(name:String, args:Array<Dynamic>):Dynamic
	{
		if (main == null || disposed)
			return null;
		var saved:GdInterp = current;
		var savedDepth:Int = depth;
		current = this;
		try
		{
			var result:Dynamic = dispatch(name, [for (arg in args) GdHost.fromHaxe(arg)]);
			current = saved;
			return GdOps.toHaxe(result);
		}
		catch (e:Dynamic)
		{
			current = saved;
			depth = savedDepth;
			throw Std.isOfType(e, LangError) ? (cast e : LangError).withFile(mainFile) : new LangError(LangError.text(e), 0, mainFile);
		}
	}

	/** Ya corrió _enter_tree() (los scripts globales reciben estos eventos más de una vez) */
	var entered:Bool = false;

	var exited:Bool = false;

	/** _enter_tree() del script, y lo que muestra si extiende un Sprite2D, un Label... */
	function enterMain():Void
	{
		if (entered)
			return;
		entered = true;
		if (main.native != null)
			GdHost.platform.addNode(this, main.native, main, main.node);
		callIfExists(main, '_enter_tree');
	}

	/** _ready() del script. Ya está todo lo del juego: si muestra algo, va arriba de eso. */
	function readyMain():Void
	{
		if (main.node.ready)
			return;
		enterMain();
		if (main.native != null)
			GdHost.platform.sortNode(this, main.native, main.node);
		makeReady(main);
	}

	function dispatch(name:String, args:Array<Dynamic>):Dynamic
	{
		var event:GdEvent = eventOf(name);
		var result:Dynamic = null;
		var error:Dynamic = null;
		switch (name)
		{
			case 'onCreate':
				enterMain();
			case 'onCreatePost':
				readyMain();
			case 'onUpdate':
				if (!main.node.ready) // un script global, o uno que se cargó con la canción empezada
					readyMain();
				if (wantsInput)
					sendInput();
			default:
		}
		if (name != 'onUpdate' || main.node.processing || main.node.physics)
			for (fn in event.fns)
			{
				var value:Dynamic = null;
				try
					value = callFunc(fn, main, args, null, true)
				catch (e:Dynamic)
				{
					if (error == null)
						error = e;
				}
				if (value != null && !Std.isOfType(value, GdCoroutine))
					result = value;
			}
		event.signal.emit(args);
		if (waits.length > 0 && (name == 'onBeatHit' || name == 'onStepHit'))
			checkWaits();
		if (name == 'onUpdate')
			tree.update(args.length > 0 ? GdOps.toFloat(args[0]) : 0);
		else if (name == 'onDestroy' && !exited)
		{
			exited = true;
			callIfExists(main, '_exit_tree');
			for (instance in tree.instances.copy())
				callIfExists(instance, '_exit_tree');
		}
		if (error != null)
			throw error;
		return result;
	}

	/** Alguna clase tiene _input() */
	public var wantsInput:Bool = false;

	/** _input(event) y _unhandled_input(event), del script y de sus nodos. */
	function sendInput():Void
	{
		var list:Array<Dynamic> = GdHost.platform.inputEvents();
		if (list.length == 0)
			return;
		var targets:Array<GdInstance> = [main].concat(tree.instances);
		for (event in list)
			for (target in targets)
				if (!target.freed)
					for (name in ['_input', '_unhandled_input', '_unhandled_key_input'])
						if (name != '_unhandled_key_input' || GdOps.typeName(event) == 'InputEventKey')
							callIfExists(target, name, [event]);
	}

	/** El script se cierra con la canción andando (queue_free): se va con todo lo que puso. */
	public function close():Void
	{
		if (main == null || disposed)
			return;
		for (child in main.node.children.copy())
			GdNodes.removeChild(this, child, true);
		if (!exited)
			callIfExists(main, '_exit_tree');
		exited = true;
		if (main.native != null)
			GdHost.platform.removeNode(this, main.native, main.node, true);
	}

	public function dispose():Void
	{
		disposed = true;
		GdHost.platform.forget(this);
		tree.dispose();
		for (signal in signals)
			for (connection in signal.connections.copy())
				signal.disconnect(connection.fn);
		waits = [];
	}

	// ---------- mensajes ----------

	public function print(text:String):Dynamic
	{
		if (printHandler != null)
			printHandler(text);
		return null;
	}

	public function warn(text:String):Dynamic
	{
		if (warningHandler != null)
			warningHandler(text);
		return null;
	}

	/** push_error("...") */
	public function reportText(text:String):Dynamic
	{
		if (errorHandler != null)
			errorHandler(text);
		return null;
	}

	/** Un error de algo que llamó el juego solo (un timer, un tween...): el script sigue. */
	public function report(what:String, e:Dynamic):Void
		reportText('Error en $what: ' + LangError.text(e));

	// ---------- objetos ----------

	/** Clase.new(...) */
	public function instantiate(cls:GdClass, args:Array<Dynamic>):GdInstance
	{
		if (cls.interp != this)
			return cls.interp.instantiate(cls, args);
		var made:GdInstance = new GdInstance(cls);
		setUp(made, args);
		return made;
	}

	function setUp(obj:GdInstance, args:Array<Dynamic>):Void
	{
		var cls:GdClass = obj.cls;
		obj.fields = [for (member in cls.members) member.def.type != null ? GdType.initial(member.def.type.name) : null];
		var own:GdFunc = cls.findMethod('_init');
		var lateNative:Bool = false; // super(x, y) crea el objeto del juego
		if (cls.native != null)
		{
			var at:GdClass = cls;
			while (at != null)
			{
				var fn:GdFunc = at.methods.get('_init');
				if (fn != null && fn.callsSuper && !hasInitAbove(at))
					lateNative = true;
				at = at.parent;
			}
			if (!lateNative)
				obj.native = makeNative(cls.native, own == null ? args : []);
		}
		initFields(cls, obj);
		if (own != null)
			superInitFrom(cls, obj, args);
		else if (args.length > 0 && cls.native == null)
			throw '${cls.name}.new() no recibe valores: la clase no tiene _init()';
	}

	static function hasInitAbove(cls:GdClass):Bool
		return cls.parent != null && cls.parent.findMethod('_init') != null;

	function initFields(cls:GdClass, obj:GdInstance):Void
	{
		if (cls.parent != null)
			initFields(cls.parent, obj);
		if (cls.init != null)
			callFunc(cls.init, obj, []);
	}

	/** El _init de esa clase (o el de la que extiende, si no tiene). */
	function superInitFrom(cls:GdClass, obj:GdInstance, args:Array<Dynamic>):Void
	{
		var fn:GdFunc = cls.methods.get('_init');
		if (fn == null)
		{
			if (cls.parent != null)
				superInitFrom(cls.parent, obj, args);
			return;
		}
		if (!fn.callsSuper && hasInitAbove(cls))
			superInitFrom(cls.parent, obj, []);
		callFunc(fn, obj, args);
	}

	/** super(...) adentro de _init */
	public function superInit(cls:GdClass, obj:GdInstance, args:Array<Dynamic>):Void
	{
		if (hasInitAbove(cls))
			superInitFrom(cls.parent, obj, args);
		else if (cls.native != null && obj.native == null)
			obj.native = makeNative(cls.native, args);
	}

	function makeNative(native:Dynamic, args:Array<Dynamic>):Dynamic
	{
		if (Std.isOfType(native, GdNodeClass))
		{
			var cls:GdNodeClass = cast native;
			if (cls.make == null)
				throw '${cls.name} no se puede extender';
			return cls.make(this, args);
		}
		return LangHost.call(native, GdOps.argsToHaxe(args));
	}

	/** Las clases que no tienen nada en el juego. `isFile`: la clase es un archivo entero, que suele ser el script. */
	public static function isPlainNode(name:String, isFile:Bool):Bool
	{
		return switch (name)
		{
			case 'Node' | 'Object' | 'RefCounted' | 'Reference' | 'Resource' | 'MainLoop' | 'SceneTree': true;
			case 'Node2D' | 'CanvasItem' | 'Control' | 'Node3D' | 'Spatial': isFile;
			default: false;
		}
	}

	/** Las @onready y _ready(). */
	public function makeReady(obj:GdInstance):Void
	{
		obj.node.ready = true;
		try
			readyFields(obj.cls, obj)
		catch (e:Dynamic)
		{
			report('una variable @onready', e);
			return;
		}
		callIfExists(obj, '_ready');
	}

	function readyFields(cls:GdClass, obj:GdInstance):Void
	{
		if (cls.parent != null)
			readyFields(cls.parent, obj);
		if (cls.ready != null)
			callFunc(cls.ready, obj, []);
	}

	/** Un cuadro de un nodo del script. */
	public function processInstance(obj:GdInstance, delta:Float):Void
	{
		if (obj.node.processing)
			callIfExists(obj, '_process', [delta]);
		if (obj.node.physics)
			callIfExists(obj, '_physics_process', [delta]);
	}

	/** Llama a una función del objeto si la tiene; si falla avisa y sigue. */
	public function callIfExists(obj:GdInstance, name:String, ?args:Array<Dynamic>):Dynamic
	{
		var fn:GdFunc = obj.cls.findMethod(name);
		if (fn == null)
			return null;
		try
			return callFunc(fn, obj, args != null ? args : [], null, true)
		catch (e:Dynamic)
			report(obj == main ? name : '${obj.cls.name}.$name', e);
		return null;
	}

	/** Cómo se llama la función del script que atiende un evento, para los errores. */
	public function handlerName(event:String):String
	{
		var found:GdEvent = events.get(event);
		return found != null && found.fns.length > 0 ? found.fns[0].name : event;
	}

	public function getMemberValue(obj:GdInstance, member:GdMember):Dynamic
	{
		var real:GdMember = obj.cls.members[member.index];
		return real.getter != null ? callFunc(real.getter, obj, []) : obj.fields[member.index];
	}

	public function setMemberValue(obj:GdInstance, member:GdMember, value:Dynamic):Void
	{
		var real:GdMember = obj.cls.members[member.index];
		value = convert(real.type, value);
		if (real.setter != null)
			callFunc(real.setter, obj, [value]);
		else
			obj.fields[member.index] = value;
	}

	// ---------- llamadas ----------

	public static function countError(fn:GdFunc, count:Int):String
	{
		var max:Int = fn.paramNames.length;
		var name:String = fn.name != null ? '${fn.name}()' : 'La función';
		return '$name ' + (count < fn.minArgs ? 'necesita ${max == fn.minArgs ? '' : 'por lo menos '}${fn.minArgs} ${fn.minArgs == 1 ? 'valor' : 'valores'}' : max == 0 ? 'no recibe valores' : 'recibe $max ${max == 1 ? 'valor' : 'valores'}')
			+ ' (hay $count)';
	}

	/**
	 * Llama a una función del script. `lenient`: la llama el juego (o una señal), así que no importa si recibe menos
	 * valores de los que le llegan.
	 */
	public function callFunc(fn:GdFunc, self:GdInstance, args:Array<Dynamic>, ?captured:Array<Dynamic>, lenient:Bool = false):Dynamic
	{
		var fr:GdFrame = new GdFrame(fn, self);
		var count:Int = args.length;
		var params:Int = fn.paramNames.length;
		if (!lenient && (count < fn.minArgs || (count > params && !fn.rest)))
			throw countError(fn, count);
		var vars:Array<Dynamic> = fr.vars;
		if (captured != null)
			for (i in 0...captured.length)
				vars[fn.captureTo[i]] = captured[i];
		for (i in 0...params)
		{
			var value:Dynamic = i < count ? args[i] : null;
			if (i >= count)
			{
				var make:GdEval = fn.defaults[i];
				if (make != null)
					value = make(fr);
			}
			var conv:GdConv = fn.paramTypes[i];
			if (conv != CNone && conv != COther && (i < count || fn.defaults[i] != null))
			{
				try
					value = convert(conv, value)
				catch (e:Dynamic)
					throw '${fn.name}(): "${fn.paramNames[i]}": ' + LangError.text(e);
			}
			vars[i] = value;
		}
		if (fn.rest)
			vars[params] = count > params ? args.slice(params) : [];
		return execute(fr);
	}

	/** Dónde está la pila de C++ ahora (crece hacia abajo). */
	static inline function stackPos():Float
	{
		#if cpp
		var marker:Int = 0;
		return untyped __cpp__('(double)(size_t)&{0}', marker);
		#else
		return 0;
		#end
	}

	function enter():Void
	{
		if (depth++ == 0)
		{
			stackBase = stackPos();
			startTime = haxe.Timer.stamp();
			loopCount = 0;
		}
		else
			#if cpp
			// se mide la pila de verdad (la del juego en Windows es de 1 MB): un error en vez de cerrar el juego
			if (stackBase - stackPos() > MAX_STACK)
			#else
			if (depth > MAX_DEPTH)
			#end
			{
				depth--;
				throw 'Demasiadas funciones una adentro de otra: ¿una recursión que no termina?';
			}
	}

	/** Corre una función hasta que termine o hasta un await. */
	function execute(fr:GdFrame):Dynamic
	{
		var fn:GdFunc = fr.fn;
		var code:Array<GdOp> = fn.code;
		var size:Int = code.length;
		var line:Int = fn.line;
		var result:Dynamic = null;
		enter();
		var savedInterp:GdInterp = current;
		current = this;
		try
		{
			while (fr.pc < size)
			{
				var op:GdOp = code[fr.pc++];
				line = op.line;
				switch (op.kind)
				{
					case OEval:
						op.eval(fr);
					case OJump:
						fr.pc = op.to;
					case OJumpFalse:
						if (!GdOps.truthy(op.eval(fr)))
							fr.pc = op.to;
					case OLoop:
						if ((++loopCount & 1023) == 0 && haxe.Timer.stamp() - startTime > loopLimit)
						{
							startTime = haxe.Timer.stamp(); // para que lo de afuera pueda seguir
							throw 'Este bucle no termina: lleva más de ${GdOps.num(loopLimit)} segundos';
						}
						fr.pc = op.to;
					case OReturn:
						if (op.eval != null)
							result = op.eval(fr);
						break;
					case ONext:
						var iter:GdIter = fr.vars[op.slot];
						if (iter.next())
							op.store(fr, iter.value);
						else
							fr.pc = op.to;
					case OAwait:
						if (wait(fr, op.eval(fr), op.slot))
						{
							depth--;
							current = savedInterp;
							return fr.coroutine;
						}
				}
			}
		}
		catch (e:Dynamic)
		{
			depth--;
			current = savedInterp;
			if (Std.isOfType(e, LangError))
			{
				var error:LangError = cast e;
				if (error.line > 0)
					throw error.withFile(fn.cls.file);
				throw new LangError(error.message, line, fn.cls.file);
			}
			throw new LangError(LangError.text(e), line, fn.cls.file);
		}
		depth--;
		current = savedInterp;
		if (fr.coroutine != null)
			fr.coroutine.finish(result);
		return result;
	}

	/** Si hay que esperar a `v`, deja anotado cómo seguir y devuelve true. */
	function wait(fr:GdFrame, v:Dynamic, slot:Int):Bool
	{
		var early:Bool = true; // lo que termina en el momento no hace falta esperarlo
		var ready:Bool = false;
		function resume(value:Dynamic):Void
		{
			fr.vars[slot] = value;
			if (early)
			{
				ready = true;
				return;
			}
			if (disposed || (fr.self != null && fr.self.freed))
				return;
			try
				execute(fr)
			catch (e:Dynamic)
				report(fr.fn.name != null ? fr.fn.name : 'una lambda', e);
		}

		if (Std.isOfType(v, GdCoroutine))
			(cast v : GdCoroutine).whenDone(resume);
		else if (Std.isOfType(v, GdSignal))
			awaitSignal(cast v, resume);
		else if (Std.isOfType(v, GdTween))
			awaitSignal((cast v : GdTween).getField('finished'), resume);
		else if (Std.isOfType(v, GdTimer))
			awaitSignal((cast v : GdTimer).timeout(), resume);
		else if (v == null || GdOps.isNumber(v) || Std.isOfType(v, GdValue) || !GdHost.platform.awaitable(v, resume))
		{
			fr.vars[slot] = v; // no es algo que se espere: sigue, como en Godot
			return false;
		}
		early = false;
		if (ready)
			return false;
		if (fr.coroutine == null)
			fr.coroutine = new GdCoroutine();
		return true;
	}

	function awaitSignal(signal:GdSignal, resume:Dynamic->Void):Void
		signal.connect(GdCallable.native('await', function(args) {
			resume(args.length == 0 ? null : args.length == 1 ? args[0] : args);
			return null;
		}), true);

	/** wait_beats(4) y until_beat(32): una señal para esperar. */
	public function waitFor(name:String, value:Float, fromNow:Bool):Dynamic
	{
		var now:Float = conductor(name);
		if (fromNow)
			value += now;
		if (now >= value)
			return null;
		var signal:GdSignal = new GdSignal(name, main);
		waits.push({name: name, value: value, signal: signal});
		return signal;
	}

	function conductor(name:String):Float
	{
		var value:Dynamic = parent != null ? GdHost.getField(parent, name) : null;
		if (value == null)
		{
			var cell:GdCell = cells.get(name);
			value = cell != null ? cell.value : null;
		}
		return GdOps.isNumber(value) ? value : 0;
	}

	function checkWaits():Void
	{
		for (item in waits.copy())
			if (conductor(item.name) >= item.value)
			{
				waits.remove(item);
				item.signal.emit([]);
			}
	}

	// ---------- nombres ----------

	public function cell(name:String):GdCell
	{
		var made:GdCell = cells.get(name);
		if (made == null)
		{
			made = new GdCell();
			cells.set(name, made);
		}
		return made;
	}

	/** Un campo del objeto que el juego comparte con los scripts (el estado). */
	function parentField(name:String):Dynamic
	{
		if (parent == null || !parentHas(name))
			return GdValue.NONE;
		return GdHost.fromHaxe(flux.scripting.FluxFields.get(parent, name));
	}

	var parentNames:Map<String, Bool> = null;
	var parentOf:Dynamic = null;

	function parentHas(name:String):Bool
	{
		if (parentOf != parent || parentNames == null)
		{
			parentOf = parent;
			parentNames = [for (field in flux.scripting.FluxFields.fieldsOf(parent)) field => true];
			for (field in [for (field in parentNames.keys()) field])
				if (StringTools.startsWith(field, 'get_') || StringTools.startsWith(field, 'set_'))
					parentNames.set(field.substr(4), true);
		}
		return parentNames.exists(name);
	}

	/** Un objeto del juego por su nombre, para `$boyfriend` o `$fondo` (makeLuaSprite). NONE si no hay. */
	public function findObject(name:String):Dynamic
	{
		var value:Dynamic = GdHost.platform.findObject(this, name);
		if (value == GdValue.NONE)
			value = parentField(name);
		return value == null || GdOps.isNumber(value) || GdOps.isString(value) || Std.isOfType(value, Bool) ? GdValue.NONE : value;
	}

	/** Un nombre que no es del script: del juego. */
	public function lookupName(name:String, cell:GdCell, self:GdInstance):Dynamic
	{
		var value:Dynamic = findName(name, cell, self);
		if (value == GdValue.NONE)
			throw unknown(name, false);
		return value;
	}

	function findName(name:String, cell:GdCell, self:GdInstance):Dynamic
	{
		if (self != null && self.native != null)
		{
			var value:Dynamic = GdHost.readField(self.native, name);
			if (value != GdValue.NONE)
				return value;
		}
		if (cell.defined)
			return GdHost.fromHaxe(cell.value);
		var value:Dynamic = parentField(name);
		if (value != GdValue.NONE)
			return value;
		if (self != null && name == 'name')
			return self.node.name;
		if (self != null && name == 'z_index')
			return self.node.zIndex;
		if (self != null && GdNodes.SIGNALS.indexOf(name) >= 0)
			return self.node.signal(name, self);
		value = GdHost.platform.findObject(this, name);
		if (value != GdValue.NONE)
			return GdHost.fromHaxe(value);
		var signal:GdSignal = eventSignal(name);
		if (signal != null)
			return signal;
		var other:String = GdHost.camel(name);
		if (other != null)
		{
			var found:GdCell = cells.get(other);
			if (found != null && found.defined)
				return GdHost.fromHaxe(found.value);
			value = parentField(other);
			if (value == GdValue.NONE)
				value = GdHost.platform.findObject(this, other);
			if (value != GdValue.NONE)
				return GdHost.fromHaxe(value);
		}
		if (self != main && main != null) // una clase de adentro que usa algo del script
		{
			value = main.getOwn(name);
			if (value != GdValue.NONE)
				return value;
		}
		// las clases no cambian: se buscan una sola vez
		var found:Dynamic = globalClass(name, mainFile);
		if (found == null)
			found = nativeClass(name);
		if (found == null)
			return GdValue.NONE;
		cell.value = found;
		cell.defined = true;
		return found;
	}

	/** Una clase del juego o de Godot (null si no existe). */
	public function nativeClass(name:String):Dynamic
	{
		var found:Dynamic = GdLib.classes.get(name);
		if (found == null)
			found = GdHost.platform.findClass(name);
		if (found == null)
		{
			var cell:GdCell = cells.get(name);
			if (cell != null && cell.defined && Std.isOfType(cell.value, Class))
				found = cell.value;
		}
		return found != null ? found : Type.resolveClass(name);
	}

	/** Un archivo con `class_name name` (null si no hay). */
	public function globalClass(name:String, from:String):GdClass
	{
		var found:GdClass = globals.get(name);
		if (found != null)
			return found;
		if (name.charAt(0) == name.charAt(0).toLowerCase())
			return null;
		var file = GdHost.platform.findScript(this, name);
		if (file == null)
			return null;
		found = scripts.get(key(file.file));
		return found != null ? found : compileFile(file.code, file.file);
	}

	function unknown(name:String, isCall:Bool):String
	{
		var names:Array<String> = [for (known => cell in cells) if (cell.defined) known];
		if (main != null)
			names = names.concat(main.cls.memberNames());
		if (parentNames != null)
			names = names.concat([for (known in parentNames.keys()) known]);
		names = names.concat([for (known in GdLib.functions.keys()) known]);
		if (isCall)
			names = names.concat([for (known in GdNodes.NAMES.keys()) known]);
		return 'No existe ${isCall ? 'la función "$name()"' : '"$name"'}.' + GdHost.suggestion(name, names.iterator());
	}

	/** nombre = valor, si no es una variable del script. */
	public function assignName(name:String, cell:GdCell, self:GdInstance, value:Dynamic):Void
	{
		if (self != null && name == 'z_index')
		{
			GdNodes.setZIndex(this, self, value);
			return;
		}
		if (self != null && self.native != null && GdHost.writeField(self.native, name, value))
			return;
		if (parent != null)
		{
			for (field in [name, GdHost.camel(name)])
				if (field != null && parentHas(field) && GdHost.writeField(parent, field, value))
					return;
		}
		if (self != main && main != null && main.cls.memberByName.exists(name))
		{
			main.setField(name, value);
			return;
		}
		if (cell.defined)
		{
			cell.value = value;
			return;
		}
		if (self != null && name == 'name')
		{
			self.node.rename(GdOps.str(value));
			return;
		}
		throw 'No existe la variable "$name": se crea con "var $name = ..."';
	}

	/** nombre(...), si no es una función del script ni de GDScript. */
	public function callName(name:String, cell:GdCell, self:GdInstance, args:Array<Dynamic>):Dynamic
	{
		if (self != null && self.native != null)
		{
			var result:Dynamic = callNative(self.native, self, name, args);
			if (result != GdValue.NONE)
				return result;
		}
		if (cell.defined && cell.value != null)
			return GdHost.fromHaxe(GdOps.call(cell.value, args));
		if (parent != null)
			for (field in [name, GdHost.camel(name)])
				if (field != null && parentHas(field))
				{
					var fn:Dynamic = flux.scripting.FluxFields.get(parent, field);
					if (Reflect.isFunction(fn))
						return GdHost.fromHaxe(Reflect.callMethod(parent, fn, GdOps.argsToHaxe(args)));
				}
		var found:Dynamic = findName(name, cell, null);
		if (found == GdValue.NONE || found == null)
			throw unknown(name, true);
		return GdHost.fromHaxe(GdOps.call(found, args));
	}

	// ---------- campos ----------

	/** `obj.name`, o NONE si no lo tiene. */
	public function readField(obj:Dynamic, name:String):Dynamic
	{
		if (obj == null)
			throw GdHost.missing(null, name);
		if (Std.isOfType(obj, GdValue))
			return (cast obj : GdValue).getField(name);
		if (GdOps.isString(obj) || GdOps.isArray(obj) || GdOps.isNumber(obj) || Std.isOfType(obj, Bool) || Reflect.isFunction(obj))
			return name == 'length' && (GdOps.isString(obj) || GdOps.isArray(obj)) ? GdLib.length(obj) : GdValue.NONE;
		if (name == 'name') // el del nodo, si ya se usó como nodo
		{
			var node:GdNode = tree.knownNode(obj);
			if (node != null)
				return node.name;
			var own:Dynamic = GdHost.readField(obj, name);
			return own != GdValue.NONE || GdOps.isAnonymous(obj) || GdOps.isMap(obj) || Std.isOfType(obj, Class) ? own : tree.nodeOf(obj).name;
		}
		return GdHost.readField(obj, name);
	}

	public function getField(obj:Dynamic, name:String):Dynamic
	{
		var value:Dynamic = readField(obj, name);
		if (value != GdValue.NONE)
			return value;
		if (isNode(obj))
		{
			if (name == 'z_index')
				return tree.nodeOf(obj).zIndex;
			if (GdNodes.SIGNALS.indexOf(name) >= 0)
				return tree.nodeOf(obj).signal(name, obj);
		}
		if (GdNodes.NAMES.exists(name) || GdLib.methodNames(obj).indexOf(name) >= 0) // la función sin llamarla: `caja.queue_free`
			return methodCallable(obj, name);
		throw GdHost.missing(obj, name);
	}

	/** Un objeto que puede ser un nodo: del script, o del juego. */
	static function isNode(obj:Dynamic):Bool
	{
		if (Std.isOfType(obj, GdValue))
			return Std.isOfType(obj, GdInstance) || Std.isOfType(obj, GdObject);
		return obj != null && !GdOps.isString(obj) && !GdOps.isArray(obj) && !GdOps.isMap(obj) && Type.typeof(obj).match(TClass(_));
	}

	public function setField(obj:Dynamic, name:String, value:Dynamic):Void
	{
		if (obj == null)
			throw 'No se puede cambiar "$name" de null';
		if (name == 'z_index' && isNode(obj))
		{
			GdNodes.setZIndex(this, obj, value);
			return;
		}
		if (Std.isOfType(obj, GdStruct))
		{
			var point:Dynamic = Std.isOfType(obj, GdVector2) ? (cast obj : GdVector2).source : null; // el FlxPoint de `dad.scale`
			if (point != null && GdHost.writeField(point, name, value))
				return;
			throw 'No se puede cambiar "$name" de este ${GdOps.typeName(obj)}: es una copia';
		}
		if (name == 'name' && !Std.isOfType(obj, GdValue) && GdOps.isString(value) && isNode(obj))
		{
			tree.nodeOf(obj).rename(value);
			GdHost.writeField(obj, name, value); // si además tiene uno suyo
			return;
		}
		if (Std.isOfType(obj, GdValue) ? !(cast obj : GdValue).setField(name,
			value) : GdOps.isString(obj) || GdOps.isArray(obj) || GdOps.isNumber(obj) || Std.isOfType(obj, Bool) || !GdHost.writeField(obj, name, value))
			throw GdHost.missing(obj, name);
	}

	/** Una función de un objeto, para guardarla o conectarla. */
	public function methodCallable(obj:Dynamic, name:String):Dynamic
	{
		if (Std.isOfType(obj, GdInstance))
		{
			var instance:GdInstance = cast obj;
			var fn:GdFunc = instance.cls.findMethod(name);
			if (fn != null)
				return instance.callable(fn);
		}
		else if (Std.isOfType(obj, GdClass))
		{
			var fn:GdFunc = (cast obj : GdClass).findMethod(name);
			if (fn != null)
				return (cast obj : GdClass).callable(fn);
		}
		return GdCallable.native(name, function(args) return callMethod(obj, name, args), obj);
	}

	public function getIndex(obj:Dynamic, index:Dynamic):Dynamic
	{
		if (obj == null)
			throw 'No se puede usar [${GdOps.repr(index)}] en null';
		if (GdOps.isArray(obj))
		{
			var list:Array<Dynamic> = obj;
			return GdHost.fromHaxe(list[GdOps.position(index, list.length, 'la lista')]);
		}
		if (Std.isOfType(obj, GdDict))
		{
			var dict:GdDict = cast obj;
			var at:Int = dict.indexOf(index);
			if (at < 0)
				throw 'No existe la clave ${GdOps.repr(index)} en el diccionario (con .get() se puede dar otro valor)';
			return dict.values[at];
		}
		if (GdOps.isString(obj))
			return (obj : String).charAt(GdOps.position(index, (obj : String).length, 'el texto'));
		if (Std.isOfType(obj, GdStruct) && GdOps.isNumber(index))
		{
			var numbers:Array<Float> = (cast obj : GdStruct).numbers();
			return numbers[GdOps.position(index, numbers.length, GdOps.typeName(obj))];
		}
		if (GdOps.isMap(obj))
			return GdHost.fromHaxe((cast obj : haxe.Constraints.IMap<Dynamic, Dynamic>).get(index));
		if (GdOps.isString(index))
			return getField(obj, index);
		var items:Array<Dynamic> = Std.isOfType(obj, GdValue) || GdOps.isNumber(obj) || Std.isOfType(obj, Bool) ? null : GdHost.platform.itemsOf(obj);
		if (items == null)
			throw 'No se puede usar [${GdOps.repr(index)}] en ${GdOps.typeName(obj)}';
		return items[GdOps.position(index, items.length, GdOps.typeName(obj))];
	}

	public function setIndex(obj:Dynamic, index:Dynamic, value:Dynamic):Void
	{
		if (obj == null)
			throw 'No se puede usar [${GdOps.repr(index)}] en null';
		if (GdOps.isArray(obj))
		{
			var list:Array<Dynamic> = obj;
			list[GdOps.position(index, list.length, 'la lista')] = value;
		}
		else if (Std.isOfType(obj, GdDict))
			(cast obj : GdDict).set(index, value);
		else if (GdOps.isMap(obj))
			(cast obj : haxe.Constraints.IMap<Dynamic, Dynamic>).set(index, GdOps.toHaxe(value));
		else if (GdOps.isString(index) && !GdOps.isString(obj))
			setField(obj, index, value);
		else
			throw 'No se puede cambiar [${GdOps.repr(index)}] de ${GdOps.typeName(obj)}';
	}

	/** `v[0] = 5` y `v["x"] = 5` en un Vector2, un Color... */
	public static function withIndex(v:GdStruct, index:Dynamic, value:Dynamic):GdStruct
	{
		if (GdOps.isString(index))
		{
			var changed:GdStruct = v.with(index, value);
			if (changed == null)
				throw GdHost.missing(v, index);
			return changed;
		}
		var numbers:Array<Float> = v.numbers();
		numbers[GdOps.position(index, numbers.length, GdOps.typeName(v))] = GdOps.toFloat(value);
		return v.fromNumbers(numbers);
	}

	/** "position:x" -> ['position', 'x'] */
	public static function propertyPath(path:String):Array<String>
		return [for (part in StringTools.replace(path, '.', ':').split(':')) if (part.length > 0) part];

	public function getPath(obj:Dynamic, path:Array<String>):Dynamic
	{
		for (name in path)
			obj = getField(obj, name);
		return obj;
	}

	public function setPath(obj:Dynamic, path:Array<String>, value:Dynamic):Void
	{
		if (path.length > 1)
		{
			var inside:Dynamic = getField(obj, path[0]);
			if (!Std.isOfType(inside, GdStruct))
			{
				setPath(inside, path.slice(1), value);
				return;
			}
			var changed:GdStruct = (cast inside : GdStruct).with(path[1], value);
			if (changed == null)
				throw GdHost.missing(inside, path[1]);
			value = changed;
		}
		setField(obj, path[0], value);
	}

	// ---------- funciones de los objetos ----------

	public function callMethod(obj:Dynamic, name:String, args:Array<Dynamic>):Dynamic
	{
		var result:Dynamic = tryMethod(obj, name, args);
		if (result == GdValue.NONE)
			throw GdHost.missing(obj, name, true);
		return result;
	}

	function tryMethod(obj:Dynamic, name:String, args:Array<Dynamic>):Dynamic
	{
		if (obj == null)
			return GdValue.NONE;
		if (Std.isOfType(obj, GdValue))
			return callValue(cast obj, name, args);
		if (GdOps.isString(obj))
			return GdText.call(obj, name, args);
		if (GdOps.isArray(obj))
			return GdList.call(obj, name, args);
		if (GdOps.isNumber(obj) || Std.isOfType(obj, Bool))
			return GdValue.NONE;
		if (Reflect.isFunction(obj))
			return GdValueLib.callable(this, obj, name, args);
		return callNative(obj, obj, name, args);
	}

	function callValue(obj:GdValue, name:String, args:Array<Dynamic>):Dynamic
	{
		if (Std.isOfType(obj, GdInstance))
			return callInstance(cast obj, name, args);
		if (Std.isOfType(obj, GdStruct))
		{
			if (Std.isOfType(obj, GdVector2))
				return GdValueLib.vector2(this, cast obj, name, args);
			if (Std.isOfType(obj, GdColor))
				return GdValueLib.color(cast obj, name, args);
			if (Std.isOfType(obj, GdRect2))
				return GdValueLib.rect(cast obj, name, args);
			return GdValueLib.vector3(this, cast obj, name, args);
		}
		if (Std.isOfType(obj, GdDict))
		{
			var result:Dynamic = GdDictLib.call(cast obj, name, args);
			if (result != GdValue.NONE)
				return result;
			var fn:Dynamic = (cast obj : GdDict).get(name); // {"saludar": func(): ...}.saludar()
			return GdOps.isCallable(fn) ? GdOps.call(fn, args) : GdValue.NONE;
		}
		if (Std.isOfType(obj, GdSignal))
			return GdValueLib.signal(cast obj, name, args);
		if (Std.isOfType(obj, GdCallable))
			return GdValueLib.callable(this, obj, name, args);
		if (Std.isOfType(obj, GdClass))
		{
			var cls:GdClass = cast obj;
			if (name == 'new')
				return instantiate(cls, args);
			var fn:GdFunc = cls.findMethod(name);
			if (fn != null)
			{
				if (!fn.isStatic)
					throw '$name() no es static: se llama en un objeto, no en la clase ${cls.name}';
				return cls.interp.callFunc(fn, null, args);
			}
			var value:Dynamic = cls.findStatic(name);
			return value != GdValue.NONE && GdOps.isCallable(value) ? GdOps.call(value, args) : name == 'instantiate' ? instantiate(cls, args) : GdValue.NONE;
		}
		var result:Dynamic = obj.callMethod(this, name, args);
		return result == GdValue.NONE && Std.isOfType(obj, GdObject) ? GdNodes.call(this, obj, name, args) : result;
	}

	function callInstance(obj:GdInstance, name:String, args:Array<Dynamic>):Dynamic
	{
		var fn:GdFunc = obj.cls.findMethod(name);
		if (fn != null)
			return obj.cls.interp.callFunc(fn, obj, args);
		var own:Dynamic = obj.getOwn(name);
		if (own != GdValue.NONE)
			return GdOps.call(own, args);
		if (obj.native != null)
			return callNative(obj.native, obj, name, args);
		return GdNodes.call(this, obj, name, args);
	}

	/** Una función de un objeto (o una clase) del juego. `owner`: el objeto del script que lo tiene, o el mismo. */
	public function callNative(obj:Dynamic, owner:Dynamic, name:String, args:Array<Dynamic>):Dynamic
	{
		if (GdOps.isMap(obj)) // keys() de un Map de Haxe no es una lista
			switch (name)
			{
				case 'keys' | 'values' | 'has' | 'has_all' | 'size' | 'is_empty' | 'get' | 'duplicate' | 'merged' | 'find_key':
					return GdDictLib.call(GdDict.fromHaxe(obj), name, args);
				case 'erase':
					return (cast obj : haxe.Constraints.IMap<Dynamic, Dynamic>).remove(args[0]);
				default:
			}
		var result:Dynamic = callPlain(obj, name, args);
		if (result != GdValue.NONE)
			return result;
		if (Std.isOfType(obj, Class))
		{
			if (name == 'new')
				return GdHost.fromHaxe(LangHost.call(obj, GdOps.argsToHaxe(args)));
		}
		else
		{
			result = GdHost.platform.callExtra(this, obj, name, args);
			if (result == GdValue.NONE)
				result = GdNodes.call(this, owner, name, args);
			if (result != GdValue.NONE)
				return result;
		}
		var other:String = GdHost.camel(name);
		if (other != null)
		{
			result = callPlain(obj, other, args);
			if (result != GdValue.NONE)
				return result;
			// set_text("hola") y get_text(), como en Godot
			if (StringTools.startsWith(name, 'set_') && args.length == 1 && GdHost.writeField(obj, name.substr(4), args[0]))
				return null;
			if (StringTools.startsWith(name, 'get_') && args.length == 0)
				return GdHost.readField(obj, name.substr(4));
		}
		if (GdOps.isAnonymous(obj)) // un objeto {campo: valor} se puede usar como un diccionario
			switch (name)
			{
				case 'has' | 'has_all' | 'keys' | 'values' | 'size' | 'is_empty' | 'get' | 'duplicate' | 'merged' | 'find_key':
					return GdDictLib.call(GdDict.fromHaxe(obj), name, args);
				case 'erase':
					return Reflect.deleteField(obj, GdOps.str(args[0]));
				default:
			}
		return GdValue.NONE;
	}

	static function callPlain(obj:Dynamic, name:String, args:Array<Dynamic>):Dynamic
	{
		var fn:Dynamic = flux.scripting.FluxFields.get(obj, name);
		if (fn == null)
			return GdValue.NONE;
		if (Std.isOfType(fn, GdValue)) // una función del script guardada en un objeto
			return GdOps.isCallable(fn) ? GdOps.call(fn, args) : GdValue.NONE;
		if (!Reflect.isFunction(fn))
			return Std.isOfType(fn, Class) ? GdOps.call(fn, args) : GdValue.NONE;
		return GdHost.fromHaxe(Reflect.callMethod(obj, fn, GdOps.argsToHaxe(args)));
	}

	// ---------- tipos ----------

	/** Guarda un valor en una variable con tipo. */
	public static function convert(type:GdConv, v:Dynamic):Dynamic
	{
		switch (type)
		{
			case CInt:
				if (GdOps.isInt(v))
					return v;
				if (GdOps.isFloat(v))
					return GdOps.whole(v);
				if (Std.isOfType(v, Bool))
					return v ? 1 : 0;
				throw badType('int', v);
			case CFloat:
				if (GdOps.isNumber(v))
					return v;
				if (Std.isOfType(v, Bool))
					return v ? 1 : 0;
				throw badType('float', v);
			case CBool:
				if (Std.isOfType(v, Bool))
					return v;
				if (GdOps.isNumber(v))
					return (v : Float) != 0;
				if (v == null || Std.isOfType(v, GdValue) || !GdOps.isString(v))
					return GdOps.truthy(v);
				throw badType('bool', v);
			case CString:
				if (GdOps.isString(v))
					return v;
				if (v == null)
					throw badType('String', v);
				throw badType('String', v) + ' (con str() se pasa a texto)';
			default:
				return v;
		}
	}

	static function badType(type:String, v:Dynamic):String
		return 'Tenía que ser $type y es ${GdOps.typeName(v)}';

	/** `v is name`, con una clase del juego o de Godot. */
	public function isType(v:Dynamic, name:String):Bool
	{
		if (GdLib.types.exists(name))
			return GdType.is(name, v);
		var script:GdClass = globalClass(name, mainFile);
		var target:Dynamic = script != null ? script : nativeClass(name);
		if (target == null)
			throw 'No existe el tipo "$name"';
		return isInstance(v, target);
	}

	/** is_instance_of(v, tipo) */
	public function isInstance(v:Dynamic, type:Dynamic):Bool
	{
		if (v == null)
			return false;
		if (GdOps.isInt(type))
			return GdOps.typeId(v) == type;
		if (Std.isOfType(type, GdType))
			return GdType.is((cast type : GdType).name, v);
		if (Std.isOfType(type, GdClass))
			return Std.isOfType(v, GdInstance) && (cast v : GdInstance).cls.isA(cast type);
		if (Std.isOfType(type, GdNodeClass))
		{
			var cls:GdNodeClass = cast type;
			if (Std.isOfType(v, GdInstance))
			{
				var instance:GdInstance = cast v;
				var root:String = instance.cls.rootName();
				if (root == cls.name)
					return true;
				var base:Dynamic = nativeClass(root);
				if (Std.isOfType(base, GdNodeClass) && (cast base : GdNodeClass).isA(cls.name))
					return true;
				if (cls.name == 'Object' || (cls.name == 'Node' && instance.node.inTree))
					return true;
				v = instance.native;
				if (v == null)
					return false;
			}
			return cls.match != null && cls.match(v);
		}
		if (Std.isOfType(type, Class))
		{
			if (Std.isOfType(v, GdInstance))
				v = (cast v : GdInstance).native;
			return v != null && Std.isOfType(v, type);
		}
		throw 'is_instance_of() necesita un tipo (hay ${GdOps.typeName(type)})';
	}

	// ---------- archivos ----------

	/** "res://x" y "user://x" -> "x" */
	public static function plainPath(path:String):String
	{
		for (start in ['res://', 'user://'])
			if (StringTools.startsWith(path, start))
				return path.substr(start.length);
		return path;
	}

	public function readFile(path:String):{file:String, code:String}
		return GdHost.platform.readFile(plainPath(path), mainFile);

	public function fileExists(path:String):Bool
	{
		if (readFile(path) != null)
			return true;
		try
			return GdHost.platform.loadFile(this, plainPath(path)) != GdValue.NONE
		catch (e:Dynamic)
			return false;
	}

	/** Otro archivo .gd: su clase (null si no está). */
	public function loadScript(path:String, from:String):GdClass
	{
		var found = GdHost.platform.readFile(plainPath(path), from);
		if (found == null)
			return null;
		var cls:GdClass = scripts.get(key(found.file));
		return cls != null ? cls : compileFile(found.code, found.file);
	}

	/** load("res://...") */
	public function load(path:String):Dynamic
	{
		switch (haxe.io.Path.extension(path).toLowerCase())
		{
			case 'gd' | 'gdg':
				var cls:GdClass = loadScript(path, mainFile);
				if (cls == null)
					throw 'No existe el archivo "$path"';
				return cls;
			case 'json':
				var found = readFile(path);
				if (found == null)
					throw 'No existe el archivo "$path"';
				return GdJson.of(found.code);
			case 'txt' | 'csv' | 'md':
				var found = readFile(path);
				if (found == null)
					throw 'No existe el archivo "$path"';
				return found.code;
			case 'tscn' | 'scn' | 'tres' | 'res' | 'godot':
				throw 'Las escenas y los recursos del editor de Godot ("$path") no se pueden usar acá: los nodos se crean con código';
			default:
		}
		var made:Dynamic = GdHost.platform.loadFile(this, plainPath(path));
		if (made == GdValue.NONE)
		{
			var found = haxe.io.Path.extension(path).toLowerCase() == 'xml' ? readFile(path) : null; // un .xml que no es de una imagen
			if (found == null)
				throw 'No existe el archivo "$path"';
			return found.code;
		}
		return made;
	}

	/** str_to_var("[1, 2]") */
	public function evalText(text:String):Dynamic
	{
		var cls:GdClass = GdCompiler.declare(this, GdParser.parseFile('static func f():\n\treturn $text'), 'texto', null);
		GdCompiler.define(this, cls);
		return callFunc(cls.methods.get('f'), null, []);
	}
}
