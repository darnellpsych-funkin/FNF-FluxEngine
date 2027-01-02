package objects;

import backend.animation.PsychAnimationController;

import flixel.util.FlxSort;
import flixel.util.FlxDestroyUtil;
import flixel.graphics.frames.FlxAtlasFrames;

import openfl.utils.AssetType;
import openfl.utils.Assets;
import haxe.Json;

import backend.Song;
import states.stages.objects.TankmenBG;

typedef CharacterFile = {
	var animations:Array<AnimArray>;
	var image:String;
	var scale:Float;
	var sing_duration:Float;
	var healthicon:String;

	var position:Array<Float>;
	var camera_position:Array<Float>;

	var flip_x:Bool;
	var no_antialiasing:Bool;
	var healthbar_colors:Array<Int>;
	var vocals_file:String;
	@:optional var _editor_isPlayer:Null<Bool>;
}

typedef AnimArray = {
	var anim:String;
	var name:String;
	var fps:Int;
	var loop:Bool;
	var indices:Array<Int>;
	var offsets:Array<Int>;
}

class Character extends #if FLUX_ANIMATE animate.FlxAnimate #else FlxSprite #end // Flux Engine: flixel-animate, para los personajes de V-Slice hechos con Animate
{
	/**
	 * In case a character is missing, it will use this on its place
	**/
	public static final DEFAULT_CHARACTER:String = 'bf';

	public var animOffsets:Map<String, Array<Dynamic>>;
	public var debugMode:Bool = false;
	public var extraData:Map<String, Dynamic> = new Map<String, Dynamic>();

	public var isPlayer:Bool = false;
	public var curCharacter:String = DEFAULT_CHARACTER;

	public var holdTimer:Float = 0;
	public var heyTimer:Float = 0;
	public var specialAnim:Bool = false;
	public var animationNotes:Array<Dynamic> = [];
	public var stunned:Bool = false;
	public var singDuration:Float = 4; //Multiplier of how long a character holds the sing pose
	public var idleSuffix:String = '';
	public var danceIdle:Bool = false; //Character use "danceLeft" and "danceRight" instead of "idle"
	public var skipDance:Bool = false;
	public var selfAnimated:Bool = false; // Flux Engine: canta y baila solo con los eventos de la canción (personajes de V-Slice con script)
	#if FLUX_VSLICE_SCRIPTS
	/** Flux Engine: playAnimation(nombre, reiniciar, ignorarOtras) de V-Slice: hasta que termine, solo la cambian las de ignoreExclusionPref */
	public var canPlayOtherAnims:Bool = true;
	public var ignoreExclusionPref:Array<String> = ['sing'];
	#end

	public var healthIcon:String = 'face';
	public var animationsArray:Array<AnimArray> = [];

	public var positionArray:Array<Float> = [0, 0];
	public var cameraPosition:Array<Float> = [0, 0];
	public var healthColorArray:Array<Int> = [255, 0, 0];

	public var missingCharacter:Bool = false;
	public var missingText:FlxText;
	public var hasMissAnimations:Bool = false;
	public var vocalsFile:String = '';

	//Used on Character Editor
	public var imageFile:String = '';
	public var jsonScale:Float = 1;
	public var noAntialiasing:Bool = false;
	public var originalFlipX:Bool = false;
	public var editorIsPlayer:Null<Bool> = null;

	#if FLUX_VSLICE
	/** Flux Engine: el JSON de V-Slice (data/characters/<id>.json) si el personaje vino de ahí */
	public var vsliceData:Dynamic = null;
	/** Offsets de V-Slice de cada animación. Se aplican al dibujar, multiplicados por la escala. */
	public var vsliceAnimOffsets:Map<String, Array<Float>> = new Map();
	/** "offsets" del personaje en V-Slice (globalOffsets) */
	public var vsliceGlobalOffsets:Array<Float> = [0, 0];
	public var vsliceCurrentOffsets(default, null):Array<Float> = [0, 0];
	#end

	#if FLUX_DAVE_SCRIPTS
	/** Flux Engine: el script de Dave Engine (scripts/characters/<id>.hxc) si el personaje vino de ahí */
	public var daveScript:flux.dave.api.DaveCharacter = null;
	#end

	/** Flux Engine: como `new Character(...)`, pero si es un personaje de V-Slice con script (.hxc) lo crea con él. */
	public static function make(x:Float, y:Float, ?character:String = 'bf', ?isPlayer:Bool = false):Character
	{
		#if FLUX_VSLICE_SCRIPTS
		var scripted:Character = flux.vslice.modules.FluxVSliceModules.createCharacter(character, isPlayer);
		if (scripted != null)
		{
			scripted.setPosition(x, y);
			return scripted;
		}
		#end
		return new Character(x, y, character, isPlayer);
	}

	public function new(x:Float, y:Float, ?character:String = 'bf', ?isPlayer:Bool = false)
	{
		super(x, y);

		#if FLUX_ANIMATE
		anim = new flux.vslice.FluxVSliceAtlas.FluxAnimateController(this); // también cambia `animation`; igual que el de Psych, y además lee atlas de Animate
		#else
		animation = new PsychAnimationController(this);
		#end

		animOffsets = new Map<String, Array<Dynamic>>();
		this.isPlayer = isPlayer;
		changeCharacter(character);
		
		switch(curCharacter)
		{
			case 'pico-speaker':
				skipDance = true;
				loadMappedAnims();
				playAnim("shoot1");
			case 'pico-blazin', 'darnell-blazin':
				skipDance = true;
		}
	}

	public function changeCharacter(character:String)
	{
		animationsArray = [];
		animOffsets = [];
		curCharacter = character;
		var characterPath:String = 'characters/$character.json';

		#if FLUX_VSLICE
		vsliceData = null;
		vsliceAnimOffsets = new Map();
		vsliceGlobalOffsets = [0, 0];
		vsliceCurrentOffsets = [0, 0];
		var vslice:Dynamic = null;
		#end
		#if FLUX_CODENAME
		var codename:Dynamic = null;
		#end

		var path:String = Paths.getPath(characterPath, TEXT);
		#if FLUX_DAVE_SCRIPTS
		// Flux Engine: personaje de Dave Engine (data/characters/<id>.json + scripts/characters/<id>.hxc)
		daveScript = null;
		var dave:Dynamic = flux.dave.DaveCharacters.find(character, path);
		#end
		#if FLUX_VSLICE
		// Flux Engine: el personaje de V-Slice (data/characters/<id>.json), si ningún mod trae uno de Psych con ese nombre
		#if FLUX_DAVE_SCRIPTS if (dave == null) #end
			vslice = flux.vslice.FluxVSliceCharacters.choose(character);
		if (vslice == null)
		#end
		#if FLUX_DAVE_SCRIPTS
		if (dave == null)
		#end
		#if FLUX_CODENAME
		// Flux Engine: o el de Codename (data/characters/<nombre>.xml)
		if ((codename = flux.codename.CodenameCharacters.choose(character, isPlayer, path)) == null && !FileSystem.exists(path))
		#elseif MODS_ALLOWED
		if (!FileSystem.exists(path))
		#else
		if (!Assets.exists(path))
		#end
		{
			path = Paths.getSharedPath('characters/' + DEFAULT_CHARACTER + '.json'); //If a character couldn't be found, change him to BF just to prevent a crash
			missingCharacter = true;
			missingText = new FlxText(0, 0, 300, 'ERROR:\n$character.json', 16);
			missingText.alignment = CENTER;
		}

		try
		{
			#if FLUX_VSLICE
			if (vslice != null)
				loadVSliceCharacter(vslice);
			else
			#end
			#if FLUX_DAVE_SCRIPTS
			if (dave != null)
				loadDaveCharacter(dave);
			else
			#end
			#if FLUX_CODENAME
			if (codename != null)
				loadCharacterFile(codename.json);
			else
			#end
			#if MODS_ALLOWED
			loadCharacterFile(Json.parse(File.getContent(path)));
			#else
			loadCharacterFile(Json.parse(Assets.getText(path)));
			#end
		}
		catch(e:Dynamic)
		{
			trace('Error loading character file of "$character": $e');
		}

		skipDance = false;
		hasMissAnimations = hasAnimation('singLEFTmiss') || hasAnimation('singDOWNmiss') || hasAnimation('singUPmiss') || hasAnimation('singRIGHTmiss');
		recalculateDanceIdle();
		#if FLUX_CODENAME
		if (codename != null) flux.codename.CodenameCharacters.afterLoad(this, codename); // intervalo de baile y cámara de Codename
		#end
		#if FLUX_DAVE_SCRIPTS
		if (daveScript != null) flux.dave.DaveCharacters.afterLoad(this); // danceSnap de Dave Engine
		#end
		#if FLUX_VSLICE
		if (vsliceData != null)
		{
			// danceEvery de V-Slice (0 = no baila nunca)
			var every:Float = vsliceData.danceEvery != null ? vsliceData.danceEvery : 1.0;
			if (every <= 0) skipDance = true;
			else danceEveryNumBeats = Std.int(Math.max(1, Math.round(every)));
		}
		#end
		dance();
	}

	#if FLUX_DAVE_SCRIPTS
	/** Flux Engine: carga un personaje de Dave Engine (su JSON y su script .hxc, ver flux.dave.DaveCharacters). */
	function loadDaveCharacter(info:Dynamic):Void
	{
		isAnimateAtlas = false;
		imageFile = '';
		flux.dave.DaveCharacters.load(this, info);
	}
	#end

	#if flxanimate
	/** Flux Engine: si el nombre de la animación es una etiqueta de la línea de tiempo y no un símbolo del atlas. */
	function isFrameLabel(name:String):Bool
	{
		for (symbol in atlas.anim.symbolDictionary.keys())
			if (symbol.startsWith(name)) return false; // como addBySymbol
		try
		{
			return atlas.anim.getFrameLabel(name) != null;
		}
		catch (e:Dynamic) {}
		return false;
	}
	#end

	public function loadCharacterFile(json:Dynamic)
	{
		isAnimateAtlas = false;

		#if flxanimate
		var animToFind:String = Paths.getPath('images/' + json.image + '/Animation.json', TEXT);
		if (#if MODS_ALLOWED FileSystem.exists(animToFind) || #end Assets.exists(animToFind))
			isAnimateAtlas = true;
		#end
		#if (FLUX_CODENAME && FLUX_ANIMATE)
		// Flux Engine: los atlas de los personajes de Codename se leen con flixel-animate, como en su motor
		var codenameAtlas:Bool = json.codename == true && Paths.fileExists('images/' + json.image + '/Animation.json', TEXT);
		if (codenameAtlas) isAnimateAtlas = false;
		#end

		scale.set(1, 1);
		updateHitbox();

		if(!isAnimateAtlas)
		{
			#if (FLUX_CODENAME && FLUX_ANIMATE)
			if(codenameAtlas) frames = flux.vslice.FluxVSliceAtlas.load(json.image);
			else
			#end
			frames = Paths.getMultiAtlas(json.image.split(','));
		}
		#if flxanimate
		else
		{
			atlas = new FlxAnimate();
			atlas.showPivot = false;
			try
			{
				Paths.loadAnimateAtlas(atlas, json.image);
			}
			catch(e:haxe.Exception)
			{
				FlxG.log.warn('Could not load atlas ${json.image}: $e');
				trace(e.stack);
			}
		}
		#end

		imageFile = json.image;
		jsonScale = json.scale;
		if(json.scale != 1) {
			scale.set(jsonScale, jsonScale);
			updateHitbox();
		}

		// positioning
		positionArray = json.position;
		cameraPosition = json.camera_position;

		// data
		healthIcon = json.healthicon;
		singDuration = json.sing_duration;
		flipX = (json.flip_x != isPlayer);
		healthColorArray = (json.healthbar_colors != null && json.healthbar_colors.length > 2) ? json.healthbar_colors : [161, 161, 161];
		vocalsFile = json.vocals_file != null ? json.vocals_file : '';
		originalFlipX = (json.flip_x == true);
		editorIsPlayer = json._editor_isPlayer;

		// antialiasing
		noAntialiasing = (json.no_antialiasing == true);
		antialiasing = ClientPrefs.data.antialiasing ? !noAntialiasing : false;

		// animations
		animationsArray = json.animations;
		if(animationsArray != null && animationsArray.length > 0) {
			for (anim in animationsArray) {
				var animAnim:String = '' + anim.anim;
				var animName:String = '' + anim.name;
				var animFps:Int = anim.fps;
				var animLoop:Bool = !!anim.loop; //Bruh
				var animIndices:Array<Int> = anim.indices;

				if(!isAnimateAtlas)
				{
					#if (FLUX_CODENAME && FLUX_ANIMATE)
					if(codenameAtlas) flux.codename.CodenameCharacters.addAtlasAnimation(this, anim);
					else
					#end
					if(animIndices != null && animIndices.length > 0)
						animation.addByIndices(animAnim, animName, animIndices, "", animFps, animLoop);
					else
						animation.addByPrefix(animAnim, animName, animFps, animLoop);
				}
				#if flxanimate
				else
				{
					if(animIndices != null && animIndices.length > 0)
						atlas.anim.addBySymbolIndices(animAnim, animName, animIndices, animFps, animLoop);
					else if(isFrameLabel(animName)) // Flux Engine: las animaciones por etiqueta de los personajes de P-Slice
						atlas.anim.addByFrameLabel(animAnim, animName, animFps, animLoop);
					else
						atlas.anim.addBySymbol(animAnim, animName, animFps, animLoop);
				}
				#end

				if(anim.offsets != null && anim.offsets.length > 1) addOffset(anim.anim, anim.offsets[0], anim.offsets[1]);
				else addOffset(anim.anim, 0, 0);
			}
		}
		#if flxanimate
		if(isAnimateAtlas) copyAtlasValues();
		#end
		//trace('Loaded file to character ' + curCharacter);
	}

	override function update(elapsed:Float)
	{
		if(isAnimateAtlas) atlas.update(elapsed);
		#if FLUX_DAVE_SCRIPTS
		if (daveScript != null) flux.dave.DaveCharacters.update(this, elapsed); // el update() del script de Dave Engine
		#end

		if(debugMode || selfAnimated || (!isAnimateAtlas && animation.curAnim == null) || (isAnimateAtlas && (atlas.anim.curInstance == null || atlas.anim.curSymbol == null)))
		{
			super.update(elapsed);
			return;
		}
		#if FLUX_VSLICE_SCRIPTS
		if (!canPlayOtherAnims && isAnimationFinished()) canPlayOtherAnims = true;
		#end

		if(heyTimer > 0)
		{
			var rate:Float = (PlayState.instance != null ? PlayState.instance.playbackRate : 1.0);
			heyTimer -= elapsed * rate;
			if(heyTimer <= 0)
			{
				var anim:String = getAnimationName();
				if(specialAnim && (anim == 'hey' || anim == 'cheer'))
				{
					specialAnim = false;
					dance();
				}
				heyTimer = 0;
			}
		}
		else if(specialAnim && isAnimationFinished())
		{
			specialAnim = false;
			dance();
		}
		else if (getAnimationName().endsWith('miss') && isAnimationFinished())
		{
			dance();
			finishAnimation();
		}

		switch(curCharacter)
		{
			case 'pico-speaker':
				if(animationNotes.length > 0 && Conductor.songPosition > animationNotes[0][0])
				{
					var noteData:Int = 1;
					if(animationNotes[0][1] > 2) noteData = 3;

					noteData += FlxG.random.int(0, 1);
					playAnim('shoot' + noteData, true);
					animationNotes.shift();
				}
				if(isAnimationFinished()) playAnim(getAnimationName(), false, false, animation.curAnim.frames.length - 3);
		}

		if (getAnimationName().startsWith('sing')) holdTimer += elapsed;
		else if(isPlayer) holdTimer = 0;

		if (!isPlayer && holdTimer >= Conductor.stepCrochet * (0.0011 #if FLX_PITCH / (FlxG.sound.music != null ? FlxG.sound.music.pitch : 1) #end) * singDuration)
		{
			dance();
			holdTimer = 0;
		}

		var name:String = getAnimationName();
		if(isAnimationFinished() && hasAnimation('$name-loop'))
			playAnim('$name-loop');

		super.update(elapsed);
	}

	inline public function isAnimationNull():Bool
	{
		return !isAnimateAtlas ? (animation.curAnim == null) : (atlas.anim.curInstance == null || atlas.anim.curSymbol == null);
	}

	var _lastPlayedAnimation:String = ''; // Flux Engine: nunca null
	inline public function getAnimationName():String
	{
		return _lastPlayedAnimation;
	}

	public function isAnimationFinished():Bool
	{
		if(isAnimationNull()) return false;
		return !isAnimateAtlas ? animation.curAnim.finished : atlas.anim.finished;
	}

	public function finishAnimation():Void
	{
		if(isAnimationNull()) return;

		if(!isAnimateAtlas) animation.curAnim.finish();
		else atlas.anim.curFrame = atlas.anim.length - 1;
	}

	public function hasAnimation(anim:String):Bool
	{
		return animOffsets.exists(anim);
	}

	public var animPaused(get, set):Bool;
	private function get_animPaused():Bool
	{
		if(isAnimationNull()) return false;
		return !isAnimateAtlas ? animation.curAnim.paused : atlas.anim.isPlaying;
	}
	private function set_animPaused(value:Bool):Bool
	{
		if(isAnimationNull()) return value;
		if(!isAnimateAtlas) animation.curAnim.paused = value;
		else
		{
			if(value) atlas.pauseAnimation();
			else atlas.resumeAnimation();
		}

		return value;
	}

	public var danced:Bool = false;

	/**
	 * FOR GF DANCING SHIT
	 */
	public function dance(force:Bool = false) // Flux Engine: force es para los personajes de V-Slice con script
	{
		if (!debugMode && !skipDance && !specialAnim)
		{
			#if FLUX_DAVE_SCRIPTS
			if (daveScript != null)
			{
				flux.dave.DaveCharacters.dance(this); // cómo baila el personaje de Dave Engine (y su "-ease")
				return;
			}
			#end
			if(danceIdle)
			{
				danced = !danced;

				if (danced)
					playAnim('danceRight' + idleSuffix);
				else
					playAnim('danceLeft' + idleSuffix);
			}
			else if(hasAnimation('idle' + idleSuffix))
				playAnim('idle' + idleSuffix);
		}
	}

	public function playAnim(AnimName:String, Force:Bool = false, Reversed:Bool = false, Frame:Int = 0):Void
	{
		#if FLUX_VSLICE
		if (vsliceData != null)
		{
			// como V-Slice: "singLEFT-alt" que no existe -> "singLEFT"
			AnimName = vsliceAnimationName(AnimName);
			if (AnimName == null) return;
		}
		#end
		#if FLUX_DAVE_SCRIPTS
		if (daveScript != null)
		{
			// como Dave Engine: canDance / canSing y los sufijos altDanceSuffix / altSingSuffix
			AnimName = flux.dave.DaveCharacters.animationName(this, AnimName);
			if (AnimName == null) return;
		}
		#end
		#if FLUX_VSLICE_SCRIPTS
		if (!canPlayOtherAnims && !canInterrupt(AnimName, Force)) return;
		#end
		specialAnim = false;
		if(!isAnimateAtlas)
		{
			animation.play(AnimName, Force, Reversed, Frame);
		}
		else
		{
			atlas.anim.play(AnimName, Force, Reversed, Frame);
			atlas.update(0);
		}
		_lastPlayedAnimation = AnimName;

		if (hasAnimation(AnimName))
		{
			var daOffset = animOffsets.get(AnimName);
			offset.set(daOffset[0], daOffset[1]);
			#if FLUX_VSLICE
			if (vsliceData != null)
			{
				var vsliceOffset:Array<Float> = vsliceAnimOffsets.get(AnimName);
				vsliceCurrentOffsets = vsliceOffset != null ? vsliceOffset : [0, 0];
			}
			#end
		}
		//else offset.set(0, 0);

		if (curCharacter.startsWith('gf-') || curCharacter == 'gf')
		{
			if (AnimName == 'singLEFT')
				danced = true;

			else if (AnimName == 'singRIGHT')
				danced = false;

			if (AnimName == 'singUP' || AnimName == 'singDOWN')
				danced = !danced;
		}
	}

	#if FLUX_VSLICE_SCRIPTS
	/** Flux Engine: si esa animación puede cortar a una que se puso con "ignorarOtras" (como en V-Slice) */
	function canInterrupt(name:String, restart:Bool):Bool
	{
		if (restart && getAnimationName() == name)
			return true;
		if (ignoreExclusionPref != null)
			for (prefix in ignoreExclusionPref)
				if (name.startsWith(prefix))
					return true;
		return false;
	}
	#end

	function loadMappedAnims():Void
	{
		try
		{
			var songData:SwagSong = Song.getChart('picospeaker', Paths.formatToSongPath(Song.loadedSongName));
			if(songData != null)
				for (section in songData.notes)
					for (songNotes in section.sectionNotes)
						animationNotes.push(songNotes);

			TankmenBG.animationNotes = animationNotes;
			animationNotes.sort(sortAnims);
		}
		catch(e:Dynamic) {}
	}

	function sortAnims(Obj1:Array<Dynamic>, Obj2:Array<Dynamic>):Int
	{
		return FlxSort.byValues(FlxSort.ASCENDING, Obj1[0], Obj2[0]);
	}

	public var danceEveryNumBeats:Int = 2;
	private var settingCharacterUp:Bool = true;
	public function recalculateDanceIdle() {
		var lastDanceIdle:Bool = danceIdle;
		danceIdle = (hasAnimation('danceLeft' + idleSuffix) && hasAnimation('danceRight' + idleSuffix));

		if(settingCharacterUp)
		{
			danceEveryNumBeats = (danceIdle ? 1 : 2);
		}
		else if(lastDanceIdle != danceIdle)
		{
			var calc:Float = danceEveryNumBeats;
			if(danceIdle)
				calc /= 2;
			else
				calc *= 2;

			danceEveryNumBeats = Math.round(Math.max(calc, 1));
		}
		settingCharacterUp = false;
	}

	public function addOffset(name:String, x:Float = 0, y:Float = 0)
	{
		animOffsets[name] = [x, y];
	}

	#if FLUX_VSLICE
	/**
	 * Flux Engine: carga un personaje con el formato de V-Slice (sparrow, multisparrow, packer, animateatlas o multianimateatlas).
	 * Los offsets de las animaciones funcionan como en V-Slice: `offset` queda el del hitbox
	 * y el de la animación se resta al dibujar, multiplicado por la escala (getScreenPosition).
	 */
	function loadVSliceCharacter(data:Dynamic):Void
	{
		isAnimateAtlas = false;
		vsliceData = data;

		var renderType:String = data.renderType != null ? Std.string(data.renderType) : 'sparrow';
		var assetPath:String = Std.string(data.assetPath);
		var anims:Array<Dynamic> = Std.isOfType(data.animations, Array) ? data.animations : [];

		scale.set(1, 1);
		updateHitbox();

		var keys:Array<String> = [assetPath];
		if (renderType.startsWith('multi'))
			for (anim in anims)
				if (anim.assetPath != null && !keys.contains(Std.string(anim.assetPath)))
					keys.push(Std.string(anim.assetPath));
		#if FLUX_ANIMATE
		var settings:Dynamic = data.atlasSettings != null ? data.atlasSettings : {swfMode: true};
		applyStageMatrix = settings.applyStageMatrix == true;
		useRenderTexture = settings.useRenderTexture == true;
		#end
		frames = loadVSliceFrames(renderType, keys, anims #if FLUX_ANIMATE , settings #end);
		if (frames == null)
			trace('[SK V-Slice] $curCharacter: no se encontraron las imágenes de "$assetPath"');
		imageFile = keys.join(',');

		for (anim in anims)
		{
			if (anim.name == null || anim.prefix == null) continue;
			var name:String = Std.string(anim.name);
			var prefix:String = Std.string(anim.prefix);
			var fps:Int = anim.frameRate != null ? Std.int(anim.frameRate) : 24;
			var loop:Bool = (anim.looped == true);
			var indices:Array<Int> = [];
			if (Std.isOfType(anim.frameIndices, Array))
				for (index in (anim.frameIndices : Array<Dynamic>)) indices.push(Std.int(index));

			#if FLUX_ANIMATE
			if (frames == null || !flux.vslice.FluxVSliceAtlas.addAnimation(this, anim)) continue; // el prefijo no está en el atlas
			#else
			if (indices.length > 0)
				animation.addByIndices(name, prefix, indices, '', fps, loop, anim.flipX == true, anim.flipY == true);
			else
				animation.addByPrefix(name, prefix, fps, loop, anim.flipX == true, anim.flipY == true);
			if (!animation.exists(name)) continue; // el prefijo no está en el atlas
			#end

			var offsets:Array<Dynamic> = Std.isOfType(anim.offsets, Array) ? anim.offsets : [];
			var offsetX:Float = offsets.length > 0 ? offsets[0] : 0;
			var offsetY:Float = offsets.length > 1 ? offsets[1] : 0;
			vsliceAnimOffsets.set(name, [offsetX, offsetY]);
			animationsArray.push({anim: name, name: prefix, fps: fps, loop: loop, indices: indices, offsets: [Std.int(offsetX), Std.int(offsetY)]});
		}

		var globalOffsets:Array<Dynamic> = Std.isOfType(data.offsets, Array) ? data.offsets : [];
		vsliceGlobalOffsets = [globalOffsets.length > 0 ? globalOffsets[0] : 0, globalOffsets.length > 1 ? globalOffsets[1] : 0];

		// como resetCharacter de V-Slice: el hitbox se mide con la primera animación de baile
		jsonScale = data.scale != null ? data.scale : 1.0;
		scale.set(jsonScale, jsonScale);
		var start:String = data.startingAnimation != null ? Std.string(data.startingAnimation) : 'idle';
		if (!animation.exists(start)) start = animation.exists('danceLeft') ? 'danceLeft' : 'idle';
		if (animation.exists(start)) animation.play(start, true);
		updateHitbox();
		refreshVSliceOffsets();

		positionArray = [0, 0];
		var cameraOffsets:Array<Dynamic> = Std.isOfType(data.cameraOffsets, Array) ? data.cameraOffsets : [];
		cameraPosition = [cameraOffsets.length > 0 ? cameraOffsets[0] : 0, cameraOffsets.length > 1 ? cameraOffsets[1] : 0];

		healthIcon = (data.healthIcon != null && data.healthIcon.id != null) ? Std.string(data.healthIcon.id) : curCharacter;
		singDuration = (data.singTime != null ? data.singTime : 8.0) / 1.1; // V-Slice cuenta pasos, Psych pasos * 1.1
		originalFlipX = (data.flipX == true);
		flipX = (originalFlipX != isPlayer);
		setVSliceHealthColor(isPlayer);
		vocalsFile = '';
		noAntialiasing = (data.isPixel == true);
		antialiasing = ClientPrefs.data.antialiasing ? !noAntialiasing : false;
		editorIsPlayer = null;
	}

	/**
	 * El color de la barra de vida: en una canción de V-Slice, el de V-Slice (verde el jugador y rojo el oponente). En una de Psych,
	 * el del personaje de Psych con el mismo nombre o el mismo ícono ("bf-spooky" es celeste como "bf").
	 */
	public function setVSliceHealthColor(player:Bool):Void
	{
		healthColorArray = player ? [102, 255, 51] : [255, 0, 0];
		if (PlayState.SONG == null || flux.vslice.FluxVSlice.isVSlice(PlayState.SONG)) return;
		for (id in [curCharacter, healthIcon])
		{
			var psych:Dynamic = flux.vslice.FluxVSliceAssets.readJson(Paths.getPath('characters/$id.json', TEXT));
			if (psych != null && Std.isOfType(psych.healthbar_colors, Array) && (psych.healthbar_colors : Array<Dynamic>).length > 2)
			{
				healthColorArray = psych.healthbar_colors;
				return;
			}
		}
	}

	/** Los dibujos del personaje: uno o varios atlas (`keys`), de Sparrow o de Animate. Null si falta el principal. */
	function loadVSliceFrames(renderType:String, keys:Array<String>, anims:Array<Dynamic> #if FLUX_ANIMATE , settings:Dynamic #end):FlxAtlasFrames
	{
		#if FLUX_ANIMATE
		var list:Array<FlxAtlasFrames> = [];
		for (key in keys)
		{
			// cada animación puede venir de un atlas de otro tipo que el del personaje
			var type:String = renderType;
			var atlasSettings:Dynamic = settings;
			if (key != keys[0])
				for (anim in anims)
					if (anim.assetPath == key)
					{
						if (anim.renderType != null) type = Std.string(anim.renderType);
						if (anim.atlasSettings != null) atlasSettings = anim.atlasSettings;
						break;
					}
			var part:FlxAtlasFrames = null;
			if (type.endsWith('animateatlas'))
				part = flux.vslice.FluxVSliceAtlas.load(key, null, atlasSettings);
			else
			{
				key = flux.vslice.FluxVSliceAtlas.stripLibrary(key);
				if (Paths.fileExists('images/$key.png', IMAGE))
					part = type == 'packer' ? Paths.getPackerAtlas(key) : Paths.getAtlas(key);
			}
			if (part == null)
			{
				if (list.length == 0) return null;
				trace('[SK V-Slice] $curCharacter: no se encontró "$key"');
				continue;
			}
			list.push(part);
		}
		return list.length > 1 ? flux.vslice.FluxVSliceAtlas.combine(list) : list[0];
		#else
		return switch (renderType)
		{
			case 'packer': Paths.getPackerAtlas(keys[0]);
			case 'animateatlas' | 'multianimateatlas': null;
			default: Paths.getMultiAtlas(keys);
		}
		#end
	}

	/** Cada animación usa el offset del hitbox (el de V-Slice se aplica al dibujar). Llamar después de updateHitbox(). */
	public function refreshVSliceOffsets():Void
	{
		for (name in vsliceAnimOffsets.keys())
			addOffset(name, offset.x, offset.y);
	}

	/** Bopper.correctAnimationName de V-Slice: si "singLEFT-alt" no existe, prueba "singLEFT". */
	function vsliceAnimationName(name:String):String
	{
		while (name != null && !hasAnimation(name))
		{
			var dash:Int = name.lastIndexOf('-');
			name = dash > 0 ? name.substring(0, dash) : null;
		}
		return name;
	}

	// ----- para los personajes de V-Slice con script (flux.vslice.api.VSBaseCharacter) -----

	/** Pone la animación tal cual, sin lo que agrega el playAnim de Psych. */
	function vslicePlay(name:String, restart:Bool, reversed:Bool):Void
	{
		_lastPlayedAnimation = name; // antes: al ponerla ya se llama a onAnimationFrame del script
		if (!isAnimateAtlas)
			animation.play(name, restart, reversed, 0);
		#if flxanimate
		else
		{
			atlas.anim.play(name, restart, reversed, 0);
			atlas.update(0);
		}
		#end
	}

	function vsliceSeek(frame:Int):Void
	{
		if (!isAnimateAtlas)
			animation.curAnim.curFrame = Std.int(Math.min(frame, animation.curAnim.numFrames - 1));
		#if flxanimate
		else
			atlas.anim.curFrame = frame;
		#end
	}

	function setVSliceOffsets(value:Array<Float>):Void
		vsliceCurrentOffsets = value;

	function vsliceAnimationNames():Array<String>
	{
		var names:Array<String> = animation.getNameList();
		for (name in animOffsets.keys())
			if (!names.contains(name))
				names.push(name);
		return names;
	}

	override public function getScreenPosition(?result:FlxPoint, ?camera:FlxCamera):FlxPoint
	{
		var output:FlxPoint = super.getScreenPosition(result, camera);
		if (vsliceData != null)
		{
			output.x -= (vsliceCurrentOffsets[0] - vsliceGlobalOffsets[0]) * scale.x;
			output.y -= (vsliceCurrentOffsets[1] - vsliceGlobalOffsets[1]) * scale.y;
		}
		return output;
	}
	#end

	public function quickAnimAdd(name:String, anim:String)
	{
		animation.addByPrefix(name, anim, 24, false);
	}

	// Atlas support
	// special thanks ne_eo for the references, you're the goat!!
	@:allow(states.editors.CharacterEditorState)
	public var isAnimateAtlas(default, null):Bool = false;
	#if flxanimate
	public var atlas:FlxAnimate;
	// Flux Engine: los personajes que se cargan antes de tiempo (alpha = 0.00001) se dibujan una sola vez, para que su imagen ya
	// esté lista: no se ven, pero la placa de video los dibujaba igual en todos los cuadros
	var drawnInvisible:Bool = false;

	public override function draw()
	{
		if(alpha < 0.00196 && shader == null)
		{
			if(drawnInvisible) return;
			drawnInvisible = true;
		}

		var lastAlpha:Float = alpha;
		var lastColor:FlxColor = color;
		if(missingCharacter)
		{
			alpha *= 0.6;
			color = FlxColor.BLACK;
		}

		if(isAnimateAtlas)
		{
			if(atlas.anim.curInstance != null)
			{
				copyAtlasValues();
				atlas.draw();
				alpha = lastAlpha;
				color = lastColor;
				if(missingCharacter && visible)
				{
					missingText.x = getMidpoint().x - 150;
					missingText.y = getMidpoint().y - 10;
					missingText.draw();
				}
			}
			return;
		}
		super.draw();
		if(missingCharacter && visible)
		{
			alpha = lastAlpha;
			color = lastColor;
			missingText.x = getMidpoint().x - 150;
			missingText.y = getMidpoint().y - 10;
			missingText.draw();
		}
	}

	public function copyAtlasValues()
	{
		@:privateAccess
		{
			atlas.cameras = cameras;
			atlas.scrollFactor = scrollFactor;
			atlas.scale = scale;
			atlas.offset = offset;
			atlas.origin = origin;
			atlas.x = x;
			atlas.y = y;
			atlas.angle = angle;
			atlas.alpha = alpha;
			atlas.visible = visible;
			atlas.flipX = flipX;
			atlas.flipY = flipY;
			atlas.shader = shader;
			atlas.antialiasing = antialiasing;
			atlas.colorTransform = colorTransform;
			atlas.color = color;
		}
	}

	public override function destroy()
	{
		atlas = FlxDestroyUtil.destroy(atlas);
		super.destroy();
	}
	#end
}
