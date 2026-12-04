/*
 * FluxModChart: la variante "glow" de Modcharting Tools.
 *
 * Las clases que el fork de Glowsoony (https://github.com/Glowsoony/FNF-Modcharting-Tools) hace distinto: reverse que
 * refleja desde el centro, stealth/sudden/hidden/vanish/blink con brillo, etc. Se usan con setModchartingToolsVersion('glow').
 * Licencia Apache 2.0 (ver LICENSE-Apache-2.0.txt y NOTICE.md).
 * Cambios de FluxModChart: Conductor y PlayState de Psych Engine, TimeVector sin lime y las rutas de Psych para ArrowPath.
 */
package modcharting.variants.glow;

import flixel.tweens.FlxEase;
import flixel.math.FlxMath;
import flixel.FlxG;
import haxe.ds.List;
import modcharting.Modifier.Modifier;
import modcharting.Modifier.ModifierSubValue;
import modcharting.Modifier.TimeVector;
import modcharting.Modifier.EaseCurveModifier;
import modcharting.NotePositionData;
import modcharting.NoteMovement;
import modcharting.ModchartUtil;

class ReverseModifier extends Modifier
{
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        var screenCenter:Float = (FlxG.height/2) - (NoteMovement.arrowSizes[lane]/2);
        var differenceBetween:Float = noteData.y - screenCenter;
        noteData.y += (currentValue*2) * differenceBetween * -1;
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        strumMath(noteData, lane, pf);
    }
    // override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    // {
    //     var scrollSwitch = 520;
    //     if (instance != null)
    //         if (ModchartUtil.getDownscroll(instance))
    //             scrollSwitch *= -1;
    //     noteData.y += scrollSwitch * currentValue;
    // }
    // override function noteDistMath(noteDist:Float, lane:Int, curPos:Float, pf:Int)
    // {
    //     return noteDist * (1-(currentValue*2));
    // }
    // override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    // {
    //     noteMath(noteData, lane, 0, pf); //just reuse same thing
    // }
}

class SplitModifier extends Modifier
{
    override function setupInformation()
    {
        baseValue = 0.0;
        currentValue = 1.0;
        subValues.set('VarA', new ModifierSubValue(0.0));
        subValues.set('VarB', new ModifierSubValue(0.0));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        var screenCenter:Float = (FlxG.height/2) - (NoteMovement.arrowSizes[lane]/2);
        var differenceBetween:Float = noteData.y - screenCenter;
        var laneThing = lane % NoteMovement.keyCount;

        if (laneThing > 1)
            noteData.y += (subValues.get('VarA').value*2) * differenceBetween * -1;

        if (laneThing < 2)
            noteData.y += (subValues.get('VarB').value*2) * differenceBetween * -1;
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        strumMath(noteData, lane, pf);
    }
    // override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    // {
    //     var scrollSwitch = 520;
    //     if (instance != null)
    //         if (ModchartUtil.getDownscroll(instance))
    //             scrollSwitch *= -1;

    //     var laneThing = lane % NoteMovement.keyCount;

    //     if (laneThing > 1)
    //         noteData.y += scrollSwitch * subValues.get('VarA').value;

    //     if (laneThing < 2)
    //         noteData.y += scrollSwitch * subValues.get('VarB').value;
    // }
    // override function noteDistMath(noteDist:Float, lane:Int, curPos:Float, pf:Int)
    // {
    //     var laneThing = lane % NoteMovement.keyCount;

    //     if (laneThing > 1)
    //         return noteDist * (1-(subValues.get('VarA').value*2));

    //     if (laneThing < 2)
    //         return noteDist * (1-(subValues.get('VarB').value*2));

    //     return noteDist;
    // }
    // override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    // {
    //     noteMath(noteData, lane, 0, pf); //just reuse same thing
    // }
    override function reset()
    {
        super.reset();
        baseValue = 0.0;
        currentValue = 1.0;
    }
}

class CrossModifier extends Modifier
{
    override function setupInformation()
    {
        baseValue = 0.0;
        currentValue = 1.0;
        subValues.set('VarA', new ModifierSubValue(0.0));
        subValues.set('VarB', new ModifierSubValue(0.0));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        var screenCenter:Float = (FlxG.height/2) - (NoteMovement.arrowSizes[lane]/2);
        var differenceBetween:Float = noteData.y - screenCenter;
        var laneThing = lane % NoteMovement.keyCount;

        if (laneThing > 0 && laneThing < 3)
            noteData.y += (subValues.get('VarA').value*2) * differenceBetween * -1;

        if (laneThing == 0 || laneThing == 3)
            noteData.y += (subValues.get('VarB').value*2) * differenceBetween * -1;
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        strumMath(noteData, lane, pf);
    }
    // override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    // {
    //     var scrollSwitch = 520;
    //     if (instance != null)
    //         if (ModchartUtil.getDownscroll(instance))
    //             scrollSwitch *= -1;

    //     var laneThing = lane % NoteMovement.keyCount;

    //     if (laneThing > 0 && laneThing < 3)
    //         noteData.y += scrollSwitch * subValues.get('VarA').value;

    //     if (laneThing == 0 || laneThing == 3)
    //         noteData.y += scrollSwitch * subValues.get('VarB').value;
    // }
    // override function noteDistMath(noteDist:Float, lane:Int, curPos:Float, pf:Int)
    // {
    //     var laneThing = lane % NoteMovement.keyCount;

    //     if (laneThing > 0 && laneThing < 3)
    //         return noteDist * (1-(subValues.get('VarA').value*2));

    //     if (laneThing == 0 || laneThing == 3)
    //         return noteDist * (1-(subValues.get('VarB').value*2));

    //     return noteDist;
    // }
    // override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    // {
    //     noteMath(noteData, lane, 0, pf); //just reuse same thing
    // }
    override function reset()
    {
        super.reset();
        baseValue = 0.0;
        currentValue = 1.0;
    }
}

class AlternateModifier extends Modifier
{
    override function setupInformation()
    {
        baseValue = 0.0;
        currentValue = 1.0;
        subValues.set('VarA', new ModifierSubValue(0.0));
        subValues.set('VarB', new ModifierSubValue(0.0));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        var screenCenter:Float = (FlxG.height/2) - (NoteMovement.arrowSizes[lane]/2);
        var differenceBetween:Float = noteData.y - screenCenter;
        var laneThing = lane % NoteMovement.keyCount;

        if (lane%2 == 1)
            noteData.y += (subValues.get('VarA').value*2) * differenceBetween * -1;

        if (lane%2 == 0)
            noteData.y += (subValues.get('VarB').value*2) * differenceBetween * -1;
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        strumMath(noteData, lane, pf);
    }
    // override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    // {
    //     var scrollSwitch = 520;
    //     if (instance != null)
    //         if (ModchartUtil.getDownscroll(instance))
    //             scrollSwitch *= -1;
    //     if (lane%2 == 1)
    //         noteData.y += scrollSwitch * subValues.get('VarA').value;

    //     if (lane%2 == 0)
    //         noteData.y += scrollSwitch * subValues.get('VarB').value;
    // }
    // override function noteDistMath(noteDist:Float, lane:Int, curPos:Float, pf:Int)
    // {
    //     if (lane%2 == 1)
    //         return noteDist * (1-(subValues.get('VarA').value*2));

    //     if (lane%2 == 0)
    //         return noteDist * (1-(subValues.get('VarB').value*2));

    //     return noteDist;
    // }
    // override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    // {
    //     noteMath(noteData, lane, 0, pf); //just reuse same thing
    // }
    override function reset()
    {
        super.reset();
        baseValue = 0.0;
        currentValue = 1.0;
    }
}

class StealthModifier extends Modifier
{
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        var stealthGlow:Float = currentValue*2;
        noteData.stealthGlow += FlxMath.bound(stealthGlow, 0, 1); //clamp

        var substractAlpha:Float = currentValue-0.5;
        substractAlpha = FlxMath.bound(substractAlpha*2, 0, 1);
        noteData.alpha *= 1-substractAlpha;
    }
}

class SuddenModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('noglow', new ModifierSubValue(1.0)); //by default 1
        subValues.set('start', new ModifierSubValue(5.0));
        subValues.set('end', new ModifierSubValue(3.0));
        subValues.set('offset', new ModifierSubValue(0.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        var a:Float = FlxMath.remapToRange(curPos, (subValues.get('start').value*-100) + (subValues.get('offset').value*-100),
            (subValues.get('end').value*-100) + (subValues.get('offset').value*-100), 1, 0);
        a = FlxMath.bound(a, 0, 1);

        if (subValues.get('noglow').value >= 1.0)
        {
            noteData.alpha -= a*currentValue;
            return;
        }

        a *= currentValue;

        if (subValues.get('noglow').value < 0.5)
        {
            var stealthGlow:Float = a*2;
            noteData.stealthGlow += FlxMath.bound(stealthGlow, 0, 1); //clamp
        }

        var substractAlpha:Float = FlxMath.bound((a-0.5)*2, 0, 1);
        noteData.alpha -= substractAlpha;

        // var start = (subValues.get('start').value*-100) + (subValues.get('offset').value*-100);
        // var end = (subValues.get('end').value*-100) + (subValues.get('offset').value*-100);

        // if (curPos <= end && curPos >= start)
        // {
        //     var hmult = -(curPos-(subValues.get('offset').value*-100))/200;
        //     noteData.alpha *=(1-hmult)*currentValue;
        // }
        // else if (curPos < end)
        // {
        //     noteData.alpha *=(1-currentValue);
        // }
    }
}

class HiddenModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('noglow', new ModifierSubValue(1.0)); //by default 1
        subValues.set('start', new ModifierSubValue(5.0));
        subValues.set('end', new ModifierSubValue(3.0));
        subValues.set('offset', new ModifierSubValue(0.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        var a:Float = FlxMath.remapToRange(curPos, (subValues.get('start').value*-100) + (subValues.get('offset').value*-100),
            (subValues.get('end').value*-100) + (subValues.get('offset').value*-100), 0, 1);
        a = FlxMath.bound(a, 0, 1);

        if (subValues.get('noglow').value >= 1.0)
        {
            noteData.alpha -= a*currentValue;
            return;
        }

        a *= currentValue;

        if (subValues.get('noglow').value < 0.5)
        {
            var stealthGlow:Float = a*2;
            noteData.stealthGlow += FlxMath.bound(stealthGlow, 0, 1); //clamp
        }

        var substractAlpha:Float = FlxMath.bound((a-0.5)*2, 0, 1);
        noteData.alpha -= substractAlpha;


        // if (curPos > ((subValues.get('offset').value*-100)-100))
        // {
        //     var hmult = (curPos-(subValues.get('offset').value*-100))/200;
        //     noteData.alpha *=(1-hmult);
        // }
    }
}

class VanishModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('noglow', new ModifierSubValue(1.0)); //by default 1
        subValues.set('start', new ModifierSubValue(4.75));
        subValues.set('end', new ModifierSubValue(1.25));
        subValues.set('offset', new ModifierSubValue(0.0));
        subValues.set('size', new ModifierSubValue(1.95));

        // subValues.set('offsetIn', new ModifierSubValue(1.0));
        // subValues.set('offsetOut', new ModifierSubValue(0.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        var midPoint:Float = (subValues.get('start').value*-100) + (subValues.get('offset').value*-100);
        midPoint/=2;

        var sizeThingy:Float = (subValues.get('size').value*100)/2;

        var a:Float = FlxMath.remapToRange(curPos,
           ( subValues.get('start').value*-100) + (subValues.get('offset').value*-100),
            midPoint + sizeThingy + (subValues.get('offset').value*-100), 0, 1);

        a = FlxMath.bound(a, 0, 1);

        var b:Float = FlxMath.remapToRange(curPos,
            midPoint - sizeThingy + (subValues.get('offset').value*-100),
            (subValues.get('end').value*-100) + (subValues.get('offset').value*-100), 0, 1);

        b = FlxMath.bound(b, 0, 1);

        var result:Float = a - b;

        if (subValues.get('noglow').value >= 1.0)
        {
            noteData.alpha -= result*currentValue;
            return;
        }

        result *= currentValue;

        if (subValues.get('noglow').value < 0.5)
        {
            var stealthGlow:Float = result*2;
            noteData.stealthGlow += FlxMath.bound(stealthGlow, 0, 1); //clamp
        }

        var substractAlpha:Float = FlxMath.bound((result-0.5)*2, 0, 1);
        noteData.alpha -= substractAlpha;



        // if (curPos <= (subValues.get('offsetOut').value*-100) && curPos >= ((subValues.get('offsetOut').value*-100)-200))
        // {
        //     var hmult = -(curPos-(subValues.get('offsetOut').value*-100))/200;
        //     noteData.alpha *=(1-hmult)*currentValue;
        // }
        // else if (curPos > ((subValues.get('offsetIn').value*-100)-100))
        // {
        //     var hmult = (curPos-(subValues.get('offsetIn').value*-100))/200;
        //     noteData.alpha *=(1-hmult);
        // }
        // else if (curPos < ((subValues.get('offsetOut').value*-100)-100))
        // {
        //     noteData.alpha *=(1-currentValue);
        // }
    }
}

class BlinkModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('noglow', new ModifierSubValue(1.0)); //by default 1
        subValues.set('offset', new ModifierSubValue(0.0));

        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        var a:Float = FlxMath.fastSin((Modifier.beat + (subValues.get('offset').value*-100))*subValues.get('speed').value* Math.PI)*2;
        a = FlxMath.bound(a, 0, 1);

        if (subValues.get('noglow').value >= 1.0)
        {
            noteData.alpha -= a*currentValue;
            return;
        }

        a *= currentValue;

        if (subValues.get('noglow').value < 0.5)
        {
            var stealthGlow:Float = a*2;
            noteData.stealthGlow += FlxMath.bound(stealthGlow, 0, 1); //clamp
        }

        var substractAlpha:Float = FlxMath.bound((a-0.5)*2, 0, 1);
        noteData.alpha -= substractAlpha;

        // noteData.alpha *=(1-(currentValue*FlxMath.fastSin(((Conductor.songPosition*0.001)*(subValues.get('speed').value*10)))));
    }
}

class EaseCurveScaleModifier extends EaseCurveModifier
{
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.scaleX *= (easeFunc(curPos*0.01)*currentValue*0.2);
        noteData.scaleY *= (easeFunc(curPos*0.01)*currentValue*0.2);
    }
}

class ArrowPath extends Modifier {
    public var _path:List<TimeVector> = null;
    public var _pathDistance:Float = 0;

    override public function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int) {
        // FluxModChart: data/<canción>/customMods/path<N>.txt de Psych (en ese engine era data/songs/...)
        var path:String = 'customMods/path' + subValues.get('path').value + '.txt';
        if (ModchartUtil.readSongTextFile(path) != null){
            var newPosition = executePath(0, (curPos*0.45), lane, lane < 4 ? 0 : 1, new TimeVector(noteData.x, noteData.y, noteData.z, 0), path);
            noteData.x = newPosition.x;
            noteData.y = newPosition.y;
            noteData.z = newPosition.z;
        }
    }
    override function setupInformation()
    {
        subValues.set('x', new ModifierSubValue(0.0));
        subValues.set('y', new ModifierSubValue(0.0));
        subValues.set('path', new ModifierSubValue(0.0));
        currentValue = 1.0;
        baseValue = 0.0;
    }
    override function incomingAngleMath(lane:Int, curPos:Float, pf:Int)
    {
        return [subValues.get('x').value, subValues.get('y').value];
    }
    override function reset()
    {
        super.reset();
        currentValue = 1.0; //the code that stop the mod from running gets confused when it resets in the editor i guess??
        baseValue = 0.0;
    }
    public var firstPath:String = "";
    public function loadPath() {
        var filePath = ModchartUtil.readSongTextFile('customMods/path' + subValues.get('path').value + '.txt');
        if (filePath == null)
            return;

        firstPath = 'customMods/path' + subValues.get('path').value + '.txt';

        // trace(filePath);

        var path = new List<TimeVector>();
        var _g = 0;
        while (_g < filePath.length) {
            var line = filePath[_g];
            _g++;
            var coords = line.split(";");
            var vec = new TimeVector(Std.parseFloat(coords[0]), Std.parseFloat(coords[1]), Std.parseFloat(coords[2]), Std.parseFloat(coords[3]));
            vec.x *= 200;
            vec.y *= 200;
            vec.z *= 200;
            path.add(vec);
            // trace(coords);
        }
        _pathDistance = calculatePathDistances(path);
        _path = path;
    }

    public function calculatePathDistances(path:List<TimeVector>): Float {
        @:privateAccess
        var iterator_head = path.h;
        var val = iterator_head.item;
        iterator_head = iterator_head.next;
        var last = val;
        last.startDist = 0;
        var dist = 0.0;
        while (iterator_head != null) {
            var val = iterator_head.item;
            iterator_head = iterator_head.next;
            var current = val;
            var result = new TimeVector();
            result.x = current.x - last.x;
            result.y = current.y - last.y;
            result.z = current.z - last.z;
            var differential = result;
            dist += Math.sqrt(differential.x * differential.x + differential.y * differential.y + differential.z * differential.z);
            current.startDist = dist;
            last.next = current;
            last.endDist = current.startDist;
            last = current;
        }
        return dist;
    }

    public function getPointAlongPath(distance: Float): TimeVector {
        @:privateAccess
        var _g_head = this._path.h;
        while (_g_head != null) {
            var val = _g_head.item;
            _g_head = _g_head.next;
            var vec = val;
            var Min = vec.startDist;
            var Max = vec.endDist;
            // looks like a FlxMath function could be that
            if ((Min == 0 || distance >= Min) && (Max == 0 || distance <= Max) && vec.next != null) {
                var ratio = distance - vec.startDist;
                var _this = vec.next;
                var result = new TimeVector();
                result.x = _this.x - vec.x;
                result.y = _this.y - vec.y;
                result.z = _this.z - vec.z;
                var ratio1 = ratio / Math.sqrt(result.x * result.x + result.y * result.y + result.z * result.z);
                var vec2 = vec.next;
                var out1 = new TimeVector(vec.x, vec.y, vec.z, vec.w);
                var s = 1 - ratio1;
                out1.x *= s;
                out1.y *= s;
                out1.z *= s;
                var out2 = new TimeVector(vec2.x, vec2.y, vec2.z, vec2.w);
                out2.x *= ratio1;
                out2.y *= ratio1;
                out2.z *= ratio1;
                var result1 = new TimeVector();
                result1.x = out1.x + out2.x;
                result1.y = out1.y + out2.y;
                result1.z = out1.z + out2.z;
                return new TimeVector(result1.x, result1.y, result1.z, result1.w);
            }
        }
        return _path.first();
    }

    // var strumTimeDiff = Conductor.songPosition - note.strumTime;     -- saw this in the Groovin.js
    public function executePath(currentBeat, strumTimeDiff:Float, column, player, pos, fp:String): TimeVector {
        if (_path == null || (firstPath != fp && _path != null)) {
            loadPath();
        }
        var path = getPointAlongPath(strumTimeDiff / -1500.0 * _pathDistance);
        var a = new TimeVector(FlxG.width / 2, FlxG.height / 2 + 280, column % 4 * getOtherPercent("arrowshapeoffset", player) + pos.z);
        var result = new TimeVector();
        result.x = path.x + a.x;
        result.y = path.y + a.y;
        result.z = path.z + a.z;
        var vec2 = result;
        var lerp = getPercent(player);
        var out1 = new TimeVector(pos.x, pos.y, pos.z, pos.w);
        var s = 1 - lerp;
        out1.x *= s;
        out1.y *= s;
        out1.z *= s;
        var out2 = new TimeVector(vec2.x, vec2.y, vec2.z, vec2.w);
        out2.x *= lerp;
        out2.y *= lerp;
        out2.z *= lerp;
        var result = new TimeVector();
        result.x = out1.x + out2.x;
        result.y = out1.y + out2.y;
        result.z = out1.z + out2.z;
        return result;
    }

    public function getPercent(player: Int): Float {
        return 1;
    }

    public function getOtherPercent(modName: String, player: Int): Float {
        return 1;
    }
}
