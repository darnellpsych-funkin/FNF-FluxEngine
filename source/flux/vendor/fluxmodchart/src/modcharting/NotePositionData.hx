/*
 * FluxModChart: la posición de una flecha o nota mientras pasa por los modificadores.
 *
 * Basado en NotePositionData de FNF Modcharting Tools (TheZoroForce240, EdwhakKB, Glowsoony),
 * licencia Apache 2.0 (ver LICENSE-Apache-2.0.txt y NOTICE.md).
 * Cambios de FluxModChart: tiene todos los campos de los forks (skew, brillo, arrowPath...)
 * y get() crea una nueva en lugar de usar FlxPool (Modcharting Tools nunca las devolvía al pool).
 */
package modcharting;

class NotePositionData
{
    public var x:Float = 0;
    public var y:Float = 0;
    public var z:Float = 0;
    public var angle:Float = 0;
    public var alpha:Float = 1;
    public var scaleX:Float = 1;
    public var scaleY:Float = 1;
    public var skewX:Float = 0;
    public var skewY:Float = 0;
    public var curPos:Float = 0;
    public var noteDist:Float = 0;
    public var lane:Int = 0;
    public var index:Int = 0;
    public var playfieldIndex:Int = 0;
    public var isStrum:Bool = false;
    public var incomingAngleX:Float = 0;
    public var incomingAngleY:Float = 0;
    public var strumTime:Float = 0;

    // del fork de Glowsoony
    public var stealthGlow:Float = 0;
    public var glowRed:Float = 1;
    public var glowGreen:Float = 1;
    public var glowBlue:Float = 1;

    public var arrowPathAlpha:Float = 0;
    public var arrowPathLength:Float = 0;
    public var arrowPathBackwardsLength:Float = 0;

    public var pathGrain:Float = 0;

    public var spiralHold:Float = 0;

    public function new() {}
    public function destroy() {}
    public static function get():NotePositionData
    {
        return new NotePositionData();
    }

    public function setupStrum(x:Float, y:Float, z:Float, lane:Int, scaleX:Float, scaleY:Float, skewX:Float, skewY:Float, pf:Int)
    {
        this.x = x;
        this.y = y;
        this.z = z;
        this.angle = 0;
        this.alpha = 1;
        this.scaleX = scaleX;
        this.scaleY = scaleY;
        this.skewX = skewX;
        this.skewY = skewY;
        this.index = lane;
        this.playfieldIndex = pf;
        this.lane = lane;
        this.curPos = 0;
        this.noteDist = 0;
        this.isStrum = true;
        this.incomingAngleX = 0;
        this.incomingAngleY = 0;
        this.strumTime = 0;
        resetExtras();
    }

    public function setupNote(x:Float, y:Float, z:Float, lane:Int, scaleX:Float, scaleY:Float, skewX:Float, skewY:Float, pf:Int, alpha:Float, curPos:Float, noteDist:Float, iaX:Float, iaY:Float, strumTime:Float, index:Int)
    {
        this.x = x;
        this.y = y;
        this.z = z;
        this.angle = 0;
        this.alpha = alpha;
        this.scaleX = scaleX;
        this.scaleY = scaleY;
        this.skewX = skewX;
        this.skewY = skewY;
        this.index = index;
        this.playfieldIndex = pf;
        this.lane = lane;
        this.curPos = curPos;
        this.noteDist = noteDist;
        this.isStrum = false;
        this.incomingAngleX = iaX;
        this.incomingAngleY = iaY;
        this.strumTime = strumTime;
        resetExtras();
    }

    inline function resetExtras()
    {
        stealthGlow = 0;
        glowRed = 1;
        glowGreen = 1;
        glowBlue = 1;
        arrowPathAlpha = 0;
        arrowPathLength = 0;
        arrowPathBackwardsLength = 0;
        pathGrain = 0;
        spiralHold = 0;
    }
}
