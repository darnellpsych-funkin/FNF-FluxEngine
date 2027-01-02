package flux.safety;

import haxe.io.Path;

/**
 * Flux Engine: qué archivos pueden tocar los scripts de los mods (SK Options > Archivos de los mods).
 *
 * Con el **modo seguro** (prendido de entrada) un script solo puede guardar y borrar adentro de `mods/` (y de
 * `custom_scripts/` y `saves/`), leer lo que hay en la carpeta del juego, y no puede abrir otros programas ni guardar
 * programas. Con el modo seguro apagado, cada tipo de archivo tiene su interruptor.
 *
 * Preguntan acá las funciones de los scripts (`saveFile`, `deleteFile`...), las clases `File`, `FileSystem`, `Sys` y
 * `Process` que ven los scripts en cualquier lenguaje (FluxSafeClasses) y las bibliotecas `io`, `os` y `ffi` de Lua
 * (FluxSafeLua). El código del juego no pasa por acá.
 *
 * No es una caja fuerte: un script es código que corre adentro del juego. Evita los problemas comunes (un mod que borra o
 * llena de archivos la computadora), pero igual conviene bajar mods solo de gente conocida.
 *
 * La idea y los interruptores por tipo vienen de Cheetah Engine (https://github.com/Cheetahbrawl291/FNFCheetahEngine,
 * licencia Apache 2.0, source/backend/FileAccess.hx), de Cheetah e IamDanteDev. Qué cambió: está hecho de nuevo; vale para
 * todos los lenguajes del engine (allá, para las funciones de Lua y buscando palabras en los .hx), y también para io, os y
 * ffi de Lua, los programas, las rutas con "..", y los mods no pueden apagarlo.
 */
class FluxFileGuard
{
	public static inline var READ:String = 'read';
	public static inline var LIST:String = 'list';
	public static inline var WRITE:String = 'write';
	public static inline var DELETE:String = 'delete';
	/** Abrir otro programa o un comando de la consola. */
	public static inline var RUN:String = 'run';

	static final TYPES:Map<String, String> = [
		'txt' => 'data', 'json' => 'data', 'xml' => 'data', 'csv' => 'data', 'lang' => 'data', 'ini' => 'data', 'md' => 'data',
		'yaml' => 'data', 'yml' => 'data', 'toml' => 'data', 'frag' => 'data', 'vert' => 'data', 'srt' => 'data', 'sav' => 'data',
		'lua' => 'scripts', 'luau' => 'scripts', 'luauc' => 'scripts', 'luag' => 'scripts', 'luaj' => 'scripts', 'luajx' => 'scripts',
		'luajg' => 'scripts', 'luajxx' => 'scripts', 'luajgx' => 'scripts', 'hx' => 'scripts', 'hxc' => 'scripts', 'hxs' => 'scripts',
		'hscript' => 'scripts', 'hxscript' => 'scripts', 'ale' => 'scripts', 'flux' => 'scripts', 'fluxx' => 'scripts', 'js' => 'scripts',
		'ts' => 'scripts', 'py' => 'scripts', 'gd' => 'scripts', 'zs' => 'scripts',
		'png' => 'images', 'jpg' => 'images', 'jpeg' => 'images', 'webp' => 'images', 'gif' => 'images', 'bmp' => 'images',
		'astc' => 'images', 'dds' => 'images', 'ktx' => 'images',
		'ogg' => 'audio', 'mp3' => 'audio', 'wav' => 'audio', 'flac' => 'audio', 'opus' => 'audio'
	];

	/** Con el modo seguro no se guardan, ni siquiera en mods/. */
	static final PROGRAMS:Array<String> = ['exe', 'dll', 'com', 'scr', 'bat', 'cmd', 'ps1', 'psm1', 'vbs', 'vbe', 'jse', 'wsf', 'wsh',
		'hta', 'msi', 'msp', 'cpl', 'reg', 'lnk', 'url', 'inf', 'jar', 'sh', 'so', 'dylib', 'command', 'desktop', 'apk'];

	// una copia de las opciones: cambiar ClientPrefs.data desde un script no las toca
	static var rules:Map<String, Bool> = null;
	static var folders:Array<String> = [];
	static var gameFolders:Array<String> = [];
	static var said:Map<String, Bool> = new Map();
	static var shown:Int = 0;
	/** Cuántos avisos salen en la pantalla (todos quedan en la consola). */
	static inline var MAX_SHOWN:Int = 4;

	static final OPTIONS:Array<String> = ['safeMode', 'fileAccessData', 'fileAccessScripts', 'fileAccessImages', 'fileAccessAudio', 'fileAccessOther',
		'windowDesktop', 'windowWallpaper', 'windowScreen']; // (los de SK Options > Ventana y escritorio)

	/** true si el modo seguro está prendido. */
	public static var safe(get, never):Bool;

	// (antes de que se carguen las opciones, prendido)
	static function get_safe():Bool
		return rules == null || rules.get('safeMode');

	/** Un interruptor del jugador que los scripts no pueden cambiar (antes de que se carguen las opciones, apagado). */
	public static function option(name:String):Bool
		return rules != null && rules.get(name) == true;

	/** Al cargar las opciones: la primera vez se leen; después quedan las que puso el jugador. */
	public static function loaded():Void
	{
		if (rules == null) apply();
		else keep();
	}

	/** Lee las opciones (al empezar y desde el menú de opciones). */
	public static function apply():Void
	{
		rules = [for (name in OPTIONS) name => Reflect.field(ClientPrefs.data, name) != false];
		findFolders();
	}

	// una sola vez, antes de que corra cualquier script
	static function findFolders():Void
	{
		#if sys
		if (gameFolders.length > 0) return;
		gameFolders = [folder(Sys.getCwd()), folder(Path.directory(Sys.programPath()))];
		folders = [for (name in [#if MODS_ALLOWED Paths.mods(), #end 'custom_scripts', 'saves']) folder(name)];
		#end
	}

	/** Antes de guardar las opciones: que un script no las haya cambiado. */
	public static function keep():Void
	{
		if (rules != null)
			for (name => value in rules) Reflect.setField(ClientPrefs.data, name, value);
	}

	/** Lo que ve el jugador de una ruta: entera, con "/" y sin "..". null si no se puede saber cuál es. */
	static function full(path:String):String
	{
		if (path == null || path.length < 1) return null;
		path = path.split('\\').join('/');
		#if windows
		if (~/^[A-Za-z]:(?!\/)/.match(path)) return null; // "C:algo" es relativo a la carpeta abierta en ese disco
		#end
		#if sys
		if (!Path.isAbsolute(path)) path = Path.join([Sys.getCwd().split('\\').join('/'), path]);
		#end

		// (Path.normalize cuenta "a//.." como una carpeta de más)
		var parts:Array<String> = [];
		for (part in path.split('/'))
		{
			if (part == '' || part == '.') continue;
			if (part == '..')
			{
				if (parts.length > 0) parts.pop();
				continue;
			}
			if (part.split('.').join('').trim() == '') return null; // "..." o ".. ": Windows las lee de otra forma
			parts.push(part);
		}
		path = (path.startsWith('//') ? '//' : path.startsWith('/') ? '/' : '') + parts.join('/');
		return #if (windows || mac) path.toLowerCase() #else path #end;
	}

	static function folder(path:String):String
	{
		path = full(path);
		return path == null ? '' : Path.addTrailingSlash(path);
	}

	static function inside(path:String, list:Array<String>):Bool
	{
		for (folder in list)
			if (folder.length > 1 && (path + '/' == folder || path.startsWith(folder))) return true;
		return false;
	}

	/** Si un script puede hacer `what` (READ, LIST, WRITE, DELETE o RUN) con ese archivo. */
	public static function allowed(what:String, path:String):Bool
	{
		var isSafe:Bool = safe;
		if (what == RUN) return !isSafe;
		findFolders();
		var file:String = full(path);
		if (file == null) return false;

		var extension:String = Path.extension(file).toLowerCase();
		if (!isSafe)
		{
			if (what == LIST) return true;
			var type:String = TYPES.exists(extension) ? TYPES.get(extension) : 'other';
			return rules.get('fileAccess' + type.charAt(0).toUpperCase() + type.substr(1));
		}
		if (what == READ || what == LIST) return inside(file, folders) || inside(file, gameFolders);
		// (Windows no cuenta los puntos ni los espacios del final: "a.exe." es "a.exe")
		while (extension.length < 1 && file.endsWith('.')) file = file.substr(0, file.length - 1);
		if (what == WRITE && PROGRAMS.contains(Path.extension(file).trim().toLowerCase())) return false;
		// las carpetas mismas no se borran
		return inside(file, folders) && !folders.contains(file + '/');
	}

	/** Como `allowed`, y si no se puede lo avisa en la pantalla (una vez por archivo). */
	public static function check(what:String, path:String):Bool
	{
		if (allowed(what, path)) return true;
		var action:String = switch (what)
		{
			case READ | LIST: 'leer';
			case WRITE: 'guardar';
			case DELETE: 'borrar';
			default: 'abrir un programa:';
		}
		var reason:String = safe ? 'Modo seguro' : 'Archivos de los mods';
		notice('$reason: un script quiso $action $path');
		return false;
	}

	/** `System.openFile` y `openURL`: las páginas web sí; un archivo o un programa, solo con el modo seguro apagado. */
	public static function canOpen(path:String):Bool
	{
		if (path == null) return false;
		var start:String = path.toLowerCase();
		return start.startsWith('https://') || start.startsWith('http://') || check(RUN, path);
	}

	/** Avisa que no se dejó hacer algo (una vez cada texto). */
	public static function notice(message:String):Void
	{
		if (said.exists(message)) return;
		said.set(message, true);
		trace('[SK] $message');
		#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
		if (PlayState.instance == null || shown >= MAX_SHOWN) return;
		PlayState.instance.addTextToDebug(message, 0xFFFFB347);
		if (shown == 0) PlayState.instance.addTextToDebug('Se cambia en SK Options > Archivos de los mods', 0xFFFFB347);
		shown++;
		#end
	}
}
