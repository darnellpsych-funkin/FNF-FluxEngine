package flux.codename;

#if FLUX_CODENAME_SCRIPTS
import backend.Rating;
import flux.codename.CodenameLine.CodenameSilentNote;
import objects.Character;
import objects.Note;
import objects.StrumNote;

using StringTools;

/**
 * Flux Engine: las notas de una canción de Codename Engine, con los eventos de sus scripts: `onNoteCreation`, `onStrumCreation`,
 * `onPlayerHit`, `onDadHit`, `onNoteHit`, `onPlayerMiss` y los `onPost...`. Los llama PlayState (con las cuentas de Psych), y lo
 * que cambia el script se aplica acá.
 */
@:access(states.PlayState)
@:access(objects.StrumNote)
class CodenameNoteEvents
{
	/** La imagen de las flechas de siempre en Codename. */
	public static inline final DEFAULT_SKIN:String = 'game/notes/default';

	/** El tipo de una nota con su nombre de Codename, o null si es de las comunes. */
	public static function typeOf(note:Note):String
	{
		return switch (note.noteType)
		{
			case null, '': null;
			case 'No Animation': 'No Anim Note';
			case 'Alt Animation': 'Alt Anim Note';
			default: note.noteType;
		}
	}

	/** Si el mod trae esa imagen de flechas (`images/game/notes/...`), con sus animaciones. */
	static function hasSkin(name:String):Bool
		return !PlayState.isPixelStage && FluxCodename.find('images/$name.xml') != null && Paths.fileExists('images/$name.png', IMAGE);

	//
	// Cuando se crean
	//

	/** Las notas ya creadas: la imagen que tienen en el mod y `onNoteCreation`. */
	public static function created(play:PlayState, notes:Array<Note>, ?line:CodenameLine):Void
	{
		var game:CodenameGame = CodenameGame.current;
		if (game == null) return;
		var common:String = hasSkin(DEFAULT_SKIN) ? DEFAULT_SKIN : null;
		var skins:Map<String, String> = [];
		var before:Bool = CodenameScript.listening('onNoteCreation');
		var after:Bool = CodenameScript.listening('onPostNoteCreation');
		for (note in notes)
		{
			var type:String = typeOf(note);
			var skin:String = common;
			if (type != null)
			{
				if (!skins.exists(type))
				{
					skins.set(type, hasSkin('game/notes/$type') ? 'game/notes/$type' : common);
					game.ownType(type);
				}
				skin = skins.get(type);
				if (game.ownType(type)) forgetPsychType(note);
			}
			// las cuentas de vida de Codename
			note.hitHealth = 0.023;
			note.missHealth = 0.0475;

			var event:Dynamic = null;
			if (before || after)
			{
				event = CodenameScript.makeEvent({
					note: note,
					strumID: (line != null ? line : game.line(note.mustPress)).idOf(note.noteData),
					noteType: type,
					noteTypeID: game.typeID(type),
					strumLineID: (line != null ? line : game.line(note.mustPress)).index,
					mustHit: note.mustPress,
					noteSprite: skin != null ? skin : DEFAULT_SKIN,
					noteScale: 0.7,
					animSuffix: note.animSuffix.length > 0 ? note.animSuffix : null
				});
				var frames = note.frames;
				if (before) CodenameScript.dispatch('onNoteCreation', event);
				if (event.animSuffix != null) note.animSuffix = Std.string(event.animSuffix);
				if (event.cancelled == true)
				{
					if (note.frames != frames) ownLook(note);
				}
				else
				{
					if (event.noteSprite != null && event.noteSprite != DEFAULT_SKIN) skin = Std.string(event.noteSprite);
					putSkin(note, skin);
					resize(note, CodenameData.num(event.noteScale, 0.7) / 0.7);
				}
				if (after) CodenameScript.dispatch('onPostNoteCreation', event);
			}
			else putSkin(note, skin);
		}
	}

	static function putSkin(note:Note, skin:String):Void
	{
		if (skin == null || PlayState.isPixelStage || !Paths.fileExists('images/$skin.png', IMAGE)) return;
		note.texture = skin;
		note.rgbShader.enabled = false;
	}

	static function resize(note:Note, by:Float):Void
	{
		if (by == 1 || by <= 0) return;
		note.scale.x *= by;
		if (!note.isSustainNote) note.scale.y *= by;
		note.updateHitbox();
	}

	/** Un script le puso su imagen a la nota, con las animaciones de Codename (`scroll`, `hold` y `holdend`). */
	static function ownLook(note:Note):Void
	{
		note.rgbShader.enabled = false;
		var name:String = 'scroll';
		if (note.isSustainNote)
		{
			var tail:Array<Note> = note.parent != null ? note.parent.tail : [];
			name = tail.length == 0 || tail[tail.length - 1] == note ? 'holdend' : 'hold';
		}
		if (note.animation.exists(name)) note.animation.play(name);
		if (name == 'hold' && note.frameHeight > 0)
		{
			// cada pedazo tapa un paso de la canción
			note.scale.y = Conductor.stepCrochet * 0.45 * PlayState.instance.songSpeed / PlayState.instance.playbackRate / note.frameHeight * 1.05;
		}
		note.updateHitbox();
		// centrada en la flecha, tenga el tamaño que tenga
		note.offsetX = (Note.swagWidth - note.width) / 2;
		if (!note.isSustainNote) note.offsetY = (Note.swagWidth - note.height) / 2;
	}

	/** Un tipo de nota con el nombre de uno de Psych (`Hurt Note`...), pero con su propio script en el mod: hace lo que dice el script. */
	static function forgetPsychType(note:Note):Void
	{
		note.ignoreNote = false;
		note.hitCausesMiss = false;
		note.lowPriority = false;
		note.gfNote = false;
		note.noteSplashData.texture = null;
		note.defaultRGB();
	}

	/** Las flechas de una `strumLine` ya creadas: `onStrumCreation`. */
	public static function strumsCreated(line:CodenameLine, strums:Array<StrumNote>):Void
	{
		var skin:String = hasSkin(DEFAULT_SKIN) ? DEFAULT_SKIN : null;
		for (i in 0...strums.length)
		{
			var strum:StrumNote = strums[i];
			var event:Dynamic = CodenameScript.makeEvent({
				strum: strum,
				player: line.index,
				strumID: i,
				animPrefix: ['left', 'down', 'up', 'right'][i % 4],
				sprite: skin != null ? skin : DEFAULT_SKIN,
				__doAnimation: true
			});
			event.cancelAnimation = event.preventAnimation = function() event.__doAnimation = false;
			var frames = strum.frames;
			CodenameScript.dispatch('onStrumCreation', event);
			if (event.cancelled == true)
			{
				if (strum.frames != frames)
				{
					strum.useRGBShader = false;
					strum.rgbShader.enabled = false;
					strum.playAnim('static', true);
				}
			}
			else
			{
				if (event.sprite != null && event.sprite != DEFAULT_SKIN) skin = Std.string(event.sprite);
				if (skin != null && !PlayState.isPixelStage && Paths.fileExists('images/$skin.png', IMAGE))
				{
					strum.useRGBShader = false;
					strum.rgbShader.enabled = false;
					strum.texture = skin;
				}
			}
			if (event.__doAnimation != true)
			{
				FlxTween.cancelTweensOf(strum);
				strum.alpha = line.role != 'bf' && !ClientPrefs.data.opponentStrums ? 0 : 1;
			}
			CodenameScript.dispatch('onPostStrumCreation', event);
		}
	}

	//
	// Las tocadas
	//

	/** Una nota tocada, antes de las cuentas de Psych. null si no es una canción de Codename. */
	public static function hit(play:PlayState, note:Note):Dynamic
	{
		var game:CodenameGame = CodenameGame.current;
		if (game == null) return null;
		var player:Bool = note.mustPress;
		var line:CodenameLine = game.line(player);
		var counts:Bool = player && !note.isSustainNote;
		var suffix:String = note.animSuffix.length > 0 ? note.animSuffix : line.animSuffix;
		var rating:Rating = counts ? Conductor.judgeNote(play.ratingsData,
			Math.abs(note.strumTime - Conductor.songPosition + ClientPrefs.data.ratingOffset) / play.playbackRate) : null;
		if (counts) note.hitHealth = switch (rating.name)
		{
			case 'good': 0.015;
			case 'bad': 0;
			case 'shit': -0.05;
			default: 0.023;
		}

		var event:Dynamic = hitEvent(note, line, {
			player: player,
			animSuffix: suffix,
			rating: counts ? rating.name : 'sick',
			score: counts ? rating.score : 0,
			accuracy: counts ? rating.ratingMod : null,
			healthGain: player ? note.hitHealth : 0.0,
			countAsCombo: counts,
			countScore: counts,
			showRating: counts,
			showSplash: counts && rating.noteSplash,
			deleteNote: !note.isSustainNote,
			animCancelled: note.noAnimation,
			enableCamZooming: !player,
			healthIcon: player ? play.iconP1 : play.iconP2
		});
		var gain:Float = event.healthGain;
		CodenameScript.dispatch(player ? 'onPlayerHit' : 'onDadHit', event, false);
		line.onHit.dispatch(event);
		CodenameScript.dispatch('onNoteHit', event);
		event.nativeScore = counts ? rating.score : 0;
		event.nativeAccuracy = counts ? rating.ratingMod : 0;

		if (event.cancelled == true)
		{
			note.wasGoodHit = true;
			if (event.unmuteVocals != false) play.vocals.volume = 1;
			if (event.enableCamZooming == true) play.camZooming = true;
			if (event.deleteNote != false) play.invalidateNote(note);
			CodenameScript.dispatch('onPostNoteHit', event);
			return event;
		}

		if (player)
		{
			// (las notas largas no dan vida con la opción de Psych "las largas son una sola nota", salvo que lo pida el script)
			if (note.isSustainNote && event.healthGain != gain) play.health += CodenameData.num(event.healthGain, 0);
			note.hitHealth = note.isSustainNote && event.healthGain != gain ? 0 : CodenameData.num(event.healthGain, 0);
		}
		else if (event.healthGain != 0) play.health -= CodenameData.num(event.healthGain, 0);
		if (event.showSplash != true) note.noteSplashData.disabled = true;
		if (counts && event.showRating == false)
		{
			event.shown = [play.showRating, play.showCombo, play.showComboNum];
			play.showRating = play.showCombo = play.showComboNum = false;
		}
		event.zooming = play.camZooming;
		if (event.animCancelled != true) sing(line, event, 'SING');
		note.noAnimation = true; // ya cantaron
		return event;
	}

	/** Cantan la nota de un evento: con la dirección que pide el script, o con la de su flecha si no la cambió. */
	static function sing(line:CodenameLine, event:Dynamic, context:String):Void
		line.sing(event.characters, event.direction == event.__key ? line.directionOf(event.direction) : event.direction,
			event.animSuffix == null ? '' : event.animSuffix, context, event.forceAnim);

	/** El evento de una nota tocada (`NoteHitEvent` de Codename). */
	static function hitEvent(note:Dynamic, line:CodenameLine, fields:Dynamic):Dynamic
	{
		var characters:Array<Dynamic> = line.characters().copy();
		fields.note = note;
		fields.noteType = Std.isOfType(note, Note) ? typeOf(note) : note.noteType;
		fields.direction = line.idOf(note.noteData);
		fields.__key = fields.direction;
		fields.character = characters[0];
		fields.characters = characters;
		fields.forceAnim = true;
		fields.misses = false;
		fields.strumGlowCancelled = false;
		fields.unmuteVocals = true;
		fields.clipSustain = true;
		fields.autoHitLastSustain = true;
		var event:Dynamic = CodenameScript.makeEvent(fields);
		for (name => field in ['preventAnim' => 'animCancelled', 'cancelAnim' => 'animCancelled', 'preventStrumGlow' => 'strumGlowCancelled', 'cancelStrumGlow' => 'strumGlowCancelled'])
			Reflect.setField(event, name, function() Reflect.setField(event, field, true));
		for (name => field in ['preventCamZooming' => 'enableCamZooming', 'cancelCamZooming' => 'enableCamZooming', 'preventDeletion' => 'deleteNote',
			'cancelDeletion' => 'deleteNote', 'preventVocalsUnmute' => 'unmuteVocals', 'cancelVocalsUnmute' => 'unmuteVocals',
			'preventSustainClip' => 'clipSustain', 'cancelSustainClip' => 'clipSustain', 'preventLastSustainHit' => 'autoHitLastSustain',
			'cancelLastSustainHit' => 'autoHitLastSustain'])
			Reflect.setField(event, name, function() Reflect.setField(event, field, false));
		return event;
	}

	/** Después de las cuentas de Psych: lo que cambió el script, y `onPostNoteHit`. */
	public static function hitDone(play:PlayState, note:Note, event:Dynamic):Void
	{
		if (event.shown != null)
		{
			play.showRating = event.shown[0];
			play.showCombo = event.shown[1];
			play.showComboNum = event.shown[2];
		}
		if (note.mustPress && !note.isSustainNote)
		{
			var changed:Bool = false;
			if (!play.cpuControlled)
			{
				var score:Int = event.countScore == false ? 0 : Std.int(CodenameData.num(event.score, 0));
				if (score != event.nativeScore)
				{
					play.songScore += score - (event.nativeScore : Int);
					changed = true;
				}
				var accuracy:Float = CodenameData.num(event.accuracy, 0);
				if (accuracy != event.nativeAccuracy)
				{
					play.totalNotesHit += accuracy - (event.nativeAccuracy : Float);
					if (event.accuracy == null) play.totalPlayed--;
					changed = true;
				}
			}
			if (event.misses == true)
			{
				play.combo = 0;
				play.songMisses++;
				changed = true;
			}
			else if (event.countAsCombo == false && play.combo > 0) play.combo--;
			if (changed) play.RecalculateRating(event.misses == true);
		}
		if (event.enableCamZooming != true) play.camZooming = event.zooming == true;
		else play.camZooming = true;
		CodenameScript.dispatch('onPostNoteHit', event);
	}

	/** Una nota de una `strumLine` sin flechas (la de GF o una de más). */
	public static function silentHit(play:PlayState, line:CodenameLine, note:CodenameSilentNote):Void
	{
		var event:Dynamic = quietEvent(line, note.view, note.type == 'Alt Anim Note' ? '-alt' : line.animSuffix, note.type == 'No Anim Note');
		if (event.cancelled == true) return;
		note.sung = event.animCancelled != true;
		if (event.enableCamZooming == true) play.camZooming = true;
		if (note.sung) sing(line, event, 'SING');
		CodenameScript.dispatch('onPostNoteHit', event);
	}

	/** Una nota de una `strumLine` de más que se muestra (ver `CodenameLane`). */
	public static function laneHit(play:PlayState, line:CodenameLine, note:Note):Dynamic
	{
		var event:Dynamic = quietEvent(line, note, note.animSuffix.length > 0 ? note.animSuffix : line.animSuffix, note.noAnimation);
		if (event.cancelled == true) return event;
		if (event.enableCamZooming == true) play.camZooming = true;
		if (event.healthGain != 0) play.health -= CodenameData.num(event.healthGain, 0);
		if (event.animCancelled != true) sing(line, event, 'SING');
		return event;
	}

	static function quietEvent(line:CodenameLine, note:Dynamic, suffix:String, quiet:Bool):Dynamic
	{
		var event:Dynamic = hitEvent(note, line, {
			player: false, animSuffix: suffix, rating: 'sick', score: 0, accuracy: null, healthGain: 0.0, countAsCombo: false, countScore: false,
			showRating: false, showSplash: false, deleteNote: true, animCancelled: quiet, enableCamZooming: true
		});
		CodenameScript.dispatch('onDadHit', event, false);
		line.onHit.dispatch(event);
		CodenameScript.dispatch('onNoteHit', event);
		return event;
	}

	//
	// Las que se dejan pasar
	//

	/**
	 * Una nota que se dejó pasar, o una tecla sin nota (`note` es null): `onPlayerMiss`, antes de las cuentas de Psych. null si no es
	 * una canción de Codename.
	 */
	public static function miss(play:PlayState, note:Note, direction:Int):Dynamic
	{
		var game:CodenameGame = CodenameGame.current;
		if (game == null) return null;
		var line:CodenameLine = game.line(true);
		var characters:Array<Dynamic> = line.characters().copy();
		// en Codename una nota larga entera saca más
		var whole:Bool = note != null && play.guitarHeroSustains && (note.isSustainNote || note.tail.length > 0);
		var event:Dynamic = CodenameScript.makeEvent({
			note: note,
			noteType: note == null ? null : typeOf(note),
			direction: line.idOf(direction),
			__key: line.idOf(direction),
			character: characters[0],
			characters: characters,
			playerID: line.index,
			player: line.index,
			healthGain: note == null ? -0.04 : (whole ? -0.1425 : -0.0475),
			score: -10,
			misses: 1,
			accuracy: 0.0,
			muteVocals: game.value('muteVocalsOnMiss', true) != false,
			playMissSound: true,
			missSound: null,
			missVolume: FlxG.random.float(0.1, 0.2),
			resetCombo: true,
			ghostMiss: note == null,
			gfSad: play.combo > 5,
			gfSadAnim: 'sad',
			forceGfAnim: true,
			forceAnim: true,
			animCancelled: false,
			animSuffix: 'miss',
			stunned: true,
			deleteNote: true
		});
		for (name => field in ['preventResetCombo' => 'resetCombo', 'cancelResetCombo' => 'resetCombo', 'preventMissSound' => 'playMissSound',
			'cancelMissSound' => 'playMissSound', 'preventStunned' => 'stunned', 'cancelStunned' => 'stunned', 'preventDeletion' => 'deleteNote',
			'cancelDeletion' => 'deleteNote', 'preventVocalsMute' => 'muteVocals', 'cancelVocalsMute' => 'muteVocals', 'preventGfSad' => 'gfSad',
			'cancelGfSad' => 'gfSad'])
			Reflect.setField(event, name, function() Reflect.setField(event, field, false));
		event.preventAnim = event.cancelAnim = function() event.animCancelled = true;
		CodenameScript.dispatch('onPlayerMiss', event);
		line.onMiss.dispatch(event);
		if (event.cancelled == true)
		{
			CodenameScript.dispatch('onPostPlayerMiss', event);
			return event;
		}

		if (event.playMissSound == true)
		{
			var sound:Dynamic = event.missSound;
			FlxG.sound.play(sound == null ? Paths.soundRandom('missnote', 1, 3) : (Std.isOfType(sound, String) ? CodenamePaths.sound(sound) : sound), CodenameData.num(event.missVolume, 0.15));
		}
		var girlfriend:Character = play.gf;
		if (event.gfSad == true && girlfriend != null) CodenameSinger.of(girlfriend).playAnim(event.gfSadAnim, event.forceGfAnim, 'MISS');
		if (event.animCancelled != true) sing(line, event, 'MISS');
		return event;
	}

	/** Después de las cuentas de Psych (diez puntos, un fallo y el combo en cero): lo que cambió el script, y `onPostPlayerMiss`. */
	public static function missDone(play:PlayState, event:Dynamic, lastCombo:Int):Void
	{
		if (event.resetCombo != true) play.combo = lastCombo;
		if (event.muteVocals != true) play.vocals.volume = 1;
		var score:Int = Std.int(CodenameData.num(event.score, -10)) + 10;
		var misses:Int = play.endingSong ? 0 : CodenameData.whole(event.misses, 1) - 1;
		if (score != 0 || misses != 0)
		{
			play.songScore += score;
			play.songMisses += misses;
			play.RecalculateRating(true);
		}
		CodenameScript.dispatch('onPostPlayerMiss', event);
	}
}
#end
