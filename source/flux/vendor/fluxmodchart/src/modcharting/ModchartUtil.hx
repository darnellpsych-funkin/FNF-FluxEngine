/*
 * FluxModChart: utilidades de Modcharting Tools.
 *
 * De FNF Modcharting Tools (TheZoroForce240, fork de EdwhakKB), licencia Apache 2.0
 * (ver LICENSE-Apache-2.0.txt y NOTICE.md).
 * Cambios de FluxModChart: solo Psych Engine 0.7/1.0, readSongTextFile/findSongFile para leer
 * archivos de la carpeta de la canción y, con la versión 'glow', smoothStepOut bien puesto.
 */
package modcharting;

import flixel.tweens.FlxEase;
import flixel.math.FlxMath;
import flixel.math.FlxAngle;
import openfl.geom.Vector3D;
import flixel.FlxG;
#if sys
import sys.FileSystem;
import sys.io.File;
#end

class ModchartUtil
{
    public static function getDownscroll(instance:Dynamic)
    {
        return ClientPrefs.data.downScroll;
    }
    public static function getMiddlescroll(instance:Dynamic)
    {
        return ClientPrefs.data.middleScroll;
    }
    public static function getScrollSpeed(instance:Dynamic):Float
    {
        if (instance == null)
            return PlayState.SONG.speed;
        return instance.songSpeed;
    }

    public static function getIsPixelStage(instance:Dynamic)
    {
        if (instance == null)
            return false;
        return PlayState.isPixelStage;
    }
    // del fork de Glowsoony
    public static function getIsPixelNotes(instance:Dynamic)
    {
        return getIsPixelStage(instance);
    }

    public static function getNoteOffsetX(daNote:Dynamic, instance:Dynamic):Float
    {
        return daNote.offsetX;
    }

    static var currentFakeCrochet:Float = -1;
    static var lastBpm:Float = -1;

    public static function getFakeCrochet()
    {
        if (PlayState.SONG.bpm != lastBpm)
        {
            currentFakeCrochet = (60 / PlayState.SONG.bpm) * 1000; //only need to calculate once
            lastBpm = PlayState.SONG.bpm;
        }
        return currentFakeCrochet;
    }

    public static var zNear:Float = 0;
    public static var zFar:Float = 100;
    public static var defaultFOV:Float = 90;

    /**
        Converts a Vector3D to its in world coordinates using perspective math
    **/
    public static function calculatePerspective(pos:Vector3D, FOV:Float, offsetX:Float = 0, offsetY:Float = 0)
    {
        /* math from opengl lol
            found from this website https://ogldev.org/www/tutorial12/tutorial12.html
        */

        var newz = pos.z - 1;
        var zRange = zNear - zFar;
        var tanHalfFOV = FlxMath.fastSin(FOV*0.5)/FlxMath.fastCos(FOV*0.5); //faster tan
        if (pos.z > 1) //if above 1000 z basically
            newz = 0; //should stop weird mirroring with high z values

        var xOffsetToCenter = pos.x - (FlxG.width*0.5); //so the perspective focuses on the center of the screen
        var yOffsetToCenter = pos.y - (FlxG.height*0.5);

        var zPerspectiveOffset = (newz+(2 * zFar * zNear / zRange));

        xOffsetToCenter += (offsetX * -zPerspectiveOffset);
        yOffsetToCenter += (offsetY * -zPerspectiveOffset);

        var xPerspective = xOffsetToCenter*(1/tanHalfFOV);
        var yPerspective = yOffsetToCenter*tanHalfFOV;
        xPerspective /= -zPerspectiveOffset;
        yPerspective /= -zPerspectiveOffset;

        pos.x = xPerspective+(FlxG.width*0.5); //offset it back to normal
        pos.y = yPerspective+(FlxG.height*0.5);
        pos.z = zPerspectiveOffset;

        return pos;
    }
    /**
        Returns in-world 3D coordinates using polar angle, azimuthal angle and a radius.
        (Spherical to Cartesian)

        @param	theta Angle used along the polar axis.
        @param	phi Angle used along the azimuthal axis.
        @param	radius Distance to center.
    **/
    public static function getCartesianCoords3D(theta:Float, phi:Float, radius:Float):Vector3D
    {
        var pos:Vector3D = new Vector3D();
        var rad = FlxAngle.TO_RAD;
        pos.x = FlxMath.fastCos(theta*rad)*FlxMath.fastSin(phi*rad);
        pos.y = FlxMath.fastCos(phi*rad);
        pos.z = FlxMath.fastSin(theta*rad)*FlxMath.fastSin(phi*rad);
        pos.x *= radius;
        pos.y *= radius;
        pos.z *= radius;

        return pos;
    }

    public static function getFlxEaseByString(?ease:String = ''):Float->Float {
        switch(ease.toLowerCase().trim()) {
            case 'backin': return FlxEase.backIn;
            case 'backinout': return FlxEase.backInOut;
            case 'backout': return FlxEase.backOut;
            case 'bouncein': return FlxEase.bounceIn;
            case 'bounceinout': return FlxEase.bounceInOut;
            case 'bounceout': return FlxEase.bounceOut;
            case 'circin': return FlxEase.circIn;
            case 'circinout': return FlxEase.circInOut;
            case 'circout': return FlxEase.circOut;
            case 'cubein': return FlxEase.cubeIn;
            case 'cubeinout': return FlxEase.cubeInOut;
            case 'cubeout': return FlxEase.cubeOut;
            case 'elasticin': return FlxEase.elasticIn;
            case 'elasticinout': return FlxEase.elasticInOut;
            case 'elasticout': return FlxEase.elasticOut;
            case 'expoin': return FlxEase.expoIn;
            case 'expoinout': return FlxEase.expoInOut;
            case 'expoout': return FlxEase.expoOut;
            case 'quadin': return FlxEase.quadIn;
            case 'quadinout': return FlxEase.quadInOut;
            case 'quadout': return FlxEase.quadOut;
            case 'quartin': return FlxEase.quartIn;
            case 'quartinout': return FlxEase.quartInOut;
            case 'quartout': return FlxEase.quartOut;
            case 'quintin': return FlxEase.quintIn;
            case 'quintinout': return FlxEase.quintInOut;
            case 'quintout': return FlxEase.quintOut;
            case 'sinein': return FlxEase.sineIn;
            case 'sineinout': return FlxEase.sineInOut;
            case 'sineout': return FlxEase.sineOut;
            case 'smoothstepin': return FlxEase.smoothStepIn;
            case 'smoothstepinout': return FlxEase.smoothStepInOut;
            // Modcharting Tools daba smoothStepInOut acá; el fork de Glowsoony usa el de Psych (smoothStepOut)
            case 'smoothstepout': return fluxmodchart.FluxModChart.mtVersion == 'glow' ? FlxEase.smoothStepOut : FlxEase.smoothStepInOut;
            case 'smootherstepin': return FlxEase.smootherStepIn;
            case 'smootherstepinout': return FlxEase.smootherStepInOut;
            case 'smootherstepout': return FlxEase.smootherStepOut;
        }
        return FlxEase.linear;
    }

    public static function getTimeFromBeat(beat:Float)
    {
        var totalTime:Float = 0;
        var curBpm = Conductor.bpm;
        if (PlayState.SONG != null)
            curBpm = PlayState.SONG.bpm;
        for (i in 0...Math.floor(beat))
        {
            if (Conductor.bpmChangeMap.length > 0)
            {
                for (j in 0...Conductor.bpmChangeMap.length)
                {
                    if (totalTime >= Conductor.bpmChangeMap[j].songTime)
                        curBpm = Conductor.bpmChangeMap[j].bpm;
                }
            }
            totalTime += (60/curBpm)*1000;
        }

        var leftOverBeat = beat - Math.floor(beat);
        totalTime += (60/curBpm)*1000*leftOverBeat;

        return totalTime;
    }

    /**
     * FluxModChart: la ruta de un archivo de la carpeta de la canción (data/<canción>/<archivo>),
     * primero en los mods y después en assets. null si no existe.
     */
    public static function findSongFile(file:String):Null<String>
    {
        if (PlayState.SONG == null)
            return null;
        var key:String = 'data/' + Paths.formatToSongPath(PlayState.SONG.song) + '/' + file;
        var path:String = null;
        try path = Paths.getPath(key) catch (e:Dynamic) path = null;
        if (path != null && fileExists(path))
            return path;
        return null;
    }

    /** FluxModChart: las líneas de un archivo de texto de la carpeta de la canción, o null. */
    public static function readSongTextFile(file:String):Null<Array<String>>
    {
        var path = findSongFile(file);
        if (path == null)
            return null;
        var text = readText(path);
        if (text == null)
            return null;
        // como CoolUtil.coolTextFile de Psych
        return [for (line in text.trim().split('\n')) line.trim()];
    }

    public static function fileExists(path:String):Bool
    {
        #if sys
        if (FileSystem.exists(path))
            return true;
        #end
        return openfl.utils.Assets.exists(path);
    }

    public static function readText(path:String):Null<String>
    {
        try
        {
            #if sys
            if (FileSystem.exists(path))
                return File.getContent(path);
            #end
            if (openfl.utils.Assets.exists(path))
                return openfl.utils.Assets.getText(path);
        }
        catch (e:Dynamic) {}
        return null;
    }
}
