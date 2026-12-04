package flux.scripting;

#if FSCRIPT_ALLOWED
import flux.langs.LangText;
import flux.langs.fscript.FsInterp;

/**
 * Scripts `.fss` (y `.fssg`, los globales): FScript, el lenguaje tipo F#/ML de Magnus
 * Opera (https://github.com/FScriptLang/FScript, MIT), hecho de cero en Haxe para Flux
 * (source/flux/langs/fscript).
 *
 *   let mutable golpes = 0
 *   let onBeatHit beat =
 *       golpes <- golpes + 1
 *       if golpes % 4 = 0 then game.camGame.zoom <- game.camGame.zoom + 0.03 else ()
 *
 * Los objetos del juego se usan con `.` (game.boyfriend.x) y se cambian con `<-`, y las
 * funciones y clases de Haxe se llaman con una tupla, como en F#: FlxSprite(10.0, 20.0).
 */
class FluxFScript extends FluxLangScript
{
	public var interp(default, null):FsInterp;

	public function new(origin:String, code:String, ?parent:Dynamic)
	{
		interp = new FsInterp();
		super(origin, code, interp, 'FScript');
		interp.parent = parent;
		interp.importHandler = function(path:String, from:String) {
			// al lado del archivo que importa (como en FScript) o en los mods
			var file:String = LangText.findIgnoreCase(haxe.io.Path.directory(from), path);
			if (file == null)
				file = FluxHxsPreset.findFile(path);
			return file != null ? {file: haxe.io.Path.normalize(file), code: LangText.read(file)} : null;
		};
	}
}
#end
