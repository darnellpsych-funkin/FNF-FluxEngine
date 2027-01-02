package flux.graphics;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;

/**
 * SKEngine: la resolución de dibujo y la calidad de los shaders (FluxRenderQuality), sumadas a OpenFL al compilar.
 *
 * Son tres cambios chicos, así que valen para cualquier versión de OpenFL que tenga esas funciones. Si alguna vez cambian de
 * nombre, el juego compila igual (sin estas opciones) y sale un aviso.
 */
class FluxRenderMacro
{
	/** `DisplayObjectRenderer.__updateCacheBitmap`: a qué escala se dibuja algo con filtros. */
	public static function filters():Array<Field>
	{
		var fields:Array<Field> = Context.getBuildFields();
		var done:Bool = false;
		for (field in fields)
			switch (field)
			{
				case {name: '__updateCacheBitmap', kind: FFun(f)} if (f.args.length > 0 && f.expr != null):
					var object:String = f.args[0].name;
					function walk(e:Expr):Expr
					{
						switch (e.expr)
						{
							case EVars(vars):
								for (v in vars)
									if (v.name == 'pixelRatio' && v.expr != null)
									{
										var old:Expr = v.expr;
										v.expr = macro @:pos(old.pos) flux.graphics.FluxRenderQuality.filterRatio($i{object}, $old);
										v.type = null;
										done = true;
									}
							default:
						}
						return haxe.macro.ExprTools.map(e, walk);
					}
					f.expr = walk(f.expr);
				default:
			}
		if (!done) Context.warning('SKEngine: esta versión de OpenFL no deja cambiar la calidad de los shaders.', Context.currentPos());
		return fields;
	}

	/**
	 * `OpenGLRenderer.__render`: el juego entero. `OpenGLRenderer.__scissorRect`: el recorte de las cámaras, que OpenFL calcula
	 * creyendo que la escala es siempre la de la ventana.
	 */
	public static function stage():Array<Field>
	{
		var fields:Array<Field> = Context.getBuildFields();
		var done:Bool = false;
		function clip(e:Expr):Expr
			return switch (e.expr)
			{
				case EConst(CIdent('__pixelRatio')): macro @:pos(e.pos) flux.graphics.FluxRenderQuality.clipRatio(this);
				default: haxe.macro.ExprTools.map(e, clip);
			}
		for (field in fields)
			switch (field)
			{
				case {name: '__render', kind: FFun(f)} if (f.args.length > 0 && f.expr != null):
					var object:String = f.args[0].name;
					var body:Expr = f.expr;
					f.expr = macro
					{
						$i{object} = flux.graphics.FluxRenderQuality.shrink(this, $i{object});
						$body;
					}
					done = true;
				case {name: '__scissorRect', kind: FFun(f)} if (f.expr != null):
					f.expr = clip(f.expr);
				default:
			}
		if (!done) Context.warning('SKEngine: esta versión de OpenFL no deja cambiar la resolución de dibujo.', Context.currentPos());
		return fields;
	}
}
#end
