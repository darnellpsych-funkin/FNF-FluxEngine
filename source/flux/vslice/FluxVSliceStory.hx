package flux.vslice;

#if FLUX_VSLICE
import backend.WeekData;
import flixel.group.FlxGroup.FlxTypedGroup;
import flux.vslice.FluxVSlice.VSliceSongRef;
import haxe.Json;
import objects.MenuCharacter;
#if FLUX_VSLICE_SCRIPTS
import flux.vslice.api.VSLevel;
import flux.vslice.modules.FluxVSliceModules;
#end

using StringTools;

/** Una semana que salió de un level de V-Slice (data/levels/<id>.json). */
typedef VSliceLevelRef =
{
	var id:String;
	var mod:String;
	var data:Dynamic;
}

/**
 * Cómo se ven las semanas de V-Slice en el modo historia: su fondo (un color o un dibujo) y sus props, que bailan
 * con la música del menú, en lugar de los tres personajes de Psych. Con las semanas de Psych no aparece.
 *
 * Si el level tiene un script (`class X extends Level` en un .hxc), se le pregunta a él por los nombres de las
 * canciones, el fondo, los props y si está bloqueado.
 */
class FluxVSliceStory extends FlxTypedGroup<FlxSprite>
{
	static inline var TOP:Float = 56;
	static inline var HEIGHT:Int = 386;

	/** La música del menú va a 102 BPM: Conductor.bpm puede quedar con el de la última canción. */
	static inline var MENU_BPM:Float = 102;

	/** nombre de la semana -> de qué level salió (lo llena FluxVSliceWeeks) */
	public static var levels(default, null):Map<String, VSliceLevelRef> = new Map<String, VSliceLevelRef>();

	var characters:FlxTypedGroup<MenuCharacter>;
	var picture:FlxSprite;
	var props:Array<VSliceProp> = [];
	var shownWeek:String = null;
	var lastStep:Int = -1;

	/** characters y picture: los personajes y el dibujo de fondo de Psych, que se esconden con las semanas de V-Slice. */
	public function new(characters:FlxTypedGroup<MenuCharacter>, picture:FlxSprite)
	{
		super();
		this.characters = characters;
		this.picture = picture;
		visible = false;
	}

	/** Se llama al elegir una semana. */
	public function show(week:WeekData):Void
	{
		var level:VSliceLevelRef = week != null ? levels.get(week.fileName) : null;
		visible = level != null;
		characters.visible = level == null;
		if (level == null)
			return;
		picture.visible = false;
		if (shownWeek == week.fileName)
			return;
		shownWeek = week.fileName;
		lastStep = -1;
		for (member in members)
			if (member != null)
				member.destroy();
		clear();

		var background:FlxSprite = null;
		props = null;
		#if FLUX_VSLICE_SCRIPTS
		var script:VSLevel = scriptOf(level);
		if (script != null)
			FluxVSliceModules.safely('el fondo de la semana ${level.id}', function() {
				background = script.isBackgroundSimple() ? makeColor(script.getBackgroundColor()) : script.buildBackground();
				props = script.buildProps();
			});
		#end
		if (background == null)
			background = makeBackground(level.data.background);
		if (props == null)
			props = makeProps(level.data.props);

		background.setPosition(0, TOP);
		background.setGraphicSize(FlxG.width, HEIGHT);
		background.updateHitbox();
		add(background);
		for (i => prop in props)
			if (prop != null)
			{
				prop.x += FlxG.width * 0.25 * i;
				add(prop);
			}
	}

	/** Se eligió la semana: los props que tienen "confirm" la hacen. */
	public function confirm():Void
	{
		if (visible)
			for (prop in props)
				if (prop != null && prop.hasAnimation('confirm'))
					prop.playAnimation('confirm', true, true);
	}

	override public function update(elapsed:Float):Void
	{
		super.update(elapsed);
		if (!visible || FlxG.sound.music == null)
			return;
		var step:Int = Math.floor(FlxG.sound.music.time / (60000 / MENU_BPM / 4));
		if (step == lastStep)
			return;
		lastStep = step;
		for (prop in props)
			if (prop != null)
				prop.stepHit(step);
	}

	// ----- textos y bloqueo -----

	/** Los nombres de la lista de canciones, o null si la semana es de Psych. */
	public static function trackNames(week:WeekData, difficulty:String):Array<String>
	{
		var level:VSliceLevelRef = week != null ? levels.get(week.fileName) : null;
		if (level == null)
			return null;
		difficulty = Paths.formatToSongPath(difficulty);
		var names:Array<String> = null;
		#if FLUX_VSLICE_SCRIPTS
		var script:VSLevel = scriptOf(level);
		if (script != null)
			FluxVSliceModules.safely('los nombres de la semana ${level.id}', () -> names = script.getSongDisplayNames(difficulty));
		#end
		return names != null ? names : songNames(songsOf(level), difficulty);
	}

	/** Las canciones del level: las del JSON, o las que diga su script. */
	public static function songsOf(level:VSliceLevelRef):Array<String>
	{
		var songs:Array<String> = null;
		#if FLUX_VSLICE_SCRIPTS
		var script:VSLevel = scriptOf(level);
		if (script != null)
			FluxVSliceModules.safely('las canciones de la semana ${level.id}', () -> songs = script.getSongs());
		#end
		if (songs == null)
			songs = Std.isOfType(level.data.songs, Array) ? [for (song in (level.data.songs : Array<Dynamic>)) Std.string(song)] : [];
		return songs;
	}

	/** Las dificultades de la semana: las que le pasan, o las que diga su script (si cambia getDifficulties). */
	public static function difficultiesOf(level:VSliceLevelRef, list:Array<String>):Array<String>
	{
		#if FLUX_VSLICE_SCRIPTS
		var script:VSLevel = scriptOf(level);
		if (script != null)
			FluxVSliceModules.safely('las dificultades de la semana ${level.id}', function() {
				script._difficulties = list;
				list = script.getDifficulties();
			});
		#end
		return list;
	}

	/** El dibujo de una dificultad: el de Psych o, si no está, el del mod de V-Slice (storymenu/difficulties/). */
	public static function difficultyImage(difficulty:String):String
	{
		var image:String = 'menudifficulties/$difficulty';
		var vslice:String = 'storymenu/difficulties/$difficulty';
		for (key in [image, vslice])
			if (Paths.fileExists('images/$key.png', IMAGE) || Paths.fileExists('images/$key.astc', BINARY))
				return key;
		return image;
	}

	public static function isUnlocked(weekName:String):Bool
	{
		#if FLUX_VSLICE_SCRIPTS
		var level:VSliceLevelRef = levels.get(weekName);
		var script:VSLevel = level != null ? scriptOf(level) : null;
		var unlocked:Bool = true;
		if (script != null)
			FluxVSliceModules.safely('el bloqueo de la semana ${level.id}', () -> unlocked = script.isUnlocked() != false);
		return unlocked;
		#else
		return true;
		#end
	}

	public static function isVisible(level:VSliceLevelRef):Bool
	{
		#if FLUX_VSLICE_SCRIPTS
		var script:VSLevel = scriptOf(level);
		if (script != null)
		{
			var shown:Bool = true;
			FluxVSliceModules.safely('la semana ${level.id}', () -> shown = script.isVisible() != false);
			return shown;
		}
		#end
		return level.data.visible != false;
	}

	#if FLUX_VSLICE_SCRIPTS
	static function scriptOf(level:VSliceLevelRef):VSLevel
	{
		var script:VSLevel = FluxVSliceModules.levelFor(level.id);
		if (script != null)
			script._data = level.data;
		return script;
	}
	#end

	/** El nombre de cada canción en esa dificultad: la variación (Erect, Old...) puede llamarse distinto. */
	public static function songNames(ids:Array<String>, difficulty:String):Array<String>
	{
		var names:Array<String> = [];
		for (id in ids)
		{
			var meta:Dynamic = metadata(id, '');
			var name:String = meta != null && meta.songName != null ? Std.string(meta.songName) : id;
			var variations:Array<Dynamic> = meta != null && meta.playData != null && Std.isOfType(meta.playData.songVariations, Array) ? meta.playData.songVariations : [];
			var base:Array<Dynamic> = meta != null && meta.playData != null && Std.isOfType(meta.playData.difficulties, Array) ? meta.playData.difficulties : [];
			if (!base.contains(difficulty))
				for (variation in variations)
				{
					var other:Dynamic = metadata(id, Std.string(variation));
					if (other == null || other.playData == null || !Std.isOfType(other.playData.difficulties, Array))
						continue;
					if ((other.playData.difficulties : Array<Dynamic>).contains(difficulty) && other.songName != null)
					{
						name = Std.string(other.songName);
						break;
					}
				}
			names.push(name);
		}
		return names;
	}

	static function metadata(id:String, variation:String):Dynamic
	{
		var file:String = FluxVSlice.findDataFile(id, 'metadata', variation);
		if (file == null)
			return null;
		try
		{
			return Json.parse(File.getContent(file));
		}
		catch (e:Dynamic)
		{
			return null;
		}
	}

	// ----- dibujos -----

	/** El color de un "#RRGGBB", o null si es el nombre de un dibujo. */
	public static function colorOf(background:Dynamic):Null<Int>
	{
		var text:String = background != null ? Std.string(background).trim() : '#F9CF51';
		if (!text.startsWith('#'))
			return null;
		var color:Null<FlxColor> = FlxColor.fromString(text);
		return color != null ? color : 0xFFF9CF51;
	}

	static function makeColor(color:Int):FlxSprite
	{
		var sprite:FlxSprite = new FlxSprite().makeGraphic(1, 1, FlxColor.WHITE);
		sprite.color = color;
		return sprite;
	}

	public static function makeBackground(background:Dynamic):FlxSprite
	{
		var color:Null<Int> = colorOf(background);
		if (color != null)
			return makeColor(color);
		var graphic = Paths.image(FluxVSliceAssets.imageKey(Std.string(background)));
		if (graphic == null)
			return makeColor(0xFFF9CF51);
		var sprite:FlxSprite = new FlxSprite().loadGraphic(graphic);
		sprite.antialiasing = ClientPrefs.data.antialiasing;
		return sprite;
	}

	/** Los props de un level, con su posición sin contar el lugar que les toca (un cuarto de la pantalla cada uno). */
	public static function makeProps(list:Dynamic):Array<VSliceProp>
	{
		var result:Array<VSliceProp> = [];
		if (!Std.isOfType(list, Array))
			return result;
		for (data in (list : Array<Dynamic>))
			result.push(makeProp(data)); // null si no se pudo: el lugar queda vacío
		return result;
	}

	static function makeProp(data:Dynamic):VSliceProp
	{
		if (data == null || data.assetPath == null)
			return null;
		var asset:String = FluxVSliceAssets.imageKey(Std.string(data.assetPath));
		var animations:Array<Dynamic> = Std.isOfType(data.animations, Array) ? data.animations : [];
		var prop:VSliceProp = new VSliceProp();
		prop.danceEvery = data.danceEvery != null ? data.danceEvery : 1;
		if (animations.length > 0)
			prop.frames = Paths.getSparrowAtlas(asset);
		else
		{
			var graphic = Paths.image(asset);
			if (graphic != null)
				prop.loadGraphic(graphic);
		}
		if (prop.frames == null || prop.frames.numFrames == 0)
		{
			trace('[Flux V-Slice] modo historia: no se encontró el dibujo "$asset"');
			return null;
		}

		var pixel:Bool = data.isPixel == true;
		var scale:Float = (data.scale != null ? data.scale : 1) * (pixel ? 6 : 1);
		prop.scale.set(scale, scale);
		prop.antialiasing = !pixel && ClientPrefs.data.antialiasing;
		prop.alpha = data.alpha != null ? data.alpha : 1;
		prop.flipX = data.flipX == true;
		prop.flipY = data.flipY == true;
		var offsets:Array<Dynamic> = Std.isOfType(data.offsets, Array) ? data.offsets : [0, 0];
		prop.setPosition(offsets[0], offsets[1]);

		for (animation in animations)
		{
			var name:String = Std.string(animation.name);
			var rate:Int = animation.frameRate != null ? Std.int(animation.frameRate) : 24;
			var looped:Bool = animation.looped == true;
			if (Std.isOfType(animation.frameIndices, Array) && (animation.frameIndices : Array<Dynamic>).length > 0)
				prop.animation.addByIndices(name, animation.prefix, animation.frameIndices, '', rate, looped, animation.flipX == true, animation.flipY == true);
			else
				prop.animation.addByPrefix(name, animation.prefix, rate, looped, animation.flipX == true, animation.flipY == true);
			var shift:Array<Dynamic> = Std.isOfType(animation.offsets, Array) ? animation.offsets : [0, 0];
			prop.setAnimationOffsets(name, shift[0], shift[1]);
		}
		if (data.startingAnimation != null && prop.hasAnimation(data.startingAnimation))
			prop.playAnimation(data.startingAnimation);
		else
			prop.dance();
		return prop;
	}
}
#end
