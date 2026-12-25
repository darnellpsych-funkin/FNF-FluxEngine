package ale.hscript.std;

import ale.hscript.macros.AbstractsMacro;
import ale.hscript.macros.TypeListMacro;
import ale.hscript.macros.EnumsMacro;

import ale.hscript.interp.ScriptedClass;

import Type as StdType;
import Type.ValueType;

@:publicFields
class Type
{
	inline static function getClass<T>(o:T):Class<T>
		return StdType.getClass(o);

	inline static function getEnum(o:EnumValue):Enum<Dynamic>
		return StdType.getEnum(o);

	inline static function getSuperClass(c:Class<Dynamic>):Class<Dynamic>
		return StdType.getSuperClass(c);

	inline static function getClassName(c:Class<Dynamic>):String
		return StdType.getClassName(c);

	inline static function getEnumName(e:Enum<Dynamic>):String
		return StdType.getEnumName(e);

	static function resolveClass(name:String):Dynamic
    {
        var res:Dynamic = null;
        
        for (mod in [name, name + EnumsMacro.SUFFIX, name + AbstractsMacro.SUFFIX])
            if ((res = StdType.resolveClass(mod)) != null)
                break;

        res ??= TypeListMacro.typedefs[name];

        if (ale.hscript.Config.CLASS_RESOLVER != null) // Flux: primero la de Flux (FlxColor, FlxSpriteGroup...)
            res = ale.hscript.Config.CLASS_RESOLVER(name) ?? res;

        return res;
    }

	static function resolveEnum(name:String):Enum<Dynamic>
		return StdType.resolveEnum(name);

    static function createInstance(cl:Dynamic, ?args:Array<Dynamic>):Dynamic
        return #if (ALE_HS_CLASSES == 'true') cl is ScriptedClass ? cl.instance(args ?? []) : #end flux.scripting.FluxFields.create(cl, args ?? []); // Flux

	inline static function createEmptyInstance<T>(cl:Class<T>):T
		return StdType.createEmptyInstance(cl);

	inline static function createEnum<T>(e:Enum<T>, constr:String, ?params:Array<Dynamic>):T
		return StdType.createEnum(e, constr, params);

	inline static function createEnumIndex<T>(e:Enum<T>, index:Int, ?params:Array<Dynamic>):T
		return StdType.createEnumIndex(e, index, params);

	inline static function getInstanceFields(c:Class<Dynamic>):Array<String>
		return StdType.getInstanceFields(c);

	inline static function getClassFields(c:Class<Dynamic>):Array<String>
		return StdType.getClassFields(c);

	inline static function getEnumConstructs(e:Enum<Dynamic>):Array<String>
		return StdType.getEnumConstructs(e);

	inline static function typeof(v:Dynamic):ValueType
		return StdType.typeof(v);

	inline static function enumEq<T:EnumValue>(a:T, b:T):Bool
		return StdType.enumEq(a, b);

	inline static function enumConstructor(e:EnumValue):String
		return StdType.enumConstructor(e);

	inline static function enumParameters(e:EnumValue):Array<Dynamic>
		return StdType.enumParameters(e);

	inline static function enumIndex(e:EnumValue):Int
		return StdType.enumIndex(e);

	inline static function allEnums<T>(e:Enum<T>):Array<T>
		return StdType.allEnums(e);
}