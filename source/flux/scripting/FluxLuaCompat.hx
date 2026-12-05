package flux.scripting;

/**
 * Flux Engine: nombres de Psych 0.6 que siguen usando mods viejos en Lua, como
 * `getPropertyFromClass('ClientPrefs', 'globalAntialiasing')`.
 *
 * Desde Psych 0.7 las clases están en paquetes (`backend.ClientPrefs`, `states.PlayState`...)
 * y las opciones en `ClientPrefs.data` (con `globalAntialiasing` renombrada a `antialiasing`).
 */
class FluxLuaCompat
{
	/** Paquetes donde Psych 0.7+ movió las clases que en 0.6 no tenían paquete. */
	static final PACKAGES:Array<String> = [
		'backend.', 'states.', 'substates.', 'objects.', 'options.', 'psychlua.', 'cutscenes.', 'states.stages.', 'states.editors.', 'shaders.', 'debug.'
	];

	/** Opciones de ClientPrefs de Psych 0.6 con otro nombre en ClientPrefs.data. */
	static final RENAMED:Map<String, String> = ['globalAntialiasing' => 'antialiasing'];

	/** Clases de otros engines con su equivalente en Flux (`mikolka.vslice.StickerSubState` de P-Slice...). */
	public static var aliases:Map<String, Dynamic> = new Map();

	/** `Type.resolveClass`, y si no existe, el nombre de Psych 0.6 ("ClientPrefs" es backend.ClientPrefs). */
	public static function resolveClass(name:String):Class<Dynamic>
	{
		var cls:Class<Dynamic> = Type.resolveClass(name);
		if (cls == null && name != null && aliases.exists(name))
			return aliases.get(name);
		if (cls != null || name == null || name.indexOf('.') != -1)
			return cls;
		for (pack in PACKAGES)
		{
			cls = Type.resolveClass(pack + name);
			if (cls != null)
				return cls;
		}
		return null;
	}

	/** Las opciones de ClientPrefs de Psych 0.6 (`ClientPrefs.downScroll`) están en `ClientPrefs.data` (`ClientPrefs.data.downScroll`). */
	public static function fixVariable(cls:Dynamic, variable:String):String
	{
		if (variable == null || cls != backend.ClientPrefs)
			return variable;
		var parts:Array<String> = variable.split('.');
		if (Type.getClassFields(backend.ClientPrefs).contains(parts[0]))
			return variable; // ya es de ClientPrefs (data, keyBinds...)
		var name:String = RENAMED.exists(parts[0]) ? RENAMED.get(parts[0]) : parts[0];
		if (!Type.getInstanceFields(Type.getClass(backend.ClientPrefs.data)).contains(name))
			return variable;
		parts[0] = name;
		return 'data.' + parts.join('.');
	}
}
