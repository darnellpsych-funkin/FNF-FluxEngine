package flux.scripting;

#if MSCRIPT_ALLOWED
import flixel.util.FlxSave;
import flux.langs.LangText;
import flux.langs.mscript.MsInterp;
import flux.langs.mscript.MsLib.MsJson;
import flux.langs.mscript.MsStore;
import flux.langs.mscript.MsValues.MsCell;

/**
 * Scripts `.mscript` (y `.mscriptg`, los globales): mscript, el lenguaje de Chris Rink
 * (https://github.com/chrisrink10/mscript, Apache 2.0) parecido a Go, JavaScript y Python,
 * hecho de cero en Haxe para Flux (source/flux/langs/mscript). El original no terminó su
 * máquina virtual: Flux completa las funciones, listas, objetos, import y las @globales.
 *
 *   var golpes := 0;
 *   func onBeatHit() {
 *       golpes += 1;
 *       if golpes % 4 == 0 { game.camGame.zoom += 0.03; }
 *   }
 *
 * Las @globales (@record := 100;) se guardan por mod y siguen ahí la próxima vez que se
 * abre el juego, como la base de datos de M/MUMPS que inspiró a mscript.
 */
class FluxMScript extends FluxLangScript
{
	public var interp(default, null):MsInterp;

	public function new(origin:String, code:String, ?parent:Dynamic)
	{
		interp = new MsInterp();
		super(origin, code, interp, 'MScript');
		interp.parent = parent;
		interp.store = new FluxMScriptStore(this);
		interp.importHandler = function(path:String, from:String) {
			// import a.b; -> a/b.mscript al lado del archivo que importa, o en los mods
			var file:String = from != null ? LangText.findIgnoreCase(haxe.io.Path.directory(from), path) : null;
			if (file == null)
				file = FluxHxsPreset.findFile(path);
			if (file == null)
				file = FluxHxsPreset.findFile('scripts/' + path);
			var code:String = file != null ? LangText.read(file) : null;
			return code != null ? {file: haxe.io.Path.normalize(file), code: code} : null;
		};
	}
}

/**
 * Las @globales de un script: las de su mod (todos los .mscript del mod ven las mismas).
 * Se buscan recién cuando se usan, porque el mod del script se sabe después de crearlo.
 */
class FluxMScriptStore implements MsStore
{
	var script:FluxScript;
	var store:FluxModStore;

	public function new(script:FluxScript)
		this.script = script;

	function mod():FluxModStore
	{
		if (store == null)
			store = FluxModStore.of(script.modFolder);
		return store;
	}

	public function get(name:String):Dynamic
		return mod().get(name);

	public function set(name:String, value:Dynamic):Void
		mod().set(name, value);

	public function remove(name:String):Void
		mod().remove(name);

	public function names():Array<String>
		return mod().names();

	public function flush():Void
		if (store != null)
			store.flush();
}

/**
 * Las @globales de un mod, guardadas con FlxSave (como initSaveData de Psych) en JSON,
 * para no perder el orden de los objetos ni si un número es float. Se escriben al cerrar
 * el script (fin de la canción o del menú), con $save() y al cerrar el juego.
 */
class FluxModStore extends MsMemoryStore
{
	static var stores:Map<String, FluxModStore> = new Map();
	static var exitHooked:Bool = false;

	var save:FlxSave;
	var dirty:Bool = false;

	public static function of(modFolder:String):FluxModStore
	{
		var key:String = modFolder != null && modFolder.length > 0 ? modFolder : 'global';
		var store:FluxModStore = stores.get(key);
		if (store == null)
		{
			store = new FluxModStore(key);
			stores.set(key, store);
		}
		if (!exitHooked && lime.app.Application.current != null)
		{
			exitHooked = true;
			lime.app.Application.current.onExit.add(function(_) for (s in stores) s.flush());
		}
		return store;
	}

	function new(key:String)
	{
		super();
		save = new FlxSave();
		try
		{
			// el nombre de la carpeta del mod, sin lo que no puede ir en un nombre de archivo
			save.bind('mscript', CoolUtil.getSavePath() + '/mscript/' + ~/[^A-Za-z0-9_\-]/g.replace(key, '_'));
			var data:Dynamic = save.data.globals;
			if (data != null)
				for (name in Reflect.fields(data))
				{
					try
					{
						cells.set(name, new MsCell(MsJson.decode(Reflect.field(data, name))));
					}
					catch (e:Dynamic)
						trace('[MScript] No se pudo leer @$name de $key: $e');
				}
		}
		catch (e:Dynamic)
			trace('[MScript] No se pudieron cargar las @globales de $key: $e');
	}

	override public function get(name:String):Dynamic
	{
		// se puede cambiar por adentro (@lista[0] := 1), así que hay que volver a escribirla
		if (cells.exists(name))
			dirty = true;
		return super.get(name);
	}

	override public function set(name:String, value:Dynamic):Void
	{
		dirty = true;
		super.set(name, value);
	}

	override public function remove(name:String):Void
	{
		dirty = true;
		super.remove(name);
	}

	override public function flush():Void
	{
		if (!dirty || save == null)
			return;
		dirty = false;
		try
		{
			var data:Dynamic = {};
			for (name => cell in cells)
				Reflect.setField(data, name, MsJson.encode(cell.value));
			save.data.globals = data;
			save.flush();
		}
		catch (e:Dynamic)
			trace('[MScript] No se pudieron guardar las @globales: $e');
	}
}
#end
