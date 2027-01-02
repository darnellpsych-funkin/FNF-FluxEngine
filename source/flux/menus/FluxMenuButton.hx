package flux.menus;

import backend.Highscore;
import backend.Song;
import backend.WeekData;
import flixel.FlxState;
import states.FreeplayState;

/**
 * Flux Engine: los botones propios del menú principal (`customButtons`, ver FluxMenuData). Un botón es un dibujo con sus
 * animaciones "idle" y "selected" (como los de Psych), un dibujo quieto o, si no tiene dibujo, su nombre con las letras de FNF.
 */
class FluxMenuButton
{
	public static final ACTIONS:Array<String> = ['url', 'state', 'song'];

	public static function make(data:Dynamic):FlxSprite
	{
		var image:String = FluxMenuData.string(data, 'image');
		var x:Float = FluxMenuData.number(data, 'x', 0), y:Float = FluxMenuData.number(data, 'y', 0);
		var size:Float = FluxMenuData.number(data, 'scale', 1);
		if (size <= 0) size = 1;

		if (image.length < 1 || !Paths.fileExists('images/$image.png', IMAGE))
		{
			var label:String = FluxMenuData.string(data, 'label');
			var letters:Alphabet = new Alphabet(x, y, label.trim().length > 0 ? label : '?', true);
			letters.setScale(size);
			letters.scrollFactor.set();
			return letters;
		}

		var sprite:FlxSprite = new FlxSprite(x, y);
		if (Paths.fileExists('images/$image.xml', TEXT))
		{
			sprite.frames = Paths.getSparrowAtlas(image);
			var names:Array<String> = FluxMenuLayer.animationsOf(sprite);
			var idle:String = Lambda.find(names, name -> name.toLowerCase().contains('idle'));
			var selected:String = Lambda.find(names, name -> name.toLowerCase().contains('selected'));
			if (idle == null) idle = names[0];
			if (idle != null)
			{
				sprite.animation.addByPrefix('idle', idle, 24, true);
				sprite.animation.addByPrefix('selected', selected != null ? selected : idle, 24, true);
				sprite.animation.play('idle');
			}
		}
		else sprite.loadGraphic(Paths.image(image));
		sprite.scale.set(size, size);
		sprite.updateHitbox();
		sprite.antialiasing = ClientPrefs.data.antialiasing && FluxMenuData.bool(data, 'antialiasing', true);
		sprite.scrollFactor.set();
		return sprite;
	}

	/** Muestra si un botón está elegido. Los que no tienen animaciones se ven más oscuros hasta elegirlos. */
	public static function select(sprite:FlxSprite, selected:Bool):Void
	{
		if (Std.isOfType(sprite, Alphabet))
			sprite.alpha = selected ? 1 : 0.6;
		else if (sprite.animation.exists('idle'))
		{
			sprite.animation.play(selected ? 'selected' : 'idle');
			sprite.centerOffsets();
		}
		else sprite.color = selected ? FlxColor.WHITE : 0xFFB0B0B0;
	}

	/** Hace lo del botón. Devuelve null si salió bien, o por qué no. */
	public static function run(data:Dynamic, mod:String):String
	{
		switch (FluxMenuData.string(data, 'action'))
		{
			case 'url':
				var url:String = FluxMenuData.string(data, 'url').trim();
				if (!~/^https?:\/\//i.match(url)) return 'La página tiene que empezar con https://';
				CoolUtil.browserLoad(url);
				return '';
			case 'state':
				return open(FluxMenuData.string(data, 'targetState').trim());
			case 'song':
				return play(FluxMenuData.string(data, 'song').trim(), FluxMenuData.string(data, 'difficulty').trim(), mod);
			default:
				return 'Este botón no tiene nada para hacer.';
		}
	}

	/** Abre uno de los menús del juego, uno hecho con un script (`states/<nombre>`) o una clase. */
	static function open(name:String):String
	{
		var state:FlxState = switch (name)
		{
			case 'story_mode': new states.StoryMenuState();
			case 'freeplay': new states.FreeplayState();
			#if MODS_ALLOWED case 'mods': new states.ModsMenuState(); #end
			#if ACHIEVEMENTS_ALLOWED case 'achievements': new states.AchievementsMenuState(); #end
			case 'credits': new states.CreditsState();
			case 'options': new options.OptionsState();
			default: null;
		}
		if (name == 'options') options.OptionsState.onPlayState = false;
		#if FLUX_SCRIPTS_ALLOWED
		if (state == null && name.length > 0 && (flux.scripting.FluxStateScripts.stateFileExists(name) || isState(name))) state = flux.scripting.FluxHxsPreset.stateOf(name);
		#end
		if (state == null) return 'No existe el menú "$name".';
		MusicBeatState.switchState(state);
		return null;
	}

	static function isState(name:String):Bool
	{
		for (pack in ['', 'states.', 'options.', 'states.editors.'])
		{
			var type:Dynamic = Type.resolveClass(pack + name);
			while (type != null)
			{
				if (type == FlxState) return true;
				type = Type.getSuperClass(type);
			}
		}
		return false;
	}

	/** Abre una canción: con la semana que la tiene, o suelta si es una canción secreta. */
	static function play(song:String, difficulty:String, mod:String):String
	{
		if (song.length < 1) return 'Este botón no tiene una canción.';
		var path:String = Paths.formatToSongPath(song);
		Mods.currentModDirectory = mod;
		Difficulty.resetList();
		PlayState.storyWeek = 0;
		WeekData.reloadWeekFiles(false);
		for (i => name in WeekData.weeksList)
		{
			var week:WeekData = WeekData.weeksLoaded.get(name);
			if (week == null || week.songs == null || !Lambda.exists(week.songs, one -> Paths.formatToSongPath(Std.string(one[0])) == path)) continue;
			PlayState.storyWeek = i;
			WeekData.setDirectoryFromWeek(week);
			Difficulty.loadFromWeek(week);
			break;
		}

		if (difficulty.length < 1) difficulty = Difficulty.list.contains(Difficulty.getDefault()) ? Difficulty.getDefault() : Difficulty.list[Difficulty.list.length - 1];
		var index:Int = -1;
		for (i => name in Difficulty.list) if (Paths.formatToSongPath(name) == Paths.formatToSongPath(difficulty)) index = i;
		if (index < 0)
		{
			Difficulty.list.push(difficulty);
			index = Difficulty.list.length - 1;
		}
		try
		{
			Song.loadFromJson(Highscore.formatSong(path, index), path);
		}
		catch (e:Dynamic)
		{
			return 'No se pudo abrir "$song" ($difficulty): falta su chart.';
		}
		PlayState.isStoryMode = false;
		PlayState.storyDifficulty = index;
		@:privateAccess if (PlayState._lastLoadedModDirectory != Mods.currentModDirectory) Paths.freeGraphicsFromMemory();
		LoadingState.prepareToSong();
		LoadingState.loadAndSwitchState(new PlayState());
		#if !SHOW_LOADING_SCREEN FlxG.sound.music.stop(); #end
		FreeplayState.destroyFreeplayVocals();
		#if (MODS_ALLOWED && DISCORD_ALLOWED) DiscordClient.loadModRPC(); #end
		return null;
	}
}
