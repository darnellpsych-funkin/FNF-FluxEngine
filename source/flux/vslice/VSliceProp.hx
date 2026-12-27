package flux.vslice;

#if FLUX_VSLICE
/**
 * Un prop de un escenario de V-Slice (StageProp / Bopper).
 *
 * Igual que en V-Slice, el offset de cada animación no reemplaza a `offset`:
 * se resta al dibujar, multiplicado por la escala (ver getScreenPosition).
 *
 * Los scripts lo crean con `new StageProp()` y `new Bopper(cada cuántos beats)`.
 */
class VSliceProp extends #if FLUX_VSLICE_SCRIPTS flux.vslice.api.VSFunkinSprite #elseif FLUX_ANIMATE animate.FlxAnimate #else FlxSprite #end
{
	/** Nombre del prop en el JSON del escenario (getNamedProp) */
	public var name:String = null;

	/** Orden de dibujo: los números más altos van adelante */
	public var zIndex:Int = 0;

	/** Baila cada cuántos beats (0 = nunca). Acepta fracciones de 0.25. */
	public var danceEvery:Float = 0;

	/** Si es true, reinicia la animación cada vez que baila (como los props de V-Slice) */
	public var shouldBop:Bool = true;

	/** Si es null se decide solo: danceLeft/danceRight si existen, si no idle */
	public var shouldAlternate:Null<Bool> = null;

	public var idleSuffix:String = '';

	/** Offsets de V-Slice por animación */
	public var animOffsets:Map<String, Array<Float>> = new Map();

	public var currentOffsets(default, null):Array<Float> = [0, 0];

	/** Se suma a los offsets de todas las animaciones. */
	public var globalOffsets:Array<Float> = [0, 0];

	/** Con playAnimation(nombre, reiniciar, true) queda en false hasta que termina: mientras, las demás no la cortan. */
	public var canPlayOtherAnims:Bool = true;

	/** Animaciones que se pueden poner igual aunque `canPlayOtherAnims` sea false. */
	public var ignoreExclusionPref:Array<String> = [];

	public var isPixel:Bool = false;

	var hasDanced:Bool = false;

	public function setAnimationOffsets(name:String, x:Float, y:Float):Void
	{
		animOffsets.set(name, [x, y]);
		if (animation.curAnim != null && animation.curAnim.name == name)
			currentOffsets = [x, y];
	}

	/** Donde lo puso el escenario (resetPosition vuelve ahí). */
	public var originalPosition:FlxPoint = new FlxPoint();

	public function resetPosition():Void
		setPosition(originalPosition.x, originalPosition.y);

	#if !FLUX_VSLICE_SCRIPTS
	public function hasAnimation(name:String):Bool
		return animation.exists(name);

	public function getCurrentAnimation():String
		return animation.curAnim != null ? animation.curAnim.name : '';
	#end

	public function playAnimation(name:String, restart:Bool = false, ignoreOther:Bool = false, reversed:Bool = false):Void
	{
		if (!animation.exists(name))
			return;
		if (!canPlayOtherAnims && !(restart && animation.curAnim != null && animation.curAnim.name == name))
		{
			var allowed:Bool = false;
			for (prefix in ignoreExclusionPref)
				if (StringTools.startsWith(name, prefix))
					allowed = true;
			if (!allowed)
				return;
		}
		animation.play(name, restart, reversed, 0);
		if (ignoreOther)
			canPlayOtherAnims = false;
		var offsets:Array<Float> = animOffsets.get(name);
		currentOffsets = offsets != null ? offsets : [0, 0];
	}

	public function dance(forceRestart:Bool = false):Void
	{
		if (shouldAlternate == null)
			shouldAlternate = animation.exists('danceLeft$idleSuffix') && animation.exists('danceRight$idleSuffix');

		if (shouldAlternate)
		{
			playAnimation(hasDanced ? 'danceRight$idleSuffix' : 'danceLeft$idleSuffix', forceRestart);
			hasDanced = !hasDanced;
		}
		else
			playAnimation('idle$idleSuffix', forceRestart);
	}

	override public function update(elapsed:Float):Void
	{
		super.update(elapsed);
		if (!canPlayOtherAnims && (animation.curAnim == null || animation.curAnim.finished))
			canPlayOtherAnims = true;
	}

	/** Los eventos de un Bopper que un script puede cambiar (stepHit llama al de los pasos). */
	public function onStepHit(event:Dynamic):Void {}

	/** Bopper.onStepHit de V-Slice */
	public function stepHit(step:Int):Void
	{
		if (danceEvery > 0 && (step % (danceEvery * 4)) == 0)
			dance(shouldBop);
	}

	override public function getScreenPosition(?result:FlxPoint, ?camera:FlxCamera):FlxPoint
	{
		var output:FlxPoint = super.getScreenPosition(result, camera);
		output.x -= (currentOffsets[0] + globalOffsets[0]) * scale.x;
		output.y -= (currentOffsets[1] + globalOffsets[1]) * scale.y;
		return output;
	}
}
#end
