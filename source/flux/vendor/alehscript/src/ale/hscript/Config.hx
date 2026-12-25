package ale.hscript;

import ale.hscript.Defaults;

class Config
{
    /** Flux: busca una clase del juego por su ruta (`flixel.FlxSprite`) o su nombre (`FlxSprite`), también las que tienen otro nombre. */
    public static var CLASS_RESOLVER:String -> Dynamic = null;

    /** Flux: el archivo de un módulo (`import personajes.Jefe;`), o null si no hay ninguno con ese nombre. */
    public static var MODULE_RESOLVER:String -> String = null;

    /** Flux: el script que le presta sus variables (el preset del engine) a las clases de los módulos. */
    public static var MODULE_OWNER:Void -> ale.hscript.interp.Interp = null;

    /** Flux: un `import` que no existe (el intérprete, la ruta y el nombre con el que se importa). Devuelve lo que va en su lugar, o null. */
    public static var IMPORT_FAILED:(Dynamic, String, String) -> Dynamic = null;

    public static var MODULE_IMPORT_CALLBACK:String -> Void = Defaults.MODULE_IMPORT_CALLBACK;

    public static var FILE_TIME:String -> Float = Defaults.FILE_TIME;
    public static var FILE_CHECKER:String -> Bool = Defaults.FILE_CHECKER;
    public static var FILE_READER:String -> String = Defaults.FILE_READER;

    public static var IMPORTS:Array<Class<Dynamic>> = Defaults.IMPORTS;
    public static var ABSTRACTS:Array<String> = Defaults.ABSTRACTS;
    public static var ENUMS:Array<String> = Defaults.ENUMS;
    public static var TYPEDEFS:Map<String, Class<Dynamic>> = Defaults.TYPEDEFS;
    public static var VARIABLES:Map<String, Dynamic> = Defaults.VARIABLES;
    
    public static var SCRIPT_EXTENSION:String = Defaults.SCRIPT_EXTENSION;
    public static var MODULE_EXTENSION:String = Defaults.MODULE_EXTENSION;

    public static var SCRIPT_PATH:String = Defaults.SCRIPT_PATH;
    public static var MODULE_PATH:String = Defaults.MODULE_PATH;

    public static var SCRIPT_NAME:String = Defaults.SCRIPT_NAME;

    public static var SCRIPT_TRACE:(String, Int, Array<Dynamic>) -> Void = Defaults.SCRIPT_TRACE;

    public static var ERROR_HANDLER:(String, Dynamic) -> Void = Defaults.ERROR_HANDLER;
    public static var HANDLE_ERRORS:Bool = Defaults.HANDLE_ERRORS;
    
    public static function reset()
    {
        MODULE_IMPORT_CALLBACK = Defaults.MODULE_IMPORT_CALLBACK;

        FILE_TIME = Defaults.FILE_TIME;
        FILE_CHECKER = Defaults.FILE_CHECKER;
        FILE_READER = Defaults.FILE_READER;

        IMPORTS = Defaults.IMPORTS.copy();
        ABSTRACTS = Defaults.ABSTRACTS.copy();
        ENUMS = Defaults.ENUMS.copy();
        TYPEDEFS = Defaults.TYPEDEFS.copy();
        VARIABLES = Defaults.VARIABLES.copy();

        SCRIPT_EXTENSION = Defaults.SCRIPT_EXTENSION;
        MODULE_EXTENSION = Defaults.MODULE_EXTENSION;

        SCRIPT_PATH = Defaults.SCRIPT_PATH;
        MODULE_PATH = Defaults.MODULE_PATH;

        SCRIPT_NAME = Defaults.SCRIPT_NAME;

        SCRIPT_TRACE = Defaults.SCRIPT_TRACE;

        ERROR_HANDLER = Defaults.ERROR_HANDLER;
        HANDLE_ERRORS = Defaults.HANDLE_ERRORS;
    }
}