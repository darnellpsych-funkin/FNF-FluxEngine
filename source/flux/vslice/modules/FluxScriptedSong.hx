package flux.vslice.modules;

#if FLUX_VSLICE_SCRIPTS
/**
 * Canción de V-Slice con script (`class X extends Song` en un .hxc). Como FluxScriptedModule: la macro
 * de RuleScript genera el constructor y los overrides que llaman a las funciones del script.
 */
class FluxScriptedSong extends flux.vslice.modules.VSliceProxies.VSSong implements rulescript.scriptedClass.RuleScriptedClass {}
#end
