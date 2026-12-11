package flux.scripting;

#if VISUALSCRIPT_ALLOWED
import flux.visualscript.VsGraph;
import flux.visualscript.VsNodes;
import objects.Character;

/**
 * Scripts `.vscript`: los gráficos de nodos de Visual Script (el editor está en el menú de
 * editores). Basado en VisualScriptEngine de Viktor Kovacs (MIT): ver
 * source/flux/visualscript/LICENSE-VisualScriptEngine.txt.
 *
 * En cada frame actualiza los nodos del juego (Beat, Vida, Combo...) que cambiaron; el gráfico
 * vuelve a calcular solo lo que depende de ellos, y las acciones hacen lo suyo cuando cambia
 * lo que les llega (un golpe de zoom con cada beat, una animación, un texto...).
 */
class FluxVisualScript extends FluxScript implements VsHost
{
	static final CALLBACKS:Array<String> = [
		'onCreatePost', 'onUpdatePost', 'onBeatHit', 'onStepHit', 'onSectionHit', 'goodNoteHit', 'noteMiss', 'noteMissPress', 'onDestroy'
	];

	public var graph(default, null):VsGraph;

	var vars:Map<String, Dynamic> = new Map();
	var hits:Int = 0;
	var texts:Map<VsNode, FlxText> = new Map();
	var basePositions:Map<Character, Array<Float>> = new Map();
	var lastGame:PlayState = null;

	public function new(origin:String, code:String)
	{
		super(origin, code);
		language = 'Visual Script';
	}

	override public function execute():Bool
	{
		if (!active || code == null)
			return false;
		try
		{
			var warnings:Array<String> = [];
			graph = VsGraph.parse(code, warnings);
			for (w in warnings)
				if (FluxScript.onWarning != null)
					FluxScript.onWarning(this, w);
			for (n in graph.nodes)
				n.reset();
			return true;
		}
		catch (e:Dynamic)
		{
			error('No se pudo leer el gráfico: $e');
			return false;
		}
	}

	override public function exists(name:String):Bool
		return active && graph != null && CALLBACKS.indexOf(name) >= 0;

	override public function call(name:String, ?args:Array<Dynamic>):Dynamic
	{
		if (!exists(name))
			return null;
		checkSong();
		switch (name)
		{
			case 'goodNoteHit':
				var note:Dynamic = args != null && args.length > 0 ? args[0] : null;
				if (note == null || note.isSustainNote != true)
					hits++;
			case 'onDestroy':
				cleanup();
				return null;
			default:
		}
		refresh();
		return null;
	}

	/** Otra canción (un .vscriptg sigue de una a otra): los textos y personajes de antes ya no existen. */
	function checkSong():Void
	{
		var game:PlayState = PlayState.instance;
		if (game == null || game == lastGame)
			return;
		lastGame = game;
		texts = new Map();
		basePositions = new Map();
		hits = 0;
		for (n in graph.nodes)
			n.reset();
		graph.invalidateAll();
	}

	/** Los nodos del juego que cambiaron se recalculan, y las acciones hacen lo suyo. */
	function refresh():Void
	{
		if (PlayState.instance == null)
			return;
		try
		{
			for (n in graph.nodes)
				if (Std.isOfType(n, VsGameValue))
				{
					var v:Dynamic = get((cast n : VsGameValue).what);
					if (!n.calculated || VsNodes.format(v) != VsNodes.format(n.value))
						graph.invalidate(n);
				}
			graph.update(this);
		}
		catch (e:Dynamic)
		{
			error('Error en el gráfico: $e');
		}
	}

	// ---------- VsHost ----------

	/** Un valor del juego para los nodos (y, si no es uno de esos, una variable del script). */
	@:privateAccess
	override public function get(what:String):Dynamic
	{
		var game:PlayState = PlayState.instance;
		if (game == null)
			return null;
		return switch (what)
		{
			case 'beat': @:privateAccess game.curBeat;
			case 'step': @:privateAccess game.curStep;
			case 'section': @:privateAccess game.curSection;
			case 'time': Math.fround(Conductor.songPosition / 10) / 100;
			case 'health': game.health;
			case 'combo': game.combo;
			case 'score': game.songScore;
			// goodNoteHit no llega con la opción noHitFuncs: ahí se usa la cuenta del juego (sin botplay)
			case 'hits': ClientPrefs.data.noHitFuncs ? game.songHits : hits;
			case 'misses': game.songMisses;
			default: vars.get(what);
		}
	}

	function character(name:String):Character
	{
		var game:PlayState = PlayState.instance;
		return switch (name.toLowerCase())
		{
			case 'dad' | 'opponent' | 'oponente': game.dad;
			case 'gf' | 'girlfriend': game.gf;
			default: game.boyfriend;
		}
	}

	public function act(action:String, args:Array<Dynamic>, node:VsNode):Void
	{
		var game:PlayState = PlayState.instance;
		if (game == null)
			return;
		switch (action)
		{
			case 'zoomBump':
				if (ClientPrefs.data.camZooms && game.camGame.zoom < 1.35) // como el evento Add Camera Zoom
				{
					game.camGame.zoom += num(args[0]);
					game.camHUD.zoom += num(args[1]);
				}
			case 'defaultZoom':
				game.defaultCamZoom = num(args[0]);
			case 'camAngle':
				game.camGame.angle = num(args[0]);
			case 'hudAlpha':
				game.camHUD.alpha = num(args[0]);
			case 'anim':
				var char:Character = character(args[0]);
				if (char != null && char.hasAnimation(args[1]))
				{
					char.playAnim(args[1], true);
					char.specialAnim = true;
					char.heyTimer = 0.6;
				}
			case 'move':
				var char:Character = character(args[0]);
				if (char != null)
				{
					if (!basePositions.exists(char))
						basePositions.set(char, [char.x, char.y]);
					var base:Array<Float> = basePositions.get(char);
					char.x = base[0] + num(args[1]);
					char.y = base[1] + num(args[2]);
				}
			case 'healthAdd':
				game.health += num(args[0]);
			case 'text':
				var text:FlxText = texts.get(node);
				if (text == null)
				{
					text = new FlxText(0, 0, 0, '', 24);
					text.cameras = [game.camHUD];
					texts.set(node, text);
					game.add(text);
				}
				var size:Int = Std.int(Math.max(4, num(args[3])));
				text.setFormat(Paths.font('vcr.ttf'), size, FlxColor.WHITE, LEFT, OUTLINE, FlxColor.BLACK);
				text.borderSize = 1.25;
				text.text = Std.string(args[0]);
				text.setPosition(num(args[1]), num(args[2]));
			case 'event':
				game.triggerEvent(args[0], args[1], args[2], Conductor.songPosition);
			case 'print':
				game.addTextToDebug('[Visual Script] ' + args[0], FlxColor.WHITE);
			default:
		}
	}

	static inline function num(v:Dynamic):Float
		return VsNodes.isNum(v) ? (v : Float) : 0;

	function cleanup():Void
	{
		for (text in texts)
			if (text != null)
			{
				if (PlayState.instance != null)
					PlayState.instance.remove(text, true);
				text.destroy();
			}
		texts = new Map();
	}

	override public function set(name:String, value:Dynamic):Void
		vars.set(name, value);

	override public function destroy():Void
	{
		cleanup();
		graph = null;
		super.destroy();
	}
}
#end
