package flux.scripting.custom;

#if FLUX_SCRIPTS_ALLOWED
import flux.scripting.custom.FluxCustomCompiler.FluxCustomError;

/** Un script de un lenguaje desde cero (ver FluxCustomLanguage): FluxCustomCompiler lo pasa a FluxScript, y ese es el que corre. */
class FluxCustomNew extends FluxScript
{
	var definition:FluxCustomLanguage;
	var inner:FluxScript = null;

	public function new(origin:String, code:String, definition:FluxCustomLanguage)
	{
		super(origin, code);
		this.definition = definition;
		language = definition.name;
	}

	override public function usesPreset():Bool
		return false; // lo tiene el FluxScript de adentro

	override public function wantsCount():Bool
		return true; // `cuando golpe (g)`

	override public function execute():Bool
	{
		if (!active || code == null)
			return false;
		clear();

		// los comandos del lenguaje.json y los de comandos.flux
		var extension:String = FluxCustomLanguages.base('fluxscript') != null ? '.flux' : '.hxs';
		var compiler:FluxCustomCompiler = new FluxCustomCompiler(definition);
		var commands:String = FluxCustomCommands.toHScript(definition.commands, '__u_');
		var file:String = definition.commandFile(extension);
		if (file != null)
		{
			var extra:String = FluxScriptHandler.readCode(file);
			for (name in FluxCustomWords.functionNames(extra))
				compiler.addFunction(name);
			commands += '\n' + extra;
		}

		var translated:String = null;
		try
		{
			translated = compiler.compile(code);
		}
		catch (e:FluxCustomError)
		{
			error(e.toString());
			return false;
		}

		inner = FluxScriptHandler.createFromCode(origin, extension, commands, modFolder, ['__c' => new FluxCustomToolbox(this)]);
		if (inner == null)
			return false; // el error ya se mostró
		@:privateAccess inner.language = language;
		return inner.executeCode(translated);
	}

	override public function exists(name:String):Bool
		return active && inner != null && inner.exists(name);

	override public function call(name:String, ?args:Array<Dynamic>):Dynamic
	{
		if (!active || inner == null)
			return null;
		var result:Dynamic = inner.call(name, args);
		if (!inner.active)
			active = false; // se cerró solo: close()
		return result;
	}

	override public function set(name:String, value:Dynamic):Void
	{
		if (inner != null)
			inner.set(name, value);
	}

	override public function get(name:String):Dynamic
		return inner != null ? inner.get(name) : null;

	override public function setParentInstance(parent:Dynamic):Void
	{
		if (inner != null)
			inner.setParentInstance(parent);
	}

	function clear():Void
	{
		if (inner != null)
			inner.destroy();
		inner = null;
	}

	override public function destroy():Void
	{
		clear();
		super.destroy();
	}
}
#end
