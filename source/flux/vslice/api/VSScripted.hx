package flux.vslice.api;

#if FLUX_VSLICE_SCRIPTS
import flux.vslice.api.ScriptEvent;
import flux.vslice.modules.FluxVSliceModules.VSliceClassInfo;
import rulescript.RuleScriptInterp;
import rulescript.scriptedClass.RuleScriptedClass;

/**
 * Lo que comparten Song y Stage de V-Slice: reciben los eventos de la canción.
 * Acá las funciones de los eventos están vacías, para que el script las cambie
 * y pueda hacer `super.onNoteHit(event)` como en V-Slice.
 */
@:keep
class VSScripted
{
	/** De qué mod y archivo viene el script (null si no tiene). */
	public var scriptInfo:VSliceClassInfo;

	/** El intérprete del script (null si no tiene). Lo pone FluxVSliceModules. */
	public var scriptInterp:RuleScriptInterp;

	public function new() {}

	/**
	 * RuleScript marca "super" mientras corre `super.onCreate(e)` del script, y entonces lo que
	 * esa función llama (buildStage(), addProp()...) usaría la versión original en vez de la del
	 * script. Las funciones de Flux que llaman a otras de la clase lo desmarcan primero.
	 */
	inline function unsuper():Void
	{
		if (scriptInterp != null)
			scriptInterp.isSuperCall = false;
	}

	// ----- Eventos (mismos nombres que en V-Slice) -----

	/** Se llama con TODOS los eventos, antes de la función específica. */
	public function onScriptEvent(event:ScriptEvent):Void {}

	public function onCreate(event:ScriptEvent):Void {}

	public function onDestroy(event:ScriptEvent):Void {}

	public function onUpdate(event:UpdateScriptEvent):Void {}

	public function onPause(event:PauseScriptEvent):Void {}

	public function onResume(event:ScriptEvent):Void {}

	public function onSongLoaded(event:SongLoadScriptEvent):Void {}

	public function onSongStart(event:ScriptEvent):Void {}

	public function onSongEnd(event:ScriptEvent):Void {}

	public function onSongRetry(event:SongRetryEvent):Void {}

	public function onGameOver(event:ScriptEvent):Void {}

	public function onNoteIncoming(event:NoteScriptEvent):Void {}

	public function onNoteHit(event:HitNoteScriptEvent):Void {}

	public function onNoteMiss(event:NoteScriptEvent):Void {}

	public function onNoteGhostMiss(event:GhostMissNoteScriptEvent):Void {}

	public function onNoteHoldDrop(event:HoldNoteScriptEvent):Void {}

	/** Solo V-Slice 0.9: mientras se mantiene una nota larga. */
	public function onNoteHoldHit(event:HoldNoteScriptEvent):Void {}

	/** Solo V-Slice 0.9: los eventos que inventan otros scripts. */
	public function onCustomEvent(event:Dynamic):Void {}

	public function onStepHit(event:SongTimeScriptEvent):Void {}

	public function onBeatHit(event:SongTimeScriptEvent):Void {}

	public function onSongEvent(event:SongEventScriptEvent):Void {}

	public function onCountdownStart(event:CountdownScriptEvent):Void {}

	public function onCountdownStep(event:CountdownScriptEvent):Void {}

	public function onCountdownEnd(event:CountdownScriptEvent):Void {}
}

/**
 * scriptCall / scriptGet / scriptSet de Polymod para cualquier objeto con script:
 * `PlayState.instance.currentStage.scriptSet('intensidad', 0.2)`.
 */
@:keep
class VSScriptAccess
{
	public static function call(target:Dynamic, name:String, ?args:Array<Dynamic>):Dynamic
	{
		var fn:Dynamic = get(target, name);
		if (fn == null || !Reflect.isFunction(fn))
			return null;
		return Reflect.callMethod(target, fn, args == null ? [] : args);
	}

	public static function get(target:Dynamic, name:String):Dynamic
	{
		if (target == null || name == null)
			return null;
		if (Std.isOfType(target, RuleScriptedClass))
		{
			var scripted:RuleScriptedClass = cast target;
			if (scripted.variableExists(name))
			{
				var value:Dynamic = scripted.getVariable(name);
				return Std.isOfType(value, rulescript.RuleScriptProperty) ? (cast value : rulescript.RuleScriptProperty).value : value;
			}
		}
		return Reflect.getProperty(target, name);
	}

	public static function set(target:Dynamic, name:String, value:Dynamic):Dynamic
	{
		if (target == null || name == null)
			return null;
		if (Std.isOfType(target, RuleScriptedClass))
		{
			var scripted:RuleScriptedClass = cast target;
			if (scripted.variableExists(name) || Reflect.getProperty(target, name) == null)
			{
				var current:Dynamic = scripted.variableExists(name) ? scripted.getVariable(name) : null;
				if (Std.isOfType(current, rulescript.RuleScriptProperty))
					return (cast current : rulescript.RuleScriptProperty).value = value;
				return scripted.setVariable(name, value);
			}
		}
		Reflect.setProperty(target, name, value);
		return value;
	}
}
#end
