package ale.hscript.module;

import ale.hscript.interp.ScriptedClass;
import ale.hscript.interp.Extensible;
import ale.hscript.interp.Scope;

import ale.hscript.parser.Expr;

import ale.hscript.Config;

#if (ALE_HS_MODULES == 'true')
class ModuleClass extends ScriptedClass
{
    public final statics:StaticsInterp;

    public function new(id:String, body:Array<Expr>, ?parent:Extensible, ?imports:Map<String, Dynamic>, ?usings:Array<Dynamic>)
    {
        super(id, body, parent, imports, usings);

        try
        {
            statics = new StaticsInterp(this, body, imports, usings);

            call('__init__');
        } catch(error:Dynamic) {
            if (Config.HANDLE_ERRORS)
                Config.ERROR_HANDLER(id, error);
            else
                throw error;
        }
    }

    public inline function get(id:String):Dynamic
        return statics.get(id);

    public inline function set(id:String, val:Dynamic):Dynamic
        return statics.set(id, val);

    public function call(id:String, ?args:Array<Dynamic>):Dynamic
    {
        final func:Scope = statics.variables.resolve(id);

        return func == null ? null : Reflect.callMethod(null, Scope.read(func, id), args ?? []);
    }
}
#end