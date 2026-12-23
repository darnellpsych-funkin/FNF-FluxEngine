package flux.scripting;

#if TSCRIPT_ALLOWED
import flux.langs.tscript.TsInterp;
import flux.langs.tscript.TsLib;
import flixel.util.FlxSave;

/**
 * Scripts `.tscript` (y `.tscriptg`, los globales): TScript, el lenguaje para aprender a
 * programar de Tobias Glasmachers (https://github.com/TGlas/tscript, MIT), hecho de cero
 * en Haxe para Flux (source/flux/langs/tscript).
 *
 *   var vueltas = 0;
 *   function onBeatHit(beat) {
 *       if beat % 4 == 0 then game.camGame.zoom += 0.03;
 *   }
 *   class Estrella {
 *       public: var sprite;
 *       constructor(x, y) { sprite = FlxSprite(x, y); sprite.makeGraphic(20, 20); add(sprite); }
 *   }
 *
 * Los objetos del juego se usan con `.` (game.boyfriend.x), las clases de Haxe se llaman
 * como funciones para crear objetos (FlxSprite(10, 20)), y save/load guardan los datos
 * en el archivo de guardado de Flux.
 */
class FluxTScript extends FluxLangScript
{
	public var interp(default, null):TsInterp;

	static var storageReady:Bool = false;

	/** Lo que el preset de Flux pone y TScript ya tiene con otro significado. */
	static var SKIP:Array<String> = ['Type', 'Std'];

	public function new(origin:String, code:String, ?parent:Dynamic)
	{
		interp = new TsInterp();
		super(origin, code, interp, 'TScript');
		interp.parent = parent;
		interp.includeHandler = function(path:String):String {
			var file:String = FluxHxsPreset.findFile(path);
			if (file == null && !StringTools.endsWith(path, '.tscript'))
				file = FluxHxsPreset.findFile(path + '.tscript');
			return file != null ? flux.FluxFiles.getContent(file) : null;
		};
		setupStorage();
	}

	override public function set(name:String, value:Dynamic):Void
	{
		if (SKIP.contains(name))
			return;
		super.set(name, value);
	}

	/** save/load/exists/listKeys usan el archivo de guardado de Flux ("tscript"). */
	static function setupStorage():Void
	{
		if (storageReady)
			return;
		storageReady = true;
		var save:FlxSave = new FlxSave();
		save.bind('tscript', CoolUtil.getSavePath());
		var stored:Dynamic = save.data.storage;
		if (stored != null && Std.isOfType(stored, haxe.ds.StringMap))
			TsLib.storage = cast stored;
		TsLib.onSave = function() {
			save.data.storage = TsLib.storage;
			save.flush();
		};
	}
}
#end
