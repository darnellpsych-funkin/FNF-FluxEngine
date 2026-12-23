package flux.scripting;

/**
 * Cómo leen, cambian y crean los objetos del juego los lenguajes de Flux.
 *
 * En el juego base los objetos no tienen los nombres de Psych (`boyfriend.curCharacter`,
 * `note.noteData`, `game.health`...). Los mods de Psych conectan acá su traducción
 * (`flux.psych.scripts.PsychScriptPreset.init`) y así vale igual para todos los lenguajes. Sin nada
 * conectado es lo mismo que `Reflect`.
 *
 * Esta clase no depende de Flixel a propósito, así los lenguajes se pueden probar solos.
 */
class FluxFields
{
	/** Lo que devuelve `getter` cuando el campo no es suyo (se lee el de verdad). */
	public static var UNHANDLED:Dynamic = new FluxUnhandled();

	/** Lee `obj.name`, o devuelve `UNHANDLED`. */
	public static var getter:(obj:Dynamic, name:String) -> Dynamic = null;

	/** Cambia `obj.name`. Devuelve `false` si no es suyo. */
	public static var setter:(obj:Dynamic, name:String, value:Dynamic) -> Bool = null;

	/** Los campos que los scripts usan sin `game.`, o `null` para los de la clase del objeto. */
	public static var parentFields:(parent:Dynamic) -> Array<String> = null;

	/** Crea un objeto (`new Clase(...)`), o devuelve `null` para crearlo como siempre. */
	public static var creator:(cls:Dynamic, args:Array<Dynamic>) -> Dynamic = null;

	/** El valor de `obj.name`. */
	public static function get(obj:Dynamic, name:String):Dynamic
	{
		if (getter != null)
		{
			var value:Dynamic = getter(obj, name);
			if (value != UNHANDLED)
				return value;
		}
		return Reflect.getProperty(obj, name);
	}

	/** `obj.name = value`. */
	public static function set(obj:Dynamic, name:String, value:Dynamic):Void
	{
		if (setter == null || !setter(obj, name, value))
			Reflect.setProperty(obj, name, value);
	}

	/** Los campos de `parent` que el script usa directo. */
	public static function fieldsOf(parent:Dynamic):Array<String>
	{
		if (parent == null)
			return [];
		if (parentFields != null)
		{
			var names:Array<String> = parentFields(parent);
			if (names != null)
				return names;
		}
		var cls:Class<Dynamic> = Type.getClass(parent);
		return cls != null ? Type.getInstanceFields(cls) : [];
	}

	/** `new cls(...args)`. */
	public static function create(cls:Dynamic, args:Array<Dynamic>):Dynamic
	{
		if (creator != null)
		{
			var made:Dynamic = creator(cls, args);
			if (made != null)
				return made;
		}
		return Type.createInstance(cls, args);
	}
}

/** El tipo de `FluxFields.UNHANDLED`. */
private class FluxUnhandled
{
	public function new() {}

	public function toString():String
		return 'UNHANDLED';
}
