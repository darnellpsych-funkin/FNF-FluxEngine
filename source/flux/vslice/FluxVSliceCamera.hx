package flux.vslice;

#if FLUX_VSLICE
import backend.Conductor;
import flixel.FlxCamera;
import flixel.FlxG;
import flixel.math.FlxPoint;
import flixel.tweens.FlxTween;
import objects.Character;
import states.PlayState;

/**
 * La cámara de las canciones de V-Slice.
 *
 * En Psych la cámara cambia de personaje en cada sección (16 pasos). En V-Slice cambia justo cuando
 * llega un evento `FocusCamera` ({char, x, y, duration, ease}), que además puede moverla con un ease,
 * correrla unos píxeles o llevarla a un punto. Si el chart tiene esos eventos, Flux los sigue y las
 * secciones ya no mueven la cámara.
 *
 * También están acá tweenCameraToPosition y tweenCameraZoom del PlayState de V-Slice, para los scripts.
 */
class FluxVSliceCamera
{
	static var followTween:FlxTween;
	static var zoomTween:FlxTween;

	/** Al empezar una partida. */
	public static function reset():Void
	{
		followTween = null;
		zoomTween = null;
	}

	/** Si la cámara de esta canción la mueven los eventos FocusCamera (y no las secciones). */
	public static function hasFocusEvents():Bool
	{
		var info:Dynamic = FluxVSlice.info(PlayState.SONG);
		return info != null && info.focusEvents == true;
	}

	/**
	 * Psych quiere mover la cámara porque empezó una sección. Devuelve true si en esta canción la
	 * mueven los eventos (antes de que empiece mira al oponente, como V-Slice).
	 */
	public static function sectionMoved(game:PlayState):Bool
	{
		if (!hasFocusEvents())
			return false;
		if (game.startingSong)
			game.moveCamera(true);
		return true;
	}

	/** Si el personaje tiene su cameraFocusPoint de V-Slice (o un script lo movió), la cámara va ahí. */
	public static function focusScripted(game:PlayState, role:String):Bool
	{
		#if FLUX_VSLICE_SCRIPTS
		var char:Character = switch (role)
		{
			case 'bf': game.boyfriend;
			case 'gf': game.gf;
			default: game.dad;
		}
		var point:FlxPoint = char != null ? flux.vslice.modules.VSliceAdapter.focusPoint(char, role) : null;
		if (point == null)
			return false;
		game.camFollow.setPosition(point.x, point.y);
		return true;
		#else
		return false;
		#end
	}

	/** Donde mira la cámara cuando le toca a ese personaje ("bf", "dad" o "gf"). Null si no está. */
	public static function focusOf(game:PlayState, role:String):FlxPoint
	{
		var char:Character = switch (role)
		{
			case 'bf': game.boyfriend;
			case 'gf': game.gf;
			default: game.dad;
		}
		if (char == null)
			return null;
		#if FLUX_VSLICE_SCRIPTS
		var point:FlxPoint = flux.vslice.modules.VSliceAdapter.focusPoint(char, role);
		if (point != null)
			return point;
		#end
		return psychFocus(game, char, role);
	}

	/** Las cuentas de moveCamera de Psych. */
	public static function psychFocus(game:PlayState, char:Character, role:String):FlxPoint
	{
		var mid:FlxPoint = char.getMidpoint();
		var x:Float = mid.x;
		var y:Float = mid.y;
		mid.put();
		return switch (role)
		{
			case 'bf':
				new FlxPoint(x - 100 - char.cameraPosition[0] + game.boyfriendCameraOffset[0], y - 100 + char.cameraPosition[1] + game.boyfriendCameraOffset[1]);
			case 'gf':
				new FlxPoint(x + char.cameraPosition[0] + game.girlfriendCameraOffset[0], y + char.cameraPosition[1] + game.girlfriendCameraOffset[1]);
			default:
				new FlxPoint(x + 150 + char.cameraPosition[0] + game.opponentCameraOffset[0], y - 100 + char.cameraPosition[1] + game.opponentCameraOffset[1]);
		}
	}

	/** El evento FocusCamera de V-Slice. */
	public static function focus(game:PlayState, value:Dynamic):Void
	{
		if (value == null)
			return;
		var isObject:Bool = Type.typeof(value) == TObject;
		var who:Dynamic = isObject ? value.char : value;
		var x:Float = isObject && value.x != null ? value.x : 0;
		var y:Float = isObject && value.y != null ? value.y : 0;

		var role:String = switch (Std.string(who))
		{
			case '0' | 'bf' | 'boyfriend': 'bf';
			case '2' | 'gf' | 'girlfriend': 'gf';
			case '-1': null; // solo la posición
			default: 'dad';
		}
		if (role != null)
		{
			var point:FlxPoint = focusOf(game, role);
			if (point == null)
				return;
			x += point.x;
			y += point.y;
		}

		var ease:String = isObject && value.ease != null ? FluxVSliceEvents.easeName(value) : 'CLASSIC';
		var steps:Float = isObject && value.duration != null ? value.duration : 4;
		switch (ease.toUpperCase())
		{
			case 'CLASSIC': // la cámara va sola, de a poco, como en Psych
				cancelFollow(game);
				game.camFollow.setPosition(x, y);
			case 'INSTANT':
				moveTo(game, x, y, 0);
			default:
				moveTo(game, x, y, steps * Conductor.stepCrochet / 1000 / game.playbackRate, psychlua.LuaUtils.getTweenEaseByString(ease));
		}
		game.callOnScripts('onMoveCamera', [role == 'bf' ? 'boyfriend' : (role != null ? role : 'position')]);
	}

	/** tweenCameraToPosition de V-Slice (`seconds` 0 = de una vez). */
	public static function moveTo(game:PlayState, x:Float, y:Float, seconds:Float, ?ease:Float->Float):Void
	{
		if (game == null || game.camFollow == null)
			return;
		cancelFollow(game);
		game.camFollow.setPosition(x, y);
		if (seconds <= 0)
		{
			FlxG.camera.focusOn(new FlxPoint(x, y));
			return;
		}
		var camera:FlxCamera = FlxG.camera;
		camera.target = null;
		followTween = FlxTween.tween(camera.scroll, {x: x - camera.width / 2, y: y - camera.height / 2}, seconds, {
			ease: ease,
			onComplete: function(_) {
				followTween = null;
				restoreTarget(game);
			}
		});
	}

	/** resetCamera de V-Slice: la cámara vuelve a seguir a camFollow. */
	public static function resetCamera(game:PlayState, resetZoom:Bool = true, cancelTweens:Bool = true, snap:Bool = true):Void
	{
		if (game == null)
			return;
		if (cancelTweens)
		{
			cancelFollow(game);
			if (zoomTween != null)
				zoomTween.cancel();
			zoomTween = null;
		}
		restoreTarget(game);
		if (resetZoom)
			FlxG.camera.zoom = game.defaultCamZoom;
		if (snap)
			FlxG.camera.focusOn(game.camFollow.getPosition());
	}

	public static function cancelFollow(game:PlayState):Void
	{
		if (followTween != null)
		{
			followTween.cancel();
			followTween = null;
			restoreTarget(game);
		}
	}

	static function restoreTarget(game:PlayState):Void
	{
		if (game != null && FlxG.camera.target == null)
			FlxG.camera.follow(game.camFollow, LOCKON, FlxG.camera.followLerp);
	}

	/** El zoom del escenario pasa a `target` en esos segundos (0 = de una vez). */
	public static function zoomTo(game:PlayState, target:Float, seconds:Float, ?ease:Float->Float, snap:Bool = false):Void
	{
		if (game == null)
			return;
		if (zoomTween != null)
			zoomTween.cancel();
		zoomTween = null;
		if (seconds <= 0)
		{
			game.defaultCamZoom = target;
			if (snap)
				FlxG.camera.zoom = target;
			return;
		}
		zoomTween = FlxTween.tween(game, {defaultCamZoom: target}, seconds, {ease: ease, onComplete: function(_) zoomTween = null});
	}

	public static function cancelZoom():Void
	{
		if (zoomTween != null)
			zoomTween.cancel();
		zoomTween = null;
	}
}
#end
