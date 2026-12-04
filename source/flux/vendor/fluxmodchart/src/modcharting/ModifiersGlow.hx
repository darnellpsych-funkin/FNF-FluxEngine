/*
 * FluxModChart: los modificadores que solo tiene el fork de Glowsoony de Modcharting Tools.
 *
 * Copiados de https://github.com/Glowsoony/FNF-Modcharting-Tools (TheZoroForce240, EdwhakKB, Glowsoony y colaboradores).
 * Licencia Apache 2.0 (ver LICENSE-Apache-2.0.txt y NOTICE.md).
 * Cambios de FluxModChart: Conductor y PlayState de Psych Engine en lugar de los de su engine. Las cuentas no cambian.
 */
package modcharting;

import flixel.tweens.FlxEase;
import flixel.math.FlxMath;
import flixel.FlxG;
import modcharting.Modifier;

class DrunkScaleModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.scaleX *= (1+((currentValue*0.01) * (FlxMath.fastCos( ((Conductor.songPosition*0.001) + ((lane%NoteMovement.keyCount)*0.2) +
        (curPos*0.45)*(10/FlxG.height)) * (subValues.get('speed').value*0.2)) * Note.swagWidth*0.5)));

        noteData.scaleY *= (1+((currentValue*0.01) * (FlxMath.fastCos( ((Conductor.songPosition*0.001) + ((lane%NoteMovement.keyCount)*0.2) +
        (curPos*0.45)*(10/FlxG.height)) * (subValues.get('speed').value*0.2)) * Note.swagWidth*0.5)));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf); //just reuse same thing
    }
}

class DrunkScaleXModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.scaleX *= (1+((currentValue*0.01) * (FlxMath.fastCos( ((Conductor.songPosition*0.001) + ((lane%NoteMovement.keyCount)*0.2) +
        (curPos*0.45)*(10/FlxG.height)) * (subValues.get('speed').value*0.2)) * Note.swagWidth*0.5)));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf); //just reuse same thing
    }
}

class DrunkScaleYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.scaleY *= (1+((currentValue*0.01) * (FlxMath.fastCos( ((Conductor.songPosition*0.001) + ((lane%NoteMovement.keyCount)*0.2) +
        (curPos*0.45)*(10/FlxG.height)) * (subValues.get('speed').value*0.2)) * Note.swagWidth*0.5)));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf); //just reuse same thing
    }
}

class DrunkSkewModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.skewX += currentValue * (FlxMath.fastCos( ((Conductor.songPosition*0.001) + ((lane%NoteMovement.keyCount)*0.2) +
        (curPos*0.45)*(10/FlxG.height)) * (subValues.get('speed').value*0.2)) * Note.swagWidth*0.5);

        noteData.skewY += currentValue * (FlxMath.fastCos( ((Conductor.songPosition*0.001) + ((lane%NoteMovement.keyCount)*0.2) +
        (curPos*0.45)*(10/FlxG.height)) * (subValues.get('speed').value*0.2)) * Note.swagWidth*0.5);
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf); //just reuse same thing
    }
}

class DrunkSkewXModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.skewX += currentValue * (FlxMath.fastCos( ((Conductor.songPosition*0.001) + ((lane%NoteMovement.keyCount)*0.2) +
        (curPos*0.45)*(10/FlxG.height)) * (subValues.get('speed').value*0.2)) * Note.swagWidth*0.5);
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf); //just reuse same thing
    }
}

class DrunkSkewYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.skewY += currentValue * (FlxMath.fastCos( ((Conductor.songPosition*0.001) + ((lane%NoteMovement.keyCount)*0.2) +
        (curPos*0.45)*(10/FlxG.height)) * (subValues.get('speed').value*0.2)) * Note.swagWidth*0.5);
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf); //just reuse same thing
    }
}

class TipsyAngleModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.angle += currentValue * (FlxMath.fastCos((Conductor.songPosition*0.001 *(1.2) +
        (lane%NoteMovement.keyCount)*(2.0)) * (5) * subValues.get('speed').value*0.2 ) * Note.swagWidth*0.4);
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf); //just reuse same thing
    }
}

class TipsyScaleModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.scaleX *= (1+((currentValue*0.01) * (FlxMath.fastCos((Conductor.songPosition*0.001 *(1.2) +
        (lane%NoteMovement.keyCount)*(2.0)) * (5) * subValues.get('speed').value*0.2 ) * Note.swagWidth*0.4)));

        noteData.scaleY *= (1+((currentValue*0.01) * (FlxMath.fastCos((Conductor.songPosition*0.001 *(1.2) +
        (lane%NoteMovement.keyCount)*(2.0)) * (5) * subValues.get('speed').value*0.2 ) * Note.swagWidth*0.4)));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf); //just reuse same thing
    }
}

class TipsyScaleXModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.scaleX *= (1+((currentValue*0.01) * (FlxMath.fastCos((Conductor.songPosition*0.001 *(1.2) +
        (lane%NoteMovement.keyCount)*(2.0)) * (5) * subValues.get('speed').value*0.2 ) * Note.swagWidth*0.4)));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf); //just reuse same thing
    }
}

class TipsyScaleYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.scaleY *= (1+((currentValue*0.01) * (FlxMath.fastCos((Conductor.songPosition*0.001 *(1.2) +
        (lane%NoteMovement.keyCount)*(2.0)) * (5) * subValues.get('speed').value*0.2 ) * Note.swagWidth*0.4)));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf); //just reuse same thing
    }
}

class TipsySkewModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.skewX += currentValue * (FlxMath.fastCos((Conductor.songPosition*0.001 *(1.2) +
        (lane%NoteMovement.keyCount)*(2.0)) * (5) * subValues.get('speed').value*0.2 ) * Note.swagWidth*0.4);

        noteData.skewY += currentValue * (FlxMath.fastCos((Conductor.songPosition*0.001 *(1.2) +
        (lane%NoteMovement.keyCount)*(2.0)) * (5) * subValues.get('speed').value*0.2 ) * Note.swagWidth*0.4);
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf); //just reuse same thing
    }
}

class TipsySkewXModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.skewX += currentValue * (FlxMath.fastCos((Conductor.songPosition*0.001 *(1.2) +
        (lane%NoteMovement.keyCount)*(2.0)) * (5) * subValues.get('speed').value*0.2 ) * Note.swagWidth*0.4);
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf); //just reuse same thing
    }
}

class TipsySkewYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.skewY += currentValue * (FlxMath.fastCos((Conductor.songPosition*0.001 *(1.2) +
        (lane%NoteMovement.keyCount)*(2.0)) * (5) * subValues.get('speed').value*0.2 ) * Note.swagWidth*0.4);
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf); //just reuse same thing
    }
}

class BumpyXModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.x += currentValue * 40 * FlxMath.fastSin(curPos*0.01*subValues.get('speed').value);
    }
}

class BumpyYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.y += currentValue * 40 * FlxMath.fastSin(curPos*0.01*subValues.get('speed').value);
    }
}

class BumpyAngleModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.angle += currentValue * 40 * FlxMath.fastSin(curPos*0.01*subValues.get('speed').value);
    }
}

class BumpyScaleModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.scaleX *= (1+((currentValue*0.01) * 40 * FlxMath.fastSin(curPos*0.01*subValues.get('speed').value)));
        noteData.scaleY *= (1+((currentValue*0.01) * 40 * FlxMath.fastSin(curPos*0.01*subValues.get('speed').value)));
    }
}

class BumpyScaleXModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.scaleX *= (1+((currentValue*0.01) * 40 * FlxMath.fastSin(curPos*0.01*subValues.get('speed').value)));
    }
}

class BumpyScaleYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.scaleY *= (1+((currentValue*0.01) * 40 * FlxMath.fastSin(curPos*0.01*subValues.get('speed').value)));
    }
}

class BumpySkewModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.skewX += currentValue * 40 * FlxMath.fastSin(curPos*0.01*subValues.get('speed').value);
        noteData.skewY += currentValue * 40 * FlxMath.fastSin(curPos*0.01*subValues.get('speed').value);
    }
}

class BumpySkewXModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.skewX += currentValue * 40 * FlxMath.fastSin(curPos*0.01*subValues.get('speed').value);
    }
}

class BumpySkewYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.skewY += currentValue * 40 * FlxMath.fastSin(curPos*0.01*subValues.get('speed').value);
    }
}

class TanBumpyXModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.x += currentValue * 40 * Math.tan(curPos*0.01*subValues.get('speed').value);
    }
}

class TanBumpyYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.y += currentValue * 40 * Math.tan(curPos*0.01*subValues.get('speed').value);
    }
}

class TanBumpyModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.z += currentValue * 40 * Math.tan(curPos*0.01*subValues.get('speed').value);
    }
}

class TanBumpyAngleModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.angle += currentValue * 40 * Math.tan(curPos*0.01*subValues.get('speed').value);
    }
}

class TanBumpyScaleModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.scaleX *= (1+((currentValue*0.01) * 40 * Math.tan(curPos*0.01*subValues.get('speed').value)));
        noteData.scaleY *= (1+((currentValue*0.01) * 40 * Math.tan(curPos*0.01*subValues.get('speed').value)));
    }
}

class TanBumpyScaleXModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.scaleX *= (1+((currentValue*0.01) * 40 * Math.tan(curPos*0.01*subValues.get('speed').value)));
    }
}

class TanBumpyScaleYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.scaleY *= (1+((currentValue*0.01) * 40 * Math.tan(curPos*0.01*subValues.get('speed').value)));
    }
}

class TanBumpySkewModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.skewX += currentValue * 40 * Math.tan(curPos*0.01*subValues.get('speed').value);
        noteData.skewY += currentValue * 40 * Math.tan(curPos*0.01*subValues.get('speed').value);
    }
}

class TanBumpySkewXModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.skewX += currentValue * 40 * Math.tan(curPos*0.01*subValues.get('speed').value);
    }
}

class TanBumpySkewYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.skewY += currentValue * 40 * Math.tan(curPos*0.01*subValues.get('speed').value);
    }
}

class AlphaModifier extends Modifier
{
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.alpha *= 1-currentValue;
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf);
    }
}

class NoteAlphaModifier extends Modifier
{
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.alpha *= 1-currentValue;
    }
}

class TargetAlphaModifier extends Modifier
{
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteData.alpha *= 1-currentValue;
    }
}

class DarkModifier extends Modifier
{
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        var stealthGlow:Float = currentValue*2;
        noteData.stealthGlow += FlxMath.bound(stealthGlow, 0, 1); //clamp

        var substractAlpha:Float = currentValue-0.5;
        substractAlpha = FlxMath.bound(substractAlpha*2, 0, 1);
        noteData.alpha *= 1-substractAlpha;
    }
}

class StealthColorModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('r', new ModifierSubValue(255.0));
        subValues.set('g', new ModifierSubValue(255.0));
        subValues.set('b', new ModifierSubValue(255.0));
        currentValue = 1.0;
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        var red = subValues.get('r').value/255; //so i can get exact values instead of 0.7668676767676768
        var green = subValues.get('g').value/255;
        var blue = subValues.get('b').value/255;

        noteData.glowRed *= red;
        noteData.glowGreen *= green;
        noteData.glowBlue *= blue;
    }
    override public function reset(){
        super.reset();
        currentValue = 1.0;
    }
}

class DarkColorModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('r', new ModifierSubValue(255.0));
        subValues.set('g', new ModifierSubValue(255.0));
        subValues.set('b', new ModifierSubValue(255.0));
        currentValue = 1.0;
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        var red = subValues.get('r').value/255; //so i can get exact values instead of 0.7668676767676768
        var green = subValues.get('g').value/255;
        var blue = subValues.get('b').value/255;

        noteData.glowRed *= red;
        noteData.glowGreen *= green;
        noteData.glowBlue *= blue;
    }
    override public function reset(){
        super.reset();
        currentValue = 1.0;
    }
}

class SDColorModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('r', new ModifierSubValue(255.0));
        subValues.set('g', new ModifierSubValue(255.0));
        subValues.set('b', new ModifierSubValue(255.0));
        currentValue = 1.0;
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        var red = subValues.get('r').value/255; //so i can get exact values instead of 0.7668676767676768
        var green = subValues.get('g').value/255;
        var blue = subValues.get('b').value/255;

        noteData.glowRed *= red;
        noteData.glowGreen *= green;
        noteData.glowBlue *= blue;
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        strumMath(noteData, lane, pf);
    }
    override public function reset(){
        super.reset();
        currentValue = 1.0;
    }
}

class BeatAngleModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('mult', new ModifierSubValue(1.0));
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.angle += currentValue * BeatXModifier.getShift(noteData, lane, curPos, pf, subValues.get('speed').value, subValues.get('mult').value);
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf);
    }
}

class BeatScaleModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('mult', new ModifierSubValue(1.0));
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.scaleX *= (1+((currentValue*0.01) * BeatXModifier.getShift(noteData, lane, curPos, pf, subValues.get('speed').value, subValues.get('mult').value)));
        noteData.scaleY *= (1+((currentValue*0.01) * BeatXModifier.getShift(noteData, lane, curPos, pf, subValues.get('speed').value, subValues.get('mult').value)));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf);
    }
}

class BeatScaleXModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('mult', new ModifierSubValue(1.0));
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.scaleX *= (1+((currentValue*0.01) * BeatXModifier.getShift(noteData, lane, curPos, pf, subValues.get('speed').value, subValues.get('mult').value)));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf);
    }
}

class BeatScaleYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('mult', new ModifierSubValue(1.0));
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.scaleY *= (1+((currentValue*0.01) * BeatXModifier.getShift(noteData, lane, curPos, pf, subValues.get('speed').value, subValues.get('mult').value)));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf);
    }
}

class BeatSkewModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('mult', new ModifierSubValue(1.0));
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.skewX += currentValue * BeatXModifier.getShift(noteData, lane, curPos, pf, subValues.get('speed').value, subValues.get('mult').value);
        noteData.skewY += currentValue * BeatXModifier.getShift(noteData, lane, curPos, pf, subValues.get('speed').value, subValues.get('mult').value);
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf);
    }
}

class BeatSkewXModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('mult', new ModifierSubValue(1.0));
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.skewX += currentValue * BeatXModifier.getShift(noteData, lane, curPos, pf, subValues.get('speed').value, subValues.get('mult').value);
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf);
    }
}

class BeatSkewYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('mult', new ModifierSubValue(1.0));
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.skewY += currentValue * BeatXModifier.getShift(noteData, lane, curPos, pf, subValues.get('speed').value, subValues.get('mult').value);
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf);
    }
}

class BounceAngleModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.angle += currentValue * NoteMovement.arrowSizes[lane] * Math.abs(FlxMath.fastSin(curPos*0.005*subValues.get('speed').value));
    }
}

class BounceScaleModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.scaleX *= (1+((currentValue*0.01) * NoteMovement.arrowSizes[lane] * Math.abs(FlxMath.fastSin(curPos*0.005*subValues.get('speed').value))));
        noteData.scaleY *= (1+((currentValue*0.01) * NoteMovement.arrowSizes[lane] * Math.abs(FlxMath.fastSin(curPos*0.005*subValues.get('speed').value))));
    }
}

class BounceScaleXModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.scaleX *= (1+((currentValue*0.01) * NoteMovement.arrowSizes[lane] * Math.abs(FlxMath.fastSin(curPos*0.005*subValues.get('speed').value))));
    }
}

class BounceScaleYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.scaleY *= (1+((currentValue*0.01) * NoteMovement.arrowSizes[lane] * Math.abs(FlxMath.fastSin(curPos*0.005*subValues.get('speed').value))));
    }
}

class BounceSkewModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.skewX += currentValue * NoteMovement.arrowSizes[lane] * Math.abs(FlxMath.fastSin(curPos*0.005*subValues.get('speed').value));
        noteData.skewY += currentValue * NoteMovement.arrowSizes[lane] * Math.abs(FlxMath.fastSin(curPos*0.005*subValues.get('speed').value));
    }
}

class BounceSkewXModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.skewX += currentValue * NoteMovement.arrowSizes[lane] * Math.abs(FlxMath.fastSin(curPos*0.005*subValues.get('speed').value));
    }
}

class BounceSkewYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.skewY += currentValue * NoteMovement.arrowSizes[lane] * Math.abs(FlxMath.fastSin(curPos*0.005*subValues.get('speed').value));
    }
}

class EaseCurveScaleXModifier extends EaseCurveModifier
{
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.scaleX *= (easeFunc(curPos*0.01)*currentValue*0.2);
    }
}

class EaseCurveScaleYModifier extends EaseCurveModifier
{
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.scaleY *= (easeFunc(curPos*0.01)*currentValue*0.2);
    }
}

class EaseCurveSkewModifier extends EaseCurveModifier
{
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.skewX += (easeFunc(curPos*0.01)*currentValue*0.2);
        noteData.skewY += (easeFunc(curPos*0.01)*currentValue*0.2);
    }
}

class EaseCurveSkewXModifier extends EaseCurveModifier
{
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.skewX += (easeFunc(curPos*0.01)*currentValue*0.2);
    }
}

class EaseCurveSkewYModifier extends EaseCurveModifier
{
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.skewY += (easeFunc(curPos*0.01)*currentValue*0.2);
    }
}

class DrivenModifier extends Modifier
{
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        var scrollSpeed = renderer.getCorrectScrollSpeed();

        var scrollSwitch = 1;
        if (instance != null)
            if (ModchartUtil.getDownscroll(instance))
                scrollSwitch = -1;


        noteData.y += 0.45 *scrollSpeed * scrollSwitch * currentValue;
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf); //just reuse same thing
    }
}

class WaveScaleModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteData.scaleX *= 260*(1+((currentValue*0.01)*Math.sin(((Conductor.songPosition) * (subValues.get('speed').value)*0.0008)+(lane/4))*0.2));
        noteData.scaleY *= 260*(1+((currentValue*0.01)*Math.sin(((Conductor.songPosition) * (subValues.get('speed').value)*0.0008)+(lane/4))*0.2));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        strumMath(noteData,lane,pf);
    }
}

class WaveScaleXModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteData.scaleX *= 260*(1+((currentValue*0.01)*Math.sin(((Conductor.songPosition) * (subValues.get('speed').value)*0.0008)+(lane/4))*0.2));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        strumMath(noteData,lane,pf);
    }
}

class WaveScaleYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteData.scaleY *= 260*(1+((currentValue*0.01)*Math.sin(((Conductor.songPosition) * (subValues.get('speed').value)*0.0008)+(lane/4))*0.2));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        strumMath(noteData,lane,pf);
    }
}

class WaveSkewModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteData.skewX += 260*currentValue*Math.sin(((Conductor.songPosition) * (subValues.get('speed').value)*0.0008)+(lane/4))*0.2;
        noteData.skewY += 260*currentValue*Math.sin(((Conductor.songPosition) * (subValues.get('speed').value)*0.0008)+(lane/4))*0.2;
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        strumMath(noteData,lane,pf);
    }
}

class WaveSkewXModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteData.skewX += 260*currentValue*Math.sin(((Conductor.songPosition) * (subValues.get('speed').value)*0.0008)+(lane/4))*0.2;
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        strumMath(noteData,lane,pf);
    }
}

class WaveSkewYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteData.skewY += 260*currentValue*Math.sin(((Conductor.songPosition) * (subValues.get('speed').value)*0.0008)+(lane/4))*0.2;
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        strumMath(noteData,lane,pf);
    }
}

class EaseAngleModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.angle += currentValue * (FlxMath.fastCos( ((Conductor.songPosition*0.001) + ((lane%NoteMovement.keyCount)*0.2)
        *(10/FlxG.height)) * (subValues.get('speed').value*0.2)) * Note.swagWidth*0.5);
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf); //just reuse same thing
    }
}

class EaseScaleModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.scaleX *= (1+((currentValue*0.01) * (FlxMath.fastCos( ((Conductor.songPosition*0.001) + ((lane%NoteMovement.keyCount)*0.2)
        *(10/FlxG.height)) * (subValues.get('speed').value*0.2)) * Note.swagWidth*0.5)));
        noteData.scaleY *= (1+((currentValue*0.01) * (FlxMath.fastCos( ((Conductor.songPosition*0.001) + ((lane%NoteMovement.keyCount)*0.2)
        *(10/FlxG.height)) * (subValues.get('speed').value*0.2)) * Note.swagWidth*0.5)));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf); //just reuse same thing
    }
}

class EaseScaleXModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.scaleX *= (1+((currentValue*0.01) * (FlxMath.fastCos( ((Conductor.songPosition*0.001) + ((lane%NoteMovement.keyCount)*0.2)
        *(10/FlxG.height)) * (subValues.get('speed').value*0.2)) * Note.swagWidth*0.5)));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf); //just reuse same thing
    }
}

class EaseScaleYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.scaleY *= (1+((currentValue*0.01) * (FlxMath.fastCos( ((Conductor.songPosition*0.001) + ((lane%NoteMovement.keyCount)*0.2)
        *(10/FlxG.height)) * (subValues.get('speed').value*0.2)) * Note.swagWidth*0.5)));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf); //just reuse same thing
    }
}

class EaseSkewModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.skewX += currentValue * (FlxMath.fastCos( ((Conductor.songPosition*0.001) + ((lane%NoteMovement.keyCount)*0.2)
        *(10/FlxG.height)) * (subValues.get('speed').value*0.2)) * Note.swagWidth*0.5);

        noteData.skewY += currentValue * (FlxMath.fastCos( ((Conductor.songPosition*0.001) + ((lane%NoteMovement.keyCount)*0.2)
        *(10/FlxG.height)) * (subValues.get('speed').value*0.2)) * Note.swagWidth*0.5);
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf); //just reuse same thing
    }
}

class EaseSkewXModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.skewX += currentValue * (FlxMath.fastCos( ((Conductor.songPosition*0.001) + ((lane%NoteMovement.keyCount)*0.2)
        *(10/FlxG.height)) * (subValues.get('speed').value*0.2)) * Note.swagWidth*0.5);
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf); //just reuse same thing
    }
}

class EaseSkewYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.skewY += currentValue * (FlxMath.fastCos( ((Conductor.songPosition*0.001) + ((lane%NoteMovement.keyCount)*0.2)
        *(10/FlxG.height)) * (subValues.get('speed').value*0.2)) * Note.swagWidth*0.5);
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf); //just reuse same thing
    }
}

class TanDrunkScaleModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('period', new ModifierSubValue(1.0));
        subValues.set('offset', new ModifierSubValue(1.0));
        subValues.set('spacing', new ModifierSubValue(1.0));
        subValues.set('speed', new ModifierSubValue(1.0));
        subValues.set('size', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.scaleX *= (1+((currentValue*0.01) * (Math.tan( ((Conductor.songPosition*(0.001*subValues.get('period').value)) + ((lane%NoteMovement.keyCount)*0.2) +
        (curPos*(0.225*subValues.get('offset').value))*((subValues.get('spacing').value*10)/FlxG.height)) *
        (subValues.get('speed').value*0.2)) * Note.swagWidth*(0.5*subValues.get('size').value))));

        noteData.scaleY *= (1+((currentValue*0.01) * (Math.tan( ((Conductor.songPosition*(0.001*subValues.get('period').value)) + ((lane%NoteMovement.keyCount)*0.2) +
        (curPos*(0.225*subValues.get('offset').value))*((subValues.get('spacing').value*10)/FlxG.height)) *
        (subValues.get('speed').value*0.2)) * Note.swagWidth*(0.5*subValues.get('size').value))));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf); //just reuse same thing
    }
}

class TanDrunkScaleXModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('period', new ModifierSubValue(1.0));
        subValues.set('offset', new ModifierSubValue(1.0));
        subValues.set('spacing', new ModifierSubValue(1.0));
        subValues.set('speed', new ModifierSubValue(1.0));
        subValues.set('size', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.scaleX *= (1+((currentValue*0.01) * (Math.tan( ((Conductor.songPosition*(0.001*subValues.get('period').value)) + ((lane%NoteMovement.keyCount)*0.2) +
        (curPos*(0.225*subValues.get('offset').value))*((subValues.get('spacing').value*10)/FlxG.height)) *
        (subValues.get('speed').value*0.2)) * Note.swagWidth*(0.5*subValues.get('size').value))));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf); //just reuse same thing
    }
}

class TanDrunkScaleYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('period', new ModifierSubValue(1.0));
        subValues.set('offset', new ModifierSubValue(1.0));
        subValues.set('spacing', new ModifierSubValue(1.0));
        subValues.set('speed', new ModifierSubValue(1.0));
        subValues.set('size', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.scaleY *= (1+((currentValue*0.01) * (Math.tan( ((Conductor.songPosition*(0.001*subValues.get('period').value)) + ((lane%NoteMovement.keyCount)*0.2) +
        (curPos*(0.225*subValues.get('offset').value))*((subValues.get('spacing').value*10)/FlxG.height)) *
        (subValues.get('speed').value*0.2)) * Note.swagWidth*(0.5*subValues.get('size').value))));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf); //just reuse same thing
    }
}

class TanDrunkSkewModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('period', new ModifierSubValue(1.0));
        subValues.set('offset', new ModifierSubValue(1.0));
        subValues.set('spacing', new ModifierSubValue(1.0));
        subValues.set('speed', new ModifierSubValue(1.0));
        subValues.set('size', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.skewX += currentValue * (Math.tan( ((Conductor.songPosition*(0.001*subValues.get('period').value)) + ((lane%NoteMovement.keyCount)*0.2) +
        (curPos*(0.225*subValues.get('offset').value))*((subValues.get('spacing').value*10)/FlxG.height)) *
        (subValues.get('speed').value*0.2)) * Note.swagWidth*(0.5*subValues.get('size').value));

        noteData.skewY += currentValue * (Math.tan( ((Conductor.songPosition*(0.001*subValues.get('period').value)) + ((lane%NoteMovement.keyCount)*0.2) +
        (curPos*(0.225*subValues.get('offset').value))*((subValues.get('spacing').value*10)/FlxG.height)) *
        (subValues.get('speed').value*0.2)) * Note.swagWidth*(0.5*subValues.get('size').value));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf); //just reuse same thing
    }
}

class TanDrunkSkewXModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('period', new ModifierSubValue(1.0));
        subValues.set('offset', new ModifierSubValue(1.0));
        subValues.set('spacing', new ModifierSubValue(1.0));
        subValues.set('speed', new ModifierSubValue(1.0));
        subValues.set('size', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.skewX += currentValue * (Math.tan( ((Conductor.songPosition*(0.001*subValues.get('period').value)) + ((lane%NoteMovement.keyCount)*0.2) +
        (curPos*(0.225*subValues.get('offset').value))*((subValues.get('spacing').value*10)/FlxG.height)) *
        (subValues.get('speed').value*0.2)) * Note.swagWidth*(0.5*subValues.get('size').value));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf); //just reuse same thing
    }
}

class TanDrunkSkewYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('period', new ModifierSubValue(1.0));
        subValues.set('offset', new ModifierSubValue(1.0));
        subValues.set('spacing', new ModifierSubValue(1.0));
        subValues.set('speed', new ModifierSubValue(1.0));
        subValues.set('size', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.skewY += currentValue * (Math.tan( ((Conductor.songPosition*(0.001*subValues.get('period').value)) + ((lane%NoteMovement.keyCount)*0.2) +
        (curPos*(0.225*subValues.get('offset').value))*((subValues.get('spacing').value*10)/FlxG.height)) *
        (subValues.get('speed').value*0.2)) * Note.swagWidth*(0.5*subValues.get('size').value));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf); //just reuse same thing
    }
}

class TanWaveScaleModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteData.scaleX *= 260*(1+((currentValue*0.01)*Math.tan(((Conductor.songPosition) * (subValues.get('speed').value)*0.0008)+(lane/4))*0.2));
        noteData.scaleY *= 260*(1+((currentValue*0.01)*Math.tan(((Conductor.songPosition) * (subValues.get('speed').value)*0.0008)+(lane/4))*0.2));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        strumMath(noteData,lane,pf);
    }
}

class TanWaveScaleXModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteData.scaleX *= 260*(1+((currentValue*0.01)*Math.tan(((Conductor.songPosition) * (subValues.get('speed').value)*0.0008)+(lane/4))*0.2));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        strumMath(noteData,lane,pf);
    }
}

class TanWaveScaleYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteData.scaleY *= 260*(1+((currentValue*0.01)*Math.tan(((Conductor.songPosition) * (subValues.get('speed').value)*0.0008)+(lane/4))*0.2));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        strumMath(noteData,lane,pf);
    }
}

class TanWaveSkewModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteData.skewX += 260*currentValue*Math.tan(((Conductor.songPosition) * (subValues.get('speed').value)*0.0008)+(lane/4))*0.2;
        noteData.skewY += 260*currentValue*Math.tan(((Conductor.songPosition) * (subValues.get('speed').value)*0.0008)+(lane/4))*0.2;
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        strumMath(noteData,lane,pf);
    }
}

class TanWaveSkewXModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteData.skewX += 260*currentValue*Math.tan(((Conductor.songPosition) * (subValues.get('speed').value)*0.0008)+(lane/4))*0.2;
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        strumMath(noteData,lane,pf);
    }
}

class TanWaveSkewYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteData.skewY += 260*currentValue*Math.tan(((Conductor.songPosition) * (subValues.get('speed').value)*0.0008)+(lane/4))*0.2;
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        strumMath(noteData,lane,pf);
    }
}

class CosecantAngleModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('period', new ModifierSubValue(1.0));
        subValues.set('offset', new ModifierSubValue(1.0));
        subValues.set('spacing', new ModifierSubValue(1.0));
        subValues.set('speed', new ModifierSubValue(1.0));
        subValues.set('size', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.angle += currentValue * (CosecantXModifier.cosecant( ((Conductor.songPosition*(0.001*subValues.get('period').value)) + ((lane%NoteMovement.keyCount)*0.2) +
        (curPos*(0.225*subValues.get('offset').value))*((subValues.get('spacing').value*10)/FlxG.height)) *
        (subValues.get('speed').value*0.2)) * Note.swagWidth*(0.5*subValues.get('size').value));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf); //just reuse same thing
    }
}

class CosecantScaleModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('period', new ModifierSubValue(1.0));
        subValues.set('offset', new ModifierSubValue(1.0));
        subValues.set('spacing', new ModifierSubValue(1.0));
        subValues.set('speed', new ModifierSubValue(1.0));
        subValues.set('size', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.scaleX *= (1+((currentValue*0.01) * (CosecantXModifier.cosecant( ((Conductor.songPosition*(0.001*subValues.get('period').value)) + ((lane%NoteMovement.keyCount)*0.2) +
        (curPos*(0.225*subValues.get('offset').value))*((subValues.get('spacing').value*10)/FlxG.height)) *
        (subValues.get('speed').value*0.2)) * Note.swagWidth*(0.5*subValues.get('size').value))));

        noteData.scaleY *= (1+((currentValue*0.01) * (CosecantXModifier.cosecant( ((Conductor.songPosition*(0.001*subValues.get('period').value)) + ((lane%NoteMovement.keyCount)*0.2) +
        (curPos*(0.225*subValues.get('offset').value))*((subValues.get('spacing').value*10)/FlxG.height)) *
        (subValues.get('speed').value*0.2)) * Note.swagWidth*(0.5*subValues.get('size').value))));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf); //just reuse same thing
    }
}

class CosecantScaleXModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('period', new ModifierSubValue(1.0));
        subValues.set('offset', new ModifierSubValue(1.0));
        subValues.set('spacing', new ModifierSubValue(1.0));
        subValues.set('speed', new ModifierSubValue(1.0));
        subValues.set('size', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.scaleX *= (1+((currentValue*0.01) * (CosecantXModifier.cosecant( ((Conductor.songPosition*(0.001*subValues.get('period').value)) + ((lane%NoteMovement.keyCount)*0.2) +
        (curPos*(0.225*subValues.get('offset').value))*((subValues.get('spacing').value*10)/FlxG.height)) *
        (subValues.get('speed').value*0.2)) * Note.swagWidth*(0.5*subValues.get('size').value))));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf); //just reuse same thing
    }
}

class CosecantScaleYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('period', new ModifierSubValue(1.0));
        subValues.set('offset', new ModifierSubValue(1.0));
        subValues.set('spacing', new ModifierSubValue(1.0));
        subValues.set('speed', new ModifierSubValue(1.0));
        subValues.set('size', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.scaleY *= (1+((currentValue*0.01) * (CosecantXModifier.cosecant( ((Conductor.songPosition*(0.001*subValues.get('period').value)) + ((lane%NoteMovement.keyCount)*0.2) +
        (curPos*(0.225*subValues.get('offset').value))*((subValues.get('spacing').value*10)/FlxG.height)) *
        (subValues.get('speed').value*0.2)) * Note.swagWidth*(0.5*subValues.get('size').value))));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf); //just reuse same thing
    }
}

class CosecantSkewModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('period', new ModifierSubValue(1.0));
        subValues.set('offset', new ModifierSubValue(1.0));
        subValues.set('spacing', new ModifierSubValue(1.0));
        subValues.set('speed', new ModifierSubValue(1.0));
        subValues.set('size', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.skewX += currentValue * (CosecantXModifier.cosecant( ((Conductor.songPosition*(0.001*subValues.get('period').value)) + ((lane%NoteMovement.keyCount)*0.2) +
        (curPos*(0.225*subValues.get('offset').value))*((subValues.get('spacing').value*10)/FlxG.height)) *
        (subValues.get('speed').value*0.2)) * Note.swagWidth*(0.5*subValues.get('size').value));

        noteData.skewY += currentValue * (CosecantXModifier.cosecant( ((Conductor.songPosition*(0.001*subValues.get('period').value)) + ((lane%NoteMovement.keyCount)*0.2) +
        (curPos*(0.225*subValues.get('offset').value))*((subValues.get('spacing').value*10)/FlxG.height)) *
        (subValues.get('speed').value*0.2)) * Note.swagWidth*(0.5*subValues.get('size').value));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf); //just reuse same thing
    }
}

class CosecantSkewXModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('period', new ModifierSubValue(1.0));
        subValues.set('offset', new ModifierSubValue(1.0));
        subValues.set('spacing', new ModifierSubValue(1.0));
        subValues.set('speed', new ModifierSubValue(1.0));
        subValues.set('size', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.skewX += currentValue * (CosecantXModifier.cosecant( ((Conductor.songPosition*(0.001*subValues.get('period').value)) + ((lane%NoteMovement.keyCount)*0.2) +
        (curPos*(0.225*subValues.get('offset').value))*((subValues.get('spacing').value*10)/FlxG.height)) *
        (subValues.get('speed').value*0.2)) * Note.swagWidth*(0.5*subValues.get('size').value));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf); //just reuse same thing
    }
}

class CosecantSkewYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('period', new ModifierSubValue(1.0));
        subValues.set('offset', new ModifierSubValue(1.0));
        subValues.set('spacing', new ModifierSubValue(1.0));
        subValues.set('speed', new ModifierSubValue(1.0));
        subValues.set('size', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.skewY += currentValue * (CosecantXModifier.cosecant( ((Conductor.songPosition*(0.001*subValues.get('period').value)) + ((lane%NoteMovement.keyCount)*0.2) +
        (curPos*(0.225*subValues.get('offset').value))*((subValues.get('spacing').value*10)/FlxG.height)) *
        (subValues.get('speed').value*0.2)) * Note.swagWidth*(0.5*subValues.get('size').value));
    }
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        noteMath(noteData, lane, 0, pf); //just reuse same thing
    }
}

class TornadoModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {

        // thank you 4mbr0s3 & andromeda for the modifier lol -- LETS GOOOO FINALLY I FIGURED IT OUT
        var playerColumn = lane % NoteMovement.keyCount;
        var columnPhaseShift = playerColumn * Math.PI / 3;
        var phaseShift = (curPos / 135 ) * subValues.get('speed').value * 0.2;
        var returnReceptorToZeroOffsetX = (-Math.cos(-columnPhaseShift) + 1) / 2 * Note.swagWidth * 3;
        var offsetX = (-Math.cos((phaseShift - columnPhaseShift)) + 1) / 2 * Note.swagWidth * 3 - returnReceptorToZeroOffsetX;

        noteData.x += offsetX * currentValue;
    }
}

class TornadoYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {

        // thank you 4mbr0s3 & andromeda for the modifier lol -- LETS GOOOO FINALLY I FIGURED IT OUT
        var playerColumn = lane % NoteMovement.keyCount;
        var columnPhaseShift = playerColumn * Math.PI / 3;
        var phaseShift = (curPos / 135 ) * subValues.get('speed').value * 0.2;
        var returnReceptorToZeroOffsetY = (-Math.cos(-columnPhaseShift) + 1) / 2 * Note.swagWidth * 3;
        var offsetY = (-Math.cos((phaseShift - columnPhaseShift)) + 1) / 2 * Note.swagWidth * 3 - returnReceptorToZeroOffsetY;

        noteData.y += offsetY * currentValue;
    }
}

class TornadoZModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {

        // thank you 4mbr0s3 & andromeda for the modifier lol -- LETS GOOOO FINALLY I FIGURED IT OUT
        var playerColumn = lane % NoteMovement.keyCount;
        var columnPhaseShift = playerColumn * Math.PI / 3;
        var phaseShift = (curPos / 135 ) * subValues.get('speed').value * 0.2;
        var returnReceptorToZeroOffsetZ = (-Math.cos(-columnPhaseShift) + 1) / 2 * Note.swagWidth * 3;
        var offsetZ = (-Math.cos((phaseShift - columnPhaseShift)) + 1) / 2 * Note.swagWidth * 3 - returnReceptorToZeroOffsetZ;

        noteData.z += offsetZ * currentValue;
    }
}

class TornadoAngleModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {

        // thank you 4mbr0s3 & andromeda for the modifier lol -- LETS GOOOO FINALLY I FIGURED IT OUT
        var playerColumn = lane % NoteMovement.keyCount;
        var columnPhaseShift = playerColumn * Math.PI / 3;
        var phaseShift = (curPos / 135 ) * subValues.get('speed').value * 0.2;
        var returnReceptorToZeroOffsetZ = (-Math.cos(-columnPhaseShift) + 1) / 2 * Note.swagWidth * 3;
        var offsetAngle = (-Math.cos((phaseShift - columnPhaseShift)) + 1) / 2 * Note.swagWidth * 3 - returnReceptorToZeroOffsetZ;

        noteData.angle += offsetAngle * currentValue;
    }
}

class TornadoScaleModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {

        // thank you 4mbr0s3 & andromeda for the modifier lol -- LETS GOOOO FINALLY I FIGURED IT OUT
        var playerColumn = lane % NoteMovement.keyCount;
        var columnPhaseShift = playerColumn * Math.PI / 3;
        var phaseShift = (curPos / 135 ) * subValues.get('speed').value * 0.2;
        var returnReceptorToZeroOffsetZ = (-Math.cos(-columnPhaseShift) + 1) / 2 * Note.swagWidth * 3;
        var offsetScale = (-Math.cos((phaseShift - columnPhaseShift)) + 1) / 2 * Note.swagWidth * 3 - returnReceptorToZeroOffsetZ;

        noteData.scaleX *= (1+((currentValue*0.01)*offsetScale));
        noteData.scaleY *= (1+((currentValue*0.01)*offsetScale));
    }
}

class TornadoScaleXModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {

        // thank you 4mbr0s3 & andromeda for the modifier lol -- LETS GOOOO FINALLY I FIGURED IT OUT
        var playerColumn = lane % NoteMovement.keyCount;
        var columnPhaseShift = playerColumn * Math.PI / 3;
        var phaseShift = (curPos / 135 ) * subValues.get('speed').value * 0.2;
        var returnReceptorToZeroOffsetZ = (-Math.cos(-columnPhaseShift) + 1) / 2 * Note.swagWidth * 3;
        var offsetScale = (-Math.cos((phaseShift - columnPhaseShift)) + 1) / 2 * Note.swagWidth * 3 - returnReceptorToZeroOffsetZ;

        noteData.scaleX *= (1+((currentValue*0.01)*offsetScale));
    }
}

class TornadoScaleYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {

        // thank you 4mbr0s3 & andromeda for the modifier lol -- LETS GOOOO FINALLY I FIGURED IT OUT
        var playerColumn = lane % NoteMovement.keyCount;
        var columnPhaseShift = playerColumn * Math.PI / 3;
        var phaseShift = (curPos / 135 ) * subValues.get('speed').value * 0.2;
        var returnReceptorToZeroOffsetZ = (-Math.cos(-columnPhaseShift) + 1) / 2 * Note.swagWidth * 3;
        var offsetScale = (-Math.cos((phaseShift - columnPhaseShift)) + 1) / 2 * Note.swagWidth * 3 - returnReceptorToZeroOffsetZ;

        noteData.scaleY *= (1+((currentValue*0.01)*offsetScale));
    }
}

class TornadoSkewModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {

        // thank you 4mbr0s3 & andromeda for the modifier lol -- LETS GOOOO FINALLY I FIGURED IT OUT
        var playerColumn = lane % NoteMovement.keyCount;
        var columnPhaseShift = playerColumn * Math.PI / 3;
        var phaseShift = (curPos / 135 ) * subValues.get('speed').value * 0.2;
        var returnReceptorToZeroOffsetZ = (-Math.cos(-columnPhaseShift) + 1) / 2 * Note.swagWidth * 3;
        var offsetSkew = (-Math.cos((phaseShift - columnPhaseShift)) + 1) / 2 * Note.swagWidth * 3 - returnReceptorToZeroOffsetZ;

        noteData.skewX += offsetSkew * currentValue;
        noteData.skewY += offsetSkew * currentValue;
    }
}

class TornadoSkewXModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {

        // thank you 4mbr0s3 & andromeda for the modifier lol -- LETS GOOOO FINALLY I FIGURED IT OUT
        var playerColumn = lane % NoteMovement.keyCount;
        var columnPhaseShift = playerColumn * Math.PI / 3;
        var phaseShift = (curPos / 135 ) * subValues.get('speed').value * 0.2;
        var returnReceptorToZeroOffsetZ = (-Math.cos(-columnPhaseShift) + 1) / 2 * Note.swagWidth * 3;
        var offsetSkew = (-Math.cos((phaseShift - columnPhaseShift)) + 1) / 2 * Note.swagWidth * 3 - returnReceptorToZeroOffsetZ;

        noteData.skewX += offsetSkew * currentValue;
    }
}

class TornadoSkewYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {

        // thank you 4mbr0s3 & andromeda for the modifier lol -- LETS GOOOO FINALLY I FIGURED IT OUT
        var playerColumn = lane % NoteMovement.keyCount;
        var columnPhaseShift = playerColumn * Math.PI / 3;
        var phaseShift = (curPos / 135 ) * subValues.get('speed').value * 0.2;
        var returnReceptorToZeroOffsetZ = (-Math.cos(-columnPhaseShift) + 1) / 2 * Note.swagWidth * 3;
        var offsetSkew = (-Math.cos((phaseShift - columnPhaseShift)) + 1) / 2 * Note.swagWidth * 3 - returnReceptorToZeroOffsetZ;

        noteData.skewY += offsetSkew * currentValue;
    }
}

class TanTornadoModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {

        // thank you 4mbr0s3 & andromeda for the modifier lol -- LETS GOOOO FINALLY I FIGURED IT OUT
        var playerColumn = lane % NoteMovement.keyCount;
        var columnPhaseShift = playerColumn * Math.PI / 3;
        var phaseShift = (curPos / 135 ) * subValues.get('speed').value * 0.2;
        var returnReceptorToZeroOffsetZ = (-Math.tan(-columnPhaseShift) + 1) / 2 * Note.swagWidth * 3;
        var offsetX = (-Math.tan((phaseShift - columnPhaseShift)) + 1) / 2 * Note.swagWidth * 3 - returnReceptorToZeroOffsetZ;

        noteData.x += offsetX * currentValue;
    }
}

class TanTornadoYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {

        // thank you 4mbr0s3 & andromeda for the modifier lol -- LETS GOOOO FINALLY I FIGURED IT OUT
        var playerColumn = lane % NoteMovement.keyCount;
        var columnPhaseShift = playerColumn * Math.PI / 3;
        var phaseShift = (curPos / 135 ) * subValues.get('speed').value * 0.2;
        var returnReceptorToZeroOffsetZ = (-Math.tan(-columnPhaseShift) + 1) / 2 * Note.swagWidth * 3;
        var offsetY = (-Math.tan((phaseShift - columnPhaseShift)) + 1) / 2 * Note.swagWidth * 3 - returnReceptorToZeroOffsetZ;

        noteData.y += offsetY * currentValue;
    }
}

class TanTornadoZModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {

        // thank you 4mbr0s3 & andromeda for the modifier lol -- LETS GOOOO FINALLY I FIGURED IT OUT
        var playerColumn = lane % NoteMovement.keyCount;
        var columnPhaseShift = playerColumn * Math.PI / 3;
        var phaseShift = (curPos / 135 ) * subValues.get('speed').value * 0.2;
        var returnReceptorToZeroOffsetZ = (-Math.tan(-columnPhaseShift) + 1) / 2 * Note.swagWidth * 3;
        var offsetZ = (-Math.tan((phaseShift - columnPhaseShift)) + 1) / 2 * Note.swagWidth * 3 - returnReceptorToZeroOffsetZ;

        noteData.z += offsetZ * currentValue;
    }
}

class TanTornadoAngleModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {

        // thank you 4mbr0s3 & andromeda for the modifier lol -- LETS GOOOO FINALLY I FIGURED IT OUT
        var playerColumn = lane % NoteMovement.keyCount;
        var columnPhaseShift = playerColumn * Math.PI / 3;
        var phaseShift = (curPos / 135 ) * subValues.get('speed').value * 0.2;
        var returnReceptorToZeroOffsetZ = (-Math.tan(-columnPhaseShift) + 1) / 2 * Note.swagWidth * 3;
        var offsetAngle = (-Math.tan((phaseShift - columnPhaseShift)) + 1) / 2 * Note.swagWidth * 3 - returnReceptorToZeroOffsetZ;

        noteData.angle += offsetAngle * currentValue;
    }
}

class TanTornadoScaleModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {

        // thank you 4mbr0s3 & andromeda for the modifier lol -- LETS GOOOO FINALLY I FIGURED IT OUT
        var playerColumn = lane % NoteMovement.keyCount;
        var columnPhaseShift = playerColumn * Math.PI / 3;
        var phaseShift = (curPos / 135 ) * subValues.get('speed').value * 0.2;
        var returnReceptorToZeroOffsetZ = (-Math.tan(-columnPhaseShift) + 1) / 2 * Note.swagWidth * 3;
        var offsetScale = (-Math.tan((phaseShift - columnPhaseShift)) + 1) / 2 * Note.swagWidth * 3 - returnReceptorToZeroOffsetZ;

        noteData.scaleX *= (1+((currentValue*0.01)*offsetScale));
        noteData.scaleY *= (1+((currentValue*0.01)*offsetScale));
    }
}

class TanTornadoScaleXModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {

        // thank you 4mbr0s3 & andromeda for the modifier lol -- LETS GOOOO FINALLY I FIGURED IT OUT
        var playerColumn = lane % NoteMovement.keyCount;
        var columnPhaseShift = playerColumn * Math.PI / 3;
        var phaseShift = (curPos / 135 ) * subValues.get('speed').value * 0.2;
        var returnReceptorToZeroOffsetZ = (-Math.tan(-columnPhaseShift) + 1) / 2 * Note.swagWidth * 3;
        var offsetScale = (-Math.tan((phaseShift - columnPhaseShift)) + 1) / 2 * Note.swagWidth * 3 - returnReceptorToZeroOffsetZ;

        noteData.scaleX *= (1+((currentValue*0.01)*offsetScale));
    }
}

class TanTornadoScaleYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {

        // thank you 4mbr0s3 & andromeda for the modifier lol -- LETS GOOOO FINALLY I FIGURED IT OUT
        var playerColumn = lane % NoteMovement.keyCount;
        var columnPhaseShift = playerColumn * Math.PI / 3;
        var phaseShift = (curPos / 135 ) * subValues.get('speed').value * 0.2;
        var returnReceptorToZeroOffsetZ = (-Math.tan(-columnPhaseShift) + 1) / 2 * Note.swagWidth * 3;
        var offsetScale = (-Math.tan((phaseShift - columnPhaseShift)) + 1) / 2 * Note.swagWidth * 3 - returnReceptorToZeroOffsetZ;

        noteData.scaleY *= (1+((currentValue*0.01)*offsetScale));
    }
}

class TanTornadoSkewModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {

        // thank you 4mbr0s3 & andromeda for the modifier lol -- LETS GOOOO FINALLY I FIGURED IT OUT
        var playerColumn = lane % NoteMovement.keyCount;
        var columnPhaseShift = playerColumn * Math.PI / 3;
        var phaseShift = (curPos / 135 ) * subValues.get('speed').value * 0.2;
        var returnReceptorToZeroOffsetZ = (-Math.tan(-columnPhaseShift) + 1) / 2 * Note.swagWidth * 3;
        var offsetSkew = (-Math.tan((phaseShift - columnPhaseShift)) + 1) / 2 * Note.swagWidth * 3 - returnReceptorToZeroOffsetZ;

        noteData.skewX += offsetSkew * currentValue;
        noteData.skewY += offsetSkew * currentValue;
    }
}

class TanTornadoSkewXModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {

        // thank you 4mbr0s3 & andromeda for the modifier lol -- LETS GOOOO FINALLY I FIGURED IT OUT
        var playerColumn = lane % NoteMovement.keyCount;
        var columnPhaseShift = playerColumn * Math.PI / 3;
        var phaseShift = (curPos / 135 ) * subValues.get('speed').value * 0.2;
        var returnReceptorToZeroOffsetZ = (-Math.tan(-columnPhaseShift) + 1) / 2 * Note.swagWidth * 3;
        var offsetSkew = (-Math.tan((phaseShift - columnPhaseShift)) + 1) / 2 * Note.swagWidth * 3 - returnReceptorToZeroOffsetZ;

        noteData.skewX += offsetSkew * currentValue;
    }
}

class TanTornadoSkewYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('speed', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {

        // thank you 4mbr0s3 & andromeda for the modifier lol -- LETS GOOOO FINALLY I FIGURED IT OUT
        var playerColumn = lane % NoteMovement.keyCount;
        var columnPhaseShift = playerColumn * Math.PI / 3;
        var phaseShift = (curPos / 135 ) * subValues.get('speed').value * 0.2;
        var returnReceptorToZeroOffsetZ = (-Math.tan(-columnPhaseShift) + 1) / 2 * Note.swagWidth * 3;
        var offsetSkew = (-Math.tan((phaseShift - columnPhaseShift)) + 1) / 2 * Note.swagWidth * 3 - returnReceptorToZeroOffsetZ;

        noteData.skewY += offsetSkew * currentValue;
    }
}

class ParalysisModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('amplitude', new ModifierSubValue(1.0));
    }
    override function curPosMath(lane:Int, curPos:Float, pf:Int)
    {
        var beat = (Conductor.songPosition/Conductor.crochet/2);
        var fixedperiod = (Math.floor(beat)*Conductor.crochet*2);
        var strumTime = (Conductor.songPosition - (curPos / PlayState.SONG.speed));
        return ((fixedperiod - strumTime)*PlayState.SONG.speed/4)*subValues.get('amplitude').value;
    }
}

class ZigZagXModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('mult', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        var mult:Float = NoteMovement.arrowSizes[lane] * subValues.get('mult').value;
        var mm:Float = mult * 2;
        var ppp:Float = Math.abs(curPos*0.45) + (mult/2);
        var funny:Float = (ppp + mult) % mm;
        var result:Float = funny - mult;

        if (ppp % mm * 2 >= mm) result *= -1;
        result -= mult/2;

        noteData.x += result*currentValue;
    }
}

class ZigZagYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('mult', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        var mult:Float = NoteMovement.arrowSizes[lane] * subValues.get('mult').value;
        var mm:Float = mult * 2;
        var ppp:Float = Math.abs(curPos*0.45) + (mult/2);
        var funny:Float = (ppp + mult) % mm;
        var result:Float = funny - mult;

        if (ppp % mm * 2 >= mm) result *= -1;
        result -= mult/2;

        noteData.y += result*currentValue;
    }
}

class ZigZagZModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('mult', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        var mult:Float = NoteMovement.arrowSizes[lane] * subValues.get('mult').value;
        var mm:Float = mult * 2;
        var ppp:Float = Math.abs(curPos*0.45) + (mult/2);
        var funny:Float = (ppp + mult) % mm;
        var result:Float = funny - mult;

        if (ppp % mm * 2 >= mm) result *= -1;
        result -= mult/2;

        noteData.z += result*currentValue;
    }
}

class ZigZagAngleModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('mult', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        var mult:Float = NoteMovement.arrowSizes[lane] * subValues.get('mult').value;
        var mm:Float = mult * 2;
        var ppp:Float = Math.abs(curPos*0.45) + (mult/2);
        var funny:Float = (ppp + mult) % mm;
        var result:Float = funny - mult;

        if (ppp % mm * 2 >= mm) result *= -1;
        result -= mult/2;

        noteData.angle += result*currentValue;
    }
}

class ZigZagScaleModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('mult', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        var mult:Float = NoteMovement.arrowSizes[lane] * subValues.get('mult').value;
        var mm:Float = mult * 2;
        var ppp:Float = Math.abs(curPos*0.45) + (mult/2);
        var funny:Float = (ppp + mult) % mm;
        var result:Float = funny - mult;

        if (ppp % mm * 2 >= mm) result *= -1;
        result -= mult/2;

        noteData.scaleX *= (1+(result*(currentValue*0.01)));
        noteData.scaleY *= (1+(result*(currentValue*0.01)));
    }
}

class ZigZagScaleXModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('mult', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        var mult:Float = NoteMovement.arrowSizes[lane] * subValues.get('mult').value;
        var mm:Float = mult * 2;
        var ppp:Float = Math.abs(curPos*0.45) + (mult/2);
        var funny:Float = (ppp + mult) % mm;
        var result:Float = funny - mult;

        if (ppp % mm * 2 >= mm) result *= -1;
        result -= mult/2;

        noteData.scaleX *= (1+(result*(currentValue*0.01)));
    }
}

class ZigZagScaleYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('mult', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        var mult:Float = NoteMovement.arrowSizes[lane] * subValues.get('mult').value;
        var mm:Float = mult * 2;
        var ppp:Float = Math.abs(curPos*0.45) + (mult/2);
        var funny:Float = (ppp + mult) % mm;
        var result:Float = funny - mult;

        if (ppp % mm * 2 >= mm) result *= -1;
        result -= mult/2;

        noteData.scaleY *= (1+(result*(currentValue*0.01)));
    }
}

class ZigZagSkewModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('mult', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        var mult:Float = NoteMovement.arrowSizes[lane] * subValues.get('mult').value;
        var mm:Float = mult * 2;
        var ppp:Float = Math.abs(curPos*0.45) + (mult/2);
        var funny:Float = (ppp + mult) % mm;
        var result:Float = funny - mult;

        if (ppp % mm * 2 >= mm) result *= -1;
        result -= mult/2;

        noteData.skewX += result*currentValue;
        noteData.skewY += result*currentValue;
    }
}

class ZigZagSkewXModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('mult', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        var mult:Float = NoteMovement.arrowSizes[lane] * subValues.get('mult').value;
        var mm:Float = mult * 2;
        var ppp:Float = Math.abs(curPos*0.45) + (mult/2);
        var funny:Float = (ppp + mult) % mm;
        var result:Float = funny - mult;

        if (ppp % mm * 2 >= mm) result *= -1;
        result -= mult/2;

        noteData.skewX += result*currentValue;
    }
}

class ZigZagSkewYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('mult', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        var mult:Float = NoteMovement.arrowSizes[lane] * subValues.get('mult').value;
        var mm:Float = mult * 2;
        var ppp:Float = Math.abs(curPos*0.45) + (mult/2);
        var funny:Float = (ppp + mult) % mm;
        var result:Float = funny - mult;

        if (ppp % mm * 2 >= mm) result *= -1;
        result -= mult/2;

        noteData.skewY += result*currentValue;
    }
}

class SawToothXModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('mult', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        var mult:Float = NoteMovement.arrowSizes[lane] * subValues.get('mult').value;
        noteData.x += ((curPos*0.45) % mult/2) * currentValue;
    }
}

class SawToothYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('mult', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        var mult:Float = NoteMovement.arrowSizes[lane] * subValues.get('mult').value;
        noteData.y += ((curPos*0.45) % mult/2) * currentValue;
    }
}

class SawToothZModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('mult', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        var mult:Float = NoteMovement.arrowSizes[lane] * subValues.get('mult').value;
        noteData.z += ((curPos*0.45) % mult/2) * currentValue;
    }
}

class SawToothAngleModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('mult', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        var mult:Float = NoteMovement.arrowSizes[lane] * subValues.get('mult').value;
        noteData.angle += ((curPos*0.45) % mult/2) * currentValue;
    }
}

class SawToothScaleModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('mult', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        var mult:Float = NoteMovement.arrowSizes[lane] * subValues.get('mult').value;
        noteData.scaleX *= (1+(((curPos*0.45) % mult/2) * (currentValue*0.01)));
        noteData.scaleY *= (1+(((curPos*0.45) % mult/2) * (currentValue*0.01)));
    }
}

class SawToothScaleXModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('mult', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        var mult:Float = NoteMovement.arrowSizes[lane] * subValues.get('mult').value;
        noteData.scaleX *= (1+(((curPos*0.45) % mult/2) * (currentValue*0.01)));
    }
}

class SawToothScaleYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('mult', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        var mult:Float = NoteMovement.arrowSizes[lane] * subValues.get('mult').value;
        noteData.scaleY *= (1+(((curPos*0.45) % mult/2) * (currentValue*0.01)));
    }
}

class SawToothSkewModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('mult', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        var mult:Float = NoteMovement.arrowSizes[lane] * subValues.get('mult').value;
        noteData.skewX += ((curPos*0.45) % mult/2) * currentValue;
        noteData.skewY += ((curPos*0.45) % mult/2) * currentValue;
    }
}

class SawToothSkewXModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('mult', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        var mult:Float = NoteMovement.arrowSizes[lane] * subValues.get('mult').value;
        noteData.skewX += ((curPos*0.45) % mult/2) * currentValue;
    }
}

class SawToothSkewYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('mult', new ModifierSubValue(1.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        var mult:Float = NoteMovement.arrowSizes[lane] * subValues.get('mult').value;
        noteData.skewY += ((curPos*0.45) % mult/2) * currentValue;
    }
}

class SquareXModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('mult', new ModifierSubValue(1.0));
        subValues.set('yoffset', new ModifierSubValue(0.0));
        subValues.set('xoffset', new ModifierSubValue(0.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.x += squareMath(curPos, subValues.get('mult').value, subValues.get('yoffset').value, subValues.get('xoffset').value, lane) * currentValue;
    }
    public static function squareMath(curPos:Float, mult:Float, timeOffset:Float, xOffset:Float, lane:Int):Float
    {
        var mult:Float = mult / (NoteMovement.arrowSizes[lane]);
        var timeOffset:Float = timeOffset;
        var xOffset:Float = xOffset;
        var xVal:Float = FlxMath.fastSin(((curPos*0.45) + timeOffset) * Math.PI * mult);
        xVal = Math.floor(xVal) + 0.5 + xOffset;

        return xVal * NoteMovement.arrowSizes[lane];
    }
}

class SquareYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('mult', new ModifierSubValue(1.0));
        subValues.set('yoffset', new ModifierSubValue(0.0));
        subValues.set('xoffset', new ModifierSubValue(0.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.y += SquareXModifier.squareMath(curPos, subValues.get('mult').value, subValues.get('yoffset').value, subValues.get('xoffset').value, lane) * currentValue;
    }
}

class SquareZModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('mult', new ModifierSubValue(1.0));
        subValues.set('yoffset', new ModifierSubValue(0.0));
        subValues.set('xoffset', new ModifierSubValue(0.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.z += SquareXModifier.squareMath(curPos, subValues.get('mult').value, subValues.get('yoffset').value, subValues.get('xoffset').value, lane) * currentValue;
    }
}

class SquareAngleModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('mult', new ModifierSubValue(1.0));
        subValues.set('yoffset', new ModifierSubValue(0.0));
        subValues.set('xoffset', new ModifierSubValue(0.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.angle += SquareXModifier.squareMath(curPos, subValues.get('mult').value, subValues.get('yoffset').value, subValues.get('xoffset').value, lane) * currentValue;
    }
}

class SquareScaleModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('mult', new ModifierSubValue(1.0));
        subValues.set('yoffset', new ModifierSubValue(0.0));
        subValues.set('xoffset', new ModifierSubValue(0.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.scaleX *= (1+(SquareXModifier.squareMath(curPos, subValues.get('mult').value, subValues.get('yoffset').value, subValues.get('xoffset').value, lane) * (currentValue*0.01)));
        noteData.scaleY *= (1+(SquareXModifier.squareMath(curPos, subValues.get('mult').value, subValues.get('yoffset').value, subValues.get('xoffset').value, lane) * (currentValue*0.01)));
    }
}

class SquareScaleXModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('mult', new ModifierSubValue(1.0));
        subValues.set('yoffset', new ModifierSubValue(0.0));
        subValues.set('xoffset', new ModifierSubValue(0.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.scaleX *= (1+(SquareXModifier.squareMath(curPos, subValues.get('mult').value, subValues.get('yoffset').value, subValues.get('xoffset').value, lane) * (currentValue*0.01)));
    }
}

class SquareScaleYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('mult', new ModifierSubValue(1.0));
        subValues.set('yoffset', new ModifierSubValue(0.0));
        subValues.set('xoffset', new ModifierSubValue(0.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.scaleY *= (1+(SquareXModifier.squareMath(curPos, subValues.get('mult').value, subValues.get('yoffset').value, subValues.get('xoffset').value, lane) * (currentValue*0.01)));
    }
}

class SquareSkewModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('mult', new ModifierSubValue(1.0));
        subValues.set('yoffset', new ModifierSubValue(0.0));
        subValues.set('xoffset', new ModifierSubValue(0.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.skewX += SquareXModifier.squareMath(curPos, subValues.get('mult').value, subValues.get('yoffset').value, subValues.get('xoffset').value, lane) * currentValue;
        noteData.skewY += SquareXModifier.squareMath(curPos, subValues.get('mult').value, subValues.get('yoffset').value, subValues.get('xoffset').value, lane) * currentValue;
    }
}

class SquareSkewXModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('mult', new ModifierSubValue(1.0));
        subValues.set('yoffset', new ModifierSubValue(0.0));
        subValues.set('xoffset', new ModifierSubValue(0.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.skewX += SquareXModifier.squareMath(curPos, subValues.get('mult').value, subValues.get('yoffset').value, subValues.get('xoffset').value, lane) * currentValue;
    }
}

class SquareSkewYModifier extends Modifier
{
    override function setupInformation()
    {
        subValues.set('mult', new ModifierSubValue(1.0));
        subValues.set('yoffset', new ModifierSubValue(0.0));
        subValues.set('xoffset', new ModifierSubValue(0.0));
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.skewY += SquareXModifier.squareMath(curPos, subValues.get('mult').value, subValues.get('yoffset').value, subValues.get('xoffset').value, lane) * currentValue;
    }
}

class CenterModifier extends Modifier
{
    var differenceBetween:Float = 0;
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        var screenCenter:Float = (FlxG.height/2) - (NoteMovement.arrowSizes[lane]/2);
       differenceBetween = noteData.y - screenCenter;
       noteData.y -= currentValue * differenceBetween;
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.y -= currentValue * differenceBetween;
    }
}

class Center2Modifier extends Modifier
{
    override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
    {
        var screenCenter:Float = (FlxG.height/2) - (NoteMovement.arrowSizes[lane]/2);
        var differenceBetween:Float = noteData.y - screenCenter;
       noteData.y -= currentValue * differenceBetween;
    }
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        strumMath(noteData, lane, pf);
    }
}

class SpiralHoldsModifier extends Modifier
{
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        noteData.spiralHold += currentValue;
    }
}

class AttenuateModifier extends Modifier
{
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        var scrollSwitch = 1;
        if (instance != null)
            if (ModchartUtil.getDownscroll(instance))
                scrollSwitch *= -1;
        var nd = lane % NoteMovement.keyCount;
        var newPos = FlxMath.remapToRange(nd,0,NoteMovement.keyCount,NoteMovement.keyCount*-1*0.5,NoteMovement.keyCount*0.5);

        var p = curPos * scrollSwitch;
        p = (p * p) * 0.1;

        var curVal = currentValue * 0.0015;

        noteData.x += newPos * curVal * p;
        noteData.x += curVal * p *0.5;
    }
}

class AttenuateYModifier extends Modifier
{
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        var scrollSwitch = 1;
        if (instance != null)
            if (ModchartUtil.getDownscroll(instance))
                scrollSwitch *= -1;
        var nd = lane % NoteMovement.keyCount;
        var newPos = FlxMath.remapToRange(nd,0,NoteMovement.keyCount,NoteMovement.keyCount*-1*0.5,NoteMovement.keyCount*0.5);

        var p = curPos * scrollSwitch;
        p = (p * p) * 0.1;

        var curVal = currentValue * 0.0015;

        noteData.y += newPos * curVal * p;
        noteData.y += curVal * p *0.5;
    }
}

class AttenuateZModifier extends Modifier
{
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        var scrollSwitch = 1;
            if (instance != null)
                if (ModchartUtil.getDownscroll(instance))
                    scrollSwitch *= -1;
        var nd = lane % NoteMovement.keyCount;
        var newPos = FlxMath.remapToRange(nd,0,NoteMovement.keyCount,NoteMovement.keyCount*-1*0.5,NoteMovement.keyCount*0.5);

        var p = curPos * scrollSwitch;
        p = (p * p) * 0.1;

        var curVal = currentValue * 0.0015;

        noteData.z += newPos * curVal * p;
        noteData.z += curVal * p *0.5;
    }
}

class AttenuateAngleModifier extends Modifier
{
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        var scrollSwitch = 1;
            if (instance != null)
                if (ModchartUtil.getDownscroll(instance))
                    scrollSwitch *= -1;
        var nd = lane % NoteMovement.keyCount;
        var newPos = FlxMath.remapToRange(nd,0,NoteMovement.keyCount,NoteMovement.keyCount*-1*0.5,NoteMovement.keyCount*0.5);

        var p = curPos * scrollSwitch;
        p = (p * p) * 0.1;

        var curVal = currentValue * 0.0015;

        noteData.angle += newPos * curVal * p;
        noteData.angle += curVal * p *0.5;
    }
}

class AttenuateScaleModifier extends Modifier
{
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        var scrollSwitch = 1;
            if (instance != null)
                if (ModchartUtil.getDownscroll(instance))
                    scrollSwitch *= -1;
        var nd = lane % NoteMovement.keyCount;
        var newPos = FlxMath.remapToRange(nd,0,NoteMovement.keyCount,NoteMovement.keyCount*-1*0.5,NoteMovement.keyCount*0.5);

        var p = curPos * scrollSwitch;
        p = (p * p) * 0.1;

        var curVal = currentValue * 0.0015;

        noteData.scaleX *= 1+(newPos * curVal * p);
        noteData.scaleX *= 1+(curVal * p *0.1);

        noteData.scaleY *= 1+(newPos * curVal * p);
        noteData.scaleY *= 1+(curVal * p *0.1);
    }
}

class AttenuateScaleXModifier extends Modifier
{
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        var scrollSwitch = 1;
            if (instance != null)
                if (ModchartUtil.getDownscroll(instance))
                    scrollSwitch *= -1;
        var nd = lane % NoteMovement.keyCount;
        var newPos = FlxMath.remapToRange(nd,0,NoteMovement.keyCount,NoteMovement.keyCount*-1*0.5,NoteMovement.keyCount*0.5);

        var p = curPos * scrollSwitch;
        p = (p * p) * 0.1;

        var curVal = currentValue * 0.0015;

        noteData.scaleX *= 1+(newPos * curVal * p);
        noteData.scaleX *= 1+(curVal * p * 0.1);
    }
}

class AttenuateScaleYModifier extends Modifier
{
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        var scrollSwitch = 1;
            if (instance != null)
                if (ModchartUtil.getDownscroll(instance))
                    scrollSwitch *= -1;
        var nd = lane % NoteMovement.keyCount;
        var newPos = FlxMath.remapToRange(nd,0,NoteMovement.keyCount,NoteMovement.keyCount*-1*0.5,NoteMovement.keyCount*0.5);

        var p = curPos * scrollSwitch;
        p = (p * p) * 0.1;

        var curVal = currentValue * 0.0015;

        noteData.scaleY *= 1+(newPos * curVal * p);
        noteData.scaleY *= 1+(curVal * p * 0.1);
    }
}

class AttenuateSkewModifier extends Modifier
{
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        var scrollSwitch = 1;
            if (instance != null)
                if (ModchartUtil.getDownscroll(instance))
                    scrollSwitch *= -1;
        var nd = lane % NoteMovement.keyCount;
        var newPos = FlxMath.remapToRange(nd,0,NoteMovement.keyCount,NoteMovement.keyCount*-1*0.5,NoteMovement.keyCount*0.5);

        var p = curPos * scrollSwitch;
        p = (p * p) * 0.1;

        var curVal = currentValue * 0.0015;

        noteData.skewX += newPos * curVal * p;
        noteData.skewX += curVal * p *0.5;

        noteData.skewY += newPos * curVal * p;
        noteData.skewY += curVal * p *0.5;
    }
}

class AttenuateSkewXModifier extends Modifier
{
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        var scrollSwitch = 1;
            if (instance != null)
                if (ModchartUtil.getDownscroll(instance))
                    scrollSwitch *= -1;
        var nd = lane % NoteMovement.keyCount;
        var newPos = FlxMath.remapToRange(nd,0,NoteMovement.keyCount,NoteMovement.keyCount*-1*0.5,NoteMovement.keyCount*0.5);

        var p = curPos * scrollSwitch;
        p = (p * p) * 0.1;

        var curVal = currentValue * 0.0015;

        noteData.skewX += newPos * curVal * p;
        noteData.skewX += curVal * p *0.5;
    }
}

class AttenuateSkewYModifier extends Modifier
{
    override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
    {
        var scrollSwitch = 1;
            if (instance != null)
                if (ModchartUtil.getDownscroll(instance))
                    scrollSwitch *= -1;
        var nd = lane % NoteMovement.keyCount;
        var newPos = FlxMath.remapToRange(nd,0,NoteMovement.keyCount,NoteMovement.keyCount*-1*0.5,NoteMovement.keyCount*0.5);

        var p = curPos * scrollSwitch;
        p = (p * p) * 0.1;

        var curVal = currentValue * 0.0015;

        noteData.skewY += newPos * curVal * p;
        noteData.skewY += curVal * p *0.5;
    }
}

class StrumBounceModifier extends Modifier
{
  override function setupInformation()
  {
    subValues.set('timeStampOP1', new ModifierSubValue(0.0));
    subValues.set('timeStampOP2', new ModifierSubValue(0.0));
    subValues.set('timeStampPL1', new ModifierSubValue(0.0));
    subValues.set('timeStampPL2', new ModifierSubValue(0.0));
  }

  override function doesUpdate():Bool
    return true;

  var x:Float = 0;
  var commonNumber:Float = 0;
  var isPlayer:Bool = false;

  override function update(elapsed:Float)
  {
    if (subValues.get('timeStampPL1').value != 0 && subValues.get('timeStampPL2').value != 0)
    {
        if (Conductor.songPosition >= subValues.get('timeStampPL1').value
            && Conductor.songPosition < subValues.get('timeStampPL2').value)
        {
            x = (Conductor.songPosition % 300) / 50;
            commonNumber = ((-x * x + 6 * x) * 100 / 6.3 * -1) * currentValue;
            isPlayer = true;
        }
    }

    if (subValues.get('timeStampOP1').value != 0 && subValues.get('timeStampOP2').value != 0)
    {
        if (Conductor.songPosition >= subValues.get('timeStampOP1').value
            && Conductor.songPosition < subValues.get('timeStampOP2').value)
        {
            x = (Conductor.songPosition % 300) / 50;
            commonNumber = ((-x * x + 6 * x) * 100 / 6.3 * -1) * currentValue;
            isPlayer = false;
        }
    }
  }

  override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
  {
    var daswitch = 1;
        if (instance != null)
            if (ModchartUtil.getDownscroll(instance))
                daswitch = -1;
    if (lane > 3 && isPlayer) noteData.y += commonNumber * daswitch;
    else if (lane <= 3 && !isPlayer) noteData.y += commonNumber * daswitch;

    // if (Math.floor(commonNumber) % 2 == 0)
    //   noteData.angle += commonNumber;
    // else noteData.angle -= commonNumber;
  }

  override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
  {
    noteMath(noteData, lane, 0, pf);
  }
}

class StrumCircleModifier extends Modifier
{
  override function setupInformation()
  {
    subValues.set('timeStamp1', new ModifierSubValue(0.0));
    subValues.set('timeStamp2', new ModifierSubValue(0.0));
    subValues.set('changeAng1', new ModifierSubValue(0.0));
    subValues.set('changeAng2', new ModifierSubValue(0.0));
    subValues.set('velocity1', new ModifierSubValue(0.0));
    subValues.set('velocity2', new ModifierSubValue(0.0));
  }

  override function doesUpdate():Bool
    return true;

  var cx:Float = 0;
  var ang:Float = 0;

  override function update(elapsed:Float)
  {
    if (subValues.get('timeStamp1').value != 0 && subValues.get('timeStamp2').value != 0)
    {
        if (Conductor.songPosition >= subValues.get('timeStamp1').value
            && Conductor.songPosition <= subValues.get('timeStamp2').value)
        {
            if (subValues.get('changeAng1').value != 0 && subValues.get('changeAng2').value != 0)
            {
                if (Conductor.songPosition >= subValues.get('changeAng1').value)
                {
                  if (subValues.get('velocity1').value != 0) ang = Conductor.songPosition / subValues.get('velocity1').value * 360;
                }
                else if (Conductor.songPosition >= subValues.get('changeAng2').value)
                {
                  if (subValues.get('velocity2').value != 0) ang = Conductor.songPosition / subValues.get('velocity2').value * 360;
                }
            }
        }
    }
  }

  override function noteMath(noteData:NotePositionData, lane:Int, curPos:Float, pf:Int)
  {
    cx = ((840 - currentValue) + currentValue);
    switch (lane)
    {
        case 0 | 1 | 2 | 3:
            noteData.z += FlxMath.fastSin(ang / 180 * Math.PI) * 100;
            var mult:Array<Float> = [-1.5, -0.5, 0.5, 1.5];
            noteData.x += ((currentValue + FlxMath.fastCos(ang / 180 * Math.PI) * (cx - currentValue)) + mult[Std.int(Math.abs(lane % 4))]);
        case 4 | 5 | 6 | 7:
            noteData.z += FlxMath.fastSin(ang / 180 * Math.PI) * -100;
            var mult:Array<Float> = [-1.5, -0.5, 0.5, 1.5];
            noteData.x += ((-currentValue + FlxMath.fastCos(ang / 180 * Math.PI) * (cx - currentValue)) + mult[Std.int(Math.abs(lane % 4))]);
    }
  }

  override function strumMath(noteData:NotePositionData, lane:Int, pf:Int)
  {
    noteMath(noteData, lane, 0, pf);
  }
}
