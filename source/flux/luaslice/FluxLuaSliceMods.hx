package flux.luaslice;

#if FLUX_LUASLICE
import flixel.FlxState;
import states.PlayState;

using StringTools;

/** Un script de un mod de LuaSlice y el mod al que pertenece. */
typedef LuaSliceFile =
{
	var path:String;
	var mod:String;
}

/**
 * Los mods de LuaSlice y dónde están sus scripts (las carpetas de LuaSlice):
 *
 *  - Un mod de LuaSlice es un mod activo con `_polymod_meta.json` (un mod de V-Slice). Sus
 *    `.lua` y `.luag` son de LuaSlice: Psych y los `.luag` de Flux no los cargan. Para que
 *    sus `.lua` sigan siendo de Psych, pon `"luaslice": false` en el `_polymod_meta.json`.
 *  - En las canciones: `global.lua(g)` (en el mod o en scripts/), `scripts/*.lua(g)`,
 *    `scripts/lua/*.lua`, `scripts/luag/*.luag`, `scripts/pause/`, los de la canción
 *    (`scripts/<canción>.lua(g)`, `scripts/song-<canción>.lua(g)`, `songs/<canción>/`,
 *    `data/songs/<canción>/`, `gameplay/songs/<canción>/`, `scripts/songs/<canción>/`), los del
 *    escenario (`scripts/stage-<id>`, `scripts/stages/<id>`, `stages/<id>`) y los de los
 *    personajes (`scripts/characters/<id>`).
 *  - En los menús: `scripts/menu` (menú principal), `scripts/options`, `scripts/freeplay`,
 *    `scripts/story` y `<Clase>.luag` (en el mod, en scripts/ o en scripts/states/).
 *  - `.luap` y `.luapg`: Lua de Psych (FunkinLua) en las carpetas de LuaSlice.
 */
class FluxLuaSliceMods
{
	/** Las subcarpetas de scripts/ donde `require` también busca (LuaScriptFolders de LuaSlice). */
	public static final SCRIPT_FOLDERS:Array<String> = [
		'modules', 'module', 'ui', 'UI', 'gameplay', 'opponent', 'player', 'songs', 'stages', 'characters', 'events', 'notekinds', 'players',
		'shaders', 'dialogue', 'levels', 'pause', 'options', 'menu', 'lua', 'luag'
	];

	static var cachedState:FlxState = null;
	static var cachedMods:Array<String> = null;

	/** Los mods activos que son de LuaSlice (se vuelven a buscar en cada pantalla). */
	public static function list():Array<String>
	{
		if (cachedMods == null || cachedState != FlxG.state)
		{
			cachedState = FlxG.state;
			cachedMods = [];
			#if MODS_ALLOWED
			try
			{
				for (mod in Mods.parseList().enabled)
					if (mod != null && mod.length > 0 && !cachedMods.contains(mod) && isLuaSliceMod(mod))
						cachedMods.push(mod);
			}
			catch (e:Dynamic) {}
			#end
		}
		return cachedMods;
	}

	/** Para que se vuelvan a buscar (al activar o desactivar mods). */
	public static function refresh():Void
		cachedMods = null;

	public static function isLuaSliceMod(mod:String):Bool
	{
		#if MODS_ALLOWED
		var meta:String = Paths.mods('$mod/_polymod_meta.json');
		if (!FileSystem.exists(meta) || !FileSystem.isDirectory(Paths.mods(mod)))
			return false;
		try
		{
			var data:Dynamic = haxe.Json.parse(File.getContent(meta));
			if (data != null && Reflect.field(data, 'luaslice') == false)
				return false;
		}
		catch (e:Dynamic) {}
		return true;
		#else
		return false;
		#end
	}

	/** Las carpetas de los mods de LuaSlice ("mods/MiMod"). */
	public static function roots():Array<String>
		return [for (mod in list()) Paths.mods(mod)];

	static function normalize(path:String):String
	{
		var p:String = path.replace('\\', '/');
		while (p.startsWith('./'))
			p = p.substr(2);
		#if windows
		p = p.toLowerCase();
		#end
		return p;
	}

	/** El mod de LuaSlice de un archivo (null si no es de uno). */
	public static function modOf(path:String):String
	{
		if (path == null)
			return null;
		var p:String = normalize(path);
		for (mod in list())
			if (p.startsWith(normalize(Paths.mods(mod)) + '/'))
				return mod;
		return null;
	}

	/** Si es un `.lua`/`.luag` de un mod de LuaSlice (Psych y los `.luag` de Flux no lo cargan). */
	public static function owns(path:String):Bool
	{
		if (path == null)
			return false;
		var lower:String = path.toLowerCase();
		return (lower.endsWith('.lua') || lower.endsWith('.luag')) && modOf(path) != null;
	}

	// ----- Scripts de las canciones -----

	/** Los `.lua`/`.luag` de la canción en el orden de LuaSlice (findGameplayScripts). */
	public static function gameplayScripts(songId:String, stageId:String, characters:Array<String>):Array<LuaSliceFile>
	{
		var files:Array<LuaSliceFile> = [];
		var mods:Array<String> = list();
		if (mods.length == 0)
			return files;
		var seen:Map<String, Bool> = new Map<String, Bool>();
		var add = function(path:String, mod:String):Void {
			var key:String = normalize(path);
			if (seen.exists(key) || !FileSystem.exists(path) || FileSystem.isDirectory(path))
				return;
			seen.set(key, true);
			files.push({path: path, mod: mod});
		};
		var addFolder = function(folder:String, mod:String, ?accept:String->Bool):Void {
			for (entry in sortedEntries(folder))
			{
				var lower:String = entry.toLowerCase();
				if ((lower.endsWith('.lua') || lower.endsWith('.luag')) && (accept == null || accept(lower)))
					add('$folder/$entry', mod);
			}
		};
		var both = function(base:String, mod:String):Void {
			add('$base.luag', mod);
			add('$base.lua', mod);
		};
		var songs:Map<String, Bool> = songIds(songId);

		// los de todas las canciones
		for (mod in mods)
		{
			var root:String = Paths.mods(mod);
			var scripts:String = '$root/scripts';
			both('$root/global', mod);
			both('$scripts/global', mod);
			addFolder(scripts, mod, function(entry:String):Bool {
				var name:String = entry.substr(0, entry.lastIndexOf('.'));
				return !songs.exists(name) && !name.startsWith('song-') && !name.startsWith('stage-');
			});
			addFolder('$scripts/lua', mod, entry -> entry.endsWith('.lua'));
			addFolder('$scripts/luag', mod, entry -> entry.endsWith('.luag'));
			addFolder('$scripts/pause', mod);
		}
		// los de esta canción
		if (songId != null && songId.length > 0)
			for (mod in mods)
			{
				var root:String = Paths.mods(mod);
				var scripts:String = '$root/scripts';
				both('$scripts/$songId', mod);
				both('$scripts/song-$songId', mod);
				for (folder in ['$root/songs/$songId', '$root/data/songs/$songId', '$root/gameplay/songs/$songId', '$scripts/songs/$songId'])
					addFolder(folder, mod);
			}
		// los del escenario
		if (stageId != null && stageId.length > 0)
			for (mod in mods)
			{
				var root:String = Paths.mods(mod);
				both('$root/scripts/stage-$stageId', mod);
				both('$root/scripts/stages/$stageId', mod);
				both('$root/stages/$stageId', mod);
			}
		// los de los personajes
		if (characters != null)
			for (character in characters)
				for (mod in mods)
					both(Paths.mods('$mod/scripts/characters/$character'), mod);
		return files;
	}

	/** Los ids de las canciones que hay (un script de scripts/ con ese nombre es de esa canción). */
	static function songIds(current:String):Map<String, Bool>
	{
		var ids:Map<String, Bool> = new Map<String, Bool>();
		if (current != null)
			ids.set(current.toLowerCase(), true);
		var folders:Array<String> = ['assets/songs', 'assets/shared/data'];
		for (root in roots())
		{
			folders.push('$root/songs');
			folders.push('$root/data/songs');
		}
		for (folder in folders)
			for (entry in sortedEntries(folder))
				if (FileSystem.isDirectory('$folder/$entry'))
					ids.set(entry.toLowerCase(), true);
		return ids;
	}

	// ----- Scripts de los menús -----

	/** `scripts/<carpeta>/` de cada mod (con subcarpetas): primero los `.luag`, después los `.lua`. */
	public static function stateScripts(folder:String):Array<LuaSliceFile>
	{
		var files:Array<LuaSliceFile> = [];
		for (mod in list())
		{
			var dir:String = Paths.mods('$mod/scripts/$folder');
			collect(dir, '.luag', mod, files, 0);
			collect(dir, '.lua', mod, files, 0);
		}
		return files;
	}

	/** `<Clase>.luag` en el mod, en scripts/ o en scripts/states/ (por ejemplo MainMenuState.luag). */
	public static function classScripts(className:String):Array<LuaSliceFile>
	{
		var files:Array<LuaSliceFile> = [];
		if (className == null || className.length == 0)
			return files;
		for (mod in list())
		{
			var root:String = Paths.mods(mod);
			for (path in ['$root/$className.luag', '$root/scripts/$className.luag', '$root/scripts/states/$className.luag'])
				if (FileSystem.exists(path) && !FileSystem.isDirectory(path))
					files.push({path: path, mod: mod});
		}
		return files;
	}

	static function collect(dir:String, extension:String, mod:String, out:Array<LuaSliceFile>, depth:Int):Void
	{
		if (depth > 8)
			return;
		for (entry in sortedEntries(dir))
		{
			var path:String = '$dir/$entry';
			if (FileSystem.isDirectory(path))
				collect(path, extension, mod, out, depth + 1);
			else if (entry.toLowerCase().endsWith(extension))
				out.push({path: path, mod: mod});
		}
	}

	static function sortedEntries(folder:String):Array<String>
	{
		if (folder == null || !FileSystem.exists(folder) || !FileSystem.isDirectory(folder))
			return [];
		var entries:Array<String> = FileSystem.readDirectory(folder);
		entries.sort(function(a:String, b:String):Int return a < b ? -1 : (a > b ? 1 : 0));
		return entries;
	}

	// ----- .luap y .luapg (Lua de Psych) -----

	/** `*.luapg` en el mod o en scripts/ y `scripts/*.luap`: en todas las canciones. */
	public static function startPsychGlobal(game:PlayState):Void
	{
		for (mod in list())
		{
			var root:String = Paths.mods(mod);
			for (entry in sortedEntries(root))
				if (entry.toLowerCase().endsWith('.luapg'))
					startPsych(game, '$root/$entry');
			for (entry in sortedEntries('$root/scripts'))
			{
				var lower:String = entry.toLowerCase();
				if (lower.endsWith('.luapg') || lower.endsWith('.luap'))
					startPsych(game, '$root/scripts/$entry');
			}
		}
	}

	/** `stages/<id>.luap`, `characters/<id>.luap`, `custom_notetypes/<tipo>.luap` o `custom_events/<evento>.luap`. */
	public static function startPsychNamed(game:PlayState, name:String):Void
	{
		if (name == null || name.length == 0)
			return;
		for (mod in list())
			startPsych(game, Paths.mods('$mod/$name.luap'));
	}

	/** `data/<canción>/`, `data/songs/<canción>/` y `songs/<canción>/`. */
	public static function startPsychSong(game:PlayState, songId:String):Void
	{
		if (songId == null || songId.length == 0)
			return;
		for (mod in list())
		{
			var root:String = Paths.mods(mod);
			for (folder in ['$root/data/$songId', '$root/data/songs/$songId', '$root/songs/$songId'])
				for (entry in sortedEntries(folder))
					if (entry.toLowerCase().endsWith('.luap'))
						startPsych(game, '$folder/$entry');
		}
	}

	static function startPsych(game:PlayState, path:String):Void
	{
		#if LUA_ALLOWED
		if (game == null || game.luaArray == null || !FileSystem.exists(path) || FileSystem.isDirectory(path))
			return;
		for (script in game.luaArray)
			if (script.scriptName == path)
				return;
		new psychlua.FunkinLua(path);
		#end
	}
}
#end
