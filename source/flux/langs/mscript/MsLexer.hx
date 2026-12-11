package flux.langs.mscript;

/*
 * mscript (https://github.com/chrisrink10/mscript), de Chris Rink, licencia Apache 2.0:
 * ver LICENSE-mscript.txt en esta carpeta.
 *
 * Flux Engine: el lexer, hecho siguiendo lexer.c del original (los mismos símbolos,
 * palabras clave y reservadas, `$builtin`, `@global`, `:=`, `\`, `**`, `?.` y `?[`).
 * Cambios:
 * - Los textos entienden \n, \t, \r, \0, \\, \", \', \xHH y \u{...} (el original
 *   dejaba la barra adentro).
 * - El exponente de un número puede tener signo (1e-5).
 * - También hay comentarios de bloque, como en C (el original solo tiene //).
 * - Un entero que no entra en 32 bits es float, y 0xFFFFFFFF es -1 (como FlxColor).
 */
enum abstract MsTokType(Int)
{
	var TEof;
	var TNum;
	var TStr;
	var TIdent;
	/** `$nombre` (text sin el $) */
	var TBuiltin;
	/** `@nombre` (text sin el @) */
	var TGlobal;
	var TKeyword;
	/** Una palabra reservada del original (switch, class, while...) */
	var TReserved;
	/** Operadores y signos: ( ) [ ] { } , ; : . ?. ?[ ? := == ... */
	var TOp;
}

class MsToken
{
	public var type:MsTokType;
	/** El nombre, el texto (ya sin escapes), la palabra o el operador */
	public var text:String;
	/** Para TNum: Int, Float o MsFloat */
	public var num:Dynamic;
	public var line:Int;
	public var col:Int;

	public function new(type:MsTokType, text:String, line:Int, col:Int, ?num:Dynamic)
	{
		this.type = type;
		this.text = text;
		this.line = line;
		this.col = col;
		this.num = num;
	}

	public function toString():String
	{
		return switch (type)
		{
			case TEof: 'el final del archivo';
			case TStr: '"$text"';
			case TBuiltin: '$$' + text;
			case TGlobal: '@' + text;
			default: text;
		}
	}
}

class MsLexer
{
	public static final KEYWORDS:Array<String> = [
		'if', 'else', 'return', 'true', 'false', 'null', 'func', 'del', 'continue', 'break', 'import', 'var', 'in', 'is', 'for',
		'select'
	];

	public static final RESERVED:Array<String> = [
		'switch', 'error', 'goto', 'class', 'private', 'public', 'protected', 'yield', 'from', 'try', 'finally', 'do', 'and', 'or',
		'mut', 'const', 'async', 'await', 'repeat', 'until', 'while', 'except', 'num', 'str', 'bool', 'datetime', 'obj', 'as',
		'package', 'with', 'using', 'spawn', 'val', 'merge'
	];

	/** Los signos que cortan una palabra (los mismos de SYMBOLS en lexer.c) */
	static final SYMBOLS:String = "/*+-=)(&^%$#@![]{}\\|'\":;,.<>?`~ \t\n\r\x0C";

	static final OPS3:Array<String> = ['<<=', '>>='];
	static final OPS2:Array<String> = [
		':=', '==', '!=', '<=', '>=', '<<', '>>', '+=', '-=', '*=', '/=', '\\=', '%=', '&=', '|=', '^=', '&&', '||', '**', '?.', '?['
	];
	static final OPS1:String = '()[]{},;:.?+-*/\\%&|^~!<>';

	var src:String;
	var file:String;
	var pos:Int = 0;
	var line:Int = 1;
	var lineStart:Int = 0;

	public static function tokenize(src:String, ?file:String):Array<MsToken>
		return new MsLexer(src, file).run();

	function new(src:String, file:String)
	{
		this.src = LangText.stripBom(src != null ? src : '');
		this.file = file;
	}

	function fail(message:String, ?atLine:Int):LangError
		return new LangError(message, atLine != null ? atLine : line, file);

	inline function peek(offset:Int = 0):Int
		return pos + offset < src.length ? StringTools.fastCodeAt(src, pos + offset) : -1;

	static inline function isDigit(c:Int):Bool
		return c >= '0'.code && c <= '9'.code;

	static inline function isHex(c:Int):Bool
		return isDigit(c) || (c >= 'a'.code && c <= 'f'.code) || (c >= 'A'.code && c <= 'F'.code);

	static var symbolTable:Array<Bool>;

	/** Si la letra puede ir en un nombre: cualquier cosa que no sea un signo ni un espacio */
	static function isWord(c:Int):Bool
	{
		if (c < 0)
			return false;
		if (c >= 128)
			return true;
		if (symbolTable == null)
		{
			symbolTable = [for (i in 0...128) false];
			for (i in 0...SYMBOLS.length)
				symbolTable[StringTools.fastCodeAt(SYMBOLS, i)] = true;
		}
		return !symbolTable[c] && c >= 32;
	}

	function run():Array<MsToken>
	{
		var tokens:Array<MsToken> = [];
		while (true)
		{
			skipSpace();
			var col:Int = pos - lineStart + 1;
			var c:Int = peek();
			if (c < 0)
			{
				tokens.push(new MsToken(TEof, '', line, col));
				break;
			}
			tokens.push(next(c, col));
		}
		return tokens;
	}

	function skipSpace():Void
	{
		while (true)
		{
			var c:Int = peek();
			if (c == '\n'.code)
			{
				pos++;
				line++;
				lineStart = pos;
			}
			else if (c == ' '.code || c == '\t'.code || c == '\r'.code || c == 0x0C)
				pos++;
			else if (c == '/'.code && peek(1) == '/'.code)
			{
				while (peek() >= 0 && peek() != '\n'.code)
					pos++;
			}
			else if (c == '/'.code && peek(1) == '*'.code)
			{
				var startLine:Int = line;
				pos += 2;
				while (!(peek() == '*'.code && peek(1) == '/'.code))
				{
					if (peek() < 0)
						throw fail('Comentario /* sin cerrar', startLine);
					if (peek() == '\n'.code)
					{
						line++;
						lineStart = pos + 1;
					}
					pos++;
				}
				pos += 2;
			}
			else
				break;
		}
	}

	function next(c:Int, col:Int):MsToken
	{
		if (isDigit(c) || (c == '.'.code && isDigit(peek(1))))
			return number(col);
		if (c == '"'.code || c == "'".code)
			return string(c, col);
		if (c == '$'.code || c == '@'.code)
		{
			pos++;
			var name:String = word();
			if (name.length == 0)
				throw fail('Falta el nombre después de "${String.fromCharCode(c)}"');
			return new MsToken(c == '$'.code ? TBuiltin : TGlobal, name, line, col);
		}
		if (c == '#'.code || c == '`'.code)
			throw fail('No se puede usar "${String.fromCharCode(c)}" en mscript');
		if (c == '='.code && peek(1) != '='.code)
			throw fail('"=" solo no existe en mscript: para guardar un valor es ":=" y para comparar "=="');

		for (op in OPS3)
			if (src.substr(pos, 3) == op)
			{
				pos += 3;
				return new MsToken(TOp, op, line, col);
			}
		for (op in OPS2)
			if (src.substr(pos, 2) == op)
			{
				pos += 2;
				return new MsToken(TOp, op, line, col);
			}
		if (OPS1.indexOf(String.fromCharCode(c)) >= 0)
		{
			pos++;
			return new MsToken(TOp, String.fromCharCode(c), line, col);
		}

		var name:String = word();
		if (name.length == 0)
			throw fail('No se entiende "${String.fromCharCode(c)}"');
		if (KEYWORDS.indexOf(name) >= 0)
			return new MsToken(TKeyword, name, line, col);
		if (RESERVED.indexOf(name) >= 0)
			return new MsToken(TReserved, name, line, col);
		return new MsToken(TIdent, name, line, col);
	}

	function word():String
	{
		var start:Int = pos;
		while (isWord(peek()))
			pos++;
		return src.substring(start, pos);
	}

	function number(col:Int):MsToken
	{
		var start:Int = pos;
		if (peek() == '0'.code && (peek(1) == 'x'.code || peek(1) == 'X'.code))
		{
			pos += 2;
			var digits:Int = pos;
			while (isHex(peek()))
				pos++;
			var hex:String = src.substring(digits, pos);
			if (hex.length == 0)
				throw fail('Número hexadecimal sin dígitos');
			if (hex.length > 8)
				throw fail('Número hexadecimal muy grande: 0x$hex (como mucho 8 dígitos)');
			var value:Float = 0;
			for (i in 0...hex.length)
			{
				var d:Int = StringTools.fastCodeAt(hex, i);
				value = value * 16 + (isDigit(d) ? d - '0'.code : (d | 0x20) - 'a'.code + 10);
			}
			// 0xFFFFFFFF es -1, como un FlxColor
			if (value > 2147483647)
				value -= 4294967296.0;
			return new MsToken(TNum, src.substring(start, pos), line, col, Std.int(value));
		}

		// 3, 3.14, 3. y .5 (como en el original)
		var isFloat:Bool = false;
		while (isDigit(peek()))
			pos++;
		if (peek() == '.'.code)
		{
			isFloat = true;
			pos++;
			while (isDigit(peek()))
				pos++;
		}
		if (peek() == 'e'.code || peek() == 'E'.code)
		{
			var save:Int = pos;
			pos++;
			if (peek() == '+'.code || peek() == '-'.code)
				pos++;
			if (isDigit(peek()))
			{
				isFloat = true;
				while (isDigit(peek()))
					pos++;
			}
			else
				pos = save;
		}
		var text:String = src.substring(start, pos);
		if (isWord(peek()))
			throw fail('Número mal escrito: "$text${String.fromCharCode(peek())}"');
		var value:Float = Std.parseFloat(text);
		if (isFloat)
			return new MsToken(TNum, text, line, col, MsValues.mkFloat(value));
		return new MsToken(TNum, text, line, col, MsValues.mkInt(value));
	}

	function string(quote:Int, col:Int):MsToken
	{
		pos++;
		var buf:StringBuf = new StringBuf();
		while (true)
		{
			var c:Int = peek();
			if (c < 0 || c == '\n'.code || c == '\r'.code)
				throw fail('Texto sin cerrar (falta ${String.fromCharCode(quote)})');
			pos++;
			if (c == quote)
				break;
			if (c != '\\'.code)
			{
				buf.addChar(c);
				continue;
			}
			var e:Int = peek();
			pos++;
			switch (e)
			{
				case 'n'.code:
					buf.addChar('\n'.code);
				case 't'.code:
					buf.addChar('\t'.code);
				case 'r'.code:
					buf.addChar('\r'.code);
				case '0'.code:
					buf.addChar(0);
				case 'x'.code if (isHex(peek()) && isHex(peek(1))):
					buf.addChar(Std.parseInt('0x' + src.substr(pos, 2)));
					pos += 2;
				case 'u'.code if (peek() == '{'.code):
					var end:Int = src.indexOf('}', pos);
					var code:Null<Int> = end > pos + 1 ? Std.parseInt('0x' + src.substring(pos + 1, end)) : null;
					if (code == null)
						throw fail('Escape \\u{...} mal escrito');
					buf.addChar(code);
					pos = end + 1;
				case '\\'.code | '"'.code | "'".code:
					buf.addChar(e);
				default:
					if (e < 0)
						throw fail('Texto sin cerrar (falta ${String.fromCharCode(quote)})');
					// un escape que no existe queda como está
					buf.addChar('\\'.code);
					buf.addChar(e);
			}
		}
		return new MsToken(TStr, buf.toString(), line, col);
	}
}
