/*
 * FluxModChart: carga el modchart.json de Modcharting Tools y los modificadores de customMods/.
 *
 * De FNF Modcharting Tools (TheZoroForce240, fork de EdwhakKB), licencia Apache 2.0
 * (ver LICENSE-Apache-2.0.txt y NOTICE.md).
 * Cambios de FluxModChart: busca data/<canción>/modchart-<dificultad>.json y después
 * modchart.json (como el fork de EdwhakKB) en los mods y en assets, acepta números o textos
 * en el json, lee "mtVersion" (para elegir la versión de Modcharting Tools) y los
 * customMods/*.hx corren con el HScript de Psych.
 */
package modcharting;

import haxe.Json;

typedef ModchartJson =
{
    var modifiers:Array<Array<Dynamic>>;
    var events:Array<Array<Dynamic>>;
    var playfields:Int;
}

class ModchartFile
{
    //used for indexing
    public static final MOD_NAME = 0; //the modifier name
    public static final MOD_CLASS = 1; //the class/custom mod it uses
    public static final MOD_TYPE = 2; //the type, which changes if its for the player, opponent, a specific lane or all
    public static final MOD_PF = 3; //the playfield that mod uses
    public static final MOD_LANE = 4; //the lane the mod uses

    public static final EVENT_TYPE = 0; //event type (set or ease)
    public static final EVENT_DATA = 1; //event data
    public static final EVENT_REPEAT = 2; //event repeat data

    public static final EVENT_TIME = 0; //event time (in beats)
    public static final EVENT_SETDATA = 1; //event data (for sets)
    public static final EVENT_EASETIME = 1; //event ease time
    public static final EVENT_EASE = 2; //event ease
    public static final EVENT_EASEDATA = 3; //event data (for eases)
    public static final EVENT_EASETAG = 4; //tag del ease (fork de EdwhakKB)

    public static final EVENT_REPEATBOOL = 0; //if event should repeat
    public static final EVENT_REPEATCOUNT = 1; //how many times it repeats
    public static final EVENT_REPEATBEATGAP = 2; //how many beats in between each repeat

    public var data:ModchartJson = null;
    private var renderer:PlayfieldRenderer;
    public var scriptListen:Bool = false;
    public var customModifiers:Map<String, CustomModifierScript> = new Map<String, CustomModifierScript>();
    public var hasDifficultyModchart:Bool = false;
    /** FluxModChart: el archivo que se cargó (null si la canción no tiene modchart.json). */
    public var path:String = null;

    public function new(renderer:PlayfieldRenderer)
    {
        data = loadFromJson(PlayState.SONG != null ? PlayState.SONG.song.toLowerCase() : '', difficultyName());
        this.renderer = renderer;
        renderer.modchart = this;
        loadPlayfields();
        loadModifiers();
        loadEvents();
    }

    static function difficultyName():String
    {
        try
        {
            var name:String = backend.Difficulty.getString(null, false);
            if (name != null)
                return name;
        }
        catch (e:Dynamic) {}
        return '';
    }

    public function loadFromJson(folder:String, difficulty:String):ModchartJson //load da shit
    {
        var rawJson:String = null;
        var folderShit:String = null;

        path = difficulty != null && difficulty.length > 0 ? ModchartUtil.findSongFile('modchart-' + difficulty.toLowerCase() + '.json') : null;
        hasDifficultyModchart = path != null;
        if (path == null)
            path = ModchartUtil.findSongFile('modchart.json');
        if (path != null)
        {
            rawJson = ModchartUtil.readText(path);
            if (rawJson != null)
                rawJson = rawJson.trim();
            var slash = path.replace('\\', '/').lastIndexOf('/');
            folderShit = (slash >= 0 ? path.substr(0, slash + 1) : '') + 'customMods/';
        }

        var json:ModchartJson = null;
        if (rawJson != null && rawJson.length > 0)
        {
            try
            {
                json = cast Json.parse(rawJson);
            }
            catch (e:Dynamic)
            {
                PlayfieldRenderer.warn('No se pudo leer $path: $e');
                json = null;
            }
        }

        if (json != null)
        {
            // FluxModChart: "mtVersion" elige la versión de Modcharting Tools (original, edwhak o glow)
            var version:Dynamic = Reflect.field(json, 'mtVersion');
            if (version != null)
                fluxmodchart.FluxModChart.setMTVersion(Std.string(version));

            if (json.modifiers == null) json.modifiers = [];
            if (json.events == null) json.events = [];
            if (Reflect.field(json, 'playfields') == null) json.playfields = 1;

            #if sys
            if (folderShit != null && sys.FileSystem.exists(folderShit) && sys.FileSystem.isDirectory(folderShit))
            {
                var files = sys.FileSystem.readDirectory(folderShit);
                files.sort((a, b) -> a < b ? -1 : (a > b ? 1 : 0));
                for (file in files)
                {
                    if (file.endsWith('.hx')) //custom mods!!!!
                    {
                        var script = new CustomModifierScript(folderShit + file);
                        customModifiers.set(file.substr(0, file.length - 3), script);
                    }
                }
            }
            #end
        }
        else
        {
            path = null;
            json = {modifiers: [], events: [], playfields: 1};
        }
        return json;
    }
    public function loadEmpty()
    {
        data.modifiers = [];
        data.events = [];
        data.playfields = 1;
    }

    public function loadModifiers()
    {
        if (data == null || renderer == null)
            return;
        renderer.modifierTable.clear();
        for (i in data.modifiers)
        {
            if (i == null || i[MOD_NAME] == null || i[MOD_CLASS] == null)
                continue;
            var name:String = Std.string(i[MOD_NAME]);
            ModchartFuncs.startMod(name, Std.string(i[MOD_CLASS]), i[MOD_TYPE] != null ? Std.string(i[MOD_TYPE]) : '', toInt(i[MOD_PF], -1), renderer.instance);
            if (i[MOD_LANE] != null)
                ModchartFuncs.setModTargetLane(name, toInt(i[MOD_LANE], -1), renderer.instance);
        }
        renderer.modifierTable.reconstructTable();
    }
    public function loadPlayfields()
    {
        if (data == null || renderer == null)
            return;

        renderer.playfields = [];
        for (i in 0...toInt(data.playfields, 1))
            renderer.addNewPlayfield(0,0,0,1);
    }
    public function loadEvents()
    {
        if (data == null || renderer == null)
            return;
        renderer.eventManager.clearEvents();
        for (i in data.events)
        {
            if (i == null)
                continue;
            if (i[EVENT_REPEAT] == null) //add repeat data if it doesnt exist
                i[EVENT_REPEAT] = [false, 1, 0];

            if (toBool(i[EVENT_REPEAT][EVENT_REPEATBOOL]))
            {
                for (j in 0...(toInt(i[EVENT_REPEAT][EVENT_REPEATCOUNT], 1)+1))
                {
                    addEvent(i, (j*toFloat(i[EVENT_REPEAT][EVENT_REPEATBEATGAP])));
                }
            }
            else
            {
                addEvent(i);
            }
        }
    }
    private function addEvent(i:Array<Dynamic>, ?beatOffset:Float = 0)
    {
        var data:Array<Dynamic> = i[EVENT_DATA];
        if (data == null)
            return;
        switch (Std.string(i[EVENT_TYPE]))
        {
            case "ease":
                ModchartFuncs.ease(toFloat(data[EVENT_TIME])+beatOffset, toFloat(data[EVENT_EASETIME]), Std.string(data[EVENT_EASE]), Std.string(data[EVENT_EASEDATA]), renderer.instance,
                    data[EVENT_EASETAG] != null ? Std.string(data[EVENT_EASETAG]) : null);
            case "set":
                ModchartFuncs.set(toFloat(data[EVENT_TIME])+beatOffset, Std.string(data[EVENT_SETDATA]), renderer.instance);
            case "hscript":
                //maybe just run some code???
        }
    }

    public function createDataFromRenderer() //a way to convert script modcharts into json modcharts
    {
        if (renderer == null)
            return;

        data.playfields = renderer.playfields.length;
        scriptListen = true;
    }

    /** FluxModChart: true si la canción tiene modchart.json. */
    public var loaded(get, never):Bool;
    function get_loaded()
        return path != null;

    // el json puede tener números o textos (Modcharting Tools usaba Std.parseFloat/parseInt)
    public static function toFloat(v:Dynamic, ?fallback:Float = 0):Float
    {
        if (v == null)
            return fallback;
        if (Std.isOfType(v, Float) || Std.isOfType(v, Int))
            return v;
        var f = Std.parseFloat(Std.string(v));
        return Math.isNaN(f) ? fallback : f;
    }
    public static function toInt(v:Dynamic, ?fallback:Int = 0):Int
    {
        if (v == null)
            return fallback;
        if (Std.isOfType(v, Int))
            return v;
        if (Std.isOfType(v, Float))
            return Std.int(v);
        var n = Std.parseInt(Std.string(v));
        return n == null ? fallback : n;
    }
    static function toBool(v:Dynamic):Bool
    {
        if (v == null)
            return false;
        if (Std.isOfType(v, Bool))
            return v;
        var s = Std.string(v).toLowerCase();
        return s == 'true' || s == '1';
    }
}

/**
 * Un modificador de customMods/<nombre>.hx. El script define initMod(mod) y ahí cambia
 * mod.noteMath, mod.strumMath, mod.incomingAngleMath... (como en Modcharting Tools).
 */
class CustomModifierScript
{
    /** El intérprete del script (interp.variables como en Modcharting Tools). */
    public var interp:Dynamic = null;
    /** El HScript de Psych que corre el archivo. */
    public var script:Dynamic = null;
    public var file:String;

    public function new(file:String)
    {
        this.file = file;
        #if HSCRIPT_ALLOWED
        try
        {
            var hs = new psychlua.HScript(null, file);
            script = hs;
            interp = @:privateAccess hs.interp;
        }
        catch (e:Dynamic)
        {
            PlayfieldRenderer.warn('Error en el modificador $file: $e');
            script = null;
            interp = null;
            return;
        }
        init();
        #else
        PlayfieldRenderer.warn('Los modificadores de customMods necesitan HSCRIPT_ALLOWED ($file)');
        #end
    }

    private function init()
    {
        #if HSCRIPT_ALLOWED
        if (script == null)
            return;

        set('Math', Math);
        set('PlayfieldRenderer', PlayfieldRenderer);
        set('ModchartUtil', ModchartUtil);
        set('Modifier', Modifier);
        set('ModifierSubValue', Modifier.ModifierSubValue);
        set('BeatXModifier', Modifier.BeatXModifier);
        set('NoteMovement', NoteMovement);
        set('NotePositionData', NotePositionData);
        set('ModchartFile', ModchartFile);
        set('ModchartFuncs', ModchartFuncs);
        set('FlxG', flixel.FlxG);
        set('FlxSprite', flixel.FlxSprite);
        set('FlxMath', flixel.math.FlxMath);
        set('FlxCamera', flixel.FlxCamera);
        set('FlxTimer', flixel.util.FlxTimer);
        set('FlxTween', flixel.tweens.FlxTween);
        set('FlxEase', flixel.tweens.FlxEase);
        set('PlayState', PlayState);
        set('game', PlayState.instance);
        set('Paths', Paths);
        set('Conductor', Conductor);
        set('StringTools', StringTools);
        set('Note', Note);
        set('ClientPrefs', ClientPrefs);
        set('ColorSwap', shaders.ColorSwap);
        #end
    }

    public function set(name:String, value:Dynamic)
    {
        if (script != null)
            script.set(name, value);
    }

    public function call(event:String, args:Array<Dynamic>)
    {
        if (script == null)
            return;
        try
        {
            if (script.exists(event))
                script.call(event, args);
        }
        catch (e:Dynamic)
        {
            PlayfieldRenderer.warn('Error en el modificador $file ($event): $e');
        }
    }
    public function initMod(mod:Modifier)
    {
        call("initMod", [mod]);
    }

    public function destroy()
    {
        if (script != null)
        {
            try script.destroy() catch (e:Dynamic) {}
        }
        script = null;
        interp = null;
    }
}
