package flux.audio;

#if (cpp && FLUX_AUDIO)
import haxe.io.Bytes;
import haxe.io.Path;

/** Audio ya decodificado: PCM de 16 bits, mono o estéreo. */
typedef FluxPcm =
{
	var channels:Int;
	var rate:Int;
	var data:Bytes;
}

/**
 * Decodifica .mp3, .flac y .wav a PCM de 16 bits con dr_libs (source/flux/vendor/drlibs).
 * No usa Flixel ni Lime: FluxAudio arma el sonido con lo que devuelve.
 */
@:build(flux.audio.AudioBuild.inject())
class FluxAudioDecoder
{
	/** El formato de dr_libs para una extensión (sin el punto), o 0 si no es de dr_libs. */
	public static function formatOf(ext:String):Int
	{
		return switch (ext == null ? '' : ext.toLowerCase())
		{
			case 'mp3': FluxAudioNative.MP3;
			case 'flac': FluxAudioNative.FLAC;
			case 'wav': FluxAudioNative.WAV;
			default: 0;
		}
	}

	/** Decodifica un archivo entero que ya está en memoria. null si no se pudo. */
	public static function decode(data:Bytes, format:Int):FluxPcm
	{
		if (data == null || data.length == 0 || format == 0)
			return null;

		var pcm:cpp.RawPointer<cpp.Void> = FluxAudioNative.decode(cpp.Pointer.ofArray(data.getData()).raw, data.length, format);
		if (pcm == null)
			return null;

		var result:FluxPcm = null;
		var size:Int = FluxAudioNative.size(pcm);
		if (size > 0)
		{
			var out:Bytes = Bytes.alloc(size);
			FluxAudioNative.copy(pcm, cpp.Pointer.ofArray(out.getData()).raw);
			result = {channels: FluxAudioNative.channels(pcm), rate: FluxAudioNative.rate(pcm), data: out};
		}
		FluxAudioNative.free(pcm);
		return result;
	}

	/** Lee y decodifica un .mp3, .flac o .wav. null si no se pudo. */
	public static function decodeFile(path:String):FluxPcm
	{
		var format:Int = formatOf(Path.extension(path));
		if (format == 0)
			return null;
		var data:Bytes = null;
		try
		{
			data = sys.io.File.getBytes(path);
		}
		catch (e:Dynamic)
		{
			return null;
		}
		return decode(data, format);
	}
}
#end
