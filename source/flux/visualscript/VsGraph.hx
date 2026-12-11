package flux.visualscript;

/*
 * Flux Engine: el motor de Visual Script, basado en VisualScriptEngine de Viktor Kovacs
 * (https://github.com/kovacsv/VisualScriptEngine, licencia MIT: ver LICENSE-VisualScriptEngine.txt
 * en esta carpeta). Sigue su NodeEngine (NE_Node, NE_NodeManager, NE_InputSlot, NE_ValueCombination):
 * - cada nodo calcula un valor con lo que le llega por sus entradas;
 * - una entrada sin conectar usa su valor por defecto; con conexión Single recibe un valor y con
 *   Multiple la lista de todos los que le llegan;
 * - el valor queda guardado hasta que cambia algo de lo que depende (InvalidateValue), y no se
 *   puede conectar algo que forme un ciclo;
 * - con listas, las operaciones combinan los valores: la más corta, la más larga o todas con todas.
 * Hecho de cero en Haxe. Lo que agrega Flux: los nodos del juego, que leen el juego (VsHost) y
 * hacen cosas cuando cambia lo que les llega (las acciones), y el archivo .vscript en JSON.
 */

/** Cuántas conexiones acepta una entrada (OutputSlotConnectionMode de VSE). */
enum abstract VsConnMode(Int) from Int to Int
{
	var Single = 1;
	var Multiple = 2;
}

/** Cómo se combinan las listas (ValueCombinationMode de VSE). */
enum abstract VsCombination(Int) from Int to Int
{
	var Shortest = 0;
	var Longest = 1;
	var CrossProduct = 2;
}

/** Lo que una gráfica puede pedirle al juego (FluxVisualScript) o al editor (que solo muestra). */
interface VsHost
{
	/** Un valor del juego: beat, step, time, health, combo, score, hits, misses. */
	function get(what:String):Dynamic;

	/** Hacer algo en el juego: zoomBump, defaultZoom, hudAlpha, camAngle, anim, move, health, text, event, print. */
	function act(action:String, args:Array<Dynamic>, node:VsNode):Void;
}

class VsInputSlot
{
	public var id(default, null):String;
	public var name(default, null):String;
	public var defaultValue:Dynamic;
	public var mode(default, null):VsConnMode;

	/** Qué se puede escribir en el editor: number, int, bool, string, character o any (nada) */
	public var kind(default, null):String;

	public function new(id:String, name:String, defaultValue:Dynamic, kind:String, mode:VsConnMode)
	{
		this.id = id;
		this.name = name;
		this.defaultValue = defaultValue;
		this.kind = kind;
		this.mode = mode;
	}
}

class VsOutputSlot
{
	public var id(default, null):String;
	public var name(default, null):String;

	public function new(id:String, name:String)
	{
		this.id = id;
		this.name = name;
	}
}

class VsConnection
{
	public var from:VsNode;
	public var fromSlot:String;
	public var to:VsNode;
	public var toSlot:String;

	public function new(from:VsNode, fromSlot:String, to:VsNode, toSlot:String)
	{
		this.from = from;
		this.fromSlot = fromSlot;
		this.to = to;
		this.toSlot = toSlot;
	}
}

/** Un nodo. Los tipos están en VsNodes. */
class VsNode
{
	public var id:Int = 0;
	public var type(default, null):String;
	public var name(default, null):String;
	public var category(default, null):String;
	public var x:Float = 0;
	public var y:Float = 0;
	public var inputs(default, null):Array<VsInputSlot> = [];
	public var outputs(default, null):Array<VsOutputSlot> = [];
	public var combination:VsCombination = Longest;

	/** Apagado (la función Enable/Disable de VSE): no calcula y da null. */
	public var enabled:Bool = true;

	/** Se calcula aunque nadie use su valor (visores y acciones: IsForceCalculated de VSE). */
	public var forceCalculated(default, null):Bool = false;

	/** Si usa listas (para mostrar el modo de combinación en el editor). */
	public var combines(default, null):Bool = false;

	public var graph:VsGraph;

	/** El último valor calculado (NodeValueCache de VSE). */
	public var value:Dynamic = null;
	public var calculated:Bool = false;
	var calculating:Bool = false;

	/** Lo que muestra el editor abajo del nodo (el valor o lo último que hizo). */
	public var info:String = null;

	public function new(type:String, name:String, category:String)
	{
		this.type = type;
		this.name = name;
		this.category = category;
	}

	function addInput(id:String, name:String, defaultValue:Dynamic, kind:String = 'number', mode:VsConnMode = Single):VsInputSlot
	{
		var slot:VsInputSlot = new VsInputSlot(id, name, defaultValue, kind, mode);
		inputs.push(slot);
		return slot;
	}

	function addOutput(id:String, name:String):VsOutputSlot
	{
		var slot:VsOutputSlot = new VsOutputSlot(id, name);
		outputs.push(slot);
		return slot;
	}

	public function getInput(id:String):VsInputSlot
	{
		for (s in inputs)
			if (s.id == id)
				return s;
		return null;
	}

	public function getOutput(id:String):VsOutputSlot
	{
		for (s in outputs)
			if (s.id == id)
				return s;
		return null;
	}

	/** Lo que llega por una entrada (EvaluateInputSlot de VSE). */
	function input(id:String, host:VsHost):Dynamic
		return graph.evaluateInput(this, id, host);

	/** El valor del nodo con lo que le llega. null es "sin valor" (en VSE el nodo queda en error). */
	public function calculate(host:VsHost):Dynamic
		return null;

	/** Para las acciones y los visores: qué hacer con el valor nuevo (ProcessCalculatedValue de VSE). */
	public function process(value:Dynamic, host:VsHost):Void {}

	/** Lo que guarda aparte de los valores por defecto. */
	public function saveExtra():Dynamic
		return null;

	public function loadExtra(data:Dynamic):Void {}

	/** El nodo vuelve a empezar (al cargar una canción): las acciones olvidan su último disparo. */
	public function reset():Void {}

	@:allow(flux.visualscript.VsGraph)
	function evaluate(host:VsHost):Dynamic
	{
		if (calculated)
			return value;
		if (calculating)
			return null; // no pasa: connect no deja hacer ciclos
		calculating = true;
		var v:Dynamic = null;
		try
		{
			v = enabled ? calculate(host) : null;
		}
		catch (e:Dynamic)
		{
			calculating = false;
			throw e;
		}
		calculating = false;
		value = v;
		calculated = true;
		return v;
	}
}

class VsGraph
{
	public var nodes(default, null):Array<VsNode> = [];
	public var connections(default, null):Array<VsConnection> = [];

	var nextId:Int = 1;

	public function new() {}

	public function add(node:VsNode, x:Float, y:Float, ?id:Int):VsNode
	{
		node.id = id != null ? id : nextId;
		if (node.id >= nextId)
			nextId = node.id + 1;
		node.x = x;
		node.y = y;
		node.graph = this;
		nodes.push(node);
		return node;
	}

	public function remove(node:VsNode):Void
	{
		var downstream:Array<VsNode> = [for (c in connections) if (c.from == node) c.to];
		connections = [for (c in connections) if (c.from != node && c.to != node) c];
		nodes.remove(node);
		for (n in downstream)
			invalidate(n);
	}

	public function find(id:Int):VsNode
	{
		for (n in nodes)
			if (n.id == id)
				return n;
		return null;
	}

	/** Las conexiones que llegan a una entrada. */
	public function sourcesOf(node:VsNode, slotId:String):Array<VsConnection>
		return [for (c in connections) if (c.to == node && c.toSlot == slotId) c];

	public function isConnected(node:VsNode, slotId:String):Bool
	{
		for (c in connections)
			if (c.to == node && c.toSlot == slotId)
				return true;
		return false;
	}

	/** Si `node` depende de `other` (por alguna entrada, directa o no). */
	public function dependsOn(node:VsNode, other:VsNode):Bool
	{
		var seen:Array<VsNode> = [];
		var stack:Array<VsNode> = [node];
		while (stack.length > 0)
		{
			var n:VsNode = stack.pop();
			if (n == other)
				return true;
			if (seen.indexOf(n) >= 0)
				continue;
			seen.push(n);
			for (c in connections)
				if (c.to == n)
					stack.push(c.from);
		}
		return false;
	}

	/** CanConnectOutputSlotToInputSlot de VSE: sin ciclos ni el mismo nodo. */
	public function canConnect(from:VsNode, fromSlot:String, to:VsNode, toSlot:String):Bool
	{
		if (from == null || to == null || from == to)
			return false;
		if (from.getOutput(fromSlot) == null || to.getInput(toSlot) == null)
			return false;
		for (c in connections)
			if (c.from == from && c.fromSlot == fromSlot && c.to == to && c.toSlot == toSlot)
				return false;
		// si from ya depende de to, conectarlos cerraría un ciclo
		return !dependsOn(from, to);
	}

	public function connect(from:VsNode, fromSlot:String, to:VsNode, toSlot:String):Bool
	{
		if (!canConnect(from, fromSlot, to, toSlot))
			return false;
		var slot:VsInputSlot = to.getInput(toSlot);
		if (slot.mode == Single)
			connections = [for (c in connections) if (!(c.to == to && c.toSlot == toSlot)) c];
		connections.push(new VsConnection(from, fromSlot, to, toSlot));
		invalidate(to);
		return true;
	}

	public function disconnect(c:VsConnection):Void
	{
		if (connections.remove(c))
			invalidate(c.to);
	}

	/** Lo que llega a una entrada: el valor por defecto, el valor conectado o (Multiple) la lista de todos. */
	public function evaluateInput(node:VsNode, slotId:String, host:VsHost):Dynamic
	{
		var slot:VsInputSlot = node.getInput(slotId);
		if (slot == null)
			return null;
		var sources:Array<VsConnection> = sourcesOf(node, slotId);
		if (sources.length == 0)
			return slot.defaultValue;
		if (slot.mode == Single)
			return sources[0].from.evaluate(host);
		// Multiple: todos los valores en una lista (las listas se juntan)
		var out:Array<Dynamic> = [];
		for (c in sources)
		{
			var v:Dynamic = c.from.evaluate(host);
			if (Std.isOfType(v, Array))
				for (x in (v : Array<Dynamic>))
					out.push(x);
			else if (v != null)
				out.push(v);
		}
		return out;
	}

	/** El nodo y todo lo que depende de él tienen que volver a calcular (InvalidateNodeValue de VSE). */
	public function invalidate(node:VsNode):Void
	{
		var stack:Array<VsNode> = [node];
		while (stack.length > 0)
		{
			var n:VsNode = stack.pop();
			if (!n.calculated && n != node)
				continue; // lo de abajo ya estaba para calcular
			n.calculated = false;
			n.value = null;
			for (c in connections)
				if (c.from == n)
					stack.push(c.to);
		}
	}

	public function invalidateAll():Void
		for (n in nodes)
		{
			n.calculated = false;
			n.value = null;
		}

	/** El valor de un nodo (calcula lo que haga falta). */
	public function evaluate(node:VsNode, host:VsHost):Dynamic
		return node.evaluate(host);

	/** Calcula los visores y las acciones que quedaron sin calcular, y les pasa su valor. */
	public function update(host:VsHost):Void
	{
		for (n in nodes)
			if (n.forceCalculated && !n.calculated)
				n.process(n.evaluate(host), host);
	}

	// ---------- archivo .vscript ----------

	public function toJson():Dynamic
	{
		var outNodes:Array<Dynamic> = [];
		for (n in nodes)
		{
			var values:Dynamic = {};
			for (s in n.inputs)
				if (s.kind != 'any')
					Reflect.setField(values, s.id, s.defaultValue);
			var data:Dynamic = {
				id: n.id,
				type: n.type,
				x: Math.round(n.x),
				y: Math.round(n.y),
				values: values
			};
			if (!n.enabled)
				data.enabled = false;
			if (n.combines && n.combination != Longest)
				data.combination = (n.combination : Int);
			var extra:Dynamic = n.saveExtra();
			if (extra != null)
				data.extra = extra;
			outNodes.push(data);
		}
		return {
			flux: 'visualscript',
			version: 1,
			nodes: outNodes,
			connections: [
				for (c in connections)
					{
						from: c.from.id,
						fromSlot: c.fromSlot,
						to: c.to.id,
						toSlot: c.toSlot
					}
			]
		};
	}

	public function stringify():String
		return haxe.Json.stringify(toJson(), null, '\t');

	/** Lee un .vscript. Los nodos que esta versión no conoce se saltean (y se avisa en warnings). */
	public static function parse(text:String, ?warnings:Array<String>):VsGraph
	{
		var data:Dynamic = haxe.Json.parse(text);
		if (data == null || data.nodes == null)
			throw 'No es un archivo de Visual Script (falta "nodes")';
		var graph:VsGraph = new VsGraph();
		for (d in (data.nodes : Array<Dynamic>))
		{
			var node:VsNode = VsNodes.create(d.type);
			if (node == null)
			{
				if (warnings != null)
					warnings.push('Nodo desconocido: ${d.type}');
				continue;
			}
			if (d.values != null)
				for (s in node.inputs)
					if (Reflect.hasField(d.values, s.id))
						s.defaultValue = Reflect.field(d.values, s.id);
			if (d.enabled == false)
				node.enabled = false;
			if (d.combination != null)
				node.combination = (d.combination : Int);
			if (d.extra != null)
				node.loadExtra(d.extra);
			graph.add(node, d.x, d.y, d.id);
		}
		if (data.connections != null)
			for (c in (data.connections : Array<Dynamic>))
			{
				var from:VsNode = graph.find(c.from);
				var to:VsNode = graph.find(c.to);
				if (!graph.connect(from, c.fromSlot, to, c.toSlot) && warnings != null)
					warnings.push('No se pudo conectar ${c.from}.${c.fromSlot} con ${c.to}.${c.toSlot}');
			}
		return graph;
	}
}
