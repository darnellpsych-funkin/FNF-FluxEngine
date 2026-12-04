/*
 * FluxModChart: corre los eventos de modchart cuando la canción llega a su momento.
 *
 * De FNF Modcharting Tools (TheZoroForce240, forks de EdwhakKB y Glowsoony), licencia Apache 2.0
 * (ver LICENSE-Apache-2.0.txt y NOTICE.md).
 * Cambios de FluxModChart: ordena solo cuando se agregan eventos y actualiza también
 * Modifier.step, beatFloor y stepFloor (del fork de Glowsoony).
 */
package modcharting;

class ModchartEventManager
{
    private var renderer:PlayfieldRenderer;
    private var events:Array<ModchartEvent> = [];
    private var sorted:Bool = true;

    public function new(renderer:PlayfieldRenderer)
    {
        this.renderer = renderer;
    }

    public function update(elapsed:Float)
    {
        if (!sorted && events.length > 1)
        {
            // Modcharting Tools ordenaba en cada frame con Array.sort; acá es estable para que los
            // eventos del mismo momento corran en el orden en que se agregaron
            haxe.ds.ArraySort.sort(events, function(a, b) {
                if (a.time < b.time)
                    return -1;
                else if (a.time > b.time)
                    return 1;
                else
                    return 0;
            });
        }
        sorted = true;
        while (events.length > 0)
        {
            var event:ModchartEvent = events[0];
            if (Conductor.songPosition < event.time)
                break;
            events.shift();
            event.func(event.args);
        }
        Modifier.beat = ((Conductor.songPosition*0.001)*(Conductor.bpm/60));
        Modifier.step = Modifier.beat * 4;
        Modifier.beatFloor = Math.floor(Modifier.beat);
        Modifier.stepFloor = Math.floor(Modifier.step);
    }

    public function addEvent(beat:Float, func:Array<String>->Void, args:Array<String>)
    {
        var time = ModchartUtil.getTimeFromBeat(beat);
        events.push(new ModchartEvent(time, func, args));
        sorted = false;
    }

    public function clearEvents()
    {
        events = [];
        sorted = true;
    }

    /** FluxModChart: cuántos eventos faltan. */
    public var length(get, never):Int;
    function get_length()
        return events.length;
}
