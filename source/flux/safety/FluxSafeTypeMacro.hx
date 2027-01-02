package flux.safety;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;

/**
 * Flux Engine: `Type.resolveClass` pregunta primero en FluxSafeClasses (las clases de archivos que ven los scripts), y
 * `System.openFile` de Lime (abrir un archivo con su programa) en FluxFileGuard. Se agregan en Project.xml con addMetadata.
 */
class FluxSafeTypeMacro
{
	public static function build():Array<Field>
	{
		if (!Context.defined('sys') || Context.defined('macro')) return null;
		var fields:Array<Field> = Context.getBuildFields();
		for (field in fields)
			switch (field)
			{
				case {name: 'resolveClass', kind: FFun(f)} if (f.expr != null):
					var name:String = f.args[0].name;
					var body:Expr = f.expr;
					f.expr = macro
					{
						if (flux.safety.FluxSafeClasses.hidden($i{name})) return null;
						var swapped:Dynamic = flux.safety.FluxSafeClasses.swap($i{name});
						if (swapped != null) return swapped;
						$body;
					}
				case {name: 'openFile', kind: FFun(f)} if (f.expr != null):
					var path:String = f.args[0].name;
					var body:Expr = f.expr;
					f.expr = macro
					{
						if (!flux.safety.FluxFileGuard.canOpen($i{path})) return;
						$body;
					}
				default:
			}
		return fields;
	}
}
#end
