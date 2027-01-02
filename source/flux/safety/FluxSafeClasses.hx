package flux.safety;

#if sys
import haxe.io.Bytes;
import haxe.io.BytesInput;
import haxe.io.BytesOutput;
import haxe.io.Input;
import haxe.io.Output;
import sys.io.File;
import sys.io.Process;

/**
 * Flux Engine: las clases de Haxe que tocan la computadora, como las ven los scripts (ver FluxFileGuard).
 *
 * `Type.resolveClass` es la puerta por la que todos los lenguajes (HScript, FluxScript, Lua, AngelScript, Python...) llegan
 * a las clases del juego. FluxSafeTypeMacro hace que pase primero por `swap`: un script que pide `sys.io.File` recibe
 * `FluxSafeFile`, con las mismas funciones. El código del juego usa las clases de siempre, sin pasar por acá.
 */
class FluxSafeClasses
{
	// (se arman la primera vez: otras clases llaman a Type.resolveClass antes de que existan las variables de esta)
	static var swaps:Map<String, Dynamic>;
	static var hides:Map<String, Bool>;

	/** La clase que recibe un script en lugar de `name`; null si es la misma de siempre. */
	public static function swap(name:String):Dynamic
	{
		if (name == null) return null;
		if (swaps == null)
			swaps = ['sys.io.File' => FluxSafeFile, 'sys.FileSystem' => FluxSafeFileSystem, 'sys.io.Process' => FluxSafeProcess, 'Sys' => FluxSafeSys];
		return swaps.get(name);
	}

	/** true si un script no puede usar esa clase: otras formas de llegar a los archivos o de cargar un .dll, y las de esta carpeta. */
	public static function hidden(name:String):Bool
	{
		if (name == null) return false;
		if (StringTools.startsWith(name, 'flux.safety.')) return true;
		if (hides == null)
			hides = ['openfl.filesystem.File' => true, 'openfl.filesystem.FileStream' => true, 'cpp.Lib' => true, 'cpp.Prime' => true, 'lime.system.CFFI' => true];
		return hides.exists(name) && FluxFileGuard.safe;
	}
}

/** `sys.io.File` para los scripts. */
@:keep
class FluxSafeFile
{
	static function need(what:String, path:String):Void
		if (!FluxFileGuard.check(what, path)) throw 'Could not read file $path'; // (como si no existiera)

	public static function getContent(path:String):String
	{
		need(FluxFileGuard.READ, path);
		return File.getContent(path);
	}

	public static function getBytes(path:String):Bytes
	{
		need(FluxFileGuard.READ, path);
		return File.getBytes(path);
	}

	/** Devuelve false si no se pudo (en Haxe no devuelve nada). */
	public static function saveContent(path:String, content:String):Bool
	{
		if (!FluxFileGuard.check(FluxFileGuard.WRITE, path)) return false;
		File.saveContent(path, content);
		return true;
	}

	public static function saveBytes(path:String, bytes:Bytes):Bool
	{
		if (!FluxFileGuard.check(FluxFileGuard.WRITE, path)) return false;
		File.saveBytes(path, bytes);
		return true;
	}

	public static function read(path:String, binary:Bool = true):Input
	{
		need(FluxFileGuard.READ, path);
		return File.read(path, binary);
	}

	// si no se puede, lo que se escribe no va a ningún lado: el script sigue
	public static function write(path:String, binary:Bool = true):Output
		return FluxFileGuard.check(FluxFileGuard.WRITE, path) ? File.write(path, binary) : new BytesOutput();

	public static function append(path:String, binary:Bool = true):Output
		return FluxFileGuard.check(FluxFileGuard.WRITE, path) ? File.append(path, binary) : new BytesOutput();

	public static function update(path:String, binary:Bool = true):Output
		return FluxFileGuard.check(FluxFileGuard.WRITE, path) ? File.update(path, binary) : new BytesOutput();

	public static function copy(srcPath:String, dstPath:String):Void
	{
		need(FluxFileGuard.READ, srcPath);
		if (FluxFileGuard.check(FluxFileGuard.WRITE, dstPath)) File.copy(srcPath, dstPath);
	}
}

/** `sys.FileSystem` para los scripts. */
@:keep
class FluxSafeFileSystem
{
	public static function exists(path:String):Bool
		return FluxFileGuard.allowed(FluxFileGuard.LIST, path) && sys.FileSystem.exists(path);

	public static function isDirectory(path:String):Bool
		return exists(path) && sys.FileSystem.isDirectory(path);

	public static function readDirectory(path:String):Array<String>
		return FluxFileGuard.check(FluxFileGuard.LIST, path) ? sys.FileSystem.readDirectory(path) : [];

	public static function stat(path:String):sys.FileStat
	{
		if (!FluxFileGuard.check(FluxFileGuard.LIST, path)) throw 'Could not stat $path';
		return sys.FileSystem.stat(path);
	}

	public static function fullPath(relPath:String):String
		return sys.FileSystem.fullPath(relPath);

	public static function absolutePath(relPath:String):String
		return sys.FileSystem.absolutePath(relPath);

	public static function createDirectory(path:String):Void
		if (FluxFileGuard.check(FluxFileGuard.WRITE, path)) sys.FileSystem.createDirectory(path);

	/** Devuelve false si no se pudo (en Haxe no devuelve nada). */
	public static function deleteFile(path:String):Bool
	{
		if (!FluxFileGuard.check(FluxFileGuard.DELETE, path)) return false;
		sys.FileSystem.deleteFile(path);
		return true;
	}

	public static function deleteDirectory(path:String):Void
		if (FluxFileGuard.check(FluxFileGuard.DELETE, path)) sys.FileSystem.deleteDirectory(path);

	public static function rename(path:String, newPath:String):Void
		if (FluxFileGuard.check(FluxFileGuard.DELETE, path) && FluxFileGuard.check(FluxFileGuard.WRITE, newPath)) sys.FileSystem.rename(path, newPath);
}

/** `Sys` para los scripts: igual, menos los comandos y cambiar la carpeta del juego. */
@:keep
class FluxSafeSys
{
	public static function command(cmd:String, ?args:Array<String>):Int
		return FluxFileGuard.check(FluxFileGuard.RUN, cmd) ? Sys.command(cmd, args) : 1;

	public static function setCwd(path:String):Void
		if (FluxFileGuard.check(FluxFileGuard.RUN, 'Sys.setCwd')) Sys.setCwd(path);

	public static function print(v:Dynamic):Void Sys.print(v);
	public static function println(v:Dynamic):Void Sys.println(v);
	public static function args():Array<String> return Sys.args();
	public static function getEnv(s:String):String return Sys.getEnv(s);
	public static function putEnv(s:String, v:Null<String>):Void Sys.putEnv(s, v);
	public static function environment():Map<String, String> return Sys.environment();
	public static function sleep(seconds:Float):Void Sys.sleep(seconds);
	public static function setTimeLocale(loc:String):Bool return Sys.setTimeLocale(loc);
	public static function getCwd():String return Sys.getCwd();
	public static function systemName():String return Sys.systemName();
	public static function exit(code:Int):Void Sys.exit(code);
	public static function time():Float return Sys.time();
	public static function cpuTime():Float return Sys.cpuTime();
	public static function programPath():String return Sys.programPath();
	public static function executablePath():String return Sys.programPath();
	public static function getChar(echo:Bool):Int return Sys.getChar(echo);
	public static function stdin():Input return Sys.stdin();
	public static function stdout():Output return Sys.stdout();
	public static function stderr():Output return Sys.stderr();
}

/** `sys.io.Process` para los scripts. Con el modo seguro no abre nada y se porta como un programa que terminó con error. */
@:keep
class FluxSafeProcess
{
	public var stdout(default, null):Input;
	public var stderr(default, null):Input;
	public var stdin(default, null):Output;

	var process:Process = null;

	public function new(cmd:String, ?args:Array<String>, ?detached:Bool)
	{
		if (FluxFileGuard.check(FluxFileGuard.RUN, cmd))
		{
			process = new Process(cmd, args, detached);
			stdout = process.stdout;
			stderr = process.stderr;
			stdin = process.stdin;
			return;
		}
		stdout = new BytesInput(Bytes.alloc(0));
		stderr = new BytesInput(Bytes.alloc(0));
		stdin = new BytesOutput();
	}

	public function getPid():Int return process != null ? process.getPid() : 0;
	public function exitCode(block:Bool = true):Null<Int> return process != null ? process.exitCode(block) : 1;
	public function close():Void if (process != null) process.close();
	public function kill():Void if (process != null) process.kill();
}
#end
