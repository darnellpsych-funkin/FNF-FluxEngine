package flux.audio;

#if (cpp && FLUX_AUDIO && VIDEOS_ALLOWED && hxvlc)
import flux.audio.FluxAudioDecoder.FluxPcm;
import haxe.io.Path;
import hxvlc.util.Handle;
import sys.FileSystem;
import sys.thread.Mutex;

/**
 * El audio de un .mp4 o un .m4a (o de cualquier cosa que lea VLC) con libVLC, la misma de los
 * videos (hxvlc). VLC lo pasa a un .wav temporal, que es mucho más rápido que reproducirlo
 * (un minuto de audio tarda menos de un segundo), y dr_wav lo lee.
 *
 * VLC 3 se come el primer bloque de AAC (1024 muestras, unos 23 ms) de los .mp4 y .m4a, así que
 * el audio empezaría antes de tiempo y las notas quedarían corridas: se le agrega ese silencio
 * al principio para que quede igual que el original.
 */
@:cppFileCode('
#include <vlc/vlc.h>
#include <atomic>
#include <chrono>
#include <string>
#include <thread>

static void flux_vlc_event(const libvlc_event_t* event, void* data)
{
	((std::atomic<int>*)data)->store(event->type == libvlc_MediaPlayerEndReached ? 1 : 2);
}

// Pasa el audio de `path` a un .wav de 16 bits y estéreo. Devuelve 0 si salió bien.
static int flux_vlc_towav(void* instance, const char* path, const char* out, int timeoutMs)
{
	if (instance == NULL)
		return 1;
	libvlc_media_t* media = libvlc_media_new_path((libvlc_instance_t*)instance, path);
	if (media == NULL)
		return 2;
	std::string sout = std::string(":sout=#transcode{acodec=s16l,channels=2}:std{access=file,mux=wav,dst=\\"") + out + "\\"}";
	libvlc_media_add_option(media, sout.c_str());
	libvlc_media_add_option(media, ":no-sout-video");
	libvlc_media_add_option(media, ":no-sout-spu");
	libvlc_media_player_t* player = libvlc_media_player_new_from_media(media);
	libvlc_media_release(media);
	if (player == NULL)
		return 3;

	std::atomic<int> state(0);
	libvlc_event_manager_t* events = libvlc_media_player_event_manager(player);
	libvlc_event_attach(events, libvlc_MediaPlayerEndReached, flux_vlc_event, &state);
	libvlc_event_attach(events, libvlc_MediaPlayerEncounteredError, flux_vlc_event, &state);

	int result = 4;
	hx::EnterGCFreeZone();
	if (libvlc_media_player_play(player) == 0)
	{
		int waited = 0;
		while (state.load() == 0 && waited < timeoutMs)
		{
			std::this_thread::sleep_for(std::chrono::milliseconds(2));
			waited += 2;
		}
		result = state.load() == 1 ? 0 : 5;
	}
	libvlc_event_detach(events, libvlc_MediaPlayerEndReached, flux_vlc_event, &state);
	libvlc_event_detach(events, libvlc_MediaPlayerEncounteredError, flux_vlc_event, &state);
	libvlc_media_player_stop(player);
	libvlc_media_player_release(player);
	hx::ExitGCFreeZone();
	return result;
}
')
class FluxAudioVLC
{
	/** Lo máximo que se espera a VLC por archivo (en milisegundos). */
	public static var timeout:Int = 120000;

	/** Las muestras que VLC no entrega al principio (un bloque de AAC). */
	static inline var SKIPPED_SAMPLES:Int = 1024;

	static var count:Int = 0;
	static final mutex:Mutex = new Mutex();

	/** El audio de un archivo, o null si VLC no pudo. */
	public static function decodeFile(path:String):FluxPcm
	{
		if (Handle.instance == null)
			Handle.init();
		if (Handle.instance == null)
		{
			trace('[Flux Audio] VLC no está listo: no se puede leer $path');
			return null;
		}

		var full:String = FileSystem.fullPath(path);
		var wav:String = tempFile();
		if (full.indexOf('"') >= 0 || wav.indexOf('"') >= 0)
			return null;

		var result:Int = untyped __cpp__('flux_vlc_towav((void*){0}, {1}.utf8_str(), {2}.utf8_str(), {3})', Handle.instance, full, wav, timeout);
		var pcm:FluxPcm = result == 0 ? FluxAudioDecoder.decodeFile(wav) : null;
		try
		{
			if (FileSystem.exists(wav))
				FileSystem.deleteFile(wav);
		}
		catch (e:Dynamic) {}

		if (pcm == null)
		{
			trace('[Flux Audio] VLC no pudo sacar el audio de $path (código $result)');
			return null;
		}

		// el bloque que VLC no entregó, en silencio
		var silence:Int = SKIPPED_SAMPLES * pcm.channels * 2;
		var data:haxe.io.Bytes = haxe.io.Bytes.alloc(silence + pcm.data.length);
		data.fill(0, silence, 0);
		data.blit(silence, pcm.data, 0, pcm.data.length);
		pcm.data = data;
		return pcm;
	}

	static function tempFile():String
	{
		mutex.acquire();
		var id:Int = count++;
		mutex.release();
		// con / y no con barras invertidas: en las opciones de VLC algunas cuentan como escapes
		return Path.join([tempFolder(), 'flux-audio-' + Std.int(Sys.time()) + '-' + id + '.wav']).split('\\').join('/');
	}

	static function tempFolder():String
	{
		#if android
		return lime.system.System.applicationStorageDirectory;
		#else
		for (name in ['TEMP', 'TMP', 'TMPDIR'])
		{
			var dir:String = Sys.getEnv(name);
			if (dir != null && dir.length > 0 && FileSystem.exists(dir))
				return dir;
		}
		return #if windows Sys.getCwd() #else '/tmp' #end;
		#end
	}
}
#end
