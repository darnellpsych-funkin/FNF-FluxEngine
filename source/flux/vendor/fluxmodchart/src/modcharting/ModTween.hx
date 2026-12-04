/*
 * FluxModChart: los tweens de los modificadores (tweenModifier, ease).
 *
 * Modcharting Tools usa un FlxTweenManager propio; este hace las mismas cuentas que
 * FlxTween (VarTween y NumTween): el valor inicial se toma en el primer update, al terminar
 * queda el valor final y onComplete se llama después de actualizar todos los tweens.
 * Si dos tweens cambian el mismo valor, gana el que se creó después mientras los dos corren.
 */
package modcharting;

typedef ModTweenOptions =
{
    @:optional var ease:Float->Float;
    @:optional var onComplete:ModTween->Void;
    @:optional var onUpdate:ModTween->Void;
}

class ModTween
{
    public var active:Bool = true;
    public var finished:Bool = false;
    public var duration:Float = 0;
    public var ease:Float->Float = null;
    public var onComplete:ModTween->Void = null;
    public var onUpdate:ModTween->Void = null;
    /** El progreso con el ease aplicado (como FlxTween.scale). */
    public var scale:Float = 0;
    /** El progreso sin ease, de 0 a 1 (como FlxTween.percent). */
    public var percent(get, never):Float;
    /** Segundos desde que empezó (Modcharting Tools lo adelanta si el evento llegó tarde). */
    public var _secondsSinceStart:Float = 0;
    /** El valor de un tween de número (num). */
    public var value:Float = 0;

    public var manager:ModTweenManager = null;

    var object:Dynamic = null;
    var fields:Array<String> = null;
    var starts:Array<Float> = null;
    var ends:Array<Float> = null;

    var isNum:Bool = false;
    var numStart:Float = 0;
    var numEnd:Float = 0;
    var tweenFunction:Float->Void = null;

    public function new() {}

    function get_percent():Float
        return duration > 0 ? Math.min(1, Math.max(0, _secondsSinceStart) / duration) : 1;

    static function forVars(object:Dynamic, values:Dynamic, duration:Float, ?options:ModTweenOptions):ModTween
    {
        var t = new ModTween();
        t.object = object;
        t.fields = Reflect.fields(values);
        t.ends = [for (f in t.fields) (Reflect.field(values, f) : Float)];
        t.setup(duration, options);
        return t;
    }

    static function forNum(from:Float, to:Float, duration:Float, ?options:ModTweenOptions, ?tweenFunction:Float->Void):ModTween
    {
        var t = new ModTween();
        t.isNum = true;
        t.numStart = from;
        t.numEnd = to;
        t.value = from;
        t.tweenFunction = tweenFunction;
        t.setup(duration, options);
        return t;
    }

    function setup(duration:Float, options:ModTweenOptions)
    {
        this.duration = duration;
        if (options != null)
        {
            ease = options.ease;
            onComplete = options.onComplete;
            onUpdate = options.onUpdate;
        }
    }

    public function update(elapsed:Float):Void
    {
        if (!isNum && starts == null)
        {
            // como VarTween: el valor inicial es el que tiene al empezar
            starts = [for (f in fields) (Reflect.getProperty(object, f) : Float)];
        }

        _secondsSinceStart += elapsed;
        scale = Math.max(_secondsSinceStart, 0) / duration;
        if (ease != null)
            scale = ease(scale);
        if (_secondsSinceStart >= duration)
        {
            scale = 1;
            finished = true;
        }
        else if (onUpdate != null)
            onUpdate(this);

        if (isNum)
        {
            value = numStart + (numEnd - numStart) * scale;
            if (tweenFunction != null)
                tweenFunction(value);
        }
        else if (active)
        {
            for (i in 0...fields.length)
                Reflect.setProperty(object, fields[i], starts[i] + (ends[i] - starts[i]) * scale);
        }
    }

    public function cancel():Void
    {
        active = false;
        if (manager != null)
            manager.remove(this);
    }
}

class ModTweenManager
{
    var tweens:Array<ModTween> = [];

    public function new() {}

    public function tween(object:Dynamic, values:Dynamic, duration:Float = 1, ?options:ModTweenOptions):ModTween
        return add(@:privateAccess ModTween.forVars(object, values, duration, options));

    public function num(fromValue:Float, toValue:Float, duration:Float = 1, ?options:ModTweenOptions, ?tweenFunction:Float->Void):ModTween
        return add(@:privateAccess ModTween.forNum(fromValue, toValue, duration, options, tweenFunction));

    public function add(tween:ModTween):ModTween
    {
        tween.manager = this;
        tweens.push(tween);
        return tween;
    }

    public function remove(tween:ModTween):Void
    {
        tweens.remove(tween);
    }

    public function update(elapsed:Float):Void
    {
        var done:Array<ModTween> = null;
        for (tween in tweens.copy())
        {
            if (!tween.active)
                continue;
            tween.update(elapsed);
            if (tween.finished)
            {
                if (done == null)
                    done = [];
                done.push(tween);
            }
        }
        if (done != null)
        {
            for (tween in done)
            {
                tweens.remove(tween);
                if (tween.onComplete != null)
                    tween.onComplete(tween);
            }
        }
    }

    public function clear():Void
    {
        for (tween in tweens)
            tween.active = false;
        tweens = [];
    }

    public var length(get, never):Int;
    function get_length()
        return tweens.length;
}
