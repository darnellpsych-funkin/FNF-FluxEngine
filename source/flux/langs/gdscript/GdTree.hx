package flux.langs.gdscript;

import flux.langs.gdscript.GdClass;
import flux.langs.gdscript.GdValues;
import haxe.ds.ObjectMap;

/** Lo que tiene un nodo además de lo suyo: el nombre, los hijos, los grupos... */
class GdNode
{
	public var name:String;

	/** El nombre lo puso el script (si no, es el de su clase) */
	public var named:Bool = false;

	public var parent:Dynamic = null;
	public var children:Array<Dynamic> = [];
	public var groups:Array<String> = [];
	public var zIndex:Int = 0;

	/** Está en el juego (add_child, o los del script principal) */
	public var inTree:Bool = false;

	/** Ya corrió _ready() */
	public var ready:Bool = false;

	public var processing:Bool = true;
	public var physics:Bool = true;

	/** set_meta() */
	public var meta:GdDict = null;

	/** Las señales de los objetos del juego */
	public var signals:Map<String, GdSignal> = null;

	public function new(name:String)
		this.name = name;

	public function rename(name:String):Void
	{
		this.name = name;
		named = true;
	}

	public function signal(name:String, owner:Dynamic):GdSignal
	{
		if (signals == null)
			signals = new Map();
		var made:GdSignal = signals.get(name);
		if (made == null)
		{
			made = new GdSignal(name, owner);
			signals.set(name, made);
		}
		return made;
	}
}

/** Un valor de GDScript que también es un nodo (Timer) o un objeto con campos. */
class GdObject extends GdValue
{
	public var node(get, null):GdNode = null;

	function get_node():GdNode
	{
		if (node == null)
			node = new GdNode(typeName());
		return node;
	}

	override public function getField(name:String):Dynamic
		return name == 'name' ? node.name : GdValue.NONE;

	override public function setField(name:String, value:Dynamic):Bool
	{
		if (name != 'name')
			return false;
		node.rename(GdOps.str(value));
		return true;
	}

	/** Entró al juego (add_child) */
	public function entered(interp:GdInterp):Void {}

	/** Salió. `destroy`: no se va a usar más */
	public function left(interp:GdInterp, destroy:Bool):Void {}
}

/** El nodo Timer, y lo que devuelve get_tree().create_timer(). */
class GdTimer extends GdObject
{
	public var waitTime:Float = 1;
	public var oneShot:Bool = false;
	public var autostart:Bool = false;
	public var paused:Bool = false;
	public var timeLeft:Float = 0;
	public var running:Bool = false;

	/** Es de create_timer(): no es un nodo */
	public var ofTree:Bool = false;

	public function new() {}

	public function start(time:Float = -1):Void
	{
		if (time > 0)
			waitTime = time;
		timeLeft = waitTime;
		running = true;
	}

	public function stop():Void
	{
		running = false;
		timeLeft = 0;
	}

	public function timeout():GdSignal
		return node.signal('timeout', this);

	override public function entered(interp:GdInterp):Void
	{
		if (autostart)
			start();
		interp.tree.watch(this);
	}

	override public function left(interp:GdInterp, destroy:Bool):Void
		stop();

	/** Devuelve false cuando ya no hace falta seguir. */
	public function update(delta:Float):Bool
	{
		if (!running || paused)
			return running;
		timeLeft -= delta;
		// si pasó más de una vuelta en un cuadro, suena una por una
		var rounds:Int = 0;
		while (running && timeLeft <= 0)
		{
			if (oneShot || ofTree)
				stop();
			else
				timeLeft += waitTime > 0 ? waitTime : 0;
			timeout().emit([]);
			if (++rounds >= 8 || waitTime <= 0)
				break;
		}
		return running;
	}

	override public function getField(name:String):Dynamic
	{
		return switch (name)
		{
			case 'wait_time': waitTime;
			case 'one_shot': oneShot;
			case 'autostart': autostart;
			case 'paused': paused;
			case 'time_left': timeLeft < 0 ? 0 : timeLeft;
			case 'timeout': timeout();
			default: super.getField(name);
		}
	}

	override public function setField(name:String, value:Dynamic):Bool
	{
		switch (name)
		{
			case 'wait_time':
				waitTime = GdOps.toFloat(value);
			case 'one_shot':
				oneShot = GdOps.truthy(value);
			case 'autostart':
				autostart = GdOps.truthy(value);
			case 'paused':
				paused = GdOps.truthy(value);
			case 'time_left':
				timeLeft = GdOps.toFloat(value);
			default:
				return super.setField(name, value);
		}
		return true;
	}

	override public function callMethod(interp:GdInterp, name:String, args:Array<Dynamic>):Dynamic
	{
		switch (name)
		{
			case 'start':
				if (!ofTree && !node.inTree)
					interp.warn('Un Timer necesita estar en el juego antes de start(): add_child(timer)');
				start(args.length > 0 ? GdOps.toFloat(args[0]) : -1);
				interp.tree.watch(this);
			case 'stop':
				stop();
			case 'is_stopped':
				return !running;
			case 'set_wait_time':
				waitTime = GdOps.toFloat(args[0]);
			case 'get_time_left':
				return timeLeft;
			case 'set_one_shot':
				oneShot = GdOps.truthy(args[0]);
			default:
				return GdValue.NONE;
		}
		return null;
	}

	override public function typeName():String
		return ofTree ? 'SceneTreeTimer' : 'Timer';
}

/** Una parte de un GdTween: tween_property, tween_callback, tween_interval o tween_method. */
class GdTweener extends GdValue
{
	public var tween:GdTween;
	public var duration:Float = 0;
	public var delay:Float = 0;
	public var trans:Int = -1;
	public var ease:Int = -1;
	public var done:Bool = false;

	/** tween_property */
	public var target:Dynamic = null;

	public var path:Array<String> = null;
	public var finalValue:Dynamic = null;
	public var fromValue:Dynamic = GdValue.NONE;
	public var relative:Bool = false;

	/** tween_callback y tween_method */
	public var fn:Dynamic = null;

	public var isMethod:Bool = false;
	public var interpolator:Dynamic = null;

	/** tween_subtween */
	public var sub:GdTween = null;

	var time:Float = 0;
	var start:Dynamic = null;
	var end:Dynamic = null;
	var signal:GdSignal = null;

	public function new(tween:GdTween)
		this.tween = tween;

	public function begin():Void
	{
		time = 0;
		done = false;
		start = null;
		if (sub != null)
			sub.reset();
	}

	/** Lee el valor de ahora: se hace al empezar de verdad, después del delay. */
	function prepare():Void
	{
		if (target == null)
		{
			if (isMethod)
			{
				start = fromValue;
				end = finalValue;
			}
			return;
		}
		var now:Dynamic = tween.interp.getPath(target, path);
		start = fromValue != GdValue.NONE ? fromValue : now;
		end = relative ? GdOps.add(start, finalValue) : finalValue;
		if (Std.isOfType(start, GdStruct) != Std.isOfType(end, GdStruct) || (!Std.isOfType(end, GdStruct) && !(GdOps.isNumber(start) && GdOps.isNumber(end))))
			throw 'tween_property: "${path.join(':')}" es ${GdOps.typeName(start)} y el valor final es ${GdOps.typeName(end)}';
	}

	/** Avanza y devuelve el tiempo que le sobró (0 si todavía no termina). */
	public function step(delta:Float):Float
	{
		if (done)
			return delta;
		time += delta;
		if (time < delay)
			return 0;
		var at:Float = time - delay;
		if (sub != null)
		{
			var rest:Float = sub.advance(at > delta ? delta : at);
			if (rest < 0)
				return 0;
			finish();
			return rest;
		}
		if (target == null && !isMethod)
		{
			if (at < duration)
				return 0;
			finish();
			if (fn != null)
				GdOps.callSafe(fn, [], 'el tween');
			return at - duration;
		}
		if (target != null && GdNodes.isFreed(target))
		{
			finish();
			return at;
		}
		if (start == null)
			prepare();
		var over:Bool = at >= duration;
		var value:Dynamic = over ? end : at_(at / duration);
		if (isMethod)
			GdOps.callSafe(fn, [value], 'el tween');
		else
			tween.interp.setPath(target, path, value);
		if (!over)
			return 0;
		finish();
		return at - duration;
	}

	function at_(t:Float):Dynamic
	{
		var weight:Float = interpolator != null ? GdOps.toFloat(GdOps.callSafe(interpolator, [t], 'el tween')) : GdEase.apply(trans >= 0 ? trans : tween.trans,
			ease >= 0 ? ease : tween.ease, t);
		if (Std.isOfType(start, GdStruct))
			return (cast start : GdStruct).lerpTo(cast end, weight);
		var a:Float = GdOps.toFloat(start);
		return a + (GdOps.toFloat(end) - a) * weight;
	}

	function finish():Void
	{
		done = true;
		if (signal != null)
			signal.emit([]);
	}

	override public function callMethod(interp:GdInterp, name:String, args:Array<Dynamic>):Dynamic
	{
		switch (name)
		{
			case 'set_trans':
				trans = GdOps.toInt(args[0]);
			case 'set_ease':
				ease = GdOps.toInt(args[0]);
			case 'set_delay':
				delay = GdOps.toFloat(args[0]);
			case 'from':
				fromValue = args[0];
			case 'from_current':
				fromValue = interp.getPath(target, path);
			case 'as_relative':
				relative = true;
			case 'set_custom_interpolator':
				interpolator = args[0];
			default:
				return GdValue.NONE;
		}
		return this;
	}

	override public function getField(name:String):Dynamic
	{
		if (name != 'finished')
			return GdValue.NONE;
		if (signal == null)
			signal = new GdSignal('finished', this);
		return signal;
	}

	override public function typeName():String
		return target != null ? 'PropertyTweener' : isMethod ? 'MethodTweener' : fn != null ? 'CallbackTweener' : 'IntervalTweener';
}

/** create_tween() */
class GdTween extends GdObject
{
	public var interp(default, null):GdInterp;
	public var trans:Int = 0;
	public var ease:Int = 2;

	/** El nodo que lo creó: si ya no está, el tween tampoco */
	public var owner:Dynamic;

	public var dead:Bool = false;

	/** Es una parte de otro (tween_subtween): lo mueve ese */
	public var isSub:Bool = false;

	var steps:Array<Array<GdTweener>> = [];
	var parallelDefault:Bool = false;
	var parallelNext:Bool = false;
	var loops:Int = 1;
	var loopsDone:Int = 0;
	var speed:Float = 1;
	var running:Bool = true;
	var started:Bool = false;
	var index:Int = 0;
	var elapsed:Float = 0;

	public function new(interp:GdInterp, ?owner:Dynamic)
	{
		this.interp = interp;
		this.owner = owner;
	}

	function push(tweener:GdTweener):GdTweener
	{
		if (dead)
			throw 'Este tween ya terminó: hay que crear otro con create_tween()';
		if (started)
			throw 'A un tween que ya empezó no se le puede agregar nada: hay que crear otro con create_tween()';
		if (steps.length == 0 || !parallelNext)
			steps.push([tweener]);
		else
			steps[steps.length - 1].push(tweener);
		parallelNext = parallelDefault;
		return tweener;
	}

	public function reset():Void
	{
		started = false;
		dead = false;
		index = 0;
		loopsDone = 0;
		elapsed = 0;
	}

	public function kill():Void
	{
		dead = true;
		running = false;
	}

	/** Avanza. Devuelve el tiempo que sobró al terminar, o -1 si sigue. */
	public function advance(delta:Float):Float
	{
		if (dead)
			return delta;
		if (!running)
			return -1;
		if (owner != null && GdNodes.isFreed(owner))
		{
			kill();
			return delta;
		}
		if (!started)
		{
			if (steps.length == 0)
			{
				interp.warn('Un tween no tiene nada que hacer (falta tween_property, tween_callback...)');
				kill();
				return delta;
			}
			started = true;
			beginStep();
		}
		var rest:Float = delta * speed;
		elapsed += rest;
		var idle:Int = 0;
		while (!dead && running)
		{
			var active:Bool = false;
			var left:Float = rest;
			for (tweener in steps[index].copy())
			{
				if (tweener.done)
					continue;
				var over:Float = tweener.step(rest);
				if (tweener.done)
					left = over < left ? over : left;
				else
					active = true;
				if (dead)
					return left;
			}
			if (active)
				return -1;
			node.signal('step_finished', this).emit([index]);
			if (left < rest)
				idle = 0;
			else if (++idle > steps.length * 2 + 2) // un bucle que no dura nada no terminaría nunca
			{
				kill();
				throw 'Un tween con set_loops() no dura nada: le falta un tween_interval() o una duración';
			}
			rest = left;
			if (++index == steps.length)
			{
				loopsDone++;
				if (loops > 0 && loopsDone >= loops)
				{
					kill();
					node.signal('finished', this).emit([]);
					return rest / (speed != 0 ? speed : 1);
				}
				node.signal('loop_finished', this).emit([loopsDone - 1]);
				index = 0;
			}
			beginStep();
		}
		return -1;
	}

	function beginStep():Void
		for (tweener in steps[index])
			tweener.begin();

	override public function getField(name:String):Dynamic
	{
		return switch (name)
		{
			case 'finished' | 'loop_finished' | 'step_finished': node.signal(name, this);
			default: super.getField(name);
		}
	}

	override public function callMethod(interp:GdInterp, name:String, args:Array<Dynamic>):Dynamic
	{
		switch (name)
		{
			case 'tween_property':
				if (args.length < 4)
					throw 'tween_property(objeto, "propiedad", valor_final, segundos)';
				if (args[0] == null)
					throw 'tween_property: el objeto es null';
				var tweener:GdTweener = new GdTweener(this);
				tweener.target = args[0];
				if (Std.isOfType(args[0], GdVector2) && (cast args[0] : GdVector2).source != null) // tween_property(dad.scale, "x", ...)
					tweener.target = (cast args[0] : GdVector2).source;
				tweener.path = GdInterp.propertyPath(GdOps.str(args[1]));
				tweener.finalValue = args[2];
				tweener.duration = GdOps.toFloat(args[3]);
				try
					interp.getPath(tweener.target, tweener.path) // si no existe, avisa ahora
				catch (e:Dynamic)
				{
					kill();
					throw e;
				}
				return push(tweener);
			case 'tween_callback':
				var tweener:GdTweener = new GdTweener(this);
				if (!GdOps.isCallable(args[0]))
					throw 'tween_callback necesita una función (sin los paréntesis, o con .bind(...))';
				tweener.fn = args[0];
				return push(tweener);
			case 'tween_interval':
				var tweener:GdTweener = new GdTweener(this);
				tweener.duration = GdOps.toFloat(args[0]);
				return push(tweener);
			case 'tween_method':
				if (args.length < 4 || !GdOps.isCallable(args[0]))
					throw 'tween_method(función, desde, hasta, segundos)';
				var tweener:GdTweener = new GdTweener(this);
				tweener.isMethod = true;
				tweener.fn = args[0];
				tweener.fromValue = args[1];
				tweener.finalValue = args[2];
				tweener.duration = GdOps.toFloat(args[3]);
				return push(tweener);
			case 'tween_subtween':
				var tweener:GdTweener = new GdTweener(this);
				tweener.sub = cast args[0];
				tweener.sub.isSub = true;
				return push(tweener);
			case 'parallel':
				parallelNext = true;
			case 'chain':
				parallelNext = false;
			case 'set_parallel':
				parallelDefault = args.length == 0 || GdOps.truthy(args[0]);
				parallelNext = parallelDefault;
			case 'set_trans':
				trans = GdOps.toInt(args[0]);
			case 'set_ease':
				ease = GdOps.toInt(args[0]);
			case 'set_loops':
				loops = args.length == 0 ? 0 : GdOps.toInt(args[0]);
			case 'set_speed_scale':
				speed = GdOps.toFloat(args[0]);
			case 'bind_node':
				owner = args[0];
			case 'set_process_mode' | 'set_pause_mode' | 'set_ignore_time_scale':
			case 'play':
				running = !dead;
				return null;
			case 'pause':
				running = false;
				return null;
			case 'stop':
				running = false;
				started = false;
				index = 0;
				loopsDone = 0;
				return null;
			case 'kill':
				kill();
				return null;
			case 'is_running':
				return running && !dead;
			case 'is_valid':
				return !dead;
			case 'custom_step':
				var was:Bool = running;
				running = true;
				var over:Bool = advance(GdOps.toFloat(args[0])) >= 0;
				if (!over)
					running = was;
				return !over;
			case 'get_total_elapsed_time':
				return elapsed;
			case 'get_loops_left':
				return loops == 0 ? -1 : loops - loopsDone;
			case 'has_tweeners':
				return steps.length > 0;
			default:
				return GdValue.NONE;
		}
		return this;
	}

	override public function typeName():String
		return 'Tween';
}

/** Las curvas de Tween.TRANS_* y Tween.EASE_*. */
class GdEase
{
	public static final TRANS:Array<String> = [
		'LINEAR', 'SINE', 'QUINT', 'QUART', 'QUAD', 'EXPO', 'ELASTIC', 'CUBIC', 'CIRC', 'BOUNCE', 'BACK', 'SPRING'
	];
	public static final EASES:Array<String> = ['IN', 'OUT', 'IN_OUT', 'OUT_IN'];

	public static function apply(trans:Int, ease:Int, t:Float):Float
	{
		return switch (ease)
		{
			case 0: easeIn(trans, t);
			case 1: easeOut(trans, t);
			case 3: t < 0.5 ? easeOut(trans, t * 2) / 2 : easeIn(trans, t * 2 - 1) / 2 + 0.5;
			default:
				switch (trans)
				{
					case 6: elasticInOut(t);
					case 10: backInOut(t);
					default: t < 0.5 ? easeIn(trans, t * 2) / 2 : easeOut(trans, t * 2 - 1) / 2 + 0.5;
				}
		}
	}

	static function easeIn(trans:Int, t:Float):Float
	{
		return switch (trans)
		{
			case 0: t;
			case 1: 1 - Math.cos(t * Math.PI / 2);
			case 2: t * t * t * t * t;
			case 3: t * t * t * t;
			case 4: t * t;
			case 5: t <= 0 ? 0 : Math.pow(2, 10 * (t - 1)) - 0.001;
			case 6: t <= 0 ? 0 : t >= 1 ? 1 : -Math.pow(2, 10 * (t - 1)) * Math.sin((t - 1 - 0.075) * (2 * Math.PI) / 0.3);
			case 7: t * t * t;
			case 8: 1 - Math.sqrt(1 - t * t);
			case 9: 1 - easeOut(9, 1 - t);
			case 10: t * t * (2.70158 * t - 1.70158);
			case 11: 1 - easeOut(11, 1 - t);
			default: t;
		}
	}

	static function easeOut(trans:Int, t:Float):Float
	{
		switch (trans)
		{
			case 5:
				return t >= 1 ? 1 : 1.001 * (1 - Math.pow(2, -10 * t));
			case 9:
				if (t < 1 / 2.75)
					return 7.5625 * t * t;
				if (t < 2 / 2.75)
				{
					t -= 1.5 / 2.75;
					return 7.5625 * t * t + 0.75;
				}
				if (t < 2.5 / 2.75)
				{
					t -= 2.25 / 2.75;
					return 7.5625 * t * t + 0.9375;
				}
				t -= 2.625 / 2.75;
				return 7.5625 * t * t + 0.984375;
			case 11:
				var s:Float = 1 - t;
				return (Math.sin(t * Math.PI * (0.2 + 2.5 * t * t * t)) * Math.pow(s, 2.2) + t) * (1 + 1.2 * s);
			default:
				return 1 - easeIn(trans, 1 - t);
		}
	}

	static function elasticInOut(t:Float):Float
	{
		if (t <= 0)
			return 0;
		if (t >= 1)
			return 1;
		t = t * 2 - 1;
		var wave:Float = Math.sin((t - 0.1125) * (2 * Math.PI) / 0.45);
		return t < 0 ? -0.5 * Math.pow(2, 10 * t) * wave : Math.pow(2, -10 * t) * wave * 0.5 + 1;
	}

	static function backInOut(t:Float):Float
	{
		var s:Float = 1.70158 * 1.525;
		t *= 2;
		if (t < 1)
			return 0.5 * (t * t * ((s + 1) * t - s));
		t -= 2;
		return 0.5 * (t * t * ((s + 1) * t + s) + 2);
	}
}

/** get_tree() */
class GdTree extends GdObject
{
	public var interp(default, null):GdInterp;

	/** Cuánto duró el cuadro de ahora */
	public var delta(default, null):Float = 0;

	public var frame(default, null):Int = 0;

	/** Los objetos de las clases del script que están en el juego */
	public var instances(default, null):Array<GdInstance> = [];

	var info:ObjectMap<{}, GdNode> = new ObjectMap();
	var timers:Array<GdTimer> = [];
	var tweens:Array<GdTween> = [];
	var deferred:Array<Void->Void> = [];

	public function new(interp:GdInterp)
		this.interp = interp;

	/** Lo de nodo de cualquier objeto: uno del juego, uno de una clase del script, un Timer... */
	public function nodeOf(obj:Dynamic):GdNode
	{
		if (Std.isOfType(obj, GdInstance))
			return (cast obj : GdInstance).node;
		if (Std.isOfType(obj, GdObject))
			return (cast obj : GdObject).node;
		if (obj == null)
			throw 'El nodo es null';
		var node:GdNode = info.get(obj);
		if (node == null)
		{
			node = new GdNode(GdOps.typeName(obj).split('.').pop());
			node.inTree = node.ready = GdHost.platform.isInGame(obj);
			info.set(obj, node);
		}
		return node;
	}

	/** Lo mismo, o null si nunca se usó como nodo. */
	public function knownNode(obj:Dynamic):GdNode
	{
		if (Std.isOfType(obj, GdInstance) || Std.isOfType(obj, GdObject))
			return nodeOf(obj);
		return obj != null ? info.get(obj) : null;
	}

	public function forget(obj:Dynamic):Void
		if (obj != null && !Std.isOfType(obj, GdValue))
			info.remove(obj);

	public function watch(timer:GdTimer):Void
		if (timers.indexOf(timer) < 0)
			timers.push(timer);

	public function createTimer(time:Float):GdTimer
	{
		var timer:GdTimer = new GdTimer();
		timer.ofTree = true;
		timer.waitTime = time;
		timer.timeLeft = time;
		timer.running = true;
		timers.push(timer);
		return timer;
	}

	public function createTween(owner:Dynamic):GdTween
	{
		var tween:GdTween = new GdTween(interp, owner);
		tweens.push(tween);
		return tween;
	}

	/** Al final del cuadro. */
	public function defer(run:Void->Void):Void
		deferred.push(run);

	/** Un cuadro del juego. Primero los _process de los nodos, después los timers y los tweens, como en Godot. */
	public function update(delta:Float):Void
	{
		this.delta = delta;
		frame++;
		flush(); // lo que quedó de los eventos de antes (un queue_free en _ready o en un beat)
		if (node.signals != null)
		{
			emitIfUsed('process_frame');
			emitIfUsed('physics_frame');
		}
		for (instance in instances.copy())
			if (instance.node.inTree && !instance.freed)
				instance.cls.interp.processInstance(instance, delta);
		if (timers.length > 0)
			for (timer in timers.copy())
			{
				try
				{
					if (!timer.update(delta))
						timers.remove(timer);
				}
				catch (e:Dynamic)
				{
					timers.remove(timer);
					interp.report('un timer', e);
				}
			}
		if (tweens.length > 0)
			for (tween in tweens.copy())
			{
				if (tween.isSub)
				{
					tweens.remove(tween);
					continue;
				}
				try
				{
					if (tween.advance(delta) >= 0)
						tweens.remove(tween);
				}
				catch (e:Dynamic)
				{
					tweens.remove(tween);
					interp.report('un tween', e);
				}
			}
		GdHost.platform.update(interp, delta);
		flush();
	}

	function emitIfUsed(name:String):Void
	{
		var signal:GdSignal = node.signals.get(name);
		if (signal != null)
			signal.emit([]);
	}

	/** Hace lo de call_deferred y queue_free. */
	public function flush():Void
	{
		var rounds:Int = 0;
		while (deferred.length > 0 && rounds++ < 100)
		{
			var list:Array<Void->Void> = deferred;
			deferred = [];
			for (run in list)
			{
				try
					run()
				catch (e:Dynamic)
					interp.report('call_deferred', e);
			}
		}
	}

	/** Los nodos de un grupo, en el orden en que entraron. */
	public function group(name:String):Array<Dynamic>
	{
		var out:Array<Dynamic> = [for (instance in instances) if (instance.node.groups.indexOf(name) >= 0) instance];
		for (obj => node in info)
			if (node.groups.indexOf(name) >= 0)
				out.push(obj);
		return out;
	}

	public function dispose():Void
	{
		timers = [];
		tweens = [];
		deferred = [];
		instances = [];
		info = new ObjectMap();
	}

	override public function getField(name:String):Dynamic
	{
		return switch (name)
		{
			case 'root' | 'current_scene': GdHost.platform.root();
			case 'paused': GdHost.platform.isPaused();
			case 'process_frame' | 'physics_frame' | 'idle_frame' | 'node_added' | 'node_removed' | 'tree_changed' | 'scene_changed':
				node.signal(name == 'idle_frame' ? 'process_frame' : name, this);
			default: GdValue.NONE;
		}
	}

	override public function setField(name:String, value:Dynamic):Bool
	{
		if (name != 'paused')
			return false;
		GdHost.platform.setPaused(GdOps.truthy(value));
		return true;
	}

	override public function callMethod(interp:GdInterp, name:String, args:Array<Dynamic>):Dynamic
	{
		switch (name)
		{
			case 'create_timer':
				return createTimer(GdOps.toFloat(args[0]));
			case 'create_tween':
				return createTween(null);
			case 'get_nodes_in_group':
				return group(GdOps.str(args[0]));
			case 'get_first_node_in_group':
				return group(GdOps.str(args[0]))[0];
			case 'has_group':
				return group(GdOps.str(args[0])).length > 0;
			case 'get_node_count_in_group':
				return group(GdOps.str(args[0])).length;
			case 'call_group':
				for (obj in group(GdOps.str(args[0])))
					interp.callMethod(obj, GdOps.str(args[1]), args.slice(2));
			case 'set_group':
				for (obj in group(GdOps.str(args[0])))
					interp.setField(obj, GdOps.str(args[1]), args[2]);
			case 'get_frame':
				return frame;
			case 'get_node_count':
				var count:Int = instances.length;
				for (_ in info)
					count++;
				return count;
			case 'reload_current_scene':
				GdHost.platform.reloadScene();
			case 'change_scene_to_file' | 'change_scene':
				GdHost.platform.changeScene(GdOps.str(args[0]));
			case 'quit':
				GdHost.platform.quit();
			default:
				return GdValue.NONE;
		}
		return null;
	}

	override public function typeName():String
		return 'SceneTree';
}
