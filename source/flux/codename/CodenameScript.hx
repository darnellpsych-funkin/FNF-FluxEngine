package flux.codename;

#if FLUX_CODENAME_SCRIPTS
import flux.scripting.FluxHScriptImproved;
import flux.scripting.FluxHxsPreset;
import flux.scripting.FluxScript;
import flux.scripting.FluxScriptHandler;
import flux.vendor.hsimproved.Interp;
import haxe.io.Path;
import objects.Character;
import psychlua.LuaUtils;

using StringTools;

/**
 * Flux Engine: un script `.hx` de un mod de Codename Engine.
 *
 * Corre con hscript-improved, el lenguaje de Codename, y lo guarda PlayState junto con los demás. El juego avisa con los nombres de
 * Psych (`onUpdate`, `onEndSong`...): acá se pasan a los de Codename (`update`, `onSongEnd`...), con sus eventos
 * (`event.cancel()`). Lo que el script usa sin nada delante (`dad`, `strumLines`, `camHUD`...) es `CodenameGame`, o su personaje
 * si es el script de uno.
 */
@:access(states.PlayState)
class CodenameScript extends FluxHScriptImproved
{
	public static final EXTENSIONS:Array<String> = ['.hx', '.hscript', '.hsc', '.hxs'];

	/** Los que están corriendo, en el orden en que los cargó el juego. */
	static var running:Array<CodenameScript> = [];

	/** Los `public var` y `public function`, que en Codename comparten todos los scripts de la canción. */
	static var shared:Map<String, Dynamic> = [];

	/**
	 * Si se están cargando los scripts de la canción: en Codename se cargan todos antes de llamar a `create`, así cada uno ya puede
	 * usar lo `public` de los demás.
	 */
	static var loading:Bool = false;

	/** El personaje, si es el script de uno (`data/characters/<nombre>.hx`): lo que usa sin nada delante es de él. */
	public var character(default, null):Character;

	public function new(origin:String, code:String, ?character:Character)
	{
		this.character = character;
		super(origin, code, character != null ? (character : Dynamic) : (CodenameGame.current : Dynamic));
		language = 'Codename';
		parser.preprocessorValues.set('CODENAME_ENGINE', true);
		interp.allowPublicVariables = true;
		interp.publicVariables = character == null ? shared : new Map<String, Dynamic>();
	}

	override function makeInterp():Interp
		return new CodenameInterp();

	public static function reset():Void
	{
		running = [];
		shared = new Map<String, Dynamic>();
		loading = false;
	}

	//
	// Cargar
	//

	/** Carga un script (si no está ya). null si no se pudo. */
	public static function start(path:String, ?character:Character):CodenameScript
	{
		if (path == null) return null;
		for (script in running)
			if (script.origin == path && script.character == character) return script;
		if (!FileSystem.exists(path)) return null;

		// con lo de siempre, y las clases de Codename encima
		FluxScriptHandler.init();
		var script:CodenameScript = new CodenameScript(path, FluxScriptHandler.readCode(path), character);
		script.modFolder = FluxScriptHandler.modFolderOf(path);
		FluxScriptHandler.preset(script);
		FluxHxsPreset.apply(script);
		CodenameObjects.apply(script);
		running.push(script); // (antes de ejecutarlo: así importScript ya lo encuentra)
		if (!script.execute())
		{
			script.destroy();
			return null;
		}
		if (PlayState.instance.fluxScriptArray == null) PlayState.instance.fluxScriptArray = [];
		PlayState.instance.fluxScriptArray.push(script);
		if (!loading && character == null) script.run('create');
		return script;
	}

	/** Carga los scripts de la canción y después les avisa a todos (`create`). */
	public static function startAll(paths:Array<String>):Void
	{
		loading = true;
		for (path in paths) start(path);
		loading = false;
		dispatchPlain('create', null, false);
	}

	/** El script de un personaje (`data/characters/<nombre>.hx`). */
	public static function startCharacter(character:Character):Void
	{
		var singer:CodenameSinger = CodenameSinger.of(character);
		if (singer.scripts.length > 0) return;
		var path:String = find('data/characters/${character.curCharacter}');
		if (path == null) return;
		var script:CodenameScript = start(path, character);
		if (script == null) return;
		singer.scripts.push(script);
		script.run('create');
		script.run('postCreate');
	}

	/** Un script del mod por su nombre, con o sin la extensión. null si no existe. */
	public static function find(name:String):String
	{
		for (extension in EXTENSIONS)
		{
			var path:String = FluxCodename.find(name.toLowerCase().endsWith(extension) ? name : name + extension);
			if (path != null && !FileSystem.isDirectory(path)) return path;
		}
		return null;
	}

	/** Los scripts de una carpeta, en orden. */
	public static function inFolder(folder:String):Array<String>
	{
		if (!FileSystem.exists(folder) || !FileSystem.isDirectory(folder)) return [];
		var files:Array<String> = FileSystem.readDirectory(folder);
		files.sort((a, b) -> a < b ? -1 : (a > b ? 1 : 0));
		var result:Array<String> = [];
		for (file in files)
			for (extension in EXTENSIONS)
				if (file.toLowerCase().endsWith(extension) && !FileSystem.isDirectory('$folder/$file'))
				{
					result.push('$folder/$file');
					break;
				}
		return result;
	}

	//
	// Avisos del juego
	//

	/** Los de Psych que en Codename son una función sin evento. */
	static final NAMES:Map<String, String> = [
		'onCreatePost' => 'postCreate',
		'onUpdate' => 'update',
		'onUpdatePost' => 'postUpdate',
		'onSongStart' => 'onSongStart',
		'onCountdownStarted' => 'onPostStartCountdown',
		'onDestroy' => 'destroy'
	];

	/** Los de Psych que no llegan: los de Codename que se llaman igual llevan un evento, o los avisa `CodenameGame`. */
	static final HIDDEN:Array<String> = [
		'onStartCountdown', 'onEndSong', 'onPause', 'onGameOver', 'onCreate', 'onStepHit', 'onBeatHit', 'onSectionHit', 'onEvent', 'onEventPushed', 'onCountdownTick', 'onSpawnNote', 'goodNoteHit', 'goodNoteHitPre',
		'opponentNoteHit', 'opponentNoteHitPre', 'noteMiss', 'noteMissPress', 'onKeyPress', 'onKeyRelease', 'onKeyPressPre', 'onKeyReleasePre',
		'onGhostTap', 'onMoveCamera', 'onUpdateScore', 'preUpdateScore', 'onRecalculateRating', 'eventEarlyTrigger', 'onResume', 'onGameOverStart',
		'onGameOverConfirm', 'onNextDialogue', 'onSkipDialogue', 'onNoteHit', 'onPlayerHit', 'onDadHit', 'onPlayerMiss', 'onCameraMove',
		'onNoteCreation', 'onPostNoteCreation', 'onCountdown', 'onStrumCreation'
	];

	override public function exists(name:String):Bool
	{
		if (HIDDEN.contains(name)) return false;
		if (name == 'onSongStart' && has('onStartSong')) return true;
		return has(translate(name));
	}

	function translate(name:String):String
	{
		if (!NAMES.exists(name)) return name;
		return name == 'onCreatePost' && character != null ? 'gamePostCreate' : NAMES.get(name);
	}

	override public function call(name:String, ?args:Array<Dynamic>):Dynamic
	{
		if (HIDDEN.contains(name)) return null;
		run(translate(name), args);
		if (name == 'onSongStart') run('onStartSong');
		return null;
	}

	/** Si el script tiene esa función. (Las `public` no cuentan: son para que las usen los demás.) */
	public function has(name:String):Bool
		return getFunction(name) != null;

	override function getFunction(name:String):Dynamic
	{
		if (interp == null || name == null) return null;
		var fn:Dynamic = interp.variables.get(name);
		return fn != null && Reflect.isFunction(fn) ? fn : null;
	}

	/** Llama una función del script, con su nombre de Codename. */
	public function run(name:String, ?args:Array<Dynamic>):Dynamic
		return active ? super.call(name, args) : null;

	override public function destroy():Void
	{
		running.remove(this);
		super.destroy();
	}

	/** Saca una variable que ya tenía el script: vuelve a ser lo que se llame así en el juego. */
	public function unset(name:String):Void
	{
		if (interp == null) return;
		interp.variables.remove(name);
		@:privateAccess interp.varLocationCache.remove(name);
	}

	/** `import` de algo que en Psych no está: los de Codename tienen su parecido acá, y los que son solo un tipo no hacen falta. */
	override function onImportFailed(path:Array<String>, alias:Null<String>):Bool
	{
		var full:String = path.join('.');
		if (!full.startsWith('funkin.')) return super.onImportFailed(path, alias);
		var found:Dynamic = CodenameObjects.resolveImport(full);
		if (found == null) found = FluxHxsPreset.resolveImport(full);
		interp.variables.set(alias != null ? alias : path[path.length - 1], found);
		return true;
	}

	//
	// Avisos a todos
	//

	/** Un evento que se puede cancelar (`CancellableEvent` de Codename), con sus datos. */
	public static function makeEvent(fields:Dynamic):Dynamic
	{
		fields.cancelled = false;
		fields.cancel = function(?_:Bool) fields.cancelled = true;
		fields.preventDefault = fields.cancel;
		fields.stopPropagation = function() fields.stopped = true;
		return fields;
	}

	/** Si algún script tiene esa función. */
	public static function listening(name:String):Bool
	{
		for (script in running)
			if (script.active && script.has(name)) return true;
		return false;
	}

	/** Llama una función con un evento en todos los scripts. `characters`: también en los de los personajes. */
	public static function dispatch(name:String, event:Dynamic, characters:Bool = true):Dynamic
	{
		var i:Int = 0;
		while (i < running.length)
		{
			var script:CodenameScript = running[i++];
			if (!script.active || (script.character != null && (!characters || !script.character.exists)) || !script.has(name)) continue;
			script.run(name, [event]);
			if (event.stopped == true) break;
		}
		return event;
	}

	/** Llama una función en todos los scripts. */
	public static function dispatchPlain(name:String, ?args:Array<Dynamic>, characters:Bool = true):Void
	{
		var i:Int = 0;
		while (i < running.length)
		{
			var script:CodenameScript = running[i++];
			if (script.active && (script.character == null || (characters && script.character.exists))) script.run(name, args);
		}
	}

	/** Lo mismo, pero también las funciones `public` (`HScript Call` y `scripts.call`). */
	public static function callAnywhere(name:String, args:Array<Dynamic>):Dynamic
	{
		var result:Dynamic = null;
		for (script in running.copy())
			if (script.active && script.has(name))
			{
				var value:Dynamic = script.run(name, args);
				if (value != null) result = value;
			}
		for (fn in [shared.get(name), FluxHScriptImproved.staticVariables.get(name)])
			if (fn != null && Reflect.isFunction(fn))
			{
				try
				{
					var value:Dynamic = Reflect.callMethod(null, fn, args);
					if (value != null) result = value;
				}
				catch (e:Dynamic) FluxScript.onWarning(running[0], '$name: $e');
			}
		return result;
	}

	/** Una variable de los scripts de la canción (`scripts.get`). */
	public static function lookup(name:String):Dynamic
	{
		if (shared.exists(name)) return shared.get(name);
		for (script in running)
			if (script.character == null && script.interp.variables.exists(name)) return script.interp.variables.get(name);
		return null;
	}

	/** `scripts.set`. */
	public static function setEverywhere(name:String, value:Dynamic):Void
		for (script in running) script.set(name, value);

	public static function publicVariables():Map<String, Dynamic>
		return shared;
}
#end
