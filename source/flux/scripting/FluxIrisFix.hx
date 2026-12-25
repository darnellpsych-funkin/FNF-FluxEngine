package flux.scripting;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;

/**
 * Flux: con hscript-iris 1.1.3 (el que lee los `.hx`), `contador++` y `contador--` no cambian una variable hecha con `var`:
 * se quedaba siempre igual, y un `while (i < 5) i++;` no terminaba nunca. `Project.xml` le agrega esto a su intérprete.
 */
class FluxIrisFix
{
	public static function build():Array<Field>
	{
		var fields:Array<Field> = Context.getBuildFields();
		for (field in fields)
		{
			if (field.name != 'increment') continue;
			switch (field.kind)
			{
				case FFun(func):
					var body:Expr = func.expr;
					func.expr = macro {
						switch (crowplexus.hscript.Tools.expr(e))
						{
							case EIdent(id) if (locals.get(id) != null):
								var local = locals.get(id);
								var before:Dynamic = local.r;
								var after:Dynamic = before + delta;
								if (local.const == true) error(ECustom('Cannot reassign final, for constant expression -> ' + id));
								local.r = after;
								return prefix ? after : before;
							case _: null;
						}
						$body;
					};
				default:
			}
		}
		return fields;
	}
}
#end
