package fluxmodchart;

import modchart.Manager;
import modchart.engine.PlayField;
import modcharting.PlayfieldRenderer;
import modcharting.Playfield;

/**
 * FluxModChart: modcharts para Flux Engine encima de FunkinModchart.
 *
 * Esta versión agrega la compatibilidad con Modcharting Tools (el de TheZoroForce240 y sus
 * forks): el modchart.json de las canciones, sus funciones de Lua y HScript y sus
 * modificadores con las mismas cuentas. FunkinModchart dibuja las flechas, las notas y las
 * notas largas con las posiciones de Modcharting Tools (ver FluxMTBridge).
 *
 * El engine solo tiene que llamar onStrumsCreated(game) cuando se crean las flechas
 * (startCountdown) y tener `playfieldRenderer` en el PlayState (modcharting.PlayfieldRenderer.get()).
 */
class FluxModChart
{
	public static inline var VERSION:String = '1.0.0';

	/** Las versiones de Modcharting Tools que se pueden elegir. */
	public static final MT_VERSIONS:Array<String> = ['original', 'edwhak', 'glow'];

	/**
	 * Con qué versión de Modcharting Tools se calculan los modificadores que cambian entre versiones:
	 * - `edwhak` (la de siempre): el fork de EdwhakKB, el que usan los mods de Psych 0.7 (y muchos de 0.6.3).
	 * - `original`: Modcharting Tools 1.0.1 de TheZoroForce240 (tipsy, mini y bounceY como antes).
	 * - `glow`: el fork de Glowsoony (reverse desde el centro, stealth/sudden/hidden/vanish/blink con brillo).
	 * Los modificadores que solo existen en una versión funcionan con cualquiera.
	 */
	public static var mtVersion(default, null):String = 'edwhak';

	/** La versión con la que empieza cada canción. */
	public static var defaultMTVersion:String = 'edwhak';

	/** Elige la versión de Modcharting Tools (también acepta zoro, 1.0.1, ed, psych, sce...). Devuelve la elegida. */
	public static function setMTVersion(name:String):String
	{
		var version = normalizeVersion(name);
		if (version == null)
		{
			PlayfieldRenderer.warn('No existe la versión "$name" de Modcharting Tools (son original, edwhak y glow)');
			return mtVersion;
		}
		mtVersion = version;
		return mtVersion;
	}

	public static function normalizeVersion(name:String):Null<String>
	{
		if (name == null)
			return null;
		return switch (StringTools.trim(name).toLowerCase())
		{
			case 'original' | 'zoro' | 'thezoroforce240' | '1.0.1' | '1.0' | 'base' | 'og': 'original';
			case 'edwhak' | 'edwhakkb' | 'ed' | 'psych' | '0.7' | 'default': 'edwhak';
			case 'glow' | 'glowsoony' | 'sce': 'glow';
			default: null;
		}
	}

	// ---------------- datos del engine ----------------

	static var fluxKeys:Dynamic = null;
	static var fluxKeysChecked:Bool = false;

	static function getFluxKeys():Dynamic
	{
		if (!fluxKeysChecked)
		{
			fluxKeysChecked = true;
			fluxKeys = Type.resolveClass('flux.keys.FluxKeys');
		}
		return fluxKeys;
	}

	/** Cuántas teclas tiene cada lado (las de Flux Engine si hay multi-keys, o 4). */
	public static function keyCount():Int
	{
		var keys = getFluxKeys();
		if (keys != null)
		{
			var current:Dynamic = Reflect.getProperty(keys, 'current');
			if (current != null && current > 0)
				return current;
		}
		return 4;
	}

	/** Cuánto se achican las flechas con muchas teclas (1 en 4K). */
	public static function noteScale():Float
	{
		var keys = getFluxKeys();
		if (keys != null)
		{
			var scale:Dynamic = Reflect.getProperty(keys, 'noteScale');
			if (scale != null && scale > 0)
				return scale;
		}
		return 1;
	}

	/** La velocidad de la canción (Gameplay Changers): los tweens de los modificadores siguen la música. */
	public static function playbackRate():Float
	{
		var game:Dynamic = states.PlayState.instance;
		if (game == null)
			return 1;
		var rate:Dynamic = Reflect.getProperty(game, 'playbackRate');
		return rate != null && rate > 0 ? rate : 1;
	}

	// ---------------- lo que llama el engine ----------------

	/** Se crearon las flechas (startCountdown): guarda sus posiciones y, si hay modchart, empieza a dibujar. */
	public static function onStrumsCreated(game:Dynamic)
	{
		var renderer = PlayfieldRenderer.current;
		if (renderer == null)
		{
			if (!hasModchartFile())
				return;
			renderer = PlayfieldRenderer.get(); // carga el modchart.json
		}
		renderer.onStrumsReady();
	}

	/** true si la canción tiene data/<canción>/modchart.json (o modchart-<dificultad>.json). */
	public static function hasModchartFile():Bool
	{
		if (modcharting.ModchartUtil.findSongFile('modchart.json') != null)
			return true;
		var diff:String = null;
		try diff = backend.Difficulty.getString(null, false) catch (e:Dynamic) {}
		return diff != null && modcharting.ModchartUtil.findSongFile('modchart-' + diff.toLowerCase() + '.json') != null;
	}

	/** Lo llama el PlayfieldRenderer al terminar la canción. */
	public static function onRendererDestroyed(renderer:PlayfieldRenderer)
	{
		mtVersion = defaultMTVersion;
	}

	// ---------------- FunkinModchart ----------------

	/** El Manager de FunkinModchart de la canción, o null. */
	public static function manager():Manager
	{
		var game:Dynamic = states.PlayState.instance;
		var manager:Manager = Manager.instance;
		if (game == null || manager == null || !game.members.contains(manager))
			return null;
		return manager;
	}

	/** Crea el Manager de FunkinModchart (si no existe) arriba de las notas. null si las flechas todavía no existen. */
	public static function startManager():Manager
	{
		var current = manager();
		if (current != null)
			return current;
		var game:Dynamic = states.PlayState.instance;
		if (game == null || game.strumLineNotes == null || game.strumLineNotes.length == 0)
			return null;
		var created = new Manager();
		var noteGroup:Dynamic = Reflect.getProperty(game, 'noteGroup');
		var index:Int = noteGroup != null ? game.members.indexOf(noteGroup) : -1;
		if (index >= 0)
			game.insert(index + 1, created); // justo arriba de las notas, debajo de lo que agreguen los scripts
		else
			game.add(created);
		return created;
	}

	/** El addPlayfield() de FunkinModchart: agrega un PlayField y devuelve su número. */
	public static function addFunkinPlayfield():Int
	{
		var m = startManager();
		if (m == null)
			throw 'las flechas todavía no existen: usa addPlayfield en onCreatePost (o en onCountdownStarted si la canción empieza con un diálogo)';
		m.addPlayfield();
		var renderer = PlayfieldRenderer.current;
		if (renderer != null && renderer.drawing)
			syncPlayfields(renderer);
		return m.playfields.length - 1;
	}

	/** Empieza a dibujar con FunkinModchart (cuando la canción usa Modcharting Tools y ya hay flechas). */
	public static function activate(renderer:PlayfieldRenderer)
	{
		if (renderer == null || !renderer.used || !renderer.strumsReady)
			return;
		if (!renderer.drawing)
		{
			if (startManager() == null)
				return;
			renderer.drawing = true;
		}
		syncPlayfields(renderer);
	}

	/** Un PlayField de FunkinModchart (con su FluxMTBridge) por cada playfield de Modcharting Tools. */
	public static function syncPlayfields(renderer:PlayfieldRenderer)
	{
		if (renderer == null || !renderer.drawing)
			return;
		var m = manager();
		if (m == null)
			return;

		// los PlayField que ya dibujan un playfield (por si se sacó alguno)
		var used:Array<PlayField> = [];
		for (playfield in renderer.playfields)
			if (playfield.field != null && m.playfields.contains(playfield.field))
				used.push(playfield.field);

		// a cada playfield sin PlayField le toca el primero libre, o uno nuevo
		for (playfield in renderer.playfields)
		{
			if (playfield.field != null && m.playfields.contains(playfield.field))
				continue;
			var free:PlayField = null;
			for (field in m.playfields)
			{
				if (!used.contains(field))
				{
					free = field;
					break;
				}
			}
			if (free == null)
			{
				m.addPlayfield();
				free = m.playfields[m.playfields.length - 1];
			}
			playfield.field = free;
			used.push(free);
		}

		// los PlayField de FunkinModchart que sobran (agregados con su addPlayfield) también son playfields
		var added = false;
		for (field in m.playfields)
		{
			if (!used.contains(field))
			{
				var playfield = new Playfield();
				playfield.field = field;
				renderer.playfields.push(playfield);
				used.push(field);
				added = true;
			}
		}

		for (playfield in renderer.playfields)
			FluxMTBridge.attach(cast playfield.field, renderer, playfield);
		// como en Modcharting Tools, addPlayfield no rearma la tabla (lo hace el próximo startMod);
		// solo los playfields que se agregan acá la necesitan
		if (added)
			renderer.modifierTable.reconstructTable();
	}

	/** Saca el PlayField de FunkinModchart de un playfield que se sacó (removePlayfield). */
	public static function removeField(playfield:Playfield)
	{
		var field:PlayField = cast playfield.field;
		playfield.field = null;
		var m = manager();
		if (m == null || field == null)
			return;
		m.playfields.remove(field);
		field.destroy();
	}
}
