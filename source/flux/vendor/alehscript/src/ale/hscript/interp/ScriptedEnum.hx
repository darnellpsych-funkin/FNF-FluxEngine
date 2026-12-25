package ale.hscript.interp;

class ScriptedEnum
{
    public var id:String;

    public function toString():String
        return 'ScriptedEnum<$id>';

    public final values:Map<String, Int>;

    public function new(id:String, values:Map<String, Int>)
    {
        this.id = id;
        this.values = values;
    }

    /** Flux: `Fuego(3)` además de `Poder.Fuego(3)`. */
    public function importConstructors(imports:Map<String, Dynamic>):Void
        for (value => count in values)
            imports[value] = count == 0 ? instance(value, []) : Reflect.makeVarArgs(args -> instance(value, args));

    public function instance(id:String, args:Array<Dynamic>):ScriptedEnumInstance
        return new ScriptedEnumInstance(id, this, [for (i in 0...values[id]) args[i]]);
}