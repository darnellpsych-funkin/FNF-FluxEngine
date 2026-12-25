package flux.vm;

import haxe.macro.Expr;
#if macro
import haxe.io.Path;
import haxe.macro.Context;
#end

/**
 * Le agrega a `FluxVMNative` el `@:buildXml` que compila las máquinas virtuales dentro del juego (`native/fluxvm.xml`).
 * hxcpp necesita la ruta completa de la carpeta: sale de donde está este archivo.
 */
class FluxVMBuild
{
	#if macro
	public static function inject():Array<Field>
	{
		var folder:String = Path.directory(sys.FileSystem.fullPath(Context.resolvePath('flux/vm/FluxVMBuild.hx')));
		var dir:String = Path.addTrailingSlash(Path.normalize(Path.join([folder, 'native'])));
		var xml:String = '<set name="FLUXVM_PATH" value="$dir" />\n';
		#if JAVASCRIPT_ALLOWED xml += '<set name="FLUXVM_JAVASCRIPT" value="1" />\n'; #end
		#if PYTHON_ALLOWED xml += '<set name="FLUXVM_PYTHON" value="1" />\n'; #end
		#if ANGELSCRIPT_ALLOWED xml += '<set name="FLUXVM_ANGELSCRIPT" value="1" />\n'; #end
		xml += '<include name="$' + '{FLUXVM_PATH}fluxvm.xml" />';
		Context.getLocalClass().get().meta.add(':buildXml', [macro $v{xml}], Context.currentPos());
		return null;
	}
	#end
}
