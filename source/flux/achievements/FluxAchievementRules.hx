package flux.achievements;

#if ACHIEVEMENTS_ALLOWED
import backend.Song;
import backend.WeekData;

/**
 * Flux Engine: cómo se consigue un logro sin escribir un script. Va en `unlock`, en el `data/achievements.json` del mod, y lo
 * escribe el editor de logros (FluxAchievementEditor):
 *
 * ```json
 * {"save": "sin_fallos", "name": "Impecable", "description": "Termina Bopeebo en Hard sin fallar.",
 *  "unlock": {"when": "song", "name": "Bopeebo", "difficulty": "Hard", "noMiss": true, "rating": 95}}
 * ```
 *
 * `when` es `song` (al terminar una canción) o `week` (al terminar una semana en Story Mode, con el nombre de su archivo). Lo
 * demás es opcional: sin `name` vale cualquiera. Si el logro tiene `maxScore`, cada vez suma 1. Con botplay o en modo
 * práctica no cuenta.
 *
 * También está el evento de chart `Unlock Achievement`, que viene de Cheetah Engine
 * (https://github.com/Cheetahbrawl291/FNFCheetahEngine, licencia Apache 2.0), de Cheetah e IamDanteDev.
 */
class FluxAchievementRules
{
	static function counts(game:PlayState):Bool
		return !PlayState.chartingMode && !game.cpuControlled && !ClientPrefs.getGameplaySetting('practice') && !ClientPrefs.getGameplaySetting('botplay') && !flux.keys.FluxKeys.needsBotplay;

	/** Al terminar una canción (PlayState.endSong). */
	public static function songEnded(game:PlayState):Void
	{
		if (!counts(game)) return;
		var percent:Float = Math.isNaN(game.ratingPercent) ? 0 : game.ratingPercent * 100;
		var difficulty:String = Paths.formatToSongPath(Difficulty.getString(null, false));
		var weekEnded:Bool = PlayState.isStoryMode && PlayState.storyPlaylist.length <= 1;
		var songs:Array<String> = [for (name in [PlayState.SONG.song, Song.loadedSongName]) if (name != null) Paths.formatToSongPath(name)];

		for (id in [for (id in Achievements.achievements.keys()) id])
		{
			var data:Dynamic = Achievements.get(id);
			var rule:Dynamic = Reflect.field(data, 'unlock');
			if (rule == null || Achievements.isUnlocked(id)) continue;
			var misses:Int = game.songMisses;
			switch (Std.string(rule.when))
			{
				case 'song':
					if (named(rule.name) && !songs.contains(Paths.formatToSongPath(Std.string(rule.name)))) continue;
				case 'week':
					if (!weekEnded || (named(rule.name) && Std.string(rule.name).toLowerCase() != WeekData.getWeekFileName().toLowerCase())) continue;
					misses += PlayState.campaignMisses;
				default:
					continue;
			}
			if (named(rule.difficulty) && Paths.formatToSongPath(Std.string(rule.difficulty)) != difficulty) continue;
			if (rule.noMiss == true && misses > 0) continue;
			if (rule.rating != null && percent < Std.parseFloat(Std.string(rule.rating))) continue;
			give(id);
		}
	}

	static inline function named(value:Dynamic):Bool
		return value != null && Std.string(value).trim().length > 0;

	static function give(id:String):Void
	{
		var goal:Null<Float> = Achievements.get(id).maxScore;
		if (goal != null && goal >= 1) Achievements.addScore(id, 1);
		else Achievements.unlock(id);
	}

	/** El evento `Unlock Achievement`: el primer valor es el `save` del logro. */
	public static function event(game:PlayState, value:String):Void
	{
		var id:String = value != null ? value.trim() : '';
		if (!Achievements.exists(id))
		{
			#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
			game.addTextToDebug('Unlock Achievement: no existe el logro "$id"', FlxColor.RED);
			#end
			return;
		}
		if (counts(game) && !Achievements.isUnlocked(id)) give(id);
	}
}
#end
