package flux.window;

import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.system.FlxAssets.FlxShader;
import openfl.filters.BitmapFilter;
import openfl.filters.ShaderFilter;

/**
 * Flux Engine: los efectos del evento `GDI Effect`, dibujados adentro del juego. En Cheetah Engine se dibujan sobre todo el
 * escritorio (tapan las otras ventanas, y su código viene de un virus viejo, así que un antivirus se puede quejar); acá se ven
 * igual pero no salen de la ventana.
 *
 * `ScreenTunnel`: la pantalla se repite adentro de sí misma. `ScreenGlitches`: franjas corridas. `ScreenBlink`: se dan vuelta los
 * colores (no sale con las luces que titilan apagadas). `ScreenShake`: tiembla. `DrawIcons`: avisos de error por todos lados.
 * `SetTitleTextToWindows`: el título de la ventana se vuelve loco.
 */
class FluxScreenEffects
{
	public static final NAMES:Array<String> = ['ScreenTunnel', 'ScreenGlitches', 'ScreenBlink', 'ScreenShake', 'DrawIcons', 'SetTitleTextToWindows'];
	static inline var MAX_ICONS:Int = 70;

	/** Los que están prendidos, y cada cuántos segundos cambian. */
	static var active:Map<String, Float> = new Map();
	static var times:Map<String, Float> = new Map();
	static var blinking:Bool = false;
	static var shader:FluxScreenShader = null;
	static var filter:ShaderFilter = null;
	static var icons:FlxTypedGroup<FlxSprite> = null;
	static var iconsState:flixel.FlxState = null;

	/** @param wait cada cuántos milisegundos cambia (0: lo normal de cada uno) */
	public static function set(name:String, on:Bool, wait:Float = 0):Void
	{
		var found:String = Lambda.find(NAMES, one -> one.toLowerCase() == name.toLowerCase());
		if (found == null)
		{
			trace('[SK] GDI Effect: no existe "$name". Son: ${NAMES.join(', ')}');
			return;
		}
		if (!on)
		{
			active.remove(found);
			if (found == 'DrawIcons') clearIcons();
			if (found == 'SetTitleTextToWindows') FluxWindowEvents.title('');
		}
		else
		{
			if (found == 'ScreenBlink' && !ClientPrefs.data.flashing) return;
			active.set(found, Math.isNaN(wait) || wait <= 0 ? normalWait(found) : Math.max(0.03, Math.min(10, wait / 1000)));
			times.set(found, 0);
		}
		refresh();
	}

	static function normalWait(name:String):Float
		return switch (name)
		{
			case 'ScreenTunnel': 0.25;
			case 'ScreenBlink': 0.5;
			case 'DrawIcons': 0.1;
			case 'SetTitleTextToWindows': 0.1;
			default: 0.05;
		}

	/** Los apaga todos. */
	public static function clear():Void
	{
		active.clear();
		clearIcons();
		refresh();
	}

	static function clearIcons():Void
	{
		if (icons != null && iconsState == FlxG.state)
		{
			FlxG.state.remove(icons, true);
			icons.destroy();
		}
		icons = null;
		iconsState = null;
	}

	static function refresh():Void
	{
		var any:Bool = Lambda.count(active) > 0;
		if (any != FlxG.signals.preUpdate.has(update)) any ? FlxG.signals.preUpdate.add(update) : FlxG.signals.preUpdate.remove(update);

		var draws:Bool = active.exists('ScreenTunnel') || active.exists('ScreenGlitches') || active.exists('ScreenBlink') || active.exists('ScreenShake');
		@:privateAccess var current:Array<BitmapFilter> = FlxG.game._filters;
		var list:Array<BitmapFilter> = current != null ? current.copy() : [];
		if (draws && filter == null)
		{
			shader = new FluxScreenShader();
			filter = new ShaderFilter(shader);
			list.push(filter);
		}
		else if (!draws && filter != null)
		{
			list.remove(filter);
			filter = null;
			shader = null;
			blinking = false;
		}
		else return;
		FlxG.game.setFilters(list.length > 0 ? list : null);
	}

	static function update():Void
	{
		if (PlayState.instance != null && PlayState.instance.paused) // en la pausa no hay efectos: se tiene que poder leer
		{
			if (shader != null) shader.reset();
			return;
		}
		for (name in active.keys()) times.set(name, times.get(name) + FlxG.elapsed);
		if (shader != null)
		{
			shader.levels.value = [active.exists('ScreenTunnel') ? Math.min(6, Math.floor(times.get('ScreenTunnel') / active.get('ScreenTunnel'))) : 0];
			if (every('ScreenGlitches')) shader.seed.value = [Math.random() * 100];
			shader.glitch.value = [active.exists('ScreenGlitches') ? 1 : 0];
			if (every('ScreenBlink')) blinking = !blinking;
			shader.negative.value = [active.exists('ScreenBlink') && blinking ? 1 : 0];
			if (every('ScreenShake'))
			{
				var size:Float = flux.accessibility.FluxAccessibility.shakeIntensity(0.012);
				shader.shake.value = [(Math.random() * 2 - 1) * size, (Math.random() * 2 - 1) * size];
			}
			else if (!active.exists('ScreenShake')) shader.shake.value = [0, 0];
		}
		if (every('DrawIcons')) addIcon();
		if (every('SetTitleTextToWindows')) FluxWindowEvents.title([for (i in 0...24) String.fromCharCode(33 + Std.random(93))].join(''));
	}

	static function every(name:String):Bool
	{
		if (!active.exists(name) || times.get(name) < active.get(name) || name == 'ScreenTunnel') return false;
		times.set(name, 0);
		return true;
	}

	static function addIcon():Void
	{
		if (icons == null || iconsState != FlxG.state)
		{
			icons = new FlxTypedGroup<FlxSprite>(MAX_ICONS);
			iconsState = FlxG.state;
			if (PlayState.instance != null && FlxG.state == PlayState.instance) icons.cameras = [PlayState.instance.camOther];
			FlxG.state.add(icons);
		}
		var icon:FlxSprite = icons.recycle(FlxSprite, function()
		{
			var made:FlxSprite = new FlxSprite().loadGraphic(Paths.image('window/icons'), true, 64, 64);
			made.animation.add('icon', [0, 1, 2], 0, false);
			made.antialiasing = false;
			made.scrollFactor.set();
			return made;
		});
		icon.revive();
		icon.animation.play('icon', true, false, Std.random(3));
		icon.setPosition(Math.random() * (FlxG.width - 64), Math.random() * (FlxG.height - 64));
		icons.members.remove(icon); // el más nuevo va arriba, y se recicla el más viejo
		icons.members.push(icon);
	}
}

class FluxScreenShader extends FlxShader
{
	@:glFragmentSource('
		#pragma header

		uniform float levels;
		uniform float glitch;
		uniform float negative;
		uniform float seed;
		uniform vec2 shake;

		float random(vec2 p) {
			return fract(sin(dot(p + seed, vec2(12.9898, 78.233))) * 43758.5453);
		}

		void main() {
			vec2 uv = openfl_TextureCoordv + shake;

			// el túnel: cada marco es la pantalla entera, más chica, adentro de la anterior
			if (levels > 0.5) {
				vec2 p = (uv - 0.5) * 2.0;
				float edge = max(abs(p.x), abs(p.y));
				float size = 1.0;
				for (int i = 0; i < 6; i++) {
					if (float(i) < levels && edge < size * 0.9) size *= 0.9;
				}
				uv = p / size * 0.5 + 0.5;
			}

			// franjas y bloques corridos
			if (glitch > 0.5) {
				float band = floor(uv.y * 28.0);
				if (random(vec2(band, 1.0)) > 0.82) uv.x += (random(vec2(band, 2.0)) - 0.5) * 0.3;
				vec2 block = floor(uv * vec2(8.0, 6.0));
				if (random(block) > 0.93) uv += (vec2(random(block + 3.0), random(block + 7.0)) - 0.5) * 0.25;
			}

			vec4 color = (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) ? vec4(0.0, 0.0, 0.0, 1.0) : texture2D(bitmap, uv);
			if (negative > 0.5) color.rgb = color.a - color.rgb;
			gl_FragColor = color;
		}
	')
	public function new()
	{
		super();
		seed.value = [0];
		reset();
	}

	public function reset():Void
	{
		levels.value = [0];
		glitch.value = [0];
		negative.value = [0];
		shake.value = [0, 0];
	}
}
