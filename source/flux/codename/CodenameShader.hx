package flux.codename;

#if FLUX_CODENAME_SCRIPTS
import openfl.display.BitmapData;
import shaders.ErrorHandledShader.ErrorHandledRuntimeShader;

using StringTools;

// (En su propio archivo, y sin importarla desde los demás: la macro de los shaders de OpenFL se enreda con las de RuleScript si se
// carga antes de tiempo.)

/**
 * `new CustomShader('nombre')`: `shaders/<nombre>.frag` y `.vert` del mod. Sus números se cambian como campos
 * (`shader.iTime = 5`). Con los shaders apagados en las opciones no hace nada.
 */
@:keep
class CodenameShader extends ErrorHandledRuntimeShader
{
	/** Lo que puso el script, para cuando el shader no tiene ese número. */
	var values:Map<String, Dynamic> = new Map<String, Dynamic>();

	/** `FunkinShader.fromFile('nombre')` */
	public static function fromFile(name:String, ?_:Dynamic):CodenameShader
		return new CodenameShader(name);

	public function new(?name:String, ?_:Dynamic)
	{
		super(name, source(name, 'frag'), source(name, 'vert'));
	}

	static function source(name:String, extension:String):String
	{
		if (name == null || !ClientPrefs.data.shaders) return null;
		if (name.contains('#pragma') || name.contains('void main')) return extension == 'frag' ? name : null; // new FunkinShader(código)
		var path:String = FluxCodename.find('shaders/$name.$extension');
		if (path == null) return null;
		var text:String = File.getContent(path);
		// las ayudas de Codename para los shaders de una cámara
		if (text.contains('textureCam') || text.contains('getCamPos') || text.contains('camToOg'))
			text = text.replace('#pragma header',
				'#pragma header\n#define textureCam flixel_texture2D\nvec2 getCamPos(vec2 pos) { return pos; }\nvec2 camToOg(vec2 pos) { return pos; }\nvec4 _camSize = vec4(0.0);\n');
		return text;
	}

	public function hget(name:String):Dynamic
	{
		var parameter:Dynamic = Reflect.field(data, name);
		if (parameter == null) return values.get(name);
		var value:Array<Dynamic> = parameter.value;
		if (value == null) return parameter.input;
		return value.length == 1 ? value[0] : value;
	}

	public function hset(name:String, value:Dynamic):Dynamic
	{
		var parameter:Dynamic = Reflect.field(data, name);
		if (parameter == null) values.set(name, value);
		else if (Std.isOfType(value, BitmapData)) parameter.input = value;
		else parameter.value = Std.isOfType(value, Array) ? value : [value];
		return value;
	}

	/** Si es un número del shader (los demás campos son los de siempre). */
	public function owns(name:String):Bool
		return Reflect.hasField(data, name) || values.exists(name);
}
#end
