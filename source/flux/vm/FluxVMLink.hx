package flux.vm;

/** Une un objeto del juego con el objeto de la clase del script que hereda de él (`class Jefe extends FlxSprite`). */
@:keep
class FluxVMLink
{
	public var vm(default, null):FluxVM;

	/** El objeto del script (0: todavía no, o ya no). */
	public var ref:Int = 0;

	var methods:Map<String, Bool> = new Map();

	public function new(vm:FluxVM, names:Array<Dynamic>)
	{
		this.vm = vm;
		if (names != null)
			for (name in names)
				methods.set(Std.string(name), true);
	}

	/** El script tiene ese método, y no el juego. */
	public inline function has(name:String):Bool
		return ref > 0 && methods.exists(name) && !vm.closed;

	public function call(name:String, args:Array<Dynamic>):Dynamic
		return vm.callMethodOfRef(ref, name, args);

	/** El objeto del juego se destruyó. */
	public function release():Void
	{
		if (ref > 0)
			vm.freeRef(ref);
		ref = 0;
	}
}

/** Las clases que hace FluxVMBridgeMacro. */
interface IFluxVMObject
{
	var __fluxLink:FluxVMLink;

	/** El método de la clase del juego, aunque el script tenga otro con ese nombre. */
	function __fluxSuper(name:String, args:Array<Dynamic>):Dynamic;
}
