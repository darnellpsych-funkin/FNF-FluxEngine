package flux.langs.gdscript;

/** Los números de las constantes KEY_* de Godot 4. */
class GdKeys
{
	public static final CODES:Map<String, Int> = make();

	static function make():Map<String, Int>
	{
		var map:Map<String, Int> = [
			'SPACE' => 32, 'EXCLAM' => 33, 'QUOTEDBL' => 34, 'NUMBERSIGN' => 35, 'DOLLAR' => 36, 'PERCENT' => 37, 'AMPERSAND' => 38, 'APOSTROPHE' => 39,
			'PARENLEFT' => 40, 'PARENRIGHT' => 41, 'ASTERISK' => 42, 'PLUS' => 43, 'COMMA' => 44, 'MINUS' => 45, 'PERIOD' => 46, 'SLASH' => 47, 'COLON' => 58,
			'SEMICOLON' => 59, 'LESS' => 60, 'EQUAL' => 61, 'GREATER' => 62, 'QUESTION' => 63, 'AT' => 64, 'BRACKETLEFT' => 91, 'BACKSLASH' => 92,
			'BRACKETRIGHT' => 93, 'ASCIICIRCUM' => 94, 'UNDERSCORE' => 95, 'QUOTELEFT' => 96, 'BRACELEFT' => 123, 'BAR' => 124, 'BRACERIGHT' => 125,
			'ASCIITILDE' => 126
		];
		for (i in 0...26)
			map.set(String.fromCharCode('A'.code + i), 'A'.code + i);
		for (i in 0...10)
			map.set('$i', '0'.code + i);
		// las que no son letras empiezan en 1 << 22
		var special:Int = 1 << 22;
		for (name => code in [
			'ESCAPE' => 0x01, 'TAB' => 0x02, 'BACKTAB' => 0x03, 'BACKSPACE' => 0x04, 'ENTER' => 0x05, 'KP_ENTER' => 0x06, 'INSERT' => 0x07, 'DELETE' => 0x08,
			'PAUSE' => 0x09, 'PRINT' => 0x0A, 'SYSREQ' => 0x0B, 'CLEAR' => 0x0C, 'HOME' => 0x0D, 'END' => 0x0E, 'LEFT' => 0x0F, 'UP' => 0x10, 'RIGHT' => 0x11,
			'DOWN' => 0x12, 'PAGEUP' => 0x13, 'PAGEDOWN' => 0x14, 'SHIFT' => 0x15, 'CTRL' => 0x16, 'META' => 0x17, 'ALT' => 0x18, 'CAPSLOCK' => 0x19,
			'NUMLOCK' => 0x1A, 'SCROLLLOCK' => 0x1B, 'KP_MULTIPLY' => 0x81, 'KP_DIVIDE' => 0x82, 'KP_SUBTRACT' => 0x83, 'KP_PERIOD' => 0x84, 'KP_ADD' => 0x85
		])
			map.set(name, special | code);
		for (i in 1...25)
			map.set('F$i', special | (0x1B + i));
		for (i in 0...10)
			map.set('KP_$i', special | (0x86 + i));
		return map;
	}

	static var names:Map<Int, String> = null;

	/** 'SPACE', 'A', 'KP_1'... o null */
	public static function nameOf(code:Int):String
	{
		if (names == null)
		{
			names = new Map();
			for (name => value in CODES)
				names.set(value, name);
		}
		return names.get(code);
	}
}
