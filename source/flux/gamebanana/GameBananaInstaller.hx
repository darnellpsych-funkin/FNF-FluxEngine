package flux.gamebanana;

/*
 * Flux Engine: la cola de descargas e instalaciones de mods de GameBanana.
 * Basado en el ModInstallQueue y el ModInstaller de MultiSlice
 * (https://github.com/MultiSliceCrew/MultiSlice, commit 502e63e), de BrenoCooler98 y StefanDeluxe93,
 * licencia Apache 2.0 (ver LICENSE-MultiSlice.txt en esta carpeta).
 * Cambios: escrito de nuevo para Flux: un mod a la vez, cada uno en un hilo aparte (bajar y después
 * instalar); se extrae primero a una carpeta aparte y recién al final se mueve a mods/, así un error
 * a mitad de camino no deja un mod roto y una actualización no borra la versión vieja hasta que la
 * nueva está lista; la cola sigue aunque se salga del navegador.
 */

import flux.gamebanana.GameBananaAPI.GameBananaFile;
import flux.gamebanana.GameBananaAPI.GameBananaMod;

enum abstract GameBananaStage(Int) from Int to Int
{
	var Waiting = 0;
	var Downloading = 1;
	var Installing = 2;
	var Done = 3;
	var Failed = 4;
	var Cancelled = 5;
}

class GameBananaTask
{
	static var nextId:Int = 1;

	public final id:Int;
	public final mod:GameBananaMod;
	public final file:GameBananaFile;
	public final latestFile:Float;

	/** Las carpetas de mods/ que ya tenía este mod (para actualizarlo en el mismo lugar) */
	public final previousFolders:Array<String>;

	public final modsFolder:String;

	/** Otro sitio de descargas que nombra la página del mod ("Google Drive"), o null. */
	public final elsewhere:Null<String>;

	#if (sys && target.threaded)
	final mutex:sys.thread.Mutex = new sys.thread.Mutex();
	#end

	var _stage:GameBananaStage = Waiting;
	var _loaded:Float = 0;
	var _total:Float = 0;
	var _install:Float = 0;
	var _error:Null<String> = null;
	var _folders:Array<String> = [];
	var _notice:Null<String> = null;

	@:allow(flux.gamebanana.GameBananaInstaller)
	var cancelRequested:Bool = false;

	@:allow(flux.gamebanana.GameBananaInstaller)
	var handled:Bool = false;

	public function new(mod:GameBananaMod, file:GameBananaFile, latestFile:Float, previousFolders:Array<String>, modsFolder:String, ?elsewhere:String)
	{
		this.id = nextId++;
		this.mod = mod;
		this.file = file;
		this.latestFile = latestFile;
		this.previousFolders = previousFolders;
		this.modsFolder = modsFolder;
		this.elsewhere = elsewhere;
		_total = file.size;
	}

	inline function lock():Void
	{
		#if (sys && target.threaded)
		mutex.acquire();
		#end
	}

	inline function unlock():Void
	{
		#if (sys && target.threaded)
		mutex.release();
		#end
	}

	public var stage(get, never):GameBananaStage;

	function get_stage():GameBananaStage
	{
		lock();
		final value = _stage;
		unlock();
		return value;
	}

	public var loaded(get, never):Float;

	function get_loaded():Float
	{
		lock();
		final value = _loaded;
		unlock();
		return value;
	}

	public var total(get, never):Float;

	function get_total():Float
	{
		lock();
		final value = _total;
		unlock();
		return value;
	}

	public var error(get, never):Null<String>;

	function get_error():Null<String>
	{
		lock();
		final value = _error;
		unlock();
		return value;
	}

	public var folders(get, never):Array<String>;

	function get_folders():Array<String>
	{
		lock();
		final value = _folders.copy();
		unlock();
		return value;
	}

	public var finished(get, never):Bool;

	function get_finished():Bool
	{
		final value = stage;
		return value == Done || value == Failed || value == Cancelled;
	}

	/** De 0 a 1 todo junto: bajar es el 85% y extraer el 15%. */
	public function ratio():Float
	{
		lock();
		var value:Float = switch (_stage)
		{
			case Waiting: 0;
			case Downloading: _total > 0 ? 0.85 * Math.min(1, _loaded / _total) : 0;
			case Installing: 0.85 + 0.15 * _install;
			default: 1;
		}
		unlock();
		return value;
	}

	/** Lo que está haciendo, en una línea. */
	public function describe():String
	{
		lock();
		final text:String = switch (_stage)
		{
			case Waiting: 'Esperando';
			case Downloading: 'Bajando ' + GameBananaAPI.formatSize(_loaded) + (_total > 0 ? ' de ' + GameBananaAPI.formatSize(_total) : '');
			case Installing: 'Instalando ${Math.round(_install * 100)}%';
			case Done: (_folders.length > 1 ? 'Instalado en ${_folders.length} carpetas' : 'Instalado en mods/' + (_folders.length > 0 ? _folders[0] : ''))
				+ (_notice != null ? '. $_notice' : '');
			case Failed: 'Error: ' + (_error != null ? _error : '?');
			case Cancelled: 'Cancelado';
		}
		unlock();
		return text;
	}

	@:allow(flux.gamebanana.GameBananaInstaller)
	function set(?stage:GameBananaStage, ?loaded:Float, ?total:Float, ?install:Float, ?error:String, ?folders:Array<String>, ?notice:String):Void
	{
		lock();
		if (stage != null)
			_stage = stage;
		if (loaded != null)
			_loaded = loaded;
		if (total != null && total > 0)
			_total = total;
		if (install != null)
			_install = install;
		if (error != null)
			_error = error;
		if (folders != null)
			_folders = folders;
		if (notice != null)
			_notice = notice;
		unlock();
	}
}

class GameBananaInstaller
{
	public static final tasks:Array<GameBananaTask> = [];

	/** Se llaman (en el hilo del juego) cuando un mod termina de instalarse bien. */
	public static final onInstalled:Array<GameBananaTask->Void> = [];

	/** Se llaman cuando cambia algo de la cola (agregar, terminar, sacar). */
	public static final onChange:Array<Void->Void> = [];

	static var active:Null<GameBananaTask> = null;
	static var listening:Bool = false;

	/** Si en esta versión se pueden instalar mods (PC y celular; en el navegador no). */
	public static var canInstall(get, never):Bool;

	static function get_canInstall():Bool
	{
		#if (sys && !js && target.threaded && MODS_ALLOWED)
		return true;
		#else
		return false;
		#end
	}

	/** Pone un archivo de un mod en la cola. */
	public static function enqueue(mod:GameBananaMod, file:GameBananaFile, latestFile:Float, ?elsewhere:String):GameBananaTask
	{
		final existing:Null<GameBananaTask> = forMod(mod.id);
		if (existing != null && !existing.finished)
			return existing;
		#if MODS_ALLOWED
		final modsFolder:String = Paths.mods();
		#else
		final modsFolder:String = 'mods/';
		#end
		final task:GameBananaTask = new GameBananaTask(mod, file, latestFile, GameBananaLibrary.linkedFolders(mod.id), modsFolder, elsewhere);
		if (!canInstall)
			task.set(Failed, null, null, null, 'Instalar mods solo funciona en la versión de PC y de celular.');
		tasks.push(task);
		listen();
		changed();
		return task;
	}

	/** La última tarea de un mod (o null). */
	public static function forMod(id:Int):Null<GameBananaTask>
	{
		var i:Int = tasks.length;
		while (i-- > 0)
			if (tasks[i].mod.id == id)
				return tasks[i];
		return null;
	}

	public static function cancel(task:GameBananaTask):Void
	{
		if (task.finished)
			return;
		task.cancelRequested = true;
		if (task.stage == Waiting)
			task.set(Cancelled);
		changed();
	}

	/** Vuelve a poner en la cola algo que falló o se canceló. */
	public static function retry(task:GameBananaTask):Null<GameBananaTask>
	{
		if (!task.finished || task.stage == Done)
			return null;
		tasks.remove(task);
		return enqueue(task.mod, task.file, task.latestFile, task.elsewhere);
	}

	public static function remove(task:GameBananaTask):Void
	{
		if (!task.finished)
			cancel(task);
		else
		{
			tasks.remove(task);
			changed();
		}
	}

	public static function clearFinished():Void
	{
		for (task in tasks.copy())
			if (task.finished)
				tasks.remove(task);
		changed();
	}

	public static function pendingCount():Int
	{
		var count:Int = 0;
		for (task in tasks)
			if (!task.finished)
				count++;
		return count;
	}

	static function changed():Void
	{
		for (listener in onChange.copy())
			listener();
	}

	static function listen():Void
	{
		if (listening)
			return;
		listening = true;
		FlxG.signals.postUpdate.add(update);
	}

	/** En cada frame: empieza la siguiente y avisa las que terminaron. */
	static function update():Void
	{
		var anyChange:Bool = false;
		for (task in tasks.copy())
		{
			if (task.handled || !task.finished)
				continue;
			task.handled = true;
			anyChange = true;
			if (task == active)
				active = null;
			if (task.stage == Done)
			{
				final folders:Array<String> = task.folders;
				GameBananaLibrary.markInstalled(task.mod, task.file.id, task.latestFile);
				GameBananaLibrary.linkFolders(task.mod.id, task.file.id, folders);
				// la próxima lista de mods va a ver las carpetas nuevas (quedan activadas)
				Mods.updatedOnState = false;
				for (listener in onInstalled.copy())
					listener(task);
			}
		}
		if (active == null)
		{
			for (task in tasks)
			{
				if (task.stage == Waiting && !task.cancelRequested)
				{
					start(task);
					anyChange = true;
					break;
				}
			}
		}
		if (anyChange)
			changed();
	}

	static function start(task:GameBananaTask):Void
	{
		active = task;
		task.set(Downloading, 0);
		#if (sys && !js && target.threaded)
		GameBananaArchive.RESERVED_NAMES = [for (name in Mods.ignoreModFolders) name.toLowerCase()];
		final storage:String = haxe.io.Path.join([lime.system.System.applicationStorageDirectory, 'gamebanana', 'downloads']);
		sys.thread.Thread.create(() -> work(task, storage));
		#else
		task.set(Failed, null, null, null, 'Instalar mods solo funciona en la versión de PC y de celular.');
		#end
	}

	#if (sys && !js && target.threaded)
	/** En un hilo aparte: baja el archivo, encuentra los mods adentro y los pone en mods/. */
	static function work(task:GameBananaTask, storage:String):Void
	{
		final archive:String = haxe.io.Path.join([storage, '${task.file.id}' + archiveExtension(task.file.name)]);
		final staging:String = haxe.io.Path.join([haxe.io.Path.directory(haxe.io.Path.removeTrailingSlashes(task.modsFolder)), '.gamebanana-staging', '${task.id}']);
		final cancelled = () -> task.cancelRequested;
		try
		{
			GameBananaDownloader.download(task.file.downloadUrl, archive, task.file.size, task.file.md5,
				(loaded, total) -> task.set(null, loaded, total), cancelled);

			task.set(Installing, null, null, 0);
			GameBananaArchive.removeTree(staging);
			sys.FileSystem.createDirectory(staging);
			var start:Float = 0; // (abrir un .zip que está adentro de otro es la primera mitad)
			final found = GameBananaArchive.findMods(archive, task.mod.name, haxe.io.Path.join([staging, '.inner']), value ->
			{
				start = 0.5;
				task.set(null, null, null, value * 0.5);
			}, cancelled);
			if (found.length == 0)
				throw 'No hay nada adentro del archivo.';

			// a qué carpeta de mods/ va cada mod del archivo
			final chosen:Array<String> = [];
			final targets:Array<{archive:String, root:String, destination:String, name:String, replaces:Bool}> = [];
			for (one in found)
			{
				var name:String = one.name;
				var replaces:Bool = false;
				if (task.previousFolders.contains(name) && !chosen.contains(name))
					replaces = true; // una actualización: va al mismo lugar
				else
					name = GameBananaArchive.uniqueName(name, n -> chosen.contains(n) || sys.FileSystem.exists(haxe.io.Path.join([task.modsFolder, n])));
				chosen.push(name);
				targets.push({archive: one.archive, root: one.root, destination: haxe.io.Path.join([staging, name]), name: name, replaces: replaces});
			}

			final archives:Array<String> = [];
			for (t in targets)
				if (!archives.contains(t.archive))
					archives.push(t.archive);
			for (i => path in archives)
				GameBananaArchive.extract(path, [for (t in targets) if (t.archive == path) {root: t.root, destination: t.destination}],
					value -> task.set(null, null, null, start + (1 - start) * (i + value) / archives.length), cancelled);
			if (task.cancelRequested)
				throw 'cancelado';

			// recién ahora se toca mods/
			if (!sys.FileSystem.exists(task.modsFolder))
				sys.FileSystem.createDirectory(task.modsFolder);
			for (t in targets)
			{
				final finalPath:String = haxe.io.Path.join([task.modsFolder, t.name]);
				if (!sys.FileSystem.exists(t.destination))
					sys.FileSystem.createDirectory(t.destination);
				// la versión vieja se mueve aparte (si algo de ella está en uso, falla acá y no se toca nada)
				var backup:Null<String> = null;
				if (t.replaces && sys.FileSystem.exists(finalPath))
				{
					backup = haxe.io.Path.join([staging, '.old-' + t.name]);
					try
					{
						sys.FileSystem.rename(finalPath, backup);
					}
					catch (e:Dynamic)
					{
						throw 'No se pudo reemplazar mods/${t.name}: puede que algo de esa carpeta esté abierto. Cierra lo que la use y vuelve a intentar.';
					}
				}
				try
				{
					sys.FileSystem.rename(t.destination, finalPath);
				}
				catch (e:Dynamic)
				{
					if (backup != null)
						sys.FileSystem.rename(backup, finalPath); // se devuelve la vieja
					throw 'No se pudo mover el mod a mods/${t.name}: $e';
				}
			}
			// las carpetas viejas de este mod que la versión nueva ya no trae se dejan (pueden tener cosas del jugador)
			cleanup(archive, staging);
			task.set(Done, null, null, 1, null, [for (t in targets) t.name], noticeFor(task, [for (one in found) one.kind], [for (t in targets) t.name]));
		}
		catch (e:Dynamic)
		{
			cleanup(archive, staging);
			final message:String = Std.string(e);
			if (message == 'cancelado' || task.cancelRequested)
				task.set(Cancelled);
			else
				task.set(Failed, null, null, null, message);
		}
	}

	/** Lo que conviene saber de lo que se instaló, o null si está todo bien. */
	static function noticeFor(task:GameBananaTask, kinds:Array<String>, names:Array<String>):Null<String>
	{
		if (!kinds.contains('psych') && !kinds.contains('polymod'))
			return 'No parece un mod completo'
				+ (task.elsewhere != null ? ': la página tiene un enlace a ${task.elsewhere}, quizás está ahí.' : ': mira en la página cómo se instala.');
		for (name in names)
		{
			final version:Null<String> = GameBananaArchive.psychVersion(haxe.io.Path.join([task.modsFolder, name, 'pack.json']));
			if (version != null && !~/^[^0-9]*1\.0/.match(version))
				return 'Dice que es para Psych $version: algo puede fallar.';
		}
		return null;
	}

	/** La extensión con la que se guarda la descarga (el formato de verdad se ve por los primeros bytes). */
	static function archiveExtension(name:String):String
	{
		final ext:String = haxe.io.Path.extension(name).toLowerCase();
		return ['zip', 'rar', '7z'].contains(ext) ? '.$ext' : '.zip';
	}

	static function cleanup(archive:String, staging:String):Void
	{
		try
		{
			if (sys.FileSystem.exists(archive))
				sys.FileSystem.deleteFile(archive);
		}
		catch (e:Dynamic) {}
		try
		{
			GameBananaArchive.removeTree(staging);
			final parent:String = haxe.io.Path.directory(staging);
			if (sys.FileSystem.exists(parent) && sys.FileSystem.readDirectory(parent).length == 0)
				sys.FileSystem.deleteDirectory(parent);
		}
		catch (e:Dynamic) {}
	}
	#end
}
