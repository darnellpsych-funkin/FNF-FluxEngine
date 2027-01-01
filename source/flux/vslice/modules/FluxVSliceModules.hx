package flux.vslice.modules;

#if FLUX_VSLICE_SCRIPTS
import backend.Conductor;
import backend.Difficulty;
import backend.Mods;
import backend.Paths;
import flixel.FlxG;
import flixel.FlxState;
import flixel.FlxSubState;
import flixel.util.FlxColor;
import flux.vslice.api.Module;
import flux.vslice.api.NoteKind;
import flux.vslice.api.ScriptEvent;
import flux.vslice.api.SongEvent;
import flux.vslice.api.VSBaseCharacter;
import flux.vslice.api.VSDialogue;
import flux.vslice.api.VSLevel;
import flux.vslice.api.VSScripted;
import flux.vslice.api.VSliceApi.VSScoring;
import flux.vslice.api.VSliceApi.VSSongEventData;
import flux.vslice.modules.FluxScriptedSprites;
import flux.vslice.modules.HxcLoader;
import flux.vslice.modules.VSliceProxies.VSNoteData;
import flux.vslice.modules.VSliceProxies.VSSong;
import flux.vslice.modules.VSliceProxies.VSStage;
import haxe.ds.ObjectMap;
import objects.Character;
import objects.Note;
import rulescript.RuleScript;
import rulescript.scriptedClass.RuleScriptedClassUtil;
import states.PlayState;
import substates.GameOverSubstate;
import sys.FileSystem;
import sys.io.File;

using StringTools;

typedef VSliceClassInfo =
{
	var name:String;
	var superName:String;
	var mod:String;
	var file:String;

	/** El primer texto del `super(...)` del constructor (el id del personaje, escenario...). */
	var ?superId:String;

	/** La clase padre como la importa el .hxc ("funkin.play.stage.Stage"), o null si no la importa. */
	var ?superPath:String;
}

/** Una clase de un .hxc y de dónde salió. */
typedef HxcFile =
{
	var mod:String;
	var file:String;
	var hxc:HxcClass;
}

/**
 * Módulos de V-Slice (.hxc) en Flux Engine.
 *
 * Al empezar el juego (y cada vez que cambia la lista de mods activos) busca
 * los .hxc de todos los mods activos, crea una instancia de cada clase que
 * hace `extends Module` y le manda los eventos del juego, igual que el
 * ModuleHandler de V-Slice:
 *
 *   - onUpdate (cada frame, en cualquier menú), onStateChangeBegin/End,
 *     onSubStateOpenEnd/CloseEnd, onFocusLost/Gained, onCreate/onDestroy.
 *   - En PlayState: onSongLoaded, onCountdownStart/Step/End, onSongStart,
 *     onSongEnd, onNoteIncoming, onNoteHit, onNoteMiss, onNoteGhostMiss,
 *     onSongEvent, onBeatHit, onStepHit, onPause, onResume, onGameOver.
 *     Los que se pueden cancelar (event.cancel()) frenan lo que haría Psych.
 *
 * También los tipos de nota (`extends NoteKind` / `ScriptedNoteKind`): reciben
 * los eventos de las notas de su tipo y los demás eventos de la canción.
 * Y los eventos del chart con script (`extends SongEvent` / `ScriptedSongEvent`):
 * Flux llama a su handleEvent(data) cuando la canción llega a un evento con su id.
 *
 * Y las clases de una canción, un escenario o un personaje (`extends Song`, `Stage`,
 * `SparrowCharacter`...): las canciones se crean al cargar el mod (como en V-Slice, el objeto
 * es el mismo entre partida y partida) y los escenarios y personajes, cuando una canción los usa.
 * Reciben los eventos de la canción en el orden de V-Slice: módulos, canción, eventos, tipos de
 * nota, escenario y personajes.
 *
 * Las clases de Dave Engine (`extends Character` / `extends Stage`) se guardan
 * para los personajes y escenarios de Dave (flux.dave.DaveScripts).
 * Los substates (`extends MusicBeatSubState`), sprites, grupos y shaders los crea otro script con `new`.
 */
class FluxVSliceModules
{
	/** Módulos activos ordenados por prioridad. */
	public static var modules(default, null):Array<Module> = [];

	/** Tipos de nota de los .hxc (tipo de nota del chart -> script). */
	public static var noteKinds(default, null):Map<String, NoteKind> = new Map<String, NoteKind>();

	/** La skin de notas que pide un tipo de nota (`noteStyleId` de su NoteKind), o null. */
	public static function noteStyleOf(type:String):String
	{
		var kind:NoteKind = noteKinds.get(type);
		return kind != null && kind.noteStyleId != null && kind.noteStyleId.length > 0 ? kind.noteStyleId : null;
	}

	/** Eventos con script de los .hxc (id del evento -> script). */
	public static var songEvents(default, null):Map<String, SongEvent> = new Map<String, SongEvent>();

	/** Los eventos con script que usa la canción actual (reciben los eventos de PlayState). */
	public static var activeEvents(default, null):Array<SongEvent> = [];

	/** Clases encontradas en los .hxc (nombre -> datos). */
	public static var classes(default, null):Map<String, VSliceClassInfo> = new Map<String, VSliceClassInfo>();

	/** Mods activos cuando se cargaron los módulos. */
	public static var enabledMods(default, null):Array<String> = [];

	/** Nota que un módulo está pegando ahora mismo (para no mandar onNoteHit dos veces). */
	public static var moduleNoteHit:Note = null;

	static var classOrder:Array<String> = [];
	static var moduleInfo:ObjectMap<Module, VSliceClassInfo> = new ObjectMap<Module, VSliceClassInfo>();
	static var kindInfo:ObjectMap<NoteKind, VSliceClassInfo> = new ObjectMap<NoteKind, VSliceClassInfo>();
	static var eventInfo:ObjectMap<SongEvent, VSliceClassInfo> = new ObjectMap<SongEvent, VSliceClassInfo>();
	static var initialized:Bool = false;
	static var loadedSignature:String = null;
	static var hookedState:FlxState = null;
	static var currentMod:String = null;
	static var errorCounts:Map<String, Int> = new Map<String, Int>();
	static var missingReported:Map<String, Bool> = new Map<String, Bool>();

	/** Carpetas de un mod donde nunca hay .hxc (para buscar más rápido). */
	static var SKIP_FOLDERS:Array<String> = ['images', 'music', 'sounds', 'songs', 'videos', 'fonts', 'shaders'];

	public static function init():Void
	{
		if (initialized)
			return;
		initialized = true;

		#if FLUX_SCRIPTS_ALLOWED
		flux.scripting.FluxScriptHandler.init();
		#end
		RuleScriptedClassUtil.buildBridge = buildRuleScript;

		FlxG.signals.preStateCreate.add(onPreStateCreate);
		FlxG.signals.postStateSwitch.add(onPostStateSwitch);
		FlxG.signals.postUpdate.add(onPostUpdate);
		FlxG.signals.focusLost.add(function() if (hasModules()) callEvent(new FocusScriptEvent(ScriptEventType.FOCUS_LOST)));
		FlxG.signals.focusGained.add(function() if (hasModules()) callEvent(new FocusScriptEvent(ScriptEventType.FOCUS_GAINED)));
		#if FLUX_LUASLICE
		flux.luaslice.FluxLuaSliceStates.init(); // los scripts de Lua de los mods de LuaSlice en los menús
		#end
	}

	/** Si hay algo a quien mandarle eventos (módulos, tipos de nota, eventos o scripts de la canción). */
	public static inline function hasModules():Bool
		return modules.length > 0 || noteKindCount > 0 || activeEvents.length > 0 || playScripts || conversation != null #if FLUX_LUASLICE || flux.luaslice.FluxLuaSlice.hasScripts() #end;

	static var noteKindCount:Int = 0;

	/** Si la partida tiene una canción, un escenario o un personaje con script. */
	static var playScripts:Bool = false;

	/** Las canciones con script (id -> una por cada mod que trae un script para ella). */
	static var songScripts:Map<String, Array<VSSong>> = new Map<String, Array<VSSong>>();
	static var levelScripts:Map<String, Array<VSLevel>> = new Map<String, Array<VSLevel>>();

	/** Los escenarios con script (id -> clase de cada mod). */
	static var stageClasses:Map<String, Array<VSliceClassInfo>> = new Map<String, Array<VSliceClassInfo>>();

	/** Los personajes con script (id -> clase de cada mod). */
	static var characterClasses:Map<String, Array<VSliceClassInfo>> = new Map<String, Array<VSliceClassInfo>>();

	/** Las conversaciones, cajas y personajes que hablan con script ("conversations/<id>" -> clase de cada mod). */
	static var dialogueClasses:Map<String, Array<VSliceClassInfo>> = new Map<String, Array<VSliceClassInfo>>();

	// ----- Carga -----

	/** Carga los módulos de nuevo si cambió la lista de mods (o siempre si force es true). */
	public static function reload(force:Bool = false):Void
	{
		var mods:Array<String> = getEnabledMods();
		var signature:String = mods.join('|');
		if (!force && signature == loadedSignature)
			return;
		loadedSignature = signature;
		enabledMods = mods;

		unloadAll();

		var merges:Array<HxcFile> = [];
		for (mod in mods)
		{
			var files:Array<String> = [];
			collectFiles(Paths.mods(mod), 0, files);
			for (file in files)
				readFile(mod, file);

			files = [];
			collectFiles(Paths.mods('$mod/_merge'), 0, files);
			for (file in files)
				for (c in parseFile(file))
					merges.push({mod: mod, file: file, hxc: c});
		}
		registerFiles(merges);

		var loaded:Array<String> = [];
		var loadedKinds:Array<String> = [];
		var loadedEvents:Array<String> = [];
		var loadedPlay:Array<String> = [];
		var loadedDave:Array<String> = [];
		var ignored:Array<String> = [];
		#if FLUX_DAVE_SCRIPTS
		// los mods de Dave Engine: tienen clases que solo existen en Dave (Character, SongModule...)
		var daveMods:Map<String, Bool> = new Map<String, Bool>();
		for (name in classOrder)
			if (flux.dave.DaveScripts.isDaveOnlyClass(classes.get(name).superName))
				daveMods.set(classes.get(name).mod, true);
		#end
		for (name in classOrder)
		{
			var info:VSliceClassInfo = classes.get(name);
			if (info.superName == 'SongEvent' || info.superName == 'ScriptedSongEvent')
			{
				var songEvent:SongEvent = null;
				try
				{
					songEvent = new FluxScriptedSongEvent(info.name, [info.name]);
				}
				catch (e:Dynamic)
				{
					reportError('${info.name} (${info.file})', 'no se pudo crear: ' + errorText(e));
					continue;
				}
				if (songEvent.id == null || songEvent.id.length == 0)
					songEvent.id = info.name;
				eventInfo.set(songEvent, info);
				songEvents.set(songEvent.id, songEvent);
				loadedEvents.push('${songEvent.id} (${info.name}) [${info.mod}]');
				continue;
			}
			if (info.superName == 'NoteKind' || info.superName == 'ScriptedNoteKind')
			{
				var kind:NoteKind = null;
				try
				{
					kind = new FluxScriptedNoteKind(info.name, [info.name]);
				}
				catch (e:Dynamic)
				{
					reportError('${info.name} (${info.file})', 'no se pudo crear: ' + errorText(e));
					continue;
				}
				if (kind.noteKind == null || kind.noteKind.length == 0)
					kind.noteKind = info.name;
				kindInfo.set(kind, info);
				noteKinds.set(kind.noteKind, kind);
				loadedKinds.push('${kind.noteKind} (${info.name}) [${info.mod}]');
				continue;
			}
			// una canción con script: el objeto es el mismo mientras el mod está activo (como en V-Slice)
			if (info.superName == 'Song' || info.superName == 'ScriptedSong')
			{
				var song:VSSong = null;
				try
				{
					song = new FluxScriptedSong(info.name, [info.superId != null ? info.superId : info.name]);
				}
				catch (e:Dynamic)
				{
					reportError('${info.name} (${info.file})', 'no se pudo crear: ' + errorText(e));
					continue;
				}
				addTo(songScripts, song.id, song);
				loadedPlay.push('canción ${song.id} [${info.mod}]');
				continue;
			}
			// una semana del modo historia con script (lo usa FluxVSliceStory)
			if (info.superName == 'Level' || info.superName == 'ScriptedLevel')
			{
				var level:VSLevel = null;
				try
				{
					level = new FluxScriptedLevel(info.name, [info.superId != null ? info.superId : info.name]);
				}
				catch (e:Dynamic)
				{
					reportError('${info.name} (${info.file})', 'no se pudo crear: ' + errorText(e));
					continue;
				}
				addTo(levelScripts, level.id, level);
				loadedPlay.push('semana ${level.id} [${info.mod}]');
				continue;
			}
			// escenarios y personajes con script: se crean cuando la canción los usa
			if (isStageClass(info))
			{
				addTo(stageClasses, info.superId != null ? info.superId : info.name, info);
				loadedPlay.push('escenario ${info.superId != null ? info.superId : info.name} [${info.mod}]');
				continue;
			}
			if (CHARACTER_CLASSES.contains(info.superName) || isBaseGameCharacter(info.superName))
			{
				addTo(characterClasses, info.superId != null ? info.superId : info.name, info);
				loadedPlay.push('personaje ${info.superId != null ? info.superId : info.name} [${info.mod}]');
				continue;
			}
			var folder:String = switch (info.superName)
			{
				case 'Conversation' | 'ScriptedConversation': 'conversations';
				case 'DialogueBox' | 'ScriptedDialogueBox': 'boxes';
				case 'Speaker' | 'ScriptedSpeaker': 'speakers';
				default: null;
			}
			if (folder != null)
			{
				addTo(dialogueClasses, '$folder/${info.superId != null ? info.superId : info.name}', info);
				loadedPlay.push('diálogo ${info.superId != null ? info.superId : info.name} [${info.mod}]');
				continue;
			}
			#if FLUX_DAVE_SCRIPTS
			// personajes, escenarios y módulos de Dave Engine (se crean cuando la canción los usa)
			if (flux.dave.DaveScripts.register(info.name, info.superName, info.superId, info.file, info.mod, daveMods.exists(info.mod)))
			{
				if (!info.superName.endsWith('Module'))
					loadedDave.push('${info.superId != null ? info.superId : info.name} (${info.name}) [${info.mod}]');
				continue;
			}
			#end
			if (isCreatable(info.superName))
				continue; // otro script lo crea con `new` (createScripted)
			if (info.superName != 'Module' && info.superName != 'ScriptedModule')
			{
				ignored.push('${info.name} (extends ${info.superName})');
				continue;
			}

			var module:Module = null;
			try
			{
				module = new FluxScriptedModule(info.name, [info.name]);
			}
			catch (e:Dynamic)
			{
				reportError('${info.name} (${info.file})', 'no se pudo crear: ' + errorText(e));
				continue;
			}
			moduleInfo.set(module, info);
			modules.push(module);
			loaded.push('${info.name} [${info.mod}]');
		}
		reorder();

		noteKindCount = Lambda.count(noteKinds);
		if (loaded.length > 0)
			log('Módulos de V-Slice cargados: ' + loaded.join(', '));
		if (loadedKinds.length > 0)
			log('Tipos de nota de V-Slice cargados: ' + loadedKinds.join(', '));
		if (loadedEvents.length > 0)
			log('Eventos de V-Slice cargados: ' + loadedEvents.join(', '));
		if (loadedPlay.length > 0)
			log('Scripts de canciones de V-Slice: ' + loadedPlay.join(', '));
		if (loadedDave.length > 0)
			log('Personajes y escenarios de Dave Engine: ' + loadedDave.join(', '));
		#if FLUX_DAVE_SCRIPTS
		var daveModules:Array<String> = flux.dave.DaveModules.load(); // los globales se crean ya; los SongModule, en su canción
		if (daveModules.length > 0)
			log('Módulos de Dave Engine: ' + daveModules.join(', '));
		#end
		if (ignored.length > 0)
			log('Clases de los .hxc que SKEngine todavía no usa: ' + ignored.join(', '));

		callEvent(new ScriptEvent(ScriptEventType.CREATE));
	}

	static function unloadAll():Void
	{
		if (hasModules())
			callEvent(new ScriptEvent(ScriptEventType.DESTROY));
		for (name in classOrder)
			RuleScriptedClassUtil.types.remove(name);
		#if FLUX_DAVE_SCRIPTS
		flux.dave.DaveScripts.clear();
		#end
		modules = [];
		moduleInfo = new ObjectMap<Module, VSliceClassInfo>();
		noteKinds = new Map<String, NoteKind>();
		kindInfo = new ObjectMap<NoteKind, VSliceClassInfo>();
		noteKindCount = 0;
		songEvents = new Map<String, SongEvent>();
		eventInfo = new ObjectMap<SongEvent, VSliceClassInfo>();
		activeEvents = [];
		songScripts = new Map<String, Array<VSSong>>();
		levelScripts = new Map<String, Array<VSLevel>>();
		stageClasses = new Map<String, Array<VSliceClassInfo>>();
		characterClasses = new Map<String, Array<VSliceClassInfo>>();
		dialogueClasses = new Map<String, Array<VSliceClassInfo>>();
		playScripts = false;
		classes = new Map<String, VSliceClassInfo>();
		classOrder = [];
		errorCounts = new Map<String, Int>();
		missingReported = new Map<String, Bool>();
	}

	static function getEnabledMods():Array<String>
	{
		var list:Array<String> = [];
		#if MODS_ALLOWED
		try
		{
			for (mod in Mods.parseList().enabled)
				if (mod != null && mod.length > 0 && FileSystem.isDirectory(Paths.mods(mod)))
					list.push(mod);
		}
		catch (e:Dynamic)
		{
			log('No se pudo leer modsList.txt: $e');
		}
		#end
		return list;
	}

	static function collectFiles(dir:String, depth:Int, out:Array<String>):Void
	{
		if (depth > 8 || !FileSystem.exists(dir) || !FileSystem.isDirectory(dir))
			return;
		var entries:Array<String> = FileSystem.readDirectory(dir);
		entries.sort(function(a:String, b:String):Int return a < b ? -1 : (a > b ? 1 : 0));
		for (entry in entries)
		{
			var path:String = dir + '/' + entry;
			if (FileSystem.isDirectory(path))
			{
				if (depth == 0 && (SKIP_FOLDERS.contains(entry.toLowerCase()) || entry == '_merge' || entry == '_append'))
					continue;
				collectFiles(path, depth + 1, out);
			}
			else if (entry.toLowerCase().endsWith('.hxc'))
				out.push(path);
		}
	}

	/** Las clases leídas, antes de unirlas (nombre -> clase). */
	static var read:Map<String, HxcFile> = new Map<String, HxcFile>();

	static function parseFile(file:String):Array<HxcClass>
	{
		try
		{
			return HxcLoader.parse(File.getContent(file), file);
		}
		catch (e:Dynamic)
		{
			reportError(file, 'no se pudo leer: ' + errorText(e));
			return [];
		}
	}

	static function readFile(mod:String, file:String):Void
	{
		for (c in parseFile(file))
		{
			if (read.exists(c.name))
			{
				log('La clase ${c.name} está repetida (${read.get(c.name).file} y $file); se usa la de $file.');
				classOrder.remove(c.name);
			}
			read.set(c.name, {mod: mod, file: file, hxc: c});
			classOrder.push(c.name);
		}
	}

	/** Con todos los archivos leídos: los cambios de `_merge`, las clases que heredan de otras y el registro en RuleScript. */
	static function registerFiles(merges:Array<HxcFile>):Void
	{
		for (merge in merges)
		{
			var name:String = merge.hxc.name;
			var base:HxcFile = read.get(name);
			if (base != null)
			{
				HxcLoader.merge(base.hxc, merge.hxc);
				continue;
			}
			// cambia un script del juego base, que Flux no tiene: queda como un script más para ese escenario, canción o personaje
			// (si no recibe eventos no hace nada, pero otra clase puede heredar de él)
			var file:String = merge.file.substr(merge.file.lastIndexOf('/') + 1);
			if (merge.hxc.superId == null)
				merge.hxc.superId = file.substr(0, file.lastIndexOf('.'));
			read.set(name, merge);
			if (hasEvents(merge.hxc))
				classOrder.push(name);
		}

		for (name => file in read)
		{
			try
			{
				HxcLoader.link(file.hxc, parent -> read.exists(parent) ? read.get(parent).hxc : null);
			}
			catch (e:Dynamic)
			{
				reportError('$name (${file.file})', 'no se pudo leer: ' + errorText(e));
				classOrder.remove(name);
			}
		}
		for (name in classOrder)
		{
			var file:HxcFile = read.get(name);
			classes.set(name, {
				name: name,
				superName: file.hxc.superName,
				mod: file.mod,
				file: file.file,
				superId: file.hxc.superId,
				superPath: file.hxc.superPath
			});
			RuleScriptedClassUtil.registerRuleScriptedClass(name, file.hxc.expr);
		}
		read = new Map<String, HxcFile>();
	}

	/** Si la clase tiene alguna función de evento (onUpdate, onNoteHit...) o su constructor. */
	static function hasEvents(c:HxcClass):Bool
	{
		for (field in c.decl.fields)
			if (field.name == 'new' || (field.name.startsWith('on') && field.name.charAt(2) != field.name.charAt(2).toLowerCase()))
				return true;
		return false;
	}

	/** Las clases de V-Slice de las que puede salir un personaje con script. */
	static var CHARACTER_CLASSES:Array<String> = [
		'SparrowCharacter', 'MultiSparrowCharacter', 'PackerCharacter', 'AnimateAtlasCharacter', 'MultiAnimateAtlasCharacter', 'BaseCharacter',
		'ScriptedSparrowCharacter', 'ScriptedMultiSparrowCharacter', 'ScriptedPackerCharacter', 'ScriptedAnimateAtlasCharacter',
		'ScriptedMultiAnimateAtlasCharacter', 'ScriptedBaseCharacter'
	];

	/**
	 * Un personaje que sale de uno de los scripts del juego base (`extends PicoPlayerBaseCharacter`), que Flux no trae:
	 * va como un personaje común, con lo que diga su JSON.
	 */
	static function isBaseGameCharacter(superName:String):Bool
		return superName != null && superName != 'Character' && superName.endsWith('Character') && !classes.exists(superName);

	/** Si es un escenario de V-Slice (los de Dave Engine también hacen `extends Stage`, pero importan el suyo). */
	static function isStageClass(info:VSliceClassInfo):Bool
	{
		if (info.superName != 'Stage' && info.superName != 'ScriptedStage')
			return false;
		#if FLUX_DAVE_SCRIPTS
		return info.superPath != null && info.superPath.startsWith('funkin.');
		#else
		return true;
		#end
	}

	/** Las clases que un script puede crear con `new` desde otro. */
	static function isCreatable(superName:String):Bool
	{
		return switch (superName)
		{
			case 'MusicBeatSubState' | 'ScriptedMusicBeatSubState' | 'FlxSubState' | 'ScriptedFlxSubState': true;
			case 'FunkinSprite' | 'ScriptedFunkinSprite' | 'FlxSprite' | 'ScriptedFlxSprite': true;
			case 'StageProp' | 'ScriptedStageProp' | 'Bopper' | 'ScriptedBopper': true;
			case 'FlxSpriteGroup' | 'ScriptedFlxSpriteGroup' | 'FlxTypedSpriteGroup' | 'ScriptedFlxTypedSpriteGroup': true;
			case 'FlxRuntimeShader' | 'ScriptedFlxRuntimeShader': true;
			default: false;
		}
	}

	/**
	 * `new MiClase(...)` de una clase de un .hxc (un substate, un sprite, un grupo o un shader).
	 * Devuelve null si no es una de esas.
	 */
	public static function createScripted(name:String, args:Array<Dynamic>):Dynamic
	{
		var info:VSliceClassInfo = classes.get(name);
		if (info == null || !isCreatable(info.superName))
			return null;
		if (args == null)
			args = [];
		return switch (info.superName)
		{
			case 'FunkinSprite' | 'ScriptedFunkinSprite' | 'FlxSprite' | 'ScriptedFlxSprite': new FluxScriptedSprite(name, args);
			case 'StageProp' | 'ScriptedStageProp' | 'Bopper' | 'ScriptedBopper': new FluxScriptedBopper(name, args);
			case 'FlxSpriteGroup' | 'ScriptedFlxSpriteGroup' | 'FlxTypedSpriteGroup' | 'ScriptedFlxTypedSpriteGroup': new FluxScriptedSpriteGroup(name, args);
			case 'FlxRuntimeShader' | 'ScriptedFlxRuntimeShader': new FluxScriptedShader(name, args);
			default: new FluxScriptedSubState(name, args);
		}
	}

	static function addTo<T>(map:Map<String, Array<T>>, id:String, value:T):Void
	{
		if (!map.exists(id))
			map.set(id, []);
		map.get(id).push(value);
	}

	/** Si varios mods traen lo mismo: el del mod de la canción y, si no, el último de la lista. */
	static function pick<T>(list:Array<T>, modOf:T->String):T
	{
		if (list == null || list.length == 0)
			return null;
		for (value in list)
			if (modOf(value) == Mods.currentModDirectory)
				return value;
		return list[list.length - 1];
	}

	// ----- Canciones, escenarios y personajes con script -----

	/** La canción con script para ese id, o null si no hay. */
	public static function songFor(id:String):VSSong
	{
		var song:VSSong = pick(songScripts.get(id), song -> song.scriptInfo != null ? song.scriptInfo.mod : null);
		if (song != null)
			playScripts = true;
		return song;
	}

	/** La semana con script para ese id (`class X extends Level`), o null si no hay. */
	public static function levelFor(id:String):VSLevel
		return pick(levelScripts.get(id), level -> level.scriptInfo != null ? level.scriptInfo.mod : null);

	/** Llama a algo de un script desde un menú: si falla, avisa y el menú sigue. */
	public static function safely(where:String, run:Void->Void):Void
	{
		try
		{
			run();
		}
		catch (e:Dynamic)
		{
			reportError(where, errorText(e));
		}
	}

	/** Un escenario nuevo con su script, o null si ninguno trae uno para él. */
	public static function createStage(id:String):VSStage
	{
		var info:VSliceClassInfo = pick(stageClasses.get(id), info -> info.mod);
		if (info == null)
			return null;
		var stage:VSStage = null;
		inMod(info.mod, function() {
			try
			{
				stage = new FluxScriptedStage(info.name, [id]);
			}
			catch (e:Dynamic)
			{
				reportError('${info.name} (${info.file})', 'no se pudo crear: ' + errorText(e));
			}
		});
		if (stage != null)
			playScripts = true;
		return stage;
	}

	/**
	 * Un personaje de V-Slice con su script, o null si no tiene (o si hay uno de Psych con ese nombre).
	 * Lo llama Character.make. Como en V-Slice, recibe onCreate apenas se crea.
	 */
	public static function createCharacter(id:String, isPlayer:Bool):Character
	{
		var info:VSliceClassInfo = id != null ? pick(characterClasses.get(id), info -> info.mod) : null;
		if (info == null)
			return null;
		// el JSON puede estar en el mod de la canción o en el del script
		return withModFallback(function():Dynamic {
			if (flux.vslice.FluxVSliceCharacters.choose(id) == null)
				return null;
			var character:VSBaseCharacter = null;
			inMod(info.mod, function() {
				try
				{
					VSBaseCharacter.pendingPlayer = isPlayer;
					character = new FluxScriptedCharacter(info.name, [id]);
				}
				catch (e:Dynamic)
				{
					character = null;
					reportError('${info.name} (${info.file})', 'no se pudo crear: ' + errorText(e));
				}
			});
			if (character == null)
				return null;
			playScripts = true;
			dispatchTo(character, new ScriptEvent(ScriptEventType.CREATE));
			return character;
		});
	}

	// ----- Conversaciones -----

	/** La conversación que está corriendo, o null. */
	public static var conversation:VSConversation = null;

	/** La clase del script de una conversación ("conversations"), una caja ("boxes") o un personaje ("speakers"). */
	public static function dialogueClass(folder:String, id:String):VSliceClassInfo
		return pick(dialogueClasses.get('$folder/$id'), info -> info.mod);

	/** Crea un objeto con script usando los assets de su mod; null (y el error en pantalla) si falla. */
	public static function createFrom<T>(info:VSliceClassInfo, create:Void->T):T
	{
		var result:T = null;
		inMod(info.mod, function() {
			try
			{
				result = create();
			}
			catch (e:Dynamic)
			{
				reportError('${info.name} (${info.file})', 'no se pudo crear: ' + errorText(e));
			}
		});
		return result;
	}

	/** `PlayState.instance.startConversation('id')`: al terminar sigue la cuenta regresiva, si la canción no había empezado. */
	public static function startConversation(game:PlayState, id:String):Void
	{
		if (conversation != null)
			endConversation(game);
		var next:VSConversation = VSDialogues.conversation(id);
		if (next == null)
		{
			reportError('startConversation', 'no está la conversación "$id" (data/dialogue/conversations/$id.json)');
			continueSong(game);
			return;
		}
		game.inCutscene = true;
		if (!next.alive)
			next.revive();
		conversation = next;
		next.completeCallback = function() {
			if (conversation == next)
				endConversation(game);
			game.inCutscene = false;
			continueSong(game);
		};
		next.cameras = [game.camOther];
		VSliceAdapter.setZIndex(next, 1000);
		game.add(next);
		dispatchTo(next, new ScriptEvent(ScriptEventType.CREATE));
	}

	static function endConversation(game:PlayState):Void
	{
		var last:VSConversation = conversation;
		conversation = null;
		game.remove(last, true);
		last.kill();
	}

	static function continueSong(game:PlayState):Void
	{
		if (game.startingSong && !@:privateAccess game.startedCountdown)
			game.startCountdown();
	}

	/** Hace algo con los assets del mod de un script. */
	static function inMod(mod:String, run:Void->Void):Void
	{
		var previous:String = currentMod;
		currentMod = mod;
		run();
		currentMod = previous;
	}

	/** El Stage de V-Slice de la partida (null si no hay una). */
	public static function currentStage():VSStage
		return PlayState.instance != null ? VSliceAdapter.currentStageOf(PlayState.instance) : null;

	/** Si la canción de la partida tiene un script con esa función. */
	public static function songHandles(name:String):Bool
	{
		if (!playScripts || PlayState.instance == null)
			return false;
		var song:VSSong = VSliceAdapter.currentSongOf(PlayState.instance);
		return song != null && song.scriptInterp != null && song.scriptInterp.variables.exists(name);
	}

	/** Un script puso a este personaje en el escenario. */
	public static function characterAdded(character:Character):Void
	{
		if (character == null || !character.selfAnimated)
			return;
		playScripts = true;
		dispatchTo(character, new ScriptEvent(ScriptEventType.ADDED));
	}

	/** Si se está reiniciando la misma partida (pausa > reiniciar, o después de morir). */
	static var retrying:Bool = false;

	/** El chart de la última partida (al reiniciar, Psych usa el mismo objeto). */
	static var lastSong:Dynamic = null;

	/** La canción con script de la última partida, mientras no se sepa si se reinicia o se sale. */
	static var pendingSong:VSSong = null;

	/**
	 * Al empezar una partida (PlayState.create), con los props de Psych puestos y antes de crear a los
	 * personajes: se crean la canción y el escenario de V-Slice, y el script del escenario lo arma.
	 */
	public static function onStageCreate(game:PlayState):Void
	{
		playScripts = false;
		VSliceAdapter.currentSongOf(game);
		var stage:VSStage = VSliceAdapter.currentStageOf(game);
		if (stage != null && stage.scriptInterp != null)
			dispatchTo(stage, new ScriptEvent(ScriptEventType.CREATE));
	}

	/**
	 * El PlayState está poniendo a un personaje en el escenario (`role`: bf, dad o gf). Devuelve true
	 * si ya quedó en su lugar (si no, lo pone Psych).
	 */
	public static function placeCharacter(game:PlayState, character:Character, role:String):Bool
	{
		var stage:VSStage = VSliceAdapter.currentStageOf(game);
		var placed:Bool = false;
		if (stage != null && stage.scriptInterp != null)
		{
			inMod(stage.scriptInfo != null ? stage.scriptInfo.mod : currentMod, function() {
				try
				{
					placed = stage.placeFromGame(character, role);
				}
				catch (e:Dynamic)
				{
					reportError(describe(stage), errorText(e));
				}
			});
		}
		else if (game.vsliceStage != null)
		{
			game.vsliceStage.placeCharacter(character, role);
			placed = true;
		}
		if (!placed) // un personaje de V-Slice en un escenario de Psych
			placed = flux.vslice.FluxVSliceCharacters.placeOnPsychStage(game, character, role);
		VSliceAdapter.setCharacterRole(character, role);
		characterAdded(character);
		return placed;
	}

	/** En la cuenta regresiva los personajes con script bailan en sus beats (como los de Psych). */
	static function danceInCountdown(game:PlayState, counter:Int):Void
	{
		for (character in [game.gf, game.dad, game.boyfriend])
			if (character != null && character.selfAnimated)
			{
				var scripted:VSBaseCharacter = cast character;
				if (scripted.danceEvery > 0 && counter % Math.max(1, scripted.danceEvery) == 0)
					scripted.dance(scripted.shouldBop);
			}
	}

	/** Al salir de una partida (o al reiniciarla): onDestroy para el escenario y los personajes. */
	public static function onPlayStateDestroy(game:PlayState):Void
	{
		if (!playScripts)
			return;
		var event:ScriptEvent = new ScriptEvent(ScriptEventType.DESTROY);
		var stage:VSStage = VSliceAdapter.currentStageOf(game);
		if (stage != null)
		{
			if (stage.scriptInterp != null)
				dispatchTo(stage, event);
			stage.dispatchToCharacters(event);
		}
		var song:VSSong = VSliceAdapter.currentSongOf(game);
		if (song != null && song.scriptInterp != null)
			pendingSong = song; // su onDestroy espera: si es un reinicio, en V-Slice no se llama
	}

	/** RuleScript llama esto al crear cada FluxScriptedModule. */
	static function buildRuleScript(typeName:String, superInstance:Dynamic):RuleScript
	{
		var info:VSliceClassInfo = classes.get(typeName);
		var where:String = info != null ? '${info.name} (${info.file})' : typeName;

		var interp:FluxVSliceInterp = new FluxVSliceInterp();
		if (Std.isOfType(superInstance, VSScripted))
		{
			(cast superInstance : VSScripted).scriptInfo = info;
			(cast superInstance : VSScripted).scriptInterp = interp;
		}
		else if (Std.isOfType(superInstance, VSBaseCharacter))
		{
			(cast superInstance : VSBaseCharacter).scriptInfo = info;
			(cast superInstance : VSBaseCharacter).scriptInterp = interp;
		}
		else if (Std.isOfType(superInstance, IVSliceScripted))
		{
			(cast superInstance : IVSliceScripted).scriptInfo = info;
			(cast superInstance : IVSliceScripted).scriptInterp = interp;
		}
		#if FLUX_DAVE_SCRIPTS
		if (flux.dave.DaveScripts.isDaveClass(typeName))
			interp.enableDave(); // los imports por defecto de Dave Engine (PlayState, BGSprite, Paths...)
		#end
		var script:RuleScript = new RuleScript(interp);
		script.scriptName = info != null ? info.file : typeName;
		script.superInstance = superInstance;
		script.errorHandler = function(e:haxe.Exception):Dynamic {
			reportError(where, errorText(e));
			return null;
		};
		interp.skipNextRestore = true;
		script.execute(RuleScriptedClassUtil.types.get(typeName));
		// un error en una función que llama el juego sola (un tween, un timer...) se avisa, no cierra el juego
		interp.onCallbackError = function(e:Dynamic):Void reportError(where, errorText(e));

		if (interp.missingTypes.length > 0)
		{
			// una vez por archivo (las clases del mismo .hxc comparten los imports)
			var key:String = (info != null ? info.file : typeName) + '|' + interp.missingTypes.join(',');
			if (!missingReported.exists(key))
			{
				missingReported.set(key, true);
				log('${info != null ? info.file : typeName} usa cosas de V-Slice que SKEngine todavía no tiene: ${interp.missingTypes.join(', ')} (esas partes no van a funcionar).');
			}
		}
		return script;
	}

	// ----- Eventos -----

	/**
	 * Manda el evento a todos los módulos activos (por prioridad) y, en una canción,
	 * a sus scripts (el orden del PlayState de V-Slice: módulos, canción, eventos,
	 * tipos de nota, escenario y personajes).
	 */
	public static function callEvent(event:ScriptEvent):Void
	{
		if (event == null)
			return;
		for (module in modules.copy())
		{
			if (module == null || !module.active)
				continue;
			dispatchTo(module, event);
			if (!event.shouldPropagate)
				return;
		}
		if (PlayState.instance != null && FlxG.state == PlayState.instance)
		{
			var game:PlayState = PlayState.instance;
			// con el menú de pausa (u otro) abierto la canción está quieta: sus scripts no reciben onUpdate
			if (event.type != ScriptEventType.UPDATE || game.subState == null || game.persistentUpdate)
				callPlayScripts(game, event);
			else if (GameOverSubstate.instance != null && game.subState == GameOverSubstate.instance)
			{
				var player:Character = GameOverSubstate.instance.boyfriend;
				if (player != null && player.selfAnimated)
					dispatchTo(player, event);
			}
			if (!event.shouldPropagate)
				return;
		}
		#if FLUX_LUASLICE
		// Flux Engine: al final, los scripts de Lua de los mods de LuaSlice (como en LuaSlice)
		if (event.shouldPropagate)
			flux.luaslice.FluxLuaSlice.dispatchEvent(event);
		#end
	}

	/** Los scripts de la canción, en el orden de V-Slice. */
	static function callPlayScripts(game:PlayState, event:ScriptEvent):Void
	{
		if (playScripts)
		{
			var song:VSSong = VSliceAdapter.currentSongOf(game);
			if (song != null && song.scriptInterp != null)
				dispatchTo(song, event);
			if (!event.shouldPropagate)
				return;
		}
		for (songEvent in activeEvents.copy())
		{
			dispatchTo(songEvent, event);
			if (!event.shouldPropagate)
				return;
		}
		if (noteKindCount > 0)
			callNoteKinds(event);
		if (!event.shouldPropagate)
			return;
		var stage:VSStage = playScripts ? VSliceAdapter.currentStageOf(game) : null;
		if (stage != null)
		{
			if (stage.scriptInterp != null)
				dispatchTo(stage, event);
			if (event.shouldPropagate)
				stage.dispatchToCharacters(event);
		}
		if (conversation != null && event.shouldPropagate)
			dispatchTo(conversation, event);
	}

	/**
	 * NoteKindManager.callEvent de V-Slice: un evento de una nota va solo al tipo
	 * de esa nota; los demás eventos van a todos los tipos de nota.
	 */
	public static function callNoteKinds(event:ScriptEvent):Void
	{
		if (event == null || noteKindCount == 0)
			return;
		if (Std.isOfType(event, NoteScriptEvent))
		{
			var note:Dynamic = (cast event : NoteScriptEvent).note;
			var kind:NoteKind = (note != null && Std.isOfType(note, Note)) ? noteKinds.get((cast note : Note).noteType) : null;
			if (kind != null)
				dispatchTo(kind, event);
			return;
		}
		for (kind in noteKinds)
		{
			dispatchTo(kind, event);
			if (!event.shouldPropagate)
				break;
		}
	}

	/** Lo que el tipo de nota de V-Slice cambia en la nota de Psych (noanim, sufijo, scoreable). */
	public static function applyNoteKind(note:Note):Void
	{
		if (note == null || noteKindCount == 0)
			return;
		var kind:NoteKind = noteKinds.get(note.noteType);
		if (kind == null)
			return;
		if (kind.noanim)
			note.noAnimation = true;
		if (kind.suffix != null && kind.suffix.length > 0)
			note.animSuffix = kind.suffix.startsWith('-') ? kind.suffix : '-' + kind.suffix; // "alt" -> "singLEFT-alt"
		if (!kind.scoreable)
			note.ratingDisabled = true;
	}

	/** Llama a onScriptEvent y a la función del evento (onUpdate, onNoteHit...) del objeto. */
	public static function dispatchTo(target:Dynamic, event:ScriptEvent):Void
	{
		if (target == null || event == null)
			return;

		var info:VSliceClassInfo = infoOf(target);
		var previousMod:String = currentMod;
		if (info != null)
			currentMod = info.mod;
		try
		{
			callMethod(target, 'onScriptEvent', event);
			if (event.shouldPropagate)
			{
				var method:String = ScriptEventType.methods.get(event.type);
				if (method != null)
					callMethod(target, method, event);
			}
		}
		catch (e:Dynamic)
		{
			reportError(describe(target), errorText(e));
		}
		currentMod = previousMod;
	}

	/** "MiClase (mods/x/scripts/y.hxc)" */
	static function describe(target:Dynamic):String
	{
		var info:VSliceClassInfo = infoOf(target);
		return info != null ? '${info.name} (${info.file})' : VSliceAdapter.describe(target);
	}

	/** De qué clase y archivo viene un objeto con script (para los errores y el mod). */
	static function infoOf(target:Dynamic):VSliceClassInfo
	{
		if (Std.isOfType(target, Module))
			return moduleInfo.get(cast target);
		if (Std.isOfType(target, NoteKind))
			return kindInfo.get(cast target);
		if (Std.isOfType(target, SongEvent))
			return eventInfo.get(cast target);
		if (Std.isOfType(target, VSScripted))
			return (cast target : VSScripted).scriptInfo;
		if (Std.isOfType(target, VSBaseCharacter))
			return (cast target : VSBaseCharacter).scriptInfo;
		if (Std.isOfType(target, IVSliceScripted))
			return (cast target : IVSliceScripted).scriptInfo;
		return null;
	}

	static function callMethod(target:Dynamic, name:String, event:ScriptEvent):Void
	{
		var fn:Dynamic = Reflect.getProperty(target, name);
		if (fn != null && Reflect.isFunction(fn))
			Reflect.callMethod(target, fn, [event]);
	}

	public static function getModule(moduleId:String):Module
	{
		for (module in modules)
			if (module.moduleId == moduleId)
				return module;
		for (module in modules)
		{
			var info:VSliceClassInfo = moduleInfo.get(module);
			if (info != null && info.name == moduleId)
				return module;
		}
		return null;
	}

	public static function reorder():Void
	{
		if (modules.length > 1)
			haxe.ds.ArraySort.sort(modules, function(a:Module, b:Module):Int return a.priority - b.priority);
	}

	/** El mod del script que está corriendo ahora (null si no es ninguno). */
	public static var scriptMod(get, never):String;

	static function get_scriptMod():String
		return currentMod;

	/** Cambia el mod de los assets de los scripts y devuelve el anterior (lo usan los scripts de LuaSlice). */
	public static function swapCurrentMod(mod:String):String
	{
		var previous:String = currentMod;
		currentMod = mod;
		return previous;
	}

	/**
	 * Para VSPaths: si no se encuentra un archivo en el mod actual de Psych,
	 * lo busca en el mod del módulo que está recibiendo el evento y después en
	 * los otros mods activos (como Polymod, que junta los archivos de todos:
	 * un mod de fans usa las imágenes del juego base que está en otro mod).
	 */
	public static function withModFallback(load:Void->Dynamic):Dynamic
	{
		var result:Dynamic = tryLoad(load);
		#if MODS_ALLOWED
		if (result == null)
		{
			var old:String = Mods.currentModDirectory;
			var tried:Array<String> = [old];
			var others:Array<String> = currentMod != null ? [currentMod] : [];
			for (mod in enabledMods)
				if (!others.contains(mod))
					others.push(mod);
			for (mod in others)
			{
				if (tried.contains(mod))
					continue;
				tried.push(mod);
				Mods.currentModDirectory = mod;
				result = tryLoad(load);
				if (result != null)
					break;
			}
			Mods.currentModDirectory = old;
		}
		#end
		return result;
	}

	static function tryLoad(load:Void->Dynamic):Dynamic
	{
		try
		{
			return load();
		}
		catch (e:Dynamic)
		{
			return null;
		}
	}

	// ----- Señales de Flixel -----

	static function onPreStateCreate(state:FlxState):Void
	{
		// la misma partida otra vez (Psych reinicia creando otro PlayState con el mismo chart)
		var playing:Bool = Std.isOfType(state, PlayState);
		retrying = playing && lastSong != null && PlayState.SONG == lastSong;
		lastSong = playing ? PlayState.SONG : null;
		if (pendingSong != null)
		{
			var song:VSSong = pendingSong;
			pendingSong = null;
			if (!retrying)
				dispatchTo(song, new ScriptEvent(ScriptEventType.DESTROY));
		}

		reload();
		VSliceAdapter.clear();
		VSDialogues.clear();
		conversation = null;
		activeEvents = [];
		playScripts = false;
		if (hasModules())
			callEvent(new StateChangeScriptEvent(ScriptEventType.STATE_CHANGE_BEGIN, state, true));
	}

	static function onPostStateSwitch():Void
	{
		var state:FlxState = FlxG.state;
		if (state != null && state != hookedState)
		{
			hookedState = state;
			state.subStateOpened.add(function(sub:FlxSubState) {
				if (hasModules())
					callEvent(new SubStateScriptEvent(ScriptEventType.SUBSTATE_OPEN_END, sub, true));
			});
			state.subStateClosed.add(function(sub:FlxSubState) {
				if (hasModules())
					callEvent(new SubStateScriptEvent(ScriptEventType.SUBSTATE_CLOSE_END, sub, true));
			});
		}
		if (hasModules())
			callEvent(new StateChangeScriptEvent(ScriptEventType.STATE_CHANGE_END, state, true));
	}

	static function onPostUpdate():Void
	{
		if (hasModules())
			callEvent(new UpdateScriptEvent(FlxG.elapsed));
	}

	// ----- Eventos de PlayState (los llama PlayState.hx) -----

	public static function onSongLoaded(game:PlayState):Void
	{
		// los eventos con script que usa esta canción (como SongEventRegistry.resetEvents)
		activeEvents = [];
		var events:Array<VSSongEventData> = VSliceAdapter.getField(game, 'songEvents');
		if (events != null)
			for (event in events)
			{
				var handler:SongEvent = songEvents.get(event.eventKind);
				if (handler != null && !activeEvents.contains(handler))
					activeEvents.push(handler);
			}

		if (!hasModules())
			return;
		// en V-Slice los receptores ya están cuando se carga la canción: los scripts los mueven desde acá
		if (flux.vslice.FluxVSlice.info(PlayState.SONG) != null)
			createStrums(game);
		var song:VSSong = VSliceAdapter.currentSongOf(game);
		var difficulty:String = Paths.formatToSongPath(Difficulty.getString());
		if (retrying)
			callEvent(new SongRetryEvent(difficulty, song.variation));

		var notes:Array<Dynamic> = [];
		for (note in game.unspawnNotes)
			if (note != null && !note.isSustainNote)
				notes.push(new VSNoteData(note));
		var count:Int = notes.length;
		var event:SongLoadScriptEvent = new SongLoadScriptEvent(song.id, difficulty, notes, events != null ? events.copy() : []);
		callEvent(event);
		if (event.notes != null && event.notes.length < count)
			removeNotes(game, event.notes);
		if (song.scriptInterp != null)
			dispatchTo(song, new ScriptEvent(ScriptEventType.CREATE));
	}

	/** Un script sacó notas de `event.notes` en onSongLoaded: se sacan de la canción (con sus notas largas). */
	static function removeNotes(game:PlayState, kept:Array<Dynamic>):Void
	{
		var keep:ObjectMap<Note, Bool> = new ObjectMap<Note, Bool>();
		for (data in kept)
			if (Std.isOfType(data, VSNoteData))
				keep.set((data : VSNoteData).note, true);
		for (note in game.unspawnNotes.copy())
		{
			var head:Note = note != null && note.isSustainNote ? note.parent : note;
			if (head != null && !keep.exists(head))
				game.unspawnNotes.remove(note);
		}
	}

	/** startWithoutCountdown vuelve a llamar a startCountdown: esa vez no se avisa a los scripts. */
	static var skipCountdownEvent:Bool = false;

	/**
	 * Un script canceló la cuenta regresiva (para mostrar un video, por ejemplo) y puso `isInCountdown = true`: en
	 * V-Slice la canción empieza sola cuando llega su momento, sin "3, 2, 1".
	 */
	public static function startWithoutCountdown(game:PlayState):Void
	{
		if (!game.startingSong || @:privateAccess game.startedCountdown || skipCountdownEvent)
			return;
		var skip:Bool = game.skipCountdown;
		game.skipCountdown = true;
		skipCountdownEvent = true;
		game.startCountdown();
		skipCountdownEvent = false;
		game.skipCountdown = skip;
		if (PlayState.startOnTime > 0)
			return;
		// startCountdown la dejó sonando desde el principio: todavía falta
		if (FlxG.sound.music != null)
			FlxG.sound.music.pause();
		game.vocals.pause();
		game.opponentVocals.pause();
		Conductor.songPosition = Conductor.offset - Conductor.crochet * 5;
	}

	static function createStrums(game:PlayState):Void
	{
		if (game.strumLineNotes == null || game.strumLineNotes.length > 0)
			return;
		if (game.skipCountdown || PlayState.startOnTime > 0)
			game.skipArrowStartTween = true;
		@:privateAccess game.generateStaticArrows(0);
		@:privateAccess game.generateStaticArrows(1);
	}

	/** Devuelve false si un módulo canceló la cuenta regresiva. */
	public static function onCountdownStart(game:PlayState):Bool
	{
		if (!hasModules() || skipCountdownEvent)
			return true;
		createStrums(game); // en V-Slice los receptores ya existen cuando empieza la cuenta regresiva (los módulos los usan acá)
		var event:CountdownScriptEvent = new CountdownScriptEvent(ScriptEventType.COUNTDOWN_START, CountdownStep.BEFORE, true);
		callEvent(event);
		if (event.eventCanceled)
			return false;
		// V-Slice muestra el HUD al empezar: los scripts lo esconden para una escena y no lo vuelven a mostrar
		if (flux.vslice.FluxVSlice.info(PlayState.SONG) != null)
			game.camHUD.visible = true;
		return true;
	}

	public static function onCountdownStep(game:PlayState, counter:Int):Void
	{
		if (!hasModules())
			return;
		if (playScripts)
			danceInCountdown(game, counter);
		var steps:Array<String> = [CountdownStep.THREE, CountdownStep.TWO, CountdownStep.ONE, CountdownStep.GO, CountdownStep.AFTER];
		var step:String = (counter >= 0 && counter < steps.length) ? steps[counter] : CountdownStep.AFTER;
		callEvent(new CountdownScriptEvent(ScriptEventType.COUNTDOWN_STEP, step, false));
		if (step == CountdownStep.AFTER)
			callEvent(new CountdownScriptEvent(ScriptEventType.COUNTDOWN_END, step, false));
	}

	public static function onSongStart(game:PlayState):Void
	{
		if (hasModules())
			callEvent(new ScriptEvent(ScriptEventType.SONG_START));
	}

	/** Devuelve false si un módulo canceló el final de la canción. */
	public static function onSongEnd(game:PlayState):Bool
	{
		if (hasModules())
		{
			var event:ScriptEvent = new ScriptEvent(ScriptEventType.SONG_END, true);
			callEvent(event);
			if (event.eventCanceled)
				return false;
		}
		#if FLUX_DAVE_SCRIPTS
		return flux.dave.FluxDaveStage.cancellable('onSongEnd', 'song_end'); // módulos y escenario de Dave Engine
		#else
		return true;
		#end
	}

	public static function onNoteIncoming(game:PlayState, note:Note):Void
	{
		applyNoteKind(note);
		if (hasModules() && note != null)
			callEvent(new NoteScriptEvent(ScriptEventType.NOTE_INCOMING, note, 0, game.combo, false));
	}

	/** Devuelve false si un módulo canceló el golpe (la nota no cuenta). */
	public static function onNoteHit(game:PlayState, note:Note):Bool
	{
		// en V-Slice una nota larga es una sola nota: las partes del sustain de Psych no son golpes aparte
		if (!hasModules() || note == null || note == moduleNoteHit || note.isSustainNote)
			return true;

		var hitDiff:Float = note.mustPress ? note.strumTime - Conductor.songPosition : 0;
		var judgement:String = VSScoring.judgeNote(hitDiff);
		var breaks:Bool = note.mustPress && (judgement == 'bad' || judgement == 'shit' || judgement == 'miss');
		var event:HitNoteScriptEvent = new HitNoteScriptEvent(note, note.hitHealth, VSScoring.scoreNote(hitDiff), judgement, breaks,
			breaks ? 0 : game.combo + (note.mustPress ? 1 : 0), hitDiff, judgement == 'sick');
		var health:Float = event.healthChange;
		callEvent(event);
		if (event.healthChange != health)
			note.hitHealth = event.healthChange; // un script cambió cuánta vida da
		return !event.eventCanceled;
	}

	/** Devuelve false si un módulo canceló el fallo. */
	public static function onNoteMiss(game:PlayState, note:Note):Bool
	{
		if (!hasModules() || note == null)
			return true;
		if (note.isSustainNote)
		{
			// soltar una nota larga antes de tiempo (onNoteHoldDrop, una sola vez por nota)
			var head:Note = note.parent;
			if (head == null || !head.wasGoodHit || droppedHolds.exists(head))
				return true;
			droppedHolds.set(head, true);
			var drop:HoldNoteScriptEvent = new HoldNoteScriptEvent(ScriptEventType.NOTE_HOLD_DROP, note, -note.missHealth, -10, true, game.combo);
			var damage:Float = drop.healthChange;
			callEvent(drop);
			if (drop.healthChange != damage)
				note.missHealth = -drop.healthChange;
			return !drop.eventCanceled;
		}
		var event:NoteScriptEvent = new NoteScriptEvent(ScriptEventType.NOTE_MISS, note, -note.missHealth, game.combo, true);
		var health:Float = event.healthChange;
		callEvent(event);
		if (event.healthChange != health)
			note.missHealth = -event.healthChange; // un script cambió cuánta vida saca
		return !event.eventCanceled;
	}

	/** Las notas largas que ya se soltaron (para mandar onNoteHoldDrop una sola vez). */
	static var droppedHolds:ObjectMap<Note, Bool> = new ObjectMap<Note, Bool>();

	/** Devuelve false si un módulo canceló el fallo por tocar sin nota. */
	public static function onGhostMiss(game:PlayState, direction:Int):Bool
	{
		if (!hasModules())
			return true;
		var event:GhostMissNoteScriptEvent = new GhostMissNoteScriptEvent(flux.keys.FluxKeys.dir4(direction), false, -game.pressMissDamage, -10);
		callEvent(event);
		return !event.eventCanceled;
	}

	/**
	 * Un evento del chart. Primero lo reciben los módulos (onSongEvent) y, si nadie
	 * lo canceló, lo hace su script (`extends SongEvent`) si tiene uno.
	 * Devuelve false si se canceló (Psych no lo procesa, los scripts sí lo reciben).
	 */
	public static function onSongEvent(game:PlayState, name:String, value1:String, value2:String, time:Float):Bool
	{
		var handler:SongEvent = songEvents.get(name);
		if (!hasModules() && handler == null)
			return true;
		var data:VSSongEventData = new VSSongEventData(time, name, eventValue(value1, value2));
		data.value1 = value1;
		data.value2 = value2;
		var event:SongEventScriptEvent = new SongEventScriptEvent(data);
		if (hasModules())
			callEvent(event);
		if (event.eventCanceled)
			return false;
		#if FLUX_VSLICE
		if (flux.vslice.FluxVSliceEvents.handles(name)) // ese lo hace Flux (ZoomCamera, Subtitles...)
			return true;
		#end
		runEventHandler(name, data);
		return true;
	}

	/** Si hay un evento con script con ese id. */
	public static inline function hasEventHandler(kind:String):Bool
		return kind != null && songEvents.exists(kind);

	/** Llama al handleEvent del evento con script (si hay uno para ese id). */
	public static function runEventHandler(kind:String, data:VSSongEventData):Void
	{
		var handler:SongEvent = kind != null ? songEvents.get(kind) : null;
		if (handler == null)
			return;
		var info:VSliceClassInfo = eventInfo.get(handler);
		var previousMod:String = currentMod;
		if (info != null)
			currentMod = info.mod;
		try
		{
			handler.handleEvent(data);
		}
		catch (e:Dynamic)
		{
			reportError(info != null ? '${info.name} (${info.file})' : 'evento $kind', errorText(e));
		}
		currentMod = previousMod;
		data.handled = true;
	}

	/** El valor de un evento convertido de V-Slice viene como JSON en value1. */
	public static function eventValue(value1:String, value2:String):Dynamic
	{
		var v1:String = value1 != null ? value1.trim() : '';
		var v2:String = value2 != null ? value2.trim() : '';
		if (v2.length == 0 && v1.length > 0)
		{
			var first:String = v1.charAt(0);
			if (first == '{' || first == '[' || first == '"')
			{
				var parsed:Dynamic = null;
				try
				{
					parsed = haxe.Json.parse(v1);
				}
				catch (e:Dynamic)
				{
					parsed = null;
				}
				if (parsed != null)
					return parsed;
			}
			var number:Float = Std.parseFloat(v1);
			if (!Math.isNaN(number))
				return number;
			return value1;
		}
		return {value1: value1, value2: value2};
	}

	public static function onBeatHit(game:PlayState, beat:Int, step:Int):Void
	{
		VSliceAdapter.beatHit(game, beat); // los personajes que agregaron los scripts bailan
		if (hasModules())
			callEvent(new SongTimeScriptEvent(ScriptEventType.SONG_BEAT_HIT, beat, step));
	}

	public static function onStepHit(game:PlayState, beat:Int, step:Int):Void
	{
		var stage:VSStage = VSliceAdapter.currentStageOf(game);
		if (stage != null && stage.boppers.length > 0)
			stage.stepBoppers(step);
		if (hasModules())
			callEvent(new SongTimeScriptEvent(ScriptEventType.SONG_STEP_HIT, beat, step));
	}

	/** Devuelve false si un módulo canceló la pausa. */
	public static function onPause(game:PlayState):Bool
	{
		if (!hasModules())
			return true;
		var event:PauseScriptEvent = new PauseScriptEvent(false);
		callEvent(event);
		return !event.eventCanceled;
	}

	public static function onResume(game:PlayState):Void
	{
		if (hasModules())
			callEvent(new ScriptEvent(ScriptEventType.RESUME));
	}

	/** Devuelve false si un módulo canceló la muerte. */
	public static function onGameOver(game:PlayState):Bool
	{
		if (hasModules())
		{
			var event:ScriptEvent = new ScriptEvent(ScriptEventType.GAME_OVER, true);
			callEvent(event);
			if (event.eventCanceled)
				return false;
		}
		#if FLUX_DAVE_SCRIPTS
		return flux.dave.FluxDaveStage.gameOver(game); // módulos, escenario y personajes de Dave Engine
		#else
		return true;
		#end
	}

	// ----- Mensajes -----

	static function log(text:String):Void
		trace('[V-Slice] $text');

	static function errorText(e:Dynamic):String
	{
		if (Std.isOfType(e, haxe.Exception))
			return (cast e : haxe.Exception).message;
		return Std.string(e);
	}

	/** Muestra un error de un módulo (en la consola y, si estás jugando, en pantalla). */
	public static function reportError(where:String, message:String):Void
	{
		var text:String = '[V-Slice] $where: $message';
		var count:Int = errorCounts.exists(text) ? errorCounts.get(text) + 1 : 1;
		errorCounts.set(text, count);
		if (count > 3)
			return;
		if (count == 3)
			text += ' (se repite, no se muestra más)';

		trace(text);
		#if (LUA_ALLOWED || HSCRIPT_ALLOWED || FLUX_SCRIPTS_ALLOWED)
		if (PlayState.instance != null && FlxG.state == PlayState.instance)
			PlayState.instance.addTextToDebug(text, FlxColor.RED);
		#end
	}
}
#end
