/*
	Flux Engine: lee el audio .mp3, .flac y .wav de los mods con dr_libs
	(dr_mp3, dr_flac y dr_wav de David Reid, dominio público o MIT-0: ver LICENSE).
*/
#define DR_MP3_IMPLEMENTATION
#define DR_MP3_NO_STDIO
#define DR_FLAC_IMPLEMENTATION
#define DR_FLAC_NO_STDIO
#define DR_WAV_IMPLEMENTATION
#define DR_WAV_NO_STDIO
#include "dr_mp3.h"
#include "dr_flac.h"
#include "dr_wav.h"

#include "flux_audio.h"

#include <limits.h>
#include <stdlib.h>
#include <string.h>

typedef struct
{
	short* samples;
	int size;
	int channels;
	int rate;
	int format; /* con qué se libera (0: free) */
} FluxAudioPcm;

static void free_samples(void* samples, int format)
{
	switch (format)
	{
		case FLUX_AUDIO_MP3: drmp3_free(samples, NULL); break;
		case FLUX_AUDIO_FLAC: drflac_free(samples, NULL); break;
		case FLUX_AUDIO_WAV: drwav_free(samples, NULL); break;
		default: free(samples); break;
	}
}

/* OpenAL solo reproduce mono y estéreo: con más canales (5.1...) se mezclan en dos,
   los pares a la izquierda y los impares a la derecha. */
static short* to_stereo(const short* in, unsigned long long frames, unsigned int channels)
{
	unsigned long long i;
	unsigned int c;
	short* out = (short*)malloc((size_t)(frames * 2 * sizeof(short)));
	if (out == NULL)
		return NULL;
	for (i = 0; i < frames; i++)
	{
		const short* frame = in + i * channels;
		long left = 0, right = 0;
		unsigned int leftCount = 0, rightCount = 0;
		for (c = 0; c < channels; c++)
		{
			if (c % 2 == 0) { left += frame[c]; leftCount++; }
			else { right += frame[c]; rightCount++; }
		}
		out[i * 2] = (short)(left / (long)leftCount);
		out[i * 2 + 1] = (short)(right / (long)rightCount);
	}
	return out;
}

void* flux_audio_decode(const unsigned char* data, int size, int format)
{
	short* samples = NULL;
	unsigned int channels = 0, rate = 0;
	unsigned long long frames = 0;
	FluxAudioPcm* pcm;

	if (data == NULL || size <= 0)
		return NULL;

	switch (format)
	{
		case FLUX_AUDIO_MP3:
		{
			drmp3_config config;
			drmp3_uint64 count = 0;
			memset(&config, 0, sizeof(config));
			samples = drmp3_open_memory_and_read_pcm_frames_s16(data, (size_t)size, &config, &count, NULL);
			channels = config.channels;
			rate = config.sampleRate;
			frames = count;
			break;
		}
		case FLUX_AUDIO_FLAC:
		{
			drflac_uint64 count = 0;
			samples = drflac_open_memory_and_read_pcm_frames_s16(data, (size_t)size, &channels, &rate, &count, NULL);
			frames = count;
			break;
		}
		case FLUX_AUDIO_WAV:
		{
			drwav_uint64 count = 0;
			samples = drwav_open_memory_and_read_pcm_frames_s16(data, (size_t)size, &channels, &rate, &count, NULL);
			frames = count;
			break;
		}
		default:
			return NULL;
	}

	if (samples == NULL)
		return NULL;
	if (frames == 0 || channels == 0 || rate == 0)
	{
		free_samples(samples, format);
		return NULL;
	}

	if (channels > 2)
	{
		short* stereo = to_stereo(samples, frames, channels);
		free_samples(samples, format);
		if (stereo == NULL)
			return NULL;
		samples = stereo;
		channels = 2;
		format = 0; /* ahora es de malloc */
	}

	if (frames * channels * 2 > (unsigned long long)INT_MAX)
	{
		/* más de 2 GB de audio */
		free_samples(samples, format);
		return NULL;
	}

	pcm = (FluxAudioPcm*)malloc(sizeof(FluxAudioPcm));
	if (pcm == NULL)
	{
		free_samples(samples, format);
		return NULL;
	}
	pcm->samples = samples;
	pcm->size = (int)(frames * channels * 2);
	pcm->channels = (int)channels;
	pcm->rate = (int)rate;
	pcm->format = format;
	return pcm;
}

int flux_audio_channels(void* pcm) { return pcm == NULL ? 0 : ((FluxAudioPcm*)pcm)->channels; }
int flux_audio_rate(void* pcm) { return pcm == NULL ? 0 : ((FluxAudioPcm*)pcm)->rate; }
int flux_audio_size(void* pcm) { return pcm == NULL ? 0 : ((FluxAudioPcm*)pcm)->size; }

void flux_audio_copy(void* pcm, unsigned char* out)
{
	if (pcm != NULL && out != NULL)
		memcpy(out, ((FluxAudioPcm*)pcm)->samples, (size_t)((FluxAudioPcm*)pcm)->size);
}

void flux_audio_free(void* pcm)
{
	if (pcm == NULL)
		return;
	free_samples(((FluxAudioPcm*)pcm)->samples, ((FluxAudioPcm*)pcm)->format);
	free(pcm);
}
