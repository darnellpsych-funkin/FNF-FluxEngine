package flux.notes;

import objects.Note;
import objects.StrumNote;

/**
 * SKEngine: SK Options > Ayudas para tocar > Cuenta antes de tu turno: en los descansos largos sale, al lado de tus flechas,
 * cuántos segundos faltan para tu próxima nota.
 *
 * La idea es de Uli Engine de xUsoCarrusoX3 (https://github.com/xUsoCarrusoX3/Uli-engine, "Turn Countdown").
 */
@:access(states.PlayState)
class FluxTurnCountdown extends FlxText
{
	/** Un descanso más corto que esto (en milisegundos) no cuenta. */
	static inline final REST:Float = 4000;

	var game:PlayState;
	/** Cuándo empieza y cuándo termina cada descanso. */
	var rests:Array<{from:Float, to:Float}> = null;
	var next:Int = 0;
	var shown:Int = 0;
	var size0:Float = 1;

	public static var enabled(get, never):Bool;
	inline static function get_enabled():Bool
		return ClientPrefs.data.turnCountdown;

	public function new(game:PlayState)
	{
		super(0, 0, 200, '', 64);
		this.game = game;
		setFormat(Paths.font('vcr.ttf'), 64, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		borderSize = 3;
		scrollFactor.set();
		alpha = 0;
		visible = false;
	}

	/** Los descansos de una lista de notas (ordenada o no). */
	public static function find(times:Array<Float>):Array<{from:Float, to:Float}>
	{
		times = times.copy();
		times.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
		var result = [];
		var last:Float = Math.NEGATIVE_INFINITY;
		for (time in times)
		{
			if (time - last >= REST && time >= REST) result.push({from: last, to: time});
			if (time > last) last = time;
		}
		return result;
	}

	function read():Void
	{
		var times:Array<Float> = [];
		function see(note:Note):Void
		{
			if (note == null || !note.mustPress || note.ignoreNote || note.hitCausesMiss || note.blockHit) return;
			times.push(note.strumTime);
		}
		for (note in game.unspawnNotes) see(note);
		game.notes.forEachAlive(see);
		rests = find(times);
		next = 0;
	}

	override function update(elapsed:Float):Void
	{
		super.update(elapsed);
		if (!game.startedCountdown || game.endingSong || game.cpuControlled || game.playerStrums.length == 0)
		{
			hide(elapsed);
			return;
		}
		if (rests == null) read();

		var now:Float = Conductor.songPosition;
		while (next < rests.length && rests[next].to - 200 <= now) next++;
		var rest = rests[next];
		var rate:Float = Math.max(.01, game.playbackRate);
		if (rest == null || game.inCutscene || now < rest.from + 600)
		{
			hide(elapsed);
			return;
		}

		var left:Int = Math.ceil((rest.to - now) / 1000 / rate);
		if (left != shown)
		{
			shown = left;
			text = Std.string(left);
			size0 = left <= 3 ? 1.45 : 1.15;
			color = left <= 3 ? 0xFFFFE14D : FlxColor.WHITE;
		}
		size0 = FlxMath.lerp(1, size0, Math.exp(-elapsed * 9));
		scale.set(size0, size0);
		visible = true;
		alpha = Math.min(left <= 3 ? 1 : .75, alpha + elapsed * 4);
		place();
	}

	function hide(elapsed:Float):Void
	{
		if (!visible) return;
		alpha -= elapsed * 6;
		if (alpha <= 0)
		{
			visible = false;
			shown = 0;
		}
	}

	/** En el medio de tus flechas, del lado por donde vienen las notas. */
	function place():Void
	{
		var left:Float = Math.POSITIVE_INFINITY;
		var right:Float = Math.NEGATIVE_INFINITY;
		var middle:Float = 0;
		var down:Bool = ClientPrefs.data.downScroll;
		for (strum in game.playerStrums)
		{
			left = Math.min(left, strum.x);
			right = Math.max(right, strum.x + strum.width);
			middle += (strum.y + strum.height / 2) / game.playerStrums.length;
			down = strum.downScroll;
		}
		x = (left + right - width) / 2;
		y = middle + (down ? -190 : 190) - height / 2;
	}

	override function destroy():Void
	{
		game = null;
		rests = null;
		super.destroy();
	}
}
