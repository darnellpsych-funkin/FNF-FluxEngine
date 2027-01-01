package flux.vslice.modules;

#if FLUX_VSLICE_SCRIPTS
import backend.Conductor;
import backend.Mods;
import backend.Paths;
import flixel.FlxBasic;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.group.FlxSpriteGroup;
import flixel.math.FlxPoint;
import flixel.tweens.FlxEase;
import flixel.tweens.FlxTween;
import flux.vslice.api.ScriptEvent;
import flux.vslice.api.VSBaseCharacter;
import flux.vslice.api.VSScripted;
import flux.vslice.api.VSliceApi.VSSongEventData;
import sys.FileSystem;
import objects.Character;
import objects.Note;
import objects.StrumNote;
import states.PlayState;

using StringTools;

/**
 * Objetos "puente" que imitan partes de PlayState de V-Slice usando el
 * PlayState de Psych. Los módulos .hxc los reciben al pedir
 * `state.playerStrumline`, `state.currentStage`, `state.vocals`, etc.
 */

/**
 * Strumline de V-Slice (las flechas de un jugador).
 *
 * En V-Slice es un grupo: mover `strumline.x` o cambiar su alpha mueve o cambia las flechas. En Psych las flechas están
 * sueltas, así que acá se hace con todas a la vez. Las posiciones son las de V-Slice: su fila empieza 44 px a la izquierda
 * y 26 más arriba que la primera flecha de Psych (x = 48 o 688, y = 24, o 544 con downscroll).
 */
@:keep
class VSStrumline
{
	public static inline var KEY_COUNT:Int = 4;
	public static inline var STRUMLINE_SIZE:Int = 104;
	public static inline var NOTE_SPACING:Int = 112;
	public static var DIRECTIONS(default, null):Array<Int> = [0, 1, 2, 3];

	static inline var PAD_X:Float = 44;
	static inline var PAD_Y:Float = 26;
	static inline var HEIGHT:Float = 152;

	public var game(default, null):PlayState;

	/** true = flechas del jugador, false = del oponente (no cambia). */
	public var playerSide(default, null):Bool;

	/** Como en V-Slice: si lo controla el jugador. El botplay lo pone en false mientras juega. */
	public var isPlayer:Bool;

	public var inArrowControlSchemeMode:Bool = false;
	public var noteVibrations(default, null):VSNoteVibrations = new VSNoteVibrations();

	/** En Psych los "holds" son notas normales (isSustainNote), así que aquí no hay nada. */
	public var holdNotes(default, null):VSEmptyGroup = new VSEmptyGroup();

	public var noteHoldCovers(default, null):VSEmptyGroup = new VSEmptyGroup();
	public var showNotesplash:Bool = true;
	public var customPositionData:Bool = false;
	public var useCustomRenderDistance:Bool = false;
	public var customRenderDistanceMs:Float = 0;
	public var zIndex:Int = 0;
	public var active:Bool = true;
	public var exists:Bool = true;

	var heldKeys:Array<Bool> = [false, false, false, false];

	public function new(game:PlayState, playerSide:Bool)
	{
		this.game = game;
		this.playerSide = playerSide;
		this.isPlayer = playerSide;
	}

	/** Las flechas (receptores) de Psych. */
	public var strumlineNotes(get, never):FlxTypedGroup<StrumNote>;

	function get_strumlineNotes():FlxTypedGroup<StrumNote>
		return playerSide ? game.playerStrums : game.opponentStrums;

	/** Notas de este lado que están en pantalla. */
	public var notes(get, never):VSNoteList;

	function get_notes():VSNoteList
		return new VSNoteList(getNotesOnScreen());

	// ----- Posición -----

	public var x(get, set):Float;

	function get_x():Float
	{
		var strum:StrumNote = strumAt(0);
		return strum != null ? strum.x - PAD_X : (playerSide ? FlxG.width / 2 : 0) + 48;
	}

	function set_x(value:Float):Float
	{
		shift(value - x, 0);
		return value;
	}

	public var y(get, set):Float;

	function get_y():Float
	{
		var strum:StrumNote = strumAt(0);
		return strum != null ? strum.y - PAD_Y : (ClientPrefs.data.downScroll ? FlxG.height - HEIGHT - 24 : 24);
	}

	function set_y(value:Float):Float
	{
		shift(0, value - y);
		return value;
	}

	function shift(dx:Float, dy:Float):Void
		forEachStrum(function(strum:StrumNote) {
			strum.x += dx;
			strum.y += dy;
		});

	function forEachStrum(fn:StrumNote->Void):Void
	{
		var group = strumlineNotes;
		if (group != null)
			for (strum in group.members)
				if (strum != null)
					fn(strum);
	}

	public function setPosition(x:Float = 0, y:Float = 0):Void
	{
		this.x = x;
		this.y = y;
	}

	public var width(get, never):Float;

	function get_width():Float
	{
		var group = strumlineNotes;
		var count:Int = group != null ? group.length : 0;
		if (count == 0)
			return KEY_COUNT * NOTE_SPACING + PAD_X * 2;
		return group.members[count - 1].x - group.members[0].x + Note.swagWidth + PAD_X * 2;
	}

	public var height(get, never):Float;

	function get_height():Float
		return HEIGHT;

	/** Para qué lado bajan las notas de esta fila. */
	public var isDownscroll(get, set):Bool;

	function get_isDownscroll():Bool
	{
		var strum:StrumNote = strumAt(0);
		return strum != null ? strum.downScroll : ClientPrefs.data.downScroll;
	}

	function set_isDownscroll(value:Bool):Bool
	{
		forEachStrum(strum -> strum.downScroll = value);
		// el dibujo de las notas largas se da vuelta
		forEachNote(note -> if (note.isSustainNote) note.flipY = value);
		return value;
	}

	// ----- Velocidad de las notas (cada fila la suya) -----

	public var scrollSpeed(get, set):Float;

	function get_scrollSpeed():Float
		return FluxVSliceScroll.get(game, playerSide);

	function set_scrollSpeed(value:Float):Float
	{
		FluxVSliceScroll.set(game, playerSide, value);
		return value;
	}

	public function resetScrollSpeed(?newScrollSpeed:Float):Void
		scrollSpeed = newScrollSpeed != null ? newScrollSpeed : game.songSpeed;

	/** Las notas de este lado: las que están en pantalla y las que faltan. */
	function forEachNote(fn:Note->Void):Void
	{
		if (game == null)
			return;
		if (game.notes != null)
			for (note in game.notes.members)
				if (note != null && note.mustPress == playerSide)
					fn(note);
		for (note in game.unspawnNotes)
			if (note != null && note.mustPress == playerSide)
				fn(note);
	}

	public var visible(get, set):Bool;

	function get_visible():Bool
	{
		var strum:StrumNote = strumAt(0);
		return strum != null ? strum.visible : false;
	}

	function set_visible(value:Bool):Bool
	{
		var group = strumlineNotes;
		if (group != null)
			for (strum in group.members)
				if (strum != null)
					strum.visible = value;
		return value;
	}

	public var alpha(get, set):Float;

	function get_alpha():Float
	{
		var strum:StrumNote = strumAt(0);
		return strum != null ? strum.alpha : 1;
	}

	function set_alpha(value:Float):Float
	{
		var group = strumlineNotes;
		if (group != null)
			for (strum in group.members)
				if (strum != null)
					strum.alpha = value;
		return value;
	}

	/** La entrada de las flechas de V-Slice: bajan un poco mientras aparecen. */
	public function fadeInArrows():Void
	{
		var index:Int = 0;
		forEachStrum(strum -> fadeInArrow(index++, strum));
	}

	public function fadeInArrow(index:Int, arrow:StrumNote):Void
	{
		if (arrow == null)
			return;
		var target:Float = playerSide ? 1 : (!ClientPrefs.data.opponentStrums ? 0 : (ClientPrefs.data.middleScroll ? 0.35 : 1));
		arrow.y -= 10;
		arrow.alpha = 0;
		FlxTween.tween(arrow, {y: arrow.y + 10, alpha: target}, 1, {ease: FlxEase.circOut, startDelay: 0.5 + 0.2 * index});
	}

	public function fadeOutArrows():Void
		forEachStrum(strum -> FlxTween.tween(strum, {alpha: 0}, 0.5, {ease: FlxEase.expoIn}));

	public function fadeOutArrow(index:Int, arrow:StrumNote):Void
		if (arrow != null)
			FlxTween.tween(arrow, {alpha: 0}, 0.5, {ease: FlxEase.expoIn});

	/** La cámara de las flechas y las notas de este lado. */
	public var cameras(get, set):Array<flixel.FlxCamera>;

	function get_cameras():Array<flixel.FlxCamera>
	{
		var strum:StrumNote = strumAt(0);
		return strum != null ? strum.cameras : [game.camHUD];
	}

	function set_cameras(value:Array<flixel.FlxCamera>):Array<flixel.FlxCamera>
	{
		forEachStrum(strum -> strum.cameras = value);
		forEachNote(note -> note.cameras = value);
		return value;
	}

	public function getByIndex(index:Int):StrumNote
		return strumAt(index);

	public function getByDirection(direction:Int):StrumNote
		return strumAt(direction);

	/** Si apretar sin nota no cuesta nada ahora: cuando no hay notas cerca (o con Ghost Tapping). */
	public function mayGhostTap():Bool
		return ClientPrefs.data.ghostTapping || getNotesMayHit().length == 0;

	/** Saca una nota sin contarla. */
	public function killNote(note:Dynamic):Void
		if (game != null && Std.isOfType(note, Note))
			@:privateAccess game.invalidateNote(note);

	public function refresh():Void {}

	public function handleSkippedNotes():Void {}

	public function vwooshNotes():Void {}

	public function vwooshInNotes():Void {}

	/**
	 * Notas que se pueden pegar ahora. Como el botplay de Psych, no incluye las
	 * que hay que ignorar (ignoreNote, notas de daño) ni las bloqueadas.
	 * Incluye las partes de los sustains (en Psych cada parte es una nota).
	 */
	public function getNotesMayHit():Array<Note>
	{
		var result:Array<Note> = [];
		if (game == null || game.notes == null)
			return result;
		for (note in game.notes.members)
			if (note != null && note.alive && note.mustPress == playerSide && note.canBeHit && !note.wasGoodHit && !note.tooLate && !note.blockHit
				&& !note.ignoreNote && !note.hitCausesMiss)
				result.push(note);
		return result;
	}

	public function getNotesOnScreen():Array<Note>
	{
		var result:Array<Note> = [];
		if (game == null || game.notes == null)
			return result;
		for (note in game.notes.members)
			if (note != null && note.alive && note.mustPress == playerSide)
				result.push(note);
		return result;
	}

	/** Pega la nota con la lógica de Psych (puntaje, vida, animaciones, splash). */
	public function hitNote(note:Dynamic, removeNote:Bool = true):Void
	{
		if (game == null || !Std.isOfType(note, Note))
			return;
		var psychNote:Note = cast note;
		if (psychNote.wasGoodHit)
			return;

		if (!playerSide)
		{
			// las notas del oponente las procesa el PlayState de Psych solo
			psychNote.wasGoodHit = true;
			return;
		}

		FluxVSliceModules.moduleNoteHit = psychNote;
		try
		{
			game.goodNoteHit(psychNote);
		}
		catch (e:Dynamic)
		{
			FluxVSliceModules.moduleNoteHit = null;
			throw e;
		}
		FluxVSliceModules.moduleNoteHit = null;

		// el receptor vuelve solo a "static", como con el botplay de Psych
		var strum:StrumNote = strumAt(psychNote.noteData);
		if (strum != null && !heldKeys[flux.keys.FluxKeys.dir4(psychNote.noteData)])
			strum.resetAnim = Conductor.stepCrochet * 1.25 / 1000 / game.playbackRate;
	}

	public function pressKey(dir:Int):Void
		heldKeys[dir % 4] = true;

	public function releaseKey(dir:Int):Void
	{
		heldKeys[dir % 4] = false;
		var strum:StrumNote = strumAt(dir);
		if (strum != null && strum.resetAnim <= 0)
			strum.resetAnim = Conductor.stepCrochet * 1.25 / 1000 / game.playbackRate;
	}

	public function isKeyHeld(dir:Int):Bool
		return heldKeys[dir % 4] == true;

	public function playStatic(dir:Int):Void
	{
		var strum:StrumNote = strumAt(dir);
		if (strum != null)
		{
			strum.playAnim('static');
			strum.resetAnim = 0;
		}
	}

	public function playPress(dir:Int):Void
	{
		var strum:StrumNote = strumAt(dir);
		if (strum != null)
			strum.playAnim('pressed');
	}

	public function playConfirm(dir:Int):Void
	{
		var strum:StrumNote = strumAt(dir);
		if (strum != null)
			strum.playAnim('confirm', true);
	}

	/** Psych ya hace el splash al pegar un "sick"; aquí no se repite. */
	public function playNoteSplash(?dir:Int):Void {}

	public function playNoteHoldCover(?holdNote:Dynamic):Void {}

	public function strumAt(dir:Int):StrumNote
	{
		var group = strumlineNotes;
		if (group == null || dir < 0)
			return null;
		return group.members[dir % 4];
	}

	public function toString():String
		return 'Strumline(${playerSide ? 'player' : 'opponent'})';
}

/**
 * healthBarBG de V-Slice: el marco de la barra de vida, aparte de la barra. En Psych va adentro de la barra: moverlo
 * mueve todo; esconderlo o cambiarle el color es solo del marco.
 */
@:keep
class VSHealthBarBG
{
	var bar:objects.Bar;

	/** El dibujo del marco (lo que no está acá se le pide a él). */
	public var sprite(get, never):FlxSprite;

	function get_sprite():FlxSprite
		return bar.bg;

	public function new(bar:objects.Bar)
		this.bar = bar;

	public var x(get, set):Float;

	function get_x():Float
		return bar.x;

	function set_x(value:Float):Float
		return bar.x = value;

	public var y(get, set):Float;

	function get_y():Float
		return bar.y;

	function set_y(value:Float):Float
		return bar.y = value;

	public function setPosition(x:Float = 0, y:Float = 0):Void
		bar.setPosition(x, y);

	public function screenCenter(axes:flixel.util.FlxAxes = XY):VSHealthBarBG
	{
		bar.screenCenter(axes);
		return this;
	}
}

/** PlayState.noteStyle de V-Slice: en Flux la skin la pone FluxVSliceNoteStyle; acá solo lo que los scripts preguntan. */
@:keep
class VSNoteStyleInfo
{
	public var id(default, null):String;

	public function new(id:String)
		this.id = id;

	/** El estilo de la canción de ahora. */
	public static function ofSong():VSNoteStyleInfo
	{
		#if FLUX_VSLICE
		if (flux.vslice.FluxVSliceNoteStyle.current != null)
			return new VSNoteStyleInfo(flux.vslice.FluxVSliceNoteStyle.current.id);
		#end
		return new VSNoteStyleInfo(PlayState.isPixelStage ? 'pixel' : 'funkin');
	}

	public function getName():String
		return id;

	public function getStrumlineOffsets():Array<Float>
		return [0, 0];

	public function getStrumlineScale():Float
		return 1;

	public function isNotePixel():Bool
		return PlayState.isPixelStage;
}

/** noteVibrations de V-Slice (vibración en celulares): aquí no hace nada. */
@:keep
class VSNoteVibrations
{
	public var enabled:Bool = false;

	public function new() {}

	public function tryNoteVibration():Void {}
}

/** Grupo vacío (para strumline.holdNotes). */
@:keep
class VSEmptyGroup
{
	public var members(default, null):Array<Dynamic> = [];
	public var length(get, never):Int;

	public function new() {}

	function get_length():Int
		return 0;

	public function forEach(fn:Dynamic->Void, recursive:Bool = false):Void {}

	public function forEachAlive(fn:Dynamic->Void, recursive:Bool = false):Void {}
}

/** Lista de notas con la forma de un grupo de Flixel (members, forEachAlive...). */
@:keep
class VSNoteList
{
	public var members(default, null):Array<Note>;
	public var length(get, never):Int;

	public function new(members:Array<Note>)
		this.members = members;

	function get_length():Int
		return members.length;

	public function forEach(fn:Note->Void, recursive:Bool = false):Void
		for (note in members.copy())
			fn(note);

	public function forEachAlive(fn:Note->Void, recursive:Bool = false):Void
		for (note in members.copy())
			if (note != null && note.alive)
				fn(note);
}

/** Datos de una nota con la forma de SongNoteData de V-Slice. */
@:keep
class VSNoteData
{
	static var DIRECTION_NAMES:Array<String> = ['left', 'down', 'up', 'right'];

	public var note(default, null):Note;

	public function new(note:Note)
		this.note = note;

	public var time(get, set):Float;

	function get_time():Float
		return note.strumTime;

	function set_time(value:Float):Float
		return note.strumTime = value;

	/** Columna como en V-Slice: 0-3 jugador, 4-7 oponente. */
	public var data(get, never):Int;

	function get_data():Int
		return flux.keys.FluxKeys.dir4(note.noteData) + (note.mustPress ? 0 : 4); // con multi-keys: la dirección del carril

	public var length(get, set):Float;

	function get_length():Float
		return note.sustainLength;

	function set_length(value:Float):Float
		return note.sustainLength = value;

	public var kind(get, set):String;

	function get_kind():String
		return note.noteType;

	function set_kind(value:String):String
		return note.noteType = value;

	public function getDirection(strumlineSize:Int = 4):Int
		return strumlineSize == 4 ? flux.keys.FluxKeys.dir4(note.noteData) : note.noteData % strumlineSize;

	public function getDirectionName(strumlineSize:Int = 4):String
		return DIRECTION_NAMES[flux.keys.FluxKeys.dir4(note.noteData)];

	public function getMustHitNote(strumlineSize:Int = 4):Bool
		return note.mustPress;

	public function getStrumlineIndex(strumlineSize:Int = 4):Int
		return note.mustPress ? 0 : 1;

	public function isHoldNote():Bool
		return note.sustainLength > 0;

	public function toString():String
		return 'SongNoteData(${note.strumTime}ms, dir ${note.noteData}, ${note.mustPress ? 'player' : 'opponent'})';
}

/**
 * Stage de V-Slice. PlayState.currentStage es el escenario con el que empezó la
 * canción (sus personajes son los de Psych). StageRegistry.fetchEntry(id) arma
 * otro escenario de V-Slice (data/stages/<id>.json) para cambiarlo a mitad de la
 * canción, como hace V-Slice:
 *
 *   PlayState.instance.remove(PlayState.instance.currentStage);
 *   PlayState.instance.currentStage = StageRegistry.instance.fetchEntry('otro');
 *   PlayState.instance.currentStage.buildStage();
 *   PlayState.instance.add(PlayState.instance.currentStage);
 *   PlayState.instance.currentStage.addCharacter(bf, CharacterType.BF);
 *
 * Los escenarios con script (`class X extends Stage` en un .hxc) son una clase que
 * extiende esta (FluxScriptedStage): el script cambia buildStage(), addCharacter(),
 * onUpdate(), onBeatHit()... y llama a las originales con `super`.
 */
@:keep
class VSStage extends VSScripted
{
	/** El nombre de V-Slice del escenario de la canción ("mainStage", no "stage"). */
	public static function currentId():String
	{
		var name:String = PlayState.curStage;
		var info:Dynamic = VSSong.vsliceInfo();
		if (info != null && info.stage != null && PlayState.SONG != null && PlayState.SONG.stage == name)
			return Std.string(info.stage);
		return flux.vslice.FluxVSliceStage.vsliceName(name);
	}

	public var id(default, null):String;

	/** El PlayState actual. */
	public var game(get, never):PlayState;

	inline function get_game():PlayState
		return PlayState.instance;

	#if FLUX_VSLICE
	/** Los props y el JSON de V-Slice (null si es un escenario de Psych). */
	public var vslice(get, never):flux.vslice.FluxVSliceStage;

	var _vslice:flux.vslice.FluxVSliceStage = null;

	function get_vslice():flux.vslice.FluxVSliceStage
	{
		// el escenario de la canción: el de V-Slice que armó el PlayState
		if (_vslice == null && initial && game != null && isCurrent())
			_vslice = game.vsliceStage;
		return _vslice;
	}
	#end

	/** true: el escenario con el que empezó la canción (sus personajes son bf, dad y gf de Psych). */
	public var initial(default, null):Bool = false;

	/** Personajes que se agregaron con addCharacter (rol -> personaje). */
	var roles:Map<String, Character> = new Map<String, Character>();

	public var alive(default, null):Bool = true;
	public var exists:Bool = true;
	public var active:Bool = true;

	/** Personajes que agregaron los scripts con addCharacter(..., OTHER), por id. */
	public var extraCharacters(default, null):Map<String, Character> = new Map<String, Character>();

	public function new(id:String, ?params:Dynamic)
	{
		super();
		this.id = id;
		#if FLUX_VSLICE
		if (id != null && !creatingInitial)
			_vslice = flux.vslice.FluxVSliceStage.fromId(id);
		#end
		_camZoom = #if FLUX_VSLICE vslice != null ? vslice.cameraZoom : #end 1.0;
	}

	/** Se está creando el escenario de la canción (sus props ya los cargó el PlayState). */
	static var creatingInitial:Bool = false;

	/** El escenario con el que empezó la canción (con su script, si algún mod trae uno para él). */
	public static function forGame(game:PlayState):VSStage
	{
		var id:String = currentId();
		creatingInitial = true;
		var stage:VSStage = FluxVSliceModules.createStage(id);
		if (stage == null && id != PlayState.curStage)
			stage = FluxVSliceModules.createStage(PlayState.curStage);
		if (stage == null)
			stage = new VSStage(id);
		creatingInitial = false;

		stage.id = id;
		stage.initial = true;
		#if FLUX_VSLICE
		stage._vslice = game != null ? game.vsliceStage : null;
		#end
		stage._camZoom = game != null ? game.defaultCamZoom : 1.0;
		return stage;
	}

	/** Stage.onCreate de V-Slice: arma el escenario (el script puede cambiar buildStage). */
	override public function onCreate(event:ScriptEvent):Void
	{
		unsuper();
		buildStage();
		refresh();
	}

	/** Si es el PlayState.currentStage ahora. */
	public function isCurrent():Bool
		return game != null && VSliceAdapter.currentStageOf(game) == this;

	/** El JSON de V-Slice (data/stages/<id>.json); en uno de Psych, lo básico. */
	public var _data(get, never):Dynamic;

	function get__data():Dynamic
	{
		#if FLUX_VSLICE
		if (vslice != null)
			return vslice.data;
		#end
		return {name: id, directory: 'shared', cameraZoom: camZoom, props: [], characters: {}};
	}

	public var stageName(get, never):String;

	function get_stageName():String
	{
		var data:Dynamic = _data;
		return (data != null && data.name != null) ? Std.string(data.name) : id;
	}

	// ----- personajes -----

	static var ROLE_NAMES:Array<String> = ['bf', 'dad', 'gf'];

	function gameRole(role:String):Character
	{
		if (game == null)
			return null;
		return switch (role)
		{
			case 'bf': game.boyfriend;
			case 'dad': game.dad;
			default: game.gf;
		}
	}

	/** El personaje de ese rol (bf, dad o gf) en este escenario. */
	function roleCharacter(role:String):Character
	{
		if (initial || roles.exists(role))
			return isCurrent() ? gameRole(role) : roles.get(role);
		return null;
	}

	public function getBoyfriend(?pop:Bool):Character
		return popped(roleCharacter('bf'), pop);

	public function getPlayer(?pop:Bool):Character
		return getBoyfriend(pop);

	public function getGirlfriend(?pop:Bool):Character
		return popped(roleCharacter('gf'), pop);

	public function getDad(?pop:Bool):Character
		return popped(roleCharacter('dad'), pop);

	public function getOpponent(?pop:Bool):Character
		return getDad(pop);

	/** getBoyfriend(true) de V-Slice: lo saca del escenario. */
	function popped(character:Character, pop:Null<Bool>):Character
	{
		if (pop == true && character != null)
			remove(character, true);
		return character;
	}

	public function getCharacter(id:String):Character
	{
		if (id == null)
			return null;
		switch (id)
		{
			case 'bf' | 'boyfriend' | 'player':
				return roleCharacter('bf');
			case 'gf' | 'girlfriend':
				return roleCharacter('gf');
			case 'dad' | 'opponent':
				return roleCharacter('dad');
		}
		if (extraCharacters.exists(id))
			return extraCharacters.get(id);
		for (role in ROLE_NAMES)
		{
			var character:Character = roleCharacter(role);
			if (character != null && character.curCharacter == id)
				return character;
		}
		var lower:String = id.toLowerCase();
		for (character in extraCharacters)
			if (character != null && character.curCharacter.toLowerCase() == lower)
				return character;
		return null;
	}

	/** Donde van parados los personajes según el escenario (el centro de abajo). */
	public function getBoyfriendPosition():FlxPoint
		return rolePosition('bf');

	public function getGirlfriendPosition():FlxPoint
		return rolePosition('gf');

	public function getDadPosition():FlxPoint
		return rolePosition('dad');

	function rolePosition(role:String):FlxPoint
	{
		#if FLUX_VSLICE
		if (vslice != null)
		{
			var position:Array<Float> = vslice.rolePosition(role);
			return new FlxPoint(position[0], position[1]);
		}
		#end
		// escenario de Psych: la esquina de su grupo (BF_X, BF_Y...)
		if (game != null)
			return switch (role)
			{
				case 'bf': new FlxPoint(game.BF_X, game.BF_Y);
				case 'dad': new FlxPoint(game.DAD_X, game.DAD_Y);
				default: new FlxPoint(game.GF_X, game.GF_Y);
			}
		return new FlxPoint();
	}

	/**
	 * Stage.addCharacter de V-Slice. Con BF, DAD o GF el personaje pasa a ser el de
	 * Psych (canta las notas, la cámara lo sigue, cambia el ícono) en el lugar del
	 * escenario. Con OTHER (o nada) queda como un personaje más que baila con la canción.
	 */
	public function addCharacter(character:Character, ?type:Dynamic):Void
	{
		if (character == null || game == null)
			return;
		var role:String = roleOf(type);
		if (placing && role != null)
		{
			#if FLUX_VSLICE
			if (vslice != null)
			{
				vslice.placeCharacter(character, role);
				placed = true;
			}
			#end
			VSliceAdapter.setCharacterRole(character, role);
			return;
		}
		if (role == null)
		{
			extraCharacters.set(character.curCharacter, character);
			VSliceAdapter.setCharacterRole(character, 'other');
			if (!game.members.contains(character))
				game.add(character);
			#if FLUX_VSLICE
			// para que refresh() lo ordene por zIndex junto con el escenario
			if (vslice != null)
				vslice.addExtra(character);
			if (flux.vslice.FluxVSliceStage.current != null)
				flux.vslice.FluxVSliceStage.current.setZIndex(character, VSliceAdapter.getZIndex(character));
			#end
			character.dance();
			FluxVSliceModules.characterAdded(character);
			return;
		}

		roles.set(role, character);
		if (!isCurrent() && !initial)
			return; // se agrega al juego cuando el escenario pase a ser el actual

		placeInGame(character, role);
	}

	/** El PlayState está poniendo a este personaje en el escenario (al empezar o al precargar uno). */
	var placing:Bool = false;

	/** Si `addCharacter` ya lo puso en su lugar (false: lo pone Psych). */
	var placed:Bool = false;

	/**
	 * Lo llama el PlayState por cada personaje que crea: pasa por addCharacter, que el script puede
	 * cambiar (para ponerle un shader, moverlo...). Devuelve false si el lugar lo tiene que poner Psych.
	 */
	public function placeFromGame(character:Character, role:String):Bool
	{
		placing = true;
		placed = false;
		try
		{
			addCharacter(character, role);
		}
		catch (e:Dynamic)
		{
			placing = false;
			throw e;
		}
		placing = false;
		return placed;
	}

	/** Pone al personaje como bf, dad o gf de Psych en este escenario. */
	function placeInGame(character:Character, role:String):Void
	{
		var game:PlayState = this.game;

		// el lado del jugador mira hacia el otro lado
		var player:Bool = role == 'bf';
		if (character.isPlayer != player)
		{
			character.isPlayer = player;
			character.flipX = !character.flipX;
			#if FLUX_VSLICE
			if (character.vsliceData != null)
				character.setVSliceHealthColor(player);
			#end
		}
		if (!character.alive)
			character.revive();

		var group:FlxSpriteGroup = switch (role)
		{
			case 'bf': game.boyfriendGroup;
			case 'dad': game.dadGroup;
			default: game.gfGroup;
		}
		if (group != null)
		{
			// el anterior de ese lugar, si se destruyó, se saca del grupo
			var previous:Character = gameRole(role);
			if (previous != null && previous != character && previous.frames == null)
			{
				group.remove(previous, true);
				var map:Map<String, Character> = role == 'bf' ? game.boyfriendMap : (role == 'dad' ? game.dadMap : game.gfMap);
				if (map != null && map.get(previous.curCharacter) == previous)
					map.remove(previous.curCharacter);
			}
			if (!group.members.contains(character))
				group.add(character);
		}

		// el lugar del escenario para ese personaje (como en V-Slice)
		#if FLUX_VSLICE
		if (vslice != null)
			vslice.placeCharacter(character, role);
		else
		#end
		@:privateAccess game.startCharacterPos(character, role == 'dad');

		switch (role)
		{
			case 'bf':
				game.boyfriend = character;
				game.boyfriendMap.set(character.curCharacter, character);
				if (game.iconP1 != null)
					game.iconP1.changeIcon(character.healthIcon);
				game.setOnScripts('boyfriendName', character.curCharacter);
			case 'dad':
				game.dad = character;
				game.dadMap.set(character.curCharacter, character);
				if (game.iconP2 != null)
					game.iconP2.changeIcon(character.healthIcon);
				game.setOnScripts('dadName', character.curCharacter);
			default:
				game.gf = character;
				game.gfMap.set(character.curCharacter, character);
				game.setOnScripts('gfName', character.curCharacter);
		}
		VSliceAdapter.setCharacterRole(character, role);
		game.reloadHealthBarColors();
		character.dance();
		FluxVSliceModules.characterAdded(character);
	}

	static function roleOf(type:Dynamic):String
	{
		if (type == null)
			return null;
		return switch (Std.string(type).toLowerCase())
		{
			case 'bf' | 'boyfriend' | 'player': 'bf';
			case 'dad' | 'opponent': 'dad';
			case 'gf' | 'girlfriend' | 'spectator': 'gf';
			default: null;
		}
	}

	/** Los personajes agregados bailan en los beats, como bf, dad y gf en Psych. */
	public function beatHit(beat:Int):Void
	{
		for (character in extraCharacters)
		{
			if (character == null || !character.exists || !character.alive || character.stunned || character.selfAnimated)
				continue;
			var anim:String = character.getAnimationName();
			if (anim != null && anim.startsWith('sing'))
				continue;
			if (character.danceEveryNumBeats <= 0 || beat % character.danceEveryNumBeats == 0)
				character.dance();
		}
	}

	// ----- props -----

	/** Los props que agregaron los scripts con addProp / addBopper. */
	public var addedProps(default, null):Map<String, Dynamic> = new Map<String, Dynamic>();

	/** Los que bailan con la canción (addBopper). */
	public var boppers(default, null):Array<Dynamic> = [];

	public function addProp(prop:FlxBasic, ?name:String):Void
	{
		unsuper();
		if (prop == null)
			return;
		if (name != null)
		{
			addedProps.set(name, prop);
			if (Std.isOfType(prop, flux.vslice.VSliceProp))
				(cast prop : flux.vslice.VSliceProp).name = name;
		}
		add(prop);
	}

	public function addBopper(bopper:FlxBasic, ?name:String):Void
	{
		unsuper();
		if (bopper == null)
			return;
		if (!boppers.contains(bopper))
			boppers.push(bopper);
		addProp(bopper, name);
	}

	/** Los boppers de los scripts bailan en su paso (los del JSON los mueve FluxVSliceStage). */
	public function stepBoppers(step:Int):Void
	{
		for (bopper in boppers)
			if (Std.isOfType(bopper, flux.vslice.VSliceProp) && (bopper : flux.vslice.VSliceProp).exists)
				(bopper : flux.vslice.VSliceProp).stepHit(step);
	}

	/** Todos los props con nombre (los del JSON y los de los scripts). */
	public var namedProps(get, never):Map<String, Dynamic>;

	function get_namedProps():Map<String, Dynamic>
	{
		var all:Map<String, Dynamic> = new Map<String, Dynamic>();
		if (vslice != null)
			for (name => prop in vslice.namedProps)
				all.set(name, prop);
		for (name => prop in addedProps)
			all.set(name, prop);
		return all;
	}

	/** Props con nombre del escenario; si no hay, las variables del PlayState (las de Lua/HScript) o las del escenario de Psych. */
	public function getNamedProp(name:String):Dynamic
	{
		if (name == null)
			return null;
		if (addedProps.exists(name))
			return addedProps.get(name);
		#if FLUX_VSLICE
		if (vslice != null)
		{
			var prop:Dynamic = vslice.getNamedProp(name);
			if (prop != null)
				return prop;
		}
		#end
		if (game == null)
			return null;
		if (game.variables.exists(name))
			return game.variables.get(name);
		// los escenarios de Psych guardan sus props en variables con (casi) los mismos nombres
		if (initial && vslice == null)
			for (stage in game.stages)
			{
				var prop:Dynamic = stage != null ? Reflect.field(stage, name) : null;
				if (prop != null && Std.isOfType(prop, FlxBasic))
					return prop;
			}
		return null;
	}

	/** Las variables del escenario: las del script o, en uno de Psych, las de su clase (phillyStreets: rainShaderStartIntensity...). */
	public function scriptVariable(name:String):Dynamic
	{
		if (scriptInterp != null)
			return VSScriptAccess.get(this, name);
		var owner:Dynamic = psychStageWith(name);
		return owner != null ? Reflect.getProperty(owner, name) : Reflect.getProperty(this, name);
	}

	public function setScriptVariable(name:String, value:Dynamic):Dynamic
	{
		if (scriptInterp != null)
			return VSScriptAccess.set(this, name, value);
		var owner:Dynamic = psychStageWith(name);
		if (owner != null)
			Reflect.setProperty(owner, name, value);
		return value;
	}

	function psychStageWith(name:String):Dynamic
	{
		if (game != null && initial && vslice == null)
			for (stage in game.stages)
				if (stage != null && Type.getInstanceFields(Type.getClass(stage)).contains(name))
					return stage;
		return null;
	}

	/** Agrega algo al escenario: se ordena por zIndex con los props (refresh) y se va con el escenario. */
	public function add(object:FlxBasic):FlxBasic
	{
		if (object == null)
			return null;
		#if FLUX_VSLICE
		if (vslice != null)
		{
			vslice.addExtra(object);
			if (!vslice.attached && game != null && !game.members.contains(object) && isCurrent())
				game.add(object);
			return object;
		}
		#end
		if (game != null)
			game.add(object);
		return object;
	}

	public function remove(object:FlxBasic, splice:Bool = false):FlxBasic
	{
		if (object == null || game == null)
			return object;
		for (id => character in extraCharacters)
			if (character == object)
				extraCharacters.remove(id);
		for (role => character in roles)
			if (character == object)
				roles.remove(role);
		for (name => prop in addedProps)
			if (prop == object)
				addedProps.remove(name);
		boppers.remove(object);
		#if FLUX_VSLICE
		if (vslice != null)
			vslice.removeExtra(object);
		#end
		if (game.members.contains(object))
			game.remove(object, splice);
		else
			for (group in [game.boyfriendGroup, game.dadGroup, game.gfGroup])
				if (group != null && group.members.contains(cast object))
					group.remove(cast object, splice);
		return object;
	}

	/** Lo que hay en el escenario, en el orden en que se dibuja: los props y los personajes (sin el HUD ni las notas). */
	public var members(get, never):Array<Dynamic>;

	function get_members():Array<Dynamic>
	{
		var list:Array<Dynamic> = [];
		if (game == null)
			return list;
		for (member in game.members)
		{
			if (member == null)
				continue;
			if (member == game.gfGroup || member == game.dadGroup || member == game.boyfriendGroup)
			{
				for (character in (cast member : FlxSpriteGroup).members)
					if (character != null)
						list.push(character);
			}
			else if (Std.isOfType(member, flixel.FlxSprite) && !VSliceAdapter.isHud(game, member))
				list.push(member);
		}
		return list;
	}

	public var length(get, never):Int;

	function get_length():Int
		return members.length;

	public function forEach(fn:Dynamic->Void, recurse:Bool = false):Void
		for (member in members)
			fn(member);

	public function forEachAlive(fn:Dynamic->Void, recurse:Bool = false):Void
		for (member in members)
			if (member != null && member.exists && member.alive)
				fn(member);

	public function forEachExists(fn:Dynamic->Void, recurse:Bool = false):Void
		for (member in members)
			if (member != null && member.exists)
				fn(member);

	public function forEachOfType(type:Dynamic, fn:Dynamic->Void, recurse:Bool = false):Void
		for (member in members)
			if (member != null && Std.isOfType(member, type))
				fn(member);

	/** Agrega algo en un lugar de la lista (el orden final lo da el zIndex, con refresh). */
	public function insert(position:Int, object:FlxBasic):FlxBasic
		return add(object);

	/** Stage.setShader de V-Slice: el mismo shader para todo el escenario. */
	public function setShader(shader:Dynamic):Void
	{
		unsuper();
		for (member in members)
			(member : flixel.FlxSprite).shader = shader;
	}

	/** Pausar y seguir las animaciones de todo el escenario. */
	public function pause():Void
	{
		for (member in members)
			if (member != null && (member : flixel.FlxSprite).animation != null)
				(member : flixel.FlxSprite).animation.pause();
	}

	public function resume():Void
	{
		for (member in members)
			if (member != null && (member : flixel.FlxSprite).animation != null)
				(member : flixel.FlxSprite).animation.resume();
	}

	public var alpha(get, set):Float;

	var _alpha:Float = 1.0;

	function get_alpha():Float
		return _alpha;

	/** Como un grupo de Flixel: la transparencia de cada cosa se multiplica. */
	function set_alpha(value:Float):Float
	{
		value = value < 0 ? 0 : (value > 1 ? 1 : value);
		var factor:Float = _alpha > 0 ? value / _alpha : 0;
		for (member in members)
		{
			var sprite:flixel.FlxSprite = member;
			sprite.alpha = _alpha > 0 ? sprite.alpha * factor : value;
		}
		return _alpha = value;
	}

	public var color(default, set):Int = 0xFFFFFFFF;

	function set_color(value:Int):Int
	{
		for (member in members)
			(member : flixel.FlxSprite).color = value;
		return color = value;
	}

	public function refresh():Void
	{
		#if FLUX_VSLICE
		if (vslice != null && vslice.attached)
		{
			vslice.refresh();
			return;
		}
		#end
		if (game != null)
			VSliceAdapter.sortByZIndex(game);
	}

	/** Zoom de cámara del escenario (PlayState.resetCameraZoom lo usa). */
	public var camZoom(get, set):Float;

	var _camZoom:Float = 1.0;

	function get_camZoom():Float
		return (isCurrent() && game != null && initial) ? game.defaultCamZoom : _camZoom;

	function set_camZoom(value:Float):Float
	{
		_camZoom = value;
		if (isCurrent() && game != null)
			game.defaultCamZoom = value;
		return value;
	}

	// ----- armar, quitar y reiniciar -----

	/** Stage.buildStage de V-Slice: crea los props (se ven al agregar el escenario al PlayState). */
	public function buildStage():Void
	{
		#if FLUX_VSLICE
		if (vslice != null)
			vslice.buildProps();
		#end
	}

	/** Stage.resetStage de V-Slice: los personajes y los props con nombre vuelven a su lugar. */
	public function resetStage():Void
	{
		#if FLUX_VSLICE
		if (vslice != null)
			vslice.resetProps();
		#end
		for (role in ROLE_NAMES)
		{
			var character:Character = roleCharacter(role);
			if (character == null)
				continue;
			#if FLUX_VSLICE
			if (vslice != null)
				vslice.placeCharacter(character, role);
			#end
			character.dance();
		}
	}

	/** El PlayState pasa a usar este escenario (PlayState.currentStage = esto). */
	public function makeCurrent(game:PlayState):Void
	{
		if (game == null)
			return;
		#if FLUX_VSLICE
		if (vslice != null)
			vslice.applyTo(game, false);
		else
		#end
		PlayState.curStage = id;
		// los personajes que se agregaron antes de que fuera el actual
		for (role in ROLE_NAMES)
			if (roles.exists(role) && roles.get(role) != gameRole(role))
				placeInGame(roles.get(role), role);
	}

	/** PlayState.add(currentStage): los props y los personajes entran al juego. */
	public function attachTo(game:PlayState, index:Int):Void
	{
		if (game == null)
			return;
		#if FLUX_VSLICE
		if (vslice != null)
			vslice.attach(game, index);
		#end
	}

	/** PlayState.remove(currentStage): los props salen del juego. Devuelve dónde estaban. */
	public function detachFrom(game:PlayState):Int
	{
		// guarda sus personajes (V-Slice los guarda en el escenario)
		if (initial)
			for (role in ROLE_NAMES)
				if (!roles.exists(role) && gameRole(role) != null)
					roles.set(role, gameRole(role));
		#if FLUX_VSLICE
		if (vslice != null)
			return vslice.detach();
		#end
		return -1;
	}

	/** Stage.kill de V-Slice: el escenario y sus personajes dejan de verse. */
	public function kill():Void
	{
		alive = false;
		exists = false;
		#if FLUX_VSLICE
		if (vslice != null)
			vslice.killProps();
		#end
		for (role in ROLE_NAMES)
		{
			var character:Character = roles.exists(role) ? roles.get(role) : (initial ? gameRole(role) : null);
			if (character != null)
				character.kill();
		}
		for (character in extraCharacters)
			if (character != null)
				character.kill();
	}

	public function revive():Void
	{
		alive = true;
		exists = true;
		#if FLUX_VSLICE
		if (vslice != null)
			vslice.reviveProps();
		#end
	}

	public function destroy():Void
	{
		kill();
		if (game != null)
			detachFrom(game);
	}

	public var visible(get, set):Bool;

	var _visible:Bool = true;

	function get_visible():Bool
		return _visible;

	function set_visible(value:Bool):Bool
	{
		_visible = value;
		#if FLUX_VSLICE
		if (vslice != null)
			for (prop in vslice.props)
				prop.visible = value;
		#end
		return value;
	}

	/** Los personajes del escenario (bf, dad, gf y los que agregaron los scripts, por id). */
	public var characters(get, never):Map<String, Character>;

	function get_characters():Map<String, Character>
	{
		var all:Map<String, Character> = new Map<String, Character>();
		for (role in ROLE_NAMES)
		{
			var character:Character = roleCharacter(role);
			if (character != null)
				all.set(role, character);
		}
		for (id => character in extraCharacters)
			all.set(id, character);
		return all;
	}

	/** Le manda el evento a los personajes con script: primero dad, después bf y gf (como V-Slice). */
	public function dispatchToCharacters(event:ScriptEvent):Void
	{
		for (role in ['dad', 'bf', 'gf'])
		{
			dispatchToCharacter(role, event);
			if (!event.shouldPropagate)
				return;
		}
		for (character in extraCharacters)
		{
			if (character != null && character.selfAnimated && character.exists)
				FluxVSliceModules.dispatchTo(character, event);
			if (!event.shouldPropagate)
				return;
		}
	}

	public function dispatchToCharacter(id:String, event:ScriptEvent):Void
	{
		var character:Character = getCharacter(id);
		if (character != null && character.selfAnimated && character.frames != null)
			FluxVSliceModules.dispatchTo(character, event);
	}

	public function fetchAssetPaths():Array<String>
		return [];

	public function toString():String
		return 'Stage($id)';
}

/** StageRegistry de V-Slice: los escenarios de data/stages/ (de los mods y del juego). */
@:keep
class VSStageRegistry
{
	public static var instance(get, never):VSStageRegistry;

	static var _instance:VSStageRegistry;

	static function get_instance():VSStageRegistry
	{
		if (_instance == null)
			_instance = new VSStageRegistry();
		return _instance;
	}

	public function new() {}

	/** Un escenario nuevo (sin armar). Null si no hay uno de V-Slice con ese id. */
	public function fetchEntry(id:String):VSStage
	{
		var stage:VSStage = FluxVSliceModules.createStage(id); // con su script, si tiene
		if (stage == null)
			stage = new VSStage(id);
		#if FLUX_VSLICE
		if (stage.vslice == null)
		{
			trace('[V-Slice] StageRegistry: no hay un escenario de V-Slice "$id" (data/stages/$id.json)');
			return null;
		}
		#end
		return stage;
	}

	public function hasEntry(id:String):Bool
		return readData(id) != null;

	public function listEntryIds():Array<String>
		return VSDataFiles.listIds('data/stages/');

	public function fetchEntryVersion(id:String):String
	{
		var data:Dynamic = readData(id);
		return (data != null && data.version != null) ? Std.string(data.version) : '1.0.0';
	}

	public function parseEntryData(id:String):Dynamic
		return readData(id);

	public function parseEntryDataWithMigration(id:String, ?version:Dynamic):Dynamic
		return readData(id);

	public function parseEntryDataRaw(contents:String, ?fileName:String):Dynamic
	{
		try
		{
			return haxe.Json.parse(contents);
		}
		catch (e:Dynamic)
		{
			return null;
		}
	}

	public function loadEntries():Void {}

	function readData(id:String):Dynamic
	{
		#if FLUX_VSLICE
		return FluxVSliceModules.withModFallback(() -> flux.vslice.FluxVSliceStage.readData(id));
		#else
		return null;
		#end
	}
}

/** Busca archivos .json de una carpeta de datos (data/stages/, data/songs/...) en los mods y el juego. */
@:keep
class VSDataFiles
{
	public static function listIds(sub:String):Array<String>
	{
		var ids:Array<String> = [];
		var folders:Array<String> = [];
		for (dir in Mods.directoriesWithFile(Paths.getSharedPath(), sub))
			folders.push(dir);
		#if MODS_ALLOWED
		for (mod in FluxVSliceModules.enabledMods)
			for (id in flux.vslice.FluxVSliceLayout.listIds(Paths.mods('$mod/'), sub))
				if (!ids.contains(id))
					ids.push(id);
		#end
		for (dir in folders)
		{
			if (!FileSystem.exists(dir) || !FileSystem.isDirectory(dir))
				continue;
			for (file in FileSystem.readDirectory(dir))
			{
				if (!file.toLowerCase().endsWith('.json'))
					continue;
				var id:String = file.substr(0, file.length - 5);
				if (!ids.contains(id))
					ids.push(id);
			}
		}
		return ids;
	}
}

/** Voces de V-Slice (playerVolume / opponentVolume) sobre las dos pistas de Psych. */
@:keep
class VSVoices
{
	var game:PlayState;

	public function new(game:PlayState)
		this.game = game;

	public var playerVolume(get, set):Float;

	function get_playerVolume():Float
		return game.vocals != null ? game.vocals.volume : 0;

	public function set_playerVolume(value:Float):Float
	{
		if (game.vocals != null)
			game.vocals.volume = value;
		return value;
	}

	public var opponentVolume(get, set):Float;

	function get_opponentVolume():Float
		return game.opponentVocals != null ? game.opponentVocals.volume : 0;

	public function set_opponentVolume(value:Float):Float
	{
		if (game.opponentVocals != null)
			game.opponentVocals.volume = value;
		return value;
	}

	public var volume(get, set):Float;

	function get_volume():Float
		return playerVolume;

	function set_volume(value:Float):Float
	{
		playerVolume = value;
		opponentVolume = value;
		return value;
	}

	public var time(get, set):Float;

	function get_time():Float
		return game.vocals != null ? game.vocals.time : 0;

	function set_time(value:Float):Float
	{
		if (game.vocals != null)
			game.vocals.time = value;
		if (game.opponentVocals != null)
			game.opponentVocals.time = value;
		return value;
	}

	/** La pista de voces del jugador (en Psych hay una por lado). */
	public function getPlayerVoice(index:Int = 0):flixel.sound.FlxSound
		return index == 0 ? game.vocals : null;

	public function getOpponentVoice(index:Int = 0):flixel.sound.FlxSound
		return index == 0 ? game.opponentVocals : null;

	public function getPlayerVoiceLength():Float
		return game.vocals != null ? game.vocals.length : 0;

	public function getOpponentVoiceLength():Float
		return game.opponentVocals != null ? game.opponentVocals.length : 0;

	public var muted(get, set):Bool;

	function get_muted():Bool
		return game.vocals != null && game.vocals.volume == 0;

	function set_muted(value:Bool):Bool
	{
		volume = value ? 0 : 1;
		return value;
	}

	public function play():Void
	{
		if (game.vocals != null)
			game.vocals.play();
		if (game.opponentVocals != null)
			game.opponentVocals.play();
	}

	public function pause():Void
	{
		if (game.vocals != null)
			game.vocals.pause();
		if (game.opponentVocals != null)
			game.opponentVocals.pause();
	}

	public function resume():Void
	{
		if (game.vocals != null)
			game.vocals.resume();
		if (game.opponentVocals != null)
			game.opponentVocals.resume();
	}

	public function stop():Void
	{
		if (game.vocals != null)
			game.vocals.stop();
		if (game.opponentVocals != null)
			game.opponentVocals.stop();
	}
}

/**
 * Song de V-Slice (PlayState.currentSong). validScore = false hace que no se
 * guarde el puntaje. Los datos vienen del chart de V-Slice (o del de Psych).
 *
 * Las canciones con script (`class X extends Song` en un .hxc) son una clase que
 * extiende esta (FluxScriptedSong). Como en V-Slice, el objeto es el mismo entre
 * una partida y otra: `onSongRetry` avisa que se reinició y `onDestroy` que se salió.
 */
@:keep
class VSSong extends VSScripted
{
	public var id(default, null):String;

	public function new(id:String, ?params:Dynamic)
	{
		super();
		this.id = id;
	}

	/** La canción que se está jugando (con su script, si algún mod trae uno para ella). */
	public static function forGame(game:PlayState):VSSong
	{
		var info:Dynamic = vsliceInfo();
		var id:String = (info != null && info.id != null) ? Std.string(info.id) : (PlayState.SONG != null ? Paths.formatToSongPath(PlayState.SONG.song) : '');
		var song:VSSong = FluxVSliceModules.songFor(id);
		if (song == null)
			song = new VSSong(id);
		song._current = null;
		song._difficulties = null;
		return song;
	}

	/** Lo que guardó FluxVSlice del chart de V-Slice (null si la canción es de Psych). */
	public static function vsliceInfo():Dynamic
	{
		#if FLUX_VSLICE
		return flux.vslice.FluxVSlice.info(PlayState.SONG);
		#else
		return null;
		#end
	}

	var game(get, never):PlayState;

	inline function get_game():PlayState
		return PlayState.instance;

	public var validScore(get, set):Bool;

	function get_validScore():Bool
		return game != null ? game.fluxValidScore : true;

	function set_validScore(value:Bool):Bool
	{
		if (game != null)
			game.fluxValidScore = value;
		return value;
	}

	public var songName(get, never):String;

	function get_songName():String
	{
		var info:Dynamic = vsliceInfo();
		if (info != null && info.songName != null)
			return Std.string(info.songName);
		return PlayState.SONG != null ? PlayState.SONG.song : id;
	}

	public var songArtist(get, never):String;

	function get_songArtist():String
	{
		var info:Dynamic = vsliceInfo();
		return (info != null && info.artist != null) ? Std.string(info.artist) : 'Unknown';
	}

	public var charter(get, never):String;

	function get_charter():String
	{
		var info:Dynamic = vsliceInfo();
		return (info != null && info.charter != null) ? Std.string(info.charter) : 'Unknown';
	}

	public var variation(get, never):String;

	function get_variation():String
	{
		var info:Dynamic = vsliceInfo();
		return (info != null && info.variation != null) ? Std.string(info.variation) : 'default';
	}

	/**
	 * Las dificultades por variación: difficulties.get(variación).get(dificultad).
	 * Flux solo tiene cargada la que se está jugando, así que se devuelve esa
	 * aunque el script pida otro nombre (ej. "Normal" en vez de "normal").
	 */
	public var difficulties(get, never):VSLenientMap;

	var _difficulties:VSLenientMap;
	var _current:VSSongDifficulty;

	function get_difficulties():VSLenientMap
	{
		if (_difficulties == null)
		{
			var current:VSSongDifficulty = getDifficulty();
			var byDifficulty:VSLenientMap = new VSLenientMap();
			byDifficulty.set(current.difficulty, current);
			_difficulties = new VSLenientMap();
			_difficulties.set(current.variation, byDifficulty);
		}
		return _difficulties;
	}

	/** La dificultad que se está jugando (Flux solo tiene cargada esa). */
	public function getDifficulty(?diffId:String, ?variation:String, ?variations:Array<String>):VSSongDifficulty
	{
		if (_current == null)
			_current = new VSSongDifficulty(this);
		return _current;
	}

	public function hasDifficulty(diffId:String, ?variation:String, ?variations:Array<String>):Bool
		return listDifficulties().contains(diffId);

	public function listDifficulties(?variation:String, ?variations:Array<String>, ?showLocked:Bool, ?showHidden:Bool):Array<String>
	{
		var info:Dynamic = vsliceInfo();
		if (info != null && Std.isOfType(info.difficulties, Array))
			return [for (d in (info.difficulties : Array<Dynamic>)) Std.string(d)];
		return [getDifficulty().difficulty];
	}

	public function listVariations():Array<String>
		return [variation];

	public function getFirstValidVariation(?diffId:String, ?possibleVariations:Array<String>):String
		return variation;

	public function toString():String
		return 'Song($id)';
}

/** SongRegistry de V-Slice: `SongRegistry.instance.fetchEntry('bopeebo')`. */
@:keep
class VSSongRegistry
{
	public static var instance(get, never):VSSongRegistry;

	static var _instance:VSSongRegistry;

	static function get_instance():VSSongRegistry
	{
		if (_instance == null)
			_instance = new VSSongRegistry();
		return _instance;
	}

	public function new() {}

	/** La canción con ese id (la de su script, si tiene). Null si no hay ningún chart de V-Slice con ese id. */
	public function fetchEntry(id:String, ?params:Dynamic):VSSong
	{
		var song:VSSong = FluxVSliceModules.songFor(id);
		if (song != null)
			return song;
		return hasEntry(id) ? new VSSong(id) : null;
	}

	public function hasEntry(id:String):Bool
		return id != null && FluxVSliceModules.withModFallback(function():Dynamic return flux.vslice.FluxVSlice.findDataFile(id, 'metadata', '')) != null;

	public function listEntryIds():Array<String>
		return [];
}

/**
 * Un Map de texto -> valor que, si no tiene la clave pedida y tiene un solo valor,
 * devuelve ese (para currentSong.difficulties de V-Slice).
 */
@:keep
class VSLenientMap implements haxe.Constraints.IMap<String, Dynamic>
{
	var map:Map<String, Dynamic> = new Map<String, Dynamic>();

	public function new() {}

	public function get(key:String):Dynamic
	{
		if (map.exists(key))
			return map.get(key);
		var only:Dynamic = null;
		var count:Int = 0;
		for (value in map)
		{
			only = value;
			count++;
		}
		return count == 1 ? only : null;
	}

	public function set(key:String, value:Dynamic):Void
		map.set(key, value);

	public function exists(key:String):Bool
		return map.exists(key);

	public function remove(key:String):Bool
		return map.remove(key);

	public function keys():Iterator<String>
		return map.keys();

	public function iterator():Iterator<Dynamic>
		return map.iterator();

	public function keyValueIterator():KeyValueIterator<String, Dynamic>
		return map.keyValueIterator();

	public function copy():haxe.Constraints.IMap<String, Dynamic>
	{
		var result:VSLenientMap = new VSLenientMap();
		for (key => value in map)
			result.set(key, value);
		return result;
	}

	public function toString():String
		return map.toString();

	public function clear():Void
		map.clear();
}

/** SongDifficulty de V-Slice (PlayState.currentChart): los datos del chart que se está jugando. */
@:keep
class VSSongDifficulty
{
	public var song(default, null):VSSong;
	public var difficulty(default, null):String;
	public var variation(default, null):String;
	public var songName(default, null):String;
	public var songArtist(default, null):String;
	public var charter(default, null):String;
	public var album(default, null):String;
	public var stage(default, null):String;
	public var noteStyle(default, null):String;
	public var generatedBy(default, null):String;
	public var looped(default, null):Bool = false;

	/** {player, girlfriend, opponent, instrumental, altInstrumentals, playerVocals, opponentVocals} */
	public var characters(default, null):Dynamic;

	public var scrollSpeed(default, null):Float;
	public var timeChanges(default, null):Array<Dynamic>;

	public function new(song:VSSong)
	{
		this.song = song;
		var swag = PlayState.SONG;
		var info:Dynamic = VSSong.vsliceInfo();
		difficulty = (info != null && info.difficulty != null) ? Std.string(info.difficulty) : Paths.formatToSongPath(backend.Difficulty.getString());
		variation = song.variation;
		songName = song.songName;
		songArtist = song.songArtist;
		charter = song.charter;
		album = (info != null && info.album != null) ? Std.string(info.album) : null;
		stage = swag != null ? swag.stage : null;
		noteStyle = (info != null && info.noteStyle != null) ? Std.string(info.noteStyle) : 'funkin';
		generatedBy = (info != null && info.generatedBy != null) ? Std.string(info.generatedBy) : 'Psych Engine';
		scrollSpeed = swag != null ? swag.speed : 1.0;

		var player:String = swag != null ? swag.player1 : 'bf';
		var opponent:String = swag != null ? swag.player2 : 'dad';
		var girlfriend:String = swag != null ? swag.gfVersion : 'gf';
		characters = {
			player: player,
			girlfriend: girlfriend,
			opponent: opponent,
			instrumental: (info != null && info.instrumental != null) ? Std.string(info.instrumental) : '',
			altInstrumentals: [],
			playerVocals: (info != null && info.playerVocals != null) ? info.playerVocals : [player],
			opponentVocals: (info != null && info.opponentVocals != null) ? info.opponentVocals : [opponent]
		};

		if (info != null && Std.isOfType(info.timeChanges, Array))
			timeChanges = info.timeChanges;
		else
			timeChanges = [{t: 0, bpm: swag != null ? swag.bpm : 100}];
	}

	public function getStartingBPM():Float
	{
		if (timeChanges != null && timeChanges.length > 0 && timeChanges[0].bpm != null)
			return timeChanges[0].bpm;
		return PlayState.SONG != null ? PlayState.SONG.bpm : 100;
	}

	public function getScrollSpeed():Float
		return scrollSpeed;

	/** Los eventos del chart (los mismos que PlayState.songEvents). */
	public var events(get, never):Array<VSSongEventData>;

	function get_events():Array<VSSongEventData>
	{
		var game:PlayState = PlayState.instance;
		var list:Dynamic = game != null ? VSliceAdapter.getField(game, 'songEvents') : null;
		return Std.isOfType(list, Array) ? list : [];
	}

	public function getEvents():Array<VSSongEventData>
		return events;

	/** Las notas del chart (como SongNoteData). */
	public var notes(get, never):Array<Dynamic>;

	function get_notes():Array<Dynamic>
	{
		var game:PlayState = PlayState.instance;
		if (game == null)
			return [];
		return [for (note in game.unspawnNotes) if (note != null && !note.isSustainNote) new VSNoteData(note)];
	}

	public function getNotes(?variation:String):Array<Dynamic>
		return notes;

	public function toString():String
		return 'SongDifficulty(${song.id} $variation $difficulty)';
}
/**
 * PlayState.comboPopUps de V-Slice (displayRating / displayCombo). No hace nada:
 * Psych ya muestra el rating y el combo cuando se pega la nota.
 */
@:keep
class VSPopUpStuff
{
	public function new() {}

	public function displayRating(?rating:String):Void {}

	public function displayCombo(?combo:Int):Void {}
}
#end
