package flux.scripting;

#if FLUX_SCRIPTS_ALLOWED
import flixel.FlxState;
import flux.scripting.custom.FluxCustomAddon;
import flux.scripting.custom.FluxCustomLanguages;
import flux.scripting.custom.FluxCustomScripts;

using StringTools;

/**
 * Scripts de Flux fuera de las canciones (sobre todo .hxs, pero sirve con
 * cualquier lenguaje de Flux):
 *
 *  - Globales: los scripts con una "g" al final de la extensión en `scripts/`
 *    (`.hxsg`, `.luaug`, `.luajg`, `.ssg`, `.rhxg`, `.nxg`, `.hspg` y `.luag` para Lua), y
 *    cualquier script de Flux en `scripts/global/` (por ejemplo `mods/MiMod/scripts/global/fps.hxs`).
 *    Corren siempre, en todos los menús y en las canciones, sin reiniciarse.
 *    Funciones: onCreate, onStateCreate(estado), onStateCreatePost(estado),
 *    onStateSwitch(estado), onUpdate(elapsed), onBeatHit(beat), onStepHit(step),
 *    onFocusLost, onFocus. En las canciones también reciben los callbacks de la
 *    canción (goodNoteHit, onSongStart, onEvent...; los .luag y .luajg con los argumentos de Lua).
 *
 *  - De estado: `states/<NombreDelEstado>` del mod, por ejemplo
 *    `mods/MiMod/states/MainMenuState.hxs`. Corren mientras ese menú está abierto
 *    (TitleState, MainMenuState, FreeplayState, StoryMenuState, OptionsState,
 *    CreditsState...). `game` es el menú. Las canciones (PlayState) siguen usando
 *    las carpetas de siempre (scripts/, data/<canción>/...).
 *    Funciones: onCreate, onCreatePost, onUpdate(elapsed), onUpdatePost(elapsed),
 *    onBeatHit(beat), onStepHit(step), onDestroy, onFocusLost, onFocus.
 *
 *  - Estados nuevos: `switchState('MiMenu')` (desde un .hxs) abre
 *    `states/MiMenu.hxs` como un menú propio, aunque no exista en el código.
 *
 * Se buscan en las mismas carpetas que usa Psych: assets/shared, mods/,
 * los mods globales y el mod actual.
 */
class FluxStateScripts
{
	public static var globalScripts(default, null):Array<FluxScript> = [];
	public static var stateScripts(default, null):Array<FluxScript> = [];

	static var initialized:Bool = false;
	static var globalSignature:String = null;
	static var scriptsState:FlxState = null;

	public static function init():Void
	{
		if (initialized)
			return;
		initialized = true;
		FlxG.signals.preStateSwitch.add(onPreStateSwitch);
		FlxG.signals.preStateCreate.add(onPreStateCreate);
		FlxG.signals.postStateSwitch.add(onPostStateSwitch);
		FlxG.signals.postUpdate.add(onPostUpdate);
		FlxG.signals.focusLost.add(function() callAll('onFocusLost', []));
		FlxG.signals.focusGained.add(function() callAll('onFocus', []));
	}

	/** Nombre que se usa para buscar `states/<nombre>`. */
	public static function stateNameOf(state:FlxState):String
	{
		if (state == null)
			return null;
		if (Std.isOfType(state, FluxScriptedState))
			return (cast state : FluxScriptedState).stateName;
		return Type.getClassName(Type.getClass(state)).split('.').pop();
	}

	/** ¿Hay un script para un estado con ese nombre? (para switchState) */
	public static function stateFileExists(name:String):Bool
		return findStateFiles(name).length > 0;

	// ----- Señales -----

	static function onPreStateSwitch():Void
	{
		for (script in stateScripts)
			if (script != null && script.active)
			{
				script.call('onDestroy');
				script.destroy();
			}
		stateScripts = [];
		scriptsState = null;
		callGlobals('onStateSwitch', [FlxG.state]);
	}

	/** Si el estado es un menú: ahí también valen los scripts del primer mod de la lista (el que cargan los menús). */
	static var inMenu:Bool = true;

	static function onPreStateCreate(state:FlxState):Void
	{
		inMenu = !Std.isOfType(state, states.PlayState) && !Std.isOfType(state, states.LoadingState);
		FluxCustomLanguages.refresh(); // los tipos de script de custom_scripts/, por si el jugador cambió alguno
		reloadGlobals();
		for (script in globalScripts)
			if (script != null && script.active)
				script.set('game', state);
		callGlobals('onStateCreate', [state]);

		var name:String = stateNameOf(state);
		if (name == null || Std.isOfType(state, states.PlayState))
			return;
		for (file in findStateFiles(name))
		{
			var script:FluxScript = FluxScriptHandler.create(file);
			if (script != null)
				stateScripts.push(script);
		}
		scriptsState = state;
		callState('onCreate', []);
	}

	static function onPostStateSwitch():Void
	{
		callState('onCreatePost', []);
		callGlobals('onStateCreatePost', [FlxG.state]);
	}

	static function onPostUpdate():Void
		callGlobals('onUpdate', [FlxG.elapsed]);

	// ----- Los llama MusicBeatState -----

	public static function onUpdate(state:FlxState, elapsed:Float):Void
		if (state == scriptsState)
			callState('onUpdate', [elapsed]);

	public static function onUpdatePost(state:FlxState, elapsed:Float):Void
		if (state == scriptsState)
			callState('onUpdatePost', [elapsed]);

	public static function onBeatHit(state:FlxState, beat:Int):Void
	{
		if (state == scriptsState)
			callState('onBeatHit', [beat]);
		if (state == FlxG.state)
			callGlobals('onBeatHit', [beat]);
	}

	public static function onStepHit(state:FlxState, step:Int):Void
	{
		if (state == scriptsState)
			callState('onStepHit', [step]);
		if (state == FlxG.state)
			callGlobals('onStepHit', [step]);
	}

	// ----- Carga -----

	/**
	 * Callbacks que los globales ya reciben de acá (no se les vuelven a mandar desde PlayState).
	 */
	static final OWN_CALLBACKS:Array<String> = [
		'onCreate', 'onUpdate', 'onBeatHit', 'onStepHit', 'onDestroy', 'onFocus', 'onFocusLost',
		'onStateCreate', 'onStateCreatePost', 'onStateSwitch'
	];

	/** ¿Es un script global de Lua (.luag, .luajg o .luajgx)? Recibe las llamadas con los argumentos de Lua. */
	public static function isLua(script:FluxScript):Bool
	{
		#if LUA_GLOBAL_ALLOWED
		if (script is FluxLuaGlobal) return true;
		#end
		#if LUAJ_ALLOWED
		if (script is FluxLuaJScript) return true;
		#end
		return false;
	}

	/** ¿PlayState le tiene que mandar este callback a los scripts globales? */
	public static function forwardsToGlobals(name:String):Bool
		return !OWN_CALLBACKS.contains(name);

	/** Los globales se vuelven a leer en el próximo menú o canción, aunque sean los mismos archivos. */
	public static function reloadSoon():Void
		globalSignature = null;

	static function reloadGlobals():Void
	{
		var files:Array<String> = [];
		for (folder in directories('scripts/global/'))
			for (file in listScripts(folder, true))
				if (!files.contains(file))
					files.push(file);
		for (folder in directories('scripts/'))
			for (file in listGlobalScripts(folder))
				if (!files.contains(file))
					files.push(file);
		for (file in FluxCustomScripts.globalFiles()) // los del jugador (custom_scripts/)
			files.push(file);
		var signature:String = files.join('|');
		if (signature == globalSignature)
			return;
		globalSignature = signature;

		for (script in globalScripts)
			if (script != null && script.active)
			{
				script.call('onDestroy');
				script.destroy();
			}
		globalScripts = [];

		for (file in files)
		{
			// los .flux globales: sus task.wait y task.delay siguen al cambiar de estado
			var script:FluxScript = null;
			FluxScriptHandler.creatingGlobal = true;
			try
			{
				script = FluxScriptHandler.isGlobalScript(file) ? FluxScriptHandler.createGlobal(file) : FluxScriptHandler.create(file);
			}
			catch (e:Dynamic)
			{
				FluxScriptHandler.creatingGlobal = false;
				throw e;
			}
			FluxScriptHandler.creatingGlobal = false;
			if (script == null)
				continue;
			var group:Array<FluxScript> = [script];
			if (script is FluxCustomAddon) // sus partes de Lua van aparte: en las canciones reciben otros datos
				group = (cast script : FluxCustomAddon).takeLuaParts().concat(group);
			for (part in group)
			{
				part.setParentInstance(null); // no pertenece a ningún estado
				globalScripts.push(part);
				part.call('onCreate');
			}
		}
	}

	static function findStateFiles(name:String):Array<String>
	{
		var result:Array<String> = [];
		if (name == null || name.length == 0)
			return result;
		for (folder in directories('states/'))
			for (ext in FluxScriptHandler.getMenuExtensions())
			{
				var path:String = folder + name + ext;
				if (FileSystem.exists(path) && !result.contains(path))
					result.push(path);
			}
		return result;
	}

	static function directories(sub:String):Array<String>
	{
		var list:Array<String> = [];
		for (folder in Mods.directoriesWithFile(Paths.getSharedPath(), sub))
		{
			var path:String = folder.endsWith('/') ? folder : folder + '/';
			if (!list.contains(path))
				list.push(path);
		}
		#if MODS_ALLOWED
		// Los menús hacen Mods.loadTopMod() recién en su create(): si se viene de Freeplay con otra canción elegida,
		// todavía está puesto el mod de esa canción.
		var top:String = inMenu ? Mods.parseList().enabled[0] : null;
		if (top != null && top.length > 0)
		{
			var path:String = Paths.mods('$top/$sub');
			if (!list.contains(path) && FileSystem.exists(path))
				list.push(path);
		}
		#end
		return list;
	}

	static function listScripts(folder:String, includeGlobal:Bool = false):Array<String>
	{
		var result:Array<String> = [];
		if (!FileSystem.exists(folder) || !FileSystem.isDirectory(folder))
			return result;
		var entries:Array<String> = FileSystem.readDirectory(folder);
		entries.sort(function(a:String, b:String):Int return a < b ? -1 : (a > b ? 1 : 0));
		for (entry in entries)
			if (FluxScriptHandler.isSupported(entry, true) || (includeGlobal && FluxScriptHandler.isGlobalScript(entry)))
				#if FLUX_LUASLICE if (!flux.luaslice.FluxLuaSliceMods.owns(folder + entry)) #end // los .lua/.luag de LuaSlice no
				result.push(folder + entry);
		return result;
	}

	/** Los .hxsg, .luaug, .ssg, .luag... de una carpeta */
	static function listGlobalScripts(folder:String):Array<String>
	{
		var result:Array<String> = [];
		if (!FileSystem.exists(folder) || !FileSystem.isDirectory(folder))
			return result;
		var entries:Array<String> = FileSystem.readDirectory(folder);
		entries.sort(function(a:String, b:String):Int return a < b ? -1 : (a > b ? 1 : 0));
		for (entry in entries)
			if (FluxScriptHandler.isGlobalScript(entry))
				#if FLUX_LUASLICE if (!flux.luaslice.FluxLuaSliceMods.owns(folder + entry)) #end // los .luag de LuaSlice son de LuaSlice
				result.push(folder + entry);
		return result;
	}

	// ----- Llamadas -----

	static function callState(name:String, args:Array<Dynamic>):Void
		for (script in stateScripts.copy())
			if (script != null && script.active)
				script.call(name, args);

	static function callGlobals(name:String, args:Array<Dynamic>):Void
		for (script in globalScripts.copy())
			if (script != null && script.active)
				script.call(name, args);

	static function callAll(name:String, args:Array<Dynamic>):Void
	{
		callGlobals(name, args);
		callState(name, args);
	}
}

#end
