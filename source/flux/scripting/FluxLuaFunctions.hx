package flux.scripting;

#if (LUA_ALLOWED && FLUX_SCRIPTS_ALLOWED)
import psychlua.FunkinLua;
import psychlua.LuaUtils;

using StringTools;

/**
 * Funciones de Lua para usar los lenguajes de Flux Engine desde un .lua.
 *
 * Ejecutar código (cada script Lua tiene su propio intérprete por lenguaje,
 * así las variables y funciones se mantienen entre llamadas):
 *   runRuleScript(codigo, ?funcion, ?argumentos)
 *   runNXScript(codigo, ?funcion, ?argumentos)
 *   runHScriptPlus(codigo, ?funcion, ?argumentos)
 *   runHScriptImproved(codigo, ?funcion, ?argumentos)
 *   runLuau(codigo, ?funcion, ?argumentos)
 *   runSScript(codigo, ?funcion, ?argumentos)
 *   runFluxScript(codigo, ?funcion, ?argumentos)
 *   runLuaJ(codigo, ?funcion, ?argumentos)
 *   runFluxFunction(lenguaje, funcion, ?argumentos)   -- lenguaje: "rulescript", "nxscript", "hscriptplus", "hxs", "luau", "luaj", "sscript" o "fluxscript"
 *
 * Scripts de archivo (.rhx, .nx, .nxs, .hsp, .hxs, .luau, .ss, .flux):
 *   addFluxScript(archivo, ?ignorarSiYaCorre)
 *   removeFluxScript(archivo)
 *   isFluxScriptRunning(archivo)
 *   getRunningFluxScripts()
 *   callFluxScript(archivo, funcion, ?argumentos)
 *   getFluxScriptVar(archivo, variable)
 *   setFluxScriptVar(archivo, variable, valor)
 *   callOnFluxScripts(funcion, ?argumentos, ?ignorarStops, ?excluirScripts, ?excluirValores)
 *   setOnFluxScripts(variable, valor, ?excluirScripts)
 *
 * Ejemplo en Lua:
 *   function onCreatePost()
 *       runRuleScript([[
 *           function saludar(nombre) return 'Hola ' + nombre + ' desde RuleScript';
 *       ]])
 *       debugPrint(runFluxFunction('rulescript', 'saludar', {'Juaquin'}))
 *       addFluxScript('scripts/bfInmortalSicks.rhx')
 *   end
 */
class FluxLuaFunctions
{
	/** Intérpretes creados con runRuleScript/runNXScript/runHScriptPlus (clave: scriptLua|extensión) */
	static var codeScripts:Map<String, FluxScript> = new Map();

	public static function implement(funk:FunkinLua)
	{
		flux.scripting.custom.FluxCustomAddon.connect(funk); // si es la parte de Lua de un add-on de custom_scripts/

		// ---------------- Las palancas y los gatillos del control (flux/input/FluxGamepadSticks) ----------------
		// los mismos nombres que en MultiSlice: getStick devuelve {x, y} (de -1 a 1, abajo y derecha positivos)
		funk.addLocalCallback("getStick", function(?side:Dynamic = true, ?gamepad:Dynamic = null) {
			var value = flux.input.FluxGamepadSticks.stick(stickSide(side), gamepadID(gamepad));
			return [value.x, value.y];
		});
		funk.addLocalCallback("getStickStrength", function(?side:Dynamic = true, ?gamepad:Dynamic = null) {
			return flux.input.FluxGamepadSticks.strength(stickSide(side), gamepadID(gamepad));
		});
		funk.addLocalCallback("getStickAngle", function(?side:Dynamic = true, ?gamepad:Dynamic = null) {
			var value:Float = flux.input.FluxGamepadSticks.angle(stickSide(side), gamepadID(gamepad));
			return Math.isNaN(value) ? -1 : value; // -1 con la palanca en el centro
		});
		funk.addLocalCallback("getTrigger", function(?side:Dynamic = true, ?gamepad:Dynamic = null) {
			return flux.input.FluxGamepadSticks.trigger(stickSide(side), gamepadID(gamepad));
		});

		// ---------------- Ejecutar código de otros lenguajes ----------------
		#if RULESCRIPT_ALLOWED
		funk.addLocalCallback("runRuleScript", function(code:String, ?funcToRun:String = null, ?funcArgs:Array<Dynamic> = null) {
			return runCode(funk, '.rhx', code, funcToRun, funcArgs);
		});
		#end
		#if NXSCRIPT_ALLOWED
		funk.addLocalCallback("runNXScript", function(code:String, ?funcToRun:String = null, ?funcArgs:Array<Dynamic> = null) {
			return runCode(funk, '.nx', code, funcToRun, funcArgs);
		});
		#end
		#if HSCRIPT_PLUS_ALLOWED
		funk.addLocalCallback("runHScriptPlus", function(code:String, ?funcToRun:String = null, ?funcArgs:Array<Dynamic> = null) {
			return runCode(funk, '.hsp', code, funcToRun, funcArgs);
		});
		#end
		#if HSCRIPT_IMPROVED_ALLOWED
		funk.addLocalCallback("runHScriptImproved", function(code:String, ?funcToRun:String = null, ?funcArgs:Array<Dynamic> = null) {
			return runCode(funk, '.hxs', code, funcToRun, funcArgs);
		});
		#end
		#if LUAU_ALLOWED
		funk.addLocalCallback("runLuau", function(code:String, ?funcToRun:String = null, ?funcArgs:Array<Dynamic> = null) {
			return runCode(funk, '.luau', code, funcToRun, funcArgs);
		});
		#end
		#if SSCRIPT_ALLOWED
		funk.addLocalCallback("runSScript", function(code:String, ?funcToRun:String = null, ?funcArgs:Array<Dynamic> = null) {
			return runCode(funk, '.ss', code, funcToRun, funcArgs);
		});
		#end
		#if FLUXSCRIPT_ALLOWED
		funk.addLocalCallback("runFluxScript", function(code:String, ?funcToRun:String = null, ?funcArgs:Array<Dynamic> = null) {
			return runCode(funk, '.flux', code, funcToRun, funcArgs);
		});
		funk.addLocalCallback("runFluxScriptX", function(code:String, ?funcToRun:String = null, ?funcArgs:Array<Dynamic> = null) {
			return runCode(funk, '.fluxx', code, funcToRun, funcArgs);
		});
		#end
		#if LUAJ_ALLOWED
		funk.addLocalCallback("runLuaJ", function(code:String, ?funcToRun:String = null, ?funcArgs:Array<Dynamic> = null) {
			return runCode(funk, '.luaj', code, funcToRun, funcArgs);
		});
		funk.addLocalCallback("runLuaJX", function(code:String, ?funcToRun:String = null, ?funcArgs:Array<Dynamic> = null) {
			return runCode(funk, '.luajx', code, funcToRun, funcArgs);
		});
		#end
		#if TSCRIPT_ALLOWED
		funk.addLocalCallback("runTScript", function(code:String, ?funcToRun:String = null, ?funcArgs:Array<Dynamic> = null) {
			return runCode(funk, '.tscript', code, funcToRun, funcArgs);
		});
		funk.addLocalCallback("runTScriptClassic", function(code:String, ?funcToRun:String = null, ?funcArgs:Array<Dynamic> = null) {
			return runCode(funk, '.tss', code, funcToRun, funcArgs);
		});
		#end
		#if FSCRIPT_ALLOWED
		funk.addLocalCallback("runFScript", function(code:String, ?funcToRun:String = null, ?funcArgs:Array<Dynamic> = null) {
			return runCode(funk, '.fss', code, funcToRun, funcArgs);
		});
		#end
		#if ESCRIPT_ALLOWED
		funk.addLocalCallback("runEScript", function(code:String, ?funcToRun:String = null, ?funcArgs:Array<Dynamic> = null) {
			return runCode(funk, '.escript', code, funcToRun, funcArgs);
		});
		#end
		#if MSCRIPT_ALLOWED
		funk.addLocalCallback("runMScript", function(code:String, ?funcToRun:String = null, ?funcArgs:Array<Dynamic> = null) {
			return runCode(funk, '.mscript', code, funcToRun, funcArgs);
		});
		#end
		#if GDSCRIPT_ALLOWED
		funk.addLocalCallback("runGDScript", function(code:String, ?funcToRun:String = null, ?funcArgs:Array<Dynamic> = null) {
			return runCode(funk, '.gd', code, funcToRun, funcArgs);
		});
		#end
		#if ALE_HSCRIPT_ALLOWED
		funk.addLocalCallback("runALEHScript", function(code:String, ?funcToRun:String = null, ?funcArgs:Array<Dynamic> = null) {
			return runCode(funk, '.ale', code, funcToRun, funcArgs);
		});
		#end
		#if HXSCRIPT_ALLOWED
		funk.addLocalCallback("runHxScript", function(code:String, ?funcToRun:String = null, ?funcArgs:Array<Dynamic> = null) {
			return runCode(funk, '.hxscript', code, funcToRun, funcArgs);
		});
		#end
		#if JAVASCRIPT_ALLOWED
		funk.addLocalCallback("runJavaScript", function(code:String, ?funcToRun:String = null, ?funcArgs:Array<Dynamic> = null) {
			return runCode(funk, '.js', code, funcToRun, funcArgs);
		});
		#end
		#if PYTHON_ALLOWED
		funk.addLocalCallback("runPython", function(code:String, ?funcToRun:String = null, ?funcArgs:Array<Dynamic> = null) {
			return runCode(funk, '.py', code, funcToRun, funcArgs);
		});
		#end
		funk.addLocalCallback("runFluxFunction", function(language:String, funcToRun:String, ?funcArgs:Array<Dynamic> = null) {
			var ext:String = extensionOf(language);
			var script:FluxScript = ext != null ? codeScripts.get(keyOf(funk, ext)) : null;
			if (script == null)
			{
				FunkinLua.luaTrace('runFluxFunction: primero usa run${languageName(ext)} para crear el script ($language)', false, false, FlxColor.RED);
				return null;
			}
			return toLua(script.call(funcToRun, funcArgs));
		});

		// ---------------- Scripts de archivo ----------------
		funk.addLocalCallback("addFluxScript", function(scriptFile:String, ?ignoreAlreadyRunning:Bool = false) {
			var game:PlayState = PlayState.instance;
			var path:String = findScriptFile(scriptFile);
			if (path == null || game == null)
			{
				FunkinLua.luaTrace('addFluxScript: el script "$scriptFile" no existe', false, false, FlxColor.RED);
				return false;
			}
			if (!ignoreAlreadyRunning && findRunning(scriptFile) != null)
			{
				FunkinLua.luaTrace('addFluxScript: el script "$path" ya está corriendo');
				return false;
			}
			return game.initFluxScript(path);
		});
		funk.addLocalCallback("removeFluxScript", function(scriptFile:String) {
			var game:PlayState = PlayState.instance;
			var script:FluxScript = findRunning(scriptFile);
			if (script == null || game == null)
			{
				FunkinLua.luaTrace('removeFluxScript: el script "$scriptFile" no está corriendo', false, false, FlxColor.RED);
				return false;
			}
			script.call('onDestroy');
			script.destroy(); // queda inactivo y se saca de la lista en la próxima llamada
			return true;
		});
		funk.addLocalCallback("isFluxScriptRunning", function(scriptFile:String) {
			return findRunning(scriptFile) != null;
		});
		funk.addLocalCallback("getRunningFluxScripts", function() {
			var game:PlayState = PlayState.instance;
			var list:Array<String> = [];
			if (game != null && game.fluxScriptArray != null)
				for (script in game.fluxScriptArray)
					if (script != null && script.active) list.push(script.origin);
			return list;
		});
		funk.addLocalCallback("callFluxScript", function(scriptFile:String, funcName:String, ?args:Array<Dynamic> = null) {
			var script:FluxScript = findRunning(scriptFile);
			if (script == null)
			{
				FunkinLua.luaTrace('callFluxScript: el script "$scriptFile" no está corriendo', false, false, FlxColor.RED);
				return null;
			}
			return toLua(script.call(funcName, args));
		});
		funk.addLocalCallback("getFluxScriptVar", function(scriptFile:String, varName:String) {
			var script:FluxScript = findRunning(scriptFile);
			return script != null ? toLua(script.get(varName)) : null;
		});
		funk.addLocalCallback("setFluxScriptVar", function(scriptFile:String, varName:String, value:Dynamic) {
			var script:FluxScript = findRunning(scriptFile);
			if (script == null) return false;
			script.set(varName, value);
			return true;
		});
		funk.addLocalCallback("callOnFluxScripts", function(funcName:String, ?args:Array<Dynamic> = null, ?ignoreStops:Bool = false, ?excludeScripts:Array<String> = null, ?excludeValues:Array<Dynamic> = null) {
			var game:PlayState = PlayState.instance;
			return game != null ? toLua(game.callOnFluxScripts(funcName, args, ignoreStops, excludeScripts, excludeValues)) : null;
		});
		funk.addLocalCallback("setOnFluxScripts", function(varName:String, value:Dynamic, ?exclusions:Array<String> = null) {
			var game:PlayState = PlayState.instance;
			if (game != null) game.setOnFluxScripts(varName, value, exclusions);
		});
	}

	/** Se llama al cerrar el PlayState */
	/**
	 * La palanca o el gatillo izquierdo salvo false o "right". Sin `side != false`: en C++ un texto
	 * comparado con false da false, y getStick('left') daba la palanca derecha.
	 */
	static function stickSide(side:Dynamic):Bool
	{
		if (Std.isOfType(side, Bool))
			return (side : Bool);
		if (Std.isOfType(side, String))
			return Std.string(side).toLowerCase() != 'right';
		return true;
	}

	static function gamepadID(value:Dynamic):Null<Int>
	{
		if (value == null) return null;
		var number:Float = Std.parseFloat(Std.string(value));
		return Math.isNaN(number) ? null : Std.int(number);
	}

	public static function destroyAll()
	{
		for (script in codeScripts)
			if (script != null) script.destroy();
		codeScripts.clear();
	}

	static function runCode(funk:FunkinLua, ext:String, code:String, ?funcToRun:String, ?funcArgs:Array<Dynamic>):Dynamic
	{
		var key:String = keyOf(funk, ext);
		var script:FluxScript = codeScripts.get(key);

		if (script == null || !script.active)
		{
			var vars:Map<String, Dynamic> = ['parentLua' => funk];
			script = FluxScriptHandler.createFromCode('${funk.scriptName} (${languageName(ext)})', ext, code, funk.modFolder, vars);
			if (script == null) return null; // el error ya se mostró en pantalla
			codeScripts.set(key, script);
		}
		else if (code != null && code.trim().length > 0)
		{
			if (!script.executeCode(code)) return null;
		}

		if (funcToRun != null && funcToRun.length > 0)
			return toLua(script.call(funcToRun, funcArgs));
		return toLua(script.returnValue);
	}

	static inline function keyOf(funk:FunkinLua, ext:String):String
		return funk.scriptName + '|' + ext;

	static function extensionOf(language:String):String
	{
		if (language == null) return null;
		return switch (language.toLowerCase().replace('-', '').replace(' ', '').replace('.', ''))
		{
			case 'rulescript' | 'rule' | 'rhx': '.rhx';
			case 'nxscript' | 'nx' | 'nxs': '.nx';
			case 'hscriptplus' | 'hsplus' | 'hsp': '.hsp';
			case 'hscriptimproved' | 'hsimproved' | 'improved' | 'hxs': '.hxs';
			case 'luau' | 'roblox': '.luau';
			case 'luaj': '.luaj';
			case 'luajx': '.luajx';
			case 'sscript' | 'ss' | 'superlativescript': '.ss';
			case 'fluxscript' | 'flux': '.flux';
			case 'fluxscriptx' | 'fluxx' | 'fluxscriptexpandido': '.fluxx';
			case 'tscript': '.tscript';
			case 'tscriptclassic' | 'tscriptclasico' | 'tss': '.tss';
			case 'fscript' | 'fss': '.fss';
			case 'escript' | 'es': '.escript';
			case 'mscript' | 'ms': '.mscript';
			case 'gdscript' | 'gd' | 'godot' | 'godotscript': '.gd';
			case 'alehscript' | 'ale': '.ale';
			case 'hxscript': '.hxscript';
			case 'javascript' | 'js': '.js';
			case 'python' | 'py': '.py';
			default: null;
		}
	}

	static function languageName(ext:String):String
	{
		return switch (ext)
		{
			case '.rhx': 'RuleScript';
			case '.nx': 'NXScript';
			case '.hsp': 'HScriptPlus';
			case '.hxs': 'HScriptImproved';
			case '.luau': 'Luau';
			case '.luaj': 'LuaJ';
			case '.luajx': 'LuaJX';
			case '.ss': 'SScript';
			case '.flux': 'FluxScript';
			case '.fluxx': 'FluxScriptX';
			case '.tscript': 'TScript';
			case '.tss': 'TScriptClassic';
			case '.fss': 'FScript';
			case '.escript': 'EScript';
			case '.mscript': 'MScript';
			case '.gd': 'GDScript';
			case '.ale': 'ALEHScript';
			case '.hxscript': 'HxScript';
			case '.js': 'JavaScript';
			case '.py': 'Python';
			default: '?';
		}
	}

	/** Solo devuelve a Lua valores que Lua entiende (igual que runHaxeCode) */
	static function toLua(value:Dynamic):Dynamic
		return LuaUtils.isLuaSupported(value) ? value : null;

	/** Busca un archivo de script; si no tiene extensión prueba todas las de Flux (.rhx, .nx, .nxs, .hsp, .hxs, .luau, .ss) */
	static function findScriptFile(scriptFile:String):String
	{
		if (scriptFile == null) return null;
		var candidates:Array<String> = [scriptFile];
		if (!FluxScriptHandler.isSupported(scriptFile))
			candidates = [for (ext in FluxScriptHandler.getExtensions()) scriptFile + ext];

		for (file in candidates)
		{
			var path:String = Paths.getPath(file, TEXT);
			if (FileSystem.exists(path)) return path;
			if (FileSystem.exists(file)) return file;
		}
		return null;
	}

	/** Busca un script que ya esté corriendo, por ruta completa o por el final de la ruta */
	static function findRunning(scriptFile:String):FluxScript
	{
		var game:PlayState = PlayState.instance;
		if (scriptFile == null || game == null || game.fluxScriptArray == null) return null;

		var wanted:String = scriptFile.replace('\\', '/');
		var path:String = findScriptFile(scriptFile);
		if (path != null) path = path.replace('\\', '/');

		for (script in game.fluxScriptArray)
		{
			if (script == null || !script.active || script.origin == null) continue;
			var origin:String = script.origin.replace('\\', '/');
			if (origin == path || origin == wanted || origin.endsWith('/' + wanted)) return script;
			if (!FluxScriptHandler.isSupported(wanted))
				for (ext in FluxScriptHandler.getExtensions())
					if (origin.endsWith('/' + wanted + ext) || origin == wanted + ext) return script;
		}
		return null;
	}
}
#end
