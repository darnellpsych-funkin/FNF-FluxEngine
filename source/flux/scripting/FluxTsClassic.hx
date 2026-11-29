package flux.scripting;

#if TSCRIPT_ALLOWED
import flux.langs.LangText;
import flux.langs.tsclassic.TssInterp;

/**
 * Scripts `.tss` (y `.tssg`, los globales): TScript clásico, el lenguaje tipo C de
 * Kevery (TScriptVM y TSCompiler, 2004-2005), hecho de cero en Haxe para Flux
 * (source/flux/langs/tsclassic).
 *
 *   int golpes = 0;
 *   void onBeatHit(int beat) {
 *       golpes++;
 *       if (golpes % 4 == 0)
 *           game.camGame.zoom += 0.03;
 *   }
 *
 * Además de lo de TScript (int, char, bool, string, object, array, #include, #define,
 * goto...), en Flux hay `float`, los objetos del juego con `.` y las clases de Haxe se
 * llaman como funciones: `object s = FlxSprite(10, 20);`.
 */
class FluxTsClassic extends FluxLangScript
{
	public var interp(default, null):TssInterp;

	public function new(origin:String, code:String, ?parent:Dynamic)
	{
		interp = new TssInterp();
		super(origin, code, interp, 'TScript clásico');
		interp.parent = parent;
		var dir:String = haxe.io.Path.directory(origin);
		interp.includeHandler = function(path:String):String {
			// al lado del script (sin importar mayúsculas, como en Windows) o en los mods
			var file:String = LangText.findIgnoreCase(dir, path);
			if (file == null)
				file = FluxHxsPreset.findFile(path);
			return file != null ? LangText.read(file) : null;
		};
	}
}
#end
