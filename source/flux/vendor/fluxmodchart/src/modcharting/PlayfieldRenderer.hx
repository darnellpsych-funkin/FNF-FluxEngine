/*
 * FluxModChart: el PlayfieldRenderer de Modcharting Tools.
 *
 * Basado en PlayfieldRenderer de FNF Modcharting Tools (TheZoroForce240, forks de EdwhakKB y
 * Glowsoony), licencia Apache 2.0 (ver LICENSE-Apache-2.0.txt y NOTICE.md).
 * Cambios de FluxModChart: no dibuja. Tiene lo mismo que usan los scripts (modifiers,
 * modifierTable, eventManager, playfields, modchart...) y calcula la posición de cada flecha
 * y nota igual que Modcharting Tools; FunkinModchart las dibuja con esas posiciones
 * (ver fluxmodchart.FluxMTBridge). Se crea al usarlo (game.playfieldRenderer o una función).
 */
package modcharting;

import flixel.FlxBasic;
import modcharting.Modifier;
import modcharting.ModTween;

class PlayfieldRenderer extends FlxBasic
{
    /** El de la canción actual, o null si todavía no se usó. */
    public static var current(default, null):PlayfieldRenderer = null;

    public var strumGroup:Dynamic;
    public var notes:Dynamic;
    public var instance:Dynamic;
    public var playStateInstance:Dynamic;
    public var playfields:Array<Playfield> = []; //adding an extra playfield will add 1 for each player

    public var eventManager:ModchartEventManager;
    public var modifierTable:ModTable;
    public var tweenManager:ModTweenManager;

    public var modchart:ModchartFile;
    public var inEditor:Bool = false;
    public var editorPaused:Bool = false;

    public var speed:Float = 1.0;

    public var modifiers(get, never):Map<String, Modifier>;

    private function get_modifiers():Map<String, Modifier>
    {
        return modifierTable.modifiers; //back compat with lua modcharts
    }

    /** FluxModChart: true cuando la canción usa Modcharting Tools (su json o sus funciones). */
    public var used(default, null):Bool = false;
    /** FluxModChart: true cuando las flechas ya existen y se guardaron sus posiciones. */
    public var strumsReady(default, null):Bool = false;
    /** FluxModChart: true cuando FunkinModchart ya dibuja las flechas con estas posiciones. */
    public var drawing:Bool = false;

    /** El PlayfieldRenderer de la canción (lo crea la primera vez). */
    public static function get():PlayfieldRenderer
    {
        if (current != null)
            return current;
        var game:Dynamic = PlayState.instance;
        if (game == null)
            throw 'Modcharting Tools solo funciona en una canción';
        var renderer = new PlayfieldRenderer(game.strumLineNotes, game.notes, game);
        game.add(renderer);
        return renderer;
    }

    /** true si la canción ya usa Modcharting Tools. */
    public static function isUsed():Bool
        return current != null && current.used;

    public function new(strumGroup:Dynamic, notes:Dynamic, instance:Dynamic)
    {
        super();
        this.strumGroup = strumGroup;
        this.notes = notes;
        this.instance = instance;
        this.playStateInstance = instance;
        current = this;

        // FluxModChart: las teclas de la canción para los modificadores de cada carril (x0, x1...)
        var keys = fluxmodchart.FluxModChart.keyCount();
        NoteMovement.keyCount = keys;
        NoteMovement.playerKeyCount = keys;
        NoteMovement.totalKeyCount = keys * 2;
        if (strumGroup != null && strumGroup.length > 0)
        {
            // las flechas ya existen: sus posiciones (y las teclas reales) antes de armar la tabla
            NoteMovement.getDefaultStrumPos(instance);
            strumsReady = NoteMovement.defaultStrumX.length > 0;
        }

        tweenManager = new ModTweenManager();
        eventManager = new ModchartEventManager(this);
        modifierTable = new ModTable(instance, this);
        addNewPlayfield(0,0,0);
        modchart = new ModchartFile(this);
        if (modchart.loaded)
            use();
    }

    public function addNewPlayfield(?x:Float = 0, ?y:Float = 0, ?z:Float = 0, ?alpha:Float = 1)
    {
        playfields.push(new Playfield(x,y,z,alpha));
        fluxmodchart.FluxModChart.syncPlayfields(this);
    }

    /** FluxModChart: saca un playfield (y su PlayField de FunkinModchart). */
    public function removePlayfield(playfield:Playfield)
    {
        if (playfield == null || !playfields.remove(playfield))
            return;
        fluxmodchart.FluxModChart.removeField(playfield);
    }

    /** FluxModChart: la canción usa Modcharting Tools, así que FunkinModchart dibuja las flechas. */
    public function use()
    {
        if (used)
            return;
        used = true;
        fluxmodchart.FluxModChart.activate(this);
    }

    /** FluxModChart: lo llama el engine cuando se crean las flechas (startCountdown). */
    public function onStrumsReady()
    {
        captureStrums();
        if (used)
            fluxmodchart.FluxModChart.activate(this);
    }

    function captureStrums()
    {
        if (instance == null)
            return;
        NoteMovement.getDefaultStrumPos(instance);
        strumsReady = NoteMovement.defaultStrumX.length > 0;
        if (strumsReady && modifierTable != null)
            modifierTable.reconstructTable();
    }

    override function update(elapsed:Float)
    {
        eventManager.update(elapsed);
        tweenManager.update(elapsed * fluxmodchart.FluxModChart.playbackRate()); //should be automatically paused when you pause in game
        modifierTable.update(elapsed);
        super.update(elapsed);
    }

    override public function draw() {}

    public function getCorrectScrollSpeed():Float
    {
        if (inEditor || playStateInstance == null)
            return PlayState.SONG.speed; //just use this while in editor so the instance shit works
        else
            return ModchartUtil.getScrollSpeed(playStateInstance);
    }

    /** FluxModChart: llama una función en todos los scripts de la canción. */
    public function callOnScripts(name:String, args:Array<Dynamic>)
    {
        if (instance == null)
            return;
        try instance.callOnScripts(name, args) catch (e:Dynamic) {}
    }

    // ---------- FluxModChart: las cuentas de Modcharting Tools para cada flecha y nota ----------

    /** El 0.45 de Psych (cuánto se mueven las notas por milisegundo y velocidad). */
    public function getNoteDist():Float
    {
        var noteDist = fluxmodchart.FluxModChart.mtVersion == 'glow' ? -0.55 : -0.45;
        if (ModchartUtil.getDownscroll(instance))
            noteDist *= -1;
        return noteDist;
    }

    /** La escala con la que Modcharting Tools empieza a calcular una flecha. */
    public function getStartScale(lane:Int):Float
    {
        if (ModchartUtil.getIsPixelStage(instance))
            return PlayState.daPixelZoom * fluxmodchart.FluxModChart.noteScale();
        return lane >= 0 && lane < NoteMovement.defaultScale.length ? NoteMovement.defaultScale[lane] : NoteMovement.arrowScale;
    }

    /** Como getDataForStrum de Modcharting Tools: la flecha del carril lane en el playfield pf. */
    public function getStrumData(strumData:NotePositionData, lane:Int, pf:Int):NotePositionData
    {
        var scale = getStartScale(lane);
        strumData.setupStrum(NoteMovement.defaultStrumX[lane], NoteMovement.defaultStrumY[lane], 0, lane, scale, scale,
            NoteMovement.defaultSkewX[lane], NoteMovement.defaultSkewY[lane], pf);
        if (playfields[pf] != null)
            playfields[pf].applyOffsets(strumData);
        modifierTable.applyStrumMods(strumData, lane, pf);
        return strumData;
    }

    /**
     * Como getNotePositions de Modcharting Tools para una nota: distance es cuánto falta
     * para tocarla (strumTime - songPosition, en milisegundos).
     */
    public function getNoteData(noteData:NotePositionData, lane:Int, pf:Int, strumTime:Float, distance:Float):NotePositionData
    {
        var noteDist = getNoteDist();
        noteDist = modifierTable.applyNoteDistMods(noteDist, lane, pf);

        var curPos = -distance * getCorrectScrollSpeed();
        curPos = modifierTable.applyCurPosMods(lane, curPos, pf);

        var incomingAngle:Array<Float> = modifierTable.applyIncomingAngleMods(lane, curPos, pf);
        if (noteDist < 0)
            incomingAngle[0] += 180; //make it match for both scrolls

        //get the general note path
        var pos = ModchartUtil.getCartesianCoords3D(incomingAngle[0], incomingAngle[1], curPos*noteDist);

        var scale = getStartScale(lane);
        noteData.setupNote(NoteMovement.defaultStrumX[lane] + pos.x, NoteMovement.defaultStrumY[lane] + pos.y, pos.z, lane, scale, scale,
            NoteMovement.defaultSkewX[lane], NoteMovement.defaultSkewY[lane], pf, 1, curPos, noteDist, incomingAngle[0], incomingAngle[1], strumTime, -1);
        if (playfields[pf] != null)
            playfields[pf].applyOffsets(noteData);

        //add offsets to data with modifiers
        modifierTable.applyNoteMods(noteData, lane, curPos, pf);
        return noteData;
    }

    public static function warn(message:String)
    {
        trace('[FluxModChart] ' + message);
        try
        {
            var game:Dynamic = PlayState.instance;
            if (game != null)
                game.addTextToDebug('FluxModChart: ' + message, 0xFFFF6E40);
        }
        catch (e:Dynamic) {}
    }

    override public function destroy()
    {
        if (modchart != null)
        {
            for (customMod in modchart.customModifiers)
            {
                customMod.destroy(); //make sure the interps are dead
            }
        }
        if (tweenManager != null)
            tweenManager.clear();
        if (current == this)
            current = null;
        fluxmodchart.FluxModChart.onRendererDestroyed(this);
        super.destroy();
    }
}
