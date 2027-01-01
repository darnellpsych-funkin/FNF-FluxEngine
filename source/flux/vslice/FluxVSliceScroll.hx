package flux.vslice;

#if FLUX_VSLICE
import flixel.tweens.FlxTween;
import objects.Note;

/**
 * La velocidad de las notas de cada lado por separado, como en V-Slice: el evento ScrollSpeed con `strumline` y los
 * scripts que cambian `strumline.scrollSpeed`. Psych tiene una sola velocidad (songSpeed), así que acá se guarda cuánto
 * más rápido va cada lado y se pone en el multSpeed de sus notas.
 */
class FluxVSliceScroll
{
	static var owner:PlayState;
	static var rates:Array<Float>;
	static var tweens:Array<FlxTween>;
	static var targets:Array<Null<Float>>;

	static function check(game:PlayState):Void
	{
		if (owner == game)
			return;
		owner = game;
		rates = [1, 1];
		tweens = [null, null];
		targets = [null, null];
	}

	public static function get(game:PlayState, player:Bool):Float
	{
		check(game);
		return game.songSpeed * rates[player ? 1 : 0];
	}

	public static function set(game:PlayState, player:Bool, speed:Float):Void
	{
		check(game);
		if (game.songSpeed <= 0 || speed <= 0)
			return;
		var side:Int = player ? 1 : 0;
		var rate:Float = speed / game.songSpeed;
		if (Math.abs(rate - rates[side]) < 0.0001)
			return;
		var change:Float = rate / rates[side];
		rates[side] = rate;
		for (note in game.notes.members)
			if (note != null && note.mustPress == player)
				note.multSpeed *= change;
		for (note in game.unspawnNotes)
			if (note != null && note.mustPress == player)
				note.multSpeed *= change;
	}

	public static function tween(game:PlayState, player:Bool, speed:Float, seconds:Float = 0, ?ease:Float->Float):Void
	{
		check(game);
		var side:Int = player ? 1 : 0;
		// si había un cambio a medio camino, termina antes de empezar el otro
		if (tweens[side] != null && targets[side] != null)
			set(game, player, targets[side]);
		cancel(game, player);
		if (seconds <= 0)
		{
			set(game, player, speed);
			return;
		}
		targets[side] = speed;
		tweens[side] = FlxTween.num(get(game, player), speed, seconds, {
			ease: ease,
			onComplete: function(_) {
				tweens[side] = null;
				targets[side] = null;
			}
		}, value -> set(game, player, value));
	}

	public static function cancel(game:PlayState, player:Bool):Void
	{
		check(game);
		var side:Int = player ? 1 : 0;
		if (tweens[side] != null)
			tweens[side].cancel();
		tweens[side] = null;
		targets[side] = null;
	}
}
#end
