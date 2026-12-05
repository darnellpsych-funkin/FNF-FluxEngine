package flux.pslice;

#if FLUX_PSLICE
import flixel.tweens.FlxTween;
import psychlua.LuaUtils;

/**
 * Los eventos de chart que agrega P-Slice (y que usan los charts que pasó de V-Slice), portados de
 * `source/mikolka/stages/scripts/VSliceEvents.hx` de P-Slice
 * (https://github.com/Psych-Slice/P-Slice, de Mikolka9144, licencia Apache 2.0):
 *
 *   Vslice Scroll Speed  valor 1: multiplicador; valor 2: duración (segundos, 0 = ya)
 *   Set Camera Bopping   valor 1: cada cuántos beats (4); valor 2: fuerza (1)
 *   Target Camera        valor 1: bf/dad/gf (o 0/1/2); valor 2: "x,y,duración (steps),ease"
 *   Zoom Camera          valor 1: "duración (steps),zoom" (relativo al del escenario); valor 2: ease
 *
 * Cambios de Flux: el "bop" usa camZoomingFrequency de PlayState, y si un evento tiene
 * valores inválidos solo avisa en la consola.
 */
class PSliceEvents
{
	public static final NAMES:Array<String> = ['Vslice Scroll Speed', 'Set Camera Bopping', 'Target Camera', 'Zoom Camera'];

	/** Para el editor de charts: nombre y descripción (como los eventos de Psych). */
	public static final EDITOR:Array<Array<String>> = [
		['Vslice Scroll Speed', "Like \"Change Scroll Speed\" (P-Slice).\nValue 1: Scroll Speed Multiplier (1 is default)\nValue 2: Time it takes to change fully in seconds."],
		['Set Camera Bopping', "Camera bop rate and intensity (P-Slice).\nValue 1: Every how many beats (Default: 4)\nValue 2: Intensity multiplier (Default: 1)"],
		['Target Camera', "Moves the camera to a character (P-Slice).\nValue 1: bf, dad or gf (or 0, 1, 2)\nValue 2: \"x,y,duration,ease\"\nOffset in pixels, duration in steps,\nease like \"quadInOut\" (or classic / instant)."],
		['Zoom Camera', "Zooms the camera (P-Slice).\nValue 1: \"duration,zoom\"\nDuration in steps, zoom relative to the stage's.\nValue 2: Ease (like \"quadInOut\")"],
	];

	static var zoomTween:FlxTween;
	static var camTween:FlxTween;

	public static function trigger(game:PlayState, eventName:String, value1:String, value2:String, flValue1:Null<Float>, flValue2:Null<Float>):Void
	{
		switch (eventName)
		{
			case 'Vslice Scroll Speed':
				if (game.songSpeedType == 'constant')
					return;
				if (flValue1 == null) flValue1 = 1;
				if (flValue2 == null) flValue2 = 0;
				var newValue:Float = ClientPrefs.getGameplaySetting('scrollspeed') * flValue1;
				if (flValue2 <= 0)
					game.songSpeed = newValue;
				else
					game.songSpeedTween = FlxTween.tween(game, {songSpeed: newValue}, flValue2 / game.playbackRate, {
						ease: FlxEase.quadInOut,
						onComplete: function(_) game.songSpeedTween = null
					});

			case 'Set Camera Bopping':
				var rate:Float = Std.parseFloat(value1);
				var intensity:Float = Std.parseFloat(value2);
				game.camZoomingFrequency = Math.isNaN(rate) ? 4 : rate;
				game.camZoomingMult = Math.isNaN(intensity) ? 1 : intensity;

			case 'Target Camera':
				var values:Array<String> = (value2 == null ? '' : value2).split(',');
				if (values.length != 4)
				{
					trace('[Flux P-Slice] Target Camera: el valor 2 tiene que ser "x,y,duración,ease" ($value2)');
					return;
				}
				var ease:String = StringTools.trim(values.pop()).toLowerCase();
				var numbers:Array<Float> = [for (v in values) Std.parseFloat(v)];
				for (n in numbers)
					if (Math.isNaN(n))
					{
						trace('[Flux P-Slice] Target Camera: números inválidos ($value2)');
						return;
					}

				var x:Float = numbers[0];
				var y:Float = numbers[1];
				var duration:Float = numbers[2] * (Conductor.stepCrochet / 1000);
				switch (StringTools.trim(value1 == null ? '' : value1).toLowerCase())
				{
					case 'bf' | 'boyfriend' | '0':
						if (game.boyfriend == null) return;
						x += game.boyfriend.getMidpoint().x - 100 - game.boyfriend.cameraPosition[0] + game.boyfriendCameraOffset[0];
						y += game.boyfriend.getMidpoint().y - 100 + game.boyfriend.cameraPosition[1] + game.boyfriendCameraOffset[1];
					case 'dad' | '1':
						if (game.dad == null) return;
						x += game.dad.getMidpoint().x + 150 + game.dad.cameraPosition[0] + game.opponentCameraOffset[0];
						y += game.dad.getMidpoint().y - 100 + game.dad.cameraPosition[1] + game.opponentCameraOffset[1];
					case 'gf' | 'girlfriend' | '2':
						if (game.gf == null) return;
						x += game.gf.getMidpoint().x + game.gf.cameraPosition[0] + game.girlfriendCameraOffset[0];
						y += game.gf.getMidpoint().y + game.gf.cameraPosition[1] + game.girlfriendCameraOffset[1];
				}

				@:privateAccess game.isCameraOnForcedPos = true;
				if (camTween != null)
					camTween.cancel();
				camTween = null;
				if (ease == 'classic' || ease == 'instant')
				{
					game.camFollow.setPosition(x, y);
					if (ease == 'instant')
						FlxG.camera.snapToTarget();
				}
				else
					camTween = FlxTween.tween(game.camFollow, {x: x, y: y}, duration / game.playbackRate, {
						ease: LuaUtils.getTweenEaseByString(ease),
						onComplete: function(_) camTween = null
					});

			case 'Zoom Camera':
				var values:Array<String> = (value1 == null ? '' : value1).split(',');
				var numbers:Array<Float> = [for (v in values) Std.parseFloat(v)];
				if (numbers.length != 2 || Math.isNaN(numbers[0]) || Math.isNaN(numbers[1]))
				{
					trace('[Flux P-Slice] Zoom Camera: el valor 1 tiene que ser "duración,zoom" ($value1)');
					return;
				}
				var target:Float = numbers[1] * game.defaultStageZoom;
				if (zoomTween != null)
					zoomTween.cancel();
				zoomTween = FlxTween.tween(game, {defaultCamZoom: target}, (Conductor.stepCrochet / 1000) * numbers[0] / game.playbackRate, {
					ease: LuaUtils.getTweenEaseByString(value2),
					onStart: function(_) game.camZoomingDecay = 7,
					onComplete: function(_) {
						game.defaultCamZoom = target;
						game.camZoomingDecay = 1;
						zoomTween = null;
					}
				});
		}
	}
}
#end
