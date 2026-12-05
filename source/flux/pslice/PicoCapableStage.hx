package flux.pslice;

#if FLUX_PSLICE
import objects.Note;
import states.stages.objects.ABotSpeaker;
import substates.GameOverSubstate;

enum NeneState
{
	STATE_DEFAULT;
	STATE_PRE_RAISE;
	STATE_RAISE;
	STATE_READY;
	STATE_LOWER;
}

/**
 * Nene con su ABot en cualquier escenario (markAsPicoCapable en Lua), portado de P-Slice
 * (https://github.com/Psych-Slice/P-Slice, de Mikolka9144, licencia Apache 2.0:
 * `source/mikolka/stages/scripts/PicoCapableStage.hx`).
 *
 * Si la GF es Nene (o con `force`): pone el ABot detrás de ella (el pixelado en escenarios pixel),
 * Nene saca el cuchillo cuando la vida baja de la mitad y hace sus animaciones de combo, y la
 * muerte usa los sonidos de Pico si la canción no tiene otros.
 *
 * Cambios de Flux:
 * - El ABot se pone solo si están sus imágenes (`images/abot/`), y los sonidos y el personaje de
 *   muerte de Pico solo si existen.
 * - Usa el ABotSpeaker de Psych (sin la versión oscura de "nene-dark") y no tiene la animación
 *   del texto "Retry" ni el cuchillo de Nene en la pantalla de muerte (necesitan el
 *   GameOverSubstate de P-Slice).
 * - En los escenarios del juego base se agrega solo si la GF es Nene, como en P-Slice
 *   (menos en los de Weekend 1, que ya tienen su ABot).
 */
class PicoCapableStage extends BaseStage
{
	final MIN_BLINK_DELAY:Int = 3;
	final MAX_BLINK_DELAY:Int = 7;
	final VULTURE_THRESHOLD:Float = 0.5;

	public static var instance:PicoCapableStage = null;
	public static var NENE_LIST:Array<String> = ['nene', 'nene-pixel', 'nene-christmas', 'nene-dark'];
	public static var PIXEL_LIST:Array<String> = ['nene-pixel'];

	/** Los escenarios del juego base donde P-Slice pone a Nene con su ABot. */
	static final BASE_STAGES:Array<String> = ['stage', 'spooky', 'philly', 'limo', 'mall', 'mallEvil', 'school', 'schoolEvil', 'tank'];

	public var abot:ABotSpeaker;
	public var abotPixel:ABotPixel;
	public var forceABot:Bool = false;

	var blinkCountdown:Int = 3;
	var currentNeneState:NeneState = STATE_DEFAULT;
	var animationFinished:Bool = false;

	/** Para PlayState: en los escenarios del juego base Nene trae su ABot, como en P-Slice. */
	public static function addToBaseStage(stage:String):Void
	{
		if (instance == null && BASE_STAGES.contains(stage) && isNene())
			new PicoCapableStage();
	}

	static inline function isNene():Bool
		return PlayState.SONG != null && NENE_LIST.contains(PlayState.SONG.gfVersion);

	public function new(forceABot:Bool = false)
	{
		if (instance != null)
			instance.destroy();
		instance = this;
		this.forceABot = forceABot;
		super();
	}

	override function destroy()
	{
		if (instance == this)
			instance = null;
		super.destroy();
	}

	override function create()
	{
		if (!(isNene() || forceABot))
			return;
		var song = PlayState.SONG;
		if (empty(song.gameOverSound) && Paths.fileExists('sounds/fnf_loss_sfx-pico.${Paths.SOUND_EXT}', SOUND))
			GameOverSubstate.deathSoundName = 'fnf_loss_sfx-pico';
		if (empty(song.gameOverLoop) && Paths.fileExists('music/gameOver-pico.${Paths.SOUND_EXT}', MUSIC))
			GameOverSubstate.loopSoundName = 'gameOver-pico';
		if (empty(song.gameOverEnd) && Paths.fileExists('music/gameOverEnd-pico.${Paths.SOUND_EXT}', MUSIC))
			GameOverSubstate.endSoundName = 'gameOverEnd-pico';
		if (empty(song.gameOverChar) && Paths.fileExists('characters/pico-dead.json', TEXT))
			GameOverSubstate.characterName = 'pico-dead';
	}

	static inline function empty(value:String):Bool
		return value == null || StringTools.trim(value).length < 1;

	override function createPost()
	{
		super.createPost();
		abot = null;
		abotPixel = null;
		if (!(isNene() || forceABot))
			return;
		if (!forceABot)
			StickerSubState.STICKER_SET = 'stickers-set-2'; // los stickers de Pico

		var pixel:Bool = PIXEL_LIST.contains(PlayState.SONG.gfVersion) || PlayState.isPixelStage;
		if (Paths.fileExists(pixel ? 'images/abot/pixel/aBotPixelBack.png' : 'images/abot/stereoBG.png', IMAGE))
		{
			game.gfGroup.y -= 200;
			if (pixel)
			{
				abotPixel = new ABotPixel(game.gfGroup.x - 165, game.gfGroup.y + 340 - 30);
				game.addBehindGF(abotPixel);
			}
			else
			{
				abot = new ABotSpeaker(game.gfGroup.x - 50, game.gfGroup.y + 550 - 30);
				game.addBehindGF(abot);
			}
			updateABotEye(true);
		}

		if (gf != null)
		{
			var oldCallback = gf.animation.callback;
			gf.animation.callback = function(name:String, frameNumber:Int, frameIndex:Int)
			{
				if (oldCallback != null)
					oldCallback(name, frameNumber, frameIndex);
				if (currentNeneState == STATE_PRE_RAISE && name == 'danceLeft' && frameNumber >= 14)
				{
					animationFinished = true;
					transitionState();
				}
			}
		}
	}

	override function startSong()
	{
		super.startSong();
		if (gf != null && isNene())
			gf.animation.finishCallback = onNeneAnimationFinished;
		if (abot != null)
			abot.snd = FlxG.sound.music;
		if (abotPixel != null)
			abotPixel.snd = FlxG.sound.music;
	}

	override function sectionHit()
	{
		if (abot != null || abotPixel != null)
			updateABotEye();
	}

	function onNeneAnimationFinished(name:String)
	{
		if (!game.startedCountdown)
			return;
		switch (currentNeneState)
		{
			case STATE_RAISE, STATE_LOWER:
				if (name == 'raiseKnife' || name == 'lowerKnife')
				{
					animationFinished = true;
					transitionState();
				}
			default:
		}
	}

	override function beatHit()
	{
		super.beatHit();
		if (abotPixel != null)
			abotPixel.speaker.animation.play('anim', true);
		if (!isNene() || gf == null)
			return;
		if (currentNeneState == STATE_READY)
		{
			if (blinkCountdown == 0)
			{
				gf.playAnim('idleKnife', false);
				blinkCountdown = FlxG.random.int(MIN_BLINK_DELAY, MAX_BLINK_DELAY);
			}
			else
				blinkCountdown--;
		}
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if (!isNene() || gf == null || !game.startedCountdown)
			return;
		animationFinished = gf.isAnimationFinished();
		transitionState();
	}

	override function goodNoteHit(note:Note)
	{
		super.goodNoteHit(note);
		if (!isNene() || gf == null)
			return;
		// las animaciones de combo de Nene
		switch (game.combo)
		{
			case 50, 100:
				var animToPlay:String = 'combo${game.combo}';
				if (gf.hasAnimation(animToPlay))
				{
					gf.playAnim(animToPlay);
					gf.specialAnim = true;
				}
		}
	}

	function transitionState()
	{
		switch (currentNeneState)
		{
			case STATE_DEFAULT:
				if (game.health <= VULTURE_THRESHOLD)
				{
					currentNeneState = STATE_PRE_RAISE;
					gf.skipDance = true;
				}

			case STATE_PRE_RAISE:
				if (game.health > VULTURE_THRESHOLD)
				{
					currentNeneState = STATE_DEFAULT;
					gf.skipDance = false;
				}
				else if (animationFinished)
				{
					currentNeneState = STATE_RAISE;
					gf.playAnim('raiseKnife');
					gf.skipDance = true;
					gf.danced = true;
					animationFinished = false;
				}

			case STATE_RAISE:
				if (animationFinished)
				{
					currentNeneState = STATE_READY;
					animationFinished = false;
				}

			case STATE_READY:
				if (game.health > VULTURE_THRESHOLD)
				{
					currentNeneState = STATE_LOWER;
					gf.playAnim('lowerKnife');
				}

			case STATE_LOWER:
				if (animationFinished)
				{
					currentNeneState = STATE_DEFAULT;
					animationFinished = false;
					gf.skipDance = false;
				}
		}
	}

	function updateABotEye(finishInstantly:Bool = false)
	{
		var notes = PlayState.SONG.notes;
		if (notes == null || notes.length == 0)
			return;
		var section = notes[Std.int(FlxMath.bound(curSection, 0, notes.length - 1))];
		if (section != null && section.mustHitSection == true)
		{
			if (abot != null) abot.lookRight();
			if (abotPixel != null) abotPixel.lookRight();
		}
		else
		{
			if (abot != null) abot.lookLeft();
			if (abotPixel != null) abotPixel.lookLeft();
		}

		if (finishInstantly)
		{
			if (abot != null)
				abot.eyes.anim.curFrame = abot.eyes.anim.length - 1;
			if (abotPixel != null)
				abotPixel.eyes.animation.frameIndex = abotPixel.eyes.animation.curAnim.numFrames - 1;
		}
	}
}
#end
