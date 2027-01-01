package flux.vslice;

#if FLUX_VSLICE
import haxe.Json;
import flixel.text.FlxText;
import flixel.text.FlxText.FlxTextAlign;
import flixel.text.FlxText.FlxTextBorderStyle;
import flixel.tweens.FlxTween;
import flixel.util.FlxColor;
import flixel.util.FlxTimer;
import psychlua.LuaUtils;

/**
 * Eventos de chart de V-Slice que Psych no tiene:
 *   FocusCamera       {char: 0 | 1 | 2 | -1, x, y, duration (steps), ease} (ver FluxVSliceCamera)
 *   ZoomCamera        {zoom, duration (steps), ease, mode: "stage" | "direct"}
 *   SetCameraBop      {rate (beats), intensity}
 *   SetHealthIcon     {char: 0 | 1, id}
 *   SetTargetBopSpeed {target, rate (beats)}
 *   Subtitles         {lyrics, lyrics2, duration (beats)}: subtítulos abajo de la pantalla
 *   ScrollSpeed       {scroll, duration (steps), ease, strumline: "both" | "player" | "opponent", absolute}: acá solo
 *                     cuando la canción cambia un lado solo o usa una curva (si no, es "Change Scroll Speed")
 * PlayAnimation, ScrollSpeed y los cambios de personaje (ChangeCharacter...) se
 * convierten a "Play Animation", "Change Scroll Speed" y "Change Character" al
 * cargar el chart (ver FluxVSlice).
 * Cualquier otro evento llega a onEvent de los scripts, con el valor1 en JSON.
 */
class FluxVSliceEvents
{
	static var stageZoomFor:PlayState;
	static var stageZoom:Float = 1;

	/** Los eventos que Flux hace solo (si un mod trae un script con el mismo nombre, se usa este). */
	public static var BUILT_IN(default, null):Array<String> = ['FocusCamera', 'ZoomCamera', 'SetCameraBop', 'Subtitles', 'SetHealthIcon', 'SetTargetBopSpeed', 'PlayAnimation', 'ScrollSpeed'];

	public static inline function handles(eventName:String):Bool
		return BUILT_IN.contains(eventName);

	/** Al cambiar de escenario: ZoomCamera "stage" vuelve a tomar el zoom del escenario nuevo. */
	public static function stageChanged():Void
		stageZoomFor = null;

	/** El zoom del escenario, sin lo que hayan cambiado los eventos (stageZoom de V-Slice). */
	public static function stageZoomOf(game:PlayState):Float
	{
		if (stageZoomFor != game)
		{
			stageZoomFor = game;
			stageZoom = game.defaultCamZoom;
		}
		return stageZoom;
	}

	public static function trigger(game:PlayState, eventName:String, value1:String, value2:String)
	{
		switch (eventName)
		{
			case 'FocusCamera':
				if (value1 != null && value1.length > 0)
					FluxVSliceCamera.focus(game, parse(value1));

			case 'PlayAnimation':
				// las de bf, dad y gf ya son "Play Animation" de Psych; aquí quedan los props y otros personajes
				var v:Dynamic = parse(value1);
				if (v == null || v.target == null || v.anim == null) return;
				var target:String = Std.string(v.target);
				var anim:String = Std.string(v.anim);
				var force:Bool = v.force == true;
				var prop:VSliceProp = FluxVSliceStage.current != null ? FluxVSliceStage.current.getNamedProp(target) : null;
				if (prop != null)
				{
					prop.playAnimation(anim, force);
					return;
				}
				var object:Dynamic = game.variables.get(target);
				if (object != null && Std.isOfType(object, objects.Character))
				{
					var character:objects.Character = cast object;
					character.playAnim(anim, force);
					character.specialAnim = true;
				}
				else if (object != null && Std.isOfType(object, FlxSprite) && (object : FlxSprite).animation != null)
					(object : FlxSprite).animation.play(anim, force);

			case 'ZoomCamera':
				var v:Dynamic = parse(value1);
				if (v == null) return;
				var zoom:Float = v.zoom != null ? v.zoom : 1;
				// "direct" (por defecto en V-Slice) = zoom absoluto; "stage" = relativo al zoom del escenario
				var target:Float = (v.mode == 'stage') ? stageZoomOf(game) * zoom : zoom;
				var steps:Float = v.duration != null ? v.duration : 4;
				var ease:String = easeName(v);

				stageZoomOf(game); // antes de cambiarlo
				if (ease.toUpperCase() == 'INSTANT' || steps <= 0)
					FluxVSliceCamera.zoomTo(game, target, 0, true);
				else
					FluxVSliceCamera.zoomTo(game, target, steps * Conductor.stepCrochet / 1000 / game.playbackRate, LuaUtils.getTweenEaseByString(ease));

			case 'ScrollSpeed':
				var v:Dynamic = parse(value1);
				if (v == null || game.songSpeedType == 'constant') return;
				var scroll:Float = v.scroll != null ? v.scroll : 1;
				var speed:Float = (v.absolute == true ? scroll : scroll * PlayState.SONG.speed) * ClientPrefs.getGameplaySetting('scrollspeed');
				var steps:Float = v.duration != null ? v.duration : 4;
				var ease:String = easeName(v);
				var seconds:Float = ease.toUpperCase() == 'INSTANT' ? 0 : steps * Conductor.stepCrochet / 1000 / game.playbackRate;
				var row:String = v.strumline != null ? Std.string(v.strumline) : 'both';
				for (player in [true, false])
					if (row == 'both' || row == (player ? 'player' : 'opponent'))
						FluxVSliceScroll.tween(game, player, speed, seconds, LuaUtils.getTweenEaseByString(ease));

			case 'SetCameraBop':
				var v:Dynamic = parse(value1);
				if (v == null) return;
				var rate:Float = v.rate != null ? v.rate : 4;
				var intensity:Float = v.intensity != null ? v.intensity : 1.015;
				// el "bop" cada `rate` beats con esa fuerza (rate 0 = sin bop)
				game.camZoomingFrequency = rate <= 0 ? 0 : rate;
				game.camZoomingMult = rate <= 0 ? 0 : Math.max(0, (intensity - 1) / 0.015);

			case 'Subtitles':
				// {lyrics, lyrics2, duration (beats)}: el texto abajo de la pantalla
				var v:Dynamic = parse(value1);
				if (v == null) return;
				var line1:String = v.lyrics != null ? Std.string(v.lyrics) : '';
				var line2:String = v.lyrics2 != null ? Std.string(v.lyrics2) : '';
				var beats:Float = v.duration != null ? v.duration : 4;
				var text:String = (line1.length > 0 && line2.length > 0) ? '$line1\n$line2' : line1 + line2;
				showSubtitle(game, text, beats * Conductor.crochet / 1000 / game.playbackRate);

			case 'SetHealthIcon':
				// {char: 0 (jugador) | 1 (oponente), id: "tankman-bloody"}
				var v:Dynamic = parse(value1);
				if (v == null || v.id == null) return;
				var opponent:Bool = Std.string(v.char) == '1';
				var icon:objects.HealthIcon = opponent ? game.iconP2 : game.iconP1;
				if (icon != null) icon.changeIcon(Std.string(v.id));

			case 'SetTargetBopSpeed':
				// {target: "boyfriend" | "dad" | "gf" | nombre de un prop, rate: cada cuántos beats baila}
				var v:Dynamic = parse(value1);
				if (v == null) return;
				var target:String = v.target != null ? Std.string(v.target).toLowerCase() : 'boyfriend';
				var rate:Float = v.rate != null ? v.rate : 1;
				var character:objects.Character = switch (target)
				{
					case 'boyfriend' | 'bf' | 'player': game.boyfriend;
					case 'dad' | 'opponent': game.dad;
					case 'girlfriend' | 'gf': game.gf;
					default: null;
				}
				if (character != null)
				{
					character.skipDance = rate <= 0;
					if (rate > 0) character.danceEveryNumBeats = Std.int(Math.max(1, Math.round(rate)));
				}
				else if (FluxVSliceStage.current != null)
				{
					var prop:VSliceProp = FluxVSliceStage.current.getNamedProp(v.target != null ? Std.string(v.target) : '');
					if (prop != null) prop.danceEvery = rate;
				}
		}
	}

	// ----- subtítulos -----

	static var subtitle:FlxText;
	static var subtitleTimer:FlxTimer;

	static function showSubtitle(game:PlayState, text:String, seconds:Float):Void
	{
		if (subtitle == null || !game.members.contains(subtitle))
		{
			subtitle = new FlxText(100, 0, FlxG.width - 200, '', 32);
			subtitle.setFormat(Paths.font('vcr.ttf'), 32, FlxColor.WHITE, FlxTextAlign.CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
			subtitle.borderSize = 2;
			subtitle.scrollFactor.set();
			subtitle.cameras = [game.camOther];
			game.add(subtitle);
		}
		if (subtitleTimer != null)
			subtitleTimer.cancel();

		subtitle.text = text;
		subtitle.visible = text.length > 0;
		subtitle.y = FlxG.height * 0.72 - subtitle.height / 2;
		if (subtitle.visible && seconds > 0)
			subtitleTimer = new FlxTimer().start(seconds, function(_) {
				subtitle.visible = false;
				subtitleTimer = null;
			});
	}

	/** El ease de V-Slice: "circ" + easeDir "Out" = "circOut" (los de Psych/Flixel). */
	public static function easeName(v:Dynamic):String
	{
		var ease:String = v.ease != null ? Std.string(v.ease) : 'linear';
		var lower:String = ease.toLowerCase();
		var hasDirection:Bool = lower.endsWith('in') || lower.endsWith('out');
		if (v.easeDir != null && lower != 'instant' && lower != 'linear' && !hasDirection)
			ease += Std.string(v.easeDir);
		return ease;
	}

	static function parse(value:String):Dynamic
	{
		if (value == null || value.length == 0) return null;
		try
		{
			return Json.parse(value);
		}
		catch (e:Dynamic)
		{
			return null;
		}
	}
}
#end
