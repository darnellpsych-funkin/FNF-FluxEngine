package flux.luaslice;

#if FLUX_LUASLICE
import backend.ClientPrefs;
import backend.Conductor;
import backend.Difficulty;
import flixel.FlxBasic;
import flixel.FlxCamera;
import flixel.FlxG;
import flixel.FlxObject;
import flixel.FlxSprite;
import flixel.FlxState;
import flixel.input.FlxInput.FlxInputState;
import flixel.input.keyboard.FlxKey;
import flixel.sound.FlxSound;
import flixel.text.FlxText;
import flixel.tweens.FlxEase;
import flixel.tweens.FlxTween;
import flixel.util.FlxAxes;
import flixel.util.FlxColor;
import flixel.util.FlxTimer;
import flux.vslice.api.ScriptEvent;
import flux.vslice.api.VSliceApi;
import flux.vslice.modules.VSliceAdapter;
import psychlua.LuaUtils;
import states.PlayState;

using StringTools;

/**
 * Las funciones de la API de Lua de LuaSlice (las del "puente": debugPrint, getProperty,
 * addSprite, tween, runTimer, playSound, cameraFlash, getTallies, setBotplay...), hechas
 * con lo de Flux/Psych. Los nombres de las propiedades son los de V-Slice
 * (`boyfriend.x`, `camGame.zoom`, `playerStrumline.visible`...), traducidos con VSliceAdapter.
 *
 * Los ayudantes con tablas (sprite.create, tween.to, timer.after, save.get, options.page...)
 * están en Lua, en FluxLuaSlicePrelude, y usan estas.
 */
class FluxLuaSliceApi
{
	public static function register(ls:FluxLuaSlice):Void
	{
		registerCore(ls);
		registerProperties(ls);
		registerGameplay(ls);
		registerObjects(ls);
		registerMedia(ls);
		registerCameras(ls);
		registerOptions(ls);
		registerShaders(ls);
		registerUnsupported(ls);
	}

	// ----- Lectura de argumentos -----

	static inline function arg(a:Array<Dynamic>, i:Int):Dynamic
		return i < a.length ? a[i] : null;

	static function str(a:Array<Dynamic>, i:Int, def:String):String
	{
		var v:Dynamic = arg(a, i);
		return v == null ? def : Std.string(v);
	}

	static function num(a:Array<Dynamic>, i:Int, def:Float):Float
	{
		var v:Dynamic = arg(a, i);
		if (v == null)
			return def;
		if (Std.isOfType(v, Int) || Std.isOfType(v, Float))
			return v;
		if (Std.isOfType(v, Bool))
			return v ? 1 : 0;
		var f:Float = Std.parseFloat(Std.string(v));
		return Math.isNaN(f) ? def : f;
	}

	static function int(a:Array<Dynamic>, i:Int, def:Int):Int
		return Std.int(num(a, i, def));

	static function bool(a:Array<Dynamic>, i:Int, def:Bool):Bool
	{
		var v:Dynamic = arg(a, i);
		if (v == null)
			return def;
		if (Std.isOfType(v, Bool))
			return v;
		if (Std.isOfType(v, Int) || Std.isOfType(v, Float))
			return v != 0;
		var s:String = Std.string(v).toLowerCase();
		return s == 'true' || s == '1';
	}

	/** Un color de Lua: número (0xFFRRGGBB) o texto ('#RRGGBB', '0xAARRGGBB', 'red'...). */
	public static function color(a:Array<Dynamic>, i:Int, def:FlxColor):FlxColor
	{
		var v:Dynamic = arg(a, i);
		if (v == null)
			return def;
		if (Std.isOfType(v, Int))
			return FlxColor.fromInt(v);
		if (Std.isOfType(v, Float))
		{
			var f:Float = v;
			if (f > 2147483647)
				f -= 4294967296.0;
			return FlxColor.fromInt(Std.int(f));
		}
		var text:String = Std.string(v).trim();
		// 'FF0000' sin # (como en Psych)
		if ((text.length == 6 || text.length == 8) && ~/^[0-9a-fA-F]+$/.match(text))
			text = '#' + text;
		var parsed:Null<FlxColor> = FlxColor.fromString(text);
		return parsed != null ? parsed : def;
	}

	// ----- La pantalla -----

	/** La canción de este script (null en los menús). */
	public static function game(ls:FluxLuaSlice):PlayState
		return (ls != null && Std.isOfType(ls.owner, PlayState)) ? cast ls.owner : null;

	public static function beatNow(ls:FluxLuaSlice):Int
	{
		var state:FlxState = ls.owner != null ? ls.owner : FlxG.state;
		return Std.isOfType(state, backend.MusicBeatState) ? @:privateAccess (cast state : backend.MusicBeatState).curBeat : 0;
	}

	public static function stepNow(ls:FluxLuaSlice):Int
	{
		var state:FlxState = ls.owner != null ? ls.owner : FlxG.state;
		return Std.isOfType(state, backend.MusicBeatState) ? @:privateAccess (cast state : backend.MusicBeatState).curStep : 0;
	}

	/** La dificultad como en V-Slice ('normal', 'hard'...). */
	public static function difficultyId():String
		return Paths.formatToSongPath(Difficulty.getString(PlayState.storyDifficulty, false));

	/** La variación de V-Slice de la canción ('default' si no tiene). */
	public static function variationId():String
	{
		var game:PlayState = PlayState.instance;
		if (game == null)
			return 'default';
		var v:Dynamic = VSliceAdapter.getField(game, 'currentVariation');
		return (v == null || v == VSliceAdapter.UNHANDLED || Std.string(v).length == 0) ? 'default' : Std.string(v);
	}

	/** 'game', 'hud', 'cutscene'... -> la cámara. */
	public static function camera(ls:FluxLuaSlice, name:String):FlxCamera
	{
		var game:PlayState = game(ls);
		if (game == null)
			return FlxG.camera;
		return switch (name)
		{
			case 'hud' | 'camHUD': game.camHUD;
			case 'cutscene' | 'camCutscene' | 'other' | 'camOther': game.camOther;
			case 'game' | 'camGame': game.camGame;
			default: FlxG.camera;
		}
	}

	// ----- Propiedades con nombres de V-Slice -----

	/** Lo primero de una ruta ('boyfriend' en 'boyfriend.x'). */
	public static function root(ls:FluxLuaSlice, name:String):Dynamic
	{
		var game:PlayState = game(ls);
		var state:FlxState = ls.owner != null ? ls.owner : FlxG.state;
		switch (name)
		{
			case null | '' | 'playState' | 'state' | 'game':
				return game != null ? game : state;
			case 'FlxG':
				return FlxG;
			case 'sound' | 'FlxG.sound':
				return FlxG.sound;
			case 'music' | 'FlxG.sound.music':
				return FlxG.sound.music;
			case 'Conductor':
				return VSConductor.instance;
			case 'Highscore' | 'tallies':
				return new VSTallies();
			default:
		}
		if (ls.sprites.exists(name))
			return ls.sprites.get(name);
		if (ls.texts.exists(name))
			return ls.texts.get(name);
		if (ls.objects.exists(name))
			return ls.objects.get(name);
		if (game != null)
		{
			switch (name)
			{
				case 'camGame':
					return game.camGame;
				case 'camHUD':
					return game.camHUD;
				case 'camCutscene' | 'camOther':
					return game.camOther;
				case 'scoreText':
					return game.scoreTxt;
				case 'healthBar':
					return game.healthBar;
				case 'healthBarBG':
					return game.healthBar != null ? game.healthBar.bg : null;
				case 'iconP1' | 'playerIcon':
					return game.iconP1;
				case 'iconP2' | 'opponentIcon':
					return game.iconP2;
				case 'comboPopUps' | 'comboPopups':
					return game.comboGroup;
				case 'cameraFollowPoint' | 'cameraTarget':
					return game.camFollow;
				case 'boyfriend' | 'bf' | 'player':
					return game.boyfriend;
				case 'dad' | 'opponent':
					return game.dad;
				case 'girlfriend' | 'gf':
					return game.gf;
				default:
			}
			var adapted:Dynamic = VSliceAdapter.getField(game, name);
			if (adapted != VSliceAdapter.UNHANDLED)
				return adapted;
			if (game.variables.exists(name))
				return game.variables.get(name);
		}
		else if (name == 'camGame')
			return FlxG.camera;
		return readField(state, name);
	}

	/** Un campo: primero el nombre de V-Slice (VSliceAdapter) y si no el de Haxe. `lista[2]` también. */
	public static function readField(target:Dynamic, field:String):Dynamic
	{
		if (target == null || field == null)
			return null;
		var bracket:Int = field.indexOf('[');
		if (bracket >= 0 && field.endsWith(']'))
		{
			var base:String = field.substr(0, bracket);
			var index:Null<Int> = Std.parseInt(field.substring(bracket + 1, field.length - 1));
			var value:Dynamic = base == '' ? target : readField(target, base);
			if (index == null || value == null)
				return null;
			if (Std.isOfType(value, Array))
				return (value : Array<Dynamic>)[index];
			if (Std.isOfType(value, flixel.group.FlxGroup.FlxTypedGroup))
				return (cast value : flixel.group.FlxGroup.FlxTypedGroup<Dynamic>).members[index];
			return readField(value, Std.string(index));
		}
		var adapted:Dynamic = VSliceAdapter.getField(target, field);
		if (adapted != VSliceAdapter.UNHANDLED)
			return adapted;
		try
		{
			return Reflect.getProperty(target, field);
		}
		catch (e:Dynamic)
		{
			return null;
		}
	}

	public static function writeField(target:Dynamic, field:String, value:Dynamic):Bool
	{
		if (target == null || field == null || field.length == 0)
			return false;
		try
		{
			if (VSliceAdapter.setField(target, field, value))
				return true;
			Reflect.setProperty(target, field, value);
			return true;
		}
		catch (e:Dynamic)
		{
			return false;
		}
	}

	public static function getPath(ls:FluxLuaSlice, path:String):Dynamic
	{
		if (path == null || path.length == 0)
			return null;
		var parts:Array<String> = path.split('.');
		var value:Dynamic = root(ls, parts.shift());
		for (part in parts)
		{
			if (value == null)
				return null;
			value = readField(value, part);
		}
		return value;
	}

	public static function setPath(ls:FluxLuaSlice, path:String, value:Dynamic):Bool
	{
		if (path == null || path.length == 0)
			return false;
		var parts:Array<String> = path.split('.');
		var field:String = parts.pop();
		var target:Dynamic = parts.length == 0 ? root(ls, null) : getPath(ls, parts.join('.'));
		if (parts.length == 0)
		{
			// una variable de la canción o del estado ("health", "camZooming"...)
			var game:PlayState = game(ls);
			target = game != null ? game : (ls.owner != null ? ls.owner : FlxG.state);
		}
		return writeField(target, field, value);
	}

	/**
	 * Un valor para Lua: los datos como son y un objeto del juego como una tabla con sus
	 * números, textos y booleanos (`getProperty('boyfriend.scale').x`). Lo demás queda en nil.
	 */
	static function toLua(value:Dynamic):Dynamic
	{
		var data:Dynamic = FluxLuaSlice.plain(value);
		if (data != null || value == null)
			return data;
		return shallow(value);
	}

	static function shallow(value:Dynamic):Dynamic
	{
		if (Reflect.isFunction(value) || Std.isOfType(value, Class) || Std.isOfType(value, Enum))
			return null;
		switch (Type.typeof(value))
		{
			case TClass(_):
			default:
				return null;
		}
		var result:Dynamic = {};
		var fields:Array<String> = [];
		try
		{
			fields = Reflect.fields(value);
		}
		catch (e:Dynamic) {}
		for (field in fields)
		{
			var item:Dynamic = null;
			try
			{
				item = Reflect.field(value, field);
			}
			catch (e:Dynamic) {}
			if (Std.isOfType(item, String) || Std.isOfType(item, Bool) || Std.isOfType(item, Int) || Std.isOfType(item, Float))
				Reflect.setField(result, field, item);
		}
		return result;
	}

	static function setMany(ls:FluxLuaSlice, target:Dynamic, fields:Dynamic):Bool
	{
		if (target == null || fields == null)
			return false;
		var ok:Bool = true;
		for (key in Reflect.fields(fields))
			if (!writeField(target, key, Reflect.field(fields, key)))
			{
				ok = false;
				ls.report(ls.current, ls.current != null ? ls.current.name : 'LuaSlice', 'setProperties', 'no se pudo cambiar $key');
			}
		return ok;
	}

	// ----- Core -----

	static function registerCore(ls:FluxLuaSlice):Void
	{
		var log = function(level:String, a:Array<Dynamic>):Dynamic {
			var text:String = [for (v in a) Std.string(v)].join(' ');
			trace('[Lua:$level] $text');
			var game:PlayState = game(ls);
			if (game != null && (level == 'warn' || level == 'error'))
				game.addTextToDebug('[LuaSlice] $text', level == 'error' ? FlxColor.RED : FlxColor.YELLOW);
			return null;
		};
		ls.add('debugPrint', a -> log('print', a));
		ls.add('luaTrace', a -> log('print', a));
		ls.add('debugInfo', a -> log('info', a));
		ls.add('debugWarn', a -> log('warn', a));
		ls.add('debugError', a -> log('error', a));

		ls.add('reloadLuaScripts', function(a) {
			// después de este cuadro: ahora estamos dentro de un script
			FlxG.signals.postUpdate.addOnce(function() ls.reload());
			return true;
		});
		ls.add('setLuaWindowTitle', function(a) {
			#if !mobile
			lime.app.Application.current.window.title = str(a, 0, 'LuaSlice');
			#end
			return null;
		});
		ls.add('getCurrentLuaScriptPath', a -> ls.current != null ? ls.current.path : 'global');
		ls.add('stopCurrentLuaScript', function(a) {
			if (ls.current == null)
				return false;
			ls.current.stopped = true;
			return true;
		});
		ls.add('setCurrentLuaScriptPriority', function(a) {
			if (ls.current == null)
				return false;
			ls.setPriority(ls.current, int(a, 0, 0));
			return true;
		});
		ls.add('disableLuaHook', function(a) {
			if (ls.current == null)
				return false;
			ls.current.disabled.set(str(a, 0, ''), true);
			return true;
		});
		ls.add('enableLuaHook', function(a) {
			if (ls.current == null)
				return false;
			ls.current.disabled.remove(str(a, 0, ''));
			return true;
		});
		ls.add('scriptProfiler', function(a) {
			// Flux no mide los tiempos de los scripts: snapshot da una tabla vacía
			if (str(a, 0, 'snapshot') != 'snapshot')
				return false;
			var empty:Dynamic = {};
			return empty;
		});

		// eventos
		ls.add('getCurrentEvent', a -> ls.currentEvent != null ? FluxLuaSlice.payloadOf(ls.currentEvent) : null);
		ls.add('getEventField', a -> toLua(eventPath(ls, str(a, 0, ''))));
		ls.add('setEventField', function(a) {
			var path:String = str(a, 0, '');
			if (ls.currentEvent == null || path.length == 0)
				return false;
			var parts:Array<String> = path.split('.');
			var field:String = parts.pop();
			var target:Dynamic = parts.length == 0 ? ls.currentEvent : eventPath(ls, parts.join('.'));
			return writeField(target, field, arg(a, 1));
		});
		ls.add('cancelEvent', function(a) {
			if (ls.currentEvent == null)
				return false;
			ls.currentEvent.cancelEvent();
			return ls.currentEvent.eventCanceled;
		});
		ls.add('stopEventPropagation', function(a) {
			if (ls.currentEvent == null)
				return false;
			ls.currentEvent.stopPropagation();
			return true;
		});

		// archivos y JSON
		ls.add('jsonParse', function(a) {
			try
			{
				return haxe.Json.parse(str(a, 0, '{}'));
			}
			catch (e:Dynamic)
			{
				return null;
			}
		});
		ls.add('jsonStringify', function(a) {
			var space:String = str(a, 1, '');
			return haxe.Json.stringify(arg(a, 0), null, space.length > 0 ? space : null);
		});
		ls.add('fileExists', a -> flux.safety.FluxSafeClasses.FluxSafeFileSystem.exists(str(a, 0, '')) && !flux.safety.FluxSafeClasses.FluxSafeFileSystem.isDirectory(str(a, 0, '')));
		ls.add('directoryExists', a -> flux.safety.FluxSafeClasses.FluxSafeFileSystem.isDirectory(str(a, 0, '')));
		ls.add('readTextFile', function(a) {
			var path:String = str(a, 0, '');
			return (flux.safety.FluxSafeClasses.FluxSafeFileSystem.exists(path) && !flux.safety.FluxSafeClasses.FluxSafeFileSystem.isDirectory(path)) ? flux.safety.FluxSafeClasses.FluxSafeFile.getContent(path) : null;
		});
		ls.add('writeTextFile', function(a) {
			var path:String = str(a, 0, '');
			if (path.length == 0 || path.contains('..') || !flux.safety.FluxFileGuard.check(flux.safety.FluxFileGuard.WRITE, path))
				return false;
			try
			{
				var dir:String = haxe.io.Path.directory(path);
				if (dir.length > 0 && !sys.FileSystem.exists(dir))
					sys.FileSystem.createDirectory(dir);
				sys.io.File.saveContent(path, str(a, 1, ''));
				return true;
			}
			catch (e:Dynamic)
			{
				return false;
			}
		});
		ls.add('randomFloat', a -> FlxG.random.float(num(a, 0, 0), num(a, 1, 1)));
		ls.add('randomInt', a -> FlxG.random.int(int(a, 0, 0), int(a, 1, 100)));

		// entrada
		ls.add('keyPressed', a -> keyStatus(a, PRESSED));
		ls.add('keyJustPressed', a -> keyStatus(a, JUST_PRESSED));
		ls.add('keyJustReleased', a -> keyStatus(a, JUST_RELEASED));
		#if FLX_MOUSE
		ls.add('mouseX', a -> FlxG.mouse.x);
		ls.add('mouseY', a -> FlxG.mouse.y);
		ls.add('mousePressed', a -> FlxG.mouse.pressed);
		ls.add('mouseJustPressed', a -> FlxG.mouse.justPressed);
		ls.add('mouseJustReleased', a -> FlxG.mouse.justReleased);
		#end

		// pantalla
		ls.add('getScreenWidth', a -> FlxG.width);
		ls.add('getScreenHeight', a -> FlxG.height);
		ls.add('setFullscreen', function(a) {
			FlxG.fullscreen = bool(a, 0, FlxG.fullscreen);
			return null;
		});
		ls.add('getMemoryUsageMB', a -> Math.round(openfl.system.System.totalMemory / 1048576 * 100) / 100);
		ls.add('getDebugDisplayVisible', a -> Main.fpsVar != null && Main.fpsVar.visible);
		ls.add('setDebugDisplayVisible', function(a) {
			if (Main.fpsVar != null)
				Main.fpsVar.visible = bool(a, 0, true);
			return null;
		});
		ls.add('openLuaState', function(a) {
			var target:Dynamic = classOf(str(a, 0, ''));
			var args:Array<Dynamic> = Std.isOfType(arg(a, 1), Array) ? arg(a, 1) : [];
			if (target == null)
				return false;
			var state:Dynamic = Type.createInstance(target, args);
			if (!Std.isOfType(state, FlxState))
				return false;
			backend.MusicBeatState.switchState(cast state);
			return true;
		});
		ls.add('openLuaSubState', function(a) {
			var target:Dynamic = classOf(str(a, 0, ''));
			var args:Array<Dynamic> = Std.isOfType(arg(a, 1), Array) ? arg(a, 1) : [];
			if (target == null || FlxG.state == null)
				return false;
			var sub:Dynamic = Type.createInstance(target, args);
			if (!Std.isOfType(sub, flixel.FlxSubState))
				return false;
			FlxG.state.openSubState(cast sub);
			return true;
		});
	}

	static function keyStatus(a:Array<Dynamic>, status:FlxInputState):Bool
	{
		#if FLX_KEYBOARD
		var key:FlxKey = FlxKey.fromString(str(a, 0, '').toUpperCase());
		if (key == FlxKey.NONE)
			return false;
		return FlxG.keys.checkStatus(key, status);
		#else
		return false;
		#end
	}

	/** Una clase de Haxe o de V-Slice ("funkin.ui.mainmenu.MainMenuState"). */
	static function classOf(name:String):Dynamic
	{
		if (name == null || name.length == 0)
			return null;
		var type:Dynamic = flux.vslice.modules.VSliceTypes.resolve(name);
		if (type != null)
			return type;
		return Type.resolveClass(name);
	}

	static function eventPath(ls:FluxLuaSlice, path:String):Dynamic
	{
		if (ls.currentEvent == null)
			return null;
		if (path.length == 0)
			return ls.currentEvent;
		var value:Dynamic = ls.currentEvent;
		for (part in path.split('.'))
		{
			if (value == null)
				return null;
			value = readField(value, part);
		}
		return value;
	}

	// ----- Propiedades y objetos de Haxe -----

	static function registerProperties(ls:FluxLuaSlice):Void
	{
		var get = function(a:Array<Dynamic>):Dynamic return toLua(getPath(ls, str(a, 0, '')));
		var set = function(a:Array<Dynamic>):Dynamic {
			var path:String = str(a, 0, '');
			if (!setPath(ls, path, arg(a, 1)))
			{
				ls.report(ls.current, ls.current != null ? ls.current.name : 'LuaSlice', 'setProperty', 'no se pudo cambiar $path');
				return false;
			}
			return true;
		};
		ls.add('getProperty', get);
		ls.add('getObjectProperty', get);
		ls.add('getPropertyRef', get);
		ls.add('setProperty', set);
		ls.add('setObjectProperty', set);
		ls.add('setPropertyRef', set);
		ls.add('setProperties', function(a) {
			var first:Dynamic = arg(a, 0);
			if (Std.isOfType(first, String))
				return setMany(ls, getPath(ls, first), arg(a, 1));
			if (first == null)
				return false;
			var ok:Bool = true;
			for (path in Reflect.fields(first))
				if (!setPath(ls, path, Reflect.field(first, path)))
				{
					ok = false;
					ls.report(ls.current, ls.current != null ? ls.current.name : 'LuaSlice', 'setProperties', 'no se pudo cambiar $path');
				}
			return ok;
		});
		ls.add('getProperties', function(a) {
			var result:Dynamic = {};
			var paths:Dynamic = arg(a, 0);
			if (Std.isOfType(paths, Array))
				for (path in (paths : Array<Dynamic>))
				{
					var value:Dynamic = toLua(getPath(ls, Std.string(path)));
					if (value != null)
						Reflect.setField(result, Std.string(path), value);
				}
			return result;
		});
		ls.add('objectExists', a -> getPath(ls, str(a, 0, '')) != null);
		ls.add('callMethod', function(a) {
			var path:String = str(a, 0, '');
			var parts:Array<String> = path.split('.');
			var field:String = parts.pop();
			var target:Dynamic = parts.length == 0 ? root(ls, null) : getPath(ls, parts.join('.'));
			var fn:Dynamic = readField(target, field);
			if (target == null || fn == null || !Reflect.isFunction(fn))
				return null;
			return toLua(Reflect.callMethod(target, fn, a.slice(1)));
		});
		ls.add('classExists', a -> classOf(str(a, 0, '')) != null);
		ls.add('getStaticProperty', function(a) {
			var value:Dynamic = classOf(str(a, 0, ''));
			for (part in str(a, 1, '').split('.'))
				value = readField(value, part);
			return toLua(value);
		});
		ls.add('setStaticProperty', function(a) {
			var parts:Array<String> = str(a, 1, '').split('.');
			var field:String = parts.pop();
			var target:Dynamic = classOf(str(a, 0, ''));
			for (part in parts)
				target = readField(target, part);
			return writeField(target, field, arg(a, 2));
		});
		ls.add('callStatic', function(a) {
			var type:Dynamic = classOf(str(a, 0, ''));
			var fn:Dynamic = readField(type, str(a, 1, ''));
			if (fn == null || !Reflect.isFunction(fn))
				return null;
			return toLua(Reflect.callMethod(type, fn, a.slice(2)));
		});
		ls.add('createInstance', function(a) {
			var tag:String = str(a, 0, '');
			var type:Dynamic = classOf(str(a, 1, ''));
			if (tag.length == 0 || type == null)
				return false;
			var args:Array<Dynamic> = Std.isOfType(arg(a, 2), Array) ? arg(a, 2) : a.slice(2);
			ls.objects.set(tag, Type.createInstance(type, args));
			return true;
		});
		ls.add('storeObject', function(a) {
			var tag:String = str(a, 0, '');
			var value:Dynamic = getPath(ls, str(a, 1, ''));
			if (tag.length == 0 || value == null)
				return false;
			ls.objects.set(tag, value);
			return true;
		});
		ls.add('forgetObject', a -> ls.objects.remove(str(a, 0, '')));
		ls.add('addObjectToState', function(a) {
			var object:Dynamic = getPath(ls, str(a, 0, ''));
			if (!Std.isOfType(object, FlxBasic))
				return false;
			ls.addToState(cast object);
			return true;
		});
		ls.add('removeObjectFromState', function(a) {
			var object:Dynamic = getPath(ls, str(a, 0, ''));
			if (!Std.isOfType(object, FlxBasic))
				return false;
			ls.removeFromState(cast object);
			return true;
		});
		ls.add('destroyObject', function(a) {
			var tag:String = str(a, 0, '');
			var object:Dynamic = getPath(ls, tag);
			if (object == null)
				return false;
			if (Std.isOfType(object, FlxBasic))
			{
				ls.removeFromState(cast object);
				(cast object : FlxBasic).destroy();
			}
			ls.objects.remove(tag);
			return true;
		});
		ls.add('getArrayLength', function(a) {
			var value:Dynamic = getPath(ls, str(a, 0, ''));
			if (Std.isOfType(value, Array))
				return (value : Array<Dynamic>).length;
			var length:Dynamic = readField(value, 'length');
			return length != null ? length : 0;
		});
		ls.add('getArrayItem', function(a) {
			var value:Dynamic = getPath(ls, str(a, 0, ''));
			var index:Int = int(a, 1, 0);
			if (Std.isOfType(value, Array))
				return toLua((value : Array<Dynamic>)[index]);
			return toLua(readField(value, 'members[$index]'));
		});
		ls.add('setArrayItem', function(a) {
			var value:Dynamic = getPath(ls, str(a, 0, ''));
			if (!Std.isOfType(value, Array))
				return false;
			(value : Array<Dynamic>)[int(a, 1, 0)] = arg(a, 2);
			return true;
		});
	}

	// ----- La canción -----

	static function registerGameplay(ls:FluxLuaSlice):Void
	{
		ls.add('getSongPosition', a -> Conductor.songPosition);
		ls.add('getBeat', a -> beatNow(ls));
		ls.add('getStep', a -> stepNow(ls));
		ls.add('getSongName', a -> (game(ls) != null && PlayState.SONG != null) ? PlayState.SONG.song : '');
		ls.add('getDifficulty', a -> game(ls) != null ? difficultyId() : '');
		ls.add('getVariation', a -> game(ls) != null ? variationId() : '');
		ls.add('getStageId', a -> game(ls) != null ? PlayState.curStage : '');
		ls.add('luaStageExists', a -> stageExists(str(a, 0, '')));
		ls.add('changeCharacter', function(a) {
			var game:PlayState = game(ls);
			var role:String = switch (str(a, 0, '').toLowerCase().trim())
			{
				case 'player' | 'bf' | 'boyfriend': 'bf';
				case 'opponent' | 'dad': 'dad';
				case 'girlfriend' | 'gf': 'gf';
				default: null;
			};
			var id:String = str(a, 1, '');
			if (game == null || role == null || id.length == 0)
			{
				ls.warnOnce('changeCharacter', 'usa "player", "opponent" o "girlfriend" y el id de un personaje');
				return false;
			}
			game.triggerEvent('Change Character', role, id, Conductor.songPosition);
			return true;
		});
		ls.add('getPlaybackRate', a -> game(ls) != null ? game(ls).playbackRate : 1);
		ls.add('setPlaybackRate', function(a) {
			var game:PlayState = game(ls);
			if (game != null)
				game.playbackRate = num(a, 0, game.playbackRate);
			return null;
		});
		ls.add('getScrollSpeed', a -> game(ls) != null ? game(ls).songSpeed : 0);
		ls.add('setScrollSpeed', function(a) {
			var game:PlayState = game(ls);
			if (game != null)
				game.songSpeed = num(a, 0, game.songSpeed);
			return null;
		});
		// como las SongNoteData y SongEventData de V-Slice (data: 0-3 jugador, 4-7 oponente)
		ls.add('getChartNotes', function(a) {
			var game:PlayState = game(ls);
			if (game == null)
				return [];
			var list:Array<Dynamic> = [];
			for (note in game.unspawnNotes)
				if (note != null && !note.isSustainNote)
				{
					var data = new flux.vslice.modules.VSliceProxies.VSNoteData(note);
					list.push({
						time: data.time,
						data: data.data,
						length: data.length,
						kind: (data.kind != null && data.kind.length > 0) ? data.kind : null
					});
				}
			return list;
		});
		ls.add('getChartEvents', function(a) {
			var game:PlayState = game(ls);
			if (game == null)
				return [];
			return [
				for (event in game.eventNotes)
					{
						time: event.strumTime,
						eventKind: event.event,
						value: FluxLuaSlice.plain(flux.vslice.modules.FluxVSliceModules.eventValue(event.value1, event.value2)),
						activated: false
					}
			];
		});

		// flechas
		ls.add('setStrumlinePosition', function(a) {
			var strums = strumline(ls, str(a, 0, 'player'));
			var first:objects.StrumNote = firstStrum(strums);
			if (first == null)
				return false;
			var dx:Float = num(a, 1, first.x) - first.x;
			var dy:Float = num(a, 2, first.y) - first.y;
			for (strum in strums.members)
				if (strum != null)
				{
					strum.x += dx;
					strum.y += dy;
				}
			return true;
		});
		ls.add('setStrumlineAlpha', function(a) {
			var strums = strumline(ls, str(a, 0, 'player'));
			if (strums == null)
				return false;
			for (strum in strums.members)
				if (strum != null)
					strum.alpha = num(a, 1, strum.alpha);
			return true;
		});
		ls.add('setStrumlineVisible', function(a) {
			var strums = strumline(ls, str(a, 0, 'player'));
			if (strums == null)
				return false;
			for (strum in strums.members)
				if (strum != null)
					strum.visible = bool(a, 1, strum.visible);
			return true;
		});
		ls.add('setStrumlineNotePosition', function(a) {
			var strums = strumline(ls, str(a, 0, 'player'));
			var strum:objects.StrumNote = strums != null ? strums.members[int(a, 1, 0)] : null;
			if (strum == null)
				return false;
			strum.x = num(a, 2, strum.x);
			strum.y = num(a, 3, strum.y);
			return true;
		});
		ls.add('playStrumlineAnimation', function(a) {
			var strums = strumline(ls, str(a, 0, 'player'));
			var strum:objects.StrumNote = strums != null ? strums.members[int(a, 1, 0)] : null;
			if (strum == null)
				return false;
			switch (str(a, 2, 'static'))
			{
				case 'press':
					strum.playAnim('pressed', true);
				case 'confirm' | 'holdConfirm':
					strum.playAnim('confirm', true);
				case 'splash':
					return false;
				default:
					strum.playAnim('static', true);
			}
			strum.resetAnim = 0;
			return true;
		});

		// estado de la partida
		ls.add('setBotplay', function(a) {
			var game:PlayState = game(ls);
			if (game == null)
				return null;
			var value:Bool = bool(a, 0, game.cpuControlled);
			game.cpuControlled = value;
			if (game.botplayTxt != null)
				game.botplayTxt.visible = value;
			VSliceAdapter.setField(game, 'isBotPlayMode', value); // como en V-Slice: no se guarda el puntaje
			return null;
		});
		ls.add('setPracticeMode', function(a) {
			var game:PlayState = game(ls);
			if (game != null)
				game.practiceMode = bool(a, 0, game.practiceMode);
			return null;
		});
		ls.add('getHealth', a -> game(ls) != null ? game(ls).health : 0);
		ls.add('setHealth', function(a) {
			var game:PlayState = game(ls);
			if (game != null)
				game.health = num(a, 0, game.health);
			return null;
		});
		ls.add('addHealth', function(a) {
			var game:PlayState = game(ls);
			if (game != null)
				game.health += num(a, 0, 0);
			return null;
		});
		ls.add('getScore', a -> game(ls) != null ? game(ls).songScore : 0);
		ls.add('setScore', function(a) {
			var game:PlayState = game(ls);
			if (game != null)
			{
				game.songScore = int(a, 0, game.songScore);
				game.updateScoreText();
			}
			return null;
		});
		ls.add('addScore', function(a) {
			var game:PlayState = game(ls);
			if (game != null)
			{
				game.songScore += int(a, 0, 0);
				game.updateScoreText();
			}
			return null;
		});
		ls.add('getCombo', a -> game(ls) != null ? game(ls).combo : 0);
		ls.add('setCombo', function(a) {
			var game:PlayState = game(ls);
			if (game != null)
				game.combo = int(a, 0, game.combo);
			return null;
		});
		ls.add('getAccuracy', function(a) {
			var game:PlayState = game(ls);
			return (game == null || game.totalPlayed <= 0) ? 0 : game.ratingPercent * 100;
		});
		ls.add('getTallies', function(a) {
			var tallies:VSTallies = new VSTallies();
			var result:Dynamic = {};
			for (name in ['sick', 'good', 'bad', 'shit', 'missed', 'combo', 'maxCombo', 'totalNotesHit', 'totalNotes', 'score'])
			{
				var value:Dynamic = tallies.getValue(name);
				Reflect.setField(result, name, value != null ? value : 0);
			}
			return result;
		});
		ls.add('setVocalsVolume', function(a) {
			var game:PlayState = game(ls);
			if (game == null)
				return null;
			if (game.vocals != null)
				game.vocals.volume = num(a, 0, game.vocals.volume);
			if (game.opponentVocals != null)
				game.opponentVocals.volume = num(a, 1, game.opponentVocals.volume);
			return null;
		});
		ls.add('startCountdown', function(a) {
			if (game(ls) != null)
				game(ls).startCountdown();
			return null;
		});
		ls.add('endSong', function(a) {
			if (game(ls) != null)
				game(ls).endSong();
			return null;
		});
		ls.add('restartSong', function(a) {
			if (game(ls) != null)
				substates.PauseSubState.restartSong(true);
			return null;
		});
		ls.add('getPreference', a -> preference(str(a, 0, '')));
		ls.add('setPreference', a -> setPreference(str(a, 0, ''), arg(a, 1)));
	}

	static function stageExists(id:String):Bool
	{
		if (id == null || id.length == 0)
			return false;
		#if MODS_ALLOWED
		return sys.FileSystem.exists(Paths.getPath('stages/$id.json', TEXT)) || flux.vslice.api.VSliceApi.VSAssets.findFile('data/stages/$id.json') != null;
		#else
		return false;
		#end
	}

	static function strumline(ls:FluxLuaSlice, name:String):flixel.group.FlxGroup.FlxTypedGroup<objects.StrumNote>
	{
		var game:PlayState = game(ls);
		if (game == null)
			return null;
		return switch (name)
		{
			case 'opponent' | 'dad': game.opponentStrums;
			default: game.playerStrums;
		}
	}

	static function firstStrum(strums:flixel.group.FlxGroup.FlxTypedGroup<objects.StrumNote>):objects.StrumNote
	{
		if (strums == null)
			return null;
		for (strum in strums.members)
			if (strum != null)
				return strum;
		return null;
	}

	/** Las opciones de V-Slice (Preferences) con las de Psych. */
	static function preference(name:String):Dynamic
	{
		var field:String = prefField(name);
		if (field != null)
			return Reflect.getProperty(ClientPrefs.data, field);
		try
		{
			return Reflect.getProperty(VSPreferences, name);
		}
		catch (e:Dynamic)
		{
			return null;
		}
	}

	static function setPreference(name:String, value:Dynamic):Bool
	{
		var field:String = prefField(name);
		if (field == null)
			return false;
		try
		{
			Reflect.setProperty(ClientPrefs.data, field, value);
			return true;
		}
		catch (e:Dynamic)
		{
			return false;
		}
	}

	static function prefField(name:String):String
	{
		return switch (name)
		{
			case 'downscroll': 'downScroll';
			case 'middlescroll': 'middleScroll';
			case 'flashingLights': 'flashing';
			case 'zoomCamera': 'camZooms';
			case 'ghostTapping': 'ghostTapping';
			case 'debugDisplay': 'showFPS';
			case 'framerate': 'framerate';
			case 'antialiasing': 'antialiasing';
			case 'autoPause': 'autoPause';
			default: null;
		}
	}

	// ----- Sprites y textos -----

	/** La clave de una imagen sin la "biblioteca" de V-Slice ("shared:stage/bg" -> "stage/bg"). */
	static function assetKey(key:String):String
	{
		var colon:Int = key.indexOf(':');
		if (colon >= 0)
			key = key.substr(colon + 1);
		if (key.startsWith('images/'))
			key = key.substr(7);
		if (key.endsWith('.png'))
			key = key.substr(0, key.length - 4);
		return key;
	}

	static function makeSprite(ls:FluxLuaSlice, tag:String, asset:String, x:Float, y:Float, cameraName:String, zIndex:Int, animated:Bool):Bool
	{
		if (tag.length == 0 || asset.length == 0)
			return false;
		removeSprite(ls, tag);
		var sprite:FlxSprite = new FlxSprite(x, y);
		var key:String = assetKey(asset);
		if (animated)
		{
			var frames:Dynamic = VSPaths.getSparrowAtlas(key);
			if (frames == null)
				return false;
			sprite.frames = frames;
		}
		else
		{
			var graphic:Dynamic = VSPaths.image(key);
			if (graphic == null)
				return false;
			sprite.loadGraphic(graphic);
		}
		sprite.antialiasing = ClientPrefs.data.antialiasing;
		sprite.cameras = [camera(ls, cameraName)];
		VSliceAdapter.setField(sprite, 'zIndex', zIndex);
		ls.sprites.set(tag, sprite);
		ls.addToState(sprite);
		return true;
	}

	static function removeSprite(ls:FluxLuaSlice, tag:String):Bool
	{
		var sprite:FlxSprite = ls.sprites.get(tag);
		if (sprite == null)
			return false;
		ls.sprites.remove(tag);
		ls.removeFromState(sprite);
		sprite.destroy();
		return true;
	}

	static function removeText(ls:FluxLuaSlice, tag:String):Bool
	{
		var text:FlxText = ls.texts.get(tag);
		if (text == null)
			return false;
		ls.texts.remove(tag);
		ls.removeFromState(text);
		text.destroy();
		return true;
	}

	static function makeText(ls:FluxLuaSlice, tag:String, x:Float, y:Float, width:Float, content:String, size:Int, textColor:FlxColor, zIndex:Int,
			cameraName:String):Bool
	{
		if (tag.length == 0)
			return false;
		removeText(ls, tag);
		var text:FlxText = new FlxText(x, y, width, content, size);
		text.color = textColor;
		text.cameras = [camera(ls, cameraName)];
		VSliceAdapter.setField(text, 'zIndex', zIndex);
		ls.texts.set(tag, text);
		ls.addToState(text);
		return true;
	}

	static function registerObjects(ls:FluxLuaSlice):Void
	{
		ls.add('addSprite', a -> makeSprite(ls, str(a, 0, ''), str(a, 1, ''), num(a, 2, 0), num(a, 3, 0), str(a, 4, 'game'), int(a, 5, 0), bool(a, 6, false)));
		ls.add('makeLuaSprite', a -> makeSprite(ls, str(a, 0, ''), str(a, 1, ''), num(a, 2, 0), num(a, 3, 0), str(a, 4, 'game'), int(a, 5, 0), bool(a, 6, false)));
		ls.add('loadGraphic', a -> makeSprite(ls, str(a, 0, ''), str(a, 1, ''), num(a, 2, 0), num(a, 3, 0), str(a, 4, 'game'), int(a, 5, 0), false));
		ls.add('loadSparrow', a -> makeSprite(ls, str(a, 0, ''), str(a, 1, ''), num(a, 2, 0), num(a, 3, 0), str(a, 4, 'game'), int(a, 5, 0), true));
		ls.add('makeAnimatedLuaSprite', a -> makeSprite(ls, str(a, 0, ''), str(a, 1, ''), num(a, 2, 0), num(a, 3, 0), str(a, 4, 'game'), int(a, 5, 0), true));
		ls.add('makeSolidSprite', function(a) {
			var tag:String = str(a, 0, '');
			if (tag.length == 0)
				return false;
			removeSprite(ls, tag);
			var sprite:FlxSprite = new FlxSprite(num(a, 1, 0), num(a, 2, 0));
			sprite.makeGraphic(int(a, 3, 100), int(a, 4, 100), color(a, 5, FlxColor.WHITE));
			sprite.cameras = [camera(ls, str(a, 6, 'game'))];
			VSliceAdapter.setField(sprite, 'zIndex', int(a, 7, 0));
			ls.sprites.set(tag, sprite);
			ls.addToState(sprite);
			return true;
		});
		ls.add('makeGraphic', function(a) {
			var tag:String = str(a, 0, '');
			if (tag.length == 0)
				return false;
			var sprite:FlxSprite = ls.sprites.get(tag);
			if (sprite == null)
			{
				sprite = new FlxSprite();
				ls.sprites.set(tag, sprite);
				ls.addToState(sprite);
			}
			sprite.makeGraphic(int(a, 1, 100), int(a, 2, 100), color(a, 3, FlxColor.WHITE));
			return true;
		});
		ls.add('addLuaSprite', a -> true); // en LuaSlice los sprites ya están en la pantalla
		ls.add('removeSprite', a -> removeSprite(ls, str(a, 0, '')));
		ls.add('removeLuaSprite', a -> removeSprite(ls, str(a, 0, '')));
		ls.add('setSpriteCamera', function(a) {
			var sprite:FlxSprite = ls.sprites.get(str(a, 0, ''));
			if (sprite == null)
				return false;
			sprite.cameras = [camera(ls, str(a, 1, 'game'))];
			return true;
		});

		ls.add('addText', a -> makeText(ls, str(a, 0, ''), num(a, 1, 0), num(a, 2, 0), num(a, 3, 0), str(a, 4, ''), int(a, 5, 16), color(a, 6, FlxColor.WHITE),
			int(a, 7, 0), str(a, 8, 'hud')));
		ls.add('makeLuaText', a -> makeText(ls, str(a, 0, ''), num(a, 3, 0), num(a, 4, 0), num(a, 2, 0), str(a, 1, ''), int(a, 5, 16), color(a, 6, FlxColor.WHITE),
			int(a, 7, 0), str(a, 8, 'hud')));
		var setText = function(a:Array<Dynamic>):Dynamic {
			var text:FlxText = ls.texts.get(str(a, 0, ''));
			if (text == null)
				return false;
			text.text = str(a, 1, text.text);
			return true;
		};
		ls.add('setText', setText);
		ls.add('setTextString', setText);
		ls.add('setTextFormat', function(a) {
			var text:FlxText = ls.texts.get(str(a, 0, ''));
			if (text == null)
				return false;
			text.size = int(a, 1, text.size);
			text.color = color(a, 2, text.color);
			switch (str(a, 3, '').toLowerCase())
			{
				case 'left':
					text.alignment = LEFT;
				case 'center':
					text.alignment = CENTER;
				case 'right':
					text.alignment = RIGHT;
				case 'justify':
					text.alignment = JUSTIFY;
				default:
			}
			text.borderStyle = bool(a, 4, false) ? OUTLINE : NONE;
			text.borderColor = color(a, 5, FlxColor.BLACK);
			return true;
		});
		ls.add('removeText', a -> removeText(ls, str(a, 0, '')));
		ls.add('removeLuaText', a -> removeText(ls, str(a, 0, '')));

		// cualquier objeto por su ruta
		ls.add('setObjectCamera', function(a) {
			var target:Dynamic = getPath(ls, str(a, 0, ''));
			if (!Std.isOfType(target, FlxBasic))
				return false;
			(cast target : FlxBasic).cameras = [camera(ls, str(a, 1, 'game'))];
			return true;
		});
		ls.add('setObjectPosition', function(a) {
			var target:Dynamic = getPath(ls, str(a, 0, ''));
			if (!Std.isOfType(target, FlxObject))
				return false;
			var object:FlxObject = cast target;
			object.setPosition(num(a, 1, object.x), num(a, 2, object.y));
			return true;
		});
		for (field in ['x', 'y', 'width', 'height', 'alpha', 'angle'])
		{
			var name:String = 'getObject' + field.charAt(0).toUpperCase() + field.substr(1);
			ls.add(name, function(a) {
				var value:Dynamic = readField(getPath(ls, str(a, 0, '')), field);
				return value != null ? value : 0;
			});
		}
		ls.add('getObjectVisible', a -> readField(getPath(ls, str(a, 0, '')), 'visible') == true);
		ls.add('setObjectAlpha', a -> writeField(getPath(ls, str(a, 0, '')), 'alpha', num(a, 1, 1)));
		ls.add('setObjectAngle', a -> writeField(getPath(ls, str(a, 0, '')), 'angle', num(a, 1, 0)));
		ls.add('setObjectVisible', a -> writeField(getPath(ls, str(a, 0, '')), 'visible', bool(a, 1, true)));
		ls.add('setObjectColor', a -> writeField(getPath(ls, str(a, 0, '')), 'color', color(a, 1, FlxColor.WHITE)));
		ls.add('setObjectScale', function(a) {
			var target:Dynamic = getPath(ls, str(a, 0, ''));
			if (!Std.isOfType(target, FlxSprite))
				return false;
			var sprite:FlxSprite = cast target;
			sprite.scale.set(num(a, 1, sprite.scale.x), num(a, 2, sprite.scale.y));
			sprite.updateHitbox();
			return true;
		});
		ls.add('setObjectSize', function(a) {
			var target:Dynamic = getPath(ls, str(a, 0, ''));
			if (!Std.isOfType(target, FlxSprite))
				return false;
			var sprite:FlxSprite = cast target;
			sprite.setGraphicSize(int(a, 1, Std.int(sprite.width)), int(a, 2, Std.int(sprite.height)));
			sprite.updateHitbox();
			return true;
		});
		var point = function(field:String) return function(a:Array<Dynamic>):Dynamic {
			var target:Dynamic = getPath(ls, str(a, 0, ''));
			var p:Dynamic = readField(target, field);
			if (p == null)
				return false;
			writeField(p, 'x', num(a, 1, readField(p, 'x')));
			writeField(p, 'y', num(a, 2, readField(p, 'y')));
			return true;
		};
		ls.add('setObjectVelocity', point('velocity'));
		ls.add('setObjectAcceleration', point('acceleration'));
		ls.add('setObjectScrollFactor', point('scrollFactor'));
		ls.add('setObjectZIndex', function(a) {
			var target:Dynamic = getPath(ls, str(a, 0, ''));
			if (!Std.isOfType(target, FlxBasic))
				return false;
			VSliceAdapter.setField(target, 'zIndex', int(a, 1, VSliceAdapter.getZIndex(cast target)));
			ls.refresh();
			return true;
		});
		ls.add('screenCenter', function(a) {
			var target:Dynamic = getPath(ls, str(a, 0, ''));
			if (!Std.isOfType(target, FlxObject))
				return false;
			var axes:FlxAxes = switch (str(a, 1, '').toLowerCase())
			{
				case 'x': X;
				case 'y': Y;
				default: XY;
			};
			(cast target : FlxObject).screenCenter(axes);
			return true;
		});
		ls.add('killObject', function(a) {
			var target:Dynamic = getPath(ls, str(a, 0, ''));
			if (!Std.isOfType(target, FlxBasic))
				return false;
			(cast target : FlxBasic).kill();
			return true;
		});
		ls.add('reviveObject', function(a) {
			var target:Dynamic = getPath(ls, str(a, 0, ''));
			if (!Std.isOfType(target, FlxBasic))
				return false;
			(cast target : FlxBasic).revive();
			return true;
		});
		ls.add('addAnimByPrefix', function(a) {
			var target:Dynamic = getPath(ls, str(a, 0, ''));
			if (!Std.isOfType(target, FlxSprite))
				return false;
			var sprite:FlxSprite = cast target;
			sprite.animation.addByPrefix(str(a, 1, ''), str(a, 2, ''), int(a, 3, 24), bool(a, 4, false));
			if (sprite.animation.curAnim == null)
				sprite.animation.play(str(a, 1, ''));
			return sprite.animation.exists(str(a, 1, ''));
		});
		ls.add('playAnim', function(a) {
			var target:Dynamic = getPath(ls, str(a, 0, ''));
			var anim:String = str(a, 1, '');
			if (target == null || anim.length == 0)
				return false;
			if (Std.isOfType(target, objects.Character))
			{
				var char:objects.Character = cast target;
				if (!char.hasAnimation(anim))
					return false;
				char.playAnim(anim, bool(a, 2, false), bool(a, 3, false), int(a, 4, 0));
				char.specialAnim = true;
				return true;
			}
			if (Std.isOfType(target, FlxSprite))
			{
				var sprite:FlxSprite = cast target;
				if (!sprite.animation.exists(anim))
					return false;
				sprite.animation.play(anim, bool(a, 2, false), bool(a, 3, false), int(a, 4, 0));
				return true;
			}
			return false;
		});
		ls.add('hasAnim', function(a) {
			var target:Dynamic = getPath(ls, str(a, 0, ''));
			if (Std.isOfType(target, objects.Character))
				return (cast target : objects.Character).hasAnimation(str(a, 1, ''));
			if (Std.isOfType(target, FlxSprite))
				return (cast target : FlxSprite).animation.exists(str(a, 1, ''));
			return false;
		});

		// tweens y timers
		var startTween = function(tag:String, target:Dynamic, values:Dynamic, duration:Float, ease:String):Bool {
			if (tag.length == 0 || target == null || values == null)
				return false;
			cancelTween(ls, tag);
			try
			{
				ls.tweens.set(tag, FlxTween.tween(target, values, duration, {
					ease: LuaUtils.getTweenEaseByString(ease),
					onComplete: function(_) {
						ls.tweens.remove(tag);
						ls.callHook('onTweenCompleted', [tag]);
					}
				}));
			}
			catch (e:Dynamic)
			{
				ls.report(ls.current, ls.current != null ? ls.current.name : 'LuaSlice', 'tween', FluxLuaSlice.errorText(e));
				return false;
			}
			return true;
		};
		var tween = function(a:Array<Dynamic>):Dynamic
			return startTween(str(a, 0, ''), getPath(ls, str(a, 1, '')), arg(a, 2), num(a, 3, 1), str(a, 4, 'linear'));
		ls.add('tween', tween);
		ls.add('doTween', tween);
		for (field in ['x', 'y', 'alpha', 'angle'])
		{
			var name:String = 'doTween' + field.charAt(0).toUpperCase() + field.substr(1);
			ls.add(name, function(a) {
				var values:Dynamic = {};
				Reflect.setField(values, field, num(a, 2, 0));
				return startTween(str(a, 0, ''), getPath(ls, str(a, 1, '')), values, num(a, 3, 1), str(a, 4, 'linear'));
			});
		}
		ls.add('cancelTween', a -> cancelTween(ls, str(a, 0, '')));
		ls.add('pauseTween', function(a) {
			var tween:FlxTween = ls.tweens.get(str(a, 0, ''));
			if (tween == null)
				return false;
			tween.active = false;
			return true;
		});
		ls.add('resumeTween', function(a) {
			var tween:FlxTween = ls.tweens.get(str(a, 0, ''));
			if (tween == null)
				return false;
			tween.active = true;
			return true;
		});
		ls.add('runTimer', function(a) {
			var tag:String = str(a, 0, '');
			if (tag.length == 0)
				return false;
			cancelTimer(ls, tag);
			var loops:Int = int(a, 2, 1);
			ls.timers.set(tag, new FlxTimer().start(num(a, 1, 1), function(timer:FlxTimer) {
				if (timer.loopsLeft <= 0 && loops > 0)
					ls.timers.remove(tag);
				ls.callHook('onTimerCompleted', [tag, timer.loopsLeft, loops]);
			}, loops));
			return true;
		});
		ls.add('cancelTimer', a -> cancelTimer(ls, str(a, 0, '')));
	}

	public static function cancelTween(ls:FluxLuaSlice, tag:String):Bool
	{
		var tween:FlxTween = ls.tweens.get(tag);
		if (tween == null)
			return false;
		tween.cancel();
		ls.tweens.remove(tag);
		return true;
	}

	static function cancelTimer(ls:FluxLuaSlice, tag:String):Bool
	{
		var timer:FlxTimer = ls.timers.get(tag);
		if (timer == null)
			return false;
		timer.cancel();
		ls.timers.remove(tag);
		return true;
	}

	// ----- Sonido y video -----

	static function registerMedia(ls:FluxLuaSlice):Void
	{
		ls.add('playSound', function(a) {
			var tag:String = str(a, 0, '');
			var key:String = str(a, 1, '');
			if (tag.length == 0 || key.length == 0)
				return false;
			stopSound(ls, tag);
			var asset:Dynamic = VSPaths.sound(assetKey(key));
			if (asset == null)
				return false;
			var looped:Bool = bool(a, 3, false);
			var sound:FlxSound = null;
			sound = FlxG.sound.play(asset, num(a, 2, 1), looped, null, true, function() {
				if (!looped && ls.sounds.get(tag) == sound)
					ls.sounds.remove(tag);
			});
			ls.sounds.set(tag, sound);
			return true;
		});
		ls.add('stopSound', a -> stopSound(ls, str(a, 0, '')));
		ls.add('pauseSound', function(a) {
			var sound:FlxSound = ls.sounds.get(str(a, 0, ''));
			if (sound == null)
				return false;
			sound.pause();
			return true;
		});
		ls.add('resumeSound', function(a) {
			var sound:FlxSound = ls.sounds.get(str(a, 0, ''));
			if (sound == null)
				return false;
			sound.resume();
			return true;
		});
		ls.add('setSoundVolume', function(a) {
			var sound:FlxSound = ls.sounds.get(str(a, 0, ''));
			if (sound == null)
				return false;
			sound.volume = num(a, 1, sound.volume);
			return true;
		});
		ls.add('setSoundPitch', function(a) {
			var sound:FlxSound = ls.sounds.get(str(a, 0, ''));
			if (sound == null)
				return false;
			#if FLX_PITCH
			sound.pitch = num(a, 1, 1);
			#end
			return true;
		});
		ls.add('soundExists', a -> ls.sounds.exists(str(a, 0, '')));
		ls.add('playMusic', function(a) {
			var asset:Dynamic = VSPaths.music(assetKey(str(a, 0, '')));
			if (asset == null)
				return false;
			FlxG.sound.playMusic(asset, num(a, 1, 1), bool(a, 2, true));
			return true;
		});
		ls.add('stopMusic', function(a) {
			if (FlxG.sound.music != null)
				FlxG.sound.music.stop();
			return null;
		});
		ls.add('pauseMusic', function(a) {
			if (FlxG.sound.music != null)
				FlxG.sound.music.pause();
			return null;
		});
		ls.add('resumeMusic', function(a) {
			if (FlxG.sound.music != null)
				FlxG.sound.music.resume();
			return null;
		});
		ls.add('setMusicVolume', function(a) {
			if (FlxG.sound.music != null)
				FlxG.sound.music.volume = num(a, 0, FlxG.sound.music.volume);
			return null;
		});

		ls.add('playVideo', function(a) {
			#if VIDEOS_ALLOWED
			var game:PlayState = game(ls);
			var name:String = str(a, 0, '').replace('\\', '/');
			if (game == null || name.length == 0)
				return false;
			var slash:Int = name.lastIndexOf('videos/');
			if (slash >= 0)
				name = name.substr(slash + 7);
			if (name.endsWith('.mp4'))
				name = name.substr(0, name.length - 4);
			game.startVideo(name, true);
			return game.videoCutscene != null;
			#else
			return false;
			#end
		});
		#if VIDEOS_ALLOWED
		ls.add('pauseVideo', function(a) {
			var game:PlayState = game(ls);
			if (game != null && game.videoCutscene != null)
				game.videoCutscene.pause();
			return null;
		});
		ls.add('resumeVideo', function(a) {
			var game:PlayState = game(ls);
			if (game != null && game.videoCutscene != null)
				game.videoCutscene.resume();
			return null;
		});
		ls.add('finishVideo', function(a) {
			var game:PlayState = game(ls);
			if (game != null && game.videoCutscene != null)
				@:privateAccess game.videoCutscene.finishVideo();
			return null;
		});
		ls.add('isVideoPlaying', a -> game(ls) != null && game(ls).videoCutscene != null);
		#end
	}

	static function stopSound(ls:FluxLuaSlice, tag:String):Bool
	{
		var sound:FlxSound = ls.sounds.get(tag);
		if (sound == null)
			return false;
		ls.sounds.remove(tag);
		sound.stop();
		return true;
	}

	// ----- Cámaras -----

	static var cameraTweens:Array<FlxTween> = [];
	static var speedTween:FlxTween = null;

	static function registerCameras(ls:FluxLuaSlice):Void
	{
		ls.add('setCamZoom', function(a) {
			camera(ls, str(a, 1, 'game')).zoom = num(a, 0, camera(ls, str(a, 1, 'game')).zoom);
			return true;
		});
		ls.add('setCameraZoom', function(a) {
			var cam:FlxCamera = camera(ls, str(a, 0, 'game'));
			cam.zoom = num(a, 1, cam.zoom);
			return null;
		});
		ls.add('cameraFlash', function(a) {
			if (ClientPrefs.data.flashing)
				camera(ls, str(a, 0, 'game')).flash(color(a, 1, FlxColor.WHITE), num(a, 2, 1), null, true);
			return null;
		});
		ls.add('cameraFade', function(a) {
			camera(ls, str(a, 0, 'game')).fade(color(a, 1, FlxColor.BLACK), num(a, 2, 1), bool(a, 3, false), null, true);
			return null;
		});
		ls.add('cameraShake', function(a) {
			camera(ls, str(a, 0, 'game')).shake(num(a, 1, 0.01), num(a, 2, 0.5));
			return null;
		});
		ls.add('setCameraAlpha', function(a) {
			var cam:FlxCamera = camera(ls, str(a, 0, 'game'));
			cam.alpha = num(a, 1, cam.alpha);
			return null;
		});
		ls.add('setCameraBgColor', function(a) {
			var cam:FlxCamera = camera(ls, str(a, 0, 'game'));
			cam.bgColor = color(a, 1, cam.bgColor);
			return null;
		});
		ls.add('setCameraVisible', function(a) {
			var cam:FlxCamera = camera(ls, str(a, 0, 'game'));
			cam.visible = bool(a, 1, cam.visible);
			return null;
		});
		ls.add('setCameraPosition', function(a) {
			var cam:FlxCamera = camera(ls, str(a, 0, 'game'));
			cam.x = num(a, 1, cam.x);
			cam.y = num(a, 2, cam.y);
			return null;
		});
		ls.add('setCameraFollow', function(a) {
			var game:PlayState = game(ls);
			if (game == null)
				return null;
			@:privateAccess game.isCameraOnForcedPos = true;
			game.camFollow.setPosition(num(a, 0, game.camFollow.x), num(a, 1, game.camFollow.y));
			return null;
		});
		ls.add('setCameraBop', function(a) {
			var game:PlayState = game(ls);
			if (game == null)
				return null;
			// V-Slice: 1.015 = salta un 1.5 %; en Psych camZoomingMult multiplica ese 1.5 %
			var intensity:Float = num(a, 0, 1.015);
			game.camZoomingMult = intensity > 1 ? (intensity - 1) / 0.015 : 0;
			return null;
		});
		ls.add('setHealthBarColors', function(a) {
			var game:PlayState = game(ls);
			if (game != null && game.healthBar != null)
				game.healthBar.setColors(color(a, 0, FlxColor.RED), color(a, 1, FlxColor.LIME));
			return null;
		});
		ls.add('resetCamera', function(a) {
			var game:PlayState = game(ls);
			if (game == null)
				return null;
			cancelCameraTweens();
			if (bool(a, 0, true))
				FlxG.camera.zoom = game.defaultCamZoom;
			if (bool(a, 1, true))
			{
				@:privateAccess game.isCameraOnForcedPos = false;
				game.moveCameraSection();
			}
			if (bool(a, 2, true))
				FlxG.camera.snapToTarget();
			return null;
		});
		ls.add('tweenCameraZoom', function(a) {
			var game:PlayState = game(ls);
			if (game == null)
				return null;
			var zoom:Float = num(a, 0, 1);
			var target:Float = bool(a, 2, false) ? zoom : zoom * stageZoom(game);
			var duration:Float = num(a, 1, 0);
			if (duration <= 0)
			{
				game.defaultCamZoom = target;
				FlxG.camera.zoom = target;
				return null;
			}
			cameraTweens.push(FlxTween.tween(game, {defaultCamZoom: target}, duration, {ease: LuaUtils.getTweenEaseByString(str(a, 3, 'linear'))}));
			return null;
		});
		ls.add('tweenCameraToPosition', function(a) {
			var game:PlayState = game(ls);
			if (game == null)
				return null;
			@:privateAccess game.isCameraOnForcedPos = true;
			var duration:Float = num(a, 2, 0);
			if (duration <= 0)
			{
				game.camFollow.setPosition(num(a, 0, 0), num(a, 1, 0));
				return null;
			}
			cameraTweens.push(FlxTween.tween(game.camFollow, {x: num(a, 0, 0), y: num(a, 1, 0)}, duration,
				{ease: LuaUtils.getTweenEaseByString(str(a, 3, 'linear'))}));
			return null;
		});
		ls.add('cancelCameraTweens', function(a) {
			cancelCameraTweens();
			return null;
		});
		ls.add('tweenScrollSpeed', function(a) {
			var game:PlayState = game(ls);
			if (game == null)
				return null;
			if (speedTween != null)
				speedTween.cancel();
			var duration:Float = num(a, 1, 0);
			if (duration <= 0)
				game.songSpeed = num(a, 0, 1);
			else
				speedTween = FlxTween.tween(game, {songSpeed: num(a, 0, 1)}, duration, {ease: LuaUtils.getTweenEaseByString(str(a, 2, 'linear'))});
			return null;
		});
		ls.add('cancelScrollSpeedTweens', function(a) {
			if (speedTween != null)
				speedTween.cancel();
			speedTween = null;
			return null;
		});

		// rutas
		ls.add('pathImage', a -> filePath('images/${assetKey(str(a, 0, ''))}.png'));
		ls.add('pathSound', a -> filePath('sounds/${assetKey(str(a, 0, ''))}.${Paths.SOUND_EXT}'));
		ls.add('pathMusic', a -> filePath('music/${assetKey(str(a, 0, ''))}.${Paths.SOUND_EXT}'));
		ls.add('pathFont', a -> Paths.font(str(a, 0, '')));
		ls.add('pathFile', a -> filePath(str(a, 0, '')));
		ls.add('pathJson', a -> filePath('data/${str(a, 0, '')}.json'));
	}

	static function filePath(file:String):String
	{
		var found:String = flux.vslice.api.VSliceApi.VSAssets.findFile(file);
		return found != null ? found : Paths.getPath(file);
	}

	static function stageZoom(game:PlayState):Float
	{
		var stage:Dynamic = VSliceAdapter.getField(game, 'currentStage');
		var zoom:Dynamic = (stage != null && stage != VSliceAdapter.UNHANDLED) ? readField(stage, 'camZoom') : null;
		return (Std.isOfType(zoom, Float) || Std.isOfType(zoom, Int)) ? zoom : 1;
	}

	static function cancelCameraTweens():Void
	{
		for (tween in cameraTweens)
			if (tween != null)
				tween.cancel();
		cameraTweens = [];
	}

	// ----- Opciones y guardado -----

	static function registerOptions(ls:FluxLuaSlice):Void
	{
		ls.add('defineLuaOption', a -> FluxLuaSliceOptions.define(str(a, 0, ''), arg(a, 1)));
		ls.add('getLuaOption', a -> FluxLuaSliceOptions.get(str(a, 0, ''), arg(a, 1)));
		ls.add('setLuaOption', a -> FluxLuaSliceOptions.set(str(a, 0, ''), arg(a, 1), bool(a, 2, true)));
		ls.add('hasLuaOption', a -> FluxLuaSliceOptions.has(str(a, 0, '')));
		ls.add('removeLuaOption', a -> FluxLuaSliceOptions.remove(str(a, 0, ''), bool(a, 1, true)));
		ls.add('getLuaOptions', a -> FluxLuaSliceOptions.all());
		ls.add('createLuaOptionPage', a -> FluxLuaSliceOptions.createPage(ls, str(a, 0, ''), str(a, 1, ''), int(a, 2, -1)));
		ls.add('addLuaCheckbox', a -> FluxLuaSliceOptions.addItem(ls, str(a, 0, ''), {
			kind: 'checkbox',
			key: str(a, 1, ''),
			label: str(a, 2, ''),
			description: str(a, 3, ''),
			defaultValue: bool(a, 4, false)
		}));
		ls.add('addLuaNumber', a -> FluxLuaSliceOptions.addItem(ls, str(a, 0, ''), {
			kind: 'number',
			key: str(a, 1, ''),
			label: str(a, 2, ''),
			description: str(a, 3, ''),
			defaultValue: num(a, 4, 0),
			min: num(a, 5, 0),
			max: num(a, 6, 1),
			step: num(a, 7, 0.1),
			precision: int(a, 8, 1)
		}));
		ls.add('addLuaEnum', function(a) {
			var values:Array<String> = Std.isOfType(arg(a, 4), Array) ? [for (v in (arg(a, 4) : Array<Dynamic>)) Std.string(v)] : [];
			return FluxLuaSliceOptions.addItem(ls, str(a, 0, ''), {
				kind: 'enum',
				key: str(a, 1, ''),
				label: str(a, 2, ''),
				description: str(a, 3, ''),
				defaultValue: str(a, 5, values.length > 0 ? values[0] : ''),
				values: values
			});
		});
		ls.add('getLuaSave', a -> FluxLuaSliceOptions.getSave(str(a, 0, ''), arg(a, 1)));
		ls.add('setLuaSave', a -> FluxLuaSliceOptions.setSave(str(a, 0, ''), arg(a, 1)));
		ls.add('flushSave', function(a) {
			FluxLuaSliceOptions.flush();
			return null;
		});
	}

	// ----- Shaders -----

	static function registerShaders(ls:FluxLuaSlice):Void
	{
		#if (!flash && sys)
		var create = function(tag:String, frag:String, vert:String):Bool {
			if (tag.length == 0 || !ClientPrefs.data.shaders)
				return false;
			try
			{
				ls.shaders.set(tag, new flixel.addons.display.FlxRuntimeShader(frag, vert));
				return true;
			}
			catch (e:Dynamic)
			{
				ls.report(ls.current, ls.current != null ? ls.current.name : 'LuaSlice', 'shader $tag', FluxLuaSlice.errorText(e));
				return false;
			}
		};
		// shaders/<nombre>.frag (y .vert) del mod
		var byName = function(a:Array<Dynamic>):Dynamic {
			var name:String = str(a, 0, '');
			var tag:String = str(a, 1, '');
			if (tag.length == 0)
				tag = name;
			return create(tag, shaderCode('shaders/$name.frag'), shaderCode('shaders/$name.vert'));
		};
		ls.add('initLuaShaderRaw', byName);
		// una ruta al .frag o el código del shader
		ls.add('createShader', a -> create(str(a, 0, ''), shaderSource(str(a, 1, '')), shaderSource(str(a, 2, ''))));
		ls.add('destroyShader', a -> ls.shaders.remove(str(a, 0, '')));
		ls.add('luaShaderExists', a -> ls.shaders.exists(str(a, 0, '')));
		ls.add('setShaderFloat', function(a) {
			var shader = runtimeShader(ls, str(a, 0, ''));
			if (shader == null)
				return false;
			shader.setFloat(str(a, 1, ''), num(a, 2, 0));
			return true;
		});
		ls.add('setShaderFloatArray', function(a) {
			var shader = runtimeShader(ls, str(a, 0, ''));
			var values:Dynamic = arg(a, 2);
			if (shader == null || !Std.isOfType(values, Array))
				return false;
			shader.setFloatArray(str(a, 1, ''), [for (v in (values : Array<Dynamic>)) (v : Float)]);
			return true;
		});
		ls.add('setShaderInt', function(a) {
			var shader = runtimeShader(ls, str(a, 0, ''));
			if (shader == null)
				return false;
			shader.setInt(str(a, 1, ''), int(a, 2, 0));
			return true;
		});
		ls.add('setShaderBool', function(a) {
			var shader = runtimeShader(ls, str(a, 0, ''));
			if (shader == null)
				return false;
			shader.setBool(str(a, 1, ''), bool(a, 2, false));
			return true;
		});
		ls.add('setShaderColor', function(a) {
			var shader = runtimeShader(ls, str(a, 0, ''));
			if (shader == null)
				return false;
			var name:String = str(a, 1, 'color');
			var c:FlxColor = color(a, 2, FlxColor.WHITE);
			var param:Dynamic = Reflect.field(shader.data, name);
			var type:String = param != null ? Std.string(Reflect.field(param, 'type')).toLowerCase() : '';
			shader.setFloatArray(name, type.endsWith('3') ? [c.redFloat, c.greenFloat, c.blueFloat] : [c.redFloat, c.greenFloat, c.blueFloat, c.alphaFloat]);
			return true;
		});
		ls.add('tweenShaderFloat', function(a) {
			var shaderTag:String = str(a, 0, '');
			var shader = runtimeShader(ls, shaderTag);
			if (shader == null)
				return false;
			var property:String = str(a, 1, 'amount');
			var tag:String = str(a, 6, 'shader:$shaderTag:$property');
			cancelTween(ls, tag);
			ls.tweens.set(tag, FlxTween.num(num(a, 2, 0), num(a, 3, 1), num(a, 4, 1), {
				ease: LuaUtils.getTweenEaseByString(str(a, 5, 'linear')),
				onComplete: function(_) {
					ls.tweens.remove(tag);
					ls.callHook('onTweenCompleted', [tag]);
				}
			}, function(value:Float) shader.setFloat(property, value)));
			return true;
		});
		ls.add('applyShader', function(a) {
			var shader = runtimeShader(ls, str(a, 0, ''));
			var target:Dynamic = shaderTarget(ls, str(a, 1, ''));
			if (shader == null || !Std.isOfType(target, FlxSprite))
				return false;
			(cast target : FlxSprite).shader = shader;
			return true;
		});
		ls.add('clearShader', function(a) {
			var target:Dynamic = shaderTarget(ls, str(a, 0, ''));
			if (!Std.isOfType(target, FlxSprite))
				return false;
			(cast target : FlxSprite).shader = null;
			return true;
		});
		ls.add('applyCameraShader', function(a) {
			var shader = runtimeShader(ls, str(a, 0, ''));
			if (shader == null)
				return false;
			camera(ls, str(a, 1, 'game')).filters = [new openfl.filters.ShaderFilter(shader)];
			return true;
		});
		ls.add('clearCameraShader', function(a) {
			camera(ls, str(a, 0, 'game')).filters = [];
			return true;
		});
		#end
	}

	#if (!flash && sys)
	static function runtimeShader(ls:FluxLuaSlice, tag:String):flixel.addons.display.FlxRuntimeShader
	{
		var shader:Dynamic = ls.shaders.get(tag);
		return Std.isOfType(shader, flixel.addons.display.FlxRuntimeShader) ? cast shader : null;
	}
	#end

	/** El sprite de un shader: un sprite de Lua, un personaje o "object:<nombre>" del escenario. */
	static function shaderTarget(ls:FluxLuaSlice, name:String):Dynamic
	{
		if (name.startsWith('object:'))
		{
			var id:String = name.substr(7);
			var game:PlayState = game(ls);
			if (game != null)
			{
				if (game.variables.exists(id))
					return game.variables.get(id);
				var stage:Dynamic = VSliceAdapter.getField(game, 'currentStage');
				var getter:Dynamic = (stage != null && stage != VSliceAdapter.UNHANDLED) ? readField(stage, 'getNamedProp') : null;
				if (getter != null && Reflect.isFunction(getter))
					return Reflect.callMethod(stage, getter, [id]);
			}
			return null;
		}
		return getPath(ls, name);
	}

	static function shaderCode(file:String):String
	{
		var path:String = flux.vslice.api.VSliceApi.VSAssets.findFile(file);
		return (path != null && sys.FileSystem.exists(path)) ? sys.io.File.getContent(path) : null;
	}

	/** Una ruta (assets/..., mods/..., shaders/x.frag) o el código mismo. */
	static function shaderSource(value:String):String
	{
		if (value == null || value.length == 0)
			return null;
		if (value.contains('void main') || value.contains('#pragma'))
			return value;
		if (sys.FileSystem.exists(value))
			return sys.io.File.getContent(value);
		return shaderCode(value);
	}

	// ----- Lo que Flux todavía no tiene -----

	static function registerUnsupported(ls:FluxLuaSlice):Void
	{
		for (name in [
			'changeStage', 'startConversation', 'createLuaMenu', 'createLuaImageMenu', 'addLuaMainMenuItem', 'configureLuaPauseMenu', 'setLuaPauseOptions',
			'setLuaPauseOptionsBehavior', 'setLuaPauseMenuItem', 'setLuaMenuItems', 'setLuaMenuPosition', 'showLuaMenu', 'hideLuaMenu', 'removeLuaMenu',
			'getLuaMenuSelected'
		])
			ls.add(name, function(a) {
				ls.warnOnce(name, '$name de LuaSlice todavía no está en SKEngine');
				return false;
			});
	}
}
#end
