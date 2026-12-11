package flux.visualscript;

import flux.visualscript.VsGraph;

/*
 * Flux Engine: los tipos de nodo de Visual Script.
 * - Entradas, Matemática y Ver siguen los BuiltInNodes de VisualScriptEngine (Viktor Kovacs,
 *   MIT, ver LICENSE-VisualScriptEngine.txt): Boolean, Integer/Double, IntegerIncremented,
 *   DoubleIncremented, DoubleDistributed, ListBuilder, Addition, Subtraction, Multiplication,
 *   Division, Abs, Floor, Ceil, Negative, Sqrt, Viewer y MultiLineViewer, con la combinación
 *   de listas de VSE. Flux agrega Texto, Resto, Seno, Coseno, Mínimo, Máximo y Redondear.
 * - Lógica, Juego y Acciones son de Flux.
 */
class VsNodes
{
	/** Las categorías del menú del editor, en orden: [nombre, [tipo, ...]] */
	public static var MENU(default, null):Array<{name:String, types:Array<String>}> = [];

	static var factories:Map<String, Void->VsNode> = new Map();
	static var names:Map<String, String> = new Map();

	public static function create(type:String):VsNode
	{
		init();
		var f = factories.get(type);
		return f != null ? f() : null;
	}

	public static function nameOf(type:String):String
	{
		init();
		return names.exists(type) ? names.get(type) : type;
	}

	static function reg(category:String, type:String, f:Void->VsNode):Void
	{
		// las funciones de init() capturan la variable de la categoría, que cambia de grupo en grupo:
		// la categoría se pone acá, con el valor de este grupo
		var make:Void->VsNode = function() {
			var node:VsNode = f();
			@:privateAccess node.category = category;
			return node;
		};
		factories.set(type, make);
		names.set(type, make().name);
		var group = null;
		for (g in MENU)
			if (g.name == category)
				group = g;
		if (group == null)
		{
			group = {name: category, types: []};
			MENU.push(group);
		}
		group.types.push(type);
	}

	static var ready:Bool = false;

	public static function init():Void
	{
		if (ready)
			return;
		ready = true;

		// ---------- Entradas (BI_InputUINodes) ----------
		var c:String = 'Entradas';
		reg(c, 'booleano', () -> new VsValueNode('booleano', 'Booleano', c, 'bool', false));
		reg(c, 'entero', () -> new VsValueNode('entero', 'Entero', c, 'int', 0));
		reg(c, 'numero', () -> new VsValueNode('numero', 'Número', c, 'number', 0));
		reg(c, 'texto', () -> new VsValueNode('texto', 'Texto', c, 'string', ''));
		reg(c, 'enteros', () -> new VsIncrementedNode('enteros', 'Enteros incrementados', c, true));
		reg(c, 'numeros', () -> new VsIncrementedNode('numeros', 'Números incrementados', c, false));
		reg(c, 'distribuidos', () -> new VsDistributedNode(c));
		reg(c, 'lista', () -> new VsListNode(c));

		// ---------- Matemática (BI_BinaryOperationNodes, BI_UnaryOperationNodes) ----------
		c = 'Matemática';
		reg(c, 'suma', () -> new VsBinaryNode('suma', 'Suma', c, (a, b) -> a + b, true));
		reg(c, 'resta', () -> new VsBinaryNode('resta', 'Resta', c, (a, b) -> a - b, true));
		reg(c, 'multiplicacion', () -> new VsBinaryNode('multiplicacion', 'Multiplicación', c, (a, b) -> a * b, true));
		reg(c, 'division', () -> new VsBinaryNode('division', 'División', c, (a, b) -> a / b, false, 1));
		reg(c, 'resto', () -> new VsBinaryNode('resto', 'Resto', c, (a, b) -> b == 0 ? Math.NaN : a % b, true, 1));
		reg(c, 'minimo', () -> new VsBinaryNode('minimo', 'Mínimo', c, (a, b) -> Math.min(a, b), true));
		reg(c, 'maximo', () -> new VsBinaryNode('maximo', 'Máximo', c, (a, b) -> Math.max(a, b), true));
		reg(c, 'abs', () -> new VsUnaryNode('abs', 'Valor absoluto', c, Math.abs, true));
		reg(c, 'piso', () -> new VsUnaryNode('piso', 'Piso', c, Math.ffloor, true, true));
		reg(c, 'techo', () -> new VsUnaryNode('techo', 'Techo', c, Math.fceil, true, true));
		reg(c, 'redondear', () -> new VsUnaryNode('redondear', 'Redondear', c, Math.fround, true, true));
		reg(c, 'negativo', () -> new VsUnaryNode('negativo', 'Negativo', c, x -> -x, true));
		reg(c, 'raiz', () -> new VsUnaryNode('raiz', 'Raíz cuadrada', c, Math.sqrt, false));
		reg(c, 'seno', () -> new VsUnaryNode('seno', 'Seno', c, Math.sin, false));
		reg(c, 'coseno', () -> new VsUnaryNode('coseno', 'Coseno', c, Math.cos, false));

		// ---------- Lógica ----------
		c = 'Lógica';
		reg(c, 'comparar', () -> new VsCompareNode(c));
		reg(c, 'si', () -> new VsIfNode(c));
		reg(c, 'y', () -> new VsLogicNode('y', 'Y', c, (a, b) -> a && b));
		reg(c, 'o', () -> new VsLogicNode('o', 'O', c, (a, b) -> a || b));
		reg(c, 'no', () -> new VsNotNode(c));
		reg(c, 'cadaN', () -> new VsEveryNode(c));
		reg(c, 'unirTexto', () -> new VsJoinNode(c));

		// ---------- Ver (BI_ViewerUINodes) ----------
		c = 'Ver';
		reg(c, 'visor', () -> new VsViewerNode('visor', 'Visor', c, false));
		reg(c, 'visorLineas', () -> new VsViewerNode('visorLineas', 'Visor de varias líneas', c, true));

		// ---------- Juego: lo que pasa en la canción ----------
		c = 'Juego';
		reg(c, 'beat', () -> new VsGameValue('beat', 'Beat', c, 'beat'));
		reg(c, 'step', () -> new VsGameValue('step', 'Step', c, 'step'));
		reg(c, 'seccion', () -> new VsGameValue('seccion', 'Sección', c, 'section'));
		reg(c, 'tiempo', () -> new VsGameValue('tiempo', 'Tiempo (segundos)', c, 'time'));
		reg(c, 'vida', () -> new VsGameValue('vida', 'Vida', c, 'health'));
		reg(c, 'combo', () -> new VsGameValue('combo', 'Combo', c, 'combo'));
		reg(c, 'puntaje', () -> new VsGameValue('puntaje', 'Puntaje', c, 'score'));
		reg(c, 'pegadas', () -> new VsGameValue('pegadas', 'Notas pegadas', c, 'hits'));
		reg(c, 'fallos', () -> new VsGameValue('fallos', 'Notas falladas', c, 'misses'));

		// ---------- Acciones: lo que el gráfico le hace al juego ----------
		c = 'Acciones';
		reg(c, 'golpeZoom', () -> new VsZoomBumpNode(c));
		reg(c, 'zoomCamara', () -> new VsSetNode('zoomCamara', 'Zoom de la cámara', c, 'defaultZoom', 'zoom', 'Zoom', 0.9));
		reg(c, 'anguloCamara', () -> new VsSetNode('anguloCamara', 'Ángulo de la cámara', c, 'camAngle', 'angulo', 'Grados', 0));
		reg(c, 'alphaHud', () -> new VsSetNode('alphaHud', 'Transparencia del HUD', c, 'hudAlpha', 'alpha', 'Alpha (0 a 1)', 1));
		reg(c, 'animacion', () -> new VsAnimNode(c));
		reg(c, 'mover', () -> new VsMoveNode(c));
		reg(c, 'sumarVida', () -> new VsHealthNode(c));
		reg(c, 'textoPantalla', () -> new VsTextNode(c));
		reg(c, 'eventoPsych', () -> new VsEventNode(c));
		reg(c, 'imprimir', () -> new VsPrintNode(c));
	}

	// ---------- valores ----------

	public static function isNum(v:Dynamic):Bool
		return v != null && !Std.isOfType(v, Bool) && (Std.isOfType(v, Int) || Std.isOfType(v, Float));

	public static function isInt(v:Dynamic):Bool
		return v != null && Std.isOfType(v, Int) && !Std.isOfType(v, Bool);

	/** Un número: Int si es entero y `asInt`, si no Float. */
	public static function mkNum(f:Float, asInt:Bool):Dynamic
	{
		if (asInt && Math.isFinite(f) && Math.ffloor(f) == f && Math.abs(f) <= 2147483647)
			return Std.int(f);
		return f;
	}

	public static function truthy(v:Dynamic):Bool
	{
		if (v == null || v == false)
			return false;
		if (isNum(v))
			return (v : Float) != 0;
		if (Std.isOfType(v, String))
			return (v : String).length > 0;
		return true;
	}

	/** Un valor como texto, para el editor y los textos del juego. */
	public static function format(v:Dynamic, maxItems:Int = 8):String
	{
		if (v == null)
			return '—';
		if (Std.isOfType(v, Bool))
			return (v : Bool) ? 'true' : 'false';
		if (isNum(v))
		{
			var f:Float = v;
			if (Math.isNaN(f))
				return 'NaN';
			if (!Math.isFinite(f))
				return f > 0 ? '∞' : '-∞';
			if (Math.ffloor(f) == f && Math.abs(f) < 1e15)
				return Std.string(Std.int(f) == f ? Std.int(f) : f);
			var r:Float = Math.fround(f * 1000) / 1000;
			return Std.string(r);
		}
		if (Std.isOfType(v, Array))
		{
			var arr:Array<Dynamic> = v;
			var parts:Array<String> = [for (i in 0...Std.int(Math.min(arr.length, maxItems))) format(arr[i], 3)];
			if (arr.length > maxItems)
				parts.push('... (${arr.length})');
			return '[' + parts.join(', ') + ']';
		}
		return Std.string(v);
	}

	/**
	 * Combina valores que pueden ser listas (CombineValues de VSE): con todos sueltos llama una vez;
	 * si hay listas, da una lista con un resultado por combinación. null si algún resultado es null.
	 */
	public static function combine(values:Array<Dynamic>, mode:VsCombination, fn:Array<Dynamic>->Dynamic):Dynamic
	{
		var hasList:Bool = false;
		for (v in values)
			if (Std.isOfType(v, Array))
				hasList = true;
		if (!hasList)
			return fn(values);
		var lists:Array<Array<Dynamic>> = [for (v in values) Std.isOfType(v, Array) ? (v : Array<Dynamic>) : [v]];
		for (l in lists)
			if (l.length == 0)
				return [];
		var out:Array<Dynamic> = [];
		function push(args:Array<Dynamic>):Bool
		{
			var r:Dynamic = fn(args);
			if (r == null)
				return false;
			out.push(r);
			return true;
		}
		switch (mode)
		{
			case Shortest | Longest:
				var n:Int = lists[0].length;
				for (l in lists)
					n = mode == Shortest ? Std.int(Math.min(n, l.length)) : Std.int(Math.max(n, l.length));
				for (i in 0...n)
					if (!push([for (l in lists) l[i < l.length ? i : l.length - 1]]))
						return null;
			default:
				// todas con todas: la última lista cambia más rápido
				var idx:Array<Int> = [for (_ in lists) 0];
				while (true)
				{
					if (!push([for (k in 0...lists.length) lists[k][idx[k]]]))
						return null;
					var k:Int = lists.length - 1;
					while (k >= 0)
					{
						idx[k]++;
						if (idx[k] < lists[k].length)
							break;
						idx[k] = 0;
						k--;
					}
					if (k < 0)
						break;
					if (out.length > 100000)
						return null;
				}
		}
		return out;
	}
}

// ---------- Entradas ----------

/** Booleano, Entero, Número y Texto: lo que se escribe en el nodo (o lo que le llega). */
class VsValueNode extends VsNode
{
	var kind:String;

	public function new(type:String, name:String, category:String, kind:String, value:Dynamic)
	{
		super(type, name, category);
		this.kind = kind;
		addInput('valor', 'Valor', value, kind);
		addOutput('valor', 'Valor');
	}

	override public function calculate(host:VsHost):Dynamic
	{
		var v:Dynamic = input('valor', host);
		if (Std.isOfType(v, Array))
			return v;
		return switch (kind)
		{
			case 'bool': VsNodes.truthy(v);
			case 'int': VsNodes.isNum(v) ? Std.int((v : Float)) : null;
			case 'number': VsNodes.isNum(v) ? v : null;
			default: v == null ? '' : VsNodes.format(v);
		}
	}
}

/** Enteros y Números incrementados (IntegerIncremented, DoubleIncremented): inicio, paso, cantidad. */
class VsIncrementedNode extends VsNode
{
	var ints:Bool;

	public function new(type:String, name:String, category:String, ints:Bool)
	{
		super(type, name, category);
		this.ints = ints;
		var kind:String = ints ? 'int' : 'number';
		addInput('inicio', 'Inicio', 0, kind);
		addInput('paso', 'Paso', 1, kind);
		addInput('cantidad', 'Cantidad', 10, 'int');
		addOutput('lista', 'Lista');
	}

	override public function calculate(host:VsHost):Dynamic
	{
		var start:Dynamic = input('inicio', host);
		var step:Dynamic = input('paso', host);
		var count:Dynamic = input('cantidad', host);
		if (!VsNodes.isNum(start) || !VsNodes.isNum(step) || !VsNodes.isNum(count))
			return null;
		var n:Int = Std.int(Math.max(0, Math.min(10000, (count : Float))));
		return [for (i in 0...n) VsNodes.mkNum((start : Float) + i * (step : Float), ints)];
	}
}

/** Números distribuidos (DoubleDistributed): de inicio a fin en `cantidad` pasos iguales. */
class VsDistributedNode extends VsNode
{
	public function new(category:String)
	{
		super('distribuidos', 'Números distribuidos', category);
		addInput('inicio', 'Inicio', 0);
		addInput('fin', 'Fin', 1);
		addInput('cantidad', 'Cantidad', 10, 'int');
		addOutput('lista', 'Lista');
	}

	override public function calculate(host:VsHost):Dynamic
	{
		var a:Dynamic = input('inicio', host);
		var b:Dynamic = input('fin', host);
		var count:Dynamic = input('cantidad', host);
		if (!VsNodes.isNum(a) || !VsNodes.isNum(b) || !VsNodes.isNum(count) || (count : Float) < 2)
			return null;
		var n:Int = Std.int(Math.min(10000, (count : Float)));
		return [for (i in 0...n) (a : Float) + ((b : Float) - (a : Float)) * i / (n - 1)];
	}
}

/** Lista (ListBuilder): todo lo que le llega, en una lista. */
class VsListNode extends VsNode
{
	public function new(category:String)
	{
		super('lista', 'Lista', category);
		addInput('valores', 'Valores', null, 'any', Multiple);
		addOutput('lista', 'Lista');
	}

	override public function calculate(host:VsHost):Dynamic
	{
		var v:Dynamic = input('valores', host);
		return Std.isOfType(v, Array) ? v : (v == null ? [] : [v]);
	}
}

// ---------- Matemática ----------

class VsBinaryNode extends VsNode
{
	var op:(Float, Float) -> Float;
	var intResult:Bool;

	public function new(type:String, name:String, category:String, op:(Float, Float) -> Float, intResult:Bool, bDefault:Float = 0)
	{
		super(type, name, category);
		this.op = op;
		this.intResult = intResult;
		combines = true;
		addInput('a', 'A', 0);
		addInput('b', 'B', bDefault);
		addOutput('resultado', 'Resultado');
	}

	override public function calculate(host:VsHost):Dynamic
	{
		return VsNodes.combine([input('a', host), input('b', host)], combination, function(v) {
			if (!VsNodes.isNum(v[0]) || !VsNodes.isNum(v[1]))
				return null;
			var r:Float = op(v[0], v[1]);
			if (Math.isNaN(r))
				return null;
			return VsNodes.mkNum(r, intResult && VsNodes.isInt(v[0]) && VsNodes.isInt(v[1]));
		});
	}
}

class VsUnaryNode extends VsNode
{
	var op:Float->Float;
	var keepInt:Bool;
	var alwaysInt:Bool;

	public function new(type:String, name:String, category:String, op:Float->Float, keepInt:Bool, alwaysInt:Bool = false)
	{
		super(type, name, category);
		this.op = op;
		this.keepInt = keepInt;
		this.alwaysInt = alwaysInt;
		combines = true;
		addInput('x', 'X', 0);
		addOutput('resultado', 'Resultado');
	}

	override public function calculate(host:VsHost):Dynamic
	{
		return VsNodes.combine([input('x', host)], combination, function(v) {
			if (!VsNodes.isNum(v[0]))
				return null;
			var r:Float = op(v[0]);
			if (Math.isNaN(r))
				return null;
			return VsNodes.mkNum(r, alwaysInt || (keepInt && VsNodes.isInt(v[0])));
		});
	}
}

// ---------- Lógica ----------

class VsCompareNode extends VsNode
{
	public function new(category:String)
	{
		super('comparar', 'Comparar', category);
		combines = true;
		addInput('a', 'A', 0, 'number');
		addInput('operador', 'Operador', '==', 'string');
		addInput('b', 'B', 0, 'number');
		addOutput('resultado', 'Resultado');
	}

	override public function calculate(host:VsHost):Dynamic
	{
		var op:Dynamic = input('operador', host);
		return VsNodes.combine([input('a', host), input('b', host)], combination, function(v) {
			var a:Dynamic = v[0];
			var b:Dynamic = v[1];
			if (VsNodes.isNum(a) && VsNodes.isNum(b))
			{
				var x:Float = a;
				var y:Float = b;
				return switch (Std.string(op))
				{
					case '!=': x != y;
					case '<': x < y;
					case '>': x > y;
					case '<=': x <= y;
					case '>=': x >= y;
					default: x == y;
				}
			}
			var sa:String = VsNodes.format(a);
			var sb:String = VsNodes.format(b);
			return switch (Std.string(op))
			{
				case '!=': sa != sb;
				case '<': sa < sb;
				case '>': sa > sb;
				case '<=': sa <= sb;
				case '>=': sa >= sb;
				default: sa == sb;
			}
		});
	}
}

class VsIfNode extends VsNode
{
	public function new(category:String)
	{
		super('si', 'Si', category);
		addInput('condicion', 'Condición', true, 'bool');
		addInput('si', 'Si es verdad', 1, 'number');
		addInput('sino', 'Si no', 0, 'number');
		addOutput('resultado', 'Resultado');
	}

	override public function calculate(host:VsHost):Dynamic
		return VsNodes.truthy(input('condicion', host)) ? input('si', host) : input('sino', host);
}

class VsLogicNode extends VsNode
{
	var op:(Bool, Bool) -> Bool;

	public function new(type:String, name:String, category:String, op:(Bool, Bool) -> Bool)
	{
		super(type, name, category);
		this.op = op;
		combines = true;
		addInput('a', 'A', false, 'bool');
		addInput('b', 'B', false, 'bool');
		addOutput('resultado', 'Resultado');
	}

	override public function calculate(host:VsHost):Dynamic
		return VsNodes.combine([input('a', host), input('b', host)], combination, v -> op(VsNodes.truthy(v[0]), VsNodes.truthy(v[1])));
}

class VsNotNode extends VsNode
{
	public function new(category:String)
	{
		super('no', 'No', category);
		combines = true;
		addInput('a', 'A', false, 'bool');
		addOutput('resultado', 'Resultado');
	}

	override public function calculate(host:VsHost):Dynamic
		return VsNodes.combine([input('a', host)], combination, v -> !VsNodes.truthy(v[0]));
}

/** Cada N: si el valor es múltiplo de N (con un Beat: cada N beats). */
class VsEveryNode extends VsNode
{
	public function new(category:String)
	{
		super('cadaN', 'Cada N', category);
		combines = true;
		addInput('valor', 'Valor', 0, 'int');
		addInput('n', 'N', 4, 'int');
		addOutput('resultado', 'Resultado');
	}

	override public function calculate(host:VsHost):Dynamic
	{
		return VsNodes.combine([input('valor', host), input('n', host)], combination, function(v) {
			if (!VsNodes.isNum(v[0]) || !VsNodes.isNum(v[1]) || (v[1] : Float) == 0)
				return null;
			return Std.int((v[0] : Float)) % Std.int((v[1] : Float)) == 0;
		});
	}
}

class VsJoinNode extends VsNode
{
	public function new(category:String)
	{
		super('unirTexto', 'Unir textos', category);
		combines = true;
		addInput('a', 'A', '', 'string');
		addInput('b', 'B', '', 'string');
		addOutput('texto', 'Texto');
	}

	override public function calculate(host:VsHost):Dynamic
		return VsNodes.combine([input('a', host), input('b', host)], combination,
			v -> (v[0] == null ? '' : VsNodes.format(v[0])) + (v[1] == null ? '' : VsNodes.format(v[1])));
}

// ---------- Ver ----------

/** Visor (ViewerNode y MultiLineViewerNode de VSE): muestra lo que le llega y lo deja pasar. */
class VsViewerNode extends VsNode
{
	public var multiLine(default, null):Bool;

	public function new(type:String, name:String, category:String, multiLine:Bool)
	{
		super(type, name, category);
		this.multiLine = multiLine;
		forceCalculated = true;
		addInput('valor', 'Valor', null, 'any');
		addOutput('valor', 'Valor');
	}

	override public function calculate(host:VsHost):Dynamic
		return input('valor', host);

	override public function process(value:Dynamic, host:VsHost):Void
	{
		if (multiLine && Std.isOfType(value, Array))
		{
			var arr:Array<Dynamic> = value;
			var lines:Array<String> = [for (i in 0...Std.int(Math.min(arr.length, 10))) '${i + 1}. ' + VsNodes.format(arr[i], 4)];
			if (arr.length > 10)
				lines.push('... (${arr.length})');
			info = lines.length > 0 ? lines.join('\n') : '(vacía)';
		}
		else
			info = VsNodes.format(value);
	}
}

// ---------- Juego ----------

/** Un valor de la canción (Beat, Vida, Combo...): el juego lo actualiza en cada frame. */
class VsGameValue extends VsNode
{
	public var what(default, null):String;

	public function new(type:String, name:String, category:String, what:String)
	{
		super(type, name, category);
		this.what = what;
		addOutput('valor', 'Valor');
	}

	override public function calculate(host:VsHost):Dynamic
		return host != null ? host.get(what) : null;
}

// ---------- Acciones ----------

/** Una acción que se hace cuando cambia el disparador (se arma con el primer valor, sin hacer nada). */
class VsTriggerNode extends VsNode
{
	var last:Dynamic = null;
	var armed:Bool = false;
	public var fired(default, null):Int = 0;

	public function new(type:String, name:String, category:String)
	{
		super(type, name, category);
		forceCalculated = true;
	}

	/** Si hay que hacer la acción: el disparador cambió y no es null ni false. */
	function triggered(trigger:Dynamic):Bool
	{
		var changed:Bool = !armed || VsNodes.format(trigger) != VsNodes.format(last);
		var first:Bool = !armed;
		armed = true;
		last = trigger;
		if (!changed || first)
			return false;
		return trigger != null && trigger != false;
	}

	override public function reset():Void
	{
		last = null;
		armed = false;
		fired = 0;
	}

	override public function calculate(host:VsHost):Dynamic
		return input('disparador', host);

	function fire():Void
		fired++;
}

class VsZoomBumpNode extends VsTriggerNode
{
	public function new(category:String)
	{
		super('golpeZoom', 'Golpe de zoom', category);
		addInput('disparador', 'Disparador', null, 'any');
		addInput('juego', 'Zoom del juego', 0.015);
		addInput('hud', 'Zoom del HUD', 0.03);
	}

	override public function process(value:Dynamic, host:VsHost):Void
	{
		if (!triggered(value))
			return;
		fire();
		var game:Dynamic = input('juego', host);
		var hud:Dynamic = input('hud', host);
		info = 'zoom +${VsNodes.format(game)} / HUD +${VsNodes.format(hud)} (x$fired)';
		if (host != null)
			host.act('zoomBump', [game, hud], this);
	}
}

/** Zoom, ángulo y alpha: se ponen cuando cambia el valor. */
class VsSetNode extends VsNode
{
	var action:String;
	var lastText:String = null;

	public function new(type:String, name:String, category:String, action:String, slot:String, label:String, value:Float)
	{
		super(type, name, category);
		this.action = action;
		forceCalculated = true;
		addInput(slot, label, value);
	}

	override public function calculate(host:VsHost):Dynamic
		return input(inputs[0].id, host);

	override public function process(value:Dynamic, host:VsHost):Void
	{
		if (!VsNodes.isNum(value))
		{
			info = 'necesita un número';
			return;
		}
		var text:String = VsNodes.format(value);
		info = '= $text';
		if (text == lastText)
			return;
		lastText = text;
		if (host != null)
			host.act(action, [value], this);
	}

	override public function reset():Void
		lastText = null;
}

class VsAnimNode extends VsTriggerNode
{
	public function new(category:String)
	{
		super('animacion', 'Animación', category);
		addInput('disparador', 'Disparador', null, 'any');
		addInput('personaje', 'Personaje', 'bf', 'character');
		addInput('animacion', 'Animación', 'hey', 'string');
	}

	override public function process(value:Dynamic, host:VsHost):Void
	{
		if (!triggered(value))
			return;
		fire();
		var who:String = VsNodes.format(input('personaje', host));
		var anim:String = VsNodes.format(input('animacion', host));
		info = '$who: $anim (x$fired)';
		if (host != null)
			host.act('anim', [who, anim], this);
	}
}

class VsMoveNode extends VsNode
{
	var lastText:String = null;

	public function new(category:String)
	{
		super('mover', 'Mover personaje', category);
		forceCalculated = true;
		addInput('personaje', 'Personaje', 'bf', 'character');
		addInput('x', 'X (desde su lugar)', 0);
		addInput('y', 'Y (desde su lugar)', 0);
	}

	override public function calculate(host:VsHost):Dynamic
		return [input('personaje', host), input('x', host), input('y', host)];

	override public function process(value:Dynamic, host:VsHost):Void
	{
		var v:Array<Dynamic> = value;
		if (!VsNodes.isNum(v[1]) || !VsNodes.isNum(v[2]))
		{
			info = 'X e Y tienen que ser números';
			return;
		}
		var text:String = VsNodes.format(v);
		info = '${VsNodes.format(v[0])}: ${VsNodes.format(v[1])}, ${VsNodes.format(v[2])}';
		if (text == lastText)
			return;
		lastText = text;
		if (host != null)
			host.act('move', [VsNodes.format(v[0]), v[1], v[2]], this);
	}

	override public function reset():Void
		lastText = null;
}

class VsHealthNode extends VsTriggerNode
{
	public function new(category:String)
	{
		super('sumarVida', 'Sumar vida', category);
		addInput('disparador', 'Disparador', null, 'any');
		addInput('cantidad', 'Cantidad', 0.1);
	}

	override public function process(value:Dynamic, host:VsHost):Void
	{
		if (!triggered(value))
			return;
		var amount:Dynamic = input('cantidad', host);
		if (!VsNodes.isNum(amount))
			return;
		fire();
		info = 'vida ${(amount : Float) >= 0 ? "+" : ""}${VsNodes.format(amount)} (x$fired)';
		if (host != null)
			host.act('healthAdd', [amount], this);
	}
}

class VsTextNode extends VsNode
{
	var lastText:String = null;

	public function new(category:String)
	{
		super('textoPantalla', 'Texto en pantalla', category);
		forceCalculated = true;
		addInput('texto', 'Texto', 'Hola', 'string');
		addInput('x', 'X', 20);
		addInput('y', 'Y', 120);
		addInput('tamano', 'Tamaño', 24, 'int');
	}

	override public function calculate(host:VsHost):Dynamic
		return [input('texto', host), input('x', host), input('y', host), input('tamano', host)];

	override public function process(value:Dynamic, host:VsHost):Void
	{
		var v:Array<Dynamic> = value;
		var text:String = v[0] == null ? '' : VsNodes.format(v[0], 20);
		info = '"$text"';
		var key:String = VsNodes.format(v, 25);
		if (key == lastText)
			return;
		lastText = key;
		if (host != null)
			host.act('text', [text, VsNodes.isNum(v[1]) ? v[1] : 0, VsNodes.isNum(v[2]) ? v[2] : 0, VsNodes.isNum(v[3]) ? v[3] : 24], this);
	}

	override public function reset():Void
		lastText = null;
}

class VsEventNode extends VsTriggerNode
{
	public function new(category:String)
	{
		super('eventoPsych', 'Evento de Psych', category);
		addInput('disparador', 'Disparador', null, 'any');
		addInput('nombre', 'Evento', 'Hey!', 'string');
		addInput('valor1', 'Valor 1', '', 'string');
		addInput('valor2', 'Valor 2', '', 'string');
	}

	override public function process(value:Dynamic, host:VsHost):Void
	{
		if (!triggered(value))
			return;
		fire();
		var name:String = VsNodes.format(input('nombre', host));
		var v1:Dynamic = input('valor1', host);
		var v2:Dynamic = input('valor2', host);
		info = '$name (x$fired)';
		if (host != null)
			host.act('event', [name, v1 == null ? '' : VsNodes.format(v1), v2 == null ? '' : VsNodes.format(v2)], this);
	}
}

class VsPrintNode extends VsNode
{
	var lastText:String = null;

	public function new(category:String)
	{
		super('imprimir', 'Mostrar en debug', category);
		forceCalculated = true;
		addInput('valor', 'Valor', null, 'any');
	}

	override public function calculate(host:VsHost):Dynamic
		return input('valor', host);

	override public function process(value:Dynamic, host:VsHost):Void
	{
		var text:String = VsNodes.format(value, 20);
		info = text;
		if (text == lastText)
			return;
		lastText = text;
		if (host != null && value != null)
			host.act('print', [text], this);
	}

	override public function reset():Void
		lastText = null;
}
