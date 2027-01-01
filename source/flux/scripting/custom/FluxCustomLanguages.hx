package flux.scripting.custom;

#if FLUX_SCRIPTS_ALLOWED
using StringTools;

/** Un lenguaje de Flux que puede usar un add-on. */
typedef FluxCustomBase =
{
	var id:String;
	var name:String;
	var extension:String;
	/** Es un script de Lua de Psych (FunkinLua) cuando corre en una canción. */
	var lua:Bool;
	/** Cómo son sus comentarios: 'c' (// y /* *\/), 'lua' (--) o 'python' (#). */
	var comments:String;
}

/** Los tipos de script de los jugadores: los busca en `custom_scripts/` y en los mods, y sabe cuál es de cada extensión. */
class FluxCustomLanguages
{
	/** La carpeta de los jugadores, al lado de `mods/`. */
	public static inline var FOLDER:String = 'custom_scripts/';

	static var languages:Array<FluxCustomLanguage> = null;
	static var signature:String = null;
	static var baseList:Array<FluxCustomBase> = null;

	/** Extensiones que no se pueden usar: ya son de otra cosa. */
	static final RESERVED:Array<String> = [
		'.lua', '.hx', '.hscript', '.hxc', '.zs', '.luauc', '.luag', '.luap', '.luapg', '.json', '.txt', '.xml', '.png', '.jpg', '.ogg', '.mp3', '.wav', '.flac',
		'.mp4', '.webm', '.frag', '.vert', '.ttf', '.otf', '.zip', '.rar', '.7z', '.exe', '.dll', '.bat', '.md', '.astc', '.dds', '.ktx', '.lang', '.srt', '.csv'
	];

	/** Los lenguajes que Flux tiene en esta versión. */
	public static function bases():Array<FluxCustomBase>
	{
		if (baseList != null)
			return baseList;
		baseList = [];
		var add = function(id:String, name:String, extension:String, lua:Bool = false, comments:String = 'c')
			baseList.push({id: id, name: name, extension: extension, lua: lua, comments: comments});
		#if HSCRIPT_IMPROVED_ALLOWED add('hscript', 'HScript', '.hxs'); #end
		#if LUA_ALLOWED add('lua', 'Lua', '.lua', true, 'lua'); #end
		#if LUAJ_ALLOWED
		add('luaj', 'LuaJ', '.luaj', true, 'lua');
		add('luajx', 'LuaJ X', '.luajx', true, 'lua');
		#end
		#if FLUXSCRIPT_ALLOWED
		add('fluxscript', 'FluxScript', '.flux');
		add('fluxscriptx', 'FluxScript X', '.fluxx');
		#end
		#if JAVASCRIPT_ALLOWED add('javascript', 'JavaScript', '.js'); #end
		#if PYTHON_ALLOWED add('python', 'Python', '.py', false, 'python'); #end
		#if GDSCRIPT_ALLOWED add('gdscript', 'GDScript', '.gd', false, 'python'); #end
		#if LUAU_ALLOWED add('luau', 'Luau', '.luau', false, 'lua'); #end
		#if (LUA_ALLOWED && LUAU_CLASSIC) add('luauc', 'Luau clásico', '.luauc', true, 'lua'); #end
		#if SSCRIPT_ALLOWED add('sscript', 'SScript', '.ss'); #end
		#if RULESCRIPT_ALLOWED add('rulescript', 'RuleScript', '.rhx'); #end
		#if NXSCRIPT_ALLOWED add('nxscript', 'NXScript', '.nx', false, 'python'); #end
		#if HSCRIPT_PLUS_ALLOWED add('hscriptplus', 'HScript Plus', '.hsp'); #end
		#if ALE_HSCRIPT_ALLOWED add('ale', 'ALE-HScript', '.ale'); #end
		#if HXSCRIPT_ALLOWED add('hxscript', 'hxScript', '.hxscript'); #end
		#if TSCRIPT_ALLOWED
		add('tscript', 'TScript', '.tscript', false, 'python');
		add('tss', 'TScript clásico', '.tss');
		#end
		#if FSCRIPT_ALLOWED add('fscript', 'FScript', '.fss'); #end
		#if ESCRIPT_ALLOWED add('escript', 'EScript', '.escript'); #end
		#if MSCRIPT_ALLOWED add('mscript', 'MScript', '.mscript'); #end
		return baseList;
	}

	/** Un lenguaje por su nombre ("LuaJ", "luaj", ".luaj", "js"...), o null. */
	public static function base(name:String):FluxCustomBase
	{
		if (name == null)
			return null;
		var wanted:String = clean(name);
		wanted = switch (wanted)
		{
			case 'hx' | 'haxe' | 'hscriptimproved': 'hscript';
			case 'js': 'javascript';
			case 'gd' | 'godot': 'gdscript';
			case 'flux': 'fluxscript';
			case 'fluxx': 'fluxscriptx';
			default: wanted;
		}
		for (base in bases())
			if (base.id == wanted || clean(base.name) == wanted || clean(base.extension) == wanted)
				return base;
		return null;
	}

	static function clean(name:String):String
	{
		name = FluxCustomWords.normalize(name);
		for (char in ['.', '-', ' ', '_'])
			name = name.split(char).join('');
		return name;
	}

	/** Qué tiene de malo esa extensión, o null si se puede usar. */
	public static function checkExtension(extension:String):String
	{
		if (extension == null || extension.length < 2)
			return 'falta "extension" (por ejemplo "bf")';
		if (!~/^\.[a-z0-9_]{1,16}$/.match(extension))
			return 'la extensión "$extension" solo puede tener letras y números (16 como máximo)';
		var taken:Array<String> = RESERVED.concat(FluxScriptHandler.getBuiltinExtensions());
		for (known in FluxScriptHandler.getBuiltinExtensions())
			taken.push(FluxScriptHandler.globalExtensionOf(known));
		return taken.contains(extension) ? 'la extensión "$extension" ya la usa SKEngine: elige otra' : null;
	}

	/** Todos los que hay, también los que tienen un problema. */
	public static function all():Array<FluxCustomLanguage>
	{
		if (languages == null)
			reload();
		return languages;
	}

	/** Las extensiones de los que se pueden usar. */
	public static function extensions():Array<String>
		return [for (language in all()) if (language.problem == null) language.extension];

	public static function byExtension(extension:String):FluxCustomLanguage
	{
		if (extension != null)
			for (language in all())
				if (language.problem == null && language.extension == extension)
					return language;
		return null;
	}

	/** Vuelve a leer las carpetas. Lo llaman los cambios de menú y de canción: solo relee si algo cambió. */
	public static function refresh():Void
	{
		var now:String = scan().join('|');
		if (languages == null || now != signature)
			reload();
	}

	public static function reload():Void
	{
		var folders:Array<String> = scan();
		signature = folders.join('|');
		languages = [];
		for (entry in folders)
		{
			var language:FluxCustomLanguage = FluxCustomLanguage.read(entry.split('?')[0]);
			if (language == null)
				continue;
			if (language.problem == null)
				for (other in languages)
					if (other.problem == null && other.extension == language.extension)
					{
						@:privateAccess language.problem = 'la extensión "${language.extension}" ya es de "${other.name}" (${other.folder})';
						break;
					}
			if (language.problem != null)
				trace('[Custom scripts] ${language.folder}: ${language.problem}');
			languages.push(language);
		}
	}

	/** Las carpetas con un tipo de script: las del jugador y las de los mods activos (un mod puede llevar el suyo). */
	static function scan():Array<String>
	{
		var roots:Array<String> = [FOLDER];
		#if MODS_ALLOWED
		for (mod in Mods.parseList().enabled)
			roots.push(Paths.mods('$mod/$FOLDER'));
		#end
		var result:Array<String> = [];
		for (root in roots)
		{
			if (!FileSystem.exists(root) || !FileSystem.isDirectory(root))
				continue;
			var entries:Array<String> = FileSystem.readDirectory(root);
			entries.sort((a, b) -> a < b ? -1 : (a > b ? 1 : 0));
			for (entry in entries)
				for (name in [FluxCustomLanguage.FILE, 'language.json'])
					if (FileSystem.exists('$root$entry/$name'))
					{
						// con la fecha del archivo: si el jugador lo cambia, se vuelve a leer
						var time:Float = 0;
						#if sys
						try
						{
							time = FileSystem.stat('$root$entry/$name').mtime.getTime();
						}
						catch (e:Dynamic) {}
						#end
						result.push('$root$entry/?$time');
						break;
					}
		}
		return result;
	}
}
#end
