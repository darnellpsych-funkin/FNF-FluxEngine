package flux.scripting;

#if (JAVASCRIPT_ALLOWED || PYTHON_ALLOWED)
import flux.vm.FluxVM;
import flux.vm.FluxVMHost;

using StringTools;

/**
 * Lo que comparten los lenguajes que corren en su propia máquina virtual (JavaScript y Python): buscan los nombres
 * cuando el script los usa (FluxScope) y le piden al juego cada campo y cada función (flux.vm.FluxVM).
 */
class FluxVMScript extends FluxScript implements FluxVMHost
{
	public var vm(default, null):FluxVM;
	public var scope(default, null):FluxScope;

	public function new(origin:String, code:String, parent:Dynamic, machine:Int, reserved:Array<String>)
	{
		super(origin, code);
		scope = new FluxScope(this, reserved);
		scope.parent = parent;
		FluxVMBridges.init();
		vm = new FluxVM(machine, this);
	}

	override public function usesPreset():Bool
		return false;

	override public function wantsCount():Bool
		return true;

	override public function execute():Bool
		return executeCode(code);

	/** Qué es el código: un script, o un módulo con import y export. */
	function modeOf(code:String):Int
		return FluxVM.SCRIPT;

	override public function executeCode(newCode:String):Bool
	{
		if (!active || newCode == null)
			return false;
		var ok:Bool = vm.run(origin, newCode, modeOf(newCode), 'cargar');
		if (ok)
			returnValue = vm.result;
		checkClose();
		return ok;
	}

	/** Lo que espera con on('evento') y waitBeat(). Con onUpdate avanzan los timers. */
	var listening:Map<String, Bool> = ['onUpdate' => true];

	override public function exists(name:String):Bool
		return active && (listening.exists(name) || vm.hasFunction(name));

	override public function call(name:String, ?args:Array<Dynamic>):Dynamic
	{
		if (!active || name == null)
			return null;
		var value:Dynamic = null;
		var listeners:Dynamic = null; // las de on('beatHit', función)
		if (vm.callGlobal('__event', [name, args != null ? args[0] : null], name))
			listeners = vm.result;
		if (active && vm.callGlobal(name, args, name))
			value = vm.result;
		if (active && listeners != null)
			for (listener in (listeners : Array<Dynamic>))
			{
				var other:Dynamic = Reflect.callMethod(null, listener, args != null ? args : []);
				if (other != null)
					value = other;
			}
		if (active)
			vm.jobs();
		checkClose();
		return value;
	}

	function checkClose():Void
		if (scope.closeRequested && active)
			destroy();

	override public function set(name:String, value:Dynamic):Void
		if (active)
			vm.set(name, value);

	override public function get(name:String):Dynamic
	{
		var value:Dynamic = active ? vm.get(name) : null;
		return value == FluxVM.UNKNOWN ? null : value;
	}

	/** El menú (o el substate) del script. null: el que esté abierto. */
	override public function setParentInstance(parent:Dynamic):Void
		scope.parent = parent;

	override public function destroy():Void
	{
		if (!active)
			return;
		super.destroy();
		vm.destroy();
		scope.destroy();
	}

	// ------------------------------------------------------------------
	// Lo que pide la máquina virtual
	// ------------------------------------------------------------------

	public function vmGlobal(name:String):Dynamic
	{
		if (!active)
			return FluxVM.UNKNOWN;
		var value:Dynamic = scope.find(name);
		return value == FluxScope.UNKNOWN ? FluxVM.UNKNOWN : value;
	}

	public function vmIsFixed(name:String, value:Dynamic):Bool
		return scope.isFixed(name, value);

	public function vmAssign(name:String, value:Dynamic):Bool
		return active && scope.assign(name, value);

	/** Un archivo de `import` o `require`: al lado del que lo pide, en `scripts/` o en la carpeta del mod. */
	public function vmModule(name:String, from:String):FluxVMModule
	{
		var path:String = null;
		if (from != null && from.length > 0 && from != origin)
		{
			var folder:String = haxe.io.Path.directory(from);
			for (extension in [''].concat(scope.extensions))
			{
				var near:String = haxe.io.Path.normalize(haxe.io.Path.join([folder, name + extension]));
				if (FluxScopeHooks.fileExists(near))
				{
					path = near;
					break;
				}
			}
		}
		if (path == null)
			path = scope.findFile(name, scope.extensions);
		return path != null ? {path: path, code: FluxScope.readFile(path)} : null;
	}

	public function vmPrint(kind:Int, text:String):Void
	{
		switch (kind)
		{
			case 1: FluxScript.onWarning(this, text);
			case 2: FluxScript.onError(this, text);
			default: FluxLangScript.printHandler(this, text);
		}
	}

	public function vmListen(name:String):Void
		listening.set(name, true);

	public function vmError(message:String, trace:String, where:String):Void
	{
		var start:String = where == null ? 'Error en un callback: ' : (where == 'cargar' ? 'Error al cargar: ' : 'Error en $where: ');
		error(start + placeOf(trace) + translate(message != null ? message : 'error'));
	}

	/** `línea 12: ` (con el archivo, si no es el del script). */
	function placeOf(trace:String):String
		return '';

	/** El mensaje, en español. */
	function translate(message:String):String
		return message;

	/** `no existe "makeSprit" (¿quisiste decir "makeSprite"?)`. */
	function unknownName(name:String):String
	{
		var near:String = active ? scope.suggest(name) : null;
		return 'no existe "$name"' + (near != null ? ' (¿quisiste decir "$near"?)' : '');
	}

	function placeAt(file:String, line:String):String
		return (file != origin ? '$file, ' : '') + 'línea $line: ';
}
#end
