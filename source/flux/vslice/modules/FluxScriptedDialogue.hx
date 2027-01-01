package flux.vslice.modules;

#if FLUX_VSLICE_SCRIPTS
/**
 * Conversaciones, cajas de texto y personajes que hablan con script (`extends Conversation`, `DialogueBox` o `Speaker` en un
 * .hxc). Como FluxScriptedModule: la macro de RuleScript genera el constructor y los overrides (menos los de las dos funciones
 * genéricas de FlxSpriteGroup, que no se pueden repetir).
 */
@:ignoreFields([transformChildren, multiTransformChildren])
class FluxScriptedConversation extends flux.vslice.api.VSDialogue.VSConversation implements rulescript.scriptedClass.RuleScriptedClass {}

@:ignoreFields([transformChildren, multiTransformChildren])
class FluxScriptedDialogueBox extends flux.vslice.api.VSDialogue.VSDialogueBox implements rulescript.scriptedClass.RuleScriptedClass {}

class FluxScriptedSpeaker extends flux.vslice.api.VSDialogue.VSSpeaker implements rulescript.scriptedClass.RuleScriptedClass {}
#end
