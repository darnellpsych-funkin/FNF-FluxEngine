package flux.langs.mscript;

/*
 * mscript (https://github.com/chrisrink10/mscript), de Chris Rink, licencia Apache 2.0:
 * ver LICENSE-mscript.txt en esta carpeta.
 *
 * Flux Engine: dónde viven las variables @globales. En el original (como en M/MUMPS)
 * son una base de datos que no se borra al terminar el programa; su máquina virtual
 * nunca las implementó. Acá el intérprete solo usa esta interfaz: Flux las guarda por mod
 * (FluxMScript) y las pruebas usan MsMemoryStore.
 *
 * get devuelve el mismo valor vivo cada vez: si el script cambia @lista[0], la lista
 * guardada cambia (y se escribe en el disco con flush).
 */
interface MsStore
{
	function get(name:String):Dynamic;
	function set(name:String, value:Dynamic):Void;
	function remove(name:String):Void;
	function names():Array<String>;
	/** Escribe lo que cambió (en MsMemoryStore no hace nada). */
	function flush():Void;
}

class MsMemoryStore implements MsStore
{
	/** Los valores en celdas (ver MsCell: en hxcpp un Map<String, Dynamic> cambia los Int a Float). */
	var cells:Map<String, flux.langs.mscript.MsValues.MsCell> = new Map();

	public function new() {}

	public function get(name:String):Dynamic
	{
		var cell = cells.get(name);
		return cell != null ? cell.value : null;
	}

	public function set(name:String, value:Dynamic):Void
	{
		if (value == null)
			cells.remove(name);
		else
			cells.set(name, new flux.langs.mscript.MsValues.MsCell(value));
	}

	public function remove(name:String):Void
		cells.remove(name);

	public function names():Array<String>
	{
		var out:Array<String> = [for (k in cells.keys()) k];
		out.sort(Reflect.compare);
		return out;
	}

	public function flush():Void {}
}
