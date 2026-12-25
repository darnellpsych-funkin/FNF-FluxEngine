package ale.hscript.std;

import ale.hscript.interp.ScriptedInstance;
import ale.hscript.interp.ScriptedClass;
import ale.hscript.interp.ScriptedEnum;
import ale.hscript.interp.IExtensible;

#if (ALE_HS_MODULES == 'true')
import ale.hscript.module.ModuleClass;
#end

@:publicFields
class Reflect
{
	inline static function hasField(o:Dynamic, field:String):Bool
		return StdReflect.hasField(o, field);

	inline static function field(o:Dynamic, field:String):Dynamic
		return StdReflect.field(o, field);

	inline static function setField(o:Dynamic, field:String, value:Dynamic):Void
		StdReflect.setField(o, field, value);

	static function getProperty(o:Dynamic, field:String):Dynamic
        return #if (ALE_HS_CLASSES == 'true') o is ScriptedInstance ? o.get(field) :
            o is IExtensible ? o._ALE_HSCRIPT_ResolveField(field) : #end
            #if (ALE_HS_MODULES == 'true') o is ModuleClass ? o.get(field) : #end
            o is ScriptedEnum ? o.instance(field, []) :
            o == null ? null : flux.scripting.FluxFields.get(o, field); // Flux: los nombres de Psych en los objetos del juego base

	inline static function setProperty(o:Dynamic, field:String, value:Dynamic):Dynamic
		return #if (ALE_HS_CLASSES == 'true') o is ScriptedInstance ? o.set(field, value) : 
			o is IExtensible ? o._ALE_HSCRIPT_SetField(field, value) : #end
			#if (ALE_HS_MODULES == 'true') o is ModuleClass ? o.set(field, value) : #end
			{
				if (o == null) // Flux
					throw 'se quiso cambiar "$field" de algo que es null';

				flux.scripting.FluxFields.set(o, field, value); // Flux

				value;
			}

	inline static function callMethod(o:Dynamic, func:haxe.Constraints.Function, args:Array<Dynamic>):Dynamic
		return StdReflect.callMethod(o, func, args);

	inline static function fields(o:Dynamic):Array<String>
		return StdReflect.fields(o);

	inline static function isFunction(f:Dynamic):Bool
		return StdReflect.isFunction(f);

	inline static function compare<T>(a:T, b:T):Int
		return StdReflect.compare(a, b);

	inline static function compareMethods(f1:Dynamic, f2:Dynamic):Bool
		return StdReflect.compareMethods(f1, f2);

	inline static function isObject(v:Dynamic):Bool
		return StdReflect.isObject(v);

	inline static function isEnumValue(v:Dynamic):Bool
		return StdReflect.isEnumValue(v);

	inline static function deleteField(o:Dynamic, field:String):Bool
		return StdReflect.deleteField(o, field);

	inline static function copy(o:Dynamic):Dynamic
		return StdReflect.copy(o);

	@:overload(function(f:Array<Dynamic>->Void):Dynamic {})
	static function makeVarArgs(f:Array<Dynamic>->Dynamic):Dynamic
		return StdReflect.makeVarArgs(f);
}