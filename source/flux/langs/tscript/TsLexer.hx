package flux.langs.tscript;

import flux.langs.LangError;
import flux.langs.LangText;

enum TsToken
{
	TId(name:String);
	TKeyword(name:String);
	TInt(value:Int);
	TReal(value:Float);
	TStr(value:String);
	/** Operadores, agrupaciones y separadores: `+`, `//=`, `(`, `;`... */
	TOp(op:String);
	TEof;
}

/** Lee el código de TScript y lo separa en tokens (con su línea). */
class TsLexer
{
	public static var KEYWORDS(default, null):Array<String> = [
		'and', 'break', 'case', 'catch', 'class', 'const', 'constructor', 'continue', 'default', 'do', 'else', 'enum', 'export', 'false', 'for',
		'from', 'function', 'if', 'import', 'include', 'module', 'namespace', 'not', 'null', 'operator', 'or', 'private', 'protected', 'public',
		'return', 'static', 'super', 'switch', 'then', 'this', 'throw', 'true', 'try', 'use', 'var', 'while', 'xor'
	];

	static var OPERATORS(default, null):Array<String> = [
		'//=', '==', '!=', '<=', '>=', '+=', '-=', '*=', '/=', '%=', '^=', '//', '+', '-', '*', '/', '%', '^', '<', '>', '=', ':', ',', '.', ';', '(',
		')', '[', ']', '{', '}'
	];

	public var tokens(default, null):Array<TsToken> = [];
	public var lines(default, null):Array<Int> = [];

	var code:String;
	var pos:Int = 0;
	var line:Int = 1;
	var file:String;

	public function new(code:String, ?file:String)
	{
		this.code = LangText.stripBom(code);
		this.file = file;
		read();
	}

	function fail(message:String):Dynamic
		throw new LangError(message, line, file);

	inline function peek(offset:Int = 0):Int
		return pos + offset < code.length ? StringTools.fastCodeAt(code, pos + offset) : -1;

	function add(token:TsToken, at:Int):Void
	{
		tokens.push(token);
		lines.push(at);
	}

	function read():Void
	{
		while (true)
		{
			skipSpaceAndComments();
			if (pos >= code.length)
				break;
			var c:Int = peek();
			var start:Int = line;
			if (isLetter(c) || c == '_'.code)
			{
				var begin:Int = pos;
				while (pos < code.length && (isLetter(peek()) || isDigit(peek()) || peek() == '_'.code))
					pos++;
				var word:String = code.substring(begin, pos);
				add(KEYWORDS.indexOf(word) >= 0 ? TKeyword(word) : TId(word), start);
			}
			else if (isDigit(c))
				readNumber(start);
			else if (c == '"'.code)
				add(TStr(readString()), start);
			else
			{
				var found:String = null;
				for (op in OPERATORS)
					if (code.substr(pos, op.length) == op)
					{
						found = op;
						break;
					}
				if (found == null)
					fail('Carácter inesperado: "${String.fromCharCode(c)}"');
				pos += found.length;
				add(TOp(found), start);
			}
		}
		add(TEof, line);
	}

	function skipSpaceAndComments():Void
	{
		while (pos < code.length)
		{
			var c:Int = peek();
			if (c == '\n'.code)
			{
				line++;
				pos++;
			}
			else if (c == ' '.code || c == '\t'.code || c == '\r'.code)
				pos++;
			else if (c == '#'.code)
			{
				if (peek(1) == '*'.code)
				{
					// #* comentario de varias líneas *#
					var startLine:Int = line;
					pos += 2;
					while (true)
					{
						if (pos >= code.length)
							throw new LangError('Falta cerrar el comentario #* ... *#', startLine, file);
						if (peek() == '*'.code && peek(1) == '#'.code)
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
					while (pos < code.length && peek() != '\n'.code)
						pos++;
			}
			else
				break;
		}
	}

	function readNumber(start:Int):Void
	{
		var begin:Int = pos;
		while (isDigit(peek()))
			pos++;
		var isReal:Bool = false;
		if (peek() == '.'.code && isDigit(peek(1)))
		{
			isReal = true;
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
				isReal = true;
				while (isDigit(peek()))
					pos++;
			}
			else
				pos = save;
		}
		var text:String = code.substring(begin, pos);
		if (isReal)
			add(TReal(Std.parseFloat(text)), start);
		else
		{
			var value:Float = Std.parseFloat(text);
			if (value > 2147483647)
				fail('El número $text es demasiado grande para un Integer');
			add(TInt(Std.parseInt(text)), start);
		}
	}

	function readString():String
	{
		pos++; // "
		var buf:StringBuf = new StringBuf();
		while (true)
		{
			if (pos >= code.length || peek() == '\n'.code)
				fail('Falta cerrar el texto con "');
			var c:Int = peek();
			pos++;
			if (c == '"'.code)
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
				case '\\'.code:
					buf.addChar('\\'.code);
				case '"'.code:
					buf.addChar('"'.code);
				case 'r'.code:
					buf.addChar('\r'.code);
				case 'n'.code:
					buf.addChar('\n'.code);
				case 't'.code:
					buf.addChar('\t'.code);
				case 'f'.code:
					buf.addChar(12);
				case 'b'.code:
					buf.addChar(8);
				case '/'.code:
					buf.addChar('/'.code);
				case 'u'.code:
					var hex:String = code.substr(pos, 4);
					var value:Null<Int> = Std.parseInt('0x' + hex);
					if (hex.length < 4 || value == null)
						fail('Escape \\u inválido');
					pos += 4;
					buf.addChar(value);
				default:
					fail('Escape inválido: \\${String.fromCharCode(e)}');
			}
		}
		return buf.toString();
	}

	static inline function isLetter(c:Int):Bool
		return (c >= 'a'.code && c <= 'z'.code) || (c >= 'A'.code && c <= 'Z'.code);

	static inline function isDigit(c:Int):Bool
		return c >= '0'.code && c <= '9'.code;
}
