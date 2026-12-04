package fluxmodchart;

import modchart.backend.core.ModifierParameters;
import modchart.backend.core.VisualParameters;
import modchart.backend.math.Vector3;
import modchart.engine.PlayField;
import modchart.engine.modifiers.Modifier;
import modcharting.NoteMovement;
import modcharting.NotePositionData;
import modcharting.Playfield;
import modcharting.PlayfieldRenderer;

/**
 * Un modificador de FunkinModchart que pone cada flecha y nota donde la pondría Modcharting Tools.
 *
 * Va justo después de `reverse` (el que hace el scroll en FunkinModchart) y cambia la posición
 * entera: los modificadores de FunkinModchart que vienen después se siguen sumando.
 * FunkinModchart hace la perspectiva igual que Modcharting Tools (FOV de 90°, z * 0.001 desde el
 * centro de la pantalla), así que las posiciones, el tamaño y el orden por z quedan iguales.
 * Las notas largas las dibuja FunkinModchart siguiendo el mismo camino.
 */
class FluxMTBridge extends Modifier
{
	public static inline var NAME:String = 'fluxmodchart';

	public var renderer:PlayfieldRenderer;
	public var playfield:Playfield;

	var data:NotePositionData = new NotePositionData();
	var lastParams:ModifierParameters = null;
	var lastData:NotePositionData = null;

	public function new(pf:PlayField, renderer:PlayfieldRenderer, playfield:Playfield)
	{
		super(pf);
		this.renderer = renderer;
		this.playfield = playfield;
	}

	/** Pone el puente en un PlayField de FunkinModchart (o actualiza el que ya tiene). */
	public static function attach(field:PlayField, renderer:PlayfieldRenderer, playfield:Playfield):FluxMTBridge
	{
		if (field == null)
			return null;
		var group = field.modifiers;
		var existing:Dynamic = group.modifiers.get(NAME);
		if (existing != null && Std.isOfType(existing, FluxMTBridge))
		{
			var bridge:FluxMTBridge = cast existing;
			bridge.renderer = renderer;
			bridge.playfield = playfield;
			return bridge;
		}

		var bridge = new FluxMTBridge(field, renderer, playfield);
		group.addScriptedModifier(NAME, bridge);

		// moverlo justo después de reverse (FunkinModchart los corre en el orden en que se agregaron)
		@:privateAccess {
			var mods = group.__sortedModifiers;
			var ids = group.__sortedIDs;
			var last = group.__modifierCount - 1;
			var target = 0;
			for (i in 0...last)
			{
				if (ids[i] == 'reverse')
				{
					target = i + 1;
					break;
				}
			}
			var i = last;
			while (i > target)
			{
				mods[i] = mods[i - 1];
				ids[i] = ids[i - 1];
				i--;
			}
			mods[target] = bridge;
			ids[target] = NAME;
		}
		return bridge;
	}

	override public function shouldRun(params:ModifierParameters):Bool
		return renderer != null && renderer.drawing && renderer.exists;

	inline function mtLane(params:ModifierParameters):Int
		return params.lane + (params.player >= 1 ? NoteMovement.keyCount : 0);

	function compute(params:ModifierParameters):NotePositionData
	{
		lastParams = params;
		lastData = null;
		var lane = mtLane(params);
		if (lane < 0 || lane >= NoteMovement.defaultStrumX.length)
			return null;
		var pfIndex = renderer.playfields.indexOf(playfield);
		if (pfIndex < 0)
			pfIndex = 0;
		if (params.isTapArrow)
			lastData = renderer.getNoteData(data, lane, pfIndex, params.hitTime, params.distance);
		else
			lastData = renderer.getStrumData(data, lane, pfIndex);
		return lastData;
	}

	override public function render(curPos:Vector3, params:ModifierParameters):Vector3
	{
		var d = compute(params);
		if (d == null)
			return curPos;
		// Modcharting Tools guarda la esquina de la flecha; FunkinModchart usa el centro
		var lane = d.lane;
		var width:Float = lane < NoteMovement.strumWidths.length ? NoteMovement.strumWidths[lane] : NoteMovement.arrowSize;
		var height:Float = lane < NoteMovement.strumHeights.length ? NoteMovement.strumHeights[lane] : NoteMovement.arrowSize;
		curPos.x = d.x + width * 0.5;
		curPos.y = d.y + height * 0.5;
		curPos.z = d.z;
		return curPos;
	}

	override public function visuals(visuals:VisualParameters, params:ModifierParameters):VisualParameters
	{
		// FunkinModchart llama render y después visuals con los mismos parámetros
		var d = params == lastParams ? lastData : compute(params);
		if (d == null)
			return visuals;

		// Modcharting Tools usa la escala de verdad; FunkinModchart la multiplica por la del sprite
		var start = renderer.getStartScale(d.lane);
		if (start != 0)
		{
			visuals.scaleX *= d.scaleX / start;
			visuals.scaleY *= d.scaleY / start;
		}
		visuals.angleZ += d.angle;
		visuals.alpha *= d.alpha;
		// con z de 1000 o más Modcharting Tools la manda al infinito (no se ve)
		if (d.z >= 1000)
			visuals.alpha = 0;
		visuals.skewX += d.skewX;
		visuals.skewY += d.skewY;
		if (d.stealthGlow != 0)
		{
			// el brillo de stealth/sudden/hidden del fork de Glowsoony
			visuals.glow = Math.min(1, Math.max(0, visuals.glow + d.stealthGlow));
			visuals.glowR = d.glowRed;
			visuals.glowG = d.glowGreen;
			visuals.glowB = d.glowBlue;
		}
		return visuals;
	}
}
