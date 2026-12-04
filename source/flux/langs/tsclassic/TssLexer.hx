package flux.langs.tsclassic;

import flux.langs.LangError;
import flux.langs.LangText;

enum TssToken
{
	TId(name:String);
	TInt(value:Int);
	TFloat(value:Float);
	TChar(code:Int);
	TStr(value:String);
	TOp(op:String);
	TEof;
}

/**
 * El lexer de TScript clásico (el de Kevery, 2004-2005) con su preprocesador:
 * `#include "archivo"` (una sola vez por archivo) y `#define NOMBRE valor`.
 * Los encabezados del sistema (stddef.tsh, string.tsh, array.tsh...) ya vienen
 * en Flux y no hace falta tenerlos.
 */
class TssLexer
{
	/** Los encabezados que trae el sistema de TScript (Flux ya tiene lo que declaran). */
	public static var SYSTEM_HEADERS(default, null):Array<String> = [
		'stddef.tsh', 'string.tsh', 'array.tsh', 'tsdef.tsh', 'tsfdext.tsh', 'tsfdusr.tsh'
	];

	static var OPERATORS(default, null):Array<String> = [
		'::', '++', '--', '+=', '-=', '*=', '/=', '%=', '&=', '|=', '==', '!=', '<=', '>=', '&&', '||', '+', '-', '*', '/', '%', '=', '<', '>', '!', '&',
		'|', '(', ')', '{', '}', '[', ']', ',', ';', ':', '.', '?'
	];

	public var tokens(default, null):Array<TssToken> = [];
	public var lines(default, null):Array<Int> = [];
	public var files(default, null):Array<String> = [];

	/** Lo que hace `#include`: devuelve el código del archivo (o null). */
	var includeHandler:String->String;

	var macros:Map<String, Array<TssToken>> = new Map<String, Array<TssToken>>();
	var included:Map<String, Bool> = new Map<String, Bool>();

	public function new(code:String, file:String, ?includeHandler:String->String)
	{
		this.includeHandler = includeHandler;
		// lo de stddef.tsh
		define('INFINITE_POSITIVE', [TInt(2147483647)]);
		define('INFINITE_NEGATIVE', [TInt(-2147483647 - 1)]);
		define('KEY_ESC', [TInt(27)]);
		define('KEY_ENTER', [TInt(13)]);
		define('KEY_SPACE', [TInt(32)]);
		for (c in ['e', 'd', 's', 'f', 'h', 'y', 'j', 'k', '0', '1', '2', '3', '4', '5', '6', '7', '8', '9'])
			define('KEY_' + c, [TChar(StringTools.fastCodeAt(c, 0))]);
		define('UNIT_CHAR_CNT', [TInt(5)]);
		define('SZMSG_SUBSCRIPTOUTOFRANGE', [TStr('Error: array subscript out of range')]);
		define('SZMSG_STRING_UNINIT', [TStr('Error: array uninitialized')]);
		included.set(file.toLowerCase(), true);
		lexFile(LangText.stripBom(code), file);
		tokens.push(TEof);
		lines.push(lines.length > 0 ? lines[lines.length - 1] : 1);
		files.push(file);
	}

	function define(name:String, value:Array<TssToken>):Void
		macros.set(name, value);

	function lexFile(code:String, file:String):Void
	{
		var pos:Int = 0;
		var line:Int = 1;
		var length:Int = code.length;
		var atLineStart:Bool = true;

		inline function peek(offset:Int = 0):Int
			return pos + offset < length ? StringTools.fastCodeAt(code, pos + offset) : -1;

		function fail(message:String):Dynamic
			throw new LangError(message, line, file);

		function emit(token:TssToken, at:Int, depth:Int = 0):Void
		{
			switch (token)
			{
				case TId(name) if (macros.exists(name)):
					if (depth > 20)
						throw new LangError('#define $name se usa a sí mismo', at, file);
					for (t in macros.get(name))
						emit(t, at, depth + 1);
					return;
				default:
			}
			tokens.push(token);
			lines.push(at);
			files.push(file);
		}

		function readEscape():Int
		{
			var c:Int = peek();
			pos++;
			return switch (c)
			{
				case 'n'.code: '\n'.code;
				case 't'.code: '\t'.code;
				case 'r'.code: '\r'.code;
				case '0'.code: 0;
				case 'a'.code: 7;
				case 'b'.code: 8;
				case 'f'.code: 12;
				case 'v'.code: 11;
				default: c; // \\ \' \" y cualquier otro
			}
		}

		/** Un token (o null si no hay más en la línea, para los #define). */
		function readToken(stopAtNewline:Bool):TssToken
		{
			while (pos < length)
			{
				var c:Int = peek();
				if (c == '\n'.code)
				{
					if (stopAtNewline)
						return null;
					line++;
					pos++;
					atLineStart = true;
				}
				else if (c == ' '.code || c == '\t'.code || c == '\r'.code)
					pos++;
				else if (c == '\\'.code && (peek(1) == '\n'.code || (peek(1) == '\r'.code && peek(2) == '\n'.code)))
				{
					// una línea que sigue en la siguiente (en los #define)
					pos += peek(1) == '\r'.code ? 3 : 2;
					line++;
				}
				else if (c == '/'.code && peek(1) == '/'.code)
					while (pos < length && peek() != '\n'.code)
						pos++;
				else if (c == '/'.code && peek(1) == '*'.code)
				{
					var startLine:Int = line;
					pos += 2;
					while (true)
					{
						if (pos >= length)
							throw new LangError('Falta cerrar el comentario /* ... */', startLine, file);
						if (peek() == '*'.code && peek(1) == '/'.code)
						{
							pos += 2;
							break;
						}
						if (peek() == '\n'.code)
							line++;
						pos++;
					}
				}
				else
					break;
			}
			if (pos >= length)
				return null;
			var c:Int = peek();
			if (isLetter(c) || c == '_'.code)
			{
				var begin:Int = pos;
				while (pos < length && (isLetter(peek()) || isDigit(peek()) || peek() == '_'.code))
					pos++;
				return TId(code.substring(begin, pos));
			}
			if (isDigit(c))
			{
				var begin:Int = pos;
				if (c == '0'.code && (peek(1) == 'x'.code || peek(1) == 'X'.code))
				{
					pos += 2;
					while (isHex(peek()))
						pos++;
					return TInt(Std.parseInt(code.substring(begin, pos)));
				}
				while (isDigit(peek()))
					pos++;
				var isFloat:Bool = false;
				if (peek() == '.'.code && isDigit(peek(1)))
				{
					isFloat = true;
					pos++;
					while (isDigit(peek()))
						pos++;
				}
				var text:String = code.substring(begin, pos);
				if (isFloat)
					return TFloat(Std.parseFloat(text));
				var value:Float = Std.parseFloat(text);
				if (value > 2147483648.0)
					fail('El número $text es demasiado grande para un int');
				// 2147483648 solo sirve con un "-" adelante: queda como el int más chico
				return TInt(value == 2147483648.0 ? -2147483648 : Std.parseInt(text));
			}
			if (c == '\''.code)
			{
				pos++;
				var value:Int = peek();
				pos++;
				// '\n' y compañía (pero '\' es la barra misma)
				if (value == '\\'.code && peek() != '\''.code)
					value = readEscape();
				if (peek() != '\''.code)
					fail('Falta cerrar el carácter con \'');
				pos++;
				return TChar(value);
			}
			if (c == '"'.code)
			{
				// como en TScript, la barra \ dentro de un texto es una letra más (no hay escapes)
				pos++;
				var begin:Int = pos;
				while (true)
				{
					if (pos >= length || peek() == '\n'.code)
						fail('Falta cerrar el texto con "');
					if (peek() == '"'.code)
						break;
					pos++;
				}
				var text:String = code.substring(begin, pos);
				pos++;
				return TStr(text);
			}
			for (op in OPERATORS)
				if (code.substr(pos, op.length) == op)
				{
					pos += op.length;
					return TOp(op);
				}
			return fail('Carácter inesperado: "${String.fromCharCode(c)}"');
		}

		while (pos < length)
		{
			var c:Int = peek();
			if (c == '\n'.code)
			{
				line++;
				pos++;
				atLineStart = true;
				continue;
			}
			if (c == ' '.code || c == '\t'.code || c == '\r'.code)
			{
				pos++;
				continue;
			}
			if (c == '#'.code && atLineStart)
			{
				// las directivas: # al principio de la línea
				pos++;
				var directive:TssToken = readToken(true);
				var name:String = switch (directive)
				{
					case TId(n): n;
					default: fail('Directiva inválida después de #');
				}
				switch (name)
				{
					case 'include':
						var path:String = switch (readToken(true))
						{
							case TStr(s): s;
							default: fail('#include necesita el nombre del archivo entre comillas');
						}
						include(path, line, file);
					case 'define':
						var macroName:String = switch (readToken(true))
						{
							case TId(n): n;
							default: fail('#define necesita un nombre');
						}
						var value:Array<TssToken> = [];
						while (true)
						{
							var t:TssToken = readToken(true);
							if (t == null)
								break;
							value.push(t);
						}
						define(macroName, value);
					case 'undef':
						switch (readToken(true))
						{
							case TId(n): macros.remove(n);
							default:
						}
					default:
						fail('Directiva desconocida: #$name');
				}
				// lo que quede de la línea
				while (pos < length && peek() != '\n'.code)
					pos++;
				continue;
			}
			atLineStart = false;
			var token:TssToken = readToken(true);
			if (token != null)
				emit(token, line);
		}
	}

	function include(path:String, line:Int, file:String):Void
	{
		var key:String = path.toLowerCase();
		var base:String = key.substr(key.lastIndexOf('/') + 1);
		if (SYSTEM_HEADERS.indexOf(base) >= 0 || included.exists(key))
			return;
		included.set(key, true);
		var code:String = includeHandler != null ? includeHandler(path) : null;
		if (code == null)
			throw new LangError('#include: no existe "$path"', line, file);
		lexFile(code, path);
	}

	static inline function isLetter(c:Int):Bool
		return (c >= 'a'.code && c <= 'z'.code) || (c >= 'A'.code && c <= 'Z'.code);

	static inline function isDigit(c:Int):Bool
		return c >= '0'.code && c <= '9'.code;

	static inline function isHex(c:Int):Bool
		return isDigit(c) || (c >= 'a'.code && c <= 'f'.code) || (c >= 'A'.code && c <= 'F'.code);
}
