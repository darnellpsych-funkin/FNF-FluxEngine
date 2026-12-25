package ale.hscript.macros;

/**
 * Flux: el original guarda el nombre de todas las clases del juego. Acá alcanza con las que no tienen paquete: las demás se
 * buscan cuando el script las usa (ver `Config.CLASS_RESOLVER`).
 */
class TypeListMacro
{
    public static final packages:Map<String, Array<String>> = [
        '' => ['Array', 'String', 'Math', 'Reflect', 'Type', 'Std', 'StringTools', 'Lambda', 'Date', 'DateTools', 'EReg', 'Xml', 'StringBuf', 'IntIterator']
    ];

    public static final typedefs:Map<String, Class<Dynamic>> = [];

    public static final fields:Map<String, Array<String>> = [];
}
