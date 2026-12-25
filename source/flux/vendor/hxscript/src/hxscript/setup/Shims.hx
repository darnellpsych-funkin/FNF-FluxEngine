package hxscript.setup;

import hxscript.Config;

/** Registers real closures for members that have no runtime form. Run from `Boot`, at startup. */
class Shims {
	/** What was registered, for the setup report. */
	public static var registered:Array<String> = [];

	/** Registers every shim the libraries in this build need. Safe to call more than once. */
	public static function register():Void {
		if (registered.length > 0)
			return;

		hxscript.lib.stdlib.Shims.register();

		// Flux: sin los de python, ceramic y flixel 6.2 (los engines Flux usan versiones anteriores)
	}

	/**
	 * Registers one shim and remembers it.
	 *
	 * @param key `<fully.qualified.Owner>.<method>`.
	 * @param shim Receives the receiver and the call arguments.
	 */
	public static function set(key:String, shim:(o:Dynamic, args:Array<Dynamic>) -> Dynamic):Void {
		Config.callShims.set(key, shim);
		registered.push(key);
	}
}
