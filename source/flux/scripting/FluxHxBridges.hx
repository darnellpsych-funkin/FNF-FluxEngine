package flux.scripting;

#if HXSCRIPT_ALLOWED
import hxscript.IScripted;

/** Las clases del juego que puede extender un script de hxScript (`class Estrella extends FlxSprite`). */
@:keep class ScriptedFlxBasic extends flixel.FlxBasic implements IScripted {}
@:keep class ScriptedFlxObject extends flixel.FlxObject implements IScripted {}
@:keep class ScriptedFlxSprite extends flixel.FlxSprite implements IScripted {}
@:keep class ScriptedFlxText extends flixel.text.FlxText implements IScripted {}
@:keep class ScriptedFlxCamera extends flixel.FlxCamera implements IScripted {}
@:keep class ScriptedFlxGroup extends flixel.group.FlxGroup.FlxTypedGroup<Dynamic> implements IScripted {}
@:keep class ScriptedFlxSpriteGroup extends flixel.group.FlxSpriteGroup.FlxTypedSpriteGroup<Dynamic> implements IScripted {}
@:keep class ScriptedFlxState extends flixel.FlxState implements IScripted {}
@:keep class ScriptedFlxSubState extends flixel.FlxSubState implements IScripted {}
@:keep class ScriptedFlxBackdrop extends flixel.addons.display.FlxBackdrop implements IScripted {}
@:keep class ScriptedMusicBeatState extends backend.MusicBeatState implements IScripted {}
@:keep class ScriptedMusicBeatSubstate extends backend.MusicBeatSubstate implements IScripted {}
@:keep class ScriptedCharacter extends objects.Character implements IScripted {}
@:keep class ScriptedHealthIcon extends objects.HealthIcon implements IScripted {}
@:keep class ScriptedBGSprite extends objects.BGSprite implements IScripted {}
@:keep class ScriptedAlphabet extends objects.Alphabet implements IScripted {}

class FluxHxBridges
{
	/** Para que el compilador las incluya. */
	public static function init():Void {}
}
#end
