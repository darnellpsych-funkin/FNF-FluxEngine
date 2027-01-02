package flux.scripting;

#if LUAJ_ALLOWED
import flux.FluxFiles;
import openfl.system.Capabilities;

/** Lo que LuaJ necesita de este engine (FluxLuaJ es igual en los tres; esto no). */
class FluxLuaJHooks
{
	public static function init():Void
		FluxScriptHandler.init();

	/** El texto de debug de la canción (y la consola). */
	public static function showText(script:FluxLuaJ, text:String, color:FlxColor):Void
	{
		trace(text);
		if (PlayState.instance != null && FlxG.state == PlayState.instance)
			PlayState.instance.addTextToDebug(text, color);
	}

	/** Los mensajes salen en español si la computadora o el juego están en español. */
	public static function language():String
	{
		for (value in [Capabilities.language, ClientPrefs.data.language])
			if (value != null && value.toLowerCase().startsWith('es')) return 'es';
		return 'en';
	}

	public static function fileExists(path:String):Bool
		return FluxFiles.exists(path) && !FluxFiles.isDirectory(path);

	/** Un archivo de los mods o de assets. */
	public static function findFile(path:String):String
	{
		var found:String = FluxHxsPreset.findFile(path);
		return found != null && !FluxFiles.isDirectory(found) ? found : null;
	}

	public static function readFile(path:String):String
		return flux.safety.FluxFileGuard.check(flux.safety.FluxFileGuard.READ, path) ? FluxFiles.getContent(path) : null;

	/** Clases con otro nombre y abstracts (`flixel.util.FlxColor`...). */
	public static function resolveImport(path:String):Dynamic
		return FluxHxsPreset.resolveImport(path);

	/** Lo que hace de FlxColor en los scripts (en Haxe no es una clase). */
	public static function colorClass():Dynamic
		return psychlua.HScript.CustomFlxColor;

	/** `'red'`, `'FF0000'`, `'#FF0000'`... o un número. */
	public static function colorOf(value:Dynamic):Int
		return Std.isOfType(value, String) ? CoolUtil.colorFromString(value) : value;

	/** `game` en los scripts. */
	public static function gameObject():Dynamic
		return FlxG.state;

	/** Una función de Lua de Psych para los scripts que no son de una canción (acá las pone fillHelper). */
	public static function findFunction(name:String):Dynamic
		return null;

	/** Un objeto de los que se guardan por su nombre (`makeLuaSprite('fondo')`, `setVar`). */
	public static function findObject(name:String):Dynamic
		return MusicBeatState.getVariables().get(name);

	/** Pone lo que tienen los otros lenguajes (y la API de Psych, si el script no es de una canción). */
	public static function fillHelper(helper:FluxLuaJHelper, psychApi:Bool):Void
	{
		var wrapper:FluxScript = FluxScriptLang.wrap(helper);
		FluxScriptHandler.preset(wrapper);
		FluxHxsPreset.apply(wrapper);
		if (psychApi)
		{
			helper.persistent = FluxScriptHandler.isGlobalScript(helper.name);
			fluxscript.psych.FluxPsych.apply(helper);
		}
		helper.set('scriptLanguage', 'LuaJ');
		for (name in ['this', 'importScript', 'close']) // LuaJ tiene los suyos
			helper.interp.variables.remove(name);
	}

	/** Para los `.luajxx`: el modchart de la canción (FunkinModchart), o null si todavía no están las flechas. */
	public static function modchart():Dynamic
	{
		#if MODCHARTS_ALLOWED
		var game:PlayState = PlayState.instance;
		if (game == null || game.strumLineNotes == null || game.strumLineNotes.length == 0)
			return null;
		return flux.modchart.FluxModchart.start();
		#else
		throw 'este engine se compiló sin FunkinModchart (MODCHARTS_ALLOWED)';
		#end
	}

	public static function easeOf(name:String):Dynamic
		return psychlua.LuaUtils.getTweenEaseByString(name);

	/** Para los `.luajxx`: `chart()`. */
	public static function readChart(path:String, difficulty:String):Dynamic
		return FluxLuaJChart.read(path, difficulty);

	/** Corre el archivo de otro lenguaje (para `require('algo.luau')`). */
	public static function runOther(path:String):FluxScript
		return FluxScriptHandler.create(path);
}
#end
