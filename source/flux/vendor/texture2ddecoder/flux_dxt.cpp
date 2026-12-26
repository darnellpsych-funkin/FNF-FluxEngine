#include "flux_dxt.h"
#include "flux_textures.h"

#include <atomic>
#include <stddef.h>
#include <string.h>
#include <thread>
#include <vector>

#define STB_DXT_IMPLEMENTATION
#define STB_DXT_STATIC
#include "../stb_dxt/stb_dxt.h"

namespace
{
	/* Cuántos bytes ocupa cada bloque. */
	int blockBytes(int kind)
	{
		switch (kind)
		{
			case 0: case 1: case 4: case 10: case 11: case 12: return 8;
			default: return 16;
		}
	}

	/* Una imagen comprimida, que se abre de a franjas: así no hace falta tenerla entera abierta. */
	struct Source
	{
		int kind;
		const unsigned char *data;
		int width, height, blockX, blockY;
		size_t row;
		int stripe, stripes;

		Source(int kind, const unsigned char *data, int width, int height, int blockX, int blockY)
			: kind(kind), data(data), width(width), height(height), blockX(blockX), blockY(blockY)
		{
			row = (size_t) ((width + blockX - 1) / blockX) * blockBytes(kind);
			/* Cada franja termina justo en un bloque de los dos formatos. */
			stripe = blockY;
			while (stripe % 4 != 0) stripe += blockY;
			while (stripe < 64) stripe *= 2;
			stripes = (height + stripe - 1) / stripe;
		}

		int rows(int index) const
		{
			const int left = height - index * stripe;
			return left < stripe ? left : stripe;
		}

		bool open(int index, unsigned char *pixels) const
		{
			return flux_texture_decode(kind, data + row * (index * stripe / blockY), width, rows(index), blockX, blockY, pixels) != 0;
		}

		/* Llama a `work(franja, puntos)` con cada franja (una de cada `step`), entre varios hilos. */
		template <typename Work> bool each(int step, Work work) const
		{
			std::atomic<int> next(0);
			std::atomic<bool> failed(false);
			auto run = [&]()
			{
				std::vector<unsigned char> pixels((size_t) width * stripe * 4);
				for (int index = step * next++; index < stripes && !failed; index = step * next++)
				{
					if (open(index, pixels.data())) work(index, pixels.data());
					else failed = true;
				}
			};
			unsigned threads = std::thread::hardware_concurrency();
			const unsigned parts = (unsigned) ((stripes + step - 1) / step);
			if (threads > 8) threads = 8;
			if (threads > parts) threads = parts;
			std::vector<std::thread> others;
			try
			{
				for (unsigned i = 1; i < threads; i++) others.emplace_back(run);
			}
			catch (...)
			{
				/* Sin más hilos se hace todo en este. */
			}
			run();
			for (size_t i = 0; i < others.size(); i++) others[i].join();
			return !failed;
		}
	};

	int brightest(const unsigned char *pixel)
	{
		int most = pixel[0] > pixel[1] ? pixel[0] : pixel[1];
		return most > pixel[2] ? most : pixel[2];
	}

	/*
	 * Si los colores ya vienen multiplicados por la transparencia. Los archivos no lo dicen, pero se nota: ningún punto tiene más
	 * color que transparencia, y los más transparentes son más oscuros que los otros. Con las imágenes que no dejan claro qué son
	 * (como un contorno negro) da lo mismo, y se toman como un PNG.
	 */
	bool isMultiplied(const Source &source)
	{
		std::atomic<long long> seen(0), over(0), faint(0), faintColor(0), solid(0), solidColor(0);
		const bool opened = source.each(source.stripes > 32 ? source.stripes / 16 : 1, [&](int index, const unsigned char *pixels)
		{
			long long count[6] = {0, 0, 0, 0, 0, 0};
			const size_t total = (size_t) source.width * source.rows(index);
			for (size_t i = 0; i < total; i++, pixels += 4)
			{
				const int alpha = pixels[3];
				if (alpha == 255) continue;
				const int color = brightest(pixels);
				if (color > alpha + 24) count[1]++;
				if (alpha == 0) continue;
				count[0]++;
				if (alpha >= 8 && alpha <= 80)
				{
					count[2]++;
					count[3] += color;
				}
				else if (alpha >= 176 && alpha <= 247)
				{
					count[4]++;
					count[5] += color;
				}
			}
			seen += count[0];
			over += count[1];
			faint += count[2];
			faintColor += count[3];
			solid += count[4];
			solidColor += count[5];
		});
		if (!opened || faint < 32 || solid < 32 || over * 40 > seen) return false;
		return solidColor > 24 * solid && 2 * faintColor * solid < solidColor * faint;
	}

	/*
	 * Los colores de un bloque con partes transparentes, cuando van multiplicados: esas partes tienen que quedar en negro, porque lo
	 * que tengan de color se suma al fondo y se ve como basura en los bordes. Si el compresor las ensució, se prueba con un bloque
	 * que va del negro a un solo color, y queda el que tenga menos error (el de lo transparente cuenta más).
	 */
	void cleanColors(const unsigned char block[64], unsigned char *out)
	{
		const int from = out[0] | (out[1] << 8), to = out[2] | (out[3] << 8);
		int palette[4][3];
		for (int e = 0; e < 2; e++)
		{
			const int color = e == 0 ? from : to;
			palette[e][0] = ((color >> 11) * 527 + 23) >> 6;
			palette[e][1] = (((color >> 5) & 63) * 259 + 33) >> 6;
			palette[e][2] = ((color & 31) * 527 + 23) >> 6;
		}
		for (int c = 0; c < 3; c++)
		{
			palette[2][c] = (2 * palette[0][c] + palette[1][c]) / 3;
			palette[3][c] = (palette[0][c] + 2 * palette[1][c]) / 3;
		}
		const unsigned bits = out[4] | (out[5] << 8) | (out[6] << 16) | ((unsigned) out[7] << 24);
		const int WEIGHT = 4;
		long long before = 0;
		int dirt = 0;
		for (int i = 0; i < 16; i++)
		{
			const int *color = palette[(bits >> (i * 2)) & 3];
			int error = 0;
			for (int c = 0; c < 3; c++) error += (block[i * 4 + c] - color[c]) * (block[i * 4 + c] - color[c]);
			if (block[i * 4 + 3] == 0 && error > dirt) dirt = error;
			before += block[i * 4 + 3] == 0 ? error * WEIGHT : error;
		}
		if (dirt <= 3 * 8 * 8) return;

		/* El color más fuerte del bloque, y cuánto de ese color tiene cada punto (en tercios). */
		float line[3] = {0, 0, 0};
		int strongest = 0;
		for (int i = 0; i < 16; i++)
		{
			const int power = block[i * 4] * block[i * 4] + block[i * 4 + 1] * block[i * 4 + 1] + block[i * 4 + 2] * block[i * 4 + 2];
			if (power <= strongest) continue;
			strongest = power;
			for (int c = 0; c < 3; c++) line[c] = block[i * 4 + c];
		}
		int part[16];
		for (int turn = 0; turn < 4; turn++)
		{
			const float size = line[0] * line[0] + line[1] * line[1] + line[2] * line[2];
			if (size < 1) return;
			float sum[3] = {0, 0, 0}, total = 0;
			for (int i = 0; i < 16; i++)
			{
				const unsigned char *pixel = block + i * 4;
				const float share = (pixel[0] * line[0] + pixel[1] * line[1] + pixel[2] * line[2]) / size;
				part[i] = share < 1 / 6.f ? 0 : share < 0.5f ? 1 : share < 5 / 6.f ? 2 : 3;
				const float w = part[i] / 3.f;
				for (int c = 0; c < 3; c++) sum[c] += w * pixel[c];
				total += w * w;
			}
			if (total <= 0) return;
			for (int c = 0; c < 3; c++) line[c] = sum[c] / total < 255 ? sum[c] / total : 255;
		}
		const int red = (int) (line[0] * 31 / 255 + 0.5f), green = (int) (line[1] * 63 / 255 + 0.5f), blue = (int) (line[2] * 31 / 255 + 0.5f);
		const int full[3] = {(red * 527 + 23) >> 6, (green * 259 + 33) >> 6, (blue * 527 + 23) >> 6};
		long long after = 0;
		for (int i = 0; i < 16; i++)
		{
			int error = 0;
			for (int c = 0; c < 3; c++)
			{
				const int off = block[i * 4 + c] - full[c] * part[i] / 3;
				error += off * off;
			}
			after += block[i * 4 + 3] == 0 ? error * WEIGHT : error;
		}
		if (after >= before) return;

		/* El primer color es el fuerte y el segundo el negro: los tercios de cada punto van en ese orden. */
		static const unsigned NUMBER[4] = {1, 3, 2, 0};
		const int color = (red << 11) | (green << 5) | blue;
		unsigned chosen = 0;
		for (int i = 0; i < 16; i++) chosen |= NUMBER[part[i]] << (i * 2);
		out[0] = (unsigned char) color;
		out[1] = (unsigned char) (color >> 8);
		out[2] = out[3] = 0;
		for (int i = 0; i < 4; i++) out[4 + i] = (unsigned char) (chosen >> (i * 8));
	}

	/*
	 * Un bloque de 4x4 a DXT5. Devuelve si algún punto es transparente.
	 *
	 * A los puntos transparentes se les pone el color de los que se ven: si no, los bordes quedan oscuros al achicar o agrandar la
	 * imagen. Con los colores multiplicados es al revés, tienen que quedar en negro.
	 */
	bool encodeBlock(unsigned char block[64], unsigned char *out, bool multiplied, bool multiply)
	{
		unsigned total[3] = {0, 0, 0}, seen = 0;
		bool transparent = false;
		for (int i = 0; i < 64; i += 4)
		{
			const unsigned alpha = block[i + 3];
			if (alpha < 255) transparent = true;
			if (multiply)
			{
				for (int c = 0; c < 3; c++) block[i + c] = (unsigned char) ((block[i + c] * alpha + 127) / 255);
			}
			if (alpha == 0)
			{
				if (multiplied) block[i] = block[i + 1] = block[i + 2] = 0;
				continue;
			}
			for (int c = 0; c < 3; c++) total[c] += block[i + c];
			seen++;
		}
		if (transparent && !multiplied && !multiply && seen > 0 && seen < 16)
		{
			for (int i = 0; i < 64; i += 4)
			{
				if (block[i + 3] != 0) continue;
				for (int c = 0; c < 3; c++) block[i + c] = (unsigned char) (total[c] / seen);
			}
		}
		stb_compress_dxt_block(out, block, 1, STB_DXT_NORMAL);
		if ((multiplied || multiply) && seen > 0 && seen < 16) cleanColors(block, out + 8);
		return transparent;
	}
}

int flux_texture_to_dxt(int kind, const unsigned char *data, int width, int height, int blockX, int blockY, unsigned char *out, bool multiply)
{
	if (width <= 0 || height <= 0 || blockX <= 0 || blockY <= 0) return 0;

	const Source source(kind, data, width, height, blockX, blockY);
	const int columns = (width + 3) / 4;
	const bool multiplied = multiply && isMultiplied(source);
	if (multiplied) multiply = false;

	std::atomic<bool> transparent(false);
	const bool done = source.each(1, [&](int index, const unsigned char *pixels)
	{
		const int rows = source.rows(index);
		unsigned char block[64];
		bool found = false;
		for (int by = 0; by < rows; by += 4)
		{
			unsigned char *target = out + (size_t) columns * 16 * ((index * source.stripe + by) / 4);
			for (int bx = 0; bx < width; bx += 4, target += 16)
			{
				/* En el borde se repite el último punto. */
				for (int y = 0; y < 4; y++)
				{
					const unsigned char *row = pixels + (size_t) width * 4 * (by + y < rows ? by + y : rows - 1);
					if (bx + 4 <= width) memcpy(block + y * 16, row + (size_t) bx * 4, 16);
					else
						for (int x = 0; x < 4; x++) memcpy(block + y * 16 + x * 4, row + (size_t) (bx + x < width ? bx + x : width - 1) * 4, 4);
				}
				if (encodeBlock(block, target, multiplied, multiply)) found = true;
			}
		}
		if (found) transparent = true;
	});
	if (!done) return 0;
	if (transparent) return 5;

	/* Sin transparencia alcanza con los colores: la mitad de cada bloque. */
	const size_t blocks = (size_t) columns * ((height + 3) / 4);
	for (size_t i = 0; i < blocks; i++) memmove(out + i * 8, out + i * 16 + 8, 8);
	return 1;
}
