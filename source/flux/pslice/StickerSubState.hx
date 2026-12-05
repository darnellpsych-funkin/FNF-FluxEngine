package flux.pslice;

#if FLUX_PSLICE
import flixel.FlxState;
import flixel.addons.transition.FlxTransitionableState;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.math.FlxMath;
import flixel.util.FlxSort;
import flixel.util.FlxTimer;
import haxe.Json;

/**
 * La transición con stickers de V-Slice, portada de P-Slice
 * (https://github.com/Psych-Slice/P-Slice, de Mikolka9144, licencia Apache 2.0:
 * `source/mikolka/vslice/StickerSubState.hx`). Los mods la usan como
 * `mikolka.vslice.StickerSubState` (con setPropertyFromClass o import) o con changeTransStickers.
 *
 * Cambios de Flux:
 * - El set y el pack son propiedades: si un script los cambia, la próxima salida de la canción
 *   lleva stickers (en Flux no salen siempre, ver FluxPSlice.stickersToMenu).
 * - Si el set no existe o no tiene stickers.json no sale la ventana de error de P-Slice: se usa
 *   la transición de siempre (FluxPSlice lo revisa antes).
 * - Al cambiar de estado los stickers siguen en el estado nuevo (Freeplay o el menú de semanas
 *   de Psych) y se despegan ahí, sin cambiar esos estados.
 * - Los sonidos salen de `sounds/stickersounds/` de assets y del mod.
 */
class StickerSubState extends MusicBeatSubstate
{
	public static inline var DEFAULT_SET:String = 'stickers-set-1';
	public static inline var DEFAULT_PACK:String = 'all';

	/** La carpeta de `images/transitionSwag/` que se usa (como en P-Slice). */
	public static var STICKER_SET(default, set):String = DEFAULT_SET;

	/** El pack de stickers.json que se usa (como en P-Slice). */
	public static var STICKER_PACK(default, set):String = DEFAULT_PACK;

	/** Un script cambió el set o el pack. */
	public static var requested:Bool = false;

	public var grpStickers:FlxTypedGroup<StickerSprite>;

	var targetState:StickerSubState->FlxState;
	var sounds:Array<String> = [];
	var switchingState:Bool = false;

	static function set_STICKER_SET(value:String):String
	{
		requested = true;
		return STICKER_SET = value;
	}

	static function set_STICKER_PACK(value:String):String
	{
		requested = true;
		return STICKER_PACK = value;
	}

	/** Vuelve al set y al pack de siempre (después de cada transición, como en P-Slice). */
	public static function reset():Void
	{
		@:bypassAccessor STICKER_SET = DEFAULT_SET;
		@:bypassAccessor STICKER_PACK = DEFAULT_PACK;
		requested = false;
	}

	/** El stickers.json del set actual, o null si no está. */
	public static function currentInfo():StickerInfo
	{
		var file:String = Paths.getPath('images/transitionSwag/$STICKER_SET/stickers.json', TEXT, null, true);
		#if sys
		if (!sys.FileSystem.exists(file))
			return null;
		#else
		if (!openfl.utils.Assets.exists(file, TEXT))
			return null;
		#end
		try
		{
			return new StickerInfo(file);
		}
		catch (e:Dynamic)
		{
			trace('[Flux P-Slice] stickers.json de "$STICKER_SET" inválido: $e');
			return null;
		}
	}

	/**
	 * @param oldStickers los stickers de la transición anterior (para despegarlos en el estado nuevo)
	 * @param targetState el estado al que se va cuando los stickers tapan la pantalla
	 */
	public function new(?oldStickers:Array<StickerSprite>, ?targetState:StickerSubState->FlxState):Void
	{
		super();
		this.targetState = targetState != null ? targetState : (_ -> new states.MainMenuState());
		loadSounds();

		grpStickers = new FlxTypedGroup<StickerSprite>();
		add(grpStickers);
		grpStickers.cameras = FlxG.cameras.list;

		if (oldStickers != null)
		{
			for (sticker in oldStickers)
				grpStickers.add(sticker);
			degenStickers();
		}
		else
			regenStickers();
	}

	/** Los sonidos de una carpeta de `sounds/stickersounds/` (elegida al azar). */
	function loadSounds():Void
	{
		var prefix:String = 'assets/shared/sounds/stickersounds/';
		var byFolder:Map<String, Array<String>> = [];
		for (asset in openfl.utils.Assets.list())
		{
			if (!asset.startsWith(prefix))
				continue;
			var rest:String = asset.substr(prefix.length);
			var slash:Int = rest.indexOf('/');
			if (slash < 0)
				continue;
			var folder:String = rest.substr(0, slash);
			var name:String = haxe.io.Path.withoutExtension(rest);
			if (!byFolder.exists(folder))
				byFolder.set(folder, []);
			if (!byFolder.get(folder).contains(name))
				byFolder.get(folder).push(name);
		}
		#if MODS_ALLOWED
		for (dir in Mods.directoriesWithFile(Paths.getSharedPath(), 'sounds/stickersounds/'))
		{
			if (!sys.FileSystem.exists(dir) || !sys.FileSystem.isDirectory(dir))
				continue;
			for (folder in sys.FileSystem.readDirectory(dir))
			{
				var path:String = haxe.io.Path.addTrailingSlash(dir) + folder;
				if (!sys.FileSystem.isDirectory(path))
					continue;
				for (file in sys.FileSystem.readDirectory(path))
				{
					if (!isAudio(file))
						continue;
					var name:String = '$folder/' + haxe.io.Path.withoutExtension(file);
					if (!byFolder.exists(folder))
						byFolder.set(folder, []);
					if (!byFolder.get(folder).contains(name))
						byFolder.get(folder).push(name);
				}
			}
		}
		#end
		var folders:Array<String> = [for (folder in byFolder.keys()) folder];
		if (folders.length > 0)
			sounds = [for (name in byFolder.get(FlxG.random.getObject(folders))) 'stickersounds/$name'];
	}

	static function isAudio(file:String):Bool
	{
		#if FLUX_AUDIO
		return flux.audio.FluxAudio.isAudio(file);
		#else
		return haxe.io.Path.extension(file).toLowerCase() == Paths.SOUND_EXT;
		#end
	}

	function playSound():Void
	{
		if (sounds.length > 0)
			FlxG.sound.play(Paths.sound(FlxG.random.getObject(sounds)));
	}

	/** Los stickers se van despegando (en el estado nuevo). */
	public function degenStickers():Void
	{
		grpStickers.cameras = FlxG.cameras.list;
		if (grpStickers.members == null || grpStickers.members.length == 0)
		{
			switchingState = false;
			close();
			return;
		}

		for (ind => sticker in grpStickers.members)
		{
			new FlxTimer().start(sticker.timing, _ -> {
				sticker.visible = false;
				playSound();
				if (grpStickers == null || ind == grpStickers.members.length - 1)
				{
					switchingState = false;
					FlxTransitionableState.skipNextTransIn = false;
					close();
				}
			});
		}
	}

	/** Los stickers tapan la pantalla de a uno y después se cambia de estado. */
	function regenStickers():Void
	{
		if (grpStickers.members.length > 0)
			grpStickers.clear();

		var info:StickerInfo = currentInfo();
		var xPos:Float = -100;
		var yPos:Float = -100;
		while (xPos <= FlxG.width)
		{
			var sticky:StickerSprite = null;
			if (info != null)
			{
				var pack:Array<String> = info.getPack(STICKER_PACK);
				if (pack == null)
					pack = [for (group in info.stickers.keys()) group];
				var collection:Array<String> = [];
				for (group in pack)
				{
					var list:Array<String> = info.getStickers(group);
					if (list != null)
						collection = collection.concat(list);
				}
				if (collection.length > 0)
					sticky = new StickerSprite(0, 0, STICKER_SET, FlxG.random.getObject(collection));
			}
			if (sticky == null)
				break;
			sticky.visible = false;
			sticky.x = xPos;
			sticky.y = yPos;
			xPos += sticky.frameWidth * 0.5;

			if (xPos >= FlxG.width && yPos <= FlxG.height)
			{
				xPos = -100;
				yPos += FlxG.random.float(70, 120);
			}

			sticky.angle = FlxG.random.int(-60, 70);
			grpStickers.add(sticky);
		}

		if (grpStickers.members.length == 0)
		{
			// sin stickers: se cambia de estado ya
			reset();
			goToTarget();
			return;
		}

		FlxG.random.shuffle(grpStickers.members);

		for (ind => sticker in grpStickers.members)
		{
			sticker.timing = FlxMath.remapToRange(ind, 0, grpStickers.members.length, 0, 0.9);

			new FlxTimer().start(sticker.timing, _ -> {
				if (grpStickers == null)
					return;

				sticker.visible = true;
				playSound();

				var frameTimer:Int = FlxG.random.int(0, 2);
				// el último siempre "salta"
				if (ind == grpStickers.members.length - 1)
					frameTimer = 2;

				new FlxTimer().start((1 / 24) * frameTimer, _ -> {
					if (sticker == null)
						return;
					sticker.scale.x = sticker.scale.y = FlxG.random.float(0.97, 1.02);
					if (ind == grpStickers.members.length - 1)
						goToTarget();
				});
			});
		}

		grpStickers.sort((ord, a, b) -> FlxSort.byValues(ord, a.timing, b.timing));

		// el último queda en el centro
		var lastOne:StickerSprite = grpStickers.members[grpStickers.members.length - 1];
		lastOne.updateHitbox();
		lastOne.angle = 0;
		lastOne.screenCenter();

		reset();
	}

	/** Cambia de estado y los stickers pasan al estado nuevo para despegarse ahí. */
	function goToTarget():Void
	{
		switchingState = true;
		FlxTransitionableState.skipNextTransIn = true;
		FlxTransitionableState.skipNextTransOut = true;

		var stickers:Array<StickerSprite> = [for (sticker in grpStickers.members) sticker];
		var next:FlxState = targetState(this);
		if (stickers.length > 0)
			FlxG.signals.postStateSwitch.addOnce(function() {
				// los stickers del estado anterior no se destruyeron (switchingState)
				for (sticker in stickers)
					grpStickers.remove(sticker, true);
				FlxG.state.persistentUpdate = true;
				FlxG.state.openSubState(new StickerSubState(stickers));
			});
		MusicBeatState.switchState(next);
	}

	override public function close():Void
	{
		if (switchingState)
			return;
		super.close();
	}

	override public function destroy():Void
	{
		if (switchingState)
			return;
		super.destroy();
	}
}

class StickerSprite extends FlxSprite
{
	public var timing:Float = 0;

	public function new(x:Float, y:Float, stickerSet:String, stickerName:String):Void
	{
		super(x, y);
		loadGraphic(Paths.image(stickerSet == null ? stickerName : 'transitionSwag/$stickerSet/$stickerName'));
		updateHitbox();
		scrollFactor.set();
		antialiasing = ClientPrefs.data.antialiasing;
	}
}

class StickerInfo
{
	public var name:String;
	public var artist:String;
	public var stickers:Map<String, Array<String>> = [];
	public var stickerPacks:Map<String, Array<String>> = [];

	public function new(file:String):Void
	{
		var json:Dynamic = Json.parse(#if sys sys.io.File.getContent(file) #else openfl.utils.Assets.getText(file) #end);
		name = json.name;
		artist = json.artist;
		if (json.stickerPacks != null)
			for (field in Reflect.fields(json.stickerPacks))
				stickerPacks.set(field, Reflect.field(json.stickerPacks, field));
		if (json.stickers != null)
			for (field in Reflect.fields(json.stickers))
				stickers.set(field, Reflect.field(json.stickers, field));
	}

	public function getStickers(group:String):Array<String>
		return stickers.get(group);

	public function getPack(pack:String):Array<String>
		return stickerPacks.get(pack);
}
#end
