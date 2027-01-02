package flux.codename;

#if FLUX_CODENAME_SCRIPTS
import flixel.math.FlxPoint;
import flux.codename.CodenameObjects.CodenameSprite;
import flux.codename.CodenameView.CodenameSignal;
import flux.keys.FluxKeys;
import flux.keys.FluxKeysData;
import objects.Character;
import objects.Note;

/**
 * Flux Engine: una `StrumLine` de Codename Engine: las flechas de un lado, sus notas y quienes cantan.
 *
 * En Codename cada una puede tener varios personajes, y puede haber más de dos. Psych tiene las flechas del jugador y las del
 * oponente, y tres personajes: los demás se ponen acá en el escenario, y las notas de las otras (la de GF y las de más) se cantan
 * sin mostrarse, o con sus propias flechas si el chart las muestra (ver `CodenameLane`).
 */
@:access(states.PlayState)
class CodenameLine extends CodenameView
{
	/** Su lugar en el chart. */
	public var index(default, null):Int;

	/** Quién es su primer personaje en Psych (`bf`, `dad` o `gf`), o null si es una de más. */
	public var role(default, null):String;

	/** Lo que dice el chart. */
	public var data(default, null):Dynamic;

	public var onHit(default, null):CodenameSignal = new CodenameSignal();
	public var onMiss(default, null):CodenameSignal = new CodenameSignal();

	/** `Alt Animation Toggle`: se canta con las animaciones `-alt`. */
	public var animSuffix:String = '';

	/** Sus flechas, si es una de más y el chart las muestra. */
	public var lane(default, null):CodenameLane;

	/** Si tiene menos teclas que la partida: en qué columna va cada una de las suyas. null si tiene las mismas. */
	public var columns(default, null):Array<Int>;

	var game:CodenameGame;
	var play:PlayState;

	/** Quienes cantan. Los scripts pueden cambiar la lista. */
	var list:Array<Dynamic> = [];
	var lastMain:Character = null;

	/** Las notas que se cantan sin mostrarse, en orden. */
	var silent:Array<CodenameSilentNote> = [];
	var nextSilent:Int = 0;
	var hidden:Array<Dynamic> = null;
	var extra:Map<String, Dynamic> = [];

	public function new(game:CodenameGame, index:Int, role:String, data:Dynamic)
	{
		super();
		this.game = game;
		this.play = game.play;
		this.index = index;
		this.data = data;
		// GF puede no estar (si el escenario la esconde)
		this.role = role == 'gf' && play.gf == null ? null : role;
		if (hasStrums()) columns = CodenameCharts.columnsOf(CodenameCharts.keysOf(data), FluxKeys.current);
	}

	/** Pone en el escenario a los personajes que Psych no pone, y junta las notas que no se muestran. */
	public function build():Void
	{
		characters();
		var names:Array<Dynamic> = Std.isOfType(data.characters, Array) ? data.characters : [];
		for (i in 0...names.length)
			if (names[i] != null && (i > 0 || role == null)) list.push(game.addCharacter(this, i, Std.string(names[i])));
		if (role == 'bf' || role == 'dad' || !Std.isOfType(data.notes, Array)) return;

		var types:Array<Dynamic> = game.chart.noteTypes;
		for (note in (data.notes : Array<Dynamic>))
		{
			if (note == null) continue;
			var type:Int = CodenameData.whole(note.type, 0);
			var kind:String = type > 0 && type <= types.length ? CodenameData.str(types[type - 1], null) : null;
			var direction:Int = CodenameData.whole(note.id, 0);
			var time:Float = CodenameData.num(note.time, 0);
			var length:Float = CodenameData.num(note.sLen, 0);
			silent.push({
				time: time,
				direction: direction,
				length: length,
				type: kind,
				view: {
					strumTime: time, sustainLength: length, strumID: direction, noteData: direction, noteType: kind, noteTypeID: type,
					strumLine: this, isSustainNote: false, mustPress: false, animSuffix: null, extra: new Map<String, Dynamic>()
				}
			});
		}
		haxe.ds.ArraySort.sort(silent, (a, b) -> a.time < b.time ? -1 : (a.time > b.time ? 1 : 0));
		if (data.visible != false && role == null) lane = CodenameLane.make(game, this);
	}

	//
	// Los personajes
	//

	/** El personaje de Psych que canta de este lado. */
	public function main():Character
	{
		return switch (role)
		{
			case 'bf': play.boyfriend;
			case 'dad': play.dad;
			case 'gf': play.gf;
			default: null;
		}
	}

	public function characters():Array<Dynamic>
	{
		var character:Character = main();
		if (character != lastMain)
		{
			// lo cambiaron por otro
			var at:Int = lastMain == null ? -1 : list.indexOf(lastMain);
			if (at >= 0) list.splice(at, 1);
			if (character != null)
			{
				list.insert(at < 0 ? 0 : at, character);
				game.placeMain(this, character);
			}
			lastMain = character;
		}
		return list;
	}

	function setCharacters(value:Dynamic):Void
	{
		var names:Array<Dynamic> = Std.isOfType(value, Array) ? value : [];
		// el primero pasa a ser el que canta de ese lado
		if (role != null && names.length > 0 && names[0] != main() && Std.isOfType(names[0], Character)) game.setMember(role == 'bf' ? 'boyfriend' : role, names[0]);
		lastMain = main();
		list = names;
	}

	/** Dónde va la cámara para mirarla: al medio de los personajes que se ven. null si no hay ninguno. */
	public function cameraPoint():FlxPoint
		return pointOf(characters());

	public static function pointOf(characters:Array<Dynamic>):FlxPoint
	{
		var result:FlxPoint = new FlxPoint();
		var amount:Int = 0;
		for (item in characters)
		{
			var character:Character = Std.isOfType(item, Character) ? item : null;
			if (character == null || !character.visible || !character.exists || character.alpha <= 0) continue;
			var point:FlxPoint = CodenameSinger.of(character).cameraPoint();
			result.x += point.x;
			result.y += point.y;
			amount++;
		}
		return amount == 0 ? null : result.set(result.x / amount, result.y / amount);
	}

	/** Cantan una nota. */
	public function sing(singers:Array<Dynamic>, direction:Int, suffix:String, context:String, ?force:Null<Bool>):Void
	{
		if (singers == null) return;
		for (item in singers)
			if (Std.isOfType(item, Character)) CodenameSinger.of(item).playSingAnim(direction, suffix, context, force);
	}

	/** `Alt Animation Toggle`. */
	public function toggleAlt(sing:Bool, idle:Bool):Void
	{
		animSuffix = sing ? '-alt' : '';
		for (item in characters())
			if (Std.isOfType(item, Character)) (item : Character).idleSuffix = idle ? '-alt' : '';
	}

	//
	// Las teclas
	//

	/** El número de una flecha en su `strumLine` (el `strumID` de Codename), desde la columna que usa en Psych. */
	public function idOf(column:Int):Int
	{
		var id:Int = columns == null ? column : columns.indexOf(column);
		return id < 0 ? column : id;
	}

	public function columnOf(id:Int):Int
		return columns == null || id < 0 || id >= columns.length ? id : columns[id];

	/** Qué dirección se canta (0 a 3) con una de sus flechas, si el script no pide otra. */
	public function directionOf(id:Int):Int
	{
		var keys:Int = CodenameCharts.keysOf(data);
		if (keys == 4 || id < 0) return id;
		var layout:Array<Int> = FluxKeysData.layout(keys);
		var direction:Int = id < layout.length ? layout[id] : id % 4;
		return direction == FluxKeysData.CENTER ? FluxKeysData.UP : direction;
	}

	/** Sus flechas, en el orden de sus teclas: sin las columnas que no usa. */
	public function members():Array<Dynamic>
	{
		var all:Array<Dynamic> = strums();
		if (columns == null) return all;
		return [for (column in columns) if (all[column] != null) all[column]];
	}

	/** Esconde las columnas que no usa, y junta las que quedan. */
	public function hideUnused():Void
	{
		if (columns == null) return;
		var all:Array<Dynamic> = strums();
		for (i in 0...all.length)
			if (!columns.contains(i)) all[i].visible = false;
		if (ClientPrefs.data.middleScroll) return;
		var center:Float = PlayState.STRUM_X + 50 + Note.swagWidth * 2 + (role == 'bf' ? FlxG.width / 2 : 0);
		var shown:Array<Dynamic> = members();
		for (i in 0...shown.length) shown[i].x = center + (i - shown.length / 2) * FluxKeys.laneWidth;
	}

	//
	// Las notas
	//

	/** En cada cuadro: canta las notas que no se muestran. */
	public function update(elapsed:Float):Void
	{
		characters();
		if (lane != null) lane.update(elapsed);
		if (hasStrums() || lane != null) aim();
		if (notesHidden && (hasStrums() || lane != null))
			for (note in shownNotes()) note.visible = false;
		if (lane != null) return;
		while (nextSilent < silent.length && silent[nextSilent].time <= Conductor.songPosition)
		{
			var note:CodenameSilentNote = silent[nextSilent++];
			// (si se saltó una parte de la canción, las de esa parte no)
			if (Conductor.songPosition - note.time < 500) CodenameNoteEvents.silentHit(play, this, note);
		}
		// las largas siguen cantando
		for (i in 1...4)
		{
			var last:CodenameSilentNote = silent[nextSilent - i];
			if (last == null) break;
			if (last.sung && Conductor.songPosition < last.time + last.length)
				for (item in characters())
				{
					if (!Std.isOfType(item, Character)) continue;
					var singer:CodenameSinger = CodenameSinger.of(item);
					if (singer.context == 'SING') singer.lastHit = Conductor.songPosition;
				}
		}
	}

	/**
	 * En Codename las notas vienen desde donde apunta la flecha (`angle`), salvo que el script diga otra cosa (`noteAngle`). En Psych
	 * eso es `direction`, y las notas largas no giran: se acomodan acá.
	 */
	function aim():Void
	{
		var turned:Bool = false;
		for (strum in strums())
		{
			var own:Dynamic = game.extrasOf(strum).get('noteAngle');
			if ((own != null ? own : strum.angle) != 0) turned = true;
		}
		if (!turned && !aimed) return;
		aimed = turned;
		var down:Bool = ClientPrefs.data.downScroll;
		for (strum in strums())
		{
			var own:Dynamic = game.extrasOf(strum).get('noteAngle');
			var angle:Float = own != null ? own : strum.angle;
			strum.direction = 90 + (down ? -angle : angle);
		}
		for (note in shownNotes())
		{
			var strum:Dynamic = strums()[note.noteData];
			if (strum == null || !note.copyX || !note.copyY) continue;
			if (!note.isSustainNote)
			{
				if (note.copyAngle) note.angle = strum.angle + note.offsetAngle;
				continue;
			}
			// cada pedazo gira sobre su medio: se lo lleva a la línea por la que viene
			var angle:Float = strum.direction - 90;
			note.angle = angle;
			var radians:Float = strum.direction * Math.PI / 180;
			var half:Float = note.height / 2 * (down ? -1 : 1);
			note.x += Math.cos(radians) * half;
			note.y += (Math.sin(radians) - 1) * half;
		}
	}

	var aimed:Bool = false;

	/** En Codename, si la `strumLine` no se ve, sus notas tampoco. */
	function showNotes(visible:Bool):Void
	{
		notesHidden = !visible;
		if (visible && hasStrums())
			for (note in shownNotes()) note.visible = true;
	}

	var notesHidden:Bool = false;

	/** Si es la de las flechas del jugador o del oponente. */
	inline function hasStrums():Bool
		return role == 'bf' || role == 'dad';

	/**
	 * Las flechas, por su columna. Las de una que no las muestra son cuatro imágenes que no se ven, para los scripts que las recorren todas.
	 */
	public function strums():Array<Dynamic>
	{
		if (hasStrums()) return cast (role == 'bf' ? play.playerStrums : play.opponentStrums).members;
		if (lane != null) return cast lane.strums.members;
		if (hidden == null)
		{
			hidden = [for (i in 0...4) new CodenameSprite()];
			for (i in 0...4)
			{
				hidden[i].ID = i;
				hidden[i].visible = false;
			}
		}
		return hidden;
	}

	/** Las notas en pantalla (las que Codename recorre con `notes.forEach`). */
	public function shownNotes():Array<Dynamic>
	{
		if (lane != null) return [for (note in lane.notes.members) if (note != null && note.alive) (note : Dynamic)];
		if (!hasStrums()) return [for (i in nextSilent...silent.length) if (silent[i].time < Conductor.songPosition + 1500) silent[i].view];
		var player:Bool = role == 'bf';
		return [for (note in play.notes.members) if (note != null && note.alive && note.mustPress == player) (note : Dynamic)];
	}

	/** Todas las que faltan, de la última a la primera (como las ordena Codename). */
	public function allNotes():Array<Dynamic>
	{
		// los scripts las recorren una por una: la lista se arma una vez por cuadro
		if (notesFrame == FlxG.game.ticks) return notesList;
		notesFrame = FlxG.game.ticks;
		var result:Array<Dynamic> = null;
		if (lane != null) result = shownNotes().concat(cast lane.waiting());
		else if (!hasStrums()) result = [for (i in nextSilent...silent.length) silent[i].view];
		else
		{
			var player:Bool = role == 'bf';
			result = shownNotes();
			for (note in play.unspawnNotes)
				if (note != null && note.mustPress == player) result.push(note);
		}
		haxe.ds.ArraySort.sort(result, (a, b) -> {
			var before:Float = (b.strumTime : Float) - (a.strumTime : Float);
			return before < 0 ? -1 : (before > 0 ? 1 : 0);
		});
		return notesList = result;
	}

	var notesFrame:Float = -1;
	var notesList:Array<Dynamic> = [];

	public function deleteNote(note:Dynamic):Void
	{
		if (!Std.isOfType(note, Note)) return;
		if (lane != null) lane.delete(note);
		else play.invalidateNote(note);
	}

	//
	// Para los scripts
	//

	/** `for (strum in strumLine)` */
	@:keep
	public function iterator():Iterator<Dynamic>
		return members().iterator();

	function forEach(a:Dynamic, ?b:Dynamic):Void
	{
		var work:Dynamic = Reflect.isFunction(a) ? a : b;
		if (work == null) return;
		for (strum in members().copy())
			if (strum != null) Reflect.callMethod(null, work, [strum]);
	}

	override public function getMember(name:String):Dynamic
	{
		return switch (name)
		{
			case 'members': members();
			case 'iterator': iterator;
			case 'length': members().length;
			case 'forEach', 'forEachAlive', 'forEachExists': forEach;
			case 'characters': characters();
			case 'notes': new CodenameNoteList(this);
			case 'onHit': onHit;
			case 'onMiss': onMiss;
			case 'cpu': role != 'bf' || play.cpuControlled;
			case 'opponentSide': role != 'bf';
			case 'visible': members().length == 0 || members()[0].visible;
			case 'x': members().length == 0 ? 0 : members()[0].x;
			case 'y': members().length == 0 ? 0 : members()[0].y;
			case 'alpha': members().length == 0 ? 1 : members()[0].alpha;
			case 'startingPos': game.strumStart(this);
			case 'strumScale': 1.0;
			case 'cameras': [play.camHUD];
			case 'camera': play.camHUD;
			case 'ID': index;
			case 'data': data;
			case 'altAnim': animSuffix.length > 0;
			case 'animSuffix': animSuffix;
			case 'defaultAnimSuffix': '-alt';
			case 'strumAnimPrefix': ['left', 'down', 'up', 'right'];
			case 'ghostTapping': play.ghostTappingEnabled();
			case 'vocals': role == 'dad' && play.opponentVocals.length > 0 ? play.opponentVocals : play.vocals;
			case 'deleteNote': deleteNote;
			case 'addHealth': function(amount:Float) play.health += role == 'bf' ? amount : -amount;
			case 'extra': extra;
			default: extra.get(name);
		}
	}

	override public function setMember(name:String, value:Dynamic):Bool
	{
		switch (name)
		{
			case 'characters':
				setCharacters(value);
			case 'visible', 'alpha':
				for (strum in members())
				{
					if (name == 'alpha') FlxTween.cancelTweensOf(strum, ['alpha']);
					Reflect.setProperty(strum, name, value);
				}
				if (name == 'visible') showNotes(value == true);
			case 'x', 'y':
				var now:Dynamic = getMember(name);
				for (strum in members())
					Reflect.setProperty(strum, name, (Reflect.getProperty(strum, name) : Float) + CodenameData.num(value, now) - (now : Float));
			case 'altAnim':
				animSuffix = value == true ? '-alt' : '';
			case 'animSuffix':
				animSuffix = value == null ? '' : Std.string(value);
			case 'cameras', 'camera':
				var cameras:Array<FlxCamera> = name == 'camera' ? [value] : value;
				for (strum in members())
					if (strum != null) strum.cameras = cameras;
			case 'cpu':
				if (role == 'bf') play.cpuControlled = value == true;
			case 'members', 'length', 'notes', 'onHit', 'onMiss', 'data', 'ID', 'vocals':
				// en Psych no se cambian
			default:
				extra.set(name, value);
		}
		return true;
	}
}

/** Una nota que se canta sin mostrarse. */
typedef CodenameSilentNote =
{
	var time:Float;
	var direction:Int;
	var length:Float;
	var type:String;

	/** Lo que ven los scripts. */
	var view:Dynamic;

	/** Ya se cantó (y ningún script lo canceló). */
	@:optional var sung:Bool;
}

/** `strumLine.notes`: las notas que faltan. */
class CodenameNoteList extends CodenameView
{
	var line:CodenameLine;

	public function new(line:CodenameLine)
	{
		super();
		this.line = line;
	}

	@:keep
	public function iterator():Iterator<Dynamic>
		return line.allNotes().iterator();

	override public function getMember(name:String):Dynamic
	{
		return switch (name)
		{
			case 'members': line.allNotes();
			case 'length': line.allNotes().length;
			case 'iterator': iterator;
			case 'forEach', 'forEachAlive', 'forEachExists': forEach;
			case 'limit': 1500;
			case 'remove': function(note:Dynamic, ?_:Bool) line.deleteNote(note);
			case 'sortNotes', 'sort': function(?_:Dynamic, ?_:Dynamic) {};
			default: null;
		}
	}

	/** (En Codename, `forEach` recorre solo las que están por llegar.) */
	function forEach(a:Dynamic, ?b:Dynamic):Void
	{
		var work:Dynamic = Reflect.isFunction(a) ? a : b;
		if (work == null) return;
		for (note in line.shownNotes()) Reflect.callMethod(null, work, [note]);
	}
}
#end
