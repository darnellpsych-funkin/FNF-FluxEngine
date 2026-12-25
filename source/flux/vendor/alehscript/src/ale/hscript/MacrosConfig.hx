package ale.hscript;

class MacrosConfig
{
    /**
     * Flux: las clases que un script puede extender (-D ALE_HS_EXTENDABLE=flixel.FlxSprite,flixel.text.FlxText...).
     * El original hace una versión de cada clase del juego: acá tardaría demasiado en compilar.
     * Las que están en el archivo de otra van con los dos nombres: `flixel.group.FlxGroup.FlxTypedGroup`.
     */
    #if macro
    public static final EXTENDABLE:Array<String> = [
        for (path in (haxe.macro.Context.definedValue('ALE_HS_EXTENDABLE') ?? '').split(','))
            if (StringTools.trim(path).length > 0) StringTools.trim(path)
    ];

    /** Flux */
    public static function isExtendable(type:haxe.macro.Type.ClassType):Bool
    {
        for (path in EXTENDABLE)
        {
            final parts:Array<String> = path.split('.');
            final name:String = parts.pop();

            if (name != type.name)
                continue;

            final parent:String = parts[parts.length - 1] ?? '';
            final inOther:Bool = parent.length > 0 && parent.charAt(0) == parent.charAt(0).toUpperCase();

            if (type.module == (inOther ? parts.join('.') : path))
                return true;
        }

        return false;
    }
    #end

    public static final ABSTRACTS_IGNORE:Array<String> = [
        'cpp',
        'lime.utils.DataPointer'
    ];

    public static final ENUMS_IGNORE:Array<String> = [];

    public static final CLASSES_IGNORE:Array<String> = [
        'String',
        'Date',
        'Xml',
        'Array'
    ];
}