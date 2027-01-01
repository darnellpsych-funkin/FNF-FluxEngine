package flux.vslice;

#if FLUX_VSLICE
import objects.Character;
import states.PlayState;
import substates.GameOverSubstate;

/**
 * Personajes de mods de V-Slice (data/characters/<id>.json).
 *
 * Character.changeCharacter() los busca acá cuando no existe el personaje de Psych
 * (characters/<id>.json) y los carga con Character.loadVSliceCharacter().
 */
class FluxVSliceCharacters
{
	/** El JSON de V-Slice del personaje, o null si no hay. */
	public static function find(id:String):Dynamic
	{
		if (id == null || id.length == 0)
			return null;
		var data:Dynamic = FluxVSliceMerge.read(FluxVSliceAssets.findData('data/characters/$id.json'), 'data/characters/$id.json');
		if (data == null)
			data = FluxVSliceMerge.character(id); // uno del juego base de V-Slice al que un mod le cambió los dibujos
		// un personaje de V-Slice tiene "assetPath" y animaciones con "prefix"
		if (data == null || data.assetPath == null || !Std.isOfType(data.animations, Array))
			return null;
		data.assetPath = assetOf(data.assetPath, id);
		for (animation in (data.animations : Array<Dynamic>))
			if (animation != null && animation.assetPath != null)
				animation.assetPath = assetOf(animation.assetPath, id);
		return data;
	}

	/** La imagen de un personaje: en la 0.9 también puede ser desde su carpeta, o una del juego con su nombre nuevo. */
	static function assetOf(path:Dynamic, id:String):String
	{
		var asset:String = FluxVSliceLayout.relative(Std.string(path), 'gameplay/characters/$id');
		var before:String = FluxVSliceNames.old(asset);
		return before != null && !FluxVSliceAssets.hasImage(asset) ? FluxVSliceAssets.imageKey(asset) : asset;
	}

	public static inline function isVSlice(id:String):Bool
		return find(id) != null;

	/** Personajes del juego base de V-Slice que Psych no tiene, y el que más se parece. */
	static var SIMILAR:Map<String, String> = [
		'bf-dark' => 'bf', 'gf-dark' => 'gf', 'spooky-dark' => 'spooky', 'tankman-bloody' => 'tankman',
		'pico-dark' => 'pico-playable', 'pico-christmas' => 'pico-playable', 'pico-holding-nene' => 'pico-playable', 'pico-pixel' => 'bf-pixel', 'pico-player' => 'pico-playable',
		'nene-dark' => 'nene', 'nene-christmas' => 'nene', 'nene-tankmen' => 'nene', 'nene-pixel' => 'gf-pixel', 'otis-speaker' => 'pico-speaker'
	];

	/** El mismo personaje, o el parecido si es uno del juego que ni Flux ni los mods tienen. */
	public static function available(id:String):String
	{
		var other:String = id != null ? SIMILAR.get(id) : null;
		if (other == null || Paths.fileExists('characters/$id.json', TEXT) || find(id) != null)
			return id;
		return other;
	}

	/**
	 * El JSON de V-Slice si es el que hay que usar para ese personaje: gana el de Psych
	 * (characters/<id>.json) de un mod, pero el de V-Slice de un mod le gana al del juego base (así un
	 * mod que cambia a "bf" o a "darnell" se ve como en V-Slice). Null si va el de Psych.
	 */
	public static function choose(id:String):Dynamic
	{
		var data:Dynamic = find(id);
		if (data == null)
			return null;
		var psych:String = Paths.getPath('characters/$id.json', TEXT);
		var hasPsych:Bool = #if MODS_ALLOWED FileSystem.exists(psych) #else openfl.utils.Assets.exists(psych) #end;
		if (!hasPsych)
			return data;
		#if MODS_ALLOWED
		if (psych.startsWith(Paths.mods()))
			return null;
		#end
		return hasImage(data) ? data : null; // un mod que solo cambia el JSON usa la imagen del juego: mejor el de Psych
	}

	/** Si se encuentra la imagen (o el atlas de Adobe Animate) del personaje. */
	static function hasImage(data:Dynamic):Bool
	{
		#if FLUX_ANIMATE
		if (FluxVSliceAtlas.exists(data.assetPath))
			return true;
		var key:String = 'images/' + FluxVSliceAtlas.stripLibrary(data.assetPath);
		#else
		var key:String = 'images/${data.assetPath}';
		#end
		return Paths.fileExists('$key.png', IMAGE) || Paths.fileExists('$key.astc', BINARY);
	}

	/**
	 * BaseCharacter.setScale de V-Slice: cambia la escala sin mover los pies
	 * (el centro de abajo del hitbox) y suma los "offsets" del personaje.
	 */
	public static function setScale(char:Character, value:Float):Void
	{
		var feetX:Float = char.x + char.width / 2;
		var feetY:Float = char.y + char.height;
		var oldScale:Float = char.scale.x;

		char.scale.set(value, value);
		char.updateHitbox();

		var globalX:Float = char.vsliceData != null ? char.vsliceGlobalOffsets[0] : 0;
		var globalY:Float = char.vsliceData != null ? char.vsliceGlobalOffsets[1] : 0;
		char.x = feetX - char.width / 2 + globalX;
		char.y = feetY - char.height + globalY;

		if (char.vsliceData != null)
			char.refreshVSliceOffsets();
		else if (oldScale != 0 && oldScale != value)
		{
			// personaje de Psych: sus offsets estaban pensados para la escala anterior
			var factor:Float = value / oldScale;
			for (name => offsets in char.animOffsets)
				char.animOffsets.set(name, [offsets[0] * factor, offsets[1] * factor]);
		}
		replayAnimation(char);
	}

	/**
	 * Dónde van parados los personajes en los escenarios que trae Psych, con las posiciones de V-Slice (el
	 * centro de abajo): bf, oponente y GF, y cuánto se agrandan si no es 1.
	 */
	static var STAGE_FEET:Map<String, Array<Float>> = [
		'stage' => [989.5, 885, 335, 885, 751.5, 787],
		'spooky' => [989.5, 885, 382, 865, 751.5, 787],
		'philly' => [1020.5, 885, 468, 885, 751.5, 787],
		'limo' => [1217.5, 592, 329.5, 913, 787, 779],
		'mall' => [1177.5, 871, 42, 882, 808.5, 854],
		'mallEvil' => [1297.5, 871, 290.5, 869, 808.5, 854],
		'school' => [1168, 900, 306, 960, 724, 823],
		'schoolEvil' => [1168, 900, 0, 648, 724, 823],
		'tank' => [1090.5, 885, 230.5, 996, 660.5, 730],
		'phillyStreets' => [2151, 1228, 920, 1310, 1453, 1100],
		'phillyBlazin' => [-237, 100, -237, 150, 1353, 1125, 1.75]
	];

	/**
	 * Un personaje de V-Slice en un escenario de Psych: va parado donde lo pone V-Slice (los de Psych se
	 * acomodan con la esquina de arriba y el "position" de su JSON). Devuelve false si es uno de Psych.
	 */
	public static function placeOnPsychStage(game:PlayState, char:Character, role:String):Bool
	{
		if (game == null || char == null || char.vsliceData == null)
			return false;
		var group:FlxSpriteGroup = switch (role)
		{
			case 'bf': game.boyfriendGroup;
			case 'gf': game.gfGroup;
			default: game.dadGroup;
		}
		if (group == null)
			return false;

		// el hitbox se mide con la animación de espera
		#if FLUX_VSLICE_SCRIPTS
		var scripted:flux.vslice.api.VSBaseCharacter = char.selfAnimated ? cast char : null;
		if (scripted != null)
			scripted.resetCharacter(true);
		else
		#end
		{
			char.dance();
			char.updateHitbox();
			char.refreshVSliceOffsets();
		}

		var side:Int = role == 'bf' ? 0 : (role == 'gf' ? 2 : 1);
		var feet:Array<Float> = STAGE_FEET.get(PlayState.curStage);
		if (feet == null) // un escenario de un mod de Psych: donde quedarían los pies de BF, Dad y GF
			feet = [game.BF_X + 219.5, game.BF_Y + 785, game.DAD_X + 235, game.DAD_Y + 785, game.GF_X + 351.5, game.GF_Y + 657];
		char.x = feet[side * 2] - char.width / 2;
		char.y = feet[side * 2 + 1] - char.height;
		setScale(char, char.jsonScale * (feet.length > 6 && side < 2 ? feet[6] : 1)); // también suma sus "offsets"

		// el grupo le suma su posición a lo que se le agrega
		var inside:Bool = group.members.contains(char);
		var finalX:Float = char.x;
		var finalY:Float = char.y;
		if (!inside)
		{
			char.x -= group.x;
			char.y -= group.y;
		}

		var camera:Array<Dynamic> = Std.isOfType(char.vsliceData.cameraOffsets, Array) ? char.vsliceData.cameraOffsets : [0, 0];
		char.cameraPosition = [role == 'bf' ? -camera[0] : camera[0], camera[1]]; // Psych resta la X del jugador
		#if FLUX_VSLICE_SCRIPTS
		if (scripted != null)
		{
			scripted.originalPosition.set(finalX, finalY);
			scripted.resetCameraFocusPoint();
			var stageOffsets:Array<Float> = switch (role)
			{
				case 'bf': [game.boyfriendCameraOffset[0] - 100, game.boyfriendCameraOffset[1] - 100];
				case 'gf': game.girlfriendCameraOffset;
				default: [game.opponentCameraOffset[0] + 150, game.opponentCameraOffset[1] - 100];
			}
			scripted.cameraFocusPoint.x += stageOffsets[0] - (inside ? 0 : group.x);
			scripted.cameraFocusPoint.y += stageOffsets[1] - (inside ? 0 : group.y);
		}
		#end
		return true;
	}

	/** Vuelve a poner la animación actual para que tome el offset nuevo. */
	public static function replayAnimation(char:Character):Void
	{
		var name:String = char.getAnimationName();
		if (name == null || !char.hasAnimation(name) || char.isAnimationNull())
			return;
		var frame:Int = char.isAnimateAtlas ? 0 : char.animation.curAnim.curFrame;
		char.playAnim(name, true, false, frame);
	}

	/**
	 * En V-Slice el game over usa el mismo personaje (firstDeath, deathLoop, deathConfirm).
	 * Si el jugador es de V-Slice y tiene esas animaciones, el game over lo usa a él.
	 */
	public static function setupDeath(boyfriend:Character):Void
	{
		if (boyfriend == null || boyfriend.vsliceData == null || !boyfriend.hasAnimation('firstDeath'))
			return;
		if (GameOverSubstate.characterName == 'bf-dead') // la canción no eligió otro
			GameOverSubstate.characterName = boyfriend.curCharacter;
		var death:Dynamic = boyfriend.vsliceData.death;
		if (death != null && death.preTransitionDelay != null && GameOverSubstate.deathDelay == 0)
			GameOverSubstate.deathDelay = death.preTransitionDelay;
	}

	/**
	 * Si el game over usa al mismo personaje de la canción (en V-Slice es lo normal): queda donde está, y la cámara lo
	 * mira con los "cameraOffsets" de su muerte.
	 */
	public static function diesInPlace(char:Character):Bool
	{
		if (char == null || char.vsliceData == null || PlayState.instance == null || PlayState.instance.boyfriend != char)
			return false;
		var death:Dynamic = char.vsliceData.death;
		var offsets:Array<Dynamic> = (death != null && Std.isOfType(death.cameraOffsets, Array)) ? death.cameraOffsets : [0, 0];
		char.cameraPosition = [offsets[0], offsets[1]];
		return true;
	}

	/** El zoom del game over de V-Slice: el del escenario por el del personaje (death.cameraZoom). 0: se queda el que había. */
	public static function deathZoom(char:Character):Float
	{
		if (char == null || char.vsliceData == null || PlayState.instance == null)
			return 0;
		var death:Dynamic = char.vsliceData.death;
		var stageZoom:Float = FluxVSliceStage.current != null ? FluxVSliceStage.current.cameraZoom : FluxVSliceEvents.stageZoomOf(PlayState.instance);
		return stageZoom * (death != null && death.cameraZoom != null ? death.cameraZoom : 1);
	}

	// ----- combos (los festejos y las quejas de GF y Nene) -----

	/** Los números de las animaciones "combo<N>" o "drop<N>" de un personaje, de menor a mayor. */
	public static function comboCounts(char:Character, prefix:String):Array<Int>
	{
		var counts:Array<Int> = [];
		for (name in char.animOffsets.keys())
		{
			var count:Null<Int> = name.startsWith(prefix) ? Std.parseInt(name.substr(prefix.length)) : null;
			if (count != null && !counts.contains(count))
				counts.push(count);
		}
		counts.sort((a, b) -> a - b);
		return counts;
	}

	/** Al llegar a cierto combo: la animación "combo<N>", si el personaje de V-Slice la tiene. */
	public static function onCombo(char:Character, combo:Int):Void
	{
		if (char == null || char.vsliceData == null || char.selfAnimated)
			return;
		var anim:String = 'combo$combo';
		if (!char.hasAnimation(anim))
			return;
		char.playAnim(anim, true);
		char.specialAnim = true;
	}

	/** Al perder el combo: la "drop<N>" más alta que entre en el combo que llevaba. Devuelve false si no tiene ninguna. */
	public static function onComboBreak(char:Character, lastCombo:Int):Bool
	{
		if (char == null || char.vsliceData == null || char.selfAnimated)
			return false;
		var counts:Array<Int> = comboCounts(char, 'drop');
		var drop:Null<Int> = null;
		for (count in counts)
			if (lastCombo >= count)
				drop = count;
		if (drop != null)
		{
			char.playAnim('drop$drop', true);
			char.specialAnim = true;
		}
		return counts.length > 0;
	}

	/** El personaje del game over en el mismo lugar y tamaño que el jugador. */
	public static function makeDeathCharacter(name:String, player:Character):Character
	{
		var char:Character = Character.make(0, 0, name, true);
		#if FLUX_VSLICE_SCRIPTS
		if (char.selfAnimated)
		{
			var scripted:flux.vslice.api.VSBaseCharacter = cast char;
			scripted.characterType = 'bf';
			scripted.name = 'bf';
			scripted.isDead = true;
		}
		#end
		if (player != null)
		{
			char.scale.set(player.scale.x, player.scale.y);
			char.updateHitbox();
			if (char.vsliceData != null)
				char.refreshVSliceOffsets();
			// el game over pone la cámara en 0, así que va donde se veía en pantalla
			char.x = player.x - FlxG.camera.scroll.x * player.scrollFactor.x;
			char.y = player.y - FlxG.camera.scroll.y * player.scrollFactor.y;
		}
		var death:Dynamic = char.vsliceData != null ? char.vsliceData.death : null;
		var cameraOffsets:Array<Dynamic> = (death != null && Std.isOfType(death.cameraOffsets, Array)) ? death.cameraOffsets : [0, 0];
		char.cameraPosition = [cameraOffsets[0], cameraOffsets[1]];
		return char;
	}
}
#end
