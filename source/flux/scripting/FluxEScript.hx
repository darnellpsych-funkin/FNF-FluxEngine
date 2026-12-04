package flux.scripting;

#if ESCRIPT_ALLOWED
import flux.langs.LangText;
import flux.langs.escript.EsInterp;

/**
 * Scripts `.escript` (y `.escriptg`, los globales): EScript, el lenguaje de Claudius Jähn
 * (https://github.com/EScript, MIT), hecho de cero en Haxe para Flux
 * (source/flux/langs/escript): el mismo parser, compilador a instrucciones y máquina de
 * EScript 0.7.2, con su librería (Std, JSON, Math...).
 *
 *   static golpes = 0;
 *   GLOBALS.onBeatHit := fn(beat){
 *       golpes++;
 *       if(golpes % 4 == 0) game.camGame.zoom += 0.03;
 *   };
 *
 * EScript no tiene closures: las variables `var` de arriba no se ven adentro de las
 * funciones (por eso se usa `static` o GLOBALS), igual que en el EScript original.
 */
class FluxEScript extends FluxLangScript
{
	public var interp(default, null):EsInterp;

	public function new(origin:String, code:String, ?parent:Dynamic)
	{
		interp = new EsInterp();
		super(origin, code, interp, 'EScript');
		interp.parent = parent;
		interp.loadHandler = function(name:String, from:String) {
			// como el path, al lado del archivo que lo pide o en los mods
			var file:String = null;
			if (sys.FileSystem.exists(name) && !sys.FileSystem.isDirectory(name))
				file = name;
			if (file == null && from != null)
				file = LangText.findIgnoreCase(haxe.io.Path.directory(from), name);
			if (file == null)
				file = FluxHxsPreset.findFile(name);
			var code:String = file != null ? LangText.read(file) : null;
			return code != null ? {file: haxe.io.Path.normalize(file), code: code} : null;
		};
	}
}
#end
