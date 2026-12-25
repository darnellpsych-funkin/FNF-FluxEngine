package ale.hscript.module;

import ale.hscript.interp.ScriptedClass;

import ale.hscript.lexer.Lexer;

import ale.hscript.Config;

using StringTools;

#if (ALE_HS_MODULES == 'true')
@:publicFields
class Module
{
    static var cache:Map<String, ModuleCache> = [];

    static inline function init(path:String):Void
        getClass(path)?.call('main');

    static function getClass(path:String):Null<ModuleClass>
    {
        final res = check(path);

        if (res == null || res.length <= 0)
            return null;

        final id:String = path.split('.').pop();

        for (type in res)
            if (type.id == id && type.type is ModuleClass)
                return type.type;

        return null;
    }

    static function createInstance(path:String, args:Array<Dynamic>):Null<Dynamic>
    {
        final res:ModuleClass = getClass(path);

        return res == null ? null : res.instance(args);
    }

    static function check(module:String, ?alias:String):Null<Array<ModuleType>>
    {
        final path:String = Config.MODULE_RESOLVER != null ? Config.MODULE_RESOLVER(module) : Config.MODULE_PATH + module.replace('.', '/') + Config.MODULE_EXTENSION; // Flux

        if (path == null || Config.FILE_CHECKER != null && !Config.FILE_CHECKER(path))
            return null;
        
        if (Config.MODULE_IMPORT_CALLBACK != null)
            Config.MODULE_IMPORT_CALLBACK(path);
        
        if (cache.exists(module))
        {
            final data:ModuleCache = cache[module];

            if (data.path == path)
                if (Config.FILE_TIME == null || data.time == Config.FILE_TIME(path))
                    return data.module;
        }

        final mod:Array<String> = module.split('.');

        final modId:String = mod.pop();

        var result:Array<ModuleType> = null;

        try
        {
            result = new ModuleInterp(mod.join('.'), new ModuleParser(new Lexer(Config.FILE_READER(path)).tokenize()).parseModule()).executeModule();
        } catch(error:Dynamic) {
            if (Config.HANDLE_ERRORS)
                Config.ERROR_HANDLER(module, error);
            else
                throw error;
        }

        if (result != null)
            cache[module] = {
                module: result,
                path: path,
                time: Config.FILE_TIME == null ? -1 : Config.FILE_TIME(path)
            };

        // Flux: el nombre de `import ... as Otro` lo pone el que importa (acá quedaba para todos los scripts)

        return result;
    }

    static function reset()
        cache = [];
}
#end