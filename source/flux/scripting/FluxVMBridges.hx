package flux.scripting;

#if (JAVASCRIPT_ALLOWED || PYTHON_ALLOWED)
import flux.vm.FluxVM;
import flux.vm.FluxVMLink;

/** Las clases del juego que puede extender un script de JavaScript o Python (`class Estrella extends FlxSprite`). */
@:keep @:build(flux.vm.FluxVMBridgeMacro.build()) class VMFlxBasic extends flixel.FlxBasic implements IFluxVMObject {}
@:keep @:build(flux.vm.FluxVMBridgeMacro.build()) class VMFlxObject extends flixel.FlxObject implements IFluxVMObject {}
@:keep @:build(flux.vm.FluxVMBridgeMacro.build()) class VMFlxSprite extends flixel.FlxSprite implements IFluxVMObject {}
@:keep @:build(flux.vm.FluxVMBridgeMacro.build()) class VMFlxText extends flixel.text.FlxText implements IFluxVMObject {}
@:keep @:build(flux.vm.FluxVMBridgeMacro.build()) class VMFlxCamera extends flixel.FlxCamera implements IFluxVMObject {}
@:keep @:build(flux.vm.FluxVMBridgeMacro.build()) class VMFlxGroup extends flixel.group.FlxGroup.FlxTypedGroup<Dynamic> implements IFluxVMObject {}
@:keep @:build(flux.vm.FluxVMBridgeMacro.build()) class VMFlxSpriteGroup extends flixel.group.FlxSpriteGroup.FlxTypedSpriteGroup<Dynamic> implements IFluxVMObject {}
@:keep @:build(flux.vm.FluxVMBridgeMacro.build()) class VMFlxState extends flixel.FlxState implements IFluxVMObject {}
@:keep @:build(flux.vm.FluxVMBridgeMacro.build()) class VMFlxSubState extends flixel.FlxSubState implements IFluxVMObject {}
@:keep @:build(flux.vm.FluxVMBridgeMacro.build()) class VMFlxBackdrop extends flixel.addons.display.FlxBackdrop implements IFluxVMObject {}
@:keep @:build(flux.vm.FluxVMBridgeMacro.build()) class VMMusicBeatState extends backend.MusicBeatState implements IFluxVMObject {}
@:keep @:build(flux.vm.FluxVMBridgeMacro.build()) class VMMusicBeatSubstate extends backend.MusicBeatSubstate implements IFluxVMObject {}
@:keep @:build(flux.vm.FluxVMBridgeMacro.build()) class VMCharacter extends objects.Character implements IFluxVMObject {}
@:keep @:build(flux.vm.FluxVMBridgeMacro.build()) class VMHealthIcon extends objects.HealthIcon implements IFluxVMObject {}
@:keep @:build(flux.vm.FluxVMBridgeMacro.build()) class VMBGSprite extends objects.BGSprite implements IFluxVMObject {}
@:keep @:build(flux.vm.FluxVMBridgeMacro.build()) class VMAlphabet extends objects.Alphabet implements IFluxVMObject {}

class FluxVMBridges
{
	static var ready:Bool = false;

	public static function init():Void
	{
		if (ready)
			return;
		ready = true;
		var list:Array<Class<Dynamic>> = [
			VMFlxBasic, VMFlxObject, VMFlxSprite, VMFlxText, VMFlxCamera, VMFlxGroup, VMFlxSpriteGroup, VMFlxState, VMFlxSubState, VMFlxBackdrop,
			VMMusicBeatState, VMMusicBeatSubstate, VMCharacter, VMHealthIcon, VMBGSprite, VMAlphabet
		];
		for (bridge in list)
			FluxVM.bridges.set(Type.getClassName(Type.getSuperClass(bridge)), bridge);
	}
}
#end
