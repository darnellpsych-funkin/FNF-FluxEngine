package flux.menus;

import flixel.addons.display.FlxBackdrop;

/**
 * Flux Engine: un dibujo o un texto de `layers`, en `data/menu_custom.json` (ver FluxMenuData). Puede ser una animación de un
 * .xml y moverse solo.
 */
class FluxMenuLayer extends FlxBackdrop
{
	public static final MOVES:Array<String> = ['', 'float', 'sway', 'spin', 'beat', 'slide', 'tile'];
	/** Cuánto se mueve cada uno si no lo dice. */
	public static final AMOUNTS:Array<Float> = [0, 20, 30, 0, 6, 0, 0];

	public var data:Dynamic;
	/** false si falta su dibujo. */
	public var found(default, null):Bool = true;

	var time:Float = 0;
	var move:Int = 0;
	var speed:Float = 1;
	var amount:Float = 0;
	var startX:Float = 0;
	var startY:Float = 0;
	var startAngle:Float = 0;
	var scaleX:Float = 1;
	var scaleY:Float = 1;

	public function new(data:Dynamic)
	{
		super(null, NONE);
		this.data = data;
		var text:String = FluxMenuData.string(data, 'text');
		var image:String = FluxMenuData.string(data, 'image');
		if (text.length > 0) write(text);
		else if (image.length > 0 && Paths.fileExists('images/$image.png', IMAGE)) load(image);
		else
		{
			found = false;
			makeGraphic(200, 150, 0xFF7B2CBF);
		}
		if (text.length < 1) color = FluxMenuData.color(FluxMenuData.string(data, 'color'), FlxColor.WHITE);
		alpha = FluxMenuData.number(data, 'alpha', 1);
		antialiasing = ClientPrefs.data.antialiasing && FluxMenuData.bool(data, 'antialiasing', true);
		flipX = FluxMenuData.bool(data, 'flipX', false);
		visible = FluxMenuData.bool(data, 'visible', true);
		scrollFactor.set(FluxMenuData.number(data, 'scrollX', 0), FluxMenuData.number(data, 'scrollY', 0));
		active = true;
		place();
	}

	/** Lo pone donde dicen los datos (el editor lo llama al arrastrarlo). */
	public function place():Void
	{
		startX = FluxMenuData.number(data, 'x', 0);
		startY = FluxMenuData.number(data, 'y', 0);
		startAngle = FluxMenuData.number(data, 'angle', 0);
		scaleX = FluxMenuData.number(data, 'scaleX', 1);
		scaleY = FluxMenuData.number(data, 'scaleY', scaleX);
		move = Std.int(Math.max(0, MOVES.indexOf(FluxMenuData.string(data, 'move'))));
		speed = FluxMenuData.number(data, 'speed', 1);
		amount = FluxMenuData.number(data, 'amount', AMOUNTS[move]);
		repeatAxes = switch (MOVES[move])
		{
			case 'slide': X;
			case 'tile': XY;
			default: NONE;
		}
		scale.set(scaleX, scaleY);
		updateHitbox();
		angle = startAngle;
		setPosition(startX, startY);
	}

	function load(image:String):Void
	{
		if (!Paths.fileExists('images/$image.xml', TEXT))
		{
			loadGraphic(Paths.image(image));
			return;
		}
		frames = Paths.getSparrowAtlas(image);
		var names:Array<String> = animationsOf(this);
		var name:String = FluxMenuData.string(data, 'anim');
		if (!names.contains(name)) name = names[0];
		if (name == null) return;
		animation.addByPrefix('move', name, FluxMenuData.number(data, 'fps', 24), true);
		animation.play('move');
	}

	/** Los nombres de las animaciones de un .xml, sin el número del final. */
	public static function animationsOf(sprite:FlxSprite):Array<String>
	{
		var found:Array<String> = [];
		if (sprite.frames == null) return found;
		for (frame in sprite.frames.frames)
		{
			var name:String = frame.name != null ? ~/[0-9]+$/.replace(frame.name, '') : '';
			if (name.length > 0 && !found.contains(name)) found.push(name);
		}
		return found;
	}

	function write(text:String):Void
	{
		var font:String = FluxMenuData.string(data, 'font', 'vcr.ttf');
		var writer:FlxText = new FlxText(0, 0, 0, text, 16);
		writer.setFormat(Paths.font(font.length > 0 ? font : 'vcr.ttf'), Std.int(Math.max(4, FluxMenuData.number(data, 'size', 24))),
			FluxMenuData.color(FluxMenuData.string(data, 'color'), FlxColor.WHITE), LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		writer.drawFrame(true); // (si no, queda con la letra de antes)
		loadGraphic(writer.pixels.clone(), false, 0, 0, true);
		writer.destroy();
	}

	override function update(elapsed:Float):Void
	{
		super.update(elapsed);
		if (move == 0) return;
		time += elapsed * speed;
		switch (MOVES[move])
		{
			case 'float':
				y = startY + Math.sin(time * 2) * amount;
			case 'sway':
				x = startX + Math.sin(time * 2) * amount;
			case 'spin':
				angle = startAngle + time * 45;
			case 'beat':
				var left:Float = 1 - FluxMenuLook.beat() % 1;
				var size:Float = 1 + amount * 0.01 * left * left;
				scale.set(scaleX * size, scaleY * size);
			case 'slide':
				x = startX - (time * 60) % Math.max(1, width);
			case 'tile':
				x = startX - (time * 40) % Math.max(1, width);
				y = startY - (time * 40) % Math.max(1, height);
		}
	}
}
