#include "flux_textures.h"

#include <stdint.h>
#include <string.h>
#include <vector>

#include "astc.h"
#include "bcn.h"
#include "etc.h"

namespace
{
	void expand565(unsigned value, unsigned char *color)
	{
		unsigned r = (value >> 11) & 31, g = (value >> 5) & 63, b = value & 31;
		color[0] = (unsigned char) ((r << 3) | (r >> 2));
		color[1] = (unsigned char) ((g << 2) | (g >> 4));
		color[2] = (unsigned char) ((b << 3) | (b >> 2));
		color[3] = 255;
	}

	/* Los colores de un bloque BC1. En BC2 y BC3 (`fourColors`) siempre son cuatro. */
	void colorBlock(const unsigned char *data, bool fourColors, bool transparent, unsigned char out[16][4])
	{
		unsigned first = data[0] | (data[1] << 8), second = data[2] | (data[3] << 8);
		unsigned char colors[4][4];
		expand565(first, colors[0]);
		expand565(second, colors[1]);
		for (int i = 0; i < 3; i++)
		{
			int a = colors[0][i], b = colors[1][i];
			if (fourColors || first > second)
			{
				colors[2][i] = (unsigned char) ((a * 2 + b + 1) / 3);
				colors[3][i] = (unsigned char) ((a + b * 2 + 1) / 3);
			}
			else
			{
				colors[2][i] = (unsigned char) ((a + b) / 2);
				colors[3][i] = 0;
			}
		}
		colors[2][3] = 255;
		colors[3][3] = (!fourColors && first <= second && transparent) ? 0 : 255;
		uint32_t bits = data[4] | (data[5] << 8) | (data[6] << 16) | ((uint32_t) data[7] << 24);
		for (int i = 0; i < 16; i++, bits >>= 2)
			memcpy(out[i], colors[bits & 3], 4);
	}

	void alphaBlock(const unsigned char *data, unsigned char out[16][4])
	{
		int levels[8] = {data[0], data[1]};
		if (levels[0] > levels[1])
			for (int i = 1; i < 7; i++) levels[i + 1] = (levels[0] * (7 - i) + levels[1] * i + 3) / 7;
		else
		{
			for (int i = 1; i < 5; i++) levels[i + 1] = (levels[0] * (5 - i) + levels[1] * i + 2) / 5;
			levels[6] = 0;
			levels[7] = 255;
		}
		uint64_t bits = 0;
		for (int i = 0; i < 6; i++) bits |= (uint64_t) data[2 + i] << (i * 8);
		for (int i = 0; i < 16; i++, bits >>= 3) out[i][3] = (unsigned char) levels[bits & 7];
	}

	/* BC1 (1), BC1 sin transparencia (0), BC2 (2) y BC3 (3) */
	void decodeS3TC(int kind, const unsigned char *data, int width, int height, unsigned char *out)
	{
		unsigned char block[16][4];
		for (int by = 0; by < height; by += 4)
			for (int bx = 0; bx < width; bx += 4)
			{
				if (kind >= 2)
				{
					colorBlock(data + 8, true, false, block);
					if (kind == 3) alphaBlock(data, block);
					else
						for (int i = 0; i < 16; i++) block[i][3] = (unsigned char) (((data[i >> 1] >> ((i & 1) * 4)) & 15) * 17);
					data += 16;
				}
				else
				{
					colorBlock(data, false, kind == 1, block);
					data += 8;
				}
				for (int y = 0; y < 4 && by + y < height; y++)
					for (int x = 0; x < 4 && bx + x < width; x++) memcpy(out + ((size_t) (by + y) * width + bx + x) * 4, block[y * 4 + x], 4);
			}
	}

	/* Si un bloque de ASTC está bien armado (las reglas de la sección C.2.24 de la especificación de ASTC). */
	bool validASTC(const unsigned char *block, int blockX, int blockY)
	{
		const int mode = block[0] | (block[1] << 8);
		if ((mode & 0x1FF) == 0x1FC) return true; /* Un solo color. */
		if ((mode & 15) == 0 || (mode & 0x1C3) == 0x1C0) return false;

		/* Los pesos: cuántos son y cuántos bits ocupan. */
		const int a = (mode >> 5) & 3, b = (mode >> 7) & 3;
		bool two = (mode & 0x400) != 0, precise = (mode & 0x200) != 0;
		int columns, rows, range = (mode >> 4) & 1;
		if ((mode & 3) != 0)
		{
			range |= (mode & 3) << 1;
			switch ((mode >> 2) & 3)
			{
				case 0: columns = b + 4; rows = a + 2; break;
				case 1: columns = b + 8; rows = a + 2; break;
				case 2: columns = a + 2; rows = b + 8; break;
				default:
					if ((b & 2) != 0) { columns = (b & 1) + 2; rows = a + 2; }
					else { columns = a + 2; rows = (b & 1) + 6; }
			}
		}
		else
		{
			range |= ((mode >> 2) & 3) << 1;
			switch (b)
			{
				case 0: columns = 12; rows = a + 2; break;
				case 1: columns = a + 2; rows = 12; break;
				case 2: columns = a + 6; rows = ((mode >> 9) & 3) + 6; two = precise = false; break;
				default: columns = a == 0 ? 6 : 10; rows = a == 0 ? 10 : 6;
			}
		}
		if (range < 2 || columns > blockX || rows > blockY) return false;
		static const int BITS[12] = {1, 0, 2, 0, 1, 3, 1, 2, 4, 2, 3, 5}, BASE[12] = {0, 3, 0, 5, 3, 0, 5, 3, 0, 5, 3, 0};
		const int kind = range - 2 + (precise ? 6 : 0), weights = columns * rows * (two ? 2 : 1);
		if (weights > 64) return false;
		const int weightBits = weights * BITS[kind] + (BASE[kind] == 3 ? (weights * 8 + 4) / 5 : BASE[kind] == 5 ? (weights * 7 + 2) / 3 : 0);
		if (weightBits < 24 || weightBits > 96) return false;

		/* Los colores: cuántos números son, y si entran en los bits que quedan. */
		const int parts = ((mode >> 11) & 3) + 1;
		if (two && parts == 4) return false;
		int values = 0, used = two ? 2 : 0;
		if (parts == 1)
		{
			values = ((block[2] & 1) * 2 + (block[1] >> 7) + 1) * 2;
			used += 17;
		}
		else
		{
			const int types = (block[2] >> 7) | ((block[3] & 31) << 1);
			if ((types & 3) == 0)
			{
				values = parts * ((types >> 4) + 1) * 2;
				used += 29;
			}
			else
			{
				for (int i = 0; i < parts; i++) values += ((types & 3) + ((types >> (2 + i)) & 1)) * 2;
				used += 25 + parts * 3;
			}
		}
		return values <= 18 && 128 - used - weightBits >= (13 * values + 4) / 5;
	}

	/*
	 * El lector confía en lo que dice cada bloque, y con un archivo dañado se saldría de la memoria: los bloques mal armados se cambian
	 * por uno transparente.
	 */
	bool decodeASTC(const unsigned char *data, int width, int height, int blockX, int blockY, uint32_t *image)
	{
		if (blockX < 4 || blockX > 12 || blockY < 4 || blockY > 12) return false;
		static const unsigned char EMPTY[16] = {0xFC, 0xFD, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF};
		const size_t size = (size_t) ((width + blockX - 1) / blockX) * ((height + blockY - 1) / blockY) * 16;
		std::vector<unsigned char> repaired;
		for (size_t i = 0; i < size; i += 16)
		{
			if (validASTC(data + i, blockX, blockY)) continue;
			if (repaired.empty()) repaired.assign(data, data + size);
			memcpy(repaired.data() + i, EMPTY, 16);
		}
		return decode_astc(repaired.empty() ? data : repaired.data(), width, height, blockX, blockY, image) != 0;
	}
}

bool flux_texture_decode(int kind, const unsigned char *data, int width, int height, int blockX, int blockY, unsigned char *out)
{
	if (kind <= 3)
	{
		decodeS3TC(kind, data, width, height, out);
		return true;
	}

	/* texture2ddecoder escribe azul, verde, rojo y transparencia. */
	uint32_t *image = (uint32_t *) out;
	int done = 0;
	switch (kind)
	{
		case 4: done = decode_bc4(data, width, height, image); break;
		case 5: done = decode_bc5(data, width, height, image); break;
		case 7: done = decode_bc7(data, width, height, image); break;
		case 10: done = decode_etc1(data, width, height, image); break;
		case 11: done = decode_etc2(data, width, height, image); break;
		case 12: done = decode_etc2a1(data, width, height, image); break;
		case 13: done = decode_etc2a8(data, width, height, image); break;
		case 20: done = decodeASTC(data, width, height, blockX, blockY, image); break;
		default: return false;
	}
	if (!done) return false;
	size_t size = (size_t) width * height * 4;
	for (size_t i = 0; i < size; i += 4)
	{
		unsigned char blue = out[i];
		out[i] = out[i + 2];
		out[i + 2] = blue;
	}
	return true;
}
