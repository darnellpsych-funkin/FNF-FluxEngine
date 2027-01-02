package flux.codename;

#if FLUX_CODENAME_SCRIPTS
import flixel.group.FlxGroup.FlxTypedGroup;
import flux.keys.FluxKeys;
import objects.Note;
import objects.StrumNote;

/**
 * Flux Engine: las flechas y las notas de una `strumLine` de más que el chart muestra (una tercera, una cuarta...). Toca sola.
 *
 * Su lugar y su tamaño salen del chart (`strumLinePos`, `strumPos`, `strumScale` y `strumSpacing`), como en Codename.
 */
@:access(states.PlayState)
class CodenameLane
{
	public var strums(default, null):FlxTypedGroup<StrumNote> = new FlxTypedGroup<StrumNote>();
	public var notes(default, null):FlxTypedGroup<Note> = new FlxTypedGroup<Note>();

	var play:PlayState;
	var line:CodenameLine;
	var scale:Float;

	/** Las que todavía no salieron, en orden. */
	var pending:Array<Note> = [];
	var next:Int = 0;
	var speed:Float;

	/** null si no tiene notas que mostrar, o si tiene otra cantidad de teclas que la partida (se cantan sin mostrarse). */
	public static function make(game:CodenameGame, line:CodenameLine):CodenameLane
	{
		if (!ClientPrefs.data.opponentStrums || ClientPrefs.data.middleScroll) return null;
		if (CodenameCharts.keysOf(line.data) != FluxKeys.current) return null;
		return new CodenameLane(game, line);
	}

	function new(game:CodenameGame, line:CodenameLine)
	{
		this.line = line;
		play = game.play;
		speed = play.songSpeed;
		scale = CodenameData.num(line.data.strumScale, 1);
	}

	/** Crea sus flechas; lo llama `CodenameGame` cuando crea las del jugador y el oponente. */
	public function build(game:CodenameGame):Void
	{
		for (i in 0...FluxKeys.current)
		{
			var strum:StrumNote = new StrumNote(0, 0, i, 0);
			strum.downScroll = ClientPrefs.data.downScroll;
			strums.add(strum);
			FluxKeys.placeStrum(strum, i, 0);
			if (scale != 1)
			{
				strum.scale.scale(scale);
				strum.updateHitbox();
				strum.playAnim('static', true);
			}
		}
		game.placeStrums(line, strums.members);
		play.noteGroup.insert(play.noteGroup.members.indexOf(play.strumLineNotes) + 1, strums);
		play.noteGroup.insert(play.noteGroup.members.indexOf(play.notes) + 1, notes);
		makeNotes(game);
	}

	/** Como `PlayState.generateSong`, para estas notas. */
	function makeNotes(game:CodenameGame):Void
	{
		var types:Array<Dynamic> = game.chart.noteTypes;
		var previous:Note = null;
		for (data in (line.data.notes : Array<Dynamic>))
		{
			if (data == null) continue;
			var lane:Int = CodenameData.whole(data.id, 0);
			if (lane < 0 || lane >= FluxKeys.current) continue;
			var time:Float = CodenameData.num(data.time, 0);
			var type:Int = CodenameData.whole(data.type, 0);
			var kind:String = type > 0 && type <= types.length ? CodenameCharts.kindOf(CodenameData.str(types[type - 1], '')) : '';
			var length:Float = CodenameData.num(data.sLen, 0);

			var note:Note = new Note(time, lane, previous);
			note.sustainLength = length;
			note.noteType = kind;
			note.scrollFactor.set();
			pending.push(note);

			var step:Float = Conductor.getBPMFromSeconds(time).stepCrochet;
			for (i in 0...Math.round(length / step))
			{
				previous = pending[pending.length - 1];
				var piece:Note = new Note(time + step * i, lane, previous, true);
				piece.noteType = kind;
				piece.scrollFactor.set();
				piece.parent = note;
				note.tail.push(piece);
				pending.push(piece);
				piece.correctionOffset = note.height / 2;
				if (!PlayState.isPixelStage)
				{
					if (previous.isSustainNote)
					{
						previous.scale.y *= Note.SUSTAIN_SIZE / previous.frameHeight;
						previous.scale.y /= play.playbackRate;
						previous.resizeByRatio(step / Conductor.stepCrochet);
					}
					if (ClientPrefs.data.downScroll) piece.correctionOffset = 0;
				}
				else if (previous.isSustainNote)
				{
					previous.scale.y /= play.playbackRate;
					previous.resizeByRatio(step / Conductor.stepCrochet);
				}
			}
			previous = note;
		}
		if (scale != 1)
			for (note in pending)
			{
				note.scale.x *= scale;
				if (!note.isSustainNote) note.scale.y *= scale;
				note.updateHitbox();
			}
		CodenameNoteEvents.created(play, pending, line);
		pending.sort(PlayState.sortByTime);
	}

	/** Las que todavía no salieron. */
	public function waiting():Array<Note>
		return pending.slice(next);

	public function update(elapsed:Float):Void
	{
		if (play.songSpeed != speed)
		{
			for (note in notes.members)
				if (note != null) note.resizeByRatio(play.songSpeed / speed);
			for (i in next...pending.length) pending[i].resizeByRatio(play.songSpeed / speed);
			speed = play.songSpeed;
		}
		var time:Float = play.spawnTime * play.playbackRate;
		if (speed < 1) time /= speed;
		while (next < pending.length && pending[next].strumTime - Conductor.songPosition < time)
		{
			pending[next].spawned = true;
			notes.insert(0, pending[next++]);
		}
		if (!play.startedCountdown || play.inCutscene) return;

		var crochet:Float = (60 / PlayState.SONG.bpm) * 1000;
		for (note in notes.members.copy())
		{
			if (note == null || !note.exists) continue;
			var strum:StrumNote = strums.members[note.noteData];
			if (strum == null) continue;
			note.followStrumNote(strum, crochet, speed / play.playbackRate);
			if (note.wasGoodHit && !note.hitByOpponent && !note.ignoreNote) hit(note, strum);
			if (!note.exists) continue;
			if (note.isSustainNote && strum.sustainReduce) note.clipToStrumNote(strum);
			if (Conductor.songPosition - note.strumTime > play.noteKillOffset) delete(note);
		}
	}

	function hit(note:Note, strum:StrumNote):Void
	{
		note.hitByOpponent = true;
		var event:Dynamic = CodenameNoteEvents.laneHit(play, line, note);
		if (event == null || (event.cancelled != true && event.strumGlowCancelled != true))
		{
			if (ClientPrefs.data.opponentLightStrum)
			{
				strum.playAnim('confirm', true);
				strum.resetAnim = Conductor.stepCrochet * 1.25 / 1000 / play.playbackRate;
			}
		}
		if (event != null) CodenameScript.dispatch('onPostNoteHit', event);
		if (!note.isSustainNote) delete(note);
	}

	public function delete(note:Note):Void
	{
		note.kill();
		notes.remove(note, true);
		note.destroy();
	}
}
#end
