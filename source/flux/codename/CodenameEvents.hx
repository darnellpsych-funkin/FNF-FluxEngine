package flux.codename;

#if FLUX_CODENAME
import backend.BaseStage;
import haxe.Json;
import psychlua.LuaUtils;

/**
 * Eventos de los charts de Codename Engine.
 *
 * En una canción de Codename los hace CodenameGame. Estos son para los charts de Codename guardados como uno de Psych con el
 * editor (ver CodenameData.events): los que Psych no tiene, con todos los parámetros en el valor 1 (JSON):
 *   Camera Zoom, Camera Flash, Camera Modulo Change, HScript Call y Alt Animation Toggle.
 */
class CodenameEvents
{
	public static final BUILT_IN:Array<String> = ['Camera Zoom', 'Camera Flash', 'Camera Modulo Change', 'HScript Call', 'Alt Animation Toggle'];

	static var zoomTween:FlxTween;
	static var stageZoomFor:PlayState;
	static var stageZoom:Float = 1;
	static var bopper:CodenameBopper;
	static var bopperFor:PlayState;

	/** Lo llama PlayState.triggerEvent con cada evento. */
	public static function trigger(game:PlayState, name:String, value1:String, value2:String):Void
	{
		if (!BUILT_IN.contains(name)) return;
		var params:Array<Dynamic> = null;
		try
		{
			var parsed:Dynamic = Json.parse(value1);
			if (Std.isOfType(parsed, Array)) params = parsed;
		}
		catch (e:Dynamic) {}
		if (params == null) return; // no es un evento de Codename (otro mod usa el mismo nombre)

		inline function param(i:Int):Dynamic
			return i < params.length ? params[i] : null;
		inline function steps(i:Int, fallback:Float):Float
		{
			var v:Dynamic = param(i);
			var n:Float = (v == null) ? fallback : Std.parseFloat(Std.string(v));
			return (Math.isNaN(n) ? fallback : n) * Conductor.stepCrochet / 1000 / game.playbackRate;
		}

		switch (name)
		{
			case 'Camera Zoom':
				// [tween, zoom, cámara, duración (steps), ease, dirección, "direct"/"stage", multiplicar]
				var hud:Bool = param(2) == 'camHUD';
				if (stageZoomFor != game)
				{
					stageZoomFor = game;
					stageZoom = game.defaultCamZoom;
				}
				var zoom:Float = toFloat(param(1), 1);
				var target:Float = (param(6) == 'direct' || hud) ? zoom : zoom * stageZoom;
				if (param(7) == true) target *= hud ? game.camHUD.zoom : FlxG.camera.zoom;
				if (hud)
				{
					// Psych vuelve el HUD a 1 solo; el cambio dura hasta el próximo bop
					game.camHUD.zoom = target;
					return;
				}
				if (zoomTween != null) zoomTween.cancel();
				if (param(0) == false || param(4) == 'CLASSIC')
				{
					game.defaultCamZoom = target;
					if (param(0) == false) FlxG.camera.zoom = target;
				}
				else
				{
					var ease:String = (param(4) != null ? Std.string(param(4)) : 'linear') + (param(5) != null ? Std.string(param(5)) : '');
					zoomTween = FlxTween.tween(game, {defaultCamZoom: target}, steps(3, 4), {
						ease: LuaUtils.getTweenEaseByString(ease),
						onComplete: (_) -> zoomTween = null
					});
				}

			case 'Camera Flash':
				// [al revés (fade), color, duración (steps), cámara]
				var camera:FlxCamera = param(3) == 'camHUD' ? game.camHUD : game.camGame;
				var color:FlxColor = colorOf(param(1));
				if (param(0) == true) camera.fade(color, steps(2, 4), false, null, true);
				else camera.flash(color, steps(2, 4), null, true);

			case 'Camera Modulo Change':
				// [cada cuántos beats, fuerza, "BEAT"/"STEP"/"MEASURE", desfase]
				if (bopper == null || bopperFor != game)
				{
					bopper = new CodenameBopper(); // se agrega a los escenarios del PlayState y recibe los beats
					bopperFor = game;
				}
				var every:String = param(2) != null ? Std.string(param(2)).toUpperCase() : 'BEAT';
				var interval:Float = toFloat(param(0), 4);
				bopper.intervalBeats = switch (every)
				{
					case 'STEP': interval / 4;
					case 'MEASURE': interval * 4;
					default: interval;
				}
				bopper.strength = toFloat(param(1), 1);
				bopper.offset = Std.int(toFloat(param(3), 0));
				game.camZoomingMult = 0; // los bops los hace el bopper en el beat que pide Codename

			case 'HScript Call':
				// [función, "arg1,arg2"]
				var args:Array<Dynamic> = param(1) != null && Std.string(param(1)).length > 0 ? cast Std.string(param(1)).split(',') : [];
				if (param(0) != null) game.callOnScripts(Std.string(param(0)), args);

			case 'Alt Animation Toggle':
				// [notas -alt, idle -alt, strumLine]; las notas ya vienen marcadas desde el chart
				var char:objects.Character = switch (value2)
				{
					case 'bf': game.boyfriend;
					case 'gf': game.gf;
					default: game.dad;
				}
				if (char != null)
				{
					char.idleSuffix = (param(0) == true && param(1) == true) ? '-alt' : '';
					char.recalculateDanceIdle();
				}
		}
	}

	static function toFloat(value:Dynamic, fallback:Float):Float
	{
		if (value == null) return fallback;
		var n:Float = Std.parseFloat(Std.string(value));
		return Math.isNaN(n) ? fallback : n;
	}

	public static function colorOf(value:Dynamic):FlxColor
	{
		if (value == null) return FlxColor.WHITE;
		if (Std.isOfType(value, Int) || Std.isOfType(value, Float)) return FlxColor.fromInt(Std.int(value));
		var color:Null<FlxColor> = FlxColor.fromString(Std.string(value));
		return color != null ? color : FlxColor.WHITE;
	}
}

/** Los bops de cámara de "Camera Modulo Change" (cada N beats, con la fuerza que pide el chart). */
class CodenameBopper extends BaseStage
{
	public var intervalBeats:Float = 4;
	public var strength:Float = 1;
	public var offset:Int = 0;

	override function beatHit()
	{
		var g:PlayState = PlayState.instance;
		if (g == null || intervalBeats <= 0 || !g.camZooming || !ClientPrefs.data.camZooms || FlxG.camera.zoom >= 1.35) return;
		if (intervalBeats >= 1)
		{
			var every:Int = Std.int(Math.max(1, Math.round(intervalBeats)));
			if ((curBeat + offset) % every != 0) return;
		}
		FlxG.camera.zoom += 0.015 * strength;
		g.camHUD.zoom += 0.03 * strength;
	}
}
#end
