package flux.langs.escript;

/**
 * Los tokens de EScript (como el Tokenizer de EScript 0.7.2).
 */
enum EsTok
{
	TNum(value:Float);
	TStr(value:String);
	TIdent(name:String);
	/** `$nombre` (un Identifier). */
	TValueId(name:String);
	TBool(value:Bool);
	TVoid;
	/** if, else, do, while, break, static, var, continue, return, exit, foreach, as, for, switch, try, catch, throw, yield, namespace */
	TControl(name:String);
	/** Operadores, también `new`, `fn` y `_-` (el menos unario). */
	TOp(op:String);
	TSemi;
	TLBrace;
	TRBrace;
	TLParen;
	TRParen;
	TComma;
	TLBracket;
	TRBracket;
	TColon;
	TEof;
}

class EsToken
{
	public var tok:EsTok;
	public var line:Int;
	public var pos:Int;

	public function new(tok:EsTok, line:Int, pos:Int)
	{
		this.tok = tok;
		this.line = line;
		this.pos = pos;
	}
}

class EsLexer
{
	static final CONTROLS:Array<String> = [
		'if', 'else', 'do', 'while', 'break', 'static', 'var', 'continue', 'return', 'exit', 'foreach', 'as', 'for', 'switch', 'try', 'catch',
		'throw', 'yield', 'namespace'
	];

	/** Todos los operadores de EScript (Operators.cpp). */
	public static final OPERATORS:Array<String> = [
		'@', '.', 'new', 'fn', '++', '--', '_-', '~', '!', '*', '/', '%', '+', '-', '<<', '>>', '<', '>', '>=', '<=', '~=', '==', '!=', '===', '!==',
		'---|>', '->', '=>', '&', '^', '|', '&&', '||', '?', '=', ':=', '::=', '*=', '/=', '%=', '+=', '-=', '&=', '^=', '|=', '...'
	];

	static var opSet:Map<String, Bool>;

	public static function isOperator(op:String):Bool
	{
		if (opSet == null)
		{
			opSet = new Map();
			for (o in OPERATORS)
				opSet.set(o, true);
		}
		return opSet.exists(op);
	}

	static inline function isDigit(c:Int):Bool
		return c >= '0'.code && c <= '9'.code;

	static inline function isChar(c:Int):Bool
		return (c >= 'a'.code && c <= 'z'.code) || (c >= 'A'.code && c <= 'Z'.code) || c == '_'.code || c >= 128;

	static inline function isWhite(c:Int):Bool
		return c == '\n'.code || c == ' '.code || c == '\t'.code || c == 13 || c == 3 || c == 11 || c == 12;

	static inline function isOpChar(c:Int):Bool
		return switch (c)
		{
			case '+'.code | '-'.code | '/'.code | '*'.code | '|'.code | '%'.code | '&'.code | '!'.code | '<'.code | '>'.code | '='.code | '^'.code |
				'.'.code | '?'.code | ':'.code | '~'.code | '@'.code: true;
			default: false;
		}

	public static function tokenize(code:String, file:String):Array<EsToken>
	{
		var tokens:Array<EsToken> = [];
		var len:Int = code.length;
		var i:Int = 0;
		var line:Int = 1;
		inline function at(p:Int):Int
			return p < len ? StringTools.fastCodeAt(code, p) : 0;
		function err(msg:String):Dynamic
			throw new LangError(msg, line, file);

		while (true)
		{
			// espacios
			while (i < len && isWhite(at(i)))
			{
				if (at(i) == '\n'.code)
					line++;
				i++;
			}
			if (i >= len)
				break;
			var c:Int = at(i);
			var start:Int = i;
			var startLine:Int = line;

			// R"delim(...)delim"
			if (c == 'R'.code && at(i + 1) == '"'.code)
			{
				i += 2;
				var delim:StringBuf = new StringBuf();
				delim.addChar(')'.code);
				while (true)
				{
					if (i >= len)
						err('Unclosed Raw String; missing \'(\'.');
					var d:Int = at(i);
					if (d == '('.code)
						break;
					if (isWhite(d))
						err('No whitespace allowed in raw string delimiter.');
					delim.addChar(d);
					i++;
				}
				delim.addChar('"'.code);
				i++;
				var end:String = delim.toString();
				var found:Int = code.indexOf(end, i);
				if (found < 0)
					err('Unclosed Raw String; missing \'$end\'');
				var text:String = code.substring(i, found);
				for (k in 0...text.length)
					if (StringTools.fastCodeAt(text, k) == '\n'.code)
						line++;
				i = found + end.length;
				tokens.push(new EsToken(TStr(text), startLine, start));
				continue;
			}
			// comentarios
			if (c == '/'.code && at(i + 1) == '*'.code)
			{
				i += 2;
				var closed:Bool = false;
				while (i < len)
				{
					if (at(i) == '\n'.code)
						line++;
					else if (at(i) == '*'.code && at(i + 1) == '/'.code)
					{
						i += 2;
						closed = true;
						break;
					}
					i++;
				}
				if (!closed)
					err('Unclosed Comment');
				continue;
			}
			if (c == '/'.code && at(i + 1) == '/'.code)
			{
				while (i < len && at(i) != '\n'.code)
					i++;
				continue;
			}
			if (line == 1 && c == '#'.code && at(i + 1) == '!'.code)
			{
				while (i < len && at(i) != '\n'.code)
					i++;
				continue;
			}
			// números
			if (isDigit(c))
			{
				var value:Float = 0.0;
				if (c == '0'.code && (at(i + 1) == 'x'.code || at(i + 1) == 'X'.code))
				{
					i += 2;
					var n:Float = 0.0;
					while (true)
					{
						var d:Int = at(i);
						var v:Int = if (isDigit(d)) d - '0'.code else if (d >= 'a'.code && d <= 'f'.code) d - 'a'.code + 10 else if (d >= 'A'.code
							&& d <= 'F'.code) d - 'A'.code + 10 else -1;
						if (v < 0)
							break;
						n = n * 16 + v;
						i++;
					}
					value = n;
				}
				else if (c == '0'.code && (at(i + 1) == 'b'.code || at(i + 1) == 'B'.code))
				{
					i += 2;
					var n:Float = 0.0;
					while (at(i) == '0'.code || at(i) == '1'.code)
					{
						n = n * 2 + (at(i) - '0'.code);
						i++;
					}
					value = n;
				}
				else
				{
					var dot:Bool = false;
					var s:Int = i;
					i++;
					while (true)
					{
						var d:Int = at(i);
						if (isDigit(d))
							i++;
						else if (d == '.'.code && !dot && isDigit(at(i + 1)))
						{
							dot = true;
							i++;
						}
						else if ((d == 'e'.code || d == 'E'.code) && (at(i + 1) == '+'.code || at(i + 1) == '-'.code))
							i += 2;
						else
							break;
					}
					value = Std.parseFloat(code.substring(s, i));
				}
				if (isChar(at(i)))
					err('Syntax Error in Number.');
				tokens.push(new EsToken(TNum(value), startLine, start));
				continue;
			}
			// identificadores y palabras
			if (isChar(c))
			{
				var s:Int = i;
				while (i < len && (isChar(at(i)) || isDigit(at(i))))
					i++;
				var word:String = code.substring(s, i);
				var tok:EsTok = switch (word)
				{
					case 'true': TBool(true);
					case 'false': TBool(false);
					case 'void' | 'null': TVoid;
					case 'new' | 'fn': TOp(word);
					case '__FILE__': TStr(file != null ? file : '');
					case '__DIR__': TStr(file != null ? haxe.io.Path.directory(file) : '');
					case '__LINE__': TNum(line);
					default: CONTROLS.indexOf(word) >= 0 ? TControl(word) : TIdent(word);
				}
				tokens.push(new EsToken(tok, startLine, start));
				continue;
			}
			switch (c)
			{
				case ';'.code:
					i++;
					tokens.push(new EsToken(TSemi, line, start));
					continue;
				case '{'.code:
					i++;
					tokens.push(new EsToken(TLBrace, line, start));
					continue;
				case '}'.code:
					i++;
					tokens.push(new EsToken(TRBrace, line, start));
					continue;
				case '('.code:
					i++;
					tokens.push(new EsToken(TLParen, line, start));
					continue;
				case ')'.code:
					i++;
					tokens.push(new EsToken(TRParen, line, start));
					continue;
				case ','.code:
					i++;
					tokens.push(new EsToken(TComma, line, start));
					continue;
				case '['.code:
					i++;
					tokens.push(new EsToken(TLBracket, line, start));
					continue;
				case ']'.code:
					i++;
					tokens.push(new EsToken(TRBracket, line, start));
					continue;
				default:
			}
			if (c == ':'.code && at(i + 1) != '='.code && at(i + 1) != ':'.code)
			{
				i++;
				tokens.push(new EsToken(TColon, line, start));
				continue;
			}
			if (c == '$'.code && isChar(at(i + 1)))
			{
				i++;
				var s:Int = i;
				while (i < len && (isChar(at(i)) || isDigit(at(i))))
					i++;
				tokens.push(new EsToken(TValueId(code.substring(s, i)), line, start));
				continue;
			}
			if (isOpChar(c))
			{
				var e:Int = i;
				while (e < len && isOpChar(at(e)))
					e++;
				var run:String = code.substring(i, e);
				var op:String = null;
				var l:Int = run.length;
				while (l > 0)
				{
					var cand:String = run.substr(0, l);
					if (isOperator(cand))
					{
						op = cand;
						break;
					}
					l--;
				}
				if (op == null)
					err('Unknown Operator: ' + run);
				i += op.length;
				// el menos unario
				if (op == '-')
				{
					var last:EsTok = tokens.length > 0 ? tokens[tokens.length - 1].tok : null;
					var isValue:Bool = last != null && switch (last)
					{
						case TRParen | TRBracket | TIdent(_) | TBool(_) | TValueId(_) | TStr(_) | TNum(_) | TVoid: true;
						default: false;
					}
					if (!isValue)
						op = '_-';
				}
				tokens.push(new EsToken(TOp(op), line, start));
				continue;
			}
			if (c == '"'.code || c == "'".code)
			{
				var quote:Int = c;
				i++;
				var buf:StringBuf = new StringBuf();
				var closed:Bool = false;
				var segStart:Int = i;
				while (i < len)
				{
					var d:Int = at(i);
					if (d == quote)
					{
						if (i > segStart)
							buf.addSub(code, segStart, i - segStart);
						i++;
						closed = true;
						break;
					}
					if (d == '\n'.code)
						line++;
					if (d == '\\'.code)
					{
						if (i > segStart)
							buf.addSub(code, segStart, i - segStart);
						i++;
						if (i >= len)
							break;
						var e:Int = at(i);
						switch (e)
						{
							case '0'.code:
								buf.addChar(0);
							case 'a'.code:
								buf.addChar(7);
							case 'b'.code:
								buf.addChar(8);
							case 'n'.code:
								buf.addChar(10);
							case 'r'.code:
								buf.addChar(13);
							case 't'.code:
								buf.addChar(9);
							default:
								if (e == '\n'.code)
									line++;
								buf.addSub(code, i, 1);
						}
						i++;
						segStart = i;
						continue;
					}
					i++;
				}
				if (!closed)
					err('Unclosed String.');
				tokens.push(new EsToken(TStr(buf.toString()), startLine, start));
				continue;
			}
			err('Unknown syntax error near: ...' + code.substr(i > 10 ? i - 10 : 0, 20));
		}
		tokens.push(new EsToken(TEof, line, len));
		return tokens;
	}
}
