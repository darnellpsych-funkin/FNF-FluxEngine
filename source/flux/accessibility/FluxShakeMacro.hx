package flux.accessibility;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;

/**
 * Flux Engine: SK Options > Accesibilidad > Temblor de la cámara.
 *
 * Baja la fuerza de `FlxCamera.shake` al compilar Flixel. Así cuenta para todos: el evento Screen Shake, los escenarios
 * y cualquier script en cualquier lenguaje, sin tener que cambiar cada llamada.
 * La idea de bajar el temblor viene de Cheetah Engine (ver FluxArrowPalettes), que lo hace en el evento y en cameraShake.
 */
class FluxShakeMacro
{
	public static function build():Array<Field>
	{
		var fields:Array<Field> = Context.getBuildFields();
		for (field in fields)
			switch (field)
			{
				case {name: 'shake', kind: FFun(f)} if (f.args.length > 0 && f.expr != null):
					var intensity:String = f.args[0].name;
					var body:Expr = f.expr;
					f.expr = macro
					{
						$i{intensity} = flux.accessibility.FluxAccessibility.shakeIntensity($i{intensity});
						$body;
					}
				default:
			}
		return fields;
	}
}
#end
