package flux.langs;

/**
 * Cómo los lenguajes propios de Flux usan los objetos de Haxe (el juego): campos,
 * métodos, clases y funciones, con Reflect. En el juego base, FluxFields les da también
 * los nombres de Psych (boyfriend.curCharacter, note.noteData...).
 */
class LangHost
{
	/** `obj.name` de un objeto o una clase de Haxe. */
	public static function getField(obj:Dynamic, name:String):Dynamic
	{
		if (obj == null)
			throw 'No se puede leer "$name" de null';
		var value:Dynamic = flux.scripting.FluxFields.get(obj, name);
		if (value == null && Std.isOfType(obj, String) && name == 'length')
			return (cast obj : String).length;
		return value;
	}

	/** `obj.name = value` en un objeto o una clase de Haxe. */
	public static function setField(obj:Dynamic, name:String, value:Dynamic):Void
	{
		if (obj == null)
			throw 'No se puede cambiar "$name" de null';
		flux.scripting.FluxFields.set(obj, name, value);
	}

	/** Si se puede llamar como función de Haxe (una función o una clase). */
	public static function isCallable(value:Dynamic):Bool
		return value != null && (Reflect.isFunction(value) || Std.isOfType(value, Class));

	/** Llama a una función de Haxe, o crea un objeto si es una clase. */
	public static function call(fn:Dynamic, args:Array<Dynamic>, ?thisObj:Dynamic):Dynamic
	{
		if (fn == null)
			throw 'No se puede llamar a null';
		if (Std.isOfType(fn, Class))
			return flux.scripting.FluxFields.create(fn, args);
		if (!Reflect.isFunction(fn))
			throw 'No es una función: ' + typeName(fn);
		return Reflect.callMethod(thisObj, fn, args);
	}

	/** `obj.name(args)` en un objeto de Haxe. */
	public static function callMember(obj:Dynamic, name:String, args:Array<Dynamic>):Dynamic
	{
		var fn:Dynamic = getField(obj, name);
		if (fn == null || !Reflect.isFunction(fn))
			throw 'No existe la función "$name" en ${typeName(obj)}';
		return Reflect.callMethod(obj, fn, args);
	}

	/** El nombre del tipo de un valor de Haxe (para los errores). */
	public static function typeName(value:Dynamic):String
	{
		if (value == null)
			return 'null';
		if (Std.isOfType(value, Class))
			return Type.getClassName(cast value);
		var cls:Class<Dynamic> = Type.getClass(value);
		if (cls != null)
			return Type.getClassName(cls);
		return switch (Type.typeof(value))
		{
			case TInt: 'Int';
			case TFloat: 'Float';
			case TBool: 'Bool';
			case TFunction: 'Function';
			case TObject: 'Object';
			case TEnum(e): Type.getEnumName(e);
			default: 'Dynamic';
		}
	}
}
