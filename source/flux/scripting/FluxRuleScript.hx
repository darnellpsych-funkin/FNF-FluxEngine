package flux.scripting;

#if RULESCRIPT_ALLOWED
import rulescript.RuleScript;
import rulescript.parsers.HxParser;
import hscript.Expr;

/**
 * Soporte de RuleScript (.rhx) para Flux Engine.
 * Librería: https://github.com/Kriptel/RuleScript
 *
 * RuleScript es HScript con extras: import con alias, using, propiedades
 * (get/set), interpolación de strings, `??` / `??=`, ...rest y clases en script.
 *
 * Ejemplo (mods/MiMod/scripts/hola.rhx):
 *
 *   import flixel.FlxSprite;
 *   import flixel.tweens.FlxTween as Tw;
 *
 *   var bg:FlxSprite;
 *   function onCreatePost() {
 *       bg = new FlxSprite().makeGraphic(200, 200, FlxColor.RED);
 *       add(bg);                      // "add" es de PlayState, no hace falta game.add
 *       Tw.tween(bg, {alpha: 0}, 2);
 *       trace('Canción: ${PlayState.SONG.song}');
 *   }
 *
 * El estado actual (PlayState) es el "superInstance" del script, así que sus
 * campos (boyfriend, dad, camGame, health...) se pueden usar directo.
 */
class FluxRuleScript extends FluxScript
{
	public var script:RuleScript;

	var interp:FluxRuleScriptInterp;

	public function new(origin:String, code:String, ?parentInstance:Dynamic)
	{
		super(origin, code);
		language = 'RuleScript';

		interp = new FluxRuleScriptInterp();
		interp.onCallbackError = function(e:Dynamic) error('Error en un callback: ' + (Std.isOfType(e, haxe.Exception) ? (cast e : haxe.Exception).message : Std.string(e)));
		interp.onWarn = function(message:String) if (FluxScript.onWarning != null) FluxScript.onWarning(this, message);
		script = new RuleScript(interp);
		script.scriptName = origin;
		script.getParser(HxParser).allowAll();
		if (parentInstance != null)
			script.superInstance = parentInstance;
	}

	override public function execute():Bool
	{
		if (!active || code == null) return false;
		try
		{
			var expr:Expr = script.parser.parse(code);
			makeTopLevelGlobal(expr);
			returnValue = interp.guard(function() return script.execute(expr));
			return true;
		}
		catch (e:haxe.Exception)
		{
			error('Error al cargar: ${e.message}');
			return false;
		}
		catch (e:Dynamic)
		{
			error('Error al cargar: $e');
			return false;
		}
	}

	override public function exists(name:String):Bool
	{
		if (script == null || name == null) return false;
		var v:Dynamic = script.variables.get(name);
		return v != null && Reflect.isFunction(v);
	}

	override public function call(name:String, ?args:Array<Dynamic>):Dynamic
	{
		if (!active || script == null) return null;
		var fn:Dynamic = script.variables.get(name);
		if (fn == null || !Reflect.isFunction(fn)) return null;

		try
		{
			return interp.guard(function() return Reflect.callMethod(null, fn, args ?? []));
		}
		catch (e:haxe.Exception)
		{
			error('Error en $name: ${e.message}');
		}
		catch (e:Dynamic)
		{
			error('Error en $name: $e');
		}
		return null;
	}

	override public function set(name:String, value:Dynamic):Void
	{
		if (script != null)
			script.variables.set(name, value);
	}

	override public function get(name:String):Dynamic
		return script != null ? script.variables.get(name) : null;

	/**
	 * Las `var` del nivel superior quedan como variables globales del script
	 * (igual que en HScript de Psych), así get()/set() y otros scripts las ven.
	 */
	static function makeTopLevelGlobal(e:Expr):Void
	{
		if (e == null) return;
		#if hscriptPos
		switch (e.e)
		{
			case EBlock(list):
				for (item in list) makeTopLevelGlobal(item);
			case EVar(n, t, v, _):
				e.e = EVar(n, t, v, true);
			case EProp(n, g, s, t, v, _):
				e.e = EProp(n, g, s, t, v, true);
			default:
		}
		#else
		switch (e)
		{
			case EBlock(list):
				for (i in 0...list.length)
					switch (list[i])
					{
						case EVar(n, t, v, _): list[i] = EVar(n, t, v, true);
						case EProp(n, g, s, t, v, _): list[i] = EProp(n, g, s, t, v, true);
						default:
					}
			default:
		}
		#end
	}

	override public function setParentInstance(parent:Dynamic):Void
	{
		if (script != null)
			script.superInstance = parent;
	}

	override public function destroy():Void
	{
		super.destroy();
		if (script != null)
			script.superInstance = null;
		script = null;
		interp = null;
	}
}

/**
 * Intérprete de RuleScript con dos arreglos para que se comporte como el HScript de Psych:
 *  - Un campo de PlayState que vale null (ej. `gf` sin GF) devuelve null en vez de
 *    lanzar "Unknown variable".
 *  - Si el script declaró su propia variable (ej. `var health`), asignarla no pisa
 *    el campo de PlayState con el mismo nombre.
 *  - Un `import` que no existe avisa en vez de cortar el script.
 *  - Si falla una función que llamó el juego sola (un tween, un timer...), el error se avisa y el juego sigue.
 */
class FluxRuleScriptInterp extends rulescript.RuleScriptInterp
{
	var superFieldMap:Map<String, Bool>;
	var superFieldOwner:Dynamic;

	function isSuperField(id:String):Bool
	{
		if (superInstance == null || superFields == null) return false;
		if (superFieldOwner != superInstance)
		{
			superFieldOwner = superInstance;
			superFieldMap = new Map();
			for (field in superFields)
				superFieldMap.set(field, true);
		}
		return superFieldMap.exists(id);
	}

	/** Avisa un error de una función del script que llamó el juego sola. (Sin esto, el error sigue su camino.) */
	public var onCallbackError:Dynamic->Void = null;

	/** Avisa un `import` que no existe. (Sin esto, es un error.) */
	public var onWarn:String->Void = null;

	/** Cuántas llamadas del engine al script están en curso (con 0, a la función la llamó el juego sola). */
	var running:Int = 0;

	/** Una llamada del engine: sus errores los avisa el que la hace. */
	public function guard(fn:Void->Dynamic):Dynamic
	{
		running++;
		try
		{
			var result:Dynamic = fn();
			running--;
			return result;
		}
		catch (e:Dynamic)
		{
			running--;
			throw e;
		}
	}

	override function exprReturn(e:Expr):Dynamic
	{
		if (running > 0 || onCallbackError == null)
			return super.exprReturn(e);
		running++;
		try
		{
			var result:Dynamic = super.exprReturn(e);
			running--;
			return result;
		}
		catch (err:Dynamic)
		{
			running--;
			inTry = false;
			onCallbackError(err);
			return null;
		}
	}

	override function resolveType(path:String):Dynamic
	{
		#if FEATURE_FOXLITE
		var fox:Dynamic = flux.foxlite.FluxFoxLite.resolve(path); // también los abstract de FoxLite (FoxBlendMode...)
		if (fox != null)
			return fox;
		#end
		if (onWarn == null)
			return super.resolveType(path);
		try
		{
			return super.resolveType(path);
		}
		catch (e:Dynamic)
		{
			onWarn('import: no existe "$path" (queda en null)');
			return null;
		}
	}

	override function resolve(id:String):Dynamic
	{
		if (!locals.exists(id) && !variables.exists(id) && isSuperField(id))
			return Reflect.getProperty(superInstance, id);
		return super.resolve(id);
	}

	override function setVar(name:String, v:Dynamic)
	{
		if (variables.exists(name))
		{
			var current:Dynamic = variables.get(name);
			if (current is rulescript.RuleScriptProperty)
				cast(current, rulescript.RuleScriptProperty).value = v;
			else
				variables.set(name, v);
			return;
		}
		super.setVar(name, v);
	}
}
#end
