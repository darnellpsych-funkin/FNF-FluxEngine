package flux.nightmarevision;

#if FLUX_NIGHTMAREVISION
import flixel.FlxCamera;
import flixel.tweens.FlxEase;
import flixel.tweens.FlxTween;
import psychlua.LuaUtils;

using StringTools;

/**
 * Flux Engine: los eventos de chart de NightmareVision que Psych no tiene. Solo en las canciones de mods
 * de NightmareVision, así no chocan con los eventos de otros mods que se llaman igual.
 *
 *   Camera Zoom        valor 1: cuánto multiplicar el zoom del escenario; valor 2: "segundos, ease" (como en
 *                      NightmareVision, el ease es siempre circOut; sin valor 2 el zoom cambia de a poco)
 *   Set Cam Zoom       valor 1: el zoom del escenario
 *   Set Cam Pos        valor 1: "x, y"; valor 2: bf, gf o dad: cuánto se corre la cámara de ese personaje
 *   HUD Fade           valor 1: el alpha del HUD; valor 2: segundos (1 si está vacío)
 *   Camera Fade        valor 1: el alpha de la cámara del juego; valor 2: segundos (1 si está vacío)
 *
 * Y los de los ports de V-Slice para NightmareVision (como el de Weekend 1), con lo que hacen en V-Slice
 * FocusCamera y ZoomCamera:
 *   Set Camera Target  valor 1: "personaje, x, y" (0 = bf, 1 = dad, 2 = gf; otro número = solo x e y): la
 *                      cámara queda fija ahí; vacío = vuelve a seguir a quien canta
 *   Set Camera Zoom    valor 1: el zoom; valor 2: "steps, ease" (vacío = de golpe)
 *
 * Los demás de NightmareVision (Hey!, Add Camera Zoom, Play Animation, Change Character, Screen Shake...)
 * Psych ya los tiene. Después llegan los onTrigger de los scripts de cada evento (NMVScripts).
 */
@:access(states.PlayState)
class NMVEvents
{
	public static final BUILT_IN:Array<String> = ['Camera Zoom', 'Set Cam Zoom', 'Set Cam Pos', 'HUD Fade', 'Camera Fade', 'Set Camera Target', 'Set Camera Zoom'];

	static var zoomTween:FlxTween;
	static var zoomFor:PlayState;

	/** Lo llama PlayState.triggerEvent con cada evento. */
	public static function trigger(game:PlayState, eventName:String, value1:String, value2:String):Void
	{
		if (game == null)
			return;
		if (value1 == null) value1 = '';
		if (value2 == null) value2 = '';
		if (BUILT_IN.contains(eventName) && FluxNightmareVision.isCurrentMod())
			builtIn(game, eventName, value1, value2);
		#if HSCRIPT_ALLOWED
		NMVScripts.triggerEvent(game, eventName, value1, value2);
		#end
	}

	static function builtIn(game:PlayState, eventName:String, value1:String, value2:String):Void
	{
		switch (eventName)
		{
			case 'Camera Zoom':
				if (value1.trim().startsWith('['))
					return; // el de Codename (sus valores son una lista)
				FlxTween.cancelTweensOf(FlxG.camera, ['zoom']);
				var target:Float = game.defaultCamZoom * number(value1, 1);
				if (value2.trim().length > 0)
				{
					var duration:Float = number(value2.split(',')[0], 0);
					if (duration > 0)
						FlxTween.tween(FlxG.camera, {zoom: target}, duration / game.playbackRate, {ease: FlxEase.circOut});
					else
						FlxG.camera.zoom = target;
				}
				game.defaultCamZoom = target;

			case 'Set Cam Zoom':
				game.defaultCamZoom = number(value1, game.defaultCamZoom);

			case 'Set Cam Pos':
				var split:Array<String> = value1.split(',');
				var offset:Array<Float> = [number(split[0], 0), number(split.length > 1 ? split[1] : null, 0)];
				switch (value2.trim().toLowerCase())
				{
					case 'bf' | 'boyfriend':
						game.boyfriendCameraOffset = offset;
					case 'gf' | 'girlfriend':
						game.girlfriendCameraOffset = offset;
					case 'dad' | 'opponent':
						game.opponentCameraOffset = offset;
				}

			case 'HUD Fade' | 'Camera Fade':
				var camera:FlxCamera = eventName == 'HUD Fade' ? game.camHUD : game.camGame;
				FlxTween.cancelTweensOf(camera, ['alpha']);
				var alpha:Float = number(value1, 1);
				var duration:Float = number(value2, 1);
				if (duration > 0)
					FlxTween.tween(camera, {alpha: alpha}, duration / game.playbackRate);
				else
					camera.alpha = alpha;

			case 'Set Camera Target':
				if (value1.trim().length == 0)
				{
					game.isCameraOnForcedPos = false;
					game.moveCameraSection();
					return;
				}
				var split:Array<String> = value1.split(',');
				var character:Null<Int> = Std.parseInt(split[0].trim());
				var x:Float = number(split.length > 1 ? split[1] : null, 0);
				var y:Float = number(split.length > 2 ? split[2] : null, 0);
				var point:Array<Float> = cameraPointOf(game, character == null ? -1 : character);
				game.camFollow.setPosition(point[0] + x, point[1] + y);
				game.isCameraOnForcedPos = true;

			case 'Set Camera Zoom':
				var zoom:Float = number(value1, game.defaultCamZoom);
				var split:Array<String> = value2.split(',');
				var steps:Float = number(split[0], 0);
				var ease:String = split.length > 1 ? split[1].trim() : 'linear';
				if (zoomTween != null && zoomFor == game)
					zoomTween.cancel();
				zoomTween = null;
				if (steps <= 0 || ease.toLowerCase() == 'instant')
				{
					game.defaultCamZoom = zoom;
					FlxG.camera.zoom = zoom;
					return;
				}
				zoomFor = game;
				zoomTween = FlxTween.num(game.defaultCamZoom, zoom, steps * Conductor.stepCrochet / 1000 / game.playbackRate, {
					ease: LuaUtils.getTweenEaseByString(ease),
					onComplete: function(_) zoomTween = null
				}, function(value:Float) {
					game.defaultCamZoom = value;
					if (!game.camZooming)
						FlxG.camera.zoom = value; // sin los "bops" la cámara no va sola hacia defaultCamZoom
				});
		}
	}

	/** Adónde mira la cámara cuando canta ese personaje (0 = bf, 1 = dad, 2 = gf), como lo calcula Psych. */
	static function cameraPointOf(game:PlayState, character:Int):Array<Float>
	{
		var char:objects.Character = switch (character)
		{
			case 0: game.boyfriend;
			case 1: game.dad;
			case 2: game.gf;
			default: null;
		}
		if (char == null)
			return [0, 0];
		var mid = char.getMidpoint();
		var point:Array<Float> = switch (character)
		{
			case 0: [mid.x - 100 - char.cameraPosition[0] + game.boyfriendCameraOffset[0], mid.y - 100 + char.cameraPosition[1] + game.boyfriendCameraOffset[1]];
			case 1: [mid.x + 150 + char.cameraPosition[0] + game.opponentCameraOffset[0], mid.y - 100 + char.cameraPosition[1] + game.opponentCameraOffset[1]];
			default: [mid.x + char.cameraPosition[0] + game.girlfriendCameraOffset[0], mid.y + char.cameraPosition[1] + game.girlfriendCameraOffset[1]];
		}
		mid.put();
		return point;
	}

	static function number(value:Null<String>, fallback:Float):Float
	{
		if (value == null)
			return fallback;
		var n:Float = Std.parseFloat(value.trim());
		return Math.isNaN(n) ? fallback : n;
	}
}
#end
