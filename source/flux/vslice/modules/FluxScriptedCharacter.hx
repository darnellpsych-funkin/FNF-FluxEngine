package flux.vslice.modules;

#if FLUX_VSLICE_SCRIPTS
/**
 * Personaje de V-Slice con script (`class X extends SparrowCharacter` en un .hxc). Como
 * FluxScriptedModule: la macro de RuleScript genera el constructor y los overrides que llaman a las
 * funciones del script. Lo crea FluxVSliceModules.createCharacter.
 */
class FluxScriptedCharacter extends flux.vslice.api.VSBaseCharacter implements rulescript.scriptedClass.RuleScriptedClass {}
#end
