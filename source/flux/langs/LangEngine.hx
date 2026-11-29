package flux.langs;

/**
 * Lo que tiene que tener el intérprete de un lenguaje propio de Flux para que
 * FluxLangScript lo pueda usar como script del juego.
 */
interface LangEngine
{
	/** El objeto cuyos campos el script usa directo (el estado del juego), o null. */
	var parent:Dynamic;

	/** Dónde van los print(...) del script. */
	var printHandler:String->Void;

	/** Los errores que no cortan nada (un callback que llamó el juego y falló). */
	var errorHandler:String->Void;

	/** Los avisos (algo que no se puede usar en Flux, por ejemplo). */
	var warningHandler:String->Void;

	/** Lee y ejecuta código (las variables y funciones de antes se mantienen). Tira LangError si falla. */
	function run(code:String, origin:String):Dynamic;

	/** Una variable global del script (lo que pone el preset: game, FlxG, debugPrint...). */
	function setGlobal(name:String, value:Dynamic):Void;

	function getGlobal(name:String):Dynamic;

	/** Si el script tiene una función con ese nombre (onCreate, onUpdate...). */
	function hasFunction(name:String):Bool;

	/** Llama a una función del script con valores de Haxe. Tira LangError si falla. */
	function callFunction(name:String, args:Array<Dynamic>):Dynamic;

	function dispose():Void;
}
