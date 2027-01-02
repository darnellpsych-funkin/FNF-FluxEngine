package flux.codename;

#if FLUX_CODENAME_SCRIPTS
import flixel.math.FlxPoint;
import flixel.math.FlxPoint.FlxCallbackPoint;
import objects.Character;

/**
 * Flux Engine: cómo canta y baila un personaje en una canción de Codename Engine.
 *
 * Psych deja de moverlo (`selfAnimated`) y se usan las reglas de Codename: cada animación tiene un "contexto" que dice cuándo
 * vuelve a bailar (`SING` y `MISS`, cuando pasa `holdTime`; `NONE`, cuando termina; `LOCK`, nunca sola) y el script del personaje
 * (`data/characters/<nombre>.hx`) la puede cambiar o cancelar (`onPlayAnim`, `onDance`, `onGetCamPos`...).
 */
@:keep
@:access(states.PlayState)
class CodenameSinger
{
	static inline final KEY:String = 'codenameSinger';

	public var character(default, null):Character;

	/** Qué está haciendo: `SING`, `MISS`, `DANCE`, `LOCK` o `NONE`. */
	public var context:String = 'DANCE';

	/** Cuándo cantó por última vez, en la canción. */
	public var lastHit:Float = Math.NEGATIVE_INFINITY;

	public var danceOnBeat:Bool = true;
	public var beatOffset:Int = 0;
	public var skipNegativeBeats:Bool = false;
	public var stunned:Bool = false;

	/** El jugador tiene una tecla apretada: sigue en la pose. */
	public var held:Bool = false;

	/** Lo que se corre la cámara al mirarlo; empieza con lo que dice el escenario. */
	public var cameraOffset(default, null):FlxPoint = new FlxPoint();

	/** El `x`/`y` del XML del personaje. */
	public var globalOffset(default, null):FlxPoint;

	/** Sus scripts. */
	public var scripts(default, null):Array<CodenameScript> = [];

	/** Lo que dice su XML (ver `CodenameData.character`), o null si es un personaje de Psych. */
	public var info(default, null):Dynamic;

	var mirrored:Bool = false;
	var globalX:Float = 0;
	var globalY:Float = 0;
	var stunnedTime:Float = 0;
	var leftRight:Bool = false;
	var girlfriend:Bool = false;

	/** El de un personaje: la primera vez deja de moverlo Psych. */
	public static function of(character:Character):CodenameSinger
	{
		if (character == null) return null;
		var singer:CodenameSinger = character.extraData.get(KEY);
		if (singer == null)
		{
			singer = new CodenameSinger(character);
			character.extraData.set(KEY, singer);
			CodenameGame.join(singer);
		}
		return singer;
	}

	function new(character:Character)
	{
		this.character = character;
		var game:PlayState = PlayState.instance;
		// los que pone PlayState ya tienen sumada su posición
		var placed:Bool = game != null && [game.boyfriendGroup, game.dadGroup, game.gfGroup].indexOf(cast CodenameGame.layerOf(character)) >= 0;
		info = character.extraData.get(CodenameCharacters.INFO);
		girlfriend = placed && info == null && CodenameGame.layerOf(character) == game.gfGroup;
		character.selfAnimated = true;
		character.specialAnim = false;
		leftRight = character.hasAnimation('danceLeft') && character.hasAnimation('danceRight');
		globalOffset = new FlxCallbackPoint(onGlobalOffset);
		if (info != null) detach(placed);
	}

	/**
	 * En Codename el `x`/`y` del XML corren el dibujo y no el lugar del personaje. Se pasan a los offsets de las animaciones, así
	 * los scripts ven y ponen la misma posición que allá.
	 */
	function detach(placed:Bool):Void
	{
		var x:Float = character.positionArray[0];
		var y:Float = character.positionArray[1];
		for (offsets in character.animOffsets)
		{
			offsets[0] -= x;
			offsets[1] -= y;
		}
		character.offset.x -= x;
		character.offset.y -= y;
		if (placed)
		{
			character.x -= x;
			character.y -= y;
		}
		character.positionArray = [0, 0];
		mirrored = info.swapped == true;
		// (de a uno: cada cambio avisa a onGlobalOffset)
		globalX = info.x;
		globalOffset.x = globalX;
		globalY = info.y;
		globalOffset.y = globalY;
	}

	function onGlobalOffset(point:FlxPoint):Void
	{
		var x:Float = (point.x - globalX) * (mirrored ? -1 : 1);
		var y:Float = point.y - globalY;
		globalX = point.x;
		globalY = point.y;
		if (x == 0 && y == 0) return;
		for (offsets in character.animOffsets)
		{
			offsets[0] -= x;
			offsets[1] -= y;
		}
		character.offset.x -= x;
		character.offset.y -= y;
	}

	/** `addOffset` desde un script: el dibujo sigue corrido lo que dice el XML. */
	public function addOffset(name:String, ?x:Null<Float>, ?y:Null<Float>):Void
	{
		if (x == null) x = 0;
		if (y == null) y = 0;
		character.addOffset(name, info == null ? x : x - globalX * (mirrored ? -1 : 1), info == null ? y : y - globalY);
	}

	//
	// Las animaciones
	//

	/** Si alguno de sus scripts tiene esa función. */
	public function listens(name:String):Bool
	{
		for (script in scripts)
			if (script.active && script.has(name)) return true;
		return false;
	}

	/** Le avisa a sus scripts, con un evento que pueden cambiar o cancelar. */
	public function announce(name:String, fields:Dynamic):Dynamic
	{
		var event:Dynamic = fields.cancel != null ? fields : CodenameScript.makeEvent(fields);
		for (script in scripts)
			if (script.active) script.run(name, [event]);
		return event;
	}

	/** Llama una función de sus scripts. */
	public function tell(name:String, ?args:Array<Dynamic>):Void
	{
		for (script in scripts)
			if (script.active) script.run(name, args);
	}

	public function playAnim(name:String, ?force:Null<Bool>, ?context:String, ?reversed:Null<Bool>, ?frame:Null<Int>):Void
	{
		if (context == null) context = 'NONE';
		if (listens('onPlayAnim'))
		{
			var event:Dynamic = announce('onPlayAnim', {animName: name, force: force, reverse: reversed == true, startingFrame: frame == null ? 0 : frame, context: context});
			if (event.cancelled == true) return;
			name = event.animName;
			force = event.force;
			reversed = event.reverse;
			frame = event.startingFrame;
			context = event.context;
		}
		if (name == null || !character.hasAnimation(name)) return;
		character.playAnim(name, force != false, reversed == true, frame == null ? 0 : frame);
		this.context = context;
		if (context == 'SING' || context == 'MISS') lastHit = Conductor.songPosition;
	}

	/** Canta una flecha: con el sufijo ("-alt", "miss") si tiene esa animación, o sin él. */
	public function playSingAnim(direction:Int, ?suffix:String, ?context:String, ?force:Null<Bool>, ?reversed:Null<Bool>, ?frame:Null<Int>):Void
	{
		if (suffix == null) suffix = '';
		if (context == null) context = 'SING';
		var name:String = singName(direction) + suffix;
		if (listens('onPlaySingAnim'))
		{
			var event:Dynamic = announce('onPlaySingAnim', {
				animName: name, direction: direction, suffix: suffix, context: context, reversed: reversed == true, frame: frame == null ? 0 : frame, force: force
			});
			if (event.cancelled == true) return;
			if (event.direction != direction || event.suffix != suffix) name = singName(event.direction) + event.suffix;
			direction = event.direction;
			context = event.context;
			reversed = event.reversed;
			frame = event.frame;
			force = event.force;
		}
		if (!character.hasAnimation(name)) name = singName(direction);
		playAnim(name, force, context, reversed, frame);
	}

	static final DIRECTIONS:Array<String> = ['singLEFT', 'singDOWN', 'singUP', 'singRIGHT'];

	static function singName(direction:Int):String
	{
		// (con otra cantidad de teclas, las de PlayState son por columna)
		var names:Array<String> = PlayState.instance != null && PlayState.instance.singAnimations.length == 4 ? PlayState.instance.singAnimations : DIRECTIONS;
		return names[(direction < 0 ? 0 : direction) % names.length];
	}

	public function dance(?_:Dynamic):Void
	{
		if (character.debugMode) return;
		if (listens('onDance') && announce('onDance', {danced: character.danced}).cancelled == true) return;
		if (leftRight)
		{
			character.danced = !character.danced;
			playAnim((character.danced ? 'danceLeft' : 'danceRight') + character.idleSuffix, null, 'DANCE');
		}
		else playAnim('idle' + character.idleSuffix, null, 'DANCE');
	}

	/** Baila, si lo que está haciendo ya terminó. */
	public function tryDance(?_:Dynamic):Void
	{
		if (listens('onTryDance') && announce('onTryDance', {}).cancelled == true) return;
		switch (context)
		{
			case 'SING', 'MISS':
				if (lastHit + Conductor.stepCrochet * character.singDuration < Conductor.songPosition) dance();
			case 'DANCE':
				dance();
			case 'LOCK':
				if (character.isAnimationNull()) dance();
			default:
				if (character.isAnimationNull() || character.isAnimationFinished()) dance();
		}
	}

	/** En cada cuadro. */
	public function update(elapsed:Float):Void
	{
		if (stunned)
		{
			stunnedTime += elapsed;
			if (stunnedTime > 5 / 60)
			{
				stunned = false;
				stunnedTime = 0;
			}
		}
		if (!held && context != 'DANCE') tryDance();
		held = false;
	}

	public function beat(beat:Int):Void
	{
		if (skipNegativeBeats && beat < 0) return;
		var interval:Int = character.danceEveryNumBeats;
		if (danceOnBeat && !held && interval > 0 && (beat + beatOffset) % interval == 0) tryDance();
	}

	//
	// La cámara
	//

	/** A dónde mira la cámara cuando le toca: lo mismo que `getCameraPosition` de Codename. */
	public function cameraPoint():FlxPoint
	{
		var point:FlxPoint = character.getMidpoint(new FlxPoint());
		point.x += character.cameraPosition[0] * (character.isPlayer ? -1 : 1) + globalOffset.x + cameraOffset.x;
		point.y += character.cameraPosition[1] + globalOffset.y + cameraOffset.y;
		if (!girlfriend) // la GF de Psych no lleva esto
		{
			point.x += character.isPlayer ? -100 : 150;
			point.y -= 100;
		}
		if (listens('onGetCamPos'))
		{
			var event:Dynamic = announce('onGetCamPos', {x: point.x, y: point.y});
			point.set(event.x, event.y);
		}
		return point;
	}
}
#end
