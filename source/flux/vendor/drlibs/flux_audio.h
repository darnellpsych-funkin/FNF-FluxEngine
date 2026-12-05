/*
	Flux Engine: lee el audio .mp3, .flac y .wav de los mods con dr_libs (ver README.md).
	Siempre devuelve PCM de 16 bits, mono o estéreo (lo que reproduce OpenAL).
*/
#ifndef FLUX_AUDIO_H
#define FLUX_AUDIO_H

#ifdef __cplusplus
extern "C" {
#endif

#define FLUX_AUDIO_MP3 1
#define FLUX_AUDIO_FLAC 2
#define FLUX_AUDIO_WAV 3

/* Decodifica el archivo entero (que ya está en memoria). NULL si no se pudo. */
void* flux_audio_decode(const unsigned char* data, int size, int format);
int flux_audio_channels(void* pcm);
int flux_audio_rate(void* pcm);
/* Cuántos bytes de PCM hay (cuadros * canales * 2) */
int flux_audio_size(void* pcm);
/* Copia el PCM a `out` (tiene que tener flux_audio_size bytes) */
void flux_audio_copy(void* pcm, unsigned char* out);
void flux_audio_free(void* pcm);

#ifdef __cplusplus
}
#endif

#endif
