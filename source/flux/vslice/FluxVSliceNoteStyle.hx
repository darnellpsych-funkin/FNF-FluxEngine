package flux.vslice;

#if FLUX_VSLICE
import backend.Song;
import flixel.FlxSprite;
import flixel.graphics.FlxGraphic;
import flixel.graphics.frames.FlxAtlasFrames;
import flixel.math.FlxPoint;
import flixel.math.FlxRect;
import flux.keys.FluxKeys;
import objects.Note;
import objects.NoteSplash;
import objects.StrumNote;
import openfl.media.Sound;

using StringTools;

/** Una imagen de un estilo, con lo que dice el JSON (y lo que falta, del estilo de respaldo). */
typedef StyleAsset =
{
	/** La imagen, como la encuentra Paths (sin "images/" ni la extensión). */
	var image:String;
	var scale:Float;
	var offsets:Array<Float>;
	var isPixel:Bool;
	var alpha:Float;
	var data:Dynamic;
}

/**
 * Flux Engine: las skins de notas de V-Slice (`data/notestyles/<id>.json`): las notas, las largas, los receptores, los
 * splashes, los "hold covers", la cuenta regresiva, las calificaciones y los números del combo.
 *
 * La de una canción es `playData.noteStyle` de su metadata. Lo que un estilo no trae sale del que dice en `fallback`, y al
 * final de los del juego ("funkin" o "pixel"), que acá son las notas de Flux: por eso solo se usa una imagen si el mod la
 * tiene. Así también funciona un mod que solo cambia las imágenes de las notas del juego (`shared/images/notes.png`).
 *
 * Todo queda donde lo pone V-Slice: cada imagen se centra en su carril, con sus `offsets`.
 */
class FluxVSliceNoteStyle
{
	/** El de la canción, o null si son las notas de siempre. */
	public static var current(default, null):FluxVSliceNoteStyle = null;

	static var cache:Map<String, FluxVSliceNoteStyle> = new Map();

	static final DIRECTIONS:Array<String> = ['left', 'down', 'up', 'right'];

	/** El centro de un carril, desde la izquierda del receptor de Psych (110 px) y desde donde empieza en V-Slice. */
	static inline var LANE_CENTER:Float = 55;
	static inline var STRUM_SIZE:Float = 110;
	static inline var VSLICE_STRUM_X:Float = 82.25;
	static inline var VSLICE_STRUM_Y:Float = 80.5;

	public var id(default, null):String;
	public var data(default, null):Dynamic;
	public var fallback(default, null):FluxVSliceNoteStyle = null;

	/** De cuál de los del juego viene: "funkin" o "pixel". */
	public var base(default, null):String = 'funkin';

	function new(id:String, data:Dynamic)
	{
		this.id = id;
		this.data = data;
	}

	// ------------------------------------------------------------- la canción

	/** La skin se la puso un mod a una canción de Psych. */
	static var reskinned:Bool = false;

	/** Lo que decía la canción antes de ponerle la skin. */
	static var before:{song:SwagSong, splashSkin:String} = null;

	/** Al salir de la partida: los editores y las opciones usan las notas de siempre, y la canción se guarda como era. */
	public static function clear():Void
	{
		current = null;
		reskinned = false;
		if (before == null) return;
		before.song.splashSkin = before.splashSkin;
		before = null;
	}

	/** PlayState lo llama antes de crear las notas. Devuelve cómo se ve la interfaz ("normal", "pixel"...). */
	public static function setup(song:SwagSong, stageUI:String):String
	{
		clear();
		cache.clear();
		before = {song: song, splashSkin: song.splashSkin};
		var info:Dynamic = FluxVSlice.info(song);
		if (info == null)
		{
			reskin(song, stageUI);
			return stageUI;
		}

		var id:String = info.noteStyle != null ? Std.string(info.noteStyle) : 'funkin';
		var style:FluxVSliceNoteStyle = fetch(id);
		if (style == null) return stageUI;
		current = style;

		style.setupSplashes(song);
		if (style.base == 'pixel') return stageUI.endsWith('pixel') ? stageUI : 'pixel';
		return stageUI.endsWith('pixel') ? 'normal' : stageUI;
	}

	/**
	 * Un mod de V-Slice que solo cambia las notas del juego también sirve en las canciones de Psych, si no tienen sus propias
	 * notas (las de la canción, las de su mod o las que eligió el jugador en las opciones).
	 */
	static function reskin(song:SwagSong, stageUI:String):Void
	{
		#if MODS_ALLOWED
		if ((song.arrowSkin != null && song.arrowSkin.length > 1) || Note.getNoteSkinPostfix().length > 0) return;
		var pixel:Bool = stageUI.endsWith('pixel');
		for (image in [Note.defaultNoteSkin, 'NOTE_assets'])
			if (FileSystem.exists(Paths.modFolders('images/' + (pixel ? 'pixelUI/' : '') + image + '.png'))) return;
		var style:FluxVSliceNoteStyle = fetch(pixel ? 'pixel' : 'funkin');
		if (style == null || (style.asset('note') == null && style.asset('noteStrumline') == null)) return;
		current = style;
		reskinned = true;
		if (song.splashSkin == null || song.splashSkin.length == 0) style.setupSplashes(song);
		#end
	}

	/** Un estilo por su id. Los del juego también: sirven para saber si un mod les cambió las imágenes. */
	public static function fetch(id:String):FluxVSliceNoteStyle
	{
		if (id == null || id.length == 0) id = 'funkin';
		if (cache.exists(id)) return cache.get(id);

		var path:String = FluxVSliceAssets.findData('data/notestyles/$id.json');
		var data:Dynamic = path == null ? null : FluxVSliceMerge.apply('data/notestyles/$id.json', FluxVSliceAssets.readJson(path));
		var builtin:Dynamic = id == 'funkin' || id == 'pixel' ? builtin(id == 'pixel') : null;
		if (data == null && builtin == null)
		{
			trace('[Flux V-Slice] No está el estilo de notas "$id" (data/notestyles/$id.json): van las notas de siempre.');
			cache.set(id, null);
			return null;
		}

		var style = new FluxVSliceNoteStyle(id, data != null ? data : {assets: builtin});
		cache.set(id, style); // (antes de seguir: un fallback que apunta a sí mismo no da vueltas para siempre)
		if (data != null && builtin != null)
		{
			// el mod reemplaza el del juego: lo que no dice queda como era
			style.fallback = new FluxVSliceNoteStyle(id, {assets: builtin});
			style.fallback.base = id;
		}
		else if (data != null)
			style.fallback = fetch(data.fallback != null ? Std.string(data.fallback) : 'funkin');
		style.base = builtin != null ? id : (style.fallback != null ? style.fallback.base : 'funkin');
		return style;
	}

	// ------------------------------------------------------------- el JSON

	function field(name:String, key:String):Dynamic
	{
		var own:Dynamic = data.assets != null ? Reflect.field(data.assets, name) : null;
		var value:Dynamic = own != null ? Reflect.field(own, key) : null;
		if (value != null) return value;
		return fallback != null && fallback != this ? fallback.field(name, key) : null;
	}

	var assets:Map<String, StyleAsset> = new Map();

	/** Lo que dice el estilo de una imagen, o null si es la de siempre (el mod no la trae). */
	public function asset(name:String):StyleAsset
	{
		if (assets.exists(name)) return assets.get(name);
		var image:String = imageOf(field(name, 'assetPath'));
		if (image == null) image = imageOf(field(name, 'assetPathNew'));
		var result:StyleAsset = image == null ? null : {
			image: image,
			scale: number(field(name, 'scale'), 1),
			offsets: point(field(name, 'offsets')),
			isPixel: field(name, 'isPixel') == true,
			alpha: number(field(name, 'alpha'), 1),
			data: dataOf(name)
		};
		assets.set(name, result);
		return result;
	}

	/** Los `data` de una imagen: cada dato que falta sale del estilo de respaldo. */
	function dataOf(name:String):Dynamic
	{
		var result:Dynamic = fallback != null && fallback != this ? fallback.dataOf(name) : {};
		var own:Dynamic = data.assets != null ? Reflect.field(data.assets, name) : null;
		if (own != null && own.data != null)
			for (key in Reflect.fields(own.data))
				if (Reflect.field(own.data, key) != null) Reflect.setField(result, key, Reflect.field(own.data, key));
		return result;
	}

	/** La imagen si la trae un mod. Las del juego que no cambió nadie, no: esas son las de Flux. */
	static function imageOf(path:Dynamic):String
	{
		if (path == null) return null;
		var key:String = withoutLibrary(Std.string(path).trim());
		if (key.length == 0) return null;
		#if MODS_ALLOWED
		for (extension in ['png', 'astc', 'dds', 'ktx'])
			if (FileSystem.exists(Paths.modFolders('images/$key.$extension'))) return key;
		#end
		return null;
	}

	/** "shared:notes" -> "notes" (Flux busca en todas las bibliotecas del mod). */
	static inline function withoutLibrary(path:String):String
		return path.substr(path.indexOf(':') + 1);

	static function number(value:Dynamic, fallback:Float):Float
	{
		if (value == null) return fallback;
		var parsed:Float = Std.parseFloat(Std.string(value));
		return Math.isNaN(parsed) ? fallback : parsed;
	}

	static function point(value:Dynamic):Array<Float>
	{
		if (!Std.isOfType(value, Array)) return [0, 0];
		var list:Array<Dynamic> = value;
		return [number(list[0], 0), number(list[1], 0)];
	}

	/** Agrega una animación de un JSON de V-Slice. Devuelve si encontró sus cuadros. */
	static function addAnimation(sprite:FlxSprite, name:String, anim:Dynamic, looped:Bool = false):Bool
	{
		if (anim == null || anim.prefix == null || sprite.frames == null) return false;
		var prefix:String = Std.string(anim.prefix);
		var frameRate:Float = number(anim.frameRate, 24);
		var loops:Bool = anim.looped != null ? anim.looped == true : looped;
		if (Std.isOfType(anim.frameIndices, Array) && (anim.frameIndices : Array<Dynamic>).length > 0)
			sprite.animation.addByIndices(name, prefix, [for (index in (anim.frameIndices : Array<Dynamic>)) Std.int(index)], '', frameRate, loops,
				anim.flipX == true, anim.flipY == true);
		else
			sprite.animation.addByPrefix(name, prefix, frameRate, loops, anim.flipX == true, anim.flipY == true);
		return sprite.animation.exists(name);
	}

	// ------------------------------------------------------------- las notas

	/** El estilo de una nota: el de su tipo (`NoteKind` con `noteStyleId`) o el de la canción. */
	static function styleOf(note:Note):FluxVSliceNoteStyle
	{
		#if FLUX_VSLICE_SCRIPTS
		if (note.noteType != null && note.noteType.length > 0)
		{
			var own:String = flux.vslice.modules.FluxVSliceModules.noteStyleOf(note.noteType);
			if (own != null)
			{
				var style:FluxVSliceNoteStyle = fetch(own);
				if (style != null) return style;
			}
		}
		#end
		return current;
	}

	/** Le pone las imágenes a una nota (o a un pedazo de una larga). false: que siga Psych. */
	public static function note(note:Note, skin:String):Bool
	{
		note.vsliceStyle = null;
		if (skin.length > 0 || note.noteData < 0 || note.vslicePlain) return false; // tiene una textura propia
		var style:FluxVSliceNoteStyle = styleOf(note);
		if (style == null) return false;
		return note.isSustainNote ? style.applyHold(note) : style.applyNote(note);
	}

	/** Psych le pone el tipo a la nota después de crearla: si ese tipo tiene su propio estilo, acá se cambia. */
	public static function onType(note:Note):Void
	{
		if (note.texture == null || note.texture.length > 0) return;
		if (note.vsliceStyle != null && !PlayState.isPixelStage
			&& (note.noteType == 'Hurt Note' || (reskinned && !COMMON_TYPES.contains(note.noteType))))
		{
			makePlain(note);
			return;
		}
		var style:FluxVSliceNoteStyle = styleOf(note);
		if (style == null || style == note.vsliceStyle) return;
		if (note.isSustainNote)
		{
			if (style.applyHold(note)) style.placeEnd(note);
		}
		else style.applyNote(note);
	}

	/** Los tipos de nota de Psych que se ven como las demás. */
	static var COMMON_TYPES:Array<String> = ['', 'Alt Animation', 'Hey!', 'No Animation', 'GF Sing'];

	/** Vuelve a las notas de Psych, que se pintan con un shader: una Hurt Note tiene que verse distinta de las otras. */
	static function makePlain(note:Note):Void
	{
		note.vslicePlain = true;
		note.scale.set(1, 1);
		note.reloadNote();
		if (note.rgbShader != null) note.rgbShader.enabled = true;
		var name:String = FluxKeys.laneAnim(note, true);
		if (note.isSustainNote)
		{
			note.animation.play(name + 'holdend');
			note.updateHitbox();
			note.offsetX = (Note.swagWidth * FluxKeys.noteScale - note.width) / 2;
			note.alpha = note.multAlpha = 0.6;
			return;
		}
		note.animation.play(name + 'Scroll');
		note.offsetX = 0;
		note.centerOffsets();
		note.centerOrigin();
	}

	function applyNote(note:Note):Bool
	{
		var look:StyleAsset = asset('note');
		if (look == null) return false;
		var atlas:FlxAtlasFrames = Paths.getSparrowAtlas(look.image);
		if (atlas == null) return false;

		note.frames = atlas;
		var name:String = FluxKeys.laneAnim(note, true) + 'Scroll';
		if (!addAnimation(note, name, Reflect.field(look.data, DIRECTIONS[FluxKeys.dir4(note.noteData)]))) return false;
		note.animation.play(name);
		finish(note, look);
		note.scale.set(look.scale * FluxKeys.noteScale, look.scale * FluxKeys.noteScale);
		note.updateHitbox();
		note.offsetX = LANE_CENTER * FluxKeys.noteScale - note.width / 2;
		return true;
	}

	function applyHold(note:Note):Bool
	{
		var look:StyleAsset = asset('holdNote');
		if (look == null) return false;
		var atlas:FlxAtlasFrames = holdFrames(look);
		if (atlas == null) return false;

		var last:String = note.animation.curAnim != null ? note.animation.curAnim.name : null;
		var height:Float = note.height;
		note.frames = atlas;
		var direction:String = DIRECTIONS[FluxKeys.dir4(note.noteData)];
		var color:String = FluxKeys.laneAnim(note, true);
		note.animation.addByPrefix(color + 'hold', '$direction hold', 24, true);
		note.animation.addByPrefix(color + 'holdend', '$direction end', 24, true);
		finish(note, look);
		note.scale.set(look.scale * FluxKeys.noteScale, look.scale * FluxKeys.noteScale);
		if (last != null && note.animation.exists(last))
		{
			note.animation.play(last);
			if (!last.endsWith('end')) note.scale.y = height / note.frameHeight; // le cambiaron la imagen: sigue igual de larga
		}
		note.updateHitbox();
		return true;
	}

	function finish(note:Note, look:StyleAsset):Void
	{
		note.vsliceStyle = this;
		note.antialiasing = ClientPrefs.data.antialiasing && !look.isPixel;
		if (note.rgbShader != null) note.rgbShader.enabled = false;
	}

	/**
	 * Una nota larga de V-Slice es una tira de 8 columnas: por cada dirección, el cuerpo (que se repite) y la punta, que llega
	 * hasta el 90% del alto (en las de píxeles, entera).
	 */
	static function holdFrames(look:StyleAsset):FlxAtlasFrames
	{
		var graphic:FlxGraphic = Paths.image(look.image);
		if (graphic == null) return null;
		var atlas:FlxAtlasFrames = FlxAtlasFrames.findFrame(graphic);
		if (atlas != null) return atlas;

		atlas = new FlxAtlasFrames(graphic);
		var width:Float = graphic.width / 8;
		for (i in 0...4)
		{
			var height:Float = graphic.height * (look.isPixel ? 1 : 0.9);
			atlas.addAtlasFrame(FlxRect.get(width * i * 2, 0, width, graphic.height), FlxPoint.get(width, graphic.height), FlxPoint.get(0, 0),
				DIRECTIONS[i] + ' hold0000');
			atlas.addAtlasFrame(FlxRect.get(width * (i * 2 + 1), 0, width, height), FlxPoint.get(width, height), FlxPoint.get(0, 0),
				DIRECTIONS[i] + ' end0000');
		}
		return atlas;
	}

	/**
	 * El largo y el lugar de un pedazo de nota larga (Psych los calcula para sus propias imágenes): la punta con su tamaño y
	 * el anterior estirado hasta ella. Lo llama Note al terminar de crear uno.
	 */
	public static function placeHold(note:Note, previous:Note, speed:Float):Void
	{
		if (note.vsliceStyle != null) note.vsliceStyle.placeEnd(note);
		if (previous.isSustainNote && previous.vsliceStyle != null)
		{
			previous.scale.y = Conductor.stepCrochet / 100 * 1.05 * speed;
			// (en los demás casos PlayState lo lleva a los 44 px de alto de un pedazo de Psych)
			if (PlayState.isPixelStage) previous.scale.y *= Note.SUSTAIN_SIZE / previous.frameHeight;
			previous.updateHitbox();
		}
	}

	function placeEnd(note:Note):Void
	{
		var look:StyleAsset = asset('holdNote');
		note.animation.play(FluxKeys.laneAnim(note, true) + 'holdend');
		note.scale.set(look.scale * FluxKeys.noteScale, look.scale * FluxKeys.noteScale);
		note.updateHitbox();
		note.offsetX = LANE_CENTER * FluxKeys.noteScale - note.width / 2 - look.offsets[0];
		note.alpha = note.multAlpha = look.alpha;
	}

	// ------------------------------------------------------------- los receptores

	/** Las imágenes de un receptor. false: que siga Psych. */
	public static function strum(strum:StrumNote, lane:Int):Bool
	{
		strum.styleX = strum.styleY = 0;
		if (current == null || !isDefaultSkin(strum.texture)) return false;
		var look:StyleAsset = current.asset('noteStrumline');
		if (look == null) return false;
		var atlas:FlxAtlasFrames = Paths.getSparrowAtlas(look.image);
		if (atlas == null) return false;

		strum.frames = atlas;
		var direction:String = DIRECTIONS[FluxKeys.dir4(lane)];
		if (!addAnimation(strum, 'static', Reflect.field(look.data, direction + 'Static'))) return false;
		if (!addAnimation(strum, 'pressed', Reflect.field(look.data, direction + 'Press')))
			addAnimation(strum, 'pressed', Reflect.field(look.data, direction + 'Static'));
		if (!addAnimation(strum, 'confirm', Reflect.field(look.data, direction + 'Confirm')))
			addAnimation(strum, 'confirm', Reflect.field(look.data, direction + 'Press'));

		strum.animation.play('static');
		strum.antialiasing = ClientPrefs.data.antialiasing && !look.isPixel;
		strum.useRGBShader = false;
		if (strum.rgbShader != null) strum.rgbShader.enabled = false;
		var factor:Float = FluxKeys.noteScale;
		strum.scale.set(look.scale * factor, look.scale * factor);
		strum.updateHitbox();
		// desde el centro del carril: V-Slice pone la imagen por su esquina y el estilo la corre con sus offsets
		strum.styleX = (look.offsets[0] + strum.width / factor / 2 - VSLICE_STRUM_X) * factor;
		strum.styleY = (look.offsets[1] + strum.height / factor / 2 - VSLICE_STRUM_Y) * factor;
		strum.width = strum.height = STRUM_SIZE * factor;
		return true;
	}

	static function isDefaultSkin(texture:String):Bool
	{
		if (texture == null || texture.length == 0) return true;
		var own:String = PlayState.SONG != null ? PlayState.SONG.arrowSkin : null;
		return texture.startsWith(Note.defaultNoteSkin) || (own != null && own.length > 0 && texture.startsWith(own));
	}

	// ------------------------------------------------------------- los splashes

	/** Si el estilo no usa splashes. */
	public static var splashesOff(default, null):Bool = false;

	function setupSplashes(song:SwagSong):Void
	{
		var settings:Dynamic = dataOf('noteSplash');
		splashesOff = settings.enabled == false;
		if (splashesOff) return;
		var look:StyleAsset = asset('noteSplash');
		if (look == null) return;
		var atlas:FlxAtlasFrames = Paths.getSparrowAtlas(look.image);
		if (atlas == null) return;

		var config:NoteSplashConfig = NoteSplash.createConfig();
		config.scale = look.scale;
		config.allowRGB = false;
		config.allowPixel = false;
		var rate:Int = Std.int(number(settings.framerateDefault, 24));
		var variance:Int = Std.int(number(settings.framerateVariance, 2));
		for (i in 0...DIRECTIONS.length)
		{
			var list:Dynamic = Reflect.field(settings, DIRECTIONS[i] + 'Splashes');
			if (!Std.isOfType(list, Array)) continue;
			var anims:Array<Dynamic> = list;
			for (j in 0...anims.length)
			{
				var anim:Dynamic = anims[j];
				if (anim == null || anim.prefix == null) continue;
				var prefix:String = Std.string(anim.prefix);
				var size:FlxPoint = frameSize(atlas, prefix);
				if (size == null) continue;
				// V-Slice la centra en el receptor a su manera (offset de 30% de su tamaño); Psych, a la suya
				var x:Float = -87.8 - look.offsets[0] * look.scale + 0.3 * size.x * look.scale;
				var y:Float = -124.6 - look.offsets[1] * look.scale + 0.3 * size.y * look.scale;
				size.put();
				var indices:Array<Int> = Std.isOfType(anim.frameIndices, Array) ? [for (index in (anim.frameIndices : Array<Dynamic>)) Std.int(index)] : [];
				NoteSplash.addAnimationToConfig(config, look.scale, '${DIRECTIONS[i]} $j', prefix, [rate - variance, rate + variance], [x, y], indices, i + j * 4);
			}
		}
		if (!config.animations.keys().hasNext()) return;
		NoteSplash.configs.set('images/${look.image}', config);
		song.splashSkin = look.image;
	}

	/** El tamaño del primer cuadro que empieza con un nombre, o null. */
	static function frameSize(atlas:FlxAtlasFrames, prefix:String):FlxPoint
	{
		for (frame in atlas.frames)
			if (frame.name != null && frame.name.startsWith(prefix)) return FlxPoint.get(frame.sourceSize.x, frame.sourceSize.y);
		return null;
	}

	// ------------------------------------------------------------- calificaciones, números y cuenta

	/** La imagen de una calificación ("sick", "good"...) del estilo de la canción, o null si es la de siempre. */
	public static function judgement(name:String):StyleAsset
	{
		if (current == null || name == null || name.length == 0) return null;
		return current.asset('judgement' + name.charAt(0).toUpperCase() + name.substr(1).toLowerCase());
	}

	public static function comboNumber(digit:Int):StyleAsset
		return current == null ? null : current.asset('comboNumber$digit');

	/** Pone la imagen en un sprite recién creado, con su tamaño. */
	public static function apply(sprite:FlxSprite, look:StyleAsset):Void
	{
		sprite.loadGraphic(Paths.image(look.image));
		sprite.scale.set(look.scale, look.scale);
		sprite.antialiasing = ClientPrefs.data.antialiasing && !look.isPixel;
		sprite.alpha = look.alpha;
	}

	static final STEPS:Array<String> = ['countdownThree', 'countdownTwo', 'countdownOne', 'countdownGo'];

	/** La imagen de un paso de la cuenta regresiva (0 es "3"), o null si es la de siempre. */
	public static function countdown(step:Int):StyleAsset
		return current == null || step < 0 || step >= STEPS.length ? null : current.asset(STEPS[step]);

	/** El sonido de un paso de la cuenta regresiva, o null si es el de siempre. */
	public static function countdownSound(step:Int):Sound
	{
		if (current == null || step < 0 || step >= STEPS.length) return null;
		var path:Dynamic = current.dataOf(STEPS[step]).audioPath;
		if (path == null) return null;
		var key:String = withoutLibrary(Std.string(path));
		#if MODS_ALLOWED
		if (key.length == 0 || !FileSystem.exists(Paths.modFolders('sounds/$key.ogg'))) return null;
		return Paths.sound(key);
		#else
		return null;
		#end
	}

	/** Carga antes lo que se usa en medio de la canción. */
	public static function preload():Void
	{
		if (current == null) return;
		for (name in ['judgementSick', 'judgementGood', 'judgementBad', 'judgementShit', 'countdownTwo', 'countdownOne', 'countdownGo'])
			if (current.asset(name) != null) Paths.image(current.asset(name).image);
		for (i in 0...10)
			if (current.asset('comboNumber$i') != null) Paths.image(current.asset('comboNumber$i').image);
		for (i in 0...STEPS.length) countdownSound(i);
	}

	// ------------------------------------------------------------- los del juego

	/** Los nombres de las animaciones de los receptores: cada dirección con lo que va antes (static, press, confirm y confirmHold). */
	static function strumData(prefixes:Array<String>):Dynamic
	{
		var result:Dynamic = {};
		for (direction in DIRECTIONS)
		{
			var name:String = direction.charAt(0).toUpperCase() + direction.substr(1);
			for (i => state in ['Static', 'Press', 'Confirm', 'ConfirmHold'])
				Reflect.setField(result, direction + state, {prefix: prefixes[i] + name + '0'});
		}
		return result;
	}

	static function splashData(colors:Array<String>, prefix:String->Int->String, amount:Int):Dynamic
	{
		var result:Dynamic = {enabled: true};
		for (i => direction in DIRECTIONS)
			Reflect.setField(result, direction + 'Splashes', [for (j in 0...amount) {prefix: prefix(colors[i], j + 1)}]);
		return result;
	}

	/**
	 * Dónde tiene V-Slice las imágenes de sus notas y cómo se llaman sus animaciones, para los mods que las reemplazan sin un
	 * JSON (o que dicen `"fallback": "funkin"`).
	 */
	static function builtin(pixel:Bool):Dynamic
	{
		var folder:String = pixel ? 'pixel' : 'funkin';
		var popup:Float = pixel ? 4.2 : 0.65;
		var result:Dynamic = {
			note: {
				assetPath: pixel ? 'week6:weeb/pixelUI/arrows-pixels' : 'shared:notes',
				data: {left: {prefix: 'noteLeft'}, down: {prefix: 'noteDown'}, up: {prefix: 'noteUp'}, right: {prefix: 'noteRight'}}
			},
			noteStrumline: {
				assetPath: pixel ? 'week6:weeb/pixelUI/arrows-pixels' : 'shared:noteStrumline',
				offsets: pixel ? [28.0, 32.0] : [0.0, 0.0],
				data: strumData(pixel ? ['static', 'pressed', 'confirm', 'confirm'] : ['static', 'press', 'confirm', 'confirmHold'])
			},
			holdNote: {assetPath: pixel ? 'week6:weeb/pixelUI/arrowEndsNew' : 'NOTE_hold_assets', offsets: pixel ? [2.0, 1.0] : [0.0, 0.0]},
			noteSplash: pixel ? {assetPath: 'week6:pixelNoteSplash', offsets: [27.5, 18.5], data: splashData(DIRECTIONS, (name, i) -> 'splash$i', 1)}
				: {assetPath: 'shared:noteSplashes', offsets: [25.0, -5.0], data: splashData(['purple', 'blue', 'green', 'red'], (name, i) -> 'note impact $i $name', 2)},
			countdownThree: {data: {audioPath: 'shared:gameplay/countdown/$folder/introTHREE'}},
			countdownTwo: {assetPath: 'shared:ui/countdown/$folder/ready', data: {audioPath: 'shared:gameplay/countdown/$folder/introTWO'}},
			countdownOne: {assetPath: 'shared:ui/countdown/$folder/set', data: {audioPath: 'shared:gameplay/countdown/$folder/introONE'}},
			countdownGo: {assetPath: 'shared:ui/countdown/$folder/go', data: {audioPath: 'shared:gameplay/countdown/$folder/introGO'}}
		};
		for (name in ['Sick', 'Good', 'Bad', 'Shit'])
			Reflect.setField(result, 'judgement$name', {assetPath: 'default:ui/popup/$folder/${name.toLowerCase()}', scale: popup});
		for (i in 0...10)
			Reflect.setField(result, 'comboNumber$i', {assetPath: 'default:ui/popup/$folder/num$i', scale: pixel ? 4.2 : 0.45});
		// cómo se llaman esas imágenes en la 0.9
		for (name => file in (pixel ? ['note' => 'notes', 'noteStrumline' => 'notes', 'holdNote' => 'note-holds', 'noteSplash' => 'pixel-note-splash']
			: ['note' => 'notes', 'noteStrumline' => 'note-strumline', 'holdNote' => 'note-holds', 'noteSplash' => 'note-splashes']))
			Reflect.setField(Reflect.field(result, name), 'assetPathNew', 'gameplay/notestyles/$folder/$file');
		for (name => file in ['countdownTwo' => 'ready', 'countdownOne' => 'set', 'countdownGo' => 'go'])
			Reflect.setField(Reflect.field(result, name), 'assetPathNew', 'gameplay/notestyles/$folder/countdown/graphics/$file');
		for (name in ['Sick', 'Good', 'Bad', 'Shit'])
			Reflect.setField(Reflect.field(result, 'judgement$name'), 'assetPathNew', 'gameplay/notestyles/$folder/popup/${name.toLowerCase()}');
		for (i in 0...10)
			Reflect.setField(Reflect.field(result, 'comboNumber$i'), 'assetPathNew', 'gameplay/notestyles/$folder/popup/digit-$i');
		for (name in Reflect.fields(result))
		{
			var asset:Dynamic = Reflect.field(result, name);
			if (pixel) asset.isPixel = true;
			if (asset.scale == null) asset.scale = pixel ? 6 : (name.startsWith('countdown') || name == 'noteSplash' ? 1 : 0.7);
		}
		if (pixel) result.noteSplash.scale = 4;
		return result;
	}
}
#end
