package flux.audio;

#if (cpp && FLUX_AUDIO)
/** Funciones de `flux_audio.h` (source/flux/vendor/drlibs). */
@:include('flux_audio.h')
extern class FluxAudioNative
{
	public static inline var MP3:Int = 1;
	public static inline var FLAC:Int = 2;
	public static inline var WAV:Int = 3;

	@:native('flux_audio_decode') static function decode(data:cpp.RawPointer<cpp.UInt8>, size:Int, format:Int):cpp.RawPointer<cpp.Void>;
	@:native('flux_audio_channels') static function channels(pcm:cpp.RawPointer<cpp.Void>):Int;
	@:native('flux_audio_rate') static function rate(pcm:cpp.RawPointer<cpp.Void>):Int;
	@:native('flux_audio_size') static function size(pcm:cpp.RawPointer<cpp.Void>):Int;
	@:native('flux_audio_copy') static function copy(pcm:cpp.RawPointer<cpp.Void>, out:cpp.RawPointer<cpp.UInt8>):Void;
	@:native('flux_audio_free') static function free(pcm:cpp.RawPointer<cpp.Void>):Void;
}
#end
