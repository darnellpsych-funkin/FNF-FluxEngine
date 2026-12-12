/*
 * Flux Engine: las texturas .astc (comprimidas para celulares), decodificadas en la CPU.
 *
 * Adaptado de native/astc/ms_astc.cpp de MultiSlice (https://github.com/MultiSliceCrew/MultiSlice,
 * commit 30f0decb1, "Decode ASTC textures on the CPU when the GPU cannot"), de BrenoCooler98 y
 * StefanDeluxe93, licencia Apache 2.0.
 * Cambios: solo los tamaños de bloque de ASTC 2D y texturas de una capa (se revisa la profundidad);
 * devuelve cuántos bloques no se pudieron leer; los bloques se decodifican en varios hilos si la
 * textura es grande; comentarios en español.
 *
 * Los bloques los decodifica android_astc_decomp.cpp, de basis_universal (Binomial LLC), que es el
 * decodificador de ASTC de dEQP (Android Open Source Project), sin cambios. Ver LICENSE y NOTICE.
 */
#include "flux_astc.h"

#include <stdint.h>
#include <string.h>
#include <cstddef>

/* Varios hilos salvo con un libstdc++ sin hilos (MinGW con hilos de Win32). */
#if defined(__GLIBCXX__) && !defined(_GLIBCXX_HAS_GTHREADS)
#define FLUX_ASTC_THREADS 0
#else
#define FLUX_ASTC_THREADS 1
#include <atomic>
#include <thread>
#include <vector>
#endif

namespace basisu_astc
{
	namespace astc
	{
		bool decompress_ldr(uint8_t *pDst, const uint8_t *data, bool isSRGB, int blockWidth, int blockHeight, bool rejectVoidExtentNaNInf);
	}
}

/* Los tamaños de bloque de ASTC 2D. */
static bool fluxAstcValidBlock(int w, int h)
{
	static const int sizes[14][2] = {{4, 4}, {5, 4}, {5, 5}, {6, 5}, {6, 6}, {8, 5}, {8, 6}, {8, 8}, {10, 5}, {10, 6}, {10, 8}, {10, 10}, {12, 10}, {12, 12}};
	for (int i = 0; i < 14; i++)
		if (sizes[i][0] == w && sizes[i][1] == h)
			return true;
	return false;
}

extern "C" int flux_astc_info(const unsigned char *file, int length, int *width, int *height, int *blockWidth, int *blockHeight)
{
	if (file == NULL || length < 16)
		return FLUX_ASTC_TOO_SHORT;
	/* la firma 0x5CA1AB13 en little endian */
	if (file[0] != 0x13 || file[1] != 0xAB || file[2] != 0xA1 || file[3] != 0x5C)
		return FLUX_ASTC_NOT_ASTC;
	const int bw = file[4], bh = file[5], bd = file[6];
	const int w = file[7] | (file[8] << 8) | (file[9] << 16);
	const int h = file[10] | (file[11] << 8) | (file[12] << 16);
	const int d = file[13] | (file[14] << 8) | (file[15] << 16);
	if (bd != 1 || d != 1 || !fluxAstcValidBlock(bw, bh))
		return FLUX_ASTC_BAD_BLOCK;
	if (w <= 0 || h <= 0 || w > 16384 || h > 16384)
		return FLUX_ASTC_BAD_SIZE;
	const long long blocks = (long long)((w + bw - 1) / bw) * ((h + bh - 1) / bh);
	if (16 + blocks * 16 > (long long)length)
		return FLUX_ASTC_TRUNCATED;
	if (width) *width = w;
	if (height) *height = h;
	if (blockWidth) *blockWidth = bw;
	if (blockHeight) *blockHeight = bh;
	return FLUX_ASTC_OK;
}

/* Las filas de bloques de `first` a `last` (sin incluir). Devuelve cuántos bloques fallaron. */
static int fluxAstcRows(const unsigned char *file, unsigned char *out, int width, int height, int bw, int bh, int first, int last)
{
	const int blocksX = (width + bw - 1) / bw;
	uint8_t pixels[12 * 12 * 4];
	int failed = 0;
	for (int by = first; by < last; by++)
	{
		const unsigned char *block = file + 16 + (size_t)by * blocksX * 16;
		for (int bx = 0; bx < blocksX; bx++, block += 16)
		{
			if (!basisu_astc::astc::decompress_ldr(pixels, block, false, bw, bh, false))
			{
				memset(pixels, 0, sizeof(pixels));
				failed++;
			}
			/* los bloques del borde derecho y de abajo se recortan */
			const int columns = (bx * bw + bw > width) ? width - bx * bw : bw;
			for (int y = 0; y < bh; y++)
			{
				const int py = by * bh + y;
				if (py >= height)
					break;
				memcpy(out + ((size_t)py * width + (size_t)bx * bw) * 4, pixels + y * bw * 4, (size_t)columns * 4);
			}
		}
	}
	return failed;
}

extern "C" int flux_astc_decode(const unsigned char *file, int length, unsigned char *out, int *failedBlocks)
{
	int width = 0, height = 0, bw = 0, bh = 0;
	const int status = flux_astc_info(file, length, &width, &height, &bw, &bh);
	if (failedBlocks)
		*failedBlocks = 0;
	if (status != FLUX_ASTC_OK)
		return status;
	if (out == NULL)
		return FLUX_ASTC_BAD_SIZE;

	const int blocksY = (height + bh - 1) / bh;
	const long long total = (long long)((width + bw - 1) / bw) * blocksY;

	int failed = 0;
#if FLUX_ASTC_THREADS
	/* una textura grande se reparte en varios hilos, de a filas de bloques */
	unsigned threads = std::thread::hardware_concurrency();
	if (threads > 8)
		threads = 8;
	if (threads < 1 || total < 4096)
		threads = 1;
	if (threads > (unsigned)blocksY)
		threads = (unsigned)blocksY;
	if (threads > 1)
	{
		const int step = (blocksY + (int)threads - 1) / (int)threads;
		std::atomic<int> counted(0);
		std::vector<std::thread> workers;
		int handedUntil = step; /* hasta dónde ya tiene hilo (este hilo hace de 0 a step) */
		try
		{
			workers.reserve(threads);
			for (int first = step; first < blocksY; first += step)
			{
				const int last = first + step < blocksY ? first + step : blocksY;
				workers.emplace_back([&counted, file, out, width, height, bw, bh, first, last]() {
					counted += fluxAstcRows(file, out, width, height, bw, bh, first, last);
				});
				handedUntil = last;
			}
		}
		catch (...)
		{
			/* si no se pudo crear un hilo, este hilo hace lo que falta */
		}
		failed += fluxAstcRows(file, out, width, height, bw, bh, 0, step < blocksY ? step : blocksY);
		if (handedUntil < blocksY)
			failed += fluxAstcRows(file, out, width, height, bw, bh, handedUntil, blocksY);
		for (size_t i = 0; i < workers.size(); i++)
			workers[i].join();
		failed += counted.load();
	}
	else
#endif
		failed = fluxAstcRows(file, out, width, height, bw, bh, 0, blocksY);

	if (failedBlocks)
		*failedBlocks = failed;
	return (failed > 0 && failed == total) ? FLUX_ASTC_UNREADABLE : FLUX_ASTC_OK;
}
