package flux.codename;

#if FLUX_CODENAME_SCRIPTS
import backend.BaseStage;
import flixel.FlxBasic;
import flixel.FlxObject;
import flixel.FlxSubState;
import flixel.math.FlxPoint;
import flixel.sound.FlxSound;
import flux.codename.CodenameCharts.CodenameSong;
import flux.codename.CodenameObjects.CodenameConductor;
import flux.codename.CodenameObjects.CodenameCoolUtil;
import flux.codename.CodenameObjects.CodenameOptions;
import flux.codename.CodenameObjects.CodenameSprite;
import flux.codename.CodenameStage.CodenameSpot;
import flux.codename.CodenameView.CodenameList;
import flux.keys.FluxKeys;
import objects.Character;
import objects.Note;
import objects.StrumNote;
import psychlua.LuaUtils;
import substates.GameOverSubstate;

using StringTools;

/**
 * Flux Engine: una canción de Codename Engine jugándose en Psych.
 *
 * Hace lo que en Codename es distinto: las `strumLines` (con todos sus personajes), los eventos del chart en su momento justo, la
 * cámara, los bops y la cuenta regresiva. Y es el `PlayState` de los scripts del mod: lo que se llama igual que en Psych
 * (`boyfriend`, `camHUD`, `health`...) lo responde el PlayState de verdad.
 *
 * Está solo en las canciones de Codename (`current` es null en las demás).
 */
@:access(states.PlayState)
class CodenameGame extends CodenameView
{
	/** La canción de Codename que se está jugando, o null. */
	public static var current(default, null):CodenameGame = null;

	public var play(default, null):PlayState;
	public var info(default, null):CodenameSong;

	/** El chart como lo ven los scripts (`PlayState.SONG`). */
	public var chart(default, null):Dynamic;

	/** Las `strumLines` del chart, en su orden. */
	public var lines(default, null):Array<CodenameLine> = [];

	/** A qué `strumLine` mira la cámara (`curCameraTarget`); -1 si es un punto fijo. */
	var cameraLine:Int = 0;

	var singers:Array<CodenameSinger> = [];
	var spots:Map<String, CodenameSpot> = null;
	var events:Array<Dynamic> = [];
	var types:Map<String, Bool> = [];
	var values:Map<String, Dynamic> = [];
	var tweens:Map<String, FlxTween> = [];
	var extras:haxe.ds.ObjectMap<Dynamic, Map<String, Dynamic>> = new haxe.ds.ObjectMap<Dynamic, Map<String, Dynamic>>();
	var voices:Array<FlxSound> = [];
	var focusOffset:FlxPoint = new FlxPoint();
	var lastStep:Int = -1000;
	var lastBop:Float = Math.NaN;
	var baseZoom:Float = 1;
	var created:Bool = false;

	//
	// Empezar y terminar
	//

	/** Lo llama PlayState cuando ya están el escenario y los personajes, antes de crear las notas. */
	public static function start(play:PlayState):Void
	{
		finish();
		var info:CodenameSong = CodenameCharts.infoOf(PlayState.SONG);
		if (info == null) return;
		current = new CodenameGame(play, info);
		current.build();
	}

	/** Lo llama PlayState al salir de la canción. */
	public static function finish():Void
	{
		if (current != null)
			for (sound in current.voices) sound.destroy();
		current = null;
		CodenameScript.reset();
		CodenameOptions.reset();
	}

	function new(play:PlayState, info:CodenameSong)
	{
		super();
		this.play = play;
		this.info = info;
		chart = info.chart;
	}

	function build():Void
	{
		if (play.camFollow == null) play.camFollow = new FlxObject(); // en Codename ya está cuando corren los scripts
		baseZoom = play.defaultCamZoom;
		play.codenameMiss = (note, direction) -> CodenameNoteEvents.miss(play, note, direction);
		play.codenameMissDone = (event, lastCombo) -> CodenameNoteEvents.missDone(play, event, lastCombo);
		readSpots();
		var list:Array<Dynamic> = chart.strumLines;
		for (i in 0...list.length)
			lines.push(new CodenameLine(this, i, CodenameCharts.mainRole(list, i), list[i]));
		// un chart al que le falta un lado: en Psych están siempre los dos
		for (role in ['dad', 'bf'])
			if (byRole(role) == null) lines.push(new CodenameLine(this, lines.length, role, {characters: [], notes: [], type: role == 'bf' ? 1 : 0}));
		for (line in lines) line.build();

		// si el chart se cambió en el editor, mandan los eventos de Psych
		events = CodenameCharts.isEdited(info) ? [] : (chart.events : Array<Dynamic>).copy();
		for (event in events)
		{
			if (event.name == 'Camera Movement' && CodenameData.num(event.time, 0) < 10) cameraLine = CodenameData.whole(event.params[0], 0);
			if (event.name == 'Character Change') preload(event);
		}
		if (chart.meta.beatsPerMeasure == 4 || chart.meta.beatsPerMeasure == null)
		{
			values.set('camZoomingInterval', 4);
			values.set('camZoomingEvery', 'BEAT');
		}
		for (sound in CodenameSongs.extraVoices(info))
		{
			var voice:FlxSound = new FlxSound().loadEmbedded(sound);
			FlxG.sound.list.add(voice);
			voices.push(voice);
		}

		new CodenameWatcher(this);
		CodenameScript.startAll(findScripts());
		makeStrums();
	}

	/** Los scripts de la canción, en el orden en que los carga Codename. */
	function findScripts():Array<String>
	{
		var result:Array<String> = [];
		function add(path:String):Void
			if (path != null && !result.contains(path)) result.push(path);

		add(CodenameScript.find('data/stages/${PlayState.curStage}'));
		if (CodenameStage.current != null)
			for (extension in (CodenameStage.current.data.extensions : Array<String>)) add(CodenameScript.find(extension));
		for (path in CodenameSongs.scriptsOf(PlayState.SONG)) add(path);
		for (event in (chart.events : Array<Dynamic>)) add(CodenameScript.find('data/events/${event.name}'));
		for (type in (chart.noteTypes : Array<Dynamic>))
			if (type != null) add(CodenameScript.find('data/notes/$type'));
		return result;
	}

	/** Un personaje empieza a cantar con las reglas de Codename: se mueve desde acá. */
	public static function join(singer:CodenameSinger):Void
		if (current != null) current.singers.push(singer);

	//
	// Las strumLines
	//

	public function line(player:Bool):CodenameLine
		return byRole(player ? 'bf' : 'dad');

	/** La `strumLine` de un personaje de Psych (`bf`, `dad` o `gf`), o null. */
	public function byRole(role:String):CodenameLine
	{
		for (line in lines)
			if (line.role == role) return line;
		return null;
	}

	public function lineOf(note:Note):CodenameLine
	{
		for (line in lines)
			if (line.lane != null && (line.lane.notes.members.contains(note) || line.lane.waiting().contains(note))) return line;
		return line(note.mustPress);
	}

	public function lineOfStrum(strum:StrumNote):CodenameLine
	{
		for (line in lines)
			if (line.strums().contains(strum)) return line;
		return null;
	}

	/** El número de un tipo de nota en el chart (0 son las comunes). */
	public function typeID(type:String):Int
		return type == null ? 0 : (chart.noteTypes : Array<Dynamic>).indexOf(type) + 1;

	/** Si un tipo de nota tiene su propio script en el mod. */
	public function ownType(type:String):Bool
	{
		if (!types.exists(type)) types.set(type, CodenameScript.find('data/notes/$type') != null);
		return types.get(type);
	}

	/** En Codename las flechas ya están en `postCreate`; en Psych salen con la cuenta regresiva. */
	function makeStrums():Void
	{
		if (CodenameScript.dispatch('onPreGenerateStrums', CodenameScript.makeEvent({amount: FluxKeys.current})).cancelled == true) return;
		if (play.skipArrowStartTween || introLength() <= 0) play.skipArrowStartTween = true;
		play.generateStaticArrows(0);
		play.generateStaticArrows(1);
		for (player in [false, true])
		{
			line(player).hideUnused();
			placeStrums(line(player), cast line(player).members());
		}
		for (line in lines)
			if (line.lane != null) line.lane.build(this);
		for (line in lines)
			if (line.role == 'bf' || line.role == 'dad' || line.lane != null) CodenameNoteEvents.strumsCreated(line, cast line.members());
		CodenameScript.dispatch('onPostGenerateStrums', CodenameScript.makeEvent({amount: FluxKeys.current}));
	}

	/** Dónde empiezan las flechas de una `strumLine`, con las cuentas de Codename. */
	public function strumStart(line:CodenameLine):FlxPoint
	{
		var scale:Float = CodenameData.num(line.data.strumScale, 1);
		var spacing:Float = CodenameData.num(line.data.strumSpacing, 1);
		var side:Float = CodenameData.num(line.data.strumLinePos, CodenameData.whole(line.data.type, 0) == 1 ? 0.75 : 0.25);
		var x:Float = FlxG.width * side - (Note.swagWidth * scale * (CodenameCharts.keysOf(line.data) / 2 - 0.5) * spacing + Note.swagWidth * 0.5 * scale);
		var y:Float = 50;
		if (Std.isOfType(line.data.strumPos, Array))
		{
			if (CodenameData.num(line.data.strumPos[0], 0) != 0) x = CodenameData.num(line.data.strumPos[0], x);
			y = CodenameData.num(line.data.strumPos[1], y);
		}
		return new FlxPoint(x, y);
	}

	/** Las pone donde dice el chart. Las del jugador y el oponente quedan donde las pone Psych, salvo que el chart pida otro lugar. */
	public function placeStrums(line:CodenameLine, strums:Array<StrumNote>):Void
	{
		var moved:Bool = line.data.strumPos != null || line.data.strumLinePos != null || CodenameData.num(line.data.strumSpacing, 1) != 1;
		if (line.lane == null)
		{
			if (!moved || ClientPrefs.data.middleScroll) return;
			var usual:Float = CodenameData.whole(line.data.type, 0) == 1 ? 0.75 : 0.25;
			if (line.data.strumPos == null && CodenameData.num(line.data.strumLinePos, usual) == usual && CodenameData.num(line.data.strumSpacing, 1) == 1) return;
		}
		var start:FlxPoint = strumStart(line);
		var scale:Float = CodenameData.num(line.data.strumScale, 1);
		for (i in 0...strums.length)
		{
			strums[i].x = start.x + Note.swagWidth * scale * CodenameData.num(line.data.strumSpacing, 1) * i;
			var y:Float = start.y + Note.swagWidth * 0.5 * (1 - scale);
			strums[i].y = ClientPrefs.data.downScroll ? FlxG.height - y - Note.swagWidth * scale : y;
		}
	}

	//
	// Los personajes
	//

	/** En qué capa está un personaje: en Psych los de siempre están adentro de un grupo. */
	public static function layerOf(object:Dynamic):Dynamic
	{
		var play:PlayState = PlayState.instance;
		if (play == null || !Std.isOfType(object, Character)) return object;
		for (group in [play.boyfriendGroup, play.dadGroup, play.gfGroup])
			if (group != null && group.members.contains(object)) return group;
		return object;
	}

	function readSpots():Void
	{
		if (CodenameStage.current != null)
		{
			spots = CodenameStage.current.spots;
			return;
		}
		// un escenario de Psych
		spots = [
			'boyfriend' => new CodenameSpot('boyfriend', spotNode(play.BF_X, play.BF_Y, play.boyfriendCameraOffset, true), play.boyfriendGroup),
			'dad' => new CodenameSpot('dad', spotNode(play.DAD_X, play.DAD_Y, play.opponentCameraOffset, false), play.dadGroup),
			'girlfriend' => new CodenameSpot('girlfriend', spotNode(play.GF_X, play.GF_Y, play.girlfriendCameraOffset, false, 0.95), play.gfGroup)
		];
	}

	static function spotNode(x:Float, y:Float, camera:Array<Float>, flip:Bool, scroll:Float = 1):Dynamic
		return {x: x, y: y, spacingX: 20, spacingY: 0, scrollX: scroll, scrollY: scroll, camX: camera[0], camY: camera[1], alpha: null, angle: null, scale: null, flipX: flip};

	/** El lugar de un personaje en el escenario: el suyo (`<character name="..."/>`) o el de su `strumLine`. */
	function spotOf(line:CodenameLine, id:String):CodenameSpot
	{
		if (spots.exists(id)) return spots.get(id);
		var position:String = CodenameData.str(line.data.position, null);
		if (position != null && spots.exists(position)) return spots.get(position);
		return spots.get(switch (position != null ? position : Std.string(CodenameData.whole(line.data.type, 0)))
		{
			case 'boyfriend', 'bf', 'player', '1': 'boyfriend';
			case 'girlfriend', 'gf', '2': 'girlfriend';
			default: 'dad';
		});
	}

	/** Un personaje que Psych no pone. `at`: cuál es en su `strumLine` (cada uno va un poco más a la derecha). */
	public function addCharacter(line:CodenameLine, at:Int, id:String):Character
	{
		var spot:CodenameSpot = spotOf(line, id);
		var character:Character = Character.make(0, 0, CodenameCharts.psychName('characters', id), spot.node.flipX != null ? spot.node.flipX == true : (spot.name == 'boyfriend' || CodenameData.whole(line.data.type, 0) == 1));
		place(character, spot, at);
		spot.insert(play, character);
		CodenameScript.startCharacter(character);
		return character;
	}

	function place(character:Character, spot:CodenameSpot, at:Int):Void
	{
		var node:Dynamic = spot.node;
		var singer:CodenameSinger = CodenameSinger.of(character);
		character.setPosition(node.x + at * node.spacingX + character.positionArray[0], node.y + at * node.spacingY + character.positionArray[1]);
		character.scrollFactor.set(node.scrollX, node.scrollY);
		if (node.alpha != null) character.alpha = node.alpha;
		if (node.angle != null) character.angle = node.angle;
		if (node.scale != null && node.scale != 1) character.scale.scale(node.scale);
		singer.cameraOffset.set(node.camX, node.camY);
	}

	/** El personaje de siempre de una `strumLine`: el lugar ya se lo dio Psych, salvo que tenga uno con su nombre. */
	public function placeMain(line:CodenameLine, character:Character):Void
	{
		var singer:CodenameSinger = CodenameSinger.of(character);
		var spot:CodenameSpot = spotOf(line, character.curCharacter);
		singer.cameraOffset.set(spot.node.camX, spot.node.camY);
		if (spot.name == character.curCharacter && !['boyfriend', 'girlfriend', 'dad'].contains(spot.name))
		{
			place(character, spot, 0);
			if (!created) spot.replace(play, layerOf(character));
		}
		CodenameScript.startCharacter(character);
	}

	/** Cambió el personaje de un lado: deja todo listo para que el cambio no trabe la canción. */
	function preload(event:Dynamic):Void
	{
		var line:CodenameLine = lines[CodenameData.whole(event.params[0], 0)];
		var id:String = CodenameData.str(event.params[2], null);
		if (line == null || id == null) return;
		var type:Int = line.role == 'bf' ? 0 : (line.role == 'gf' ? 2 : 1);
		id = CodenameCharts.psychName('characters', id);
		if (line.role != null && CodenameData.whole(event.params[1], 0) == 0) play.addCharacterToList(id, type);
		else Character.make(0, 0, id).destroy(); // (las imágenes quedan cargadas)
	}

	function changeCharacter(line:CodenameLine, event:Dynamic):Void
	{
		var at:Int = CodenameData.whole(event.params[1], 0);
		var id:String = CodenameData.str(event.params[2], null);
		if (line == null || id == null) return;
		id = CodenameCharts.psychName('characters', id);
		var old:Dynamic = line.characters()[at];
		if (old != null && Std.isOfType(old, Character) && (old : Character).curCharacter == id) return;
		if (old == line.main() && old != null)
		{
			play.triggerEvent('Change Character', line.role == 'bf' ? '0' : line.role, id, Conductor.songPosition);
			var fresh:Character = line.main();
			if (fresh == old) return;
			line.characters();
			fresh.x += CodenameData.num(event.params[4], 0);
			fresh.y += CodenameData.num(event.params[5], 0);
			if (event.params[6] != false) fresh.shader = (old : Character).shader;
			CodenameSinger.of(fresh).dance();
			announceChange(old, fresh, event, line);
			return;
		}
		var fresh:Character = addCharacter(line, at, id);
		fresh.x += CodenameData.num(event.params[4], 0);
		fresh.y += CodenameData.num(event.params[5], 0);
		announceChange(old, fresh, event, line);
		var list:Array<Dynamic> = line.characters();
		if (at < list.length) list[at] = fresh;
		else list.push(fresh);
		if (old == null || !Std.isOfType(old, Character)) return;
		if (event.params[6] != false) fresh.shader = (old : Character).shader;
		play.remove(old, true);
		(old : Character).exists = false;
	}

	static function announceChange(old:Dynamic, fresh:Character, event:Dynamic, line:CodenameLine):Void
		CodenameScript.dispatch('onCharacterChange', CodenameScript.makeEvent({oldChar: old, newChar: fresh, event: event, strumLine: line}));

	//
	// En cada cuadro
	//

	/** Lo llama PlayState después de mover las notas. */
	public static function update(elapsed:Float):Void
		if (current != null) current.step(elapsed);

	function step(elapsed:Float):Void
	{
		count();
		if (!play.inCutscene)
			while (events.length > 0 && events[0].time <= Conductor.songPosition) executeEvent(events.shift());
		for (line in lines) line.update(elapsed);

		var pressed:Bool = !play.cpuControlled && holding();
		if (pressed)
			for (item in line(true).characters())
				if (Std.isOfType(item, Character) && CodenameSinger.of(item).context != 'DANCE') CodenameSinger.of(item).held = true;
		for (singer in singers)
			if (singer.character.exists && singer.character.active) singer.update(elapsed);

		if (!play.inCutscene && play.startedCountdown && !play.isCameraOnForcedPos) moveCamera();
		if (ratingUpdater != null) Reflect.callMethod(null, ratingUpdater, []);
		syncVoices();
	}

	static function holding():Bool
	{
		for (key in PlayState.instance.keysArray)
			if (Controls.instance.pressed(key)) return true;
		return false;
	}

	/** Los pasos, beats y compases: en Codename también cuentan los de la cuenta regresiva, con números negativos. */
	function count():Void
	{
		if (!play.startedCountdown) return;
		var now:Int = Math.floor(CodenameConductor.stepNow());
		if (now == lastStep) return;
		if (now < lastStep || now - lastStep > 32) lastStep = now - 1; // recién empieza, o se saltó una parte
		var measure:Float = CodenameConductor.beatsPerMeasure() * 4;
		while (lastStep < now)
		{
			lastStep++;
			CodenameScript.dispatchPlain('stepHit', [lastStep]);
			if (lastStep % 4 == 0)
			{
				var beat:Int = Std.int(lastStep / 4);
				for (singer in singers)
					if (singer.character.exists && singer.character.active) singer.beat(beat);
				for (member in play.members)
					if (Std.isOfType(member, CodenameSprite)) (cast member : CodenameSprite).beatHit(beat);
				CodenameScript.dispatchPlain('beatHit', [beat]);
				if (values.get('doIconBop') == false)
					for (icon in [play.iconP1, play.iconP2])
						if (icon != null)
						{
							icon.scale.set(play.iconsScale, play.iconsScale);
							icon.updateHitbox();
						}
			}
			if (lastStep % measure == 0) CodenameScript.dispatchPlain('measureHit', [Math.floor(lastStep / measure)]);
		}
	}

	/** Si es una canción de Codename: los bailes, los bops y la cámara los hace esta clase, y no PlayState. */
	public static function bops():Bool
		return current != null;

	/** Si además hace los eventos del chart (no, si se cambiaron en el editor). */
	public static function runsEvents():Bool
		return current != null && !CodenameCharts.isEdited(current.info);

	//
	// La cámara
	//

	function moveCamera():Void
	{
		var line:CodenameLine = lines[cameraLine];
		var point:FlxPoint = line == null ? null : line.cameraPoint();
		if (point == null) return;
		point.x += focusOffset.x;
		point.y += focusOffset.y;
		if (CodenameScript.listening('onCameraMove'))
		{
			var event:Dynamic = CodenameScript.makeEvent({position: point, strumLine: line, focusedCharacters: line.characters().length});
			CodenameScript.dispatch('onCameraMove', event);
			if (event.cancelled == true) return;
			point = event.position;
		}
		play.camFollow.setPosition(point.x, point.y);
	}

	/** El zoom vuelve a su lugar: con los números de Codename, que los scripts pueden cambiar. false si no es una canción suya. */
	public static function updateZoom(play:PlayState):Bool
	{
		if (current == null) return false;
		FlxG.camera.zoom = CodenameCoolUtil.fpsLerp(FlxG.camera.zoom, play.defaultCamZoom, CodenameData.num(current.value('camGameZoomLerp', 0.05), 0.05) * play.playbackRate);
		play.camHUD.zoom = CodenameCoolUtil.fpsLerp(play.camHUD.zoom, CodenameData.num(current.value('defaultHudZoom', 1), 1), CodenameData.num(current.value('camHUDZoomLerp', 0.05), 0.05) * play.playbackRate);
		current.bop();
		return true;
	}

	/** El "bop" de la cámara, cada tantos beats, pasos o compases (`Camera Modulo Change`). */
	function bop():Void
	{
		if (!ClientPrefs.data.camZooms) return;
		var interval:Float = CodenameData.num(value('camZoomingInterval', 1), 1);
		var position:Float = CodenameConductor.stepNow();
		switch (Std.string(value('camZoomingEvery', 'MEASURE')).toUpperCase())
		{
			case 'STEP':
			case 'MEASURE': position /= 4 * CodenameConductor.beatsPerMeasure();
			default: position /= 4;
		}
		position -= CodenameData.num(value('camZoomingOffset', 0), 0);
		var turn:Float = interval <= 0 ? position : Math.floor(position / interval);
		if (turn == lastBop) return;
		lastBop = turn;

		var event:Dynamic = CodenameScript.makeEvent({
			useZoomMultiplier: false,
			maxZoomMultiplier: value('maxCamZoomMult', 1.35),
			zoomStrength: CodenameData.num(value('camZoomingStrength', 1), 1)
		});
		if (CodenameScript.dispatch('onBopZoom', event).cancelled != true)
		{
			var limit:Float = CodenameData.num(value('maxCamZoom', null), play.defaultCamZoom * CodenameData.num(event.maxZoomMultiplier, 1.35));
			if (FlxG.camera.zoom < limit)
			{
				FlxG.camera.zoom += CodenameData.num(value('camGameZoomMult', 0.015), 0.015) * event.zoomStrength;
				play.camHUD.zoom += CodenameData.num(value('camHUDZoomMult', 0.03), 0.03) * event.zoomStrength;
			}
		}
		CodenameScript.dispatch('onPostBopZoom', event);
	}

	//
	// Los eventos del chart
	//

	public function executeEvent(event:Dynamic):Void
	{
		if (event == null || event.params == null) return;
		var e:Dynamic = CodenameScript.makeEvent({event: event});
		if (CodenameScript.dispatch('onEvent', e).cancelled == true) return;
		event = e.event;
		run(event.name, event.params, event);
		CodenameScript.dispatch('onPostEvent', e);
	}

	inline function steps(amount:Dynamic):Float
		return Conductor.stepCrochet / 1000 * CodenameData.num(amount, 4) / play.playbackRate;

	function run(name:String, params:Array<Dynamic>, event:Dynamic):Void
	{
		switch (name)
		{
			case 'HScript Call':
				var given:String = CodenameData.str(params[1], '');
				if (params[0] != null) CodenameScript.callAnywhere(Std.string(params[0]), given.length == 0 ? [] : cast given.split(','));

			case 'Camera Movement':
				cameraLine = CodenameData.whole(params[0], 0);
				focusOffset.set(CodenameData.num(params[5], 0), CodenameData.num(params[6], 0));
				stopCamera();
				moveCamera();
				if (lines[cameraLine] != null) slideCamera(params[1], params[2], params[3], params[4]);

			case 'Camera Position':
				cameraLine = -1;
				stopCamera();
				var moved:Bool = params[6] == true;
				play.camFollow.setPosition((moved ? play.camFollow.x : 0) + CodenameData.num(params[0], 0), (moved ? play.camFollow.y : 0) + CodenameData.num(params[1], 0));
				slideCamera(params[2], params[3], params[4], params[5]);

			case 'Add Camera Zoom':
				(params[1] == 'camHUD' ? play.camHUD : play.camGame).zoom += CodenameData.num(params[0], 0.05);

			case 'Camera Bop':
				if (!ClientPrefs.data.camZooms) return;
				var strength:Float = CodenameData.num(params[0], 0.05) * CodenameData.num(value('camZoomingStrength', 1), 1);
				play.camGame.zoom += strength;
				play.camHUD.zoom += strength;

			case 'Camera Zoom':
				var hud:Bool = params[2] == 'camHUD';
				var camera:FlxCamera = hud ? play.camHUD : play.camGame;
				var key:String = hud ? 'camHUD.zoom' : 'camGame.zoom';
				stopTween(key);
				var zoom:Float = CodenameData.num(params[1], 1) * (params[6] == 'direct' ? FlxCamera.defaultZoom : stageZoom());
				if (params[7] == true) zoom *= camera.zoom;
				function settle(zoom:Float):Void
					if (hud) values.set('defaultHudZoom', zoom);
					else play.defaultCamZoom = zoom;
				if (params[0] == false) camera.zoom = zoom;
				if (params[0] == false || params[4] == 'CLASSIC') settle(zoom);
				else tweens.set(key, FlxTween.tween(camera, {zoom: zoom}, steps(params[3]), {
					ease: easeOf(params[4], params[5]),
					onUpdate: function(_) settle(camera.zoom),
					onComplete: function(_) settle(zoom)
				}));

			case 'Camera Modulo Change':
				values.set('camZoomingInterval', CodenameData.num(params[0], 4));
				values.set('camZoomingStrength', CodenameData.num(params[1], 1));
				if (params[2] != null) values.set('camZoomingEvery', Std.string(params[2]).toUpperCase());
				if (params[3] != null) values.set('camZoomingOffset', CodenameData.num(params[3], 0));

			case 'Camera Flash':
				if (!ClientPrefs.data.flashing) return;
				var camera:FlxCamera = params[3] == 'camHUD' ? play.camHUD : play.camGame;
				var color:FlxColor = CodenameEvents.colorOf(params[1]);
				if (params[0] == true) camera.fade(color, steps(params[2]), false, function() @:privateAccess camera._fxFadeAlpha = 0, true);
				else camera.flash(color, steps(params[2]), null, true);

			case 'Character Change':
				changeCharacter(lines[CodenameData.whole(params[0], 0)], event);

			case 'Scroll Speed Change':
				if (play.songSpeedType == 'constant') return;
				stopTween('scrollSpeedTween');
				var speed:Float = CodenameData.num(params[1], 1);
				if (params[5] == true) speed *= play.songSpeed;
				else if (play.songSpeedType == 'multiplicative') speed *= ClientPrefs.getGameplaySetting('scrollspeed');
				if (params[0] == false) play.songSpeed = speed;
				else tweens.set('scrollSpeedTween', FlxTween.tween(play, {songSpeed: speed}, steps(params[2]), {ease: easeOf(params[3], params[4])}));

			case 'Alt Animation Toggle':
				var line:CodenameLine = lines[CodenameData.whole(params[2], 0)];
				if (line != null) line.toggleAlt(params[0] == true, params[1] == true);

			case 'Play Animation':
				var line:CodenameLine = lines[CodenameData.whole(params[0], 0)];
				if (line == null || params[1] == null) return;
				for (item in line.characters())
					if (Std.isOfType(item, Character)) CodenameSinger.of(item).playAnim(Std.string(params[1]), params[2], params[3]);

			default: // los de los scripts del mod (data/events/<nombre>.hx) ya los hizo onEvent
		}
	}

	/** Lleva la cámara al punto nuevo: de golpe, con un tween, o como siempre. */
	function slideCamera(slide:Dynamic, length:Dynamic, ease:Dynamic, direction:Dynamic):Void
	{
		if (slide == false)
		{
			FlxG.camera.target = play.camFollow;
			FlxG.camera.snapToTarget();
			return;
		}
		if (ease == null || ease == 'CLASSIC') return;
		FlxG.camera.target = null;
		tweens.set('cameraMovement', FlxTween.tween(FlxG.camera.scroll, {x: play.camFollow.x - FlxG.camera.width * 0.5, y: play.camFollow.y - FlxG.camera.height * 0.5},
			steps(length), {ease: easeOf(ease, direction), onComplete: function(_) FlxG.camera.target = play.camFollow}));
	}

	function stopCamera():Void
		if (stopTween('cameraMovement')) FlxG.camera.target = play.camFollow;

	function stopTween(name:String):Bool
	{
		var tween:FlxTween = tweens.get(name);
		if (tween == null) return false;
		tween.cancel();
		tweens.remove(name);
		return true;
	}

	static function easeOf(name:Dynamic, direction:Dynamic):Float->Float
		return CodenameCoolUtil.flxeaseFromString(CodenameData.str(name, 'linear'), direction == null ? null : Std.string(direction));

	function stageZoom():Float
		return CodenameStage.current != null ? CodenameStage.current.data.zoom : baseZoom;

	//
	// La cuenta regresiva
	//

	function introLength():Int
		return CodenameData.whole(value('introLength', 5), 5);

	/**
	 * Un paso de la cuenta, con `onCountdown`: el script puede cambiar la imagen y el sonido, o cancelarlo. false si no es una canción
	 * de Codename.
	 */
	public static function countdown(play:PlayState, counter:Int):Bool
	{
		if (current == null) return false;
		current.showCountdown(counter);
		return true;
	}

	function showCountdown(counter:Int):Void
	{
		var pixel:Bool = PlayState.isPixelStage;
		var sprites:Array<Dynamic> = value('introSprites', [null, 'game/ready', 'game/set', 'game/go']);
		var sounds:Array<Dynamic> = value('introSounds', ['intro3', 'intro2', 'intro1', 'introGo']);
		var event:Dynamic = CodenameScript.makeEvent({
			swagCounter: counter,
			volume: 0.6,
			soundPath: sounds[counter],
			spritePath: sprites[counter],
			scale: pixel ? PlayState.daPixelZoom : 1.0,
			antialiasing: ClientPrefs.data.antialiasing && !pixel,
			sprite: null,
			spriteTween: null,
			sound: null
		});
		if (CodenameScript.dispatch('onCountdown', event).cancelled != true)
		{
			if (event.soundPath != null)
			{
				var name:String = Std.string(event.soundPath);
				var sound = CodenamePaths.sound(name);
				if (sound == null) sound = Paths.sound(name.replace('pixel/', '') + play.introSoundsSuffix);
				event.sound = FlxG.sound.play(sound, CodenameData.num(event.volume, 0.6));
			}
			if (event.spritePath != null)
			{
				var image:String = ownImage(Std.string(event.spritePath));
				var sprite:FlxSprite = play.createCountdownSprite(image, event.antialiasing == true, counter);
				if (event.scale != 1 && !pixel)
				{
					sprite.scale.set(event.scale, event.scale);
					sprite.updateHitbox();
					sprite.screenCenter();
				}
				event.sprite = sprite;
			}
		}
		CodenameScript.dispatch('onPostCountdown', event);
	}

	/** La imagen del mod, o la de siempre (`game/ready` es la `ready` de Psych). */
	static function ownImage(name:String):String
	{
		if (Paths.fileExists('images/$name.png', IMAGE)) return name;
		var short:String = name.split('/').pop();
		return PlayState.isPixelStage ? 'pixelUI/${short == 'go' ? 'date' : short}-pixel' : short;
	}

	/** La carpeta de las calificaciones y los números del combo, si el mod trae las suyas. */
	public static function scoreFolder():String
		return current != null && !PlayState.isPixelStage && FluxCodename.find('images/game/score/sick.png') != null
			&& FluxCodename.find('images/game/score/num0.png') != null ? 'game/score/' : null;

	//
	// Lo que se puede cancelar
	//

	var asked:Bool = false;

	/** `onStartCountdown`, `onGamePause` y `onSongEnd`: false si un script lo canceló. */
	public static function allows(name:String):Bool
	{
		if (current == null) return true;
		if (name == 'onStartCountdown')
		{
			if (current.asked) return true; // el script que lo canceló lo empieza cuando quiere
			current.asked = true;
		}
		return CodenameScript.dispatch(name, CodenameScript.makeEvent({})).cancelled != true;
	}

	/** `onGameOver`: con qué personaje y qué sonidos. false si un script lo canceló. */
	public static function dies():Bool
	{
		if (current == null) return true;
		if (current.value('canDie', true) == false) return false;
		var boyfriend:Character = current.play.boyfriend;
		var event:Dynamic = CodenameScript.makeEvent({
			character: boyfriend,
			isPlayer: true,
			x: boyfriend.x,
			y: boyfriend.y,
			deathCharID: GameOverSubstate.characterName,
			gameOverSong: current.value('gameOverSong', '${PlayState.isPixelStage ? 'pixel/' : ''}gameOver'),
			lossSFX: current.value('lossSFX', '${PlayState.isPixelStage ? 'pixel/' : ''}gameOverSFX'),
			retrySFX: current.value('retrySFX', '${PlayState.isPixelStage ? 'pixel/' : ''}gameOverEnd')
		});
		if (CodenameScript.dispatch('onGameOver', event).cancelled == true) return false;
		if (event.deathCharID != null) GameOverSubstate.characterName = event.deathCharID;
		if (PlayState.isPixelStage) Paths.setCurrentLevel('week6'); // (ahí están los sonidos pixelados)
		GameOverSubstate.deathSoundName = soundName(event.lossSFX, false, GameOverSubstate.deathSoundName);
		GameOverSubstate.loopSoundName = soundName(event.gameOverSong, true, GameOverSubstate.loopSoundName);
		GameOverSubstate.endSoundName = soundName(event.retrySFX, true, GameOverSubstate.endSoundName);
		retry = event.retrySFX != null && hasSound('sounds/${event.retrySFX}') ? event.retrySFX : null;
		for (sound in current.voices) sound.stop();
		CodenameScript.dispatch('onPostGameOver', event);
		return true;
	}

	/** El nombre en Psych de un sonido que pide Codename: el del mod, o el que es igual a uno de fábrica. */
	static function soundName(name:String, music:Bool, fallback:String):String
	{
		if (name == null) return fallback;
		if (hasSound((music ? 'music/' : 'sounds/') + name)) return name;
		var base:CodenameBase.CodenameBaseFile = music ? CodenameBase.music(name) : CodenameBase.sound(name);
		return base != null ? base.key : fallback;
	}

	/** El de volver a intentar, si el mod lo tiene en `sounds/` (Codename lo busca ahí; Psych, en `music/`). */
	static var retry:String = null;

	public static function retrySound():openfl.media.Sound
		return current != null && retry != null ? Paths.sound(retry) : Paths.music(GameOverSubstate.endSoundName);

	static function hasSound(name:String):Bool
		return Paths.fileExists('$name.${Paths.SOUND_EXT}', SOUND);

	//
	// Las voces de las demás strumLines
	//

	function syncVoices():Void
	{
		if (voices.length == 0) return;
		var music:FlxSound = FlxG.sound.music;
		for (voice in voices)
		{
			if (play.startingSong || play.endingSong || music == null || !music.playing || music.time >= voice.length)
			{
				if (voice.playing) voice.pause();
				continue;
			}
			#if FLX_PITCH voice.pitch = play.playbackRate; #end
			if (!voice.playing)
			{
				voice.play(true, music.time);
			}
			else if (Math.abs(voice.time - music.time) > 50) voice.time = music.time;
		}
	}

	public function pauseVoices():Void
		for (voice in voices)
			if (voice.playing) voice.pause();

	//
	// Para los scripts
	//

	/** Un número de Codename que Psych no tiene, si un script o un evento lo cambió. */
	public function value(name:String, fallback:Dynamic):Dynamic
		return values.exists(name) ? values.get(name) : fallback;

	/** Lo que un script le pone a un objeto de Psych que no tiene ese campo. */
	public function extrasOf(object:Dynamic):Map<String, Dynamic>
	{
		var found:Map<String, Dynamic> = extras.get(object);
		if (found == null) extras.set(object, found = new Map<String, Dynamic>());
		return found;
	}

	/** Lo llama `CodenameWatcher` cuando PlayState terminó de armar todo, justo antes de `postCreate`. */
	public function ready():Void
	{
		created = true;
		var stage:CodenameStage = CodenameStage.current;
		if (stage == null || (stage.data.startCamX == null && stage.data.startCamY == null))
		{
			moveCamera();
			FlxG.camera.snapToTarget();
		}
		if (FluxCodename.find('images/game/healthBar.png') != null) play.healthBar.bg.loadGraphic(Paths.image('game/healthBar'));
		play.healthBar.update(0); // la barra de Psych empieza en cero; la de Codename, con la vida ya puesta
	}

	static final MEMBERS:Array<String> = [
		'instance', 'state', 'SONG', 'strumLines', 'playerStrums', 'cpuStrums', 'player', 'cpu', 'bf', 'difficulty', 'variation', 'fromMods', 'opponentMode', 'coopMode',
		'scripts', 'stage', 'validScore', 'ghostTapping', 'scrollSpeed', 'downscroll', 'inst', 'strumLine', 'ratingNum', 'cameraFocusOffset', 'splashHandler',
		'muteVocalsOnMiss', 'canAccessDebugMenus', 'allowGitaroo', 'doIconBop', 'curSong', 'curSongID', 'maxHealth', 'comboBreaks', 'healthBarBG', 'iconArray', 'misses',
		'accuracy', 'accuracyPressedNotes', 'totalAccuracyAmount', 'hits', 'missesTxt', 'accuracyTxt', 'camGameZoomLerp', 'camGameZoomMult', 'defaultHudZoom',
		'camHUDZoomLerp', 'camHUDZoomMult', 'defaultZoom', 'camZoomLerp', 'camZoomingInterval', 'camZoomingOffset', 'camZoomingEvery', 'camZoomingLastBeat',
		'camZoomingStrength', 'maxCamZoomMult', 'useCamZoomMult', 'camZoomingMult', 'maxCamZoom', 'playCutscenes', 'cutscene', 'endCutscene', 'curRating', 'events',
		'curCameraTarget', 'introLength', 'introSprites', 'introSounds', 'ratingManager', 'defaultDisplayRating', 'defaultDisplayCombo', 'minDigitDisplay', 'noteTypesArray',
		'hitWindow', 'comboRatings', 'canDie', 'canDadDie', 'gameOverSong', 'lossSFX', 'retrySFX', 'updateRating', 'callOnCharacters', 'eventOnCharacters', 'gameAndCharsCall',
		'gameAndCharsEvent', 'startCutscene', 'countdown', 'resetStrumlinePositions', 'pauseGame', 'getStrumlineCamPos', 'getCharactersCamPos', 'eventsTween', 'executeEvent',
		'gameOver', 'nextSong', 'getNoteType', 'goodNoteHit', 'noteMiss', 'displayRating', 'displayCombo', 'displayRatingNumbers', 'deleteNote', 'addScript', 'importScript',
		'curMeasure', 'curBeatFloat', 'curStepFloat', 'curMeasureFloat', 'songPos', 'lerp', 'graphicCache', 'smoothTransitionData', 'updateIconPositions', 'updateRatingStuff',
		'updateDiscordPresence', 'moveCamera', 'doBopZoom', 'scrollSpeedTween', 'loadSong', 'loadWeek', 'add', 'insert', 'remove', 'accFormat', 'gfSpeed'
	];

	static var names:Array<String> = null;

	/** Lo que un script puede usar sin nada delante. */
	public static function memberNames():Array<String>
	{
		if (names == null) names = MEMBERS.concat(Type.getInstanceFields(PlayState)).concat(Type.getClassFields(PlayState));
		return names;
	}

	override public function getMember(name:String):Dynamic
	{
		return switch (name)
		{
			case 'instance', 'state': this;
			case 'SONG': chart;
			case 'strumLines': new CodenameList(lines);
			case 'playerStrums', 'player': line(true);
			case 'cpuStrums', 'cpu': line(false);
			case 'bf': play.boyfriend;
			case 'difficulty': info.difficulty;
			case 'variation', 'cutscene', 'endCutscene', 'smoothTransitionData', 'scrollSpeedTween': values.get(name);
			case 'fromMods', 'defaultDisplayRating': value(name, true);
			case 'opponentMode', 'coopMode', 'canDadDie', 'canAccessDebugMenus', 'defaultDisplayCombo', 'allowGitaroo', 'useCamZoomMult': value(name, false);
			case 'canDie', 'validScore', 'muteVocalsOnMiss', 'doIconBop': value(name, true);
			case 'scripts': scripts();
			case 'stage': stageView();
			case 'ghostTapping': play.ghostTappingEnabled();
			case 'comboBreaks': !play.ghostTappingEnabled();
			case 'scrollSpeed': play.songSpeed;
			case 'downscroll': ClientPrefs.data.downScroll;
			case 'inst': play.startingSong || FlxG.sound.music == null ? play.inst : FlxG.sound.music;
			case 'strumLine': value(name, holder());
			case 'cameraFocusOffset': focusOffset;
			case 'splashHandler': {showSplash: showSplash, getSplashGroup: function(_:String):Dynamic return null, visible: true};
			case 'curSong': CodenameData.str(chart.meta.name, '').toLowerCase();
			case 'curSongID': CodenameData.str(chart.meta.name, '').toLowerCase().replace(' ', '-');
			case 'maxHealth': play.healthBar != null ? play.healthBar.bounds.max : 2;
			case 'healthBarBG': play.healthBar != null ? play.healthBar.bg : null;
			case 'iconArray': [play.iconP1, play.iconP2];
			case 'misses': play.songMisses;
			case 'accuracy': play.totalPlayed == 0 ? -1.0 : play.ratingPercent;
			case 'accuracyPressedNotes': play.totalPlayed;
			case 'totalAccuracyAmount': play.totalNotesHit;
			case 'ratingNum': play.songHits;
			case 'hits': [for (rating in play.ratingsData) rating.name => rating.hits];
			case 'missesTxt', 'accuracyTxt': label(name);
			case 'camGameZoomLerp', 'camHUDZoomLerp', 'camZoomLerp': value(name, 0.05);
			case 'camGameZoomMult': value(name, 0.015);
			case 'camHUDZoomMult': value(name, 0.03);
			case 'defaultHudZoom', 'defaultZoom', 'camZoomingMult', 'camZoomingStrength', 'camZoomingInterval': value(name, 1.0);
			case 'camZoomingEvery': value(name, 'MEASURE');
			case 'camZoomingOffset', 'camZoomingLastBeat': value(name, 0.0);
			case 'maxCamZoomMult': value(name, 1.35);
			case 'maxCamZoom': value(name, play.defaultCamZoom * CodenameData.num(value('maxCamZoomMult', 1.35), 1.35));
			case 'playCutscenes': value(name, PlayState.isStoryMode);
			case 'curRating': {rating: play.ratingFC, percent: play.ratingPercent, color: 0xFFFFFFFF, maxMisses: 0};
			case 'events': events;
			case 'curCameraTarget': cameraLine;
			case 'introLength': introLength();
			case 'introSprites':
				if (!values.exists(name)) values.set(name, [null, 'game/ready', 'game/set', 'game/go']);
				values.get(name);
			case 'introSounds':
				if (!values.exists(name)) values.set(name, ['intro3', 'intro2', 'intro1', 'introGo']);
				values.get(name);
			case 'minDigitDisplay': value(name, 10);
			case 'noteTypesArray': ([null] : Array<Dynamic>).concat(chart.noteTypes);
			case 'hitWindow': Conductor.safeZoneOffset;
			case 'comboRatings': value(name, []);
			case 'gameOverSong': value(name, 'gameOver');
			case 'lossSFX': value(name, 'gameOverSFX');
			case 'retrySFX': value(name, 'gameOverEnd');
			case 'curMeasure', 'curBeatFloat', 'curStepFloat', 'curMeasureFloat': CodenameConductor.instance.getMember(name);
			case 'songPos': Conductor.songPosition;
			case 'gfSpeed': play.gf == null ? 1 : play.gf.danceEveryNumBeats;
			case 'eventsTween': tweens;
			case 'graphicCache': {cache: function(path:String) CodenamePaths.image(path), cacheGraphic: function(_:Dynamic) {}};
			case 'accFormat': value(name, new flixel.text.FlxText.FlxTextFormat(0xFF888888));

			case 'add': addObject;
			case 'insert': insertObject;
			case 'remove': removeObject;
			case 'lerp': function(from:Float, to:Float, ratio:Float, ?_:Dynamic):Float return CodenameCoolUtil.fpsLerp(from, to, ratio);
			case 'executeEvent': executeEvent;
			case 'importScript', 'addScript': importScript;
			case 'moveCamera': moveCamera;
			case 'doBopZoom': function() {
					lastBop = Math.NaN;
					bop();
				};
			case 'callOnCharacters', 'gameAndCharsCall': function(name:String, ?args:Array<Dynamic>, ?_:String) CodenameScript.dispatchPlain(name, args);
			case 'eventOnCharacters', 'gameAndCharsEvent': function(name:String, ?event:Dynamic, ?_:String):Dynamic
					return CodenameScript.dispatch(name, event == null ? CodenameScript.makeEvent({}) : event);
			case 'getStrumlineCamPos': function(index:Int, ?point:FlxPoint, ?_:Bool, ?_:Bool):Dynamic return camPos(lines[index] == null ? [] : lines[index].characters(), point);
			case 'getCharactersCamPos': function(list:Array<Dynamic>, ?point:FlxPoint, ?_:Bool, ?_:Bool):Dynamic return camPos(list, point);
			case 'startCountdown': play.startCountdown;
			case 'startSong': play.startSong;
			case 'endSong': play.endSong;
			case 'resyncVocals': play.resyncVocals;
			case 'startCutscene': function(?_:String, ?_:Dynamic, ?callback:Void->Void, ?_:Bool, ?_:Bool) if (callback != null) callback() else play.startCountdown();
			case 'countdown': showCountdown;
			case 'resetStrumlinePositions': function(?_:Bool) {
					placeStrums(line(false), play.opponentStrums.members);
					placeStrums(line(true), play.playerStrums.members);
				};
			case 'pauseGame': play.openPauseMenu;
			case 'gameOver': function(?_:Dynamic, ?_:Dynamic, ?_:Dynamic, ?_:Dynamic, ?_:Dynamic) {
					play.health = 0;
					play.doDeathCheck(true);
				};
			case 'nextSong': play.endSong;
			case 'getNoteType': function(id:Int):String return (chart.noteTypes : Array<Dynamic>)[id - 1];
			case 'goodNoteHit': function(_:Dynamic, note:Note) if (note != null) note.mustPress ? play.goodNoteHit(note) : play.opponentNoteHit(note);
			case 'noteMiss': function(_:Dynamic, note:Note, ?direction:Int, ?_:Int) if (note != null) play.noteMiss(note) else play.noteMissPress(direction == null ? 0 : direction);
			case 'deleteNote': function(note:Note) if (note != null) lineOf(note).deleteNote(note);
			case 'updateRating': function() play.RecalculateRating(false);
			case 'displayRating', 'displayCombo', 'displayRatingNumbers', 'updateDiscordPresence', 'loadSong', 'loadWeek': Reflect.makeVarArgs(function(_:Array<Dynamic>):Dynamic return null);
			case 'updateIconPositions': play.updateIconsPosition;
			case 'updateRatingStuff': ratingUpdater != null ? ratingUpdater : function() {};
			case 'ratingManager': null;
			default: native(name);
		}
	}

	function native(name:String):Dynamic
	{
		var own:Dynamic = Reflect.getProperty(play, name);
		if (own != null || Type.getInstanceFields(PlayState).contains(name)) return own;
		return Reflect.getProperty(PlayState, name);
	}

	var ratingUpdater:Dynamic = null;

	override public function setMember(name:String, value:Dynamic):Bool
	{
		switch (name)
		{
			case 'misses': play.songMisses = value;
			case 'accuracy':
				play.ratingPercent = value;
			case 'scrollSpeed': play.songSpeed = value;
			case 'curCameraTarget': cameraLine = CodenameData.whole(value, 0);
			case 'cameraFocusOffset': focusOffset.set(value.x, value.y);
			case 'maxHealth': play.healthBar.setBounds(0, value);
			case 'introLength':
				values.set(name, value);
				if (CodenameData.num(value, 5) <= 0) play.skipCountdown = true; // sin cuenta, la canción empieza enseguida
			case 'gfSpeed': if (play.gf != null) play.gf.danceEveryNumBeats = value;
			case 'bf', 'boyfriend': play.boyfriend = value;
			case 'canDie':
				values.set(name, value);
			case 'validScore':
				values.set(name, value);
				#if FLUX_VSLICE_SCRIPTS if (value == false) play.fluxValidScore = false; #end
			case 'updateIconPositions': play.updateIconsPosition = value == null ? function() {} : function() Reflect.callMethod(null, value, []);
			case 'updateRatingStuff': ratingUpdater = value;
			case 'inCutscene', 'canPause', 'camZooming', 'defaultCamZoom', 'health', 'combo', 'songScore': Reflect.setProperty(play, name, value);
			case 'instance', 'state', 'SONG', 'strumLines', 'playerStrums', 'cpuStrums', 'player', 'cpu', 'stage', 'scripts', 'events', 'downscroll', 'inst':
				// en Psych no se cambian
			default:
				if (MEMBERS.contains(name)) values.set(name, value);
				else if (Type.getInstanceFields(PlayState).contains(name)) Reflect.setProperty(play, name, value);
				else if (Type.getClassFields(PlayState).contains(name)) Reflect.setProperty(PlayState, name, value);
				else values.set(name, value);
		}
		return true;
	}

	function addObject(object:FlxBasic):FlxBasic
		return play.add(layerOf(object));

	function insertObject(position:Int, object:FlxBasic):FlxBasic
		return play.insert(position, layerOf(object));

	function removeObject(object:FlxBasic, ?splice:Bool):FlxBasic
		return play.remove(layerOf(object), splice == true);

	function showSplash(name:String, strum:StrumNote):Void
		if (strum != null && ClientPrefs.data.noteSplashes) play.spawnNoteSplash(strum.x, strum.y, strum.ID, null, strum);

	static function camPos(characters:Array<Dynamic>, point:FlxPoint):Dynamic
	{
		var found:FlxPoint = CodenameLine.pointOf(characters);
		if (point == null) point = new FlxPoint();
		if (found != null) point.set(found.x, found.y);
		return {pos: point, amount: found == null ? 0 : characters.length, put: function() {}};
	}

	/** El `strumLine` viejo de FNF: una línea que no se ve. */
	function holder():FlxObject
	{
		var line:FlxObject = new FlxObject(0, 50, FlxG.width, 10);
		line.scrollFactor.set();
		values.set('strumLine', line);
		return line;
	}

	/** Los textos de Codename que Psych no muestra: el script los puede cambiar sin que pase nada. */
	function label(name:String):FlxText
	{
		if (!values.exists(name))
		{
			var text:FlxText = new CodenameObjects.CodenameText(0, play.healthBar != null ? play.healthBar.y + 30 : 0, 0, '', 16);
			text.cameras = [play.camHUD];
			values.set(name, text);
		}
		return values.get(name);
	}

	/** `scripts`: todos los del mod. */
	function scripts():Dynamic
	{
		return {
			call: function(name:String, ?args:Array<Dynamic>):Dynamic return CodenameScript.callAnywhere(name, args == null ? [] : args),
			event: function(name:String, event:Dynamic):Dynamic return CodenameScript.dispatch(name, event),
			get: CodenameScript.lookup,
			set: CodenameScript.setEverywhere,
			publicVariables: CodenameScript.publicVariables(),
			importScript: importScript,
			add: function(_:Dynamic) {},
			remove: function(script:Dynamic) if (Std.isOfType(script, CodenameScript)) (script : CodenameScript).active = false,
			contains: function(path:String):Bool return CodenameScript.find(path) != null
		};
	}

	/** Los objetos del escenario por su nombre. */
	public function stageSprites():Map<String, FlxSprite>
		return CodenameStage.current != null ? CodenameStage.current.sprites : new Map<String, FlxSprite>();

	/** `stage` */
	function stageView():Dynamic
	{
		if (!values.exists('stage'))
		{
			var sprites:Map<String, FlxSprite> = stageSprites();
			values.set('stage', {
				stageName: PlayState.curStage,
				stageFile: PlayState.curStage,
				stageSprites: sprites,
				characterPoses: spots,
				defaultZoom: stageZoom(),
				startCam: new FlxPoint(),
				extra: new Map<String, Dynamic>(),
				getSprite: function(name:String):FlxSprite return sprites.get(name),
				isCharFlipped: function(name:String, ?fallback:Bool):Bool return spots.exists(name) && spots.get(name).node.flipX != null ? spots.get(name).node.flipX == true : fallback == true,
				applyCharStuff: function(character:Character, name:String, ?at:Float, ?_:Bool) {
					var spot:CodenameSpot = spots.exists(character.curCharacter) ? spots.get(character.curCharacter) : spots.get(name);
					if (spot == null) play.add(character);
					else
					{
						place(character, spot, at == null ? 0 : Std.int(at));
						spot.insert(play, character);
					}
				}
			});
		}
		return values.get('stage');
	}

	/** `importScript('data/scripts/algo')`: carga otro script del mod y lo devuelve (`script.get('variable')`), o null. */
	public function importScript(name:String):Dynamic
	{
		var path:String = CodenameScript.find(CodenamePaths.CodenameAssets.inside(name));
		if (path != null) return CodenameScript.start(path);
		if (!name.contains(CodenameStage.PIXEL)) play.addTextToDebug('importScript: no existe "$name"', FlxColor.YELLOW); // (lo de las flechas pixeladas ya lo hace el motor)
		return null;
	}
}

/** Avisa a `CodenameGame` de lo que PlayState les dice a los escenarios: las pausas, y cuándo terminó de armarse todo. */
private class CodenameWatcher extends BaseStage
{
	var owner:CodenameGame;

	public function new(owner:CodenameGame)
	{
		super();
		this.owner = owner;
	}

	override function createPost()
		owner.ready();

	override function openSubState(SubState:FlxSubState)
	{
		if (game.paused) owner.pauseVoices();
		CodenameScript.dispatch('onSubstateOpen', CodenameScript.makeEvent({substate: SubState}));
	}

	override function closeSubState()
		CodenameScript.dispatch('onSubstateClose', CodenameScript.makeEvent({substate: FlxG.state.subState}));
}
#end
