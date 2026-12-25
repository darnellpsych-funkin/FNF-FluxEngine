package flux.vm;

/**
 * Algo del script que en Haxe no es nada conocido: un objeto de una clase del script, un generador, una fecha... Al
 * volver al script es el mismo.
 */
@:keep
class FluxVMValue
{
	public var vm(default, null):FluxVM;
	public var ref(default, null):Int;

	public function new(vm:FluxVM, ref:Int)
	{
		this.vm = vm;
		this.ref = ref;
	}

	public function get(name:String):Dynamic
		return vm.fieldOfRef(ref, name);

	public function set(name:String, value:Dynamic):Void
		vm.setFieldOfRef(ref, name, value);

	public function call(name:String, ?args:Array<Dynamic>):Dynamic
		return vm.callMethodOfRef(ref, name, args);

	public function toString():String
		return vm.textOfRef(ref);
}
