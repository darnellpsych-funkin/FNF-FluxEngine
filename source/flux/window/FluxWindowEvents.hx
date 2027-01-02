package flux.window;

import lime.app.Application;
import lime.ui.Window;
import openfl.display.BitmapData;
import openfl.display.PNGEncoderOptions;

/**
 * Flux Engine: los eventos de chart que cambian la ventana del juego y, si el jugador lo permite, el escritorio de Windows. Al
 * salir de la canción (o del juego) todo vuelve a como estaba.
 *
 * - La ventana (SK Options > Ventana y escritorio > Eventos de la ventana, prendido): colores, esquinas y barra oscura
 *   (Windows), transparencia, título, temblor y centrarla (todos los sistemas de computadora).
 * - El escritorio (apagado hasta que el jugador lo prenda, cada cosa por separado): esconder la barra de tareas y los íconos,
 *   correr los íconos, cambiar el fondo de pantalla y sacar una foto de la pantalla. Solo en Windows.
 * - `GDI Effect`: los mismos efectos, pero dibujados adentro del juego (FluxScreenEffects).
 *
 * Los nombres de los eventos, sus valores y los interruptores vienen de Cheetah Engine
 * (https://github.com/Cheetahbrawl291/FNFCheetahEngine, licencia Apache 2.0, source/backend/WindowsIntegrations.hx), de Cheetah e
 * IamDanteDev, que usa SL-Windows-API, de Slushi. Qué cambió: está hecho de nuevo y sin esa biblioteca; todo se devuelve al
 * salir de la canción y no solo al cerrar el juego, el fondo de pantalla no queda guardado en Windows, y los efectos GDI no tocan
 * las otras ventanas.
 */
class FluxWindowEvents
{
	/** Para el editor de charts. */
	public static final EDITOR:Array<Array<String>> = [
		['Window Title', "Cambia el título de la ventana.\n\nValue 1: el texto (vacío: el de siempre)"],
		['Window Shake', "Hace temblar la ventana del juego\n(si no está en pantalla completa).\n\nValue 1: segundos (0.3)\nValue 2: cuántos pixeles (12)"],
		['Center Window', "Pone la ventana en el medio de la pantalla."],
		['Window Opacity', "Hace transparente la ventana.\n\nValue 1: de 0.1 a 1 (1: normal)"],
		['Window Dark Mode', "Barra de título oscura (Windows 10 y 11).\n\nValue 1: true o false"],
		['Window Border Color', "El color del borde de la ventana\n(solo Windows 11).\n\nValue 1: R,G,B (255,0,0) o FF0000\n(vacío: el de siempre)"],
		['Window Title Color', "El color de la barra de título\n(solo Windows 11).\n\nValue 1: R,G,B o FF0000"],
		['Window Text Color', "El color del texto de la barra de título\n(solo Windows 11).\n\nValue 1: R,G,B o FF0000"],
		['Window Corner', "Las esquinas de la ventana (Windows 11).\n\nValue 1: 0 las de siempre, 1 rectas,\n2 redondas, 3 poco redondas"],
		['GDI Effect', "Un efecto en toda la pantalla del juego.\n\nValue 1: ScreenTunnel, ScreenGlitches,\nScreenBlink, ScreenShake, DrawIcons\no SetTitleTextToWindows\nValue 2: on u off (on:50 = cada 50 ms)"],
		['Hide Taskbar', "Esconde la barra de tareas de Windows\n(si el jugador lo permite en SK Options).\n\nValue 1: true o false"],
		['Hide Desktop Icons', "Esconde los íconos del escritorio\n(Windows, si el jugador lo permite).\n\nValue 1: true o false"],
		['Move Desktop Icons', "Corre todos los íconos del escritorio\n(Windows, si el jugador lo permite).\n\nValue 1: X\nValue 2: Y (0 y 0: su lugar)"],
		['Change Wallpaper', "Cambia el fondo de pantalla\n(Windows, si el jugador lo permite).\n\nValue 1: una imagen de images/\n(vacío: el de siempre)"],
		['Screen Capture', "Saca una foto de la pantalla y la guarda\n(Windows, si el jugador lo permite).\n\nValue 1: dónde, por ejemplo captura o\nmods/MiMod/images/captura.png"]
	];

	// lo que se cambió, y cómo se devuelve
	static var changes:Map<String, Void->Void> = new Map();
	static var photos:Array<String> = [];

	static var window(get, never):Window;
	static function get_window():Window
		return Application.current != null ? Application.current.window : null;

	public static function init():Void
	{
		Application.current.onExit.add(function(_) exit());
	}

	/** PlayState.triggerEvent. */
	public static function trigger(name:String, value1:String, value2:String):Void
	{
		if (!Lambda.exists(EDITOR, one -> one[0] == name)) return;
		if (!ClientPrefs.data.windowEvents || window == null) return;
		value1 = value1 != null ? value1.trim() : '';
		value2 = value2 != null ? value2.trim() : '';
		switch (name)
		{
			case 'Window Title':
				title(value1);
			case 'GDI Effect':
				var parts:Array<String> = value2.toLowerCase().split(':');
				FluxScreenEffects.set(value1, yes(parts[0], true), parts.length > 1 ? Std.parseFloat(parts[1]) : 0);
				changes.set('effects', FluxScreenEffects.clear);
			#if desktop
			case 'Window Shake':
				var time:Float = Std.parseFloat(value1), size:Float = Std.parseFloat(value2);
				shake(Math.isNaN(time) ? 0.3 : time, Math.isNaN(size) ? 12 : size);
			case 'Center Window':
				center();
			case 'Window Opacity':
				var opacity:Float = Std.parseFloat(value1);
				if (Math.isNaN(opacity)) opacity = 1;
				window.opacity = Math.max(0.1, Math.min(1, opacity)); // (sin llegar a 0: no se vería el juego)
				changes.set('opacity', function() window.opacity = 1);
			case 'Window Dark Mode':
				FluxWindowNative.darkMode(yes(value1, true));
				changes.set('dark', function() FluxWindowNative.darkMode(false));
			case 'Window Border Color':
				paint('border', value1, FluxWindowNative.borderColor);
			case 'Window Title Color':
				paint('caption', value1, FluxWindowNative.captionColor);
			case 'Window Text Color':
				paint('text', value1, FluxWindowNative.textColor);
			case 'Window Corner':
				var style:Null<Int> = Std.parseInt(value1);
				FluxWindowNative.corner(style != null && style >= 0 && style <= 3 ? style : 0);
				changes.set('corner', function() FluxWindowNative.corner(0));
			#end
			#if windows
			case 'Hide Taskbar':
				if (!can('windowDesktop', name)) return;
				var hide:Bool = yes(value1, true);
				FluxWindowNative.taskbar(!hide);
				remember('taskbar', hide, function() FluxWindowNative.taskbar(true));
			case 'Hide Desktop Icons':
				if (!can('windowDesktop', name)) return;
				var hide:Bool = yes(value1, true);
				FluxWindowNative.desktopIcons(!hide);
				remember('icons', hide, function() FluxWindowNative.desktopIcons(true));
			case 'Move Desktop Icons':
				if (!can('windowDesktop', name)) return;
				var x:Null<Int> = Std.parseInt(value1), y:Null<Int> = Std.parseInt(value2);
				if (x == null) x = 0;
				if (y == null) y = 0;
				FluxWindowNative.moveDesktopIcons(x, y);
				remember('moved', x != 0 || y != 0, function() FluxWindowNative.moveDesktopIcons(0, 0));
			case 'Change Wallpaper':
				if (!can('windowWallpaper', name)) return;
				wallpaper(value1);
			case 'Screen Capture':
				if (!can('windowScreen', name)) return;
				capture(value1);
			#end
			default:
		}
	}

	static function can(option:String, event:String):Bool
	{
		if (flux.safety.FluxFileGuard.option(option)) return true;
		trace('[SK] "$event" está apagado en SK Options > Ventana y escritorio');
		return false;
	}

	/** Un sí o no escrito de cualquier forma. */
	static function yes(value:String, other:Bool):Bool
		return switch (value.toLowerCase())
		{
			case 'true', '1', 'on', 'yes', 'si', 'sí': true;
			case 'false', '0', 'off', 'no': false;
			default: other;
		}

	// ------------------------------------------------------------------
	// La ventana
	// ------------------------------------------------------------------

	static var normalTitle:String = null;

	public static function title(text:String):Void
	{
		if (normalTitle == null) normalTitle = window.title;
		window.title = text.length > 0 ? text : normalTitle;
		changes.set('title', function() window.title = normalTitle);
	}

	static function paint(key:String, value:String, apply:Int->Bool):Void
	{
		var color:Int = -1;
		if (value.contains(','))
		{
			var parts:Array<Null<Int>> = [for (one in value.split(',')) Std.parseInt(one.trim())];
			if (parts.length < 3 || parts[0] == null || parts[1] == null || parts[2] == null) return;
			color = FlxColor.fromRGB(parts[0], parts[1], parts[2]).to24Bit();
		}
		else if (value.length > 0)
		{
			var found:Null<FlxColor> = FlxColor.fromString(value.startsWith('#') || value.startsWith('0x') ? value : '#$value');
			if (found == null) return;
			color = found.to24Bit();
		}
		apply(color);
		changes.set(key, function() apply(-1));
	}

	#if desktop
	// (en pantalla completa o maximizada no se mueve)
	static function movable():Bool
		return !window.fullscreen && !window.maximized && !window.minimized;

	static function center():Void
	{
		if (!movable() || window.display == null) return;
		stopShake();
		var area = window.display.bounds;
		window.move(Std.int(area.x + (area.width - window.width) / 2), Std.int(area.y + (area.height - window.height) / 2));
	}

	static var shakeTime:Float = 0;
	static var shakeTotal:Float = 0;
	static var shakeSize:Float = 0;
	static var homeX:Int = 0;
	static var homeY:Int = 0;

	static function shake(time:Float, size:Float):Void
	{
		size = flux.accessibility.FluxAccessibility.shakeIntensity(Math.min(200, Math.abs(size)));
		if (time <= 0 || size <= 0 || !movable()) return;
		if (shakeTime <= 0)
		{
			homeX = window.x;
			homeY = window.y;
			FlxG.signals.postUpdate.add(updateShake);
		}
		shakeTime = shakeTotal = Math.min(60, time);
		shakeSize = size;
		changes.set('shake', stopShake);
	}

	static function updateShake():Void
	{
		shakeTime -= FlxG.elapsed;
		if (shakeTime <= 0 || !movable())
		{
			stopShake();
			return;
		}
		var size:Float = shakeSize * shakeTime / shakeTotal; // se va calmando
		window.move(homeX + Std.int((Math.random() * 2 - 1) * size), homeY + Std.int((Math.random() * 2 - 1) * size));
	}

	static function stopShake():Void
	{
		if (!FlxG.signals.postUpdate.has(updateShake)) return;
		FlxG.signals.postUpdate.remove(updateShake);
		shakeTime = 0;
		if (movable()) window.move(homeX, homeY);
	}
	#end

	// ------------------------------------------------------------------
	// El escritorio
	// ------------------------------------------------------------------

	#if windows
	/** Anota cómo se devuelve algo del escritorio, también en la partida guardada por si el juego se cierra de golpe. */
	static function remember(key:String, changed:Bool, undo:Void->Void):Void
	{
		if (changed) changes.set(key, undo);
		else changes.remove(key);
		var list:Array<String> = [for (one in ['taskbar', 'icons', 'moved']) if (changes.exists(one)) one];
		var old:Array<String> = FlxG.save.data.windowChanges;
		if ((old != null ? old.join(',') : '') == list.join(',')) return;
		FlxG.save.data.windowChanges = list.length > 0 ? list : null;
		FlxG.save.flush();
	}

	static function wallpaper(name:String):Void
	{
		if (name.length < 1)
		{
			FluxWindowNative.restoreWallpaper();
			changes.remove('wallpaper');
			return;
		}
		var file:String = imageFile(name);
		if (file == null)
		{
			trace('[SK] Change Wallpaper: no existe la imagen "$name"');
			return;
		}
		if (FluxWindowNative.wallpaper(file)) changes.set('wallpaper', function() FluxWindowNative.restoreWallpaper());
	}

	/** La ruta entera de una imagen del juego o de un mod: "fondo" (images/fondo.png) o "mods/MiMod/images/fondo.png". */
	static function imageFile(name:String):String
	{
		if (name.contains('..') || haxe.io.Path.isAbsolute(name) || name.contains(':')) return null;
		var end:String = haxe.io.Path.extension(name).toLowerCase();
		var file:String = ['png', 'jpg', 'jpeg', 'bmp'].contains(end) && FileSystem.exists(name) ? name : Paths.getPath('images/$name.png', IMAGE);
		if (!FileSystem.exists(file)) return null;
		return haxe.io.Path.join([Sys.getCwd(), file]).split('/').join('\\');
	}

	static function capture(name:String):Void
	{
		if (name.length < 1) name = 'captura';
		if (!name.toLowerCase().endsWith('.png')) name += '.png';
		var file:String = name.contains('/') || name.contains('\\') ? name : 'screenshots/$name';
		var inPhotos:Bool = file.startsWith('screenshots/') && !file.contains('..');
		if (!inPhotos && !flux.safety.FluxFileGuard.check(flux.safety.FluxFileGuard.WRITE, file)) return;
		if (FileSystem.exists(file) && !photos.contains(file))
		{
			trace('[SK] Screen Capture: ya hay un archivo $file');
			return;
		}
		var photo = FluxWindowNative.screenshot();
		if (photo == null) return;
		if (!photos.contains(file)) photos.push(file);
		sys.thread.Thread.create(function() // (escribir el .png tarda: aparte, para no trabar la canción)
		{
			try
			{
				var folder:String = haxe.io.Path.directory(file);
				if (folder.length > 0 && !FileSystem.exists(folder)) FileSystem.createDirectory(folder);
				var bitmap:BitmapData = new BitmapData(photo.width, photo.height, false, 0);
				bitmap.setPixels(bitmap.rect, openfl.utils.ByteArray.fromBytes(photo.pixels));
				File.saveBytes(file, bitmap.encode(bitmap.rect, new PNGEncoderOptions()));
				bitmap.dispose();
			}
			catch (e:Dynamic)
			{
				trace('[SK] Screen Capture: $e');
			}
		});
	}
	#end

	// ------------------------------------------------------------------
	// Devolver todo
	// ------------------------------------------------------------------

	/** Al salir de la canción: todo vuelve a como estaba. */
	public static function restore():Void
	{
		var list:Map<String, Void->Void> = changes;
		changes = new Map();
		var desktop:Bool = false;
		for (key => undo in list)
		{
			if (['taskbar', 'icons', 'moved'].contains(key)) desktop = true;
			try undo() catch (e:Dynamic) trace('[SK] No se pudo devolver "$key": $e');
		}
		if (!desktop) return;
		FlxG.save.data.windowChanges = null;
		FlxG.save.flush();
	}

	/** Al cerrar el juego, también si fue por un error. */
	public static function exit():Void
	{
		restore();
		#if windows
		if (ClientPrefs.data.windowCleanPhotos)
			for (file in photos)
				try if (FileSystem.exists(file)) FileSystem.deleteFile(file) catch (e:Dynamic) trace('[SK] $file: $e');
		photos = [];
		#end
	}

	/** Al empezar: si la última vez el juego se cerró de golpe con algo del escritorio cambiado, lo devuelve. */
	public static function recover():Void
	{
		#if windows
		var list:Array<String> = FlxG.save.data.windowChanges;
		if (list == null) return;
		if (list.contains('taskbar')) FluxWindowNative.taskbar(true);
		if (list.contains('icons')) FluxWindowNative.desktopIcons(true);
		if (list.contains('moved')) FluxWindowNative.moveDesktopIcons(0, 0);
		FlxG.save.data.windowChanges = null;
		FlxG.save.flush();
		#end
	}
}
