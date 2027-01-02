package flux.mixes;

import objects.HealthIcon;

/**
 * Flux Engine: con quién jugar en Freeplay (TAB). Sale BF y cada personaje que tenga algún mix instalado (ver FluxMixes).
 *
 * La idea de elegir el personaje con TAB viene de Cheetah Engine (ver FluxMixes). Está hecho de nuevo, sin sus dibujos.
 */
class FluxMixSelect extends MusicBeatSubstate
{
	static inline var CARD:Int = 220;
	static inline var GAP:Int = 24;

	var mixes:FluxMixes;
	var onChoose:String->Void;
	var cards:Array<FlxSprite> = [];
	var icons:Array<HealthIcon> = [];
	var names:Array<FlxText> = [];
	var counts:Array<FlxText> = [];
	var selected:Int = 0;
	var scroll:Float = 0;
	var closing:Bool = false;

	public function new(mixes:FluxMixes, onChoose:String->Void)
	{
		super();
		this.mixes = mixes;
		this.onChoose = onChoose;

		var bg:FlxSprite = new FlxSprite().makeGraphic(1, 1, FlxColor.BLACK);
		bg.scale.set(FlxG.width, FlxG.height);
		bg.updateHitbox();
		bg.scrollFactor.set();
		bg.alpha = 0;
		add(bg);
		FlxTween.tween(bg, {alpha: 0.75}, 0.2);

		var title:Alphabet = new Alphabet(0, 90, Language.getPhrase('mix_select', '¿Con quién juegas?'), true);
		title.screenCenter(X);
		title.scrollFactor.set();
		add(title);

		for (who in mixes.characters)
		{
			var card:FlxSprite = new FlxSprite(0, 250).makeGraphic(CARD, 260, FlxColor.WHITE);
			card.scrollFactor.set();
			cards.push(card);
			add(card);

			var folder:String = Mods.currentModDirectory;
			if (mixes.folders.exists(who)) Mods.currentModDirectory = mixes.folders.get(who);
			var icon:HealthIcon = new HealthIcon(who);
			Mods.currentModDirectory = folder;
			icon.scrollFactor.set();
			icons.push(icon);
			add(icon);

			names.push(label(425, FluxMixes.nameOf(who), 30));
			var count:Int = mixes.counts.get(who);
			counts.push(label(465, Language.getPhrase(count == 1 ? 'mix_song' : 'mix_songs', count == 1 ? '{1} canción' : '{1} canciones', [count]), 20));
		}

		var help:FlxText = new FlxText(0, 610, FlxG.width, Language.getPhrase('mix_help', 'Izquierda / Derecha: cambiar     Enter: elegir     Esc: volver'), 22);
		help.setFormat(Paths.font('vcr.ttf'), 22, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		help.scrollFactor.set();
		add(help);

		selected = Std.int(Math.max(0, mixes.characters.indexOf(mixes.character)));
		scroll = selected;
		place();
	}

	function label(y:Float, text:String, size:Int):FlxText
	{
		var object:FlxText = new FlxText(0, y, CARD, text, size);
		object.setFormat(Paths.font('vcr.ttf'), size, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		object.borderSize = 2;
		object.scrollFactor.set();
		add(object);
		return object;
	}

	function place():Void
	{
		var step:Float = CARD + GAP;
		// si entran todos quedan quietos en el medio; si no, la fila corre
		var total:Float = step * cards.length - GAP;
		var start:Float = total <= FlxG.width - 80 ? (FlxG.width - total) / 2 : (FlxG.width - CARD) / 2 - scroll * step;
		for (i => card in cards)
		{
			var active:Bool = i == selected;
			card.x = start + i * step;
			card.color = active ? 0xFFEA71FD : 0xFF3A2A44;
			card.alpha = active ? 0.9 : 0.7;
			var icon:HealthIcon = icons[i];
			icon.setPosition(card.x + (CARD - icon.width) / 2, card.y + 15);
			icon.alpha = active ? 1 : 0.6;
			for (text in [names[i], counts[i]])
			{
				text.x = card.x;
				text.alpha = active ? 1 : 0.6;
			}
		}
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if (closing) return;

		for (card in cards) if (flux.input.FluxCursor.over(card, camera)) break;
		if (controls.UI_LEFT_P) move(-1);
		if (controls.UI_RIGHT_P) move(1);
		if (FlxG.mouse.justPressed)
			for (i => card in cards)
				if (FlxG.mouse.overlaps(card, camera))
				{
					if (i == selected) accept();
					else move(i - selected);
					break;
				}

		scroll = FlxMath.lerp(selected, scroll, Math.exp(-elapsed * 12));
		place();
		if (closing) return;
		if (controls.BACK || FlxG.keys.justPressed.TAB)
		{
			FlxG.sound.play(Paths.sound('cancelMenu'));
			close();
		}
		else if (controls.ACCEPT) accept();
	}

	function move(change:Int):Void
	{
		selected = FlxMath.wrap(selected + change, 0, cards.length - 1);
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
	}

	function accept():Void
	{
		var who:String = mixes.characters[selected];
		if (who == mixes.character)
		{
			FlxG.sound.play(Paths.sound('cancelMenu'));
			close();
			return;
		}
		closing = true;
		FlxG.sound.play(Paths.sound('confirmMenu'), 0.6);
		flixel.effects.FlxFlicker.flicker(cards[selected], 0.5, 0.06, true, false, function(_) onChoose(who));
	}
}
