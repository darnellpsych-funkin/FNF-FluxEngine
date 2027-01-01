package flux.vslice.modules;

#if FLUX_VSLICE_SCRIPTS
/**
 * Las clases de un .hxc que otro script crea con `new`: sprites, props que bailan, grupos y shaders
 * (`class X extends FunkinSprite`, `Bopper`, `FlxSpriteGroup`, `FlxRuntimeShader`). Como
 * FluxScriptedModule: la macro de RuleScript genera el constructor y los overrides.
 */
class FluxScriptedSprite extends flux.vslice.api.VSFunkinSprite implements rulescript.scriptedClass.RuleScriptedClass {}

class FluxScriptedBopper extends flux.vslice.api.VSliceExtras.VSBopper implements rulescript.scriptedClass.RuleScriptedClass {}

@:ignoreFields([transformChildren, multiTransformChildren]) // (genéricas: no se pueden repetir)
class FluxScriptedSpriteGroup extends flixel.group.FlxSpriteGroup implements rulescript.scriptedClass.RuleScriptedClass {}

class FluxScriptedShader extends flixel.addons.display.FlxRuntimeShader implements rulescript.scriptedClass.RuleScriptedClass {}
#end
