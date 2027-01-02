package flux.notes;

import objects.Note;
import objects.NoteSplash.PixelSplashShaderRef;
import objects.StrumNote;

/**
 * Flux Engine: el brillo de una flecha mientras se mantiene una nota larga (el "hold cover" de V-Slice y de P-Slice).
 *
 * La imagen es `images/holdCovers/holdCover-<estilo>.png` con su XML, con el formato de P-Slice, así sirven los mismos estilos:
 * las animaciones `holdCover` y `holdCoverEnd`, en cuadros de 300x400, pintadas con canales como las notas (rojo = color de la
 * nota, verde = blanco, azul = borde). Un mod suma los suyos con su propio `images/holdCovers/list.txt`.
 *
 * Opciones: SK Options > Splashes y holds.
 */
class FluxHoldSplash extends FlxSprite
{
	public static inline var DEFAULT_SKIN:String = 'SK';

	var strum:StrumNote;
	var tail:Array<Note> = [];

	/** Por qué parte de la nota larga va. */
	var next:Int = 0;

	/** El jugador ve el destello del final; el oponente no. */
	var mine:Bool = false;
	var ending:Bool = false;
	var skin:String = null;
	var rgbShader:PixelSplashShaderRef;

	public function new()
	{
		super();
		rgbShader = new PixelSplashShaderRef();
		shader = rgbShader.shader;
		animation.finishCallback = function(name:String) if (ending) kill();
	}

	/** Lo llama PlayState cuando se toca una nota (el jugador o el oponente). */
	public static function onHit(game:PlayState, note:Note):Void
	{
		if (!ClientPrefs.data.holdSplashes || ClientPrefs.data.holdSplashAlpha <= 0) return;
		if (note == null || note.isSustainNote || note.tail.length < 2 || note.noteSplashData.disabled || note.hitCausesMiss) return;
		#if MODCHARTS_ALLOWED
		if (modchart.Manager.instance != null) return; // las flechas no están donde dice su posición
		#end
		var strum:StrumNote = (note.mustPress ? game.playerStrums : game.opponentStrums).members[note.noteData];
		if (strum == null) return;
		for (other in game.grpHoldSplashes.members)
			if (other != null && other.alive && other.strum == strum) other.kill();

		var splash:FluxHoldSplash = game.grpHoldSplashes.recycle(FluxHoldSplash);
		splash.start(strum, note);
		game.grpHoldSplashes.add(splash);
	}

	function loadSkin(name:String):Bool
	{
		if (skin == name) return frames != null;
		skin = name;
		if (!Paths.fileExists('images/holdCovers/holdCover-$name.xml', TEXT)) name = DEFAULT_SKIN;
		frames = Paths.getSparrowAtlas('holdCovers/holdCover-$name');
		if (frames == null) return false;
		animation.addByPrefix('hold', 'holdCover0', 24, true);
		animation.addByPrefix('end', 'holdCoverEnd0', 24, false);
		return true;
	}

	function start(strum:StrumNote, note:Note):Void
	{
		this.strum = strum;
		tail = note.tail.copy();
		next = 0;
		mine = note.mustPress;
		ending = false;
		if (!loadSkin(ClientPrefs.data.holdSkin) || !animation.exists('hold'))
		{
			kill();
			return;
		}

		var pixel:Bool = PlayState.isPixelStage;
		antialiasing = ClientPrefs.data.antialiasing && !pixel;
		rgbShader.pixelAmount = pixel ? PlayState.daPixelZoom : 1;
		var colors:Array<FlxColor> = flux.keys.FluxKeys.laneColors(note.noteData, pixel);
		if (note.rgbShader != null && note.rgbShader.enabled) colors = [note.rgbShader.r, note.rgbShader.g, note.rgbShader.b]; // un tipo de nota puede tener los suyos
		for (i => channel in [rgbShader.shader.r, rgbShader.shader.g, rgbShader.shader.b])
			channel.value = [colors[i].redFloat, colors[i].greenFloat, colors[i].blueFloat];

		// (multi-keys: con flechas más chicas, el brillo también)
		scale.set(flux.keys.FluxKeys.noteScale, flux.keys.FluxKeys.noteScale);
		offset.set(106.25 + flux.keys.FluxKeys.splashShift, 100 + flux.keys.FluxKeys.splashShift);
		animation.play('hold', true);
		follow();
	}

	function follow():Void
	{
		setPosition(strum.x, strum.y);
		scrollFactor.set(strum.scrollFactor.x, strum.scrollFactor.y);
		alpha = ClientPrefs.data.holdSplashAlpha * strum.alpha;
		visible = strum.visible && PlayState.instance.strumLineNotes.visible; // (con las notas en 3D se esconden las de siempre)
	}

	override function update(elapsed:Float):Void
	{
		super.update(elapsed);
		if (strum == null || !strum.exists || PlayState.instance == null)
		{
			kill();
			return;
		}
		follow();
		if (ending) return;

		// una parte que ya pasó sin que nadie la tocara: la soltaron
		var limit:Float = Conductor.songPosition - Math.max(Conductor.stepCrochet, 80);
		while (next < tail.length && (tail[next].wasGoodHit || tail[next].hitByOpponent)) next++;
		if (next < tail.length && (tail[next].missed || tail[next].strumTime < limit))
		{
			kill();
			return;
		}
		if (next < tail.length) return;

		if (!mine || !animation.exists('end')) kill();
		else
		{
			ending = true;
			animation.play('end', true);
		}
	}

	override function kill():Void
	{
		super.kill();
		strum = null;
		tail = [];
	}
}
