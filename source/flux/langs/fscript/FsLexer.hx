package flux.langs.fscript;

import flux.langs.LangError;
import flux.langs.LangText;

/** Un token de FScript, con dónde empieza y dónde termina (la columna final no se incluye). */
class FsToken
{
	/**
	 * 'EOF', 'NL', 'INDENT', 'DEDENT', 'IDENT', 'TYVAR', 'INT', 'FLOAT', 'STR', 'INTERP',
	 * 'BOOL', o el texto de la palabra clave ('let', 'match'...) o del operador ('->', '|>'...).
	 */
	public var kind:String;

	public var value:Dynamic;
	public var line:Int;
	public var col:Int;
	public var endLine:Int;
	public var endCol:Int;

	public function new(kind:String, value:Dynamic, line:Int, col:Int, length:Int)
	{
		this.kind = kind;
		this.value = value;
		this.line = line;
		this.col = col;
		this.endLine = line;
		this.endCol = col + length;
	}
}

/**
 * El lexer de FScript (https://github.com/FScriptLang/FScript, MIT), que sigue el suyo
 * (src/FScript.Language/Lexer.fs): marca los bloques por la sangría con INDENT/DEDENT
 * y un NL por cada fin de línea. Los espacios valen 1 y los tabs 4.
 *
 * Flux agrega `<>` y `<-` (como en F#) y acepta los finales de línea de Windows.
 */
class FsLexer
{
	static var KEYWORDS:Map<String, Bool> = [
		'let' => true, 'rec' => true, 'and' => true, 'type' => true, 'typeof' => true, 'nameof' => true, 'of' => true,
		'fun' => true, 'match' => true, 'with' => true, 'when' => true, 'if' => true, 'then' => true, 'else' => true,
		'elif' => true, 'raise' => true, 'for' => true, 'import' => true, 'as' => true, 'include' => true, 'module' => true
	];

	static inline function isDigit(c:Int):Bool
		return c >= '0'.code && c <= '9'.code;

	static inline function isIdentStart(c:Int):Bool
		return (c >= 'a'.code && c <= 'z'.code) || (c >= 'A'.code && c <= 'Z'.code) || c == '_'.code || c >= 128;

	static inline function isIdentPart(c:Int):Bool
		return isIdentStart(c) || isDigit(c) || c == "'".code;

	public static function tokenize(source:String, file:String, startLine:Int = 1, startCol:Int = 1):Array<FsToken>
	{
		var src:String = StringTools.replace(StringTools.replace(LangText.stripBom(source), '\r\n', '\n'), '\r', '\n');
		var n:Int = src.length;
		var tokens:Array<FsToken> = [];
		var indentStack:Array<Int> = [0];
		var i:Int = 0;
		var line:Int = startLine;
		var col:Int = startCol;
		var atLineStart:Bool = true;
		var inLetBindingHead:Bool = false;
		var parenDepth:Int = 0;
		var bracketDepth:Int = 0;
		var braceDepth:Int = 0;

		inline function at(k:Int):Int
			return k < n ? StringTools.fastCodeAt(src, k) : -1;
		inline function add(kind:String, value:Dynamic, l:Int, c:Int, length:Int)
			tokens.push(new FsToken(kind, value, l, c, length));
		function fail(message:String, l:Int):LangError
			return new LangError(message, l, file);

		function emitIndentChanges(newIndent:Int, l:Int, c:Int):Void
		{
			var current:Int = indentStack[indentStack.length - 1];
			if (newIndent > current)
			{
				indentStack.push(newIndent);
				add('INDENT', null, l, c, 1);
			}
			else if (newIndent < current)
			{
				var j:Int = indentStack.length - 1;
				while (j > 0 && indentStack[j] > newIndent)
				{
					indentStack.pop();
					add('DEDENT', null, l, c, 1);
					j--;
				}
				if (indentStack[indentStack.length - 1] != newIndent)
				{
					// adentro de (), [] o {} se puede seguir más adentro (listas con records de varias líneas)
					if ((parenDepth > 0 || bracketDepth > 0 || braceDepth > 0) && indentStack[indentStack.length - 1] < newIndent)
					{
						indentStack.push(newIndent);
						add('INDENT', null, l, c, 1);
					}
					else
						throw fail('La sangría no coincide con ningún bloque de arriba', l);
				}
			}
		}

		while (i < n)
		{
			var ch:Int = at(i);
			if (atLineStart)
			{
				var idx:Int = i;
				var indent:Int = 0;
				var cCol:Int = col;
				while (idx < n && (at(idx) == ' '.code || at(idx) == '\t'.code))
				{
					indent += at(idx) == '\t'.code ? 4 : 1;
					idx++;
					cCol++;
				}
				if (idx < n && at(idx) == '\n'.code)
				{
					add('NL', null, line, col, 1);
					i = idx + 1;
					line++;
					col = 1;
				}
				else if (at(idx) == '/'.code && at(idx + 1) == '/'.code)
				{
					while (i < n && at(i) != '\n'.code)
						i++;
					add('NL', null, line, col, 1);
					if (i < n)
					{
						i++;
						line++;
						col = 1;
					}
				}
				else
				{
					var startsWithParameterHead:Bool = idx < n && (at(idx) == '('.code || isIdentStart(at(idx)));
					// los parámetros de un let pueden seguir en la línea de abajo, alineados
					if (!(inLetBindingHead && startsWithParameterHead))
						emitIndentChanges(indent, line, col);
					i = idx;
					col = cCol;
					atLineStart = false;
				}
				continue;
			}

			switch (ch)
			{
				case ' '.code | '\t'.code:
					i++;
					col++;
				case '\n'.code:
					add('NL', null, line, col, 1);
					i++;
					line++;
					col = 1;
					atLineStart = true;
				case '"'.code:
					var startLine:Int = line;
					var startCol:Int = col;
					var start:Int = i;
					var buf = new StringBuf();
					i++;
					col++;
					var closed:Bool = false;
					while (i < n && !closed)
					{
						var c:Int = at(i);
						if (c == '"'.code)
						{
							closed = true;
							i++;
							col++;
						}
						else if (c == '\\'.code && i + 1 < n)
						{
							var e:Int = at(i + 1);
							switch (e)
							{
								case 'n'.code:
									buf.addChar('\n'.code);
								case 't'.code:
									buf.addChar('\t'.code);
								default:
									buf.addChar(e);
							}
							i += 2;
							col += 2;
						}
						else
						{
							buf.addChar(c);
							if (c == '\n'.code)
							{
								line++;
								col = 1;
							}
							else
								col++;
							i++;
						}
					}
					if (!closed)
						throw fail('Un string sin cerrar', startLine);
					add('STR', buf.toString(), startLine, startCol, i - start);
				case '$'.code if (at(i + 1) == '"'.code):
					var startLine:Int = line;
					var startCol:Int = col;
					var start:Int = i;
					i += 2;
					col += 2;
					var closed:Bool = false;
					var escaped:Bool = false;
					var depth:Int = 0;
					var inString:Bool = false;
					var stringEscaped:Bool = false;
					while (i < n && !closed)
					{
						var c:Int = at(i);
						if (depth > 0)
						{
							if (inString)
							{
								if (stringEscaped)
									stringEscaped = false;
								else if (c == '\\'.code)
									stringEscaped = true;
								else if (c == '"'.code)
									inString = false;
							}
							else if (c == '"'.code)
								inString = true;
							else if (c == '{'.code)
								depth++;
							else if (c == '}'.code)
								depth--;
						}
						else if (escaped)
							escaped = false;
						else if (c == '\\'.code)
							escaped = true;
						else if (c == '{'.code && at(i + 1) == '{'.code)
						{
							i++;
							col++;
						}
						else if (c == '{'.code)
							depth = 1;
						else if (c == '"'.code)
							closed = true;
						if (c == '\n'.code)
						{
							line++;
							col = 1;
						}
						else
							col++;
						i++;
					}
					if (!closed)
						throw fail('Un string interpolado $"..." sin cerrar', startLine);
					add('INTERP', src.substring(start + 2, i - 1), startLine, startCol, i - start);
				case "'".code if (isIdentStart(at(i + 1))):
					var finish:Int = i + 2;
					while (finish < n && isIdentPart(at(finish)))
						finish++;
					add('TYVAR', src.substring(i + 1, finish), line, col, finish - i);
					col += finish - i;
					i = finish;
				case '/'.code if (at(i + 1) == '/'.code):
					while (i < n && at(i) != '\n'.code)
						i++;
				case '('.code if (at(i + 1) == '*'.code):
					throw fail('FScript no tiene comentarios (* ... *): usa //', line);
				default:
					if (isDigit(ch))
					{
						var start:Int = i;
						var hasDot:Bool = false;
						var idx:Int = i;
						while (idx < n && (isDigit(at(idx)) || (at(idx) == '.'.code && !hasDot && isDigit(at(idx + 1)))))
						{
							if (at(idx) == '.'.code)
								hasDot = true;
							idx++;
						}
						var text:String = src.substring(start, idx);
						if (hasDot)
							add('FLOAT', Std.parseFloat(text), line, col, idx - start);
						else
						{
							var big:Float = Std.parseFloat(text);
							if (text.length > 10 || big > 2147483647)
								throw fail('El número $text es muy grande para un int (en SKEngine los int son de 32 bits): usa ${text}.0', line);
							add('INT', Std.parseInt(text), line, col, idx - start);
						}
						col += idx - start;
						i = idx;
					}
					else if (isIdentStart(ch))
					{
						var start:Int = i;
						var idx:Int = i + 1;
						while (idx < n && isIdentPart(at(idx)))
							idx++;
						var ident:String = src.substring(start, idx);
						if (ident == 'true' || ident == 'false')
							add('BOOL', ident == 'true', line, col, idx - start);
						else if (KEYWORDS.exists(ident))
						{
							add(ident, null, line, col, idx - start);
							if (ident == 'let' || ident == 'and')
								inLetBindingHead = true;
						}
						else
							add('IDENT', ident, line, col, idx - start);
						col += idx - start;
						i = idx;
					}
					else
					{
						var two:String = i + 1 < n ? src.substr(i, 2) : '';
						var op:String = switch (two)
						{
							case '->' | '::' | '<=' | '>=' | '&&' | '|]' | '||' | '|>' | '[|' | '..' | '<>' | '<-': two;
							default: String.fromCharCode(ch);
						}
						switch (op)
						{
							case '->' | '::' | '<=' | '>=' | '&&' | '||' | '|>' | '..' | '<>' | '<-':
							case '|]':
								if (bracketDepth > 0)
									bracketDepth--;
							case '[|' | '[':
								bracketDepth++;
							case ']':
								if (bracketDepth > 0)
									bracketDepth--;
							case '(':
								parenDepth++;
							case ')':
								if (parenDepth > 0)
									parenDepth--;
							case '{':
								braceDepth++;
							case '}':
								if (braceDepth > 0)
									braceDepth--;
							case '=':
								inLetBindingHead = false;
							case '+' | '-' | '*' | '/' | '%' | '<' | '>' | '|' | '@' | ';' | ',' | ':' | '.' | '#':
							default:
								throw fail('Un carácter que FScript no usa: "$op"', line);
						}
						add(op, null, line, col, op.length);
						i += op.length;
						col += op.length;
					}
			}
		}

		add('NL', null, line, col, 1);
		while (indentStack.length > 1)
		{
			indentStack.pop();
			add('DEDENT', null, line, col, 1);
		}
		add('EOF', null, line, col, 1);
		return tokens;
	}
}
