/*
 * FluxModChart: un evento de modchart (set o ease) en un momento de la canción.
 *
 * De FNF Modcharting Tools (TheZoroForce240), licencia Apache 2.0 (ver LICENSE-Apache-2.0.txt y NOTICE.md).
 */
package modcharting;

class ModchartEvent
{
    public var time:Float = 0;
    public var func:Array<String>->Void;
    public var args:Array<String>;
    public function new(time:Float, func:Array<String>->Void, args:Array<String>)
    {
        this.time = time;
        this.func = func;
        this.args = args;
    }
}
