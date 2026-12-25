package flux.vm;

/** Lo que una máquina virtual le pide al engine (en Flux lo hace `flux.scripting.FluxVMScript`). */
interface FluxVMHost
{
	/** Algo que el script usa y no definió. `FluxVM.UNKNOWN` si no existe. */
	function vmGlobal(name:String):Dynamic;

	/** Ese valor no cambia (una clase, una función): el script lo puede guardar. */
	function vmIsFixed(name:String, value:Dynamic):Bool;

	/** Cambia un campo del juego (`health = 2`). false si no hay uno con ese nombre. */
	function vmAssign(name:String, value:Dynamic):Bool;

	/** Busca un archivo para `import` y `require`. null si no está. */
	function vmModule(name:String, from:String):FluxVMModule;

	/** `print` y `console.log`; `kind`: 0 normal, 1 aviso, 2 error. */
	function vmPrint(kind:Int, text:String):Void;

	/** El script espera ese evento (`on('beatHit', ...)`), aunque no tenga una función con ese nombre. */
	function vmListen(name:String):Void;

	/** Un error, con el texto de por dónde pasó. `where` es lo que se estaba llamando (null: un callback). */
	function vmError(message:String, trace:String, where:String):Void;
}

typedef FluxVMModule =
{
	var path:String;
	var code:String;
}
