package flux.scripting.custom;

#if FLUX_SCRIPTS_ALLOWED
#if LUA_ALLOWED
import psychlua.FunkinLua;
#end

using StringTools;

/**
 * Los scripts de la carpeta `custom_scripts/`: corren en todas las canciones sin hacer un mod.
 *
 * Valen los de todos los lenguajes de Flux (`.lua`, `.hx`, `.hxs`, `.luaj`, `.js`...) y los de los tipos que inventan los
 * jugadores (FluxCustomLanguage). Los que tienen una "g" al final de la extensión (`.hxsg`, `.bfg`...) corren también en los
 * menús. Pueden estar sueltos o en una carpeta. En Opciones > Custom Scripts se prenden y se apagan.
 */
class FluxCustomScripts
{
	/** Todos los scripts de la carpeta, prendidos y apagados. */
	public static function files():Array<String>
	{
		var result:Array<String> = [];
		var root:String = FluxCustomLanguages.FOLDER;
		if (!FileSystem.exists(root) || !FileSystem.isDirectory(root))
			return result;
		for (entry in sorted(root))
			if (FileSystem.isDirectory(root + entry))
			{
				for (file in sorted('$root$entry/'))
					if (isScript(file) && !isCommandFile(file))
						result.push('$root$entry/$file');
			}
			else if (isScript(entry))
				result.push(root + entry);
		return result;
	}

	static function sorted(folder:String):Array<String>
	{
		var entries:Array<String> = FileSystem.readDirectory(folder);
		entries.sort((a, b) -> a.toLowerCase() < b.toLowerCase() ? -1 : (a.toLowerCase() > b.toLowerCase() ? 1 : 0));
		return entries;
	}

	/** Los que usan los scripts de un tipo (FluxCustomLanguage.commandFile): no son scripts sueltos. */
	static function isCommandFile(file:String):Bool
	{
		var lower:String = file.toLowerCase();
		return lower.startsWith('comandos.') || lower.startsWith('commands.');
	}

	static function isScript(file:String):Bool
		return isPsych(file) || FluxScriptHandler.isSupported(file, true) || FluxScriptHandler.isGlobalScript(file);

	/** `.lua`, `.luauc`, `.zs`, `.hx` y `.hscript`: no los corre FluxScriptHandler. */
	static function isPsych(file:String):Bool
	{
		var lower:String = file.toLowerCase();
		#if LUA_ALLOWED
		if (lower.endsWith('.lua') || FluxLuaBackends.owns(file))
			return true;
		#end
		#if FLUX_ZS
		if (FluxZS.isZS(file))
			return true;
		#end
		return #if HSCRIPT_ALLOWED lower.endsWith('.hx') || lower.endsWith('.hscript') #else false #end;
	}

	/** El lenguaje de un script, para mostrar: "Lua", "HScript", "BF"... */
	public static function languageOf(file:String):String
	{
		var lower:String = file.toLowerCase();
		var custom:FluxCustomLanguage = null;
		for (language in FluxCustomLanguages.all())
			if (language.problem == null && (lower.endsWith(language.extension) || lower.endsWith(FluxScriptHandler.globalExtensionOf(language.extension))))
				custom = language;
		if (custom != null)
			return custom.name;
		if (lower.endsWith('.hx') || lower.endsWith('.hscript'))
			return 'HScript';
		if (lower.endsWith('.zs'))
			return 'ZScript';
		if (lower.endsWith('.luag'))
			return 'Lua';
		for (base in FluxCustomLanguages.bases())
			if (lower.endsWith(base.extension) || lower.endsWith(FluxScriptHandler.globalExtensionOf(base.extension)))
				return base.name;
		return lower.substr(lower.lastIndexOf('.') + 1);
	}

	// ----- Prender y apagar -----

	static function offList():Array<String>
	{
		if (FlxG.save.data.customScriptsOff == null)
			FlxG.save.data.customScriptsOff = [];
		return FlxG.save.data.customScriptsOff;
	}

	public static function isOn(file:String):Bool
		return !offList().contains(file);

	public static function setOn(file:String, on:Bool):Void
	{
		var list:Array<String> = offList();
		list.remove(file);
		if (!on)
			list.push(file);
		FlxG.save.flush();
	}

	/** Lo que guardan los scripts desde cero con `guardar`. */
	public static function saved():Dynamic
	{
		if (FlxG.save.data.customScriptsData == null)
			FlxG.save.data.customScriptsData = {};
		return FlxG.save.data.customScriptsData;
	}

	// ----- Correr -----

	/** Los globales prendidos (los carga FluxStateScripts). */
	public static function globalFiles():Array<String>
		return files().filter(file -> FluxScriptHandler.isGlobalScript(file) && isOn(file));

	/** Lo llama PlayState después de la carpeta `scripts/`. */
	public static function startInSong(game:PlayState):Void
	{
		for (file in files())
		{
			if (!isOn(file) || FluxScriptHandler.isGlobalScript(file))
				continue;
			var lower:String = file.toLowerCase();
			#if LUA_ALLOWED
			if (lower.endsWith('.lua') || FluxLuaBackends.owns(file))
			{
				new FunkinLua(file);
				continue;
			}
			#end
			#if FLUX_ZS
			if (FluxZS.isZS(file))
			{
				FluxZS.start(file);
				continue;
			}
			#end
			#if HSCRIPT_ALLOWED
			if (lower.endsWith('.hx') || lower.endsWith('.hscript'))
			{
				game.initHScript(file);
				continue;
			}
			#end
			game.initFluxScript(file);
		}
	}
}
#end
