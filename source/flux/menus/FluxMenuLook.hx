package flux.menus;

import flixel.FlxState;
import openfl.media.Sound;

/**
 * Flux Engine: pone en los menús lo que cambia el mod (ver FluxMenuData): los dibujos, los sonidos, la música y la transición de
 * cualquiera, y el fondo, las opciones y los botones del principal (MainMenuState).
 *
 * Vale el mod de arriba de la lista, o si no uno global. Se apaga en SK Options > Freeplay y menús > Menús de los mods.
 */
class FluxMenuLook
{
	/** El menú abierto (uno de FluxMenuData.MENUS), o null. */
	public static var menu(default, null):String = null;
	/** Lo que cambia el mod, o null. */
	public static var data(default, null):FluxMenuData = null;
	/** Lo que se está probando desde el editor: al salir de ese menú se vuelve al editor. */
	public static var testing:FluxMenuData = null;

	static var sounds:Map<String, Sound> = null;
	static var transition:Dynamic = null;
	static var bpm:Float = 102;

	// la música propia que está sonando
	static var song:Sound = null;
	static var songName:String = null;
	static var playing:Sound = null;
	static var playingName:String = null;

	public static function init():Void
	{
		FlxG.signals.preStateCreate.add(onCreate);
		FlxG.signals.postStateSwitch.add(onReady);
	}

	/** Lo del menú principal, o null si es el de siempre. */
	public static var main(get, never):FluxMenuData;
	static function get_main():FluxMenuData
		return data != null && data.main != null ? data : null;

	static function onCreate(state:FlxState):Void
	{
		menu = FluxMenuData.menuOf(state);
		data = null;
		sounds = null;
		transition = null;
		song = null;
		if (menu == null || (testing == null && !ClientPrefs.data.modMenus)) return;

		inMod(function()
		{
			data = testing != null ? testing : FluxMenuData.load();
			var decor:Dynamic = data != null ? data.menu(menu) : null;
			if (decor == null) return;
			if (FluxMenuData.bool(Reflect.field(decor, 'transition'), 'enabled', false)) transition = Reflect.field(decor, 'transition');
			loadSounds(Reflect.field(decor, 'sounds'));
		});
	}

	static function loadSounds(list:Dynamic):Void
	{
		if (list == null) return;
		for (name in ['scroll', 'confirm', 'cancel'])
		{
			var file:String = FluxMenuData.string(list, name);
			var found:Sound = file.length > 0 && file != '${name}Menu' ? audio('sounds/$file') : null;
			if (found == null) continue;
			if (sounds == null) sounds = new Map();
			sounds.set('${name}Menu', found);
		}
		var file:String = FluxMenuData.string(list, 'music');
		if (file.length < 1) return;
		song = (playing != null && playingName == file) ? playing : audio('music/$file');
		songName = file;
		bpm = FluxMenuData.number(list, 'bpm', 102);
	}

	// null si no existe
	static function audio(key:String):Sound
		return Paths.returnSound(key, null, true, false);

	/** Hace algo con la carpeta del mod de los menús, aunque el menú esté en otra (Freeplay usa la de la canción elegida). */
	static function inMod(what:Void->Void):Void
	{
		var old:String = Mods.currentModDirectory;
		if (testing != null) Mods.currentModDirectory = testing.mod;
		else Mods.loadTopMod();
		what();
		Mods.currentModDirectory = old;
	}

	static function onReady():Void
	{
		var state:FlxState = FlxG.state;
		if (FluxMenuData.menuOf(state) != menu || menu == null) return;
		changeMusic();
		if (data == null) return;
		inMod(function()
		{
			var behind:Int = behindOf(state);
			for (one in layers(data, menu))
			{
				if (!one.visible || !one.found)
				{
					if (!one.found) trace('[SK] Falta el dibujo images/${FluxMenuData.string(one.data, 'image')}.png del menú $menu');
					one.destroy();
				}
				else if (FluxMenuData.bool(one.data, 'behindUI', true)) state.insert(behind++, one);
				else state.add(one);
			}
		});
	}

	/** Los dibujos de un menú. */
	public static function layers(data:FluxMenuData, menu:String):Array<FluxMenuLayer>
	{
		var list:Array<Dynamic> = FluxMenuData.array(data.menu(menu), 'layers');
		if (list == null) return [];
		var found:Array<FluxMenuLayer> = [];
		for (one in list)
		{
			if (one == null) continue;
			var layer:FluxMenuLayer = new FluxMenuLayer(one);
			// en Cheetah Engine los de atrás se mueven siempre con el fondo
			if (!data.own && menu == 'mainmenu' && FluxMenuData.bool(one, 'behindUI', true)) layer.scrollFactor.set(0, FluxMenuData.number(data.main, 'bgScrollSpeed', 0.25));
			found.push(layer);
		}
		return found;
	}

	/** Después de qué objeto van los de atrás: el fondo, si tapa toda la pantalla. */
	static function behindOf(state:FlxState):Int
	{
		for (i => member in state.members)
		{
			if (i > 3) break;
			var sprite:FlxSprite = Std.isOfType(member, FlxSprite) ? cast member : null;
			if (sprite != null && sprite.width >= FlxG.width * 0.95 && sprite.height >= FlxG.height * 0.95) return i + 1;
		}
		return 0;
	}

	// ------------------------------------------------------------------
	// Sonidos, música y transición
	// ------------------------------------------------------------------

	/** El sonido propio del menú para `scrollMenu`, `confirmMenu` o `cancelMenu` (Paths.sound); null si es el de siempre. */
	public static inline function sound(key:String):Sound
		return sounds != null ? sounds.get(key) : null;

	/** La música propia del menú (Paths.music); null si es la de siempre. */
	public static inline function music(key:String):Sound
		return song != null && key == 'freakyMenu' ? song : null;

	/** La transición propia del menú: su color y cuánto dura (CustomFadeTransition). */
	public static function transitionColor():FlxColor
		return transition != null ? FluxMenuData.color(FluxMenuData.string(transition, 'color'), FlxColor.BLACK) : FlxColor.BLACK;

	public static function transitionTime(normal:Float):Float
		return transition != null ? Math.max(0.05, Math.min(5, FluxMenuData.number(transition, 'duration', normal))) : normal;

	static function changeMusic():Void
	{
		var now:Sound = FlxG.sound.music != null && FlxG.sound.music.playing ? @:privateAccess FlxG.sound.music._sound : null;
		if (song != null)
		{
			if (now != song) start(song);
		}
		else if (playing != null && now == playing) start(Paths.music('freakyMenu'));
		playing = song;
		playingName = song != null ? songName : null;
	}

	static function start(what:Sound):Void
	{
		FlxG.sound.playMusic(what, 0);
		FlxG.sound.music.fadeIn(0.8, 0, 0.7);
	}

	/** En qué golpe va la música del menú. */
	public static function beat():Float
	{
		if (FlxG.sound.music == null) return 0;
		return FlxG.sound.music.time * 0.001 * (song != null ? bpm : normalBpm()) / 60;
	}

	static var titleBpm:Float = 0;
	static function normalBpm():Float
	{
		if (titleBpm > 0) return titleBpm;
		titleBpm = 102;
		try
		{
			var raw:String = Paths.getTextFromFile('images/gfDanceTitle.json');
			if (raw != null) titleBpm = Math.max(1, FluxMenuData.number(tjson.TJSON.parse(raw), 'bpm', 102));
		}
		catch (e:Dynamic) {}
		return titleBpm;
	}

	// ------------------------------------------------------------------
	// El menú principal
	// ------------------------------------------------------------------

	/** La altura de una opción del medio y su tamaño: las de Psych, y si son más de 4 se achican para que entren. */
	public static function autoY(index:Int, count:Int):Float
		return 370 - count * spacing(count) * 0.5 + index * spacing(count);

	public static function autoScale(count:Int):Float
		return spacing(count) / 140;

	static inline function spacing(count:Int):Float
		return Math.min(140, 690 / count);

	/** Pone una opción en su lugar: `key` es su nombre, o 'leftItem' y 'rightItem' para las de los costados. */
	public static function place(data:FluxMenuData, sprite:FlxSprite, key:String, index:Int, count:Int):Void
	{
		var own:Dynamic = data.position(key);
		var size:Float = FluxMenuData.number(own, 'scale', index >= 0 ? autoScale(count) : 1);
		sprite.scale.set(size, size);
		sprite.updateHitbox();
		if (own != null) sprite.setPosition(FluxMenuData.number(own, 'x', 0), FluxMenuData.number(own, 'y', 0));
		else if (index >= 0)
		{
			sprite.y = autoY(index, count);
			sprite.screenCenter(X);
		}
		else sprite.setPosition(key == 'leftItem' ? 60 : FlxG.width - 60 - sprite.width, 490);
	}

	/** El botón más cercano hacia un lado; si no hay, el de más lejos del lado contrario (-1 si no hay ninguno). */
	public static function nearest(items:Array<FlxSprite>, from:FlxSprite, x:Int, y:Int):Int
	{
		var startX:Float = from.x + from.width * 0.5, startY:Float = from.y + from.height * 0.5;
		var best:Int = -1, far:Int = -1;
		var bestScore:Float = Math.POSITIVE_INFINITY, farScore:Float = Math.NEGATIVE_INFINITY;
		for (i => item in items)
		{
			if (item == null || item == from) continue;
			var dx:Float = item.x + item.width * 0.5 - startX, dy:Float = item.y + item.height * 0.5 - startY;
			var along:Float = dx * x + dy * y, aside:Float = Math.abs(dx * y) + Math.abs(dy * x);
			if (along > 8 && along + aside * 2 < bestScore)
			{
				bestScore = along + aside * 2;
				best = i;
			}
			if (along < -8 && -along - aside * 2 > farScore)
			{
				farScore = -along - aside * 2;
				far = i;
			}
		}
		return best > -1 ? best : far;
	}
}
