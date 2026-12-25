package flux.graphics;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
#end

/**
 * Flux: en el juego compilado, Lime le pasa mal a la placa de video un shader que tenga un acento, una ñ o cualquier otro signo
 * que no sea del inglés, aunque esté en un comentario: llega solo la primera letra, y no compila (`unexpected '/'`).
 *
 * Con esto (`Project.xml` lo agrega a la clase de Lime que manda los shaders) esos signos se cambian antes por un guion bajo.
 */
class FluxShaderText
{
	#if macro
	public static function build():Array<Field>
	{
		var fields:Array<Field> = Context.getBuildFields();
		for (field in fields)
		{
			if (field.name != 'shaderSource') continue;
			switch (field.kind)
			{
				case FFun(func):
					var body:Expr = func.expr;
					func.expr = macro {
						source = flux.graphics.FluxShaderText.ascii(source);
						$body;
					};
				default:
			}
		}
		return fields;
	}
	#else
	public static function ascii(text:Null<String>):Null<String>
	{
		if (text == null) return null;
		var clean:Null<StringBuf> = null;
		for (i in 0...text.length)
		{
			var code:Int = StringTools.fastCodeAt(text, i);
			if (code < 128)
			{
				if (clean != null) clean.addChar(code);
				continue;
			}
			if (clean == null)
			{
				clean = new StringBuf();
				for (k in 0...i) clean.addChar(StringTools.fastCodeAt(text, k));
			}
			clean.addChar('_'.code);
		}
		return clean == null ? text : clean.toString();
	}
	#end
}
