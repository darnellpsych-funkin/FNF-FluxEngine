package flux.vslice.modules;

#if FLUX_VSLICE_SCRIPTS
/**
 * Escenario de V-Slice con script (`class X extends Stage` en un .hxc). Como FluxScriptedModule: la
 * macro de RuleScript genera el constructor y los overrides que llaman a las funciones del script.
 */
class FluxScriptedStage extends flux.vslice.modules.VSliceProxies.VSStage implements rulescript.scriptedClass.RuleScriptedClass {}
#end
