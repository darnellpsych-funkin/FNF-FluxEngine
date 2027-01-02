package flux.codename;

#if FLUX_CODENAME_SCRIPTS
import flixel.math.FlxPoint;
import flixel.math.FlxPoint.FlxCallbackPoint;
import flux.codename.CodenameObjects.CodenameCoolUtil;
import flux.codename.CodenameObjects.CodenameSprite;
import flux.scripting.FluxFields;
import objects.Bar;
import objects.Character;
import objects.HealthIcon;
import objects.Note;
import objects.StrumNote;
import openfl.filters.BitmapFilter;
import openfl.filters.ShaderFilter;
import psychlua.ModchartSprite;

using StringTools;

/**
 * Flux Engine: los nombres que tienen en Codename los campos de los objetos de Psych (`note.strumID`, `dad.playAnim('x', true,
 * 'LOCK')`, `camGame.addShader(...)`). Lo que se llama igual no está acá: se lee directo del objeto.
 */
@:access(objects.StrumNote)
@:access(objects.HealthIcon)
class CodenameNames
{
	/** Lo que el script de un personaje usa sin nada delante, además de los campos que ya tiene en Psych. */
	public static final CHARACTER:Array<String> = [
		'playAnim', 'playSingAnim', 'playSingAnimUnsafe', 'dance', 'tryDance', 'getAnimName', 'hasAnim', 'isAnimFinished', 'stopAnim', 'stopAnimation',
		'removeAnim', 'addOffset', 'getIcon', 'getCameraPosition', 'cameraOffset', 'globalOffset', 'extraOffset', 'icon', 'iconColor', 'lastAnimContext',
		'beatInterval', 'beatOffset', 'danceOnBeat', 'skipNegativeBeats', 'lastHit', 'holdTime', 'stunned', 'isGF', 'playerOffsets', 'extra', 'sprite',
		'defaultScale', 'singAnims', 'scripts', 'script', 'xml', 'gameOverCharacter', 'frameOffset'
	];

	/** El valor de `obj.name`, o `FluxFields.UNHANDLED` si se lee directo. */
	public static function get(obj:Dynamic, name:String):Dynamic
	{
		if (Std.isOfType(obj, CodenameView)) return (obj : CodenameView).getMember(name);
		if (Std.isOfType(obj, FlxSprite))
		{
			if (Std.isOfType(obj, Note)) return note(obj, name);
			if (Std.isOfType(obj, Character)) return character(obj, name);
			if (Std.isOfType(obj, StrumNote)) return strum(obj, name);
			if (Std.isOfType(obj, HealthIcon)) return icon(obj, name);
			if (Std.isOfType(obj, Bar)) return bar(obj, name);
			return sprite(obj, name);
		}
		if (Std.isOfType(obj, FlxCamera)) return camera(obj, name);
		if (Std.isOfType(obj, CodenameShader)) return (obj : CodenameShader).owns(name) ? (obj : CodenameShader).hget(name) : FluxFields.UNHANDLED;
		return FluxFields.UNHANDLED;
	}

	/** Cambia `obj.name`. false si se cambia directo. */
	public static function set(obj:Dynamic, name:String, value:Dynamic):Bool
	{
		if (Std.isOfType(obj, CodenameView))
		{
			(obj : CodenameView).setMember(name, value);
			return true;
		}
		if (Std.isOfType(obj, FlxSprite))
		{
			if (Std.isOfType(obj, Note)) return setNote(obj, name, value);
			if (Std.isOfType(obj, Character)) return setCharacter(obj, name, value);
			if (Std.isOfType(obj, StrumNote)) return setStrum(obj, name, value);
			return setSprite(obj, name, value);
		}
		if (Std.isOfType(obj, FlxCamera)) return setCamera(obj, name, value);
		if (Std.isOfType(obj, CodenameShader))
		{
			if (Type.getInstanceFields(CodenameShader).contains(name) && !(obj : CodenameShader).owns(name)) return false;
			(obj : CodenameShader).hset(name, value);
			return true;
		}
		return false;
	}

	//
	// Lo que Codename tiene y Psych no: se guarda al lado
	//

	static function extras(obj:Dynamic):Map<String, Dynamic>
		return CodenameGame.current != null ? CodenameGame.current.extrasOf(obj) : new Map<String, Dynamic>();

	static function extra(obj:Dynamic, name:String, fallback:Dynamic):Dynamic
	{
		var values:Map<String, Dynamic> = extras(obj);
		return values.exists(name) ? values.get(name) : fallback;
	}

	static function keep(obj:Dynamic, name:String, value:Dynamic):Bool
	{
		extras(obj).set(name, value);
		return true;
	}

	//
	// Notas
	//

	static function note(note:Note, name:String):Dynamic
	{
		var game:CodenameGame = CodenameGame.current;
		return switch (name)
		{
			case 'strumID': game == null ? note.noteData : game.lineOf(note).idOf(note.noteData);
			case 'noteType': CodenameNoteEvents.typeOf(note);
			case 'noteTypeID': game == null ? 0 : game.typeID(CodenameNoteEvents.typeOf(note));
			case 'strumLine': game == null ? null : game.lineOf(note);
			case 'avoid': note.ignoreNote;
			case 'sustainParent': note.parent;
			case 'nextSustain':
				var tail:Array<Note> = note.parent != null ? note.parent.tail : note.tail;
				tail[note.parent != null ? tail.indexOf(note) + 1 : 0];
			case 'tailCount': note.tail.length;
			case 'animSuffix': note.animSuffix.length > 0 ? note.animSuffix : null;
			case 'copyStrumAngle': note.copyAngle;
			case 'updateNotesPosX': note.copyX;
			case 'updateNotesPosY': note.copyY;
			case 'scrollSpeed': note.multSpeed == 1 ? null : note.multSpeed * PlayState.instance.songSpeed;
			case 'noteAngle': note.offsetAngle;
			case 'earlyPressWindow': note.earlyHitMult;
			case 'latePressWindow': note.lateHitMult;
			case 'splash': note.noteSplashData.texture;
			case 'extra': note.extraData;
			case 'strumRelativePos', 'noSustainClip': extra(note, name, false);
			case 'gapFix': extra(note, name, 0);
			case 'flipSustain', 'updateFlipY': extra(note, name, true);
			case 'lastScrollSpeed': null;
			default: sprite(note, name);
		}
	}

	static function setNote(note:Note, name:String, value:Dynamic):Bool
	{
		switch (name)
		{
			case 'strumID': note.noteData = CodenameGame.current == null ? value : CodenameGame.current.lineOf(note).columnOf(value);
			case 'avoid': note.ignoreNote = value == true;
			case 'alpha':
				// (en Psych la nota copia la de su flecha)
				note.multAlpha = value;
				note.alpha = value;
			case 'animSuffix': note.animSuffix = value == null ? '' : Std.string(value);
			case 'copyStrumAngle': note.copyAngle = value == true;
			case 'updateNotesPosX': note.copyX = value == true;
			case 'updateNotesPosY': note.copyY = value == true;
			case 'scrollSpeed': note.multSpeed = value == null ? 1 : (value : Float) / PlayState.instance.songSpeed;
			case 'noteAngle': note.offsetAngle = value == null ? 0 : value;
			case 'earlyPressWindow': note.earlyHitMult = value;
			case 'latePressWindow': note.lateHitMult = value;
			case 'splash': // las salpicaduras de Codename no están en los mods
			case 'noteType', 'strumLine', 'sustainParent', 'nextSustain', 'strumRelativePos', 'noSustainClip', 'gapFix', 'flipSustain', 'updateFlipY', 'noteTypeID', 'tailCount',
				'lastScrollSpeed', 'useAntialiasingFix':
				keep(note, name, value);
			default: return setSprite(note, name, value);
		}
		return true;
	}

	//
	// Flechas
	//

	static function strum(strum:StrumNote, name:String):Dynamic
	{
		return switch (name)
		{
			case 'strumLine': CodenameGame.current == null ? null : CodenameGame.current.lineOfStrum(strum);
			case 'ID':
				var line:CodenameLine = CodenameGame.current == null ? null : CodenameGame.current.lineOfStrum(strum);
				line == null ? strum.ID : line.idOf(strum.noteData);
			case 'getAnim', 'getAnimName': () -> strum.animation.name;
			case 'noteAngle': extra(strum, name, null);
			case 'cpu': strum.player == 0;
			case 'lastHit': extra(strum, name, -5000.0);
			case 'scrollSpeed': extra(strum, name, null);
			case 'animSuffix': extra(strum, name, '');
			case 'press': function(_:Float) {
					strum.playAnim('confirm', true);
					strum.resetAnim = Conductor.stepCrochet * 1.25 / 1000;
				};
			case 'playAnim': function(anim:String, ?force:Null<Bool>, ?_:Dynamic, ?_:Dynamic, ?_:Dynamic) strum.playAnim(anim, force != false);
			case 'copyStrumAngle', 'copyStrumCamera', 'copyStrumScrollX', 'copyStrumScrollY', 'updateNotesPosX', 'updateNotesPosY': extra(strum, name, true);
			case 'extraCopyFields': extra(strum, name, []);
			default: sprite(strum, name);
		}
	}

	static function setStrum(strum:StrumNote, name:String, value:Dynamic):Bool
	{
		switch (name)
		{
			case 'noteAngle', 'scrollSpeed', 'animSuffix', 'lastHit', 'cpu', 'strumLine', 'copyStrumAngle', 'copyStrumCamera', 'copyStrumScrollX', 'copyStrumScrollY', 'updateNotesPosX',
				'updateNotesPosY', 'extraCopyFields', 'getPressed', 'getJustPressed', 'getJustReleased', 'autoCenterOffsets':
				keep(strum, name, value);
			case 'alpha', 'x', 'y':
				// (al empezar entran de a una: si el script las mueve, manda él)
				if (name == 'alpha') FlxTween.cancelTweensOf(strum, ['alpha']);
				return false;
			default: return setSprite(strum, name, value);
		}
		return true;
	}

	//
	// Personajes
	//

	static function character(character:Character, name:String):Dynamic
	{
		var singer:CodenameSinger = CodenameSinger.of(character);
		return switch (name)
		{
			case 'playAnim': singer.playAnim;
			case 'playSingAnim', 'playSingAnimUnsafe': singer.playSingAnim;
			case 'dance': singer.dance;
			case 'tryDance': singer.tryDance;
			case 'getAnimName': () -> character.isAnimationNull() ? null : character.getAnimationName();
			case 'hasAnim': character.hasAnimation;
			case 'isAnimFinished': character.isAnimationFinished;
			case 'stopAnim', 'stopAnimation': function() character.animPaused = true;
			case 'removeAnim': function(anim:String) {
					character.animation.remove(anim);
					character.animOffsets.remove(anim);
				};
			case 'addOffset': singer.addOffset;
			case 'getIcon': () -> character.healthIcon;
			case 'icon': character.healthIcon;
			case 'iconColor':
				var color:Array<Int> = character.healthColorArray;
				(FlxColor.fromRGB(color[0], color[1], color[2]) : Int);
			case 'getCameraPosition': singer.cameraPoint;
			case 'cameraOffset': singer.cameraOffset;
			case 'globalOffset': singer.globalOffset;
			case 'extraOffset': extraOffset(character);
			case 'lastAnimContext': singer.context;
			case 'lastHit': singer.lastHit;
			case 'danceOnBeat': singer.danceOnBeat;
			case 'beatInterval': character.danceEveryNumBeats;
			case 'beatOffset': singer.beatOffset;
			case 'skipNegativeBeats': singer.skipNegativeBeats;
			case 'holdTime': character.singDuration;
			case 'stunned': singer.stunned;
			case 'isGF': PlayState.instance.gf == character;
			case 'playerOffsets': singer.info != null && singer.info.xmlIsPlayer == true;
			case 'sprite': character.imageFile.replace('characters/', '');
			case 'defaultScale': character.jsonScale;
			case 'extra': character.extraData;
			case 'singAnims': ['singLEFT', 'singDOWN', 'singUP', 'singRIGHT'];
			case 'gameOverCharacter': substates.GameOverSubstate.characterName;
			case 'scripts', 'script': {call: singer.tell, set: function(key:String, value:Dynamic) for (script in singer.scripts) script.set(key, value),
					get: function(key:String):Dynamic return singer.scripts.length == 0 ? null : singer.scripts[0].get(key)};
			case 'xml': null;
			default: sprite(character, name);
		}
	}

	static function setCharacter(character:Character, name:String, value:Dynamic):Bool
	{
		var singer:CodenameSinger = CodenameSinger.of(character);
		switch (name)
		{
			case 'lastAnimContext': singer.context = value;
			case 'lastHit': singer.lastHit = value;
			case 'danceOnBeat': singer.danceOnBeat = value == true;
			case 'beatInterval': character.danceEveryNumBeats = value;
			case 'beatOffset': singer.beatOffset = value;
			case 'skipNegativeBeats': singer.skipNegativeBeats = value == true;
			case 'holdTime': character.singDuration = value;
			case 'stunned': singer.stunned = value == true;
			case 'icon': character.healthIcon = value;
			case 'iconColor':
				var color:FlxColor = CodenameEvents.colorOf(value);
				character.healthColorArray = [color.red, color.green, color.blue];
			case 'cameraOffset': singer.cameraOffset.set(value.x, value.y);
			case 'globalOffset': singer.globalOffset.set(value.x, value.y);
			case 'extraOffset': extraOffset(character).set(value.x, value.y);
			case 'playAnim', 'dance', 'playerOffsets', 'isGF', 'sprite', 'singAnims', 'xml', 'script', 'scripts', 'debugMode', 'ghostDraw', 'defaultScale':
				keep(character, name, value);
			case 'gameOverCharacter':
				if (character == PlayState.instance.boyfriend) substates.GameOverSubstate.characterName = value;
			default: return setSprite(character, name, value);
		}
		return true;
	}

	static function extraOffset(character:Character):FlxPoint
	{
		var point:FlxCallbackPoint = extra(character, 'extraOffset', null);
		if (point != null) return point;
		var x:Float = 0;
		var y:Float = 0;
		point = new FlxCallbackPoint(function(value:FlxPoint) {
			character.x += value.x - x;
			character.y += value.y - y;
			x = value.x;
			y = value.y;
		});
		keep(character, 'extraOffset', point);
		return point;
	}

	//
	// Iconos y barra de vida
	//

	static function icon(icon:HealthIcon, name:String):Dynamic
	{
		return switch (name)
		{
			case 'setIcon': function(char:String, ?_:Dynamic) if (char != null) icon.changeIcon(char);
			case 'curCharacter': icon.getCharacter();
			case 'isPlayer': icon.isPlayer;
			case 'bump': function() {
					icon.scale.set(1.2 * PlayState.instance.iconsScale, 1.2 * PlayState.instance.iconsScale);
					icon.updateHitbox();
				};
			case 'updateBump': function() {};
			case 'health': icon.animation.curAnim != null && icon.animation.curAnim.curFrame == 1 ? 0.1 : 0.5;
			case 'defaultScale': 1.0;
			case 'extraOffsets': extra(icon, name, new FlxPoint());
			case 'animated': false;
			default: sprite(icon, name);
		}
	}

	static function bar(bar:Bar, name:String):Dynamic
	{
		return switch (name)
		{
			case 'createFilledBar': function(empty:Int, fill:Int, ?_:Dynamic, ?_:Dynamic) bar.setColors(empty, fill);
			case 'createColoredEmptyBar': function(color:Int, ?_:Dynamic, ?_:Dynamic) bar.setColors(color, null);
			case 'createColoredFilledBar': function(color:Int, ?_:Dynamic, ?_:Dynamic) bar.setColors(null, color);
			case 'createImageBar', 'createImageEmptyBar', 'createImageFilledBar', 'createGradientBar', 'setParent', 'setCallbacks':
				Reflect.makeVarArgs(function(_:Array<Dynamic>):Dynamic return bar);
			case 'setRange': bar.setBounds;
			case 'numDivisions': 100;
			case 'max': bar.bounds.max;
			case 'min': bar.bounds.min;
			case 'value': bar.valueFunction == null ? 0 : bar.valueFunction();
			default: sprite(bar, name);
		}
	}

	//
	// Cámaras
	//

	static function camera(camera:FlxCamera, name:String):Dynamic
	{
		return switch (name)
		{
			case 'addShader': function(shader:Dynamic):Dynamic {
					if (shader == null || !ClientPrefs.data.shaders) return null;
					var filter:ShaderFilter = new ShaderFilter(shader);
					var list:Array<BitmapFilter> = camera.filters == null ? [] : camera.filters.copy();
					list.push(filter);
					camera.filters = list;
					return filter;
				};
			case 'removeShader': function(shader:Dynamic):Bool {
					if (camera.filters == null) return false;
					var left:Array<BitmapFilter> = camera.filters.filter(filter -> !Std.isOfType(filter, ShaderFilter) || (cast filter : ShaderFilter).shader != shader);
					var found:Bool = left.length != camera.filters.length;
					camera.filters = left;
					return found;
				};
			case 'downscroll': PlayState.instance != null && camera == PlayState.instance.camHUD && ClientPrefs.data.downScroll;
			case 'followEnabled': camera.target != null;
			case 'zoomMultiplier', 'flipMultiplier': 1.0;
			case '_filters': camera.filters;
			default: FluxFields.UNHANDLED;
		}
	}

	static function setCamera(camera:FlxCamera, name:String, value:Dynamic):Bool
	{
		switch (name)
		{
			case 'downscroll', 'zoomMultiplier', 'flipMultiplier', 'noFlip':
				// en Psych no se cambian
			case 'followEnabled':
				if (value == false) camera.target = null;
				else if (camera.target == null) camera.target = PlayState.instance.camFollow;
			case '_filters': camera.filters = value;
			default: return false;
		}
		return true;
	}

	//
	// Cualquier sprite
	//

	static function sprite(sprite:FlxSprite, name:String):Dynamic
	{
		switch (name)
		{
			case 'frameOffset': return frameOffset(sprite);
			case 'zoomFactor', 'angleFactor', 'initialZoom': return extra(sprite, name, 1.0);
			case 'setUnstretchedGraphicSize':
				return function(width:Int, height:Int, ?fill:Null<Bool>, ?max:Null<Float>) CodenameCoolUtil.setUnstretchedGraphicSize(sprite, width, height, fill, max);
			case 'extra' if (!Std.isOfType(sprite, CodenameSprite)): return extra(sprite, name, extras(sprite));
			case 'skew' if (!Std.isOfType(sprite, flixel.addons.effects.FlxSkewedSprite) && !Std.isOfType(sprite, CodenameSprite)): return extra(sprite, name, new FlxPoint());
			default:
		}
		if (Std.isOfType(sprite, CodenameSprite) || Std.isOfType(sprite, FlxText)) return FluxFields.UNHANDLED;
		return switch (name)
		{
			case 'playAnim': function(anim:String, ?force:Null<Bool>, ?context:String, ?reversed:Null<Bool>, ?frame:Null<Int>) {
					if (anim == null || !sprite.animation.exists(anim)) return;
					if (Std.isOfType(sprite, ModchartSprite)) (cast sprite : ModchartSprite).playAnim(anim, force != false, reversed == true, frame == null ? 0 : frame);
					else sprite.animation.play(anim, force != false, reversed == true, frame == null ? 0 : frame);
					keep(sprite, 'lastAnimContext', context == null ? 'NONE' : context);
				};
			case 'addAnim': function(anim:String, prefix:String, ?rate:Null<Float>, ?loop:Null<Bool>, ?_:Dynamic, ?indices:Array<Int>, ?x:Null<Float>, ?y:Null<Float>, ?_:Dynamic) {
					if (indices != null && indices.length > 0) sprite.animation.addByIndices(anim, prefix, indices, '', rate == null ? 24 : rate, loop == true);
					else sprite.animation.addByPrefix(anim, prefix, rate == null ? 24 : rate, loop == true);
					if (Std.isOfType(sprite, ModchartSprite) && (x != null || y != null)) (cast sprite : ModchartSprite).addOffset(anim, x == null ? 0 : x, y == null ? 0 : y);
				};
			case 'loadSprite': function(path:String, ?_:Dynamic, ?_:Dynamic):FlxSprite {
					var frames = CodenamePaths.getFrames(path);
					if (frames != null) sprite.frames = frames;
					return sprite;
				};
			case 'makeSolid': function(width:Float, height:Float, ?color:Null<Int>) return CodenameCoolUtil.makeSolid(sprite, width, height, color);
			case 'getAnimName': () -> sprite.animation.name;
			case 'hasAnim', 'hasAnimation': sprite.animation.exists;
			case 'isAnimFinished': () -> sprite.animation.finished;
			case 'stopAnim', 'stopAnimation': function() sprite.animation.stop();
			case 'removeAnim': function(anim:String) sprite.animation.remove(anim);
			case 'lastAnimContext': extra(sprite, name, 'DANCE');
			case 'beatInterval': CodenameStage.current == null ? 2 : CodenameStage.current.beatField(sprite, 'interval', 2);
			case 'beatOffset': CodenameStage.current == null ? 0 : CodenameStage.current.beatField(sprite, 'offset', 0);
			default: FluxFields.UNHANDLED;
		}
	}

	static function setSprite(sprite:FlxSprite, name:String, value:Dynamic):Bool
	{
		switch (name)
		{
			case 'frameOffset': frameOffset(sprite).set(value.x, value.y);
			case 'zoomFactor', 'angleFactor', 'initialZoom', 'zoomFactorEnabled', 'angleFactorEnabled': keep(sprite, name, value); // de su copia de Flixel
			case 'skew' if (!Std.isOfType(sprite, flixel.addons.effects.FlxSkewedSprite)): keep(sprite, name, value);
			case 'beatInterval', 'beatOffset' if (!Std.isOfType(sprite, CodenameSprite)):
				if (CodenameStage.current != null) CodenameStage.current.setBeatField(sprite, name == 'beatInterval' ? 'interval' : 'offset', value);
			case 'lastAnimContext', 'animEnabled', 'skipNegativeBeats' if (!Std.isOfType(sprite, CodenameSprite)): keep(sprite, name, value);
			default: return false;
		}
		return true;
	}

	/** Si un script dejó a un sprite del escenario en una animación con `LOCK`: el beat no lo cambia. */
	public static function isLocked(sprite:FlxSprite):Bool
	{
		if (Std.isOfType(sprite, CodenameSprite)) return (cast sprite : CodenameSprite).lastAnimContext == 'LOCK';
		return CodenameGame.current != null && extra(sprite, 'lastAnimContext', null) == 'LOCK';
	}

	/** `frameOffset`: lo que se corre el dibujo sin mover el objeto. En este Flixel es parte de `offset`. */
	public static function frameOffset(sprite:FlxSprite):FlxPoint
	{
		if (Std.isOfType(sprite, CodenameSprite)) return (cast sprite : CodenameSprite).frameOffset;
		var point:FlxPoint = extra(sprite, 'frameOffset', null);
		if (point != null) return point;
		point = makeFrameOffset(sprite);
		keep(sprite, 'frameOffset', point);
		return point;
	}

	public static function makeFrameOffset(sprite:FlxSprite):FlxPoint
	{
		var x:Float = 0;
		var y:Float = 0;
		return new FlxCallbackPoint(function(value:FlxPoint) {
			var nextX:Float = value.x * sprite.scale.x;
			var nextY:Float = value.y * sprite.scale.y;
			sprite.offset.x += nextX - x;
			sprite.offset.y += nextY - y;
			x = nextX;
			y = nextY;
		});
	}
}
#end
