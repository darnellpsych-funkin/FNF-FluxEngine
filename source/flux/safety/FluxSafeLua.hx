package flux.safety;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
#end

/**
 * Flux Engine: las bibliotecas de Lua que tocan la computadora (`io`, `os`, `package` y `ffi`), con el modo seguro.
 *
 * `prelude.lua` cambia sus funciones por otras que preguntan acá antes de abrir un archivo (ver FluxFileGuard). Corre una
 * vez en cada Lua nuevo, después de `LuaL.openlibs`. Los .luau no las tienen y los .luaj ya traen las suyas.
 */
class FluxSafeLua
{
	/** La función de Haxe con la que pregunta prelude.lua (la atiende CallbackHandler). */
	public static inline var CALLBACK:String = '__fluxFile';

	static macro function source():ExprOf<String>
	{
		var path:String = Context.resolvePath('flux/safety/prelude.lua');
		Context.registerModuleDependency(Context.getLocalModule(), path);
		var lines:Array<String> = sys.io.File.getContent(path).split('\r\n').join('\n').split('\n');
		lines = [for (line in lines) StringTools.startsWith(StringTools.trim(line), '--') ? '' : line];
		return @:privateAccess flux.scripting.luau.LuauBuild.splitText(lines.join('\n'));
	}

	#if (!macro && LUA_ALLOWED)
	/** Un .dll del sistema que se puede abrir con ffi.load (los efectos de la ventana). */
	static final LIBRARIES:Array<String> = ['user32', 'gdi32', 'dwmapi', 'kernel32', 'winmm', 'shcore', 'uxtheme', 'comctl32', 'msimg32', 'opengl32', 'x11'];

	/** Lo que no se puede declarar con ffi.cdef: archivos, programas, el registro, el fondo de pantalla y apagar la computadora. */
	static final FORBIDDEN:EReg = new EReg('\\b_?w?(system|popen|fopen|freopen|remove|rename|unlink|rmdir|mkdir|exec[lv]\\w*|spawn\\w*|posix_spawn\\w*|fork|dlopen|dlsym'
		+ '|(Create|Write|Delete|Move|Copy|Replace|Open)File\\w*|(Remove|Create)Directory\\w*|Nt\\w+|Zw\\w+|CreateProcess\\w*|WinExec|ShellExecute\\w*|LoadLibrary\\w*'
		+ '|GetProcAddress|(Open|Terminate|Exit)Process|WriteProcessMemory|Virtual(Alloc|Protect)\\w*|CreateRemoteThread\\w*|Reg(Set|Create|Delete|Open|Save|Load)\\w*'
		+ '|URLDownload\\w*|ExitWindows\\w*|InitiateSystemShutdown\\w*|SystemParametersInfo\\w*|RtlAdjustPrivilege|BlockInput)\\b', '');

	/** Después de `LuaL.openlibs(lua)`. */
	public static function apply(lua:State):Void
	{
		Lua.add_callback_function(lua, CALLBACK);
		if (LuaL.dostring(lua, source()) == 0) return;
		trace('[SK] El modo seguro de Lua: ${Lua.tostring(lua, -1)}');
		Lua.pop(lua, 1);
	}

	/** prelude.lua pregunta si se puede hacer algo con un archivo. */
	public static function answer(l:State):Int
	{
		Lua.pushboolean(l, ask(Lua.tostring(l, 1), Lua.tostring(l, 2)));
		return 1;
	}

	public static function ask(what:String, path:String):Bool
	{
		switch (what)
		{
			case 'library': // require('algo') con un .dll: si no se puede, es como si no estuviera
				return !FluxFileGuard.safe;
			case 'cdef':
				if (!FluxFileGuard.safe || path == null || !FORBIDDEN.match(path)) return true;
				FluxFileGuard.notice('Modo seguro: un script quiso usar ${FORBIDDEN.matched(0)} con ffi');
				return false;
			case 'dll':
				if (!FluxFileGuard.safe) return true;
				var name:String = (path == null) ? '' : path.toLowerCase();
				if (name.endsWith('.dll')) name = name.substr(0, name.length - 4);
				if (LIBRARIES.contains(name)) return true;
				FluxFileGuard.notice('Modo seguro: un script quiso cargar $path con ffi');
				return false;
		}
		return FluxFileGuard.check(what, path);
	}
	#end
}
