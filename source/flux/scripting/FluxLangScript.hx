package flux.scripting;

import flux.langs.LangEngine;
import flux.langs.LangError;

/**
 * Un script de uno de los lenguajes propios de Flux (TScript, TScript clásico,
 * FScript, EScript, MScript, GDScript): el intérprete (LangEngine) con lo que espera Flux de un script.
 * No depende de Flixel (se puede probar solo).
 */
class FluxLangScript extends FluxScript
{
	/** Dónde van los print(...) de estos scripts (el handler lo manda al texto de debug). */
	public static var printHandler:(script:FluxScript, text:String) -> Void = function(script, text) {
		trace('[${script.language}] ${script.origin}: $text');
	};

	public var engine(default, null):LangEngine;

	public function new(origin:String, code:String, engine:LangEngine, language:String)
	{
		super(origin, code);
		this.language = language;
		this.engine = engine;
		engine.printHandler = function(text:String) if (printHandler != null) printHandler(this, text);
		engine.errorHandler = function(message:String) error(message);
		engine.warningHandler = function(message:String) if (FluxScript.onWarning != null) FluxScript.onWarning(this, message);
	}

	override public function wantsCount():Bool
		return true;

	override public function execute():Bool
	{
		if (!active || code == null || engine == null)
			return false;
		try
		{
			returnValue = engine.run(code, origin);
			return true;
		}
		catch (e:Dynamic)
		{
			error('Error al cargar: ' + LangError.text(e));
			return false;
		}
	}

	override public function exists(name:String):Bool
		return active && engine != null && name != null && engine.hasFunction(name);

	override public function call(name:String, ?args:Array<Dynamic>):Dynamic
	{
		if (!active || engine == null || name == null || !engine.hasFunction(name))
			return null;
		try
		{
			return engine.callFunction(name, args != null ? args : []);
		}
		catch (e:Dynamic)
		{
			error('Error en $name: ' + LangError.text(e));
		}
		return null;
	}

	override public function set(name:String, value:Dynamic):Void
		if (engine != null) engine.setGlobal(name, value);

	override public function get(name:String):Dynamic
		return engine != null ? engine.getGlobal(name) : null;

	override public function setParentInstance(parent:Dynamic):Void
		if (engine != null) engine.parent = parent;

	override public function destroy():Void
	{
		super.destroy();
		if (engine != null)
			engine.dispose();
		engine = null;
	}
}
