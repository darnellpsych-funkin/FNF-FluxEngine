package flux.codename;

#if FLUX_CODENAME_SCRIPTS
import flux.scripting.FluxFields;
import flux.vendor.hsimproved.Interp;
import objects.Character;

/**
 * Flux Engine: hscript-improved con los nombres de Codename Engine. Lo que un script usa sin nada delante sale de `CodenameGame`
 * (o de su personaje, si es el script de uno) y los objetos de Psych tienen también los campos que tienen en Codename
 * (`note.strumID`, `dad.playAnim('x', true, 'LOCK')`... ver `CodenameNames`).
 */
class CodenameInterp extends Interp
{
	override public function fork():Interp
		return new CodenameInterp();

	override function knowsFields(v:Dynamic):Bool
		return Std.isOfType(v, CodenameGame);

	override public function set_scriptObject(v:Dynamic)
	{
		super.set_scriptObject(v);
		if (Std.isOfType(v, CodenameGame)) __instanceFields.clear(); // solo los nombres de Codename
		var names:Array<String> = Std.isOfType(v, CodenameGame) ? CodenameGame.memberNames() : (Std.isOfType(v, Character) ? CodenameNames.CHARACTER : null);
		if (names != null)
			for (name in names) __instanceFields.set(name, true);
		return v;
	}

	override function getOwn(id:String):Dynamic
	{
		var own:Dynamic = CodenameNames.get(scriptObject, id);
		return own != FluxFields.UNHANDLED ? own : super.getOwn(id);
	}

	override function setOwn(id:String, v:Dynamic):Void
		if (!CodenameNames.set(scriptObject, id, v)) super.setOwn(id, v);

	override function get(o:Dynamic, f:String):Dynamic
	{
		if (o != null)
		{
			var own:Dynamic = CodenameNames.get(o, f);
			if (own != FluxFields.UNHANDLED) return own;
		}
		return super.get(o, f);
	}

	override function set(o:Dynamic, f:String, v:Dynamic):Dynamic
	{
		if (o != null && CodenameNames.set(o, f, v)) return v;
		return super.set(o, f, v);
	}

	override function fcall(o:Dynamic, f:String, args:Array<Dynamic>):Dynamic
	{
		// insert(members.indexOf(dad), sprite): en Psych el personaje está dentro de un grupo
		if (f == 'indexOf' && args.length == 1 && PlayState.instance != null && o == PlayState.instance.members)
			return PlayState.instance.members.indexOf(CodenameGame.layerOf(args[0]));
		return super.fcall(o, f, args);
	}

	override function cnew(cl:String, args:Array<Dynamic>):Dynamic
	{
		var made:Dynamic = CodenameObjects.create(variables.exists(cl) ? variables.get(cl) : null, cl, args);
		return made != null ? made : super.cnew(cl, args);
	}
}
#end
