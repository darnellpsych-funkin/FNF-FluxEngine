package flux.gamebanana;

/*
 * Flux Engine: bajar un archivo de GameBanana al disco, de a pedazos, sin cargarlo entero en la memoria.
 * Adaptado de MultiSlice (https://github.com/MultiSliceCrew/MultiSlice, commit 502e63e), de
 * BrenoCooler98 y StefanDeluxe93, licencia Apache 2.0 (ver LICENSE-MultiSlice.txt en esta carpeta):
 * runSingleDownload, verify, isHostAllowed, getHost, resolveRelative y DownloadOutput de su ModInstaller.
 * Cambios: no depende del juego (se puede probar solo); una sola descarga a la vez (sin las partes
 * en paralelo); los mensajes en español; se puede cancelar en medio.
 */

#if (sys && !js)
import haxe.io.Bytes;

using StringTools;

class GameBananaDownloader
{
	/** Los únicos lugares de donde se baja (y a donde se sigue una redirección). */
	public static var ALLOWED_DOMAINS:Array<String> = ['gamebanana.com'];

	/** Solo para las pruebas: deja bajar de http:// (siempre de los dominios de arriba). */
	public static var allowHttp:Bool = false;

	public static var USER_AGENT:String = 'FluxEngine';

	public static inline final MAX_SIZE:Float = 2000.0 * 1024 * 1024;

	static inline final MAX_REDIRECTS:Int = 5;
	static inline final TIMEOUT:Float = 60;

	/**
	 * Baja `url` a `path`. `progress(bajado, total)` se llama mientras baja (total es 0 si no se sabe);
	 * si `cancelled` devuelve true, se para. Tira un error (en español) si algo sale mal.
	 */
	public static function download(url:String, path:String, expectedSize:Int, md5:Null<String>, ?progress:Float->Float->Void,
			?cancelled:Void->Bool):Void
	{
		if (expectedSize > MAX_SIZE)
			throw 'El archivo pesa más de 2 GB.';
		var current:String = url;
		for (_ in 0...MAX_REDIRECTS)
		{
			if (!isHostAllowed(current))
				throw 'La descarga lleva a un sitio que no es GameBanana.';

			final http:GameBananaHttp = new GameBananaHttp(current);
			http.setHeader('User-Agent', USER_AGENT);
			http.cnxTimeout = TIMEOUT;

			var status:Int = 0;
			http.onStatus = value -> status = value;
			var failure:Null<String> = null;
			http.onError = message -> failure = message;

			final output:DownloadOutput = new DownloadOutput(path, md5, progress, cancelled);
			var written:Int = 0;
			try
			{
				http.customRequest(false, output);
				written = output.finish();
			}
			catch (e:Dynamic)
			{
				output.finish();
				if (output.wasCancelled)
					throw 'cancelado';
				// una redirección sin cuerpo puede cortar la conexión al final: si ya se sabe a dónde ir, sigue
				if (!(status >= 300 && status < 400))
					throw 'Falló la descarga: ' + Std.string(e);
			}
			if (output.wasCancelled)
				throw 'cancelado';

			if (status >= 300 && status < 400)
			{
				final location:Null<String> = header(http, 'location');
				if (location == null)
					throw 'GameBanana redirigió la descarga sin decir a dónde.';
				current = location.startsWith('http') ? location : resolveRelative(current, location);
				continue;
			}
			// customRequest no tira los errores: llegan a onError
			if (status >= 400)
				throw 'GameBanana no dejó bajar el archivo (HTTP $status).';
			if (failure != null)
				throw 'Falló la descarga: $failure';
			if (status < 200 || status >= 300)
				throw 'GameBanana no dejó bajar el archivo (HTTP $status).';
			if (written == 0)
				throw 'La descarga llegó vacía.';

			final problem:Null<String> = verify(written, expectedSize, md5, output.digest());
			if (problem != null)
				throw problem;
			return;
		}
		throw 'La descarga redirigió demasiadas veces.';
	}

	/** Revisa que lo que se bajó sea lo que GameBanana dijo (tamaño y MD5). */
	public static function verify(written:Int, expectedSize:Int, md5:Null<String>, digest:Null<String>):Null<String>
	{
		if (expectedSize > 0 && written != expectedSize)
			return 'La descarga quedó cortada ($written de $expectedSize bytes).';
		if (md5 == null || md5 == '' || digest == null)
			return null;
		if (digest != md5.toLowerCase())
			return 'El archivo llegó dañado (el MD5 no coincide).';
		return null;
	}

	public static function isHostAllowed(url:String):Bool
	{
		final host:Null<String> = getHost(url);
		if (host == null)
			return false;
		for (domain in ALLOWED_DOMAINS)
			// así 'evilgamebanana.com' no pasa
			if (host == domain || host.endsWith('.$domain'))
				return true;
		return false;
	}

	/** El host de una dirección https:// (en minúsculas), o null. */
	public static function getHost(url:String):Null<String>
	{
		final lower:String = url.toLowerCase();
		var rest:String;
		if (lower.startsWith('https://'))
			rest = url.substr('https://'.length);
		else if (allowHttp && lower.startsWith('http://'))
			rest = url.substr('http://'.length);
		else
			return null;
		for (terminator in ['/', '?', '#'])
		{
			final index:Int = rest.indexOf(terminator);
			if (index != -1)
				rest = rest.substr(0, index);
		}
		// lo que va antes de una @ (usuario:clave@host) no es el host
		final at:Int = rest.lastIndexOf('@');
		if (at != -1)
			rest = rest.substr(at + 1);
		final colon:Int = rest.indexOf(':');
		if (colon != -1)
			rest = rest.substr(0, colon);
		rest = rest.toLowerCase();
		return rest == '' ? null : rest;
	}

	static function header(http:haxe.Http, name:String):Null<String>
	{
		final headers:Null<Map<String, String>> = http.responseHeaders;
		if (headers == null)
			return null;
		for (key => value in headers)
			if (key.toLowerCase() == name)
				return value;
		return null;
	}

	/** Una dirección relativa de un `Location` hecha absoluta. */
	public static function resolveRelative(base:String, location:String):String
	{
		if (location.startsWith('//'))
			return 'https:$location';
		final schemeEnd:Int = base.indexOf('://');
		if (schemeEnd == -1)
			return location;
		final rootEnd:Int = base.indexOf('/', schemeEnd + 3);
		final root:String = rootEnd == -1 ? base : base.substr(0, rootEnd);
		if (location.startsWith('/'))
			return '$root$location';
		final lastSlash:Int = base.lastIndexOf('/');
		return lastSlash <= schemeEnd + 2 ? '$root/$location' : base.substr(0, lastSlash + 1) + location;
	}
}

/** Escribe la descarga al disco de a 1 MB, calcula el MD5 y avisa cuánto bajó. */
private class DownloadOutput extends haxe.io.Output
{
	static inline final BUFFER_SIZE:Int = 1024 * 1024;

	final file:sys.io.FileOutput;
	final buffer:Bytes;
	final hash:Null<Md5Stream>;
	final progress:Null<Float->Float->Void>;
	final cancelled:Null<Void->Bool>;
	var buffered:Int = 0;
	var written:Int = 0;
	var total:Float = 0;
	var closed:Bool = false;

	public var wasCancelled(default, null):Bool = false;

	public function new(path:String, md5:Null<String>, progress:Null<Float->Float->Void>, cancelled:Null<Void->Bool>)
	{
		this.buffer = Bytes.alloc(BUFFER_SIZE);
		this.hash = (md5 == null || md5 == '') ? null : new Md5Stream();
		this.progress = progress;
		this.cancelled = cancelled;
		final directory:String = haxe.io.Path.directory(path);
		if (directory != '' && !sys.FileSystem.exists(directory))
			sys.FileSystem.createDirectory(directory);
		this.file = sys.io.File.write(path, true);
	}

	/** Cierra el archivo y dice cuánto se escribió. */
	public function finish():Int
	{
		if (!closed)
		{
			closed = true;
			try
			{
				flush();
			}
			catch (e:Dynamic) {}
			try
			{
				file.close();
			}
			catch (e:Dynamic) {}
		}
		return written;
	}

	public function digest():Null<String>
		return hash != null ? hash.digest() : null;

	override public function prepare(nbytes:Int):Void
	{
		total = nbytes;
		if (progress != null)
			progress(written, total);
	}

	override public function writeByte(c:Int):Void
	{
		if (buffered == BUFFER_SIZE)
			flush();
		buffer.set(buffered, c);
		buffered++;
	}

	override public function writeBytes(s:Bytes, pos:Int, len:Int):Int
	{
		// cada pedazo que llega (hasta 256 KB): así cancelar y el progreso no esperan a juntar 1 MB
		if (cancelled != null && cancelled())
		{
			wasCancelled = true;
			throw 'cancelado';
		}
		var offset:Int = 0;
		while (offset < len)
		{
			if (buffered == BUFFER_SIZE)
				flush();
			final count:Int = Std.int(Math.min(len - offset, BUFFER_SIZE - buffered));
			buffer.blit(buffered, s, pos + offset, count);
			buffered += count;
			offset += count;
		}
		if (progress != null)
			progress(written + buffered, total);
		return len;
	}

	override public function flush():Void
	{
		if (cancelled != null && cancelled())
		{
			wasCancelled = true;
			throw 'cancelado';
		}
		if (buffered == 0)
			return;
		final count:Int = buffered;
		file.writeFullBytes(buffer, 0, count);
		if (hash != null)
			hash.update(buffer, 0, count);
		buffered = 0;
		written += count;
		if (written > GameBananaDownloader.MAX_SIZE)
			throw 'El archivo pesa más de 2 GB.';
		if (progress != null)
			progress(written, total);
	}

	override public function close():Void
		finish();
}
#end
