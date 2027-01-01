package flux.vslice.modules;

#if FLUX_VSLICE_SCRIPTS
/**
 * Semana de V-Slice con script (`class X extends Level` en un .hxc). Como FluxScriptedModule: la macro
 * de RuleScript genera el constructor y los overrides que llaman a las funciones del script.
 */
class FluxScriptedLevel extends flux.vslice.api.VSLevel implements rulescript.scriptedClass.RuleScriptedClass {}
#end
