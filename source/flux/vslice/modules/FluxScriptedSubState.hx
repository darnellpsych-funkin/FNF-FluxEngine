package flux.vslice.modules;

#if FLUX_VSLICE_SCRIPTS
/**
 * Substate de V-Slice cuyo código viene de un .hxc (`extends MusicBeatSubState`).
 * Otro script lo crea con `new MiSubState(...)` y lo abre con openSubState(),
 * como en V-Slice (así abren su menú mods como Specter Client).
 *
 * Como FluxScriptedModule: la macro de RuleScript genera el constructor y los
 * overrides (create, update, close...) que llaman a las funciones del script.
 */
@:ignoreFields([switchTo]) // está deprecated en Flixel (avisaba al compilar)
class FluxScriptedSubState extends backend.MusicBeatSubstate implements rulescript.scriptedClass.RuleScriptedClass {}
#end
