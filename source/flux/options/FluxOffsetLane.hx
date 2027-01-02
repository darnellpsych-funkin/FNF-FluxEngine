package flux.options;

import flixel.group.FlxGroup;
import flixel.input.keyboard.FlxKey;
import objects.Bar;
import objects.Note;
import objects.StrumNote;
import openfl.events.KeyboardEvent;

/**
 * Flux Engine: el retraso del audio y el del video en Adjust Delay and Combo (options/NoteOffsetState).
 *
 * Son dos retrasos distintos:
 * - **Audio** (`noteOffset`, el de Psych): lo que tarda en oírse la música. Mueve las notas: hay que tocarlas más tarde.
 * - **Video** (`videoOffset`): lo que tarda en verse la pantalla. Solo adelanta el dibujo de las notas, no cuándo cuentan.
 *
 * Suena un metrónomo (assets/shared/music/calibrador.ogg, hecho para este engine) y las notas caen con cada golpe igual que
 * en una canción, con los dos retrasos puestos, así que se puede probar tocándolas. Con TAB se calibra solo: primero el
 * jugador toca con cada golpe sin mirar (audio) y después, sin sonido, cuando la flecha llega a su lugar (video).
 *
 * La idea del retraso de video aparte y de calibrar con dos pasadas de toques viene de Cheetah Engine
 * (https://github.com/Cheetahbrawl291/FNFCheetahEngine, licencia Apache 2.0, source/options/NoteOffsetState.hx), de Cheetah
 * e IamDanteDev. Qué cambió: está hecho de nuevo; los toques se miden como en las canciones, se puede probar tocando las
 * notas (con el promedio de los últimos toques) y los números no se cambian si los toques no fueron parejos.
 */
class FluxOffsetLane extends FlxGroup
{
	public static inline var MIN:Int = -500;
	public static inline var MAX:Int = 500;

	/** El metrónomo: 64 golpes, uno cada 600 ms (100 BPM). */
	public static inline var MUSIC:String = 'calibrador';
	public static inline var BPM:Float = 100;
	static inline var BEAT:Float = 600;
	static inline var LOOP:Float = 64 * 600;

	/** Toques de cada pasada. */
	static inline var TAPS:Int = 10;

	static inline var SPEED:Float = 1.6;
	static inline var PANEL_X:Int = 40;
	static inline var PANEL_WIDTH:Int = 650;

	/** Carril de cada nota que cae (se repiten). */
	static final LANES:Array<Int> = [0, 2, 1, 3];

	/** true si se está cambiando el retraso del video; false, el del audio. */
	public var video(default, set):Bool = false;

	/** 0: probando. 1: calibrando el audio. 2: calibrando el video. */
	public var phase(default, null):Int = 0;

	var strums:FlxTypedGroup<StrumNote>;
	var notes:Array<Note> = [];
	var hitBeats:Array<Int> = [];
	var downScroll:Bool;

	var valueText:FlxText;
	var infoText:FlxText;
	var resultText:FlxText;
	var helpText:FlxText;
	var bar:Bar;

	var taps:Array<Float> = [];
	var recent:Array<Float> = [];
	var oldOffsets:Array<Int> = [0, 0];

	// el reloj: como en PlayState, pero sin volver a cero cuando el metrónomo empieza de nuevo
	var position:Float = 0;
	var lastTime:Float = 0;
	var loops:Int = 0;
	var keys:Array<String> = ['note_left', 'note_down', 'note_up', 'note_right'];

	public function new()
	{
		super();
		downScroll = ClientPrefs.data.downScroll;

		var panel:FlxSprite = new FlxSprite(PANEL_X, 64).makeGraphic(1, 1, FlxColor.BLACK);
		panel.scale.set(PANEL_WIDTH, 592);
		panel.updateHitbox();
		panel.scrollFactor.set();
		panel.alpha = 0.65;
		add(panel);

		valueText = text(84, 40);
		bar = new Bar(0, 146, 'healthBar', function() return current(), MIN, MAX);
		bar.x = PANEL_X + (PANEL_WIDTH - bar.width) / 2;
		bar.scrollFactor.set();
		bar.leftBar.color = FlxColor.LIME;
		bar.rightBar.color = 0xFF555555;
		add(bar);
		infoText = text(188, 22);
		resultText = text(310, 30);
		helpText = text(500, 20);

		strums = new FlxTypedGroup<StrumNote>();
		add(strums);
		var size:Float = Note.swagWidth;
		for (i in 0...4)
		{
			var strum:StrumNote = new StrumNote(FlxG.width - 70 - size * (4 - i), downScroll ? FlxG.height - 150 : 70, i, 0);
			strum.downScroll = downScroll;
			strums.add(strum);
		}
		for (lane in LANES)
		{
			var note:Note = new Note(0, lane, null, false, true);
			note.visible = false;
			notes.push(note);
			hitBeats.push(-1);
			add(note);
		}

		FlxG.stage.addEventListener(KeyboardEvent.KEY_DOWN, onKeyDown);
		refresh();
	}

	function text(y:Float, size:Int):FlxText
	{
		var object:FlxText = new FlxText(PANEL_X + 20, y, PANEL_WIDTH - 40, '', size);
		object.setFormat(Paths.font('vcr.ttf'), size, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		object.borderSize = 2;
		object.scrollFactor.set();
		add(object);
		return object;
	}

	function set_video(value:Bool):Bool
	{
		video = value;
		if (bar != null) refresh();
		return value;
	}

	/** El número que se está cambiando. */
	public function current():Int
		return video ? ClientPrefs.data.videoOffset : ClientPrefs.data.noteOffset;

	public function set(value:Int):Void
	{
		value = Std.int(Math.max(MIN, Math.min(MAX, value)));
		if (video) ClientPrefs.data.videoOffset = value;
		else ClientPrefs.data.noteOffset = value;
		recent = [];
		refresh();
	}

	/** Empieza (o empieza de nuevo) la calibración de los dos retrasos. */
	public function calibrate():Void
	{
		if (phase == 0) oldOffsets = [ClientPrefs.data.noteOffset, ClientPrefs.data.videoOffset];
		phase = 1;
		taps = [];
		volume(1);
		refresh();
	}

	/** Deja de calibrar y vuelve a los números de antes. */
	public function cancel():Void
	{
		if (phase == 0) return;
		ClientPrefs.data.noteOffset = oldOffsets[0];
		ClientPrefs.data.videoOffset = oldOffsets[1];
		finish('');
	}

	function finish(result:String):Void
	{
		phase = 0;
		taps = [];
		recent = [];
		volume(1);
		refresh();
		resultText.text = result;
	}

	/** Al salir del retraso (la música vuelve a ser la de siempre). */
	public function restart():Void
	{
		cancel();
		position = lastTime = 0;
		loops = 0;
		recent = [];
		for (i in 0...hitBeats.length) hitBeats[i] = -1;
		refresh();
	}

	static function volume(value:Float):Void
		if (FlxG.sound.music != null) FlxG.sound.music.volume = value;

	/** La hora del metrónomo (ms), sin volver a cero. */
	function time():Float
	{
		var now:Float = (FlxG.sound.music != null) ? FlxG.sound.music.time : 0;
		if (now < lastTime - LOOP / 2) loops++;
		lastTime = now;
		return now + loops * LOOP;
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);

		if (Controls.instance.controllerMode)
			for (i => key in keys)
				if (Controls.instance.justPressed(key) && canTap(i)) tap(i);

		var now:Float = time();
		position = FlxMath.lerp(now, position + elapsed * 1000, Math.exp(-elapsed * 5));
		if (Math.abs(now - position) > 500) position = now;

		// en la pasada del video las notas van sin los retrasos: eso es lo que se mide
		var raw:Bool = phase == 2;
		var delay:Float = raw ? 0 : ClientPrefs.data.noteOffset;
		var seen:Float = position + (raw ? 0 : ClientPrefs.data.videoOffset);
		var first:Int = Math.floor((seen - delay) / BEAT);
		for (i in 0...4) strums.members[i].alpha = (phase == 1) ? 0.25 : 1;
		for (beat in first...first + notes.length)
		{
			var index:Int = beat % notes.length;
			if (index < 0) continue;
			var note:Note = notes[index];
			var strum:StrumNote = strums.members[LANES[index]];
			var late:Float = seen - (beat * BEAT + delay);
			note.visible = phase != 1 && beat >= 0 && hitBeats[index] != beat;
			note.x = strum.x;
			note.y = strum.y + 0.45 * late * SPEED * (downScroll ? 1 : -1);
			note.alpha = late > 160 ? 0.3 : 1;
		}
	}

	// como en PlayState: con el evento de la tecla, que llega antes que el cuadro siguiente
	function onKeyDown(event:KeyboardEvent):Void
	{
		var key:FlxKey = event.keyCode;
		if (!active || !exists || Controls.instance.controllerMode) return;
		#if debug
		@:privateAccess if (!FlxG.keys._keyListMap.exists(key)) return;
		#end
		if (!FlxG.keys.checkStatus(key, JUST_PRESSED)) return;
		var lane:Int = PlayState.getKeyFromEvent(keys, key);
		if (lane < 0 && phase > 0 && key == FlxKey.SPACE) lane = 2;
		if (lane >= 0 && canTap(lane)) tap(lane);
	}

	/** Mientras se prueba, izquierda y derecha cambian el número: se toca con las otras. */
	function canTap(lane:Int):Bool
	{
		if (phase > 0) return true;
		var controls:Controls = Controls.instance;
		return !controls.UI_LEFT_P && !controls.UI_RIGHT_P;
	}

	function tap(lane:Int):Void
	{
		var now:Float = time();
		if (phase > 0)
		{
			taps.push(now);
			pulse(lane);
			if (taps.length >= TAPS) endPass();
			else refresh();
			return;
		}

		var delay:Float = ClientPrefs.data.noteOffset;
		var beat:Int = Math.round((now - delay) / BEAT);
		var index:Int = beat % notes.length;
		if (beat < 0 || hitBeats[index] == beat) return;
		var diff:Float = now - (beat * BEAT + delay);
		if (Math.abs(diff) > 160) return;

		hitBeats[index] = beat;
		pulse(LANES[index]);
		recent.push(diff);
		if (recent.length > 8) recent.shift();

		var distance:Float = Math.abs(diff);
		var rating:String = distance <= ClientPrefs.data.sickWindow ? 'Sick!!' : distance <= ClientPrefs.data.goodWindow ? 'Good!' : distance <= ClientPrefs.data.badWindow ? 'Bad' : 'Shit';
		var average:Int = Math.round(FluxOffsetMath.average(recent));
		resultText.text = Language.getPhrase('offset_hit', '{1}  {2} ms\nPromedio: {3} ms', [rating, signed(Math.round(diff)), signed(average)]);
		if (recent.length >= 8)
			resultText.text += '\n' + (Math.abs(average) < 12 ? Language.getPhrase('offset_good', 'Está bien así') :
				average > 0 ? Language.getPhrase('offset_late', 'Tocas tarde: sube el audio') : Language.getPhrase('offset_early', 'Tocas antes: baja el audio'));
	}

	function pulse(lane:Int):Void
	{
		var strum:StrumNote = strums.members[lane];
		strum.playAnim('confirm', true);
		strum.resetAnim = 0.15;
	}

	function endPass():Void
	{
		var result:Null<Int> = FluxOffsetMath.suggest(taps, BEAT);
		taps = [];
		if (result == null)
		{
			ClientPrefs.data.noteOffset = oldOffsets[0];
			ClientPrefs.data.videoOffset = oldOffsets[1];
			FlxG.sound.play(Paths.sound('cancelMenu'));
			finish(Language.getPhrase('offset_failed', 'Tus toques salieron muy distintos\nentre sí. Prueba otra vez.'));
			return;
		}
		if (phase == 1)
		{
			ClientPrefs.data.noteOffset = result;
			phase = 2;
			volume(0);
			refresh();
			return;
		}
		ClientPrefs.data.videoOffset = result;
		ClientPrefs.saveSettings();
		FlxG.sound.play(Paths.sound('confirmMenu'), 0.5);
		finish(Language.getPhrase('offset_done', '¡Listo! Pruébalo con las flechas'));
	}

	static function signed(value:Int):String
		return value > 0 ? '+$value' : '$value';

	/** Vuelve a escribir los textos del panel. */
	public function refresh():Void
	{
		var pad:Bool = Controls.instance.controllerMode;
		bar.visible = phase == 0;
		if (phase == 0)
		{
			valueText.text = video ? Language.getPhrase('offset_video', 'Video: {1} ms', [ClientPrefs.data.videoOffset]) :
				Language.getPhrase('offset_audio', 'Audio: {1} ms', [ClientPrefs.data.noteOffset]);
			infoText.text = video ?
				Language.getPhrase('offset_video_info', 'Súbelo si la pantalla se ve tarde (un televisor, una pantalla inalámbrica). Solo mueve el dibujo de las notas.') :
				Language.getPhrase('offset_audio_info', 'Súbelo si la música se oye tarde (audífonos Bluetooth). Las notas se tocan más tarde.');
			resultText.text = '';
			helpText.text = pad ?
				Language.getPhrase('offset_help_pad', 'RB: calibrar los dos con tus toques\nIzquierda / Derecha: cambiar a mano\nLos demás botones de las notas: probar') :
				Language.getPhrase('offset_help', 'TAB: calibrar los dos con tus toques\nIzquierda / Derecha: cambiar a mano\nArriba / Abajo: probar con las notas\nR: volver a 0     ESC: salir');
			return;
		}
		valueText.text = (phase == 1) ? Language.getPhrase('offset_pass1', '1 de 2: el sonido') : Language.getPhrase('offset_pass2', '2 de 2: la imagen');
		infoText.text = (phase == 1) ?
			Language.getPhrase('offset_pass1_info', 'Sin mirar la pantalla, toca cualquier flecha con cada golpe que oigas.') :
			Language.getPhrase('offset_pass2_info', 'Ahora sin sonido: toca cualquier flecha justo cuando la nota llegue a su lugar.');
		resultText.text = Language.getPhrase('offset_taps', 'Toques: {1} de {2}', [taps.length, TAPS]);
		helpText.text = pad ? Language.getPhrase('offset_cancel_pad', 'B: cancelar') : Language.getPhrase('offset_cancel', 'ESC: cancelar');
	}

	override function destroy()
	{
		FlxG.stage.removeEventListener(KeyboardEvent.KEY_DOWN, onKeyDown);
		super.destroy();
	}
}
