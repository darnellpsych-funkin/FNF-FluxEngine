package flux.notes;

import objects.StrumNote;

/**
 * SKEngine: SK Options > Ayudas para tocar > Fondo de los carriles: una franja negra detrás de las flechas, para ver bien las
 * notas aunque el escenario tenga muchos colores.
 *
 * Sigue a cada flecha, así que también va con el middlescroll, las canciones con más teclas y los modcharts.
 * La idea es de Uli Engine de xUsoCarrusoX3 (https://github.com/xUsoCarrusoX3/Uli-engine, "Lane Underlay").
 */
class FluxLanes extends FlxTypedGroup<FlxSprite>
{
	/** Cuánto sobresale la franja a los lados. */
	static inline final MARGIN:Float = 10;

	var game:PlayState;
	var lanes:Array<{x:Float, right:Float, alpha:Float}> = [];

	public static var enabled(get, never):Bool;
	inline static function get_enabled():Bool
		return ClientPrefs.data.laneAlpha > 0;

	public function new(game:PlayState)
	{
		super();
		this.game = game;
		active = false;
		cameras = [game.camHUD];
	}

	/** Justo antes de dibujar: las flechas ya están donde van en este cuadro. */
	override function draw():Void
	{
		lanes.resize(0);
		collect(game.playerStrums);
		if (ClientPrefs.data.lanesOf == 'all') collect(game.opponentStrums);
		lanes.sort((a, b) -> a.x < b.x ? -1 : a.x > b.x ? 1 : 0);

		var used:Int = 0;
		var i:Int = 0;
		while (i < lanes.length)
		{
			// las que están juntas y se ven igual van en una sola franja
			var first = lanes[i];
			var right:Float = first.right;
			var width:Float = first.right - first.x;
			while (++i < lanes.length && lanes[i].x - right < width * .6 && Math.abs(lanes[i].alpha - first.alpha) < .02) right = Math.max(right, lanes[i].right);

			var lane:FlxSprite = members[used];
			if (lane == null)
			{
				lane = new FlxSprite().makeGraphic(1, 1, FlxColor.BLACK);
				lane.origin.set();
				lane.scrollFactor.set();
				lane.active = false;
				lane.antialiasing = false;
				add(lane);
			}
			lane.visible = true;
			lane.cameras = cameras;
			lane.alpha = first.alpha * ClientPrefs.data.laneAlpha;
			lane.setPosition(first.x - MARGIN, -200);
			lane.scale.set(right - first.x + MARGIN * 2, FlxG.height + 400);
			used++;
		}
		for (j in used...length) members[j].visible = false;
		super.draw();
	}

	function collect(strums:FlxTypedGroup<StrumNote>):Void
	{
		if (strums == null) return;
		for (strum in strums)
			if (strum != null && strum.exists && strum.visible && strum.alpha > .01)
				lanes.push({x: strum.x, right: strum.x + strum.width, alpha: Math.min(1, strum.alpha)});
	}

	override function destroy():Void
	{
		game = null;
		super.destroy();
	}
}
