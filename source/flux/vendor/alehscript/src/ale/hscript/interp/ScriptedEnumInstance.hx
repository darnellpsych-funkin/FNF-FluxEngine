package ale.hscript.interp;

class ScriptedEnumInstance
{
    public var id:String;
    public var type:ScriptedEnum;
    public var arguments:Array<Dynamic>;

    public function toString():String
    {
        return id + (arguments.length > 0 ? '(' + arguments.join(',') + ')' : '');
    }

    public function new(id:String, type:ScriptedEnum, arguments:Array<Dynamic>)
    {
        this.id = id;
        this.type = type;
        this.arguments = arguments;
    }
}