package flux.audio;

#if (cpp && FLUX_AUDIO)
import flux.audio.FluxAudioDecoder.FluxPcm;
import haxe.io.Path;
import lime.media.AudioBuffer;
import lime.utils.UInt8Array;
import openfl.media.Sound;
import openfl.utils.AssetType;
import sys.FileSystem;
import sys.thread.Mutex;

using StringTools;

/**
 * El audio de los mods en más formatos: Inst, Voices, la música y los sonidos pueden ser
 * .ogg (como siempre), .mp3, .wav, .flac o el audio de un .mp4 o un .m4a, sin pasarlos a .ogg.
 *
 * - .mp3, .wav y .flac: dr_libs (source/flux/vendor/drlibs), en cualquier plataforma.
 * - .mp4 y .m4a: libVLC, la de los videos (hxvlc); hace falta VIDEOS_ALLOWED.
 *
 * Paths.returnSound lo usa para todo: si un mod tiene el .ogg y otro formato gana el .ogg, y un
 * archivo de un mod (en el formato que sea) gana al de assets/.
 */
class FluxAudio
{
	/** Los formatos que se buscan cuando no está el .ogg, en este orden. */
	public static final EXTENSIONS:Array<String> = extensions();

	static var found:Map<String, String> = new Map();
	static var foundState:Dynamic = null;
	static final mutex:Mutex = new Mutex();

	static function extensions():Array<String>
	{
		var list:Array<String> = ['mp3', 'wav', 'flac'];
		#if (VIDEOS_ALLOWED && hxvlc)
		list.push('m4a');
		list.push('mp4');
		#end
		return list;
	}

	/** Si Flux puede reproducir un archivo con esta extensión (.ogg incluido). */
	public static function isAudio(file:String):Bool
	{
		var ext:String = Path.extension(file).toLowerCase();
		return ext == Paths.SOUND_EXT || EXTENSIONS.contains(ext);
	}

	/**
	 * Para Paths.returnSound: `oggFile` es el .ogg que encontró Paths para `key` (sin extensión).
	 * Si el .ogg no está en un mod, busca el mismo nombre en los otros formatos.
	 */
	public static function resolve(oggFile:String, key:String, ?folder:String, ?modsAllowed:Bool = true):String
	{
		if (oggFile == null || !oggFile.startsWith('assets/'))
			return oggFile; // el .ogg de un mod (Paths solo devuelve rutas de mods que existen)

		// se guarda lo que se encontró mientras no cambia el estado (los sonidos de siempre no buscan cada vez)
		var id:String = '${Mods.currentModDirectory}|$folder|$modsAllowed|$key';
		mutex.acquire();
		if (foundState != FlxG.state)
		{
			found.clear();
			foundState = FlxG.state;
		}
		var known:String = found.get(id);
		mutex.release();
		if (known != null)
			return known;

		var result:String = null;
		var asset:String = null;
		for (ext in EXTENSIONS)
		{
			var file:String = Paths.getPath('$key.$ext', SOUND, folder, modsAllowed);
			if (!file.startsWith('assets/'))
			{
				result = file; // de un mod: gana al .ogg de assets/
				break;
			}
			if (asset == null && FileSystem.exists(file))
				asset = file;
		}
		if (result == null)
			result = (asset == null || FileSystem.exists(oggFile)) ? oggFile : asset;

		mutex.acquire();
		found.set(id, result);
		mutex.release();
		return result;
	}

	/** Para Paths.fileExists: si un .ogg que no está existe en otro formato. */
	public static function otherExists(key:String, type:AssetType, ignoreMods:Bool, ?parentFolder:String):Bool
	{
		var ogg:String = '.' + Paths.SOUND_EXT;
		if (key == null || !key.toLowerCase().endsWith(ogg))
			return false;
		var name:String = key.substr(0, key.length - ogg.length);
		for (ext in EXTENSIONS)
			if (Paths.fileExists('$name.$ext', type, ignoreMods, parentFolder))
				return true;
		return false;
	}

	/** El archivo de audio que hay para una ruta: ella misma o el mismo nombre en otro formato. null si no hay. */
	public static function findFile(path:String):String
	{
		if (path == null)
			return null;
		if (FileSystem.exists(path) && isAudio(path))
			return path;
		var name:String = Path.withoutExtension(path);
		for (ext in [Paths.SOUND_EXT].concat(EXTENSIONS))
			if (FileSystem.exists('$name.$ext'))
				return '$name.$ext';
		return null;
	}

	/**
	 * Carga un archivo de audio: un .ogg como siempre (con Lime), un .mp3, .wav o .flac con
	 * dr_libs y un .mp4 o .m4a con VLC. null si no se pudo.
	 */
	public static function load(file:String):Sound
	{
		var ext:String = Path.extension(file).toLowerCase();
		var pcm:FluxPcm = null;
		if (FluxAudioDecoder.formatOf(ext) != 0)
			pcm = FluxAudioDecoder.decodeFile(file);
		#if (VIDEOS_ALLOWED && hxvlc)
		else if (ext == 'mp4' || ext == 'm4a')
			pcm = FluxAudioVLC.decodeFile(file);
		#end
		else
			return Sound.fromFile(file);

		if (pcm == null)
		{
			if (ext == 'wav')
				return Sound.fromFile(file); // por si Lime lo entiende
			trace('[Flux Audio] No se pudo leer $file');
			return null;
		}
		return toSound(pcm);
	}

	/** Un sonido de OpenFL con PCM de 16 bits. */
	public static function toSound(pcm:FluxPcm):Sound
	{
		var buffer:AudioBuffer = new AudioBuffer();
		buffer.bitsPerSample = 16;
		buffer.channels = pcm.channels;
		buffer.sampleRate = pcm.rate;
		buffer.data = UInt8Array.fromBytes(pcm.data);
		return Sound.fromAudioBuffer(buffer);
	}
}
#end
