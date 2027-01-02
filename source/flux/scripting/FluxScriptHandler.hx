package flux.scripting;

#if FLUX_SCRIPTS_ALLOWED
import flixel.FlxBasic;
import flux.scripting.custom.FluxCustomAddon;
import flux.scripting.custom.FluxCustomLanguage;
import flux.scripting.custom.FluxCustomLanguages;
import flux.scripting.custom.FluxCustomNew;
import psychlua.LuaUtils;
import psychlua.CustomSubstate;

using StringTools;

/**
 * Crea los scripts extra de Flux Engine según la extensión del archivo
 * y les pone las mismas variables/funciones que tiene un .hx de Psych.
 *
 *   .nx  / .nxs  -> NXScript     (define NXSCRIPT_ALLOWED)
 *   .rhx         -> RuleScript   (define RULESCRIPT_ALLOWED)
 *   .hsp         -> hscript-plus (define HSCRIPT_PLUS_ALLOWED)
 *   .hxs         -> hscript-improved de Codename, con preset expandido (define HSCRIPT_IMPROVED_ALLOWED)
 *   .luau        -> Luau, el Lua de Roblox, con el mismo preset que los .hxs (define LUAU_ALLOWED)
 *   .ss          -> SScript 24, con el mismo preset que los .hxs (define SSCRIPT_ALLOWED)
 *   .flux        -> FluxScript, el addon de HScript de Flux, con el preset de los .hxs y
 *                   la API de Lua de Psych (define FLUXSCRIPT_ALLOWED)
 *   .fluxx       -> FluxScript X: FluxScript expandido, con clases, propiedades, `is`,
 *                   `cast`... (lo de RuleScript y SScript) (define FLUXSCRIPT_ALLOWED)
 *   .tscript     -> TScript de Tobias Glasmachers, hecho en Haxe (define TSCRIPT_ALLOWED)
 *   .tss         -> TScript clásico, el lenguaje tipo C de Kevery, hecho en Haxe (define TSCRIPT_ALLOWED)
 *   .fss         -> FScript, el lenguaje tipo F# de Magnus Opera, hecho en Haxe (define FSCRIPT_ALLOWED)
 *   .escript     -> EScript de Claudius Jähn, hecho en Haxe (define ESCRIPT_ALLOWED)
 *   .mscript     -> mscript de Chris Rink, hecho en Haxe (define MSCRIPT_ALLOWED)
 *   .gd          -> GDScript, el lenguaje de Godot Engine, hecho en Haxe (define GDSCRIPT_ALLOWED)
 *   .vscript     -> Visual Script, gráficos de nodos hechos con el editor (define VISUALSCRIPT_ALLOWED)
 *   .ale         -> ALE-HScript, el HScript de ALE Psych (define ALE_HSCRIPT_ALLOWED)
 *   .hxscript    -> hxScript, el de Infinite Engine (define HXSCRIPT_ALLOWED)
 *   .js          -> JavaScript, con QuickJS-ng (define JAVASCRIPT_ALLOWED)
 *   .py          -> Python, con pocketpy (define PYTHON_ALLOWED)
 *   .luaj / .luajx / .luajxx -> LuaJ, el addon de Lua de Flux, en los menús (define LUAJ_ALLOWED).
 *                   En las canciones son scripts de Lua de Psych (ver FluxLuaBackends)
 *
 * Versiones globales: la misma extensión con una "g" al final (.hxsg, .luaug, .ssg,
 * .fluxg, .luajg, .gdg, .aleg, .hxscriptg, .jsg, .pyg, .rhxg, .nxg, .nxsg, .hspg), .fluxgx para FluxScript X, .luajgx para LuaJ X y
 * .luag para Lua. Corren siempre, en todos los menús y canciones (ver FluxStateScripts y FluxLuaGlobal).
 *
 * Y las extensiones que inventan los jugadores en `custom_scripts/`: add-ons de 1 a 3 de estos lenguajes, o
 * lenguajes desde cero (ver flux.scripting.custom).
 */
class FluxScriptHandler
{
	public static var NX_EXTENSIONS(default, null):Array<String> = ['.nx', '.nxs'];
	public static var RULE_EXTENSIONS(default, null):Array<String> = ['.rhx'];
	public static var HSPLUS_EXTENSIONS(default, null):Array<String> = ['.hsp'];
	public static var HXS_EXTENSIONS(default, null):Array<String> = ['.hxs'];
	public static var LUAU_EXTENSIONS(default, null):Array<String> = ['.luau'];
	public static var SS_EXTENSIONS(default, null):Array<String> = ['.ss'];
	public static var FLUX_EXTENSIONS(default, null):Array<String> = ['.flux', '.fluxx'];
	public static var TSCRIPT_EXTENSIONS(default, null):Array<String> = ['.tscript', '.tss'];
	public static var FSCRIPT_EXTENSIONS(default, null):Array<String> = ['.fss'];
	public static var ESCRIPT_EXTENSIONS(default, null):Array<String> = ['.escript'];
	public static var MSCRIPT_EXTENSIONS(default, null):Array<String> = ['.mscript'];
	public static var GDSCRIPT_EXTENSIONS(default, null):Array<String> = ['.gd'];
	public static var VISUALSCRIPT_EXTENSIONS(default, null):Array<String> = ['.vscript'];
	public static var ALE_EXTENSIONS(default, null):Array<String> = ['.ale'];
	public static var HXSCRIPT_EXTENSIONS(default, null):Array<String> = ['.hxscript'];
	public static var JAVASCRIPT_EXTENSIONS(default, null):Array<String> = ['.js'];
	public static var PYTHON_EXTENSIONS(default, null):Array<String> = ['.py'];
	public static var LUAJ_EXTENSIONS(default, null):Array<String> = ['.luaj', '.luajx', '.luajxx'];
	/** Lua global (FluxLuaGlobal) */
	public static var LUA_GLOBAL_EXTENSION(default, null):String = '.luag';

	static var initialized:Bool = false;

	/** Extensiones activas en esta build. Sin las de LuaJ: en las canciones son scripts de Lua de Psych. */
	public static function getExtensions():Array<String>
		return ownExtensions().concat(FluxCustomLanguages.extensions());

	/** Las de los lenguajes de Flux (también las de LuaJ), sin las de los jugadores. */
	public static function getBuiltinExtensions():Array<String>
	{
		var exts:Array<String> = ownExtensions();
		#if LUAJ_ALLOWED exts = exts.concat(LUAJ_EXTENSIONS); #end
		return exts;
	}

	static function ownExtensions():Array<String>
	{
		var exts:Array<String> = [];
		#if NXSCRIPT_ALLOWED exts = exts.concat(NX_EXTENSIONS); #end
		#if RULESCRIPT_ALLOWED exts = exts.concat(RULE_EXTENSIONS); #end
		#if HSCRIPT_PLUS_ALLOWED exts = exts.concat(HSPLUS_EXTENSIONS); #end
		#if HSCRIPT_IMPROVED_ALLOWED exts = exts.concat(HXS_EXTENSIONS); #end
		#if LUAU_ALLOWED exts = exts.concat(LUAU_EXTENSIONS); #end
		#if SSCRIPT_ALLOWED exts = exts.concat(SS_EXTENSIONS); #end
		#if FLUXSCRIPT_ALLOWED exts = exts.concat(FLUX_EXTENSIONS); #end
		#if TSCRIPT_ALLOWED exts = exts.concat(TSCRIPT_EXTENSIONS); #end
		#if FSCRIPT_ALLOWED exts = exts.concat(FSCRIPT_EXTENSIONS); #end
		#if ESCRIPT_ALLOWED exts = exts.concat(ESCRIPT_EXTENSIONS); #end
		#if MSCRIPT_ALLOWED exts = exts.concat(MSCRIPT_EXTENSIONS); #end
		#if GDSCRIPT_ALLOWED exts = exts.concat(GDSCRIPT_EXTENSIONS); #end
		#if VISUALSCRIPT_ALLOWED exts = exts.concat(VISUALSCRIPT_EXTENSIONS); #end
		#if ALE_HSCRIPT_ALLOWED exts = exts.concat(ALE_EXTENSIONS); #end
		#if HXSCRIPT_ALLOWED exts = exts.concat(HXSCRIPT_EXTENSIONS); #end
		#if JAVASCRIPT_ALLOWED exts = exts.concat(JAVASCRIPT_EXTENSIONS); #end
		#if PYTHON_ALLOWED exts = exts.concat(PYTHON_EXTENSIONS); #end
		return exts;
	}

	/** Las de getExtensions() y las de LuaJ: las que valen en los menús (states/) y en scripts/global/. */
	public static function getMenuExtensions():Array<String>
	{
		var exts:Array<String> = getExtensions();
		#if LUAJ_ALLOWED exts = exts.concat(LUAJ_EXTENSIONS); #end
		return exts;
	}

	/**
	 * La extensión de un archivo de script, o null. Gana la más larga: "x.tss" y "x.fss"
	 * también terminan en ".ss" (SScript), pero son TScript clásico y FScript.
	 */
	public static function extensionOf(file:String):String
	{
		if (file == null) return null;
		var lower = file.toLowerCase();
		var best:String = null;
		for (ext in getMenuExtensions())
			if (lower.endsWith(ext) && (best == null || ext.length > best.length)) best = ext;
		return best;
	}

	/** La versión global de una extensión: con una "g" al final (.hxsg, .luaug...), .fluxgx para .fluxx y .luajgx para .luajx */
	public static function globalExtensionOf(ext:String):String
	{
		return switch (ext)
		{
			case '.fluxx': '.fluxgx';
			case '.luajx': '.luajgx';
			case '.luajxx': '.luajgxx';
			default: ext + 'g';
		}
	}

	/** Extensiones de los scripts globales: las de arriba con una "g" (.hxsg, .luaug...), .fluxgx, .luajgx y .luag */
	public static function getGlobalExtensions():Array<String>
	{
		var exts:Array<String> = [for (ext in getMenuExtensions()) globalExtensionOf(ext)];
		#if LUA_GLOBAL_ALLOWED exts.push(LUA_GLOBAL_EXTENSION); #end
		return exts;
	}

	public static function isGlobalScript(file:String):Bool
	{
		if (file == null) return false;
		var lower = file.toLowerCase();
		for (ext in getGlobalExtensions())
			if (lower.endsWith(ext)) return true;
		return false;
	}

	/** Crea un script global (.hxsg, .luaug, .ssg, .luag...). Devuelve null si no se pudo. */
	public static function createGlobal(path:String):FluxScript
	{
		if (path == null || !FileSystem.exists(path)) return null;
		init();
		var lower = path.toLowerCase();
		var modFolder:String = modFolderOf(path);

		#if LUA_GLOBAL_ALLOWED
		if (lower.endsWith(LUA_GLOBAL_EXTENSION))
		{
			var lua = new FluxLuaGlobal(path, readCode(path));
			lua.modFolder = modFolder;
			lua.set('modFolder', modFolder);
			if (!lua.execute())
			{
				lua.destroy();
				return null;
			}
			return lua;
		}
		#end

		// la más larga: ".tssg" y ".fssg" también terminan en ".ssg"
		var best:String = null;
		for (ext in getMenuExtensions())
			if (lower.endsWith(globalExtensionOf(ext)) && (best == null || globalExtensionOf(ext).length > globalExtensionOf(best).length))
				best = ext;
		if (best != null)
			return createFromCode(path, best, readCode(path), modFolder);
		return null;
	}

	/** El código de un archivo, sin la marca invisible (BOM) que le agrega el Bloc de notas al guardar en UTF-8. */
	public static function readCode(path:String):String
	{
		var code:String = File.getContent(path);
		return code.charCodeAt(0) == 0xFEFF ? code.substr(1) : code;
	}

	/** Carpeta del mod si el archivo está en mods/<Mod>/ */
	public static function modFolderOf(path:String):String
	{
		#if MODS_ALLOWED
		var folders:Array<String> = path.replace('\\', '/').split('/');
		if (folders.length > 1 && folders[0] + '/' == Paths.mods()
			&& (Mods.currentModDirectory == folders[1] || Mods.getGlobalMods().contains(folders[1])))
			return folders[1];
		#end
		return null;
	}

	/** ¿Es un script de Flux? `inMenu`: también los de LuaJ (en las canciones son de FunkinLua). */
	public static function isSupported(file:String, inMenu:Bool = false):Bool
	{
		if (file == null) return false;
		var lower = file.toLowerCase();
		for (ext in (inMenu ? getMenuExtensions() : getExtensions()))
			if (lower.endsWith(ext)) return true;
		return false;
	}

	public static function init()
	{
		if (initialized) return;
		initialized = true;

		FluxScript.onError = function(script:FluxScript, message:String) {
			var text = '[${script.language}] ${script.origin}: $message';
			trace(text);
			if (PlayState.instance != null && FlxG.state == PlayState.instance)
				PlayState.instance.addTextToDebug(text, FlxColor.RED);
		};
		FluxScript.onWarning = function(script:FluxScript, message:String) {
			var text = '[${script.language}] ${script.origin}: $message';
			trace(text);
			if (PlayState.instance != null && FlxG.state == PlayState.instance)
				PlayState.instance.addTextToDebug(text, FlxColor.YELLOW);
		};

		// print(...) de TScript y los otros lenguajes propios: al texto de debug de la canción
		FluxLangScript.printHandler = function(script:FluxScript, text:String) {
			if (PlayState.instance != null && FlxG.state == PlayState.instance)
				PlayState.instance.addTextToDebug(text, FlxColor.WHITE);
			else
				trace('[${script.language}] $text');
		};

		#if LUAU_ALLOWED
		// require() e import() de los .luau buscan igual que los .hxs
		FluxLuau.fileResolver = FluxHxsPreset.findFile;
		FluxLuau.importResolver = FluxHxsPreset.resolveImport;
		#end

		#if (RULESCRIPT_ALLOWED && HSCRIPT_ALLOWED)
		// FlxColor es un abstract: "import flixel.util.FlxColor;" usa la versión de Psych
		var original = rulescript.Abstracts.resolveAbstract;
		rulescript.Abstracts.resolveAbstract = function(name:String):Class<Dynamic> {
			if (name == 'flixel.util.FlxColor') return cast psychlua.HScript.CustomFlxColor;
			return original(name);
		};
		#end
	}

	/**
	 * Lee el archivo, crea el script adecuado, le pone el preset y lo ejecuta.
	 * Devuelve null si la extensión no es soportada o el script falló al cargar.
	 */
	public static function create(path:String):FluxScript
	{
		if (path == null || !FileSystem.exists(path)) return null;

		var code:String = readCode(path);
		#if GDSCRIPT_ALLOWED
		if (extensionOf(path) == '.gd' && FluxGDScript.isClassFile(code)) return null; // tiene class_name: es para otros scripts
		#end
		return createFromCode(path, path, code, modFolderOf(path));
	}

	/**
	 * Crea un script a partir de código. "extOrPath" decide el lenguaje
	 * (una extensión como ".rhx" o una ruta que termine en ella).
	 */
	public static function createFromCode(origin:String, extOrPath:String, code:String, ?modFolder:String, ?extraVars:Map<String, Dynamic>):FluxScript
	{
		init();
		// la extensión exacta (la más larga), para que ".tss" o ".fss" no se tomen como ".ss"
		var matched:String = extensionOf(extOrPath);
		var script:FluxScript = null;

		#if NXSCRIPT_ALLOWED
		for (ext in NX_EXTENSIONS)
			if (matched == ext) script = new FluxNXScript(origin, code);
		#end
		#if RULESCRIPT_ALLOWED
		if (script == null)
			for (ext in RULE_EXTENSIONS)
				if (matched == ext) script = new FluxRuleScript(origin, code, FlxG.state);
		#end
		#if HSCRIPT_PLUS_ALLOWED
		if (script == null)
			for (ext in HSPLUS_EXTENSIONS)
				if (matched == ext) script = new FluxHScriptPlus(origin, code);
		#end
		#if HSCRIPT_IMPROVED_ALLOWED
		if (script == null)
			for (ext in HXS_EXTENSIONS)
				if (matched == ext) script = new FluxHScriptImproved(origin, code, FlxG.state);
		#end
		#if LUAU_ALLOWED
		if (script == null)
			for (ext in LUAU_EXTENSIONS)
				if (matched == ext) script = new FluxLuau(origin, code);
		#end
		#if SSCRIPT_ALLOWED
		if (script == null)
			for (ext in SS_EXTENSIONS)
				if (matched == ext) script = new FluxSScript(origin, code, FlxG.state);
		#end
		#if FLUXSCRIPT_ALLOWED
		if (script == null)
			for (ext in FLUX_EXTENSIONS)
				if (matched == ext) script = new FluxScriptLang(origin, code, FlxG.state, null, ext == '.fluxx');
		#end
		#if TSCRIPT_ALLOWED
		if (script == null)
			for (ext in TSCRIPT_EXTENSIONS)
				if (matched == ext) script = ext == '.tss' ? new FluxTsClassic(origin, code, FlxG.state) : new FluxTScript(origin, code, FlxG.state);
		#end
		#if FSCRIPT_ALLOWED
		if (script == null)
			for (ext in FSCRIPT_EXTENSIONS)
				if (matched == ext) script = new FluxFScript(origin, code, FlxG.state);
		#end
		#if ESCRIPT_ALLOWED
		if (script == null)
			for (ext in ESCRIPT_EXTENSIONS)
				if (matched == ext) script = new FluxEScript(origin, code, FlxG.state);
		#end
		#if MSCRIPT_ALLOWED
		if (script == null)
			for (ext in MSCRIPT_EXTENSIONS)
				if (matched == ext) script = new FluxMScript(origin, code, FlxG.state);
		#end
		#if GDSCRIPT_ALLOWED
		if (script == null)
			for (ext in GDSCRIPT_EXTENSIONS)
				if (matched == ext) script = new FluxGDScript(origin, code, FlxG.state);
		#end
		#if VISUALSCRIPT_ALLOWED
		if (script == null)
			for (ext in VISUALSCRIPT_EXTENSIONS)
				if (matched == ext) script = new FluxVisualScript(origin, code);
		#end
		#if ALE_HSCRIPT_ALLOWED
		if (script == null)
			for (ext in ALE_EXTENSIONS)
				if (matched == ext) script = new FluxALEScript(origin, code);
		#end
		#if HXSCRIPT_ALLOWED
		if (script == null)
			for (ext in HXSCRIPT_EXTENSIONS)
				if (matched == ext) script = new FluxHxScript(origin, code);
		#end
		#if JAVASCRIPT_ALLOWED
		if (script == null)
			for (ext in JAVASCRIPT_EXTENSIONS)
				if (matched == ext) script = new FluxJavaScript(origin, code);
		#end
		#if PYTHON_ALLOWED
		if (script == null)
			for (ext in PYTHON_EXTENSIONS)
				if (matched == ext) script = new FluxPython(origin, code);
		#end
		#if LUAJ_ALLOWED
		if (script == null)
			for (ext in LUAJ_EXTENSIONS)
				if (matched == ext) script = new FluxLuaJScript(origin, code, ext);
		#end
		if (script == null) // un tipo de script de un jugador (custom_scripts/)
		{
			var custom:FluxCustomLanguage = FluxCustomLanguages.byExtension(matched);
			if (custom != null)
				script = custom.isAddon ? new FluxCustomAddon(origin, code, custom) : new FluxCustomNew(origin, code, custom);
		}

		if (script == null) return null;

		script.modFolder = modFolder;
		#if FLUXSCRIPT_ALLOWED
		if (script is FluxScriptLang)
			setupFluxScript(cast script, modFolder);
		else
		#end
		if (script.usesPreset()) // los demás buscan todo esto cuando el script lo usa (FluxScope, FluxLuaJ)
			preset(script);
		#if HSCRIPT_IMPROVED_ALLOWED
		if (script is FluxHScriptImproved) FluxHxsPreset.apply(script);
		#end
		#if LUAU_ALLOWED
		if (script is FluxLuau) FluxHxsPreset.apply(script);
		#end
		#if SSCRIPT_ALLOWED
		if (script is FluxSScript) FluxHxsPreset.apply(script);
		#end
		// los lenguajes propios de Flux (TScript...) también tienen el preset de los .hxs
		if (script is FluxLangScript) FluxHxsPreset.apply(script);
		if (extraVars != null)
			for (name => value in extraVars)
				script.set(name, value);

		if (!script.execute())
		{
			script.destroy();
			return null;
		}
		return script;
	}

	/** Si se están creando los scripts globales (sus task.wait siguen al cambiar de estado). */
	public static var creatingGlobal:Bool = false;

	#if FLUXSCRIPT_ALLOWED
	/**
	 * Un .flux: el preset de Flux y el de los .hxs, y después la API de Lua de Psych
	 * (FluxPsych). Lo de Flux queda anotado en el FluxScript, así los módulos de
	 * require('...') también lo tienen.
	 */
	static function setupFluxScript(script:FluxScriptLang, modFolder:String):Void
	{
		var runtime:fluxscript.FluxScript = script.runtime;
		runtime.modFolder = modFolder;
		runtime.persistent = creatingGlobal;
		runtime.usePreset('FluxEngine', function(target:fluxscript.FluxScript) {
			var wrapper:FluxScript = target == runtime ? script : FluxScriptLang.wrap(target);
			preset(wrapper);
			FluxHxsPreset.apply(wrapper);
			// FluxScript X: Std.isOfType también con las clases del script (el preset puso el Std de Haxe)
			if (target.expanded)
				target.set('Std', fluxscript.FluxStd);
		});
		fluxscript.psych.FluxPsych.apply(runtime); // la API de Lua de Psych (makeLuaSprite, doTweenX...)
		if (runtime.expanded)
			runtime.set('Std', fluxscript.FluxStd);
	}
	#end

	/** Las mismas clases y funciones que HScript.preset() de Psych */
	public static function preset(script:FluxScript)
	{
		// Clases
		script.set('Type', Type);
		script.set('Std', Std);
		script.set('Math', Math);
		script.set('StringTools', StringTools);
		#if sys
		script.set('File', flux.safety.FluxSafeClasses.FluxSafeFile);
		script.set('FileSystem', flux.safety.FluxSafeClasses.FluxSafeFileSystem);
		#end
		script.set('FlxG', FlxG);
		script.set('FlxMath', FlxMath);
		script.set('FlxSprite', FlxSprite);
		script.set('FlxText', FlxText);
		script.set('FlxCamera', FlxCamera);
		script.set('PsychCamera', backend.PsychCamera);
		script.set('FlxTimer', FlxTimer);
		script.set('FlxTween', flixel.tweens.FlxTween);
		script.set('FlxEase', FlxEase);
		#if HSCRIPT_ALLOWED
		script.set('FlxColor', psychlua.HScript.CustomFlxColor);
		#end
		script.set('Countdown', backend.BaseStage.Countdown);
		script.set('PlayState', PlayState);
		script.set('Paths', Paths);
		script.set('Conductor', Conductor);
		script.set('ClientPrefs', ClientPrefs);
		#if ACHIEVEMENTS_ALLOWED
		script.set('Achievements', Achievements);
		#end
		script.set('Character', objects.Character);
		script.set('Alphabet', Alphabet);
		script.set('Note', objects.Note);
		script.set('CustomSubstate', CustomSubstate);
		#if (!flash && sys)
		script.set('FlxRuntimeShader', flixel.addons.display.FlxRuntimeShader);
		script.set('ErrorHandledRuntimeShader', shaders.ErrorHandledShader.ErrorHandledRuntimeShader);
		#end
		script.set('ShaderFilter', openfl.filters.ShaderFilter);
		#if flxanimate
		script.set('FlxAnimate', FlxAnimate);
		#end

		#if FEATURE_FOXLITE
		flux.foxlite.Flux3DHooks.apply(script.set); // 3D (make3DScene, make3DModel...)
		#end

		// Variables
		script.set('game', FlxG.state);
		script.set('controls', Controls.instance);
		script.set('scriptName', script.origin);
		script.set('scriptLanguage', script.language);
		script.set('modFolder', script.modFolder);
		script.set('buildTarget', LuaUtils.getBuildTarget());
		script.set('customSubstate', CustomSubstate.instance);
		script.set('customSubstateName', CustomSubstate.name);

		script.set('Function_Stop', LuaUtils.Function_Stop);
		script.set('Function_Continue', LuaUtils.Function_Continue);
		script.set('Function_StopLua', LuaUtils.Function_StopLua);
		script.set('Function_StopHScript', LuaUtils.Function_StopHScript);
		script.set('Function_StopAll', LuaUtils.Function_StopAll);

		// Funciones
		script.set('add', function(obj:FlxBasic) return FlxG.state.add(obj));
		script.set('insert', function(pos:Int, obj:FlxBasic) return FlxG.state.insert(pos, obj));
		script.set('remove', function(obj:FlxBasic, ?splice:Bool = false) return FlxG.state.remove(obj, splice));

		script.set('setVar', function(name:String, value:Dynamic) {
			MusicBeatState.getVariables().set(name, value);
			return value;
		});
		script.set('getVar', function(name:String):Dynamic {
			var vars = MusicBeatState.getVariables();
			return vars.exists(name) ? vars.get(name) : null;
		});
		script.set('removeVar', function(name:String) {
			return MusicBeatState.getVariables().remove(name);
		});
		script.set('debugPrint', function(text:Dynamic, ?color:Null<Int>) {
			var textColor:FlxColor = (color != null) ? FlxColor.fromInt(color) : FlxColor.WHITE;
			if (PlayState.instance != null && FlxG.state == PlayState.instance)
				PlayState.instance.addTextToDebug(Std.string(text), textColor);
			else
				trace(text);
		});
		script.set('getModSetting', function(saveTag:String, ?modName:String = null) {
			if (modName == null) modName = script.modFolder;
			if (modName == null)
			{
				@:privateAccess script.error('getModSetting: el script no está dentro de una carpeta de mod');
				return null;
			}
			return LuaUtils.getModSetting(saveTag, modName);
		});
		script.set('importClass', function(path:String):Dynamic {
			var cls:Dynamic = #if FEATURE_FOXLITE flux.foxlite.FluxFoxLite.resolve(path) #else null #end;
			if (cls == null) cls = Type.resolveClass(path);
			if (cls == null) cls = Type.resolveEnum(path);
			if (cls != null) script.set(path.split('.').pop(), cls);
			return cls;
		});

		// Teclado / controles
		script.set('keyboardJustPressed', function(name:String) return Reflect.getProperty(FlxG.keys.justPressed, name));
		script.set('keyboardPressed', function(name:String) return Reflect.getProperty(FlxG.keys.pressed, name));
		script.set('keyboardReleased', function(name:String) return Reflect.getProperty(FlxG.keys.justReleased, name));

		script.set('keyJustPressed', function(name:String = ''):Bool {
			return switch (name.toLowerCase())
			{
				case 'left': Controls.instance.NOTE_LEFT_P;
				case 'down': Controls.instance.NOTE_DOWN_P;
				case 'up': Controls.instance.NOTE_UP_P;
				case 'right': Controls.instance.NOTE_RIGHT_P;
				default: Controls.instance.justPressed(name.toLowerCase());
			}
		});
		script.set('keyPressed', function(name:String = ''):Bool {
			return switch (name.toLowerCase())
			{
				case 'left': Controls.instance.NOTE_LEFT;
				case 'down': Controls.instance.NOTE_DOWN;
				case 'up': Controls.instance.NOTE_UP;
				case 'right': Controls.instance.NOTE_RIGHT;
				default: Controls.instance.pressed(name.toLowerCase());
			}
		});
		script.set('keyReleased', function(name:String = ''):Bool {
			return switch (name.toLowerCase())
			{
				case 'left': Controls.instance.NOTE_LEFT_R;
				case 'down': Controls.instance.NOTE_DOWN_R;
				case 'up': Controls.instance.NOTE_UP_R;
				case 'right': Controls.instance.NOTE_RIGHT_R;
				default: Controls.instance.justReleased(name.toLowerCase());
			}
		});
	}
}
#end
