/*
 * FluxModChart: una copia de las flechas con su propia posición (addPlayfield).
 *
 * De FNF Modcharting Tools (TheZoroForce240), licencia Apache 2.0 (ver LICENSE-Apache-2.0.txt y NOTICE.md).
 * Cambios de FluxModChart: guarda el PlayField de FunkinModchart que la dibuja.
 */
package modcharting;

class Playfield
{
    public var x:Float = 0;
    public var y:Float = 0;
    public var z:Float = 0;
    public var alpha:Float = 1;

    /** FluxModChart: el PlayField de FunkinModchart que dibuja esta copia (null hasta que se dibuja). */
    public var field:Dynamic = null;

    public function new(x:Float = 0, y:Float = 0, z:Float = 0, alpha:Float = 1)
    {
        this.x = x;
        this.y = y;
        this.z = z;
        this.alpha = alpha;
    }

    public function applyOffsets(noteData:NotePositionData)
    {
        noteData.x += x;
        noteData.y += y;
        noteData.z += z;
        noteData.alpha *= alpha;
    }
}
