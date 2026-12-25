package hxscript.setup;

/**
 * Lo que un script puede usar en `#if`.
 *
 * Flux: el original guarda dentro del juego todas las opciones con las que se compiló (también las rutas de esa computadora);
 * acá van solo las que sirven en un script.
 */
class Defines {
	public static var compilerDefines(default, never):Map<String, Dynamic> = [
		'FLUX_ENGINE' => '1',
		#if FLUX_SLICE 'FLUX_SLICE' => '1', #end
		#if desktop 'desktop' => '1', #end
		#if mobile 'mobile' => '1', #end
		#if windows 'windows' => '1', #end
		#if linux 'linux' => '1', #end
		#if mac 'mac' => '1', #end
		#if android 'android' => '1', #end
		#if cpp 'cpp' => '1', #end
		#if sys 'sys' => '1', #end
		#if debug 'debug' => '1', #end
		#if flixel 'flixel' => haxe.macro.Compiler.getDefine('flixel'), #end
		'haxe' => haxe.macro.Compiler.getDefine('haxe')
	];

	/**
	 * Merges the compiler defines into a map without overwriting existing keys.
	 *
	 * @param map The map to fill in.
	 * @return The same map, with any missing defines added.
	 */
	public static function appendCompilerDefines(map:Map<String, Dynamic>):Map<String, Dynamic> {
		for (k => v in compilerDefines) {
			if (!map.exists(k))
				map.set(k, v);
		}

		return map;
	}
}
