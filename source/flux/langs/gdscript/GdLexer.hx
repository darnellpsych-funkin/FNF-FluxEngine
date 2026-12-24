package flux.langs.gdscript;

/*
 * GDScript, el lenguaje de Godot Engine (https://godotengine.org), hecho de cero en Haxe para
 * Flux siguiendo su documentación. Godot Engine es de Juan Linietsky, Ariel Manzur y los que
 * colaboran en Godot (licencia MIT); Flux no trae código de Godot.
 *
 * El lexer. En GDScript la sangría decide qué hay adentro de cada bloque, pero no cuenta
 * adentro de un paréntesis (salvo en el cuerpo de una lambda), así que acá cada token solo
 * anota si empieza una línea y con cuánta sangría: el parser decide qué hacer con eso.
 */
enum abstract GdTok(Int)
{
	var TEof;

	/** El final de la línea (lo inventa el parser cuando la línea termina de verdad). */
	var TEol;

	var TName;
	var TKeyword;

	/** Un número: `value` es Int, o Float en los que tienen punto o no entran en 32 bits. */
	var TNum;

	var TStr;

	/** `$Nodo/Hijo`: `text` es la ruta. */
	var TNode;

	/** `@export`, `@onready`...: `text` es el nombre sin la arroba. */
	var TAnnotation;

	var TOp;
}

class GdToken
{
	public var type:GdTok;
	public var text:String;
	public var value:Dynamic;

	/** Se escribió con punto o con exponente (5.0): es un float aunque no tenga decimales. */
	public var isFloat:Bool = false;

	public var line:Int;

	/** Es lo primero de su línea. */
	public var nl:Bool = false;

	/** La sangría de su línea, en columnas. */
	public var indent:Int = 0;

	/** Está pegado al token anterior (para distinguir `%Nombre` de `a % b`). */
	public var glued:Bool = false;

	public function new(type:GdTok, text:String, line:Int, ?value:Dynamic)
	{
		this.type = type;
		this.text = text;
		this.line = line;
		this.value = value;
	}

	/** Para los errores. */
	public function toString():String
	{
		return switch (type)
		{
			case TEof: 'el final del archivo';
			case TEol: 'el final de la línea';
			case TStr: '"$text"';
			case TNode: '$$' + text;
			case TAnnotation: '@' + text;
			default: '"$text"';
		}
	}
}

class GdLexer
{
	static final KEYWORDS:Map<String, Bool> = [
		for (word in [
			'if', 'elif', 'else', 'for', 'while', 'match', 'break', 'continue', 'pass', 'return', 'class', 'class_name', 'extends', 'is', 'in', 'as', 'self',
			'super', 'signal', 'func', 'static', 'const', 'enum', 'var', 'breakpoint', 'preload', 'await', 'yield', 'assert', 'and', 'or', 'not', 'true',
			'false', 'null'
		])
			word => true
	];

	/** De más largo a más corto. */
	static final OPS:Array<String> = [
		'**=', '<<=', '>>=', '...', '**', '+=', '-=', '*=', '/=', '%=', '&=', '|=', '^=', '==', '!=', '<=', '>=', '<<', '>>', '&&', '||', '->', ':=', '..',
		'+', '-', '*', '/', '%', '&', '|', '^', '~', '!', '=', '<', '>', '(', ')', '[', ']', '{', '}', ',', ';', ':', '.'
	];

	/** Una tabulación avanza hasta el próximo múltiplo de esto. */
	static inline var TAB:Int = 4;

	var src:String;
	var pos:Int = 0;
	var line:Int = 1;
	var indent:Int = 0;
	var tokens:Array<GdToken> = [];

	/** El próximo token empieza una línea. */
	var fresh:Bool = true;

	function new(src:String)
		this.src = src;

	public static function tokenize(src:String):Array<GdToken>
	{
		var lexer:GdLexer = new GdLexer(LangText.stripBom(src));
		lexer.run();
		return lexer.tokens;
	}

	function fail(message:String, ?at:Int):LangError
		return new LangError(message, at != null ? at : line);

	inline function peek(offset:Int = 0):Int
		return StringTools.fastCodeAt(src, pos + offset);

	/** La letra que está a `offset`, o '' al final. */
	inline function charAt(offset:Int = 0):String
		return src.charAt(pos + offset);

	static inline function isDigit(c:Int):Bool
		return c >= '0'.code && c <= '9'.code;

	static inline function isLetter(c:Int):Bool
		return (c >= 'a'.code && c <= 'z'.code) || (c >= 'A'.code && c <= 'Z'.code) || c == '_'.code || c > 127; // (ñ, á...)

	inline function atEnd():Bool
		return pos >= src.length;

	function add(type:GdTok, text:String, start:Int, startLine:Int, ?value:Dynamic):GdToken
	{
		var token:GdToken = new GdToken(type, text, startLine, value);
		token.nl = fresh;
		token.indent = indent;
		token.glued = !fresh && start > 0 && !isBlank(StringTools.fastCodeAt(src, start - 1));
		fresh = false;
		tokens.push(token);
		return token;
	}

	static inline function isBlank(c:Int):Bool
		return c == ' '.code || c == '\t'.code || c == '\n'.code || c == '\r'.code;

	function run():Void
	{
		readIndent();
		while (!atEnd())
		{
			var c:Int = peek();
			if (c == '\n'.code)
			{
				pos++;
				line++;
				fresh = true;
				readIndent();
			}
			else if (c == ' '.code || c == '\t'.code || c == '\r'.code || c == 0xFEFF || c == 0xA0 || c == 0x200B)
				pos++;
			else if (c == '#'.code)
				skipComment();
			else if (c == '\\'.code)
				continueLine();
			else if (isDigit(c) || (c == '.'.code && isDigit(peek(1)) && !afterName()))
				readNumber();
			else if (c == '"'.code || c == "'".code)
				readString(pos, false);
			else if ((c == '&'.code || c == '^'.code) && (peek(1) == '"'.code || peek(1) == "'".code) && !afterValue())
			{
				pos++; // &"StringName" y ^"NodePath": acá son textos comunes
				readString(pos - 1, false);
			}
			else if (c == 'r'.code && (peek(1) == '"'.code || peek(1) == "'".code))
			{
				pos++;
				readString(pos - 1, true);
			}
			else if (isLetter(c))
				readName();
			else if (c == '$'.code)
				readNode();
			else if (c == '@'.code)
				readAnnotation();
			else
				readOp();
		}
		var end:GdToken = new GdToken(TEof, '', line);
		end.nl = true;
		tokens.push(end);
	}

	function readIndent():Void
	{
		indent = 0;
		while (!atEnd())
		{
			var c:Int = peek();
			if (c == ' '.code)
				indent++;
			else if (c == '\t'.code)
				indent += TAB - indent % TAB;
			else
				break;
			pos++;
		}
	}

	function skipComment():Void
		while (!atEnd() && peek() != '\n'.code)
			pos++;

	/** Una barra al final de la línea: sigue en la de abajo. */
	function continueLine():Void
	{
		pos++;
		while (!atEnd() && (peek() == ' '.code || peek() == '\t'.code || peek() == '\r'.code))
			pos++;
		if (!atEnd() && peek() == '#'.code)
			skipComment();
		if (atEnd())
			return;
		if (peek() != '\n'.code)
			throw fail('Después de "\\" no puede ir nada más en la línea');
		pos++;
		line++;
	}

	/** El token anterior es un nombre, un número, un ) o un ]: lo que sigue es un operador. */
	function afterValue():Bool
	{
		if (fresh || tokens.length == 0)
			return false;
		var last:GdToken = tokens[tokens.length - 1];
		return switch (last.type)
		{
			case TName | TNum | TStr | TNode: true;
			case TKeyword: last.text == 'self' || last.text == 'true' || last.text == 'false' || last.text == 'null';
			case TOp: last.text == ')' || last.text == ']' || last.text == '}';
			default: false;
		}
	}

	/** `a.5` no es un número (pero `[.5]` sí). */
	inline function afterName():Bool
		return afterValue() && pos > 0 && !isBlank(StringTools.fastCodeAt(src, pos - 1));

	function readName():Void
	{
		var start:Int = pos;
		while (!atEnd() && (isLetter(peek()) || isDigit(peek())))
			pos++;
		var word:String = src.substring(start, pos);
		add(KEYWORDS.exists(word) ? TKeyword : TName, word, start, line);
	}

	function readNumber():Void
	{
		var start:Int = pos;
		var first:Int = peek();
		var second:Int = pos + 1 < src.length ? peek(1) : 0;
		if (first == '0'.code && (second == 'x'.code || second == 'X'.code))
		{
			pos += 2;
			add(TNum, 'hex', start, line, radix(16, ~/^[0-9a-fA-F]$/));
			return;
		}
		if (first == '0'.code && (second == 'b'.code || second == 'B'.code))
		{
			pos += 2;
			add(TNum, 'bin', start, line, radix(2, ~/^[01]$/));
			return;
		}

		var text:StringBuf = new StringBuf();
		var isFloat:Bool = false;
		digits(text);
		if (!atEnd() && peek() == '.'.code && charAt(1) != '.')
		{
			isFloat = true;
			pos++;
			text.add('.');
			digits(text);
		}
		if (!atEnd() && (peek() == 'e'.code || peek() == 'E'.code))
		{
			var sign:Bool = charAt(1) == '+' || charAt(1) == '-';
			var digit:String = charAt(sign ? 2 : 1);
			if (digit != '' && isDigit(digit.charCodeAt(0)))
			{
				isFloat = true;
				text.add('e');
				pos++;
				if (sign)
				{
					text.add(charAt());
					pos++;
				}
				digits(text);
			}
		}
		if (!atEnd() && isLetter(peek()))
			throw fail('El número "${src.substring(start, pos + 1)}" está mal escrito');

		var written:String = text.toString();
		if (StringTools.startsWith(written, '.'))
			written = '0$written';
		if (StringTools.endsWith(written, '.'))
			written += '0';
		var number:Float = Std.parseFloat(written);
		var token:GdToken = add(TNum, src.substring(start, pos), start, line);
		token.isFloat = isFloat;
		// (los enteros de Godot tienen 64 bits: los que no entran en 32 quedan como float)
		if (!isFloat && Math.abs(number) <= 2147483647)
			token.value = Std.int(number);
		else
			token.value = number;
	}

	/** Los dígitos que siguen, sin los `_`. */
	function digits(out:StringBuf):Void
	{
		while (!atEnd() && (isDigit(peek()) || peek() == '_'.code))
		{
			if (peek() != '_'.code)
				out.addChar(peek());
			pos++;
		}
	}

	function radix(base:Int, valid:EReg):Int
	{
		var value:Int = 0;
		var count:Int = 0;
		while (!atEnd() && (charAt() == '_' || valid.match(charAt())))
		{
			if (charAt() != '_')
			{
				value = value * base + Std.parseInt('0x' + charAt());
				count++;
			}
			pos++;
		}
		if (count == 0 || (!atEnd() && (isLetter(peek()) || isDigit(peek()))))
			throw fail('El número está mal escrito');
		return value;
	}

	function readString(start:Int, raw:Bool):Void
	{
		var startLine:Int = line;
		var quote:String = charAt();
		var long:Bool = src.substr(pos, 3) == quote + quote + quote;
		var close:String = long ? quote + quote + quote : quote;
		pos += close.length;
		var text:StringBuf = new StringBuf();
		while (true)
		{
			if (atEnd() || (!long && peek() == '\n'.code))
				throw fail('Falta cerrar un texto con ' + close, startLine);
			if (src.substr(pos, close.length) == close)
			{
				pos += close.length;
				break;
			}
			var c:Int = peek();
			if (c == '\\'.code)
			{
				if (raw)
				{
					// en r"..." la barra queda, pero \" no cierra el texto
					text.addChar(c);
					pos++;
					if (!atEnd() && peek() == quote.charCodeAt(0))
					{
						text.addChar(peek());
						pos++;
					}
				}
				else
					escape(text);
				continue;
			}
			if (c == '\n'.code)
				line++;
			if (c != '\r'.code)
				text.addChar(c);
			pos++;
		}
		add(TStr, text.toString(), start, startLine);
	}

	function escape(out:StringBuf):Void
	{
		pos++;
		var c:String = charAt();
		pos++;
		switch (c)
		{
			case 'n': out.add('\n');
			case 't': out.add('\t');
			case 'r': out.add('\r');
			case 'a': out.addChar(7);
			case 'b': out.addChar(8);
			case 'f': out.addChar(12);
			case 'v': out.addChar(11);
			case '"' | "'" | '\\': out.add(c);
			case 'u' | 'U':
				var count:Int = c == 'u' ? 4 : 6;
				var hex:String = src.substr(pos, count);
				if (hex.length < count || !~/^[0-9a-fA-F]+$/.match(hex))
					throw fail('Después de "\\$c" van $count números hexadecimales');
				pos += count;
				out.addChar(Std.parseInt('0x$hex'));
			case '\r':
				if (charAt() == '\n')
					pos++;
				line++;
			case '\n':
				line++; // la línea sigue abajo
			default:
				throw fail('"\\$c" no existe en un texto (para escribir "\\" se pone "\\\\")');
		}
	}

	/** `$Nodo`, `$Nodo/Hijo`, `$"Nombre con espacios"`, `$%Unico` */
	function readNode():Void
	{
		var start:Int = pos;
		pos++;
		if (charAt() == '"' || charAt() == "'")
		{
			readString(start, false);
			tokens[tokens.length - 1].type = TNode;
			return;
		}
		var from:Int = pos;
		while (true)
		{
			// una parte: Nombre, %Nombre, . o ..
			var part:Int = pos;
			if (charAt() == '.')
				pos += charAt(1) == '.' ? 2 : 1;
			else
			{
				if (charAt() == '%')
					pos++;
				while (!atEnd() && (isLetter(peek()) || isDigit(peek())))
					pos++;
			}
			if (pos == part)
				throw fail('Después de "$$" va el nombre de un objeto');
			if (charAt() != '/')
				break;
			pos++;
		}
		add(TNode, src.substring(from, pos), start, line);
	}

	function readAnnotation():Void
	{
		var start:Int = pos;
		pos++;
		var from:Int = pos;
		while (!atEnd() && (isLetter(peek()) || isDigit(peek())))
			pos++;
		if (pos == from)
			throw fail('Después de "@" va un nombre (@export, @onready...)');
		add(TAnnotation, src.substring(from, pos), start, line);
	}

	function readOp():Void
	{
		for (op in OPS)
		{
			if (src.substr(pos, op.length) == op)
			{
				add(TOp, op, pos, line);
				pos += op.length;
				return;
			}
		}
		throw fail('No se entiende "${charAt()}"');
	}
}
