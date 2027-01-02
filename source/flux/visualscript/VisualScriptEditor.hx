package flux.visualscript;

#if VISUALSCRIPT_ALLOWED
import backend.ui.PsychUIButton;
import backend.ui.PsychUIInputText;
import flixel.FlxCamera;
import flux.visualscript.VsGraph;
import flux.visualscript.VsNodes;
import openfl.display.Graphics;
import openfl.display.Shape;
import openfl.display.Sprite;
import openfl.text.TextField;
import openfl.text.TextFieldAutoSize;
import openfl.text.TextFormat;
import states.editors.MasterEditorMenu;

/**
 * Flux Engine: el editor de Visual Script (menú de editores, tecla 7 > Visual Script Editor).
 * Sigue el NodeUIEngine de VisualScriptEngine (Viktor Kovacs, MIT, ver
 * LICENSE-VisualScriptEngine.txt): los colores de su skin (NUIE_SkinParams), los nodos con las
 * entradas a la izquierda y las salidas a la derecha, conectar arrastrando de una salida a una
 * entrada (o al revés), arrastrar una entrada conectada para desconectarla, el menú para crear
 * nodos, seleccionar con un rectángulo, deshacer y los visores. Hecho de cero en Haxe con OpenFL.
 *
 * Mientras se edita, el gráfico corre con una canción de prueba (120 BPM), así los visores y
 * las acciones muestran lo que harían.
 */
class VisualScriptEditor extends MusicBeatState implements VsHost
{
	// los colores de la skin de VSE (NUIE_SkinParams.cpp)
	static inline var COLOR_BG:Int = 0xFAFAFA;
	static inline var COLOR_GRID:Int = 0xE9E9E9;
	static inline var COLOR_LINE:Int = 0x263238;
	static inline var COLOR_HEADER:Int = 0x297FFF;
	static inline var COLOR_ERROR:Int = 0xC75050;
	static inline var COLOR_HEADER_TEXT:Int = 0xFAFAFA;
	static inline var COLOR_CONTENT:Int = 0xECECEC;
	static inline var COLOR_SLOT:Int = 0xF6F6F6;
	static inline var COLOR_TEXT:Int = 0x000000;
	static inline var COLOR_SELECT:Int = 0x297FFF;
	static inline var COLOR_DISABLED:Int = 0x008AB8;
	static inline var COLOR_VALUE:Int = 0x556070;

	// de Flux: los nodos del juego y las acciones con otro color
	static inline var COLOR_GAME:Int = 0xE08A1E;
	static inline var COLOR_ACTION:Int = 0x8E44AD;

	static inline var HEADER_H:Float = 24;
	static inline var ROW_H:Float = 20;
	static inline var INFO_H:Float = 16;
	static inline var MIN_W:Float = 150;
	static inline var SLOT_R:Float = 5;
	static inline var MENU_W:Float = 190;
	static inline var MENU_ITEM_H:Float = 22;

	var graph:VsGraph;
	var camNodes:FlxCamera;
	var camUI:FlxCamera;

	var root:Sprite;
	var bgShape:Shape;
	var world:Sprite;
	var gfx:Shape;
	var labelLayer:Sprite;
	var overlay:Shape;
	var menuLabels:Sprite;
	var labels:Array<TextField> = [];
	var usedLabels:Int = 0;
	var fontName:String = '_sans';
	var measure:TextField;

	var zoom:Float = 1;
	var panX:Float = 60;
	var panY:Float = 70;
	var dirty:Bool = true;

	var selected:Array<VsNode> = [];
	var lastInfo:Map<VsNode, String> = new Map();

	// arrastrar
	static inline var DRAG_NONE:Int = 0;
	static inline var DRAG_MOVE:Int = 1;
	static inline var DRAG_PAN:Int = 2;
	static inline var DRAG_FROM_OUTPUT:Int = 3;
	static inline var DRAG_FROM_INPUT:Int = 4;
	static inline var DRAG_RECT:Int = 5;

	var drag:Int = DRAG_NONE;
	var dragNode:VsNode;
	var dragSlot:String;
	var dragStartX:Float = 0;
	var dragStartY:Float = 0;
	var dragMoved:Bool = false;
	var rightDown:Bool = false;
	var rightStartX:Float = 0;
	var rightStartY:Float = 0;
	var lastClickTime:Float = -1;
	var lastClickX:Float = 0;
	var lastClickY:Float = 0;
	var dragSnapshot:String = null;

	// menú
	var menuOpen:Bool = false;
	var menuX:Float = 0;
	var menuY:Float = 0;
	var menuWorldX:Float = 0;
	var menuWorldY:Float = 0;
	var menuNode:VsNode = null;
	var menuItems:Array<{label:String, action:Void->Void, sub:Int}> = [];
	var menuCategory:Int = -1;

	// editar un valor
	var editInput:PsychUIInputText;
	var editNode:VsNode;
	var editSlot:VsInputSlot;

	// deshacer
	var undoStack:Array<String> = [];
	var redoStack:Array<String> = [];

	var pathInput:PsychUIInputText;
	var statusText:FlxText;
	var time:Float = 0;
	var wasTyping:Bool = false;
	var lastScaleX:Float = 1;
	var lastScaleY:Float = 1;

	public function new(?path:String)
	{
		super();
		startPath = path;
	}

	var startPath:String;

	override function create()
	{
		VsNodes.init();
		// como los editores de Psych: MusicBeatState.create() reinicia las cámaras si no se hizo antes
		camNodes = initPsychCamera();
		camNodes.bgColor = 0x00000000; // transparente: los nodos se dibujan debajo de su canvas
		camUI = new FlxCamera();
		camUI.bgColor = 0x00000000;
		FlxG.cameras.add(camUI, false);
		FlxG.mouse.visible = true;

		var font = openfl.utils.Assets.getFont(Paths.font('vcr.ttf'));
		if (font != null && font.fontName != null)
			fontName = font.fontName;

		// todo va adentro del _scrollRect de la cámara: queda recortado y debajo de la UI
		root = new Sprite();
		bgShape = new Shape();
		world = new Sprite();
		gfx = new Shape();
		labelLayer = new Sprite();
		overlay = new Shape();
		menuLabels = new Sprite();
		world.addChild(gfx);
		world.addChild(labelLayer);
		root.addChild(bgShape);
		root.addChild(world);
		root.addChild(overlay);
		root.addChild(menuLabels);
		@:privateAccess camNodes._scrollRect.addChildAt(root, 0);
		measure = makeLabel();

		// la barra de arriba
		var bar:FlxSprite = new FlxSprite().makeGraphic(FlxG.width, 34, 0xFF263238);
		bar.cameras = [camUI];
		add(bar);
		var x:Float = 140; // a la derecha del contador de FPS
		for (b in [
			{label: 'Nuevo', fn: newGraph},
			{label: 'Abrir', fn: () -> load(pathInput.text, true)},
			{label: 'Guardar', fn: save},
			{label: 'Centrar', fn: centerView}
		])
		{
			var button:PsychUIButton = new PsychUIButton(x, 7, b.label, b.fn, 70, 20);
			button.cameras = [camUI];
			add(button);
			x += 76;
		}
		pathInput = new PsychUIInputText(x + 6, 10, 360, startPath != null ? startPath : defaultPath(), 8);
		pathInput.cameras = [camUI];
		add(pathInput);
		statusText = new FlxText(x + 376, 10, FlxG.width - x - 384, '', 10);
		statusText.cameras = [camUI];
		add(statusText);

		var help:FlxText = new FlxText(0, FlxG.height - 22, FlxG.width,
			'Clic derecho: agregar nodo   Arrastrar de un círculo a otro: conectar   Doble clic en un valor: cambiarlo   Rueda: zoom   Clic derecho y arrastrar: mover la vista   Supr: borrar   Ctrl+Z/Y: deshacer   Ctrl+S: guardar   Esc: salir',
			10);
		help.alignment = CENTER;
		help.cameras = [camUI];
		var helpBg:FlxSprite = new FlxSprite(0, FlxG.height - 26).makeGraphic(FlxG.width, 26, 0xCC263238);
		helpBg.cameras = [camUI];
		add(helpBg);
		add(help);

		editInput = new PsychUIInputText(0, 0, 160, '', 10);
		editInput.cameras = [camUI];
		editInput.visible = editInput.active = false;
		editInput.onPressEnter = function(_) applyEdit();
		add(editInput);

		graph = new VsGraph();
		var path:String = startPath != null ? startPath : pathInput.text;
		#if sys
		if (sys.FileSystem.exists(path))
			load(path, false);
		else
		#end
			exampleGraph();
		super.create();
	}

	static function defaultPath():String
	{
		var mod:String = #if MODS_ALLOWED Mods.currentModDirectory #else null #end;
		return 'mods/' + (mod != null && mod.length > 0 ? mod + '/' : '') + 'scripts/visual.vscript';
	}

	/** El gráfico de ejemplo: cada 4 beats un golpe de zoom, y el beat en un visor. */
	function exampleGraph():Void
	{
		graph = new VsGraph();
		var beat:VsNode = graph.add(VsNodes.create('beat'), 0, 40);
		var every:VsNode = graph.add(VsNodes.create('cadaN'), 220, 0);
		var bump:VsNode = graph.add(VsNodes.create('golpeZoom'), 450, 0);
		var viewer:VsNode = graph.add(VsNodes.create('visor'), 220, 140);
		graph.connect(beat, 'valor', every, 'valor');
		graph.connect(every, 'resultado', bump, 'disparador');
		graph.connect(beat, 'valor', viewer, 'valor');
		selected = [];
		dirty = true;
		setStatus('Ejemplo: cada 4 beats, un golpe de zoom');
	}

	// ---------- VsHost: una canción de prueba ----------

	public function get(what:String):Dynamic
	{
		var beat:Int = Std.int(time * 2); // 120 BPM
		return switch (what)
		{
			case 'beat': beat;
			case 'step': Std.int(time * 8);
			case 'section': Std.int(beat / 4);
			case 'time': Math.fround(time * 100) / 100;
			case 'health': 1;
			case 'combo' | 'hits': beat;
			case 'score': beat * 350;
			case 'misses': 0;
			default: null;
		}
	}

	public function act(action:String, args:Array<Dynamic>, node:VsNode):Void {}

	// ---------- archivo ----------

	function setStatus(text:String):Void
		if (statusText != null)
			statusText.text = text;

	function snapshot():Void
	{
		undoStack.push(graph.stringify());
		if (undoStack.length > 100)
			undoStack.shift();
		redoStack = [];
	}

	function restore(text:String):Void
	{
		graph = VsGraph.parse(text);
		selected = [];
		lastInfo = new Map();
		dirty = true;
	}

	function undo():Void
	{
		if (undoStack.length == 0)
			return;
		redoStack.push(graph.stringify());
		restore(undoStack.pop());
		setStatus('Deshecho');
	}

	function redo():Void
	{
		if (redoStack.length == 0)
			return;
		undoStack.push(graph.stringify());
		restore(redoStack.pop());
		setStatus('Rehecho');
	}

	function newGraph():Void
	{
		snapshot();
		graph = new VsGraph();
		selected = [];
		dirty = true;
		setStatus('Gráfico nuevo');
	}

	function save():Void
	{
		var path:String = StringTools.trim(pathInput.text);
		if (!StringTools.endsWith(path.toLowerCase(), '.vscript'))
			path += '.vscript';
		var text:String = graph.stringify();
		#if sys
		try
		{
			var dir:String = haxe.io.Path.directory(path);
			if (dir.length > 0 && !sys.FileSystem.exists(dir))
				sys.FileSystem.createDirectory(dir);
			sys.io.File.saveContent(path, text);
			setStatus('Guardado en $path');
		}
		catch (e:Dynamic)
			setStatus('No se pudo guardar: $e');
		#else
		new openfl.net.FileReference().save(text, haxe.io.Path.withoutDirectory(path));
		setStatus('Descargando ${haxe.io.Path.withoutDirectory(path)}');
		#end
	}

	function load(path:String, withUndo:Bool):Void
	{
		#if sys
		try
		{
			if (!sys.FileSystem.exists(path))
			{
				setStatus('No existe $path');
				return;
			}
			var warnings:Array<String> = [];
			var loaded:VsGraph = VsGraph.parse(sys.io.File.getContent(path), warnings);
			if (withUndo)
				snapshot();
			graph = loaded;
			selected = [];
			lastInfo = new Map();
			dirty = true;
			setStatus(warnings.length > 0 ? 'Abierto con avisos: ' + warnings.join('; ') : 'Abierto $path');
			centerView();
		}
		catch (e:Dynamic)
			setStatus('No se pudo abrir: $e');
		#else
		setStatus('Abrir archivos no se puede en esta versión');
		#end
	}

	function centerView():Void
	{
		if (graph.nodes.length == 0)
		{
			panX = 60;
			panY = 70;
			zoom = 1;
		}
		else
		{
			var minX:Float = Math.POSITIVE_INFINITY;
			var minY:Float = Math.POSITIVE_INFINITY;
			for (n in graph.nodes)
			{
				minX = Math.min(minX, n.x);
				minY = Math.min(minY, n.y);
			}
			zoom = 1;
			panX = 60 - minX;
			panY = 70 - minY;
		}
		dirty = true;
	}

	// ---------- medidas de los nodos ----------

	function nodeColor(n:VsNode):Int
	{
		return switch (n.category)
		{
			case 'Juego': COLOR_GAME;
			case 'Acciones': COLOR_ACTION;
			default: COLOR_HEADER;
		}
	}

	function textWidth(text:String, size:Int):Float
	{
		measure.defaultTextFormat = new TextFormat(fontName, size, 0);
		measure.text = text;
		return measure.textWidth;
	}

	function inputLabel(n:VsNode, s:VsInputSlot):String
	{
		if (s.kind == 'any' || graph.isConnected(n, s.id))
			return s.name;
		return s.name + ': ' + VsNodes.format(s.defaultValue, 4);
	}

	function outputLabel(n:VsNode, s:VsOutputSlot):String
	{
		var v:Dynamic = n.calculated ? n.value : graph.evaluate(n, this);
		var text:String = VsNodes.format(v, 4);
		if (text.length > 16)
			text = text.substr(0, 15) + '…';
		return s.name + ' = ' + text;
	}

	function infoLines(n:VsNode):Array<String>
		return n.info != null && n.info.length > 0 ? n.info.split('\n') : [];

	function rows(n:VsNode):Int
		return Std.int(Math.max(Math.max(n.inputs.length, n.outputs.length), 1));

	function nodeWidth(n:VsNode):Float
	{
		var w:Float = Math.max(MIN_W, textWidth(n.name, 14) + 24);
		for (i in 0...rows(n))
		{
			var left:Float = i < n.inputs.length ? textWidth(inputLabel(n, n.inputs[i]), 12) : 0;
			var right:Float = i < n.outputs.length ? textWidth(outputLabel(n, n.outputs[i]), 12) : 0;
			w = Math.max(w, left + right + 36);
		}
		for (line in infoLines(n))
			w = Math.max(w, textWidth(line, 12) + 20);
		return Math.fround(w);
	}

	function nodeHeight(n:VsNode):Float
	{
		var info:Int = infoLines(n).length;
		return HEADER_H + rows(n) * ROW_H + (info > 0 ? info * INFO_H + 8 : 4);
	}

	inline function inputPos(n:VsNode, i:Int):{x:Float, y:Float}
		return {x: n.x, y: n.y + HEADER_H + i * ROW_H + ROW_H / 2};

	inline function outputPos(n:VsNode, i:Int, w:Float):{x:Float, y:Float}
		return {x: n.x + w, y: n.y + HEADER_H + i * ROW_H + ROW_H / 2};

	// ---------- dibujar ----------

	function makeLabel():TextField
	{
		var tf:TextField = new TextField();
		tf.selectable = false;
		tf.mouseEnabled = false;
		tf.embedFonts = fontName != '_sans';
		tf.autoSize = TextFieldAutoSize.LEFT;
		return tf;
	}

	function label(layer:Sprite, text:String, x:Float, y:Float, color:Int, size:Int, ?alignRight:Bool = false):Void
	{
		var tf:TextField;
		if (layer == labelLayer)
		{
			if (usedLabels < labels.length)
				tf = labels[usedLabels];
			else
			{
				tf = makeLabel();
				labels.push(tf);
				labelLayer.addChild(tf);
			}
			usedLabels++;
		}
		else
		{
			tf = makeLabel();
			layer.addChild(tf);
		}
		tf.defaultTextFormat = new TextFormat(fontName, size, color);
		tf.text = text;
		tf.visible = true;
		tf.x = alignRight ? x - tf.textWidth - 4 : x;
		tf.y = y;
	}

	function redraw():Void
	{
		dirty = false;
		// como el canvas de la cámara: escala con la ventana
		root.scaleX = lastScaleX = FlxG.scaleMode.scale.x;
		root.scaleY = lastScaleY = FlxG.scaleMode.scale.y;
		world.x = panX;
		world.y = panY;
		world.scaleX = world.scaleY = zoom;

		// fondo con la cuadrícula (en la pantalla)
		var g:Graphics = bgShape.graphics;
		g.clear();
		g.beginFill(COLOR_BG);
		g.drawRect(0, 0, FlxG.width, FlxG.height);
		g.endFill();
		var step:Float = 20 * zoom;
		if (step >= 6)
		{
			g.lineStyle(1, COLOR_GRID);
			var gx:Float = panX % step;
			while (gx < FlxG.width)
			{
				g.moveTo(gx, 0);
				g.lineTo(gx, FlxG.height);
				gx += step;
			}
			var gy:Float = panY % step;
			while (gy < FlxG.height)
			{
				g.moveTo(0, gy);
				g.lineTo(FlxG.width, gy);
				gy += step;
			}
		}

		g = gfx.graphics;
		g.clear();
		usedLabels = 0;

		var widths:Map<VsNode, Float> = new Map();
		for (n in graph.nodes)
			widths.set(n, nodeWidth(n));

		// conexiones
		for (c in graph.connections)
		{
			var oi:Int = c.from.outputs.indexOf(c.from.getOutput(c.fromSlot));
			var ii:Int = c.to.inputs.indexOf(c.to.getInput(c.toSlot));
			var a = outputPos(c.from, oi, widths.get(c.from));
			var b = inputPos(c.to, ii);
			curve(g, a.x, a.y, b.x, b.y, COLOR_LINE);
		}

		// nodos
		for (n in graph.nodes)
		{
			var w:Float = widths.get(n);
			var h:Float = nodeHeight(n);
			var sel:Bool = selected.indexOf(n) >= 0;
			var error:Bool = n.outputs.length > 0 && n.enabled && (n.calculated ? n.value : graph.evaluate(n, this)) == null;
			if (sel)
			{
				g.lineStyle(3, COLOR_SELECT);
				g.drawRect(n.x - 3, n.y - 3, w + 6, h + 6);
			}
			g.lineStyle(1, COLOR_LINE);
			g.beginFill(n.enabled ? COLOR_CONTENT : 0xD8E8EE);
			g.drawRect(n.x, n.y, w, h);
			g.endFill();
			g.lineStyle(0, 0, 0);
			g.beginFill(!n.enabled ? COLOR_DISABLED : (error ? COLOR_ERROR : nodeColor(n)));
			g.drawRect(n.x + 1, n.y + 1, w - 1, HEADER_H - 1);
			g.endFill();
			label(labelLayer, n.name + (n.enabled ? '' : ' (apagado)'), n.x + 8, n.y + 3, COLOR_HEADER_TEXT, 14);

			for (i in 0...rows(n))
			{
				var ry:Float = n.y + HEADER_H + i * ROW_H;
				g.beginFill(COLOR_SLOT);
				g.drawRect(n.x + 1, ry + 1, w - 1, ROW_H - 2);
				g.endFill();
				if (i < n.inputs.length)
				{
					var s:VsInputSlot = n.inputs[i];
					label(labelLayer, inputLabel(n, s), n.x + 10, ry + 2, COLOR_TEXT, 12);
					var p = inputPos(n, i);
					g.lineStyle(1, COLOR_LINE);
					g.beginFill(graph.isConnected(n, s.id) ? COLOR_LINE : 0xFFFFFF);
					g.drawCircle(p.x, p.y, SLOT_R);
					g.endFill();
					if (s.mode == Multiple)
						g.drawCircle(p.x, p.y, SLOT_R + 3);
					g.lineStyle(0, 0, 0);
				}
				if (i < n.outputs.length)
				{
					label(labelLayer, outputLabel(n, n.outputs[i]), n.x + w - 8, ry + 2, COLOR_VALUE, 12, true);
					var p = outputPos(n, i, w);
					g.lineStyle(1, COLOR_LINE);
					g.beginFill(0xFFFFFF);
					g.drawCircle(p.x, p.y, SLOT_R);
					g.endFill();
					g.lineStyle(0, 0, 0);
				}
			}
			var lines:Array<String> = infoLines(n);
			var iy:Float = n.y + HEADER_H + rows(n) * ROW_H + 3;
			for (line in lines)
			{
				label(labelLayer, line, n.x + 10, iy, n.category == 'Acciones' ? COLOR_ACTION : COLOR_TEXT, 12);
				iy += INFO_H;
			}
		}
		for (i in usedLabels...labels.length)
			labels[i].visible = false;

		drawOverlay();
	}

	function curve(g:Graphics, x1:Float, y1:Float, x2:Float, y2:Float, color:Int):Void
	{
		var dx:Float = Math.max(40, Math.abs(x2 - x1) / 2);
		g.lineStyle(1.5, color);
		g.moveTo(x1, y1);
		g.cubicCurveTo(x1 + dx, y1, x2 - dx, y2, x2, y2);
		g.lineStyle(0, 0, 0);
	}

	/** La conexión que se está arrastrando, el rectángulo y el menú (en la pantalla). */
	function drawOverlay():Void
	{
		var g:Graphics = overlay.graphics;
		g.clear();
		while (menuLabels.numChildren > 0)
			menuLabels.removeChildAt(0);

		var mx:Float = FlxG.mouse.screenX;
		var my:Float = FlxG.mouse.screenY;
		if ((drag == DRAG_FROM_OUTPUT || drag == DRAG_FROM_INPUT) && dragNode != null)
		{
			var w:Float = nodeWidth(dragNode);
			var p = drag == DRAG_FROM_OUTPUT ? outputPos(dragNode, dragNode.outputs.indexOf(dragNode.getOutput(dragSlot)), w) : inputPos(dragNode,
				dragNode.inputs.indexOf(dragNode.getInput(dragSlot)));
			var sx:Float = p.x * zoom + panX;
			var sy:Float = p.y * zoom + panY;
			if (drag == DRAG_FROM_OUTPUT)
				curve(g, sx, sy, mx, my, COLOR_SELECT);
			else
				curve(g, mx, my, sx, sy, COLOR_SELECT);
		}
		if (drag == DRAG_RECT)
		{
			g.lineStyle(1, COLOR_SELECT);
			g.beginFill(COLOR_SELECT, 0.12);
			g.drawRect(Math.min(dragStartX, mx), Math.min(dragStartY, my), Math.abs(mx - dragStartX), Math.abs(my - dragStartY));
			g.endFill();
			g.lineStyle(0, 0, 0);
		}
		if (menuOpen)
			drawMenu(g);
	}

	// ---------- el menú ----------

	function openMenu(sx:Float, sy:Float, node:VsNode):Void
	{
		menuOpen = true;
		menuNode = node;
		menuCategory = -1;
		menuX = Math.min(sx, FlxG.width - MENU_W * 2 - 8);
		menuY = Math.max(40, Math.min(sy, FlxG.height - 60 - 12 * MENU_ITEM_H));
		menuWorldX = (sx - panX) / zoom;
		menuWorldY = (sy - panY) / zoom;
		menuItems = [];
		if (node != null)
		{
			menuItems.push({label: 'Borrar', action: () -> deleteNodes([node]), sub: -1});
			menuItems.push({label: 'Duplicar', action: () -> duplicate([node]), sub: -1});
			menuItems.push({label: node.enabled ? 'Apagar' : 'Encender', action: function() {
				snapshot();
				node.enabled = !node.enabled;
				graph.invalidate(node);
			}, sub: -1});
			if (node.combines)
			{
				var names:Array<String> = ['más corta', 'más larga', 'todas con todas'];
				for (m in 0...3)
				{
					var mode:VsCombination = m;
					menuItems.push({label: (node.combination == mode ? '✓ ' : '   ') + 'Listas: ' + names[m], action: function() {
						snapshot();
						node.combination = mode;
						graph.invalidate(node);
					}, sub: -1});
				}
			}
		}
		else
			for (i in 0...VsNodes.MENU.length)
				menuItems.push({label: VsNodes.MENU[i].name + '  >', action: null, sub: i});
		dirty = true;
	}

	function closeMenu():Void
	{
		menuOpen = false;
		menuNode = null;
		dirty = true;
	}

	function drawMenu(g:Graphics):Void
	{
		var mx:Float = FlxG.mouse.screenX;
		var my:Float = FlxG.mouse.screenY;
		g.lineStyle(1, COLOR_LINE);
		g.beginFill(0xFFFFFF);
		g.drawRect(menuX, menuY, MENU_W, menuItems.length * MENU_ITEM_H);
		g.endFill();
		g.lineStyle(0, 0, 0);
		for (i in 0...menuItems.length)
		{
			var iy:Float = menuY + i * MENU_ITEM_H;
			var hover:Bool = mx >= menuX && mx < menuX + MENU_W && my >= iy && my < iy + MENU_ITEM_H;
			if (hover && menuItems[i].sub >= 0)
				menuCategory = menuItems[i].sub;
			if (hover || menuItems[i].sub == menuCategory && menuCategory >= 0)
			{
				g.beginFill(COLOR_SELECT, hover ? 0.25 : 0.12);
				g.drawRect(menuX + 1, iy, MENU_W - 1, MENU_ITEM_H);
				g.endFill();
			}
			label(menuLabels, menuItems[i].label, menuX + 8, iy + 3, COLOR_TEXT, 12);
		}
		if (menuCategory >= 0)
		{
			var types:Array<String> = VsNodes.MENU[menuCategory].types;
			var sx:Float = menuX + MENU_W;
			var sy:Float = Math.max(40, Math.min(menuY + menuCategory * MENU_ITEM_H, FlxG.height - 30 - types.length * MENU_ITEM_H));
			g.lineStyle(1, COLOR_LINE);
			g.beginFill(0xFFFFFF);
			g.drawRect(sx, sy, MENU_W, types.length * MENU_ITEM_H);
			g.endFill();
			g.lineStyle(0, 0, 0);
			for (i in 0...types.length)
			{
				var iy:Float = sy + i * MENU_ITEM_H;
				if (mx >= sx && mx < sx + MENU_W && my >= iy && my < iy + MENU_ITEM_H)
				{
					g.beginFill(COLOR_SELECT, 0.25);
					g.drawRect(sx + 1, iy, MENU_W - 1, MENU_ITEM_H);
					g.endFill();
				}
				label(menuLabels, VsNodes.nameOf(types[i]), sx + 8, iy + 3, COLOR_TEXT, 12);
			}
		}
	}

	/** Un clic con el menú abierto: hace lo que se eligió (o lo cierra). */
	function clickMenu(mx:Float, my:Float):Void
	{
		if (mx >= menuX && mx < menuX + MENU_W)
		{
			var i:Int = Std.int((my - menuY) / MENU_ITEM_H);
			if (my >= menuY && i >= 0 && i < menuItems.length)
			{
				var item = menuItems[i];
				if (item.sub >= 0)
				{
					menuCategory = item.sub;
					dirty = true;
					return;
				}
				closeMenu();
				item.action();
				dirty = true;
				return;
			}
		}
		if (menuCategory >= 0)
		{
			var types:Array<String> = VsNodes.MENU[menuCategory].types;
			var sx:Float = menuX + MENU_W;
			var sy:Float = Math.max(40, Math.min(menuY + menuCategory * MENU_ITEM_H, FlxG.height - 30 - types.length * MENU_ITEM_H));
			var i:Int = Std.int((my - sy) / MENU_ITEM_H);
			if (mx >= sx && mx < sx + MENU_W && my >= sy && i >= 0 && i < types.length)
			{
				closeMenu();
				addNode(types[i], menuWorldX, menuWorldY);
				return;
			}
		}
		closeMenu();
	}

	function addNode(type:String, x:Float, y:Float):VsNode
	{
		snapshot();
		var node:VsNode = VsNodes.create(type);
		graph.add(node, Math.fround(x), Math.fround(y));
		selected = [node];
		dirty = true;
		setStatus('Nodo nuevo: ${node.name}');
		return node;
	}

	function deleteNodes(nodes:Array<VsNode>):Void
	{
		if (nodes.length == 0)
			return;
		snapshot();
		for (n in nodes.copy())
			graph.remove(n);
		selected = [];
		dirty = true;
		setStatus(nodes.length == 1 ? 'Nodo borrado' : '${nodes.length} nodos borrados');
	}

	function duplicate(nodes:Array<VsNode>):Void
	{
		if (nodes.length == 0)
			return;
		snapshot();
		var copies:Map<VsNode, VsNode> = new Map();
		for (n in nodes)
		{
			var copy:VsNode = VsNodes.create(n.type);
			for (s in n.inputs)
				copy.getInput(s.id).defaultValue = s.defaultValue;
			copy.enabled = n.enabled;
			copy.combination = n.combination;
			copy.loadExtra(n.saveExtra());
			graph.add(copy, n.x + 30, n.y + 30);
			copies.set(n, copy);
		}
		// las conexiones entre los nodos copiados también se copian
		for (c in graph.connections.copy())
			if (copies.exists(c.from) && copies.exists(c.to))
				graph.connect(copies.get(c.from), c.fromSlot, copies.get(c.to), c.toSlot);
		selected = [for (n in nodes) copies.get(n)];
		dirty = true;
	}

	// ---------- buscar lo que está bajo el mouse ----------

	function nodeAt(wx:Float, wy:Float):VsNode
	{
		var i:Int = graph.nodes.length;
		while (i-- > 0)
		{
			var n:VsNode = graph.nodes[i];
			if (wx >= n.x && wx <= n.x + nodeWidth(n) && wy >= n.y && wy <= n.y + nodeHeight(n))
				return n;
		}
		return null;
	}

	/** Un círculo de entrada o de salida cerca del punto: {node, slot, output}. */
	function slotAt(wx:Float, wy:Float):{node:VsNode, slot:String, output:Bool}
	{
		var r:Float = (SLOT_R + 6) / Math.min(zoom, 1);
		var i:Int = graph.nodes.length;
		while (i-- > 0)
		{
			var n:VsNode = graph.nodes[i];
			var w:Float = nodeWidth(n);
			for (k in 0...n.inputs.length)
			{
				var p = inputPos(n, k);
				if (Math.abs(wx - p.x) <= r && Math.abs(wy - p.y) <= ROW_H / 2)
					return {node: n, slot: n.inputs[k].id, output: false};
			}
			for (k in 0...n.outputs.length)
			{
				var p = outputPos(n, k, w);
				if (Math.abs(wx - p.x) <= r && Math.abs(wy - p.y) <= ROW_H / 2)
					return {node: n, slot: n.outputs[k].id, output: true};
			}
		}
		return null;
	}

	/** La fila de entrada (para editar su valor) bajo el punto. */
	function inputRowAt(n:VsNode, wx:Float, wy:Float):VsInputSlot
	{
		var row:Int = Std.int((wy - n.y - HEADER_H) / ROW_H);
		if (wy < n.y + HEADER_H || row < 0 || row >= n.inputs.length)
			return null;
		return n.inputs[row];
	}

	// ---------- editar un valor ----------

	function startEdit(n:VsNode, s:VsInputSlot):Void
	{
		if (s.kind == 'any' || graph.isConnected(n, s.id))
			return;
		if (s.kind == 'bool')
		{
			snapshot();
			s.defaultValue = !VsNodes.truthy(s.defaultValue);
			graph.invalidate(n);
			dirty = true;
			return;
		}
		editNode = n;
		editSlot = s;
		var row:Int = n.inputs.indexOf(s);
		editInput.x = Math.min((n.x + 8) * zoom + panX, FlxG.width - 170);
		editInput.y = (n.y + HEADER_H + row * ROW_H + 2) * zoom + panY;
		editInput.text = s.defaultValue == null ? '' : VsNodes.format(s.defaultValue, 20);
		editInput.visible = editInput.active = true;
		PsychUIInputText.focusOn = editInput;
		// todo seleccionado (como Ctrl+A del campo): lo que se escribe reemplaza el valor
		editInput.selectIndex = editInput.text.length > 0 ? 0 : -1;
		editInput.caretIndex = editInput.text.length;
		setStatus('${s.name}: escribe el valor y aprieta Enter (Esc para cancelar)');
	}

	function applyEdit():Void
	{
		if (editSlot == null)
			return;
		var text:String = StringTools.trim(editInput.text);
		var value:Dynamic = switch (editSlot.kind)
		{
			case 'int':
				var f:Float = Std.parseFloat(text);
				Math.isNaN(f) ? null : Std.int(f);
			case 'number':
				var f:Float = Std.parseFloat(text);
				Math.isNaN(f) ? null : (Math.ffloor(f) == f && Math.abs(f) < 2147483647 ? Std.int(f) : f);
			default: editInput.text;
		}
		if (value == null)
			setStatus('"$text" no es un número');
		else
		{
			snapshot();
			editSlot.defaultValue = value;
			graph.invalidate(editNode);
			setStatus('${editSlot.name} = ${VsNodes.format(value)}');
		}
		cancelEdit();
	}

	function cancelEdit():Void
	{
		editNode = null;
		editSlot = null;
		editInput.visible = editInput.active = false;
		if (PsychUIInputText.focusOn == editInput)
			PsychUIInputText.focusOn = null;
		dirty = true;
	}

	// ---------- update ----------

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		time += elapsed;

		// la canción de prueba: los nodos del juego cambian y las acciones muestran lo que harían
		for (n in graph.nodes)
			if (Std.isOfType(n, VsGameValue))
			{
				var v:Dynamic = get((cast n : VsGameValue).what);
				if (!n.calculated || VsNodes.format(v) != VsNodes.format(n.value))
				{
					graph.invalidate(n);
					dirty = true;
				}
			}
		graph.update(this);
		for (n in graph.nodes)
			if (n.info != lastInfo.get(n))
			{
				lastInfo.set(n, n.info);
				dirty = true;
			}

		// Enter suelta el campo de texto antes de este update: ese frame tampoco cuenta para los atajos
		var typing:Bool = PsychUIInputText.focusOn != null || wasTyping;
		wasTyping = PsychUIInputText.focusOn != null;
		if (editSlot != null)
		{
			if (FlxG.keys.justPressed.ESCAPE)
			{
				// el campo de Psych ignora Esc (no suelta el foco): se cancela acá
				cancelEdit();
				setStatus('Sin cambios');
			}
			else if (PsychUIInputText.focusOn != editInput)
				applyEdit(); // se hizo clic afuera
		}
		if (!typing)
			keys();
		if (FlxG.scaleMode.scale.x != lastScaleX || FlxG.scaleMode.scale.y != lastScaleY)
			dirty = true;

		mouse(elapsed);
		if (dirty || drag != DRAG_NONE || menuOpen)
			redraw();
	}

	function keys():Void
	{
		var ctrl:Bool = FlxG.keys.pressed.CONTROL;
		if (FlxG.keys.justPressed.ESCAPE)
		{
			if (menuOpen)
				closeMenu();
			else
			{
				MusicBeatState.switchState(new MasterEditorMenu());
				FlxG.sound.playMusic(Paths.music('freakyMenu'));
			}
			return;
		}
		if (FlxG.keys.justPressed.DELETE || FlxG.keys.justPressed.BACKSPACE)
			deleteNodes(selected);
		if (ctrl && FlxG.keys.justPressed.S)
			save();
		if (ctrl && FlxG.keys.justPressed.Z)
			FlxG.keys.pressed.SHIFT ? redo() : undo();
		if (ctrl && FlxG.keys.justPressed.Y)
			redo();
		if (ctrl && FlxG.keys.justPressed.D)
			duplicate(selected);
		if (ctrl && FlxG.keys.justPressed.A)
		{
			selected = graph.nodes.copy();
			dirty = true;
		}
	}

	function mouse(elapsed:Float):Void
	{
		var mx:Float = FlxG.mouse.screenX;
		var my:Float = FlxG.mouse.screenY;
		var wx:Float = (mx - panX) / zoom;
		var wy:Float = (my - panY) / zoom;
		var overUI:Bool = my < 34 || my > FlxG.height - 26 || (editInput.visible && FlxG.mouse.overlaps(editInput, camUI));

		// zoom con la rueda, alrededor del mouse
		if (FlxG.mouse.wheel != 0 && !overUI)
		{
			var old:Float = zoom;
			// solo el signo: en el navegador la rueda manda valores grandes (100 por paso)
			zoom = Math.max(0.25, Math.min(2.5, zoom * (FlxG.mouse.wheel > 0 ? 1.15 : 1 / 1.15)));
			flux.input.FluxCursor.zoomed(FlxG.mouse.wheel > 0);
			panX = mx - (mx - panX) * zoom / old;
			panY = my - (my - panY) * zoom / old;
			dirty = true;
		}

		// botón derecho: arrastrar mueve la vista; soltar sin mover abre el menú
		if (FlxG.mouse.justPressedRight && !overUI)
		{
			rightDown = true;
			rightStartX = mx;
			rightStartY = my;
		}
		if (rightDown && FlxG.mouse.pressedRight)
		{
			if (drag == DRAG_PAN || Math.abs(mx - rightStartX) + Math.abs(my - rightStartY) > 6)
			{
				if (drag != DRAG_PAN)
				{
					drag = DRAG_PAN;
					dragStartX = mx - panX;
					dragStartY = my - panY;
				}
				panX = mx - dragStartX;
				panY = my - dragStartY;
				dirty = true;
			}
		}
		if (rightDown && FlxG.mouse.justReleasedRight)
		{
			rightDown = false;
			if (drag == DRAG_PAN)
				drag = DRAG_NONE;
			else
			{
				if (editSlot != null)
					cancelEdit();
				openMenu(mx, my, nodeAt(wx, wy));
			}
		}

		// botón del medio: mover la vista
		if (FlxG.mouse.justPressedMiddle && !overUI)
		{
			drag = DRAG_PAN;
			dragStartX = mx - panX;
			dragStartY = my - panY;
		}
		if (drag == DRAG_PAN && FlxG.mouse.pressedMiddle)
		{
			panX = mx - dragStartX;
			panY = my - dragStartY;
			dirty = true;
		}
		if (drag == DRAG_PAN && FlxG.mouse.justReleasedMiddle)
			drag = DRAG_NONE;

		if (FlxG.mouse.justPressed && !overUI)
			leftDown(mx, my, wx, wy);
		if (drag != DRAG_NONE)
			flux.input.FluxCursor.want(flux.input.FluxCursor.GRAB);
		if (FlxG.mouse.pressed && drag != DRAG_NONE)
			leftDrag(mx, my, wx, wy);
		if (FlxG.mouse.justReleased && drag != DRAG_NONE && drag != DRAG_PAN)
			leftUp(mx, my, wx, wy);
	}

	function leftDown(mx:Float, my:Float, wx:Float, wy:Float):Void
	{
		if (menuOpen)
		{
			clickMenu(mx, my);
			return;
		}
		if (editSlot != null)
			applyEdit();

		var now:Float = time;
		var double:Bool = now - lastClickTime < 0.35 && Math.abs(mx - lastClickX) < 6 && Math.abs(my - lastClickY) < 6;
		lastClickTime = double ? -1 : now;
		lastClickX = mx;
		lastClickY = my;

		var slot = slotAt(wx, wy);
		if (slot != null)
		{
			if (slot.output)
			{
				drag = DRAG_FROM_OUTPUT;
				dragNode = slot.node;
				dragSlot = slot.slot;
				return;
			}
			// arrastrar una entrada conectada la desconecta (y se puede llevar a otra entrada)
			var sources:Array<VsConnection> = graph.sourcesOf(slot.node, slot.slot);
			if (sources.length > 0)
			{
				snapshot();
				var c:VsConnection = sources[sources.length - 1];
				graph.disconnect(c);
				drag = DRAG_FROM_OUTPUT;
				dragNode = c.from;
				dragSlot = c.fromSlot;
				dirty = true;
				return;
			}
			drag = DRAG_FROM_INPUT;
			dragNode = slot.node;
			dragSlot = slot.slot;
			return;
		}

		var node:VsNode = nodeAt(wx, wy);
		if (node != null)
		{
			if (double)
			{
				var s:VsInputSlot = inputRowAt(node, wx, wy);
				if (s != null)
				{
					startEdit(node, s);
					return;
				}
			}
			if (FlxG.keys.pressed.SHIFT)
			{
				if (selected.indexOf(node) >= 0)
					selected.remove(node);
				else
					selected.push(node);
			}
			else if (selected.indexOf(node) < 0)
				selected = [node];
			// el nodo agarrado se dibuja arriba
			graph.nodes.remove(node);
			graph.nodes.push(node);
			drag = DRAG_MOVE;
			dragNode = node;
			dragStartX = wx;
			dragStartY = wy;
			dragMoved = false;
			dragSnapshot = graph.stringify();
			dirty = true;
			return;
		}

		if (!FlxG.keys.pressed.SHIFT)
			selected = [];
		drag = DRAG_RECT;
		dragStartX = mx;
		dragStartY = my;
		dirty = true;
	}

	function leftDrag(mx:Float, my:Float, wx:Float, wy:Float):Void
	{
		if (drag == DRAG_MOVE)
		{
			var dx:Float = wx - dragStartX;
			var dy:Float = wy - dragStartY;
			if (dx != 0 || dy != 0)
			{
				dragMoved = true;
				for (n in selected)
				{
					n.x += dx;
					n.y += dy;
				}
				dragStartX = wx;
				dragStartY = wy;
				dirty = true;
			}
		}
	}

	function leftUp(mx:Float, my:Float, wx:Float, wy:Float):Void
	{
		switch (drag)
		{
			case DRAG_MOVE:
				if (dragMoved)
				{
					for (n in selected)
					{
						n.x = Math.fround(n.x);
						n.y = Math.fround(n.y);
					}
					undoStack.push(dragSnapshot);
					redoStack = [];
				}
			case DRAG_FROM_OUTPUT | DRAG_FROM_INPUT:
				var target = slotAt(wx, wy);
				if (target != null && target.output == (drag == DRAG_FROM_INPUT))
				{
					var from:VsNode = drag == DRAG_FROM_OUTPUT ? dragNode : target.node;
					var fromSlot:String = drag == DRAG_FROM_OUTPUT ? dragSlot : target.slot;
					var to:VsNode = drag == DRAG_FROM_OUTPUT ? target.node : dragNode;
					var toSlot:String = drag == DRAG_FROM_OUTPUT ? target.slot : dragSlot;
					if (graph.canConnect(from, fromSlot, to, toSlot))
					{
						snapshot();
						graph.connect(from, fromSlot, to, toSlot);
						setStatus('Conectado: ${from.name} -> ${to.name}');
					}
					else
						setStatus('No se puede conectar eso (formaría un ciclo)');
				}
			case DRAG_RECT:
				var x1:Float = (Math.min(dragStartX, mx) - panX) / zoom;
				var y1:Float = (Math.min(dragStartY, my) - panY) / zoom;
				var x2:Float = (Math.max(dragStartX, mx) - panX) / zoom;
				var y2:Float = (Math.max(dragStartY, my) - panY) / zoom;
				if (x2 - x1 > 2 || y2 - y1 > 2)
					for (n in graph.nodes)
						if (n.x + nodeWidth(n) >= x1 && n.x <= x2 && n.y + nodeHeight(n) >= y1 && n.y <= y2 && selected.indexOf(n) < 0)
							selected.push(n);
			default:
		}
		drag = DRAG_NONE;
		dragNode = null;
		dirty = true;
	}

	override function destroy()
	{
		if (PsychUIInputText.focusOn == editInput)
			PsychUIInputText.focusOn = null;
		super.destroy();
	}
}
#end
