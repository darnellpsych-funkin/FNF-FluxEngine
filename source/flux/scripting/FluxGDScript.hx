package flux.scripting;

#if GDSCRIPT_ALLOWED
import flux.langs.LangError;
import flux.langs.gdscript.GdInterp;
import flux.langs.gdscript.GdNodes;
import flux.langs.gdscript.GdParser;

/**
 * Scripts `.gd` (y `.gdg`, los globales): GDScript, el lenguaje de Godot Engine
 * (https://godotengine.org, licencia MIT), hecho de cero en Haxe para Flux siguiendo la documentación de Godot 4
 * (source/flux/langs/gdscript). No es Godot: no corre juegos ni escenas (.tscn), corre scripts de FNF.
 *
 *   extends Node
 *
 *   var golpes := 0
 *
 *   func _ready():
 *       var cartel = Label.new()
 *       cartel.text = "¡Hola!"
 *       add_child(cartel)
 *       create_tween().tween_property(cartel, "position:y", 300, 1.0)
 *
 *   func _on_beat_hit():
 *       golpes += 1
 *       boyfriend.scale = Vector2(1.1, 1.1)
 *
 * Los objetos del juego y las funciones de Psych (makeLuaSprite, doTweenX...) se usan directo, como en los otros
 * lenguajes, y los nodos de Godot (Sprite2D, Label, Timer...) están hechos con los de Flixel (FluxGDNodes).
 */
class FluxGDScript extends FluxLangScript
{
	public var interp(default, null):GdInterp;

	/** Un `.gdg`: corre en todos los menús y las canciones */
	public var isGlobal(default, null):Bool = false;

	#if FLUXSCRIPT_ALLOWED
	/** De acá salen las funciones que comparte con los otros lenguajes */
	public var helper(default, null):FluxGDHelper;
	#end

	public function new(origin:String, code:String, ?parent:Dynamic)
	{
		FluxGDNodes.init();
		interp = new GdInterp();
		super(origin, code, interp, 'GDScript');
		interp.owner = this;
		interp.parent = parent;
	}

	override public function execute():Bool
	{
		if (!active || code == null)
			return false;
		if (interp.main == null)
		{
			isGlobal = FluxGDHooks.creatingGlobal();
			#if FLUXSCRIPT_ALLOWED
			helper = new FluxGDHelper(this);
			#end
			FluxGDHooks.fill(this);
			interp.setGlobal('close', function() return interp.closeRequested = true);
			interp.setGlobal('scriptName', origin);
			interp.setGlobal('modFolder', modFolder);
		}
		if (!super.execute())
			return false;
		if (isGlobal && interp.main.native != null)
		{
			error('Un script global no puede extender ${interp.main.cls.rootName()}, porque lo que se ve se borra al cambiar de menú. Va "extends Node", y los nodos se crean en func on_state_create_post(menu)');
			return false;
		}
		return true;
	}

	#if FLUXSCRIPT_ALLOWED
	/** Las funciones de Psych quedan como variables del script. */
	public function takeHelper():Void
		for (name => value in helper.interp.variables)
			if (!RESERVED.contains(name))
				interp.setGlobal(name, value);

	/** Las que en GDScript son otra cosa, o las pone este script */
	static final RESERVED:Array<String> = ['this', 'importScript', 'close', 'trace', 'scriptName', 'scriptLanguage', 'modFolder', 'game'];
	#end

	override public function call(name:String, ?args:Array<Dynamic>):Dynamic
	{
		if (!active || engine == null || name == null || !interp.hasFunction(name))
			return null;
		var result:Dynamic = null;
		try
		{
			result = interp.callFunction(name, args != null ? args : []);
		}
		catch (e:Dynamic)
		{
			error('Error en ${interp.handlerName(name)}: ' + LangError.text(e));
		}
		if (name == 'onStateSwitch') // un script global: lo que se veía era del menú (o la canción) de antes
			GdNodes.clearScene(interp);
		if (interp.closeRequested && active)
			destroy();
		return result;
	}

	/** Sus nodos se van con él. */
	override public function destroy():Void
	{
		interp.close();
		super.destroy();
		#if FLUXSCRIPT_ALLOWED
		if (helper != null)
			helper.close();
		helper = null;
		#end
	}

	/** Un archivo con `class_name` es una clase para otros scripts: el juego no lo corre solo. */
	public static function isClassFile(code:String):Bool
		return GdParser.classNameOf(code) != null;
}

#if FLUXSCRIPT_ALLOWED
/** Un FluxScript vacío con las funciones del engine; lo que ellas le avisan al script (onTweenCompleted...) le llega al `.gd`. */
class FluxGDHelper extends fluxscript.FluxScript
{
	var owner:FluxGDScript;

	public function new(owner:FluxGDScript)
	{
		super('', owner.origin, null, false);
		this.owner = owner;
		modFolder = owner.modFolder;
		onError = message -> owner.interp.reportText(message);
		onWarning = message -> owner.interp.warn(message);
		onPrint = message -> owner.interp.print(message);
	}

	override public function call(name:String, ?args:Array<Dynamic>):Dynamic
		return owner != null ? owner.call(name, args) : null;

	override public function exists(name:String):Bool
		return owner != null && owner.exists(name);
}
#end
#end
