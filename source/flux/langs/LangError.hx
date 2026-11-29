package flux.langs;

/**
 * Un error de uno de los lenguajes propios de Flux (TScript, FScript, EScript...),
 * con el archivo y la línea donde pasó.
 */
class LangError
{
	public var message(default, null):String;
	public var line(default, null):Int;
	public var file(default, null):String;

	public function new(message:String, line:Int = 0, ?file:String)
	{
		this.message = message;
		this.line = line;
		this.file = file;
	}

	/** El mismo error con el archivo (si no tenía). */
	public function withFile(file:String):LangError
		return this.file != null ? this : new LangError(message, line, file);

	public function toString():String
	{
		var where:String = '';
		if (file != null && file.length > 0)
			where = file + ':';
		if (line > 0)
			where += line + ':';
		return where.length > 0 ? '$where $message' : message;
	}

	/** El texto de cualquier error (LangError, String, haxe.Exception...). */
	public static function text(e:Dynamic):String
	{
		if (e == null)
			return 'error';
		if (Std.isOfType(e, LangError))
			return (cast e : LangError).toString();
		if (Std.isOfType(e, haxe.Exception))
			return (cast e : haxe.Exception).message;
		return Std.string(e);
	}
}
