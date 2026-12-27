package flux.scripting.custom;

#if FLUX_SCRIPTS_ALLOWED
import objects.Character;
import psychlua.LuaUtils;

using StringTools;

/**
 * Los comandos que trae un script desde cero (`decir "hola"`, `mover bf 100 200 0.5`...). Cada script tiene el suyo, en `__c`.
 * Los que cambian algo de a poco llevan al final los segundos y, si se quiere, la forma ("quadOut").
 */
@:keep
class FluxCustomToolbox
{
	var script:FluxScript;
	var reached:Map<String, Bool> = new Map<String, Bool>();
	var counters:Map<String, Float> = new Map<String, Float>();

	public function new(script:FluxScript)
		this.script = script;

	// ----- Condiciones de los eventos -----

	/** `cuando segundo 10`: una sola vez, al llegar a ese segundo de la canción. */
	public function llega(second:Float, id:String):Bool
	{
		if (reached.exists(id) || Conductor.songPosition < second * 1000)
			return false;
		reached.set(id, true);
		return true;
	}

	/** `cada 2 segundos` */
	public function pasaron(seconds:Float, id:String, elapsed:Float):Bool
	{
		var time:Float = (counters.exists(id) ? counters.get(id) : 0) + elapsed;
		var done:Bool = seconds > 0 && time >= seconds;
		counters.set(id, done ? time - seconds : time);
		return done;
	}

	/** `cuando tecla "SPACE"` */
	public function tecla(name:Dynamic):Bool
	{
		var key:String = Std.string(name).trim().toUpperCase();
		key = switch (key)
		{
			case 'ESPACIO': 'SPACE';
			case 'ARRIBA': 'UP';
			case 'ABAJO': 'DOWN';
			case 'IZQUIERDA': 'LEFT';
			case 'DERECHA': 'RIGHT';
			default: key.length == 1 && FluxCustomWords.isDigit(key.charCodeAt(0)) ? NUMBERS[key.charCodeAt(0) - '0'.code] : key;
		}
		return Reflect.getProperty(FlxG.keys.justPressed, key) == true;
	}

	static final NUMBERS:Array<String> = ['ZERO', 'ONE', 'TWO', 'THREE', 'FOUR', 'FIVE', 'SIX', 'SEVEN', 'EIGHT', 'NINE'];

	// ----- Pantalla -----

	public function decir(text:Dynamic, ?color:Dynamic):Void
	{
		var tint:FlxColor = color != null ? colorOf(color) : FlxColor.WHITE;
		if (PlayState.instance != null && FlxG.state == PlayState.instance)
			PlayState.instance.addTextToDebug(Std.string(text), tint);
		else
			trace(text);
	}

	/** Pone una imagen de `images/` (en el HUD, o en el escenario si el último dato es `verdadero`). */
	public function imagen(name:String, x:Float = 0, y:Float = 0, inStage:Bool = false):FlxSprite
	{
		var sprite:FlxSprite = new FlxSprite(x, y).loadGraphic(Paths.image(name));
		sprite.antialiasing = ClientPrefs.data.antialiasing;
		return place(sprite, inStage);
	}

	public function cuadro(width:Float, height:Float, x:Float = 0, y:Float = 0, ?color:Dynamic, inStage:Bool = false):FlxSprite
		return place(new FlxSprite(x, y).makeGraphic(Std.int(Math.max(1, width)), Std.int(Math.max(1, height)), color != null ? colorOf(color) : FlxColor.WHITE), inStage);

	/** Escribe un texto que queda en la pantalla. Se cambia con `mitexto.text = "otro"`. */
	public function texto(text:Dynamic, x:Float = 20, y:Float = 120, size:Int = 24, ?color:Dynamic):FlxText
	{
		var label:FlxText = new FlxText(x, y, 0, Std.string(text), size);
		label.setFormat(Paths.font('vcr.ttf'), size, color != null ? colorOf(color) : FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		label.borderSize = 2;
		return place(label, false);
	}

	function place<T:FlxSprite>(sprite:T, inStage:Bool):T
	{
		if (!inStage && PlayState.instance != null && FlxG.state == PlayState.instance)
		{
			sprite.cameras = [PlayState.instance.camHUD];
			sprite.scrollFactor.set();
		}
		FlxG.state.add(sprite);
		return sprite;
	}

	public function borrar(target:Dynamic):Void
	{
		var sprite:FlxSprite = spriteOf(target);
		if (sprite == null)
			return;
		FlxG.state.remove(sprite, true);
		sprite.destroy();
	}

	// ----- Cambios (con segundos, de a poco) -----

	public function mover(target:Dynamic, x:Float, y:Float, seconds:Float = 0, ?ease:String):Void
		change(target, {x: x, y: y}, seconds, ease);

	public function girar(target:Dynamic, angle:Float, seconds:Float = 0, ?ease:String):Void
		change(target, {angle: angle}, seconds, ease);

	public function transparencia(target:Dynamic, alpha:Float, seconds:Float = 0, ?ease:String):Void
		change(target, {alpha: alpha}, seconds, ease);

	public function escala(target:Dynamic, size:Float, seconds:Float = 0, ?ease:String):Void
	{
		var sprite:FlxSprite = spriteOf(target);
		if (sprite != null)
			change(sprite.scale, {x: size, y: size}, seconds, ease);
	}

	function change(target:Dynamic, values:Dynamic, seconds:Float, ease:String):Void
	{
		if (Std.isOfType(target, String))
			target = spriteOf(target);
		if (target == null)
			return;
		if (seconds > 0)
			FlxTween.tween(target, values, seconds, {ease: LuaUtils.getTweenEaseByString(ease)});
		else
			for (field in Reflect.fields(values))
				Reflect.setProperty(target, field, Reflect.field(values, field));
	}

	public function mostrar(target:Dynamic):Void
		setVisible(target, true);

	public function ocultar(target:Dynamic):Void
		setVisible(target, false);

	function setVisible(target:Dynamic, visible:Bool):Void
		if (target != null)
			Reflect.setProperty(Std.isOfType(target, String) ? spriteOf(target) : target, 'visible', visible);

	public function color(target:Dynamic, color:Dynamic, seconds:Float = 0):Void
	{
		var sprite:FlxSprite = spriteOf(target);
		if (sprite == null)
			return;
		if (seconds > 0)
			FlxTween.color(sprite, seconds, sprite.color, colorOf(color));
		else
			sprite.color = colorOf(color);
	}

	public function animar(target:Dynamic, name:String, force:Bool = true):Void
	{
		var sprite:FlxSprite = spriteOf(target);
		if (Std.isOfType(sprite, Character))
		{
			var character:Character = cast sprite;
			character.playAnim(name, force);
			character.specialAnim = true;
		}
		else if (sprite != null)
			sprite.animation.play(name, force);
	}

	// ----- Juego -----

	/** `personaje "bf" "pico"`: cambia a bf, dad o gf. */
	public function personaje(who:Dynamic, name:String):Void
	{
		var game:PlayState = PlayState.instance;
		if (game == null)
			return;
		var role:String = who == game.boyfriend ? 'bf' : (who == game.dad ? 'dad' : (who == game.gf ? 'gf' : Std.string(who)));
		game.triggerEvent('Change Character', role, name, Conductor.songPosition);
	}

	/** `lanzar "Hey!" "bf" "0.6"`: un evento de la canción. */
	public function lanzar(name:String, ?value1:Dynamic, ?value2:Dynamic):Void
		if (PlayState.instance != null)
			PlayState.instance.triggerEvent(name, value1 != null ? Std.string(value1) : '', value2 != null ? Std.string(value2) : '', Conductor.songPosition);

	public function sonido(name:String, volume:Float = 1):Void
		FlxG.sound.play(Paths.sound(name), volume);

	public function zoom(value:Float, seconds:Float = 0, ?ease:String):Void
	{
		if (PlayState.instance != null)
			PlayState.instance.defaultCamZoom = value;
		change(FlxG.camera, {zoom: value}, seconds, ease);
	}

	/** Un golpecito de cámara: el juego la vuelve a su lugar. */
	public function rebote(amount:Float = 0.03):Void
	{
		FlxG.camera.zoom += amount;
		if (PlayState.instance != null && FlxG.state == PlayState.instance)
		{
			PlayState.instance.camHUD.zoom += amount * 0.6;
			PlayState.instance.camZooming = true;
		}
	}

	public function sacudir(strength:Float = 0.01, seconds:Float = 0.3):Void
		FlxG.camera.shake(strength, seconds);

	public function destello(?color:Dynamic, seconds:Float = 0.5):Void
	{
		if (!ClientPrefs.data.flashing)
			return; // el jugador apagó los destellos
		var camera:FlxCamera = PlayState.instance != null && FlxG.state == PlayState.instance ? PlayState.instance.camOther : FlxG.camera;
		camera.flash(color != null ? colorOf(color) : FlxColor.WHITE, seconds, null, true);
	}

	public function terminar():Void
		if (PlayState.instance != null)
			PlayState.instance.endSong();

	// ----- Otros -----

	/** Un número al azar, los dos incluidos. */
	public function azar(from:Float, to:Float):Float
		return Math.ffloor(from) == from && Math.ffloor(to) == to ? FlxG.random.int(Std.int(from), Std.int(to)) : FlxG.random.float(from, to);

	public function redondear(value:Float, decimals:Int = 0):Float
	{
		var power:Float = Math.pow(10, decimals);
		return Math.round(value * power) / power;
	}

	/** Guarda un dato que sigue la próxima vez que se abre el juego. */
	public function guardar(name:String, value:Dynamic):Void
	{
		var data:Dynamic = FluxCustomScripts.saved();
		Reflect.setField(data, script.language + '.' + name, value);
		FlxG.save.flush();
	}

	public function leer(name:String, ?missing:Dynamic):Dynamic
	{
		var value:Dynamic = Reflect.field(FluxCustomScripts.saved(), script.language + '.' + name);
		return value != null ? value : missing;
	}

	/** Un sprite, o su nombre ("bf", "dad", "gf" o el de una variable guardada con setVar). */
	static function spriteOf(target:Dynamic):FlxSprite
	{
		if (!Std.isOfType(target, String))
			return Std.isOfType(target, FlxSprite) ? cast target : null;
		var game:PlayState = PlayState.instance;
		if (game != null)
			switch (FluxCustomWords.normalize(target))
			{
				case 'bf' | 'novio' | 'boyfriend':
					return game.boyfriend;
				case 'dad' | 'rival':
					return game.dad;
				case 'gf' | 'novia' | 'girlfriend':
					return game.gf;
				default:
			}
		var found:Dynamic = MusicBeatState.getVariables().get(target);
		return Std.isOfType(found, FlxSprite) ? cast found : null;
	}

	/** Un color: "rojo", "red", "#FF0000", "FF0000" o un número. */
	static function colorOf(value:Dynamic):FlxColor
	{
		if (Std.isOfType(value, Int) || Std.isOfType(value, Float))
			return cast Std.int(value);
		var name:String = FluxCustomWords.normalize(Std.string(value));
		var known:Null<Int> = COLORS.get(name);
		if (known != null)
			return cast known;
		return CoolUtil.colorFromString(Std.string(value));
	}

	static final COLORS:Map<String, Int> = [
		'rojo' => 0xFFFF0000, 'verde' => 0xFF00C853, 'azul' => 0xFF2962FF, 'celeste' => 0xFF33CCFF, 'amarillo' => 0xFFFFEB3B, 'naranja' => 0xFFFF9800,
		'rosa' => 0xFFFF4081, 'rosado' => 0xFFFF4081, 'morado' => 0xFF9C27B0, 'violeta' => 0xFF9C27B0, 'blanco' => 0xFFFFFFFF, 'negro' => 0xFF000000,
		'gris' => 0xFF888888, 'cafe' => 0xFF795548, 'marron' => 0xFF795548, 'dorado' => 0xFFFFD700
	];
}
#end
