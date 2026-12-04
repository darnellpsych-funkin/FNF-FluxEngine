/*
 * FluxModChart: las posiciones de las flechas antes de los modificadores.
 *
 * De FNF Modcharting Tools (TheZoroForce240, fork de EdwhakKB), licencia Apache 2.0
 * (ver LICENSE-Apache-2.0.txt y NOTICE.md).
 * Cambios de FluxModChart: guarda también lo que mide cada flecha (para dibujarla con
 * FunkinModchart), la escala sale de FluxModChart.noteScale() (multi-keys) y setNotePath
 * acepta cualquier objeto con x, y, z.
 */
package modcharting;

class NoteMovement
{
    public static var keyCount = 4;
    public static var playerKeyCount = 4;
    public static var totalKeyCount = 8;
    public static var arrowScale:Float = 0.7;
    public static var arrowSize:Float = 112;
    public static var defaultStrumX:Array<Float> = [];
    public static var defaultStrumY:Array<Float> = [];
    public static var defaultScale:Array<Float> = [];
    public static var arrowSizes:Array<Float> = [];
    public static var defaultSkewX:Array<Float> = [];
    public static var defaultSkewY:Array<Float> = [];

    /** FluxModChart: ancho y alto de cada flecha (strumLineNotes) al empezar la canción. */
    public static var strumWidths:Array<Float> = [];
    public static var strumHeights:Array<Float> = [];

    /** game es el PlayState (o cualquier estado con strumLineNotes y playerStrums). */
    public static function getDefaultStrumPos(game:Dynamic)
    {
        defaultStrumX = []; //reset
        defaultStrumY = [];
        defaultScale = [];
        arrowSizes = [];
        defaultSkewX = [];
        defaultSkewY = [];
        strumWidths = [];
        strumHeights = [];

        var strums:Dynamic = game.strumLineNotes;
        var players:Dynamic = game.playerStrums;
        var members:Array<Dynamic> = strums.members;
        var total:Int = strums.length;
        playerKeyCount = players != null ? (players.length : Int) : 0;
        keyCount = total - playerKeyCount; //base game doesnt have opponent strums as group

        for (i in 0...members.length)
        {
            var strum:Dynamic = members[i];
            if (strum == null)
                continue;
            defaultStrumX.push(strum.x);
            defaultStrumY.push(strum.y);
            var skew:Dynamic = Reflect.getProperty(strum, 'skew');
            defaultSkewX.push(skew != null ? skew.x : 0);
            defaultSkewY.push(skew != null ? skew.y : 0);
            var s = arrowScale * fluxmodchart.FluxModChart.noteScale();
            defaultScale.push(s);
            arrowSizes.push(160*s);
            strumWidths.push(strum.width);
            strumHeights.push(strum.height);
        }
        totalKeyCount = keyCount + playerKeyCount;
    }

    /** Modcharting Tools la usa con las notas: pone x, y, z en el camino de la nota. */
    public static function setNotePath(daNote:Dynamic, lane:Int, scrollSpeed:Float, curPos:Float, noteDist:Float, incomingAngleX:Float, incomingAngleY:Float)
    {
        daNote.x = defaultStrumX[lane];
        daNote.y = defaultStrumY[lane];
        daNote.z = 0;

        var pos = ModchartUtil.getCartesianCoords3D(incomingAngleX, incomingAngleY, curPos*noteDist);
        daNote.y += pos.y;
        daNote.x += pos.x;
        daNote.z += pos.z;
    }

    public static function getLaneDiffFromCenter(lane:Int)
    {
        var col:Float = lane%4;
        if ((col+1) > (keyCount*0.5))
        {
            col -= (keyCount*0.5)+1;
        }
        else
        {
            col -= (keyCount*0.5);
        }

        //col = (col-col-col); //flip pos/negative

        //trace(col);

        return col;
    }
}
