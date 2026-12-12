/*
 * Flux Engine: las texturas .astc (comprimidas para celulares), decodificadas en la CPU.
 * Adaptado de native/astc/ms_astc.cpp de MultiSlice (https://github.com/MultiSliceCrew/MultiSlice,
 * commit 30f0decb1), de BrenoCooler98 y StefanDeluxe93, licencia Apache 2.0. Ver flux_astc.cpp.
 */
#ifndef FLUX_ASTC_H
#define FLUX_ASTC_H

#ifdef __cplusplus
extern "C" {
#endif

/* Lo que se puede saber de un .astc antes de decodificarlo. */
enum
{
	FLUX_ASTC_OK = 0,
	FLUX_ASTC_TOO_SHORT = 1,   /* menos de 16 bytes */
	FLUX_ASTC_NOT_ASTC = 2,    /* no empieza con la firma de los .astc */
	FLUX_ASTC_BAD_BLOCK = 3,   /* bloques que no son de ASTC 2D (o una textura 3D) */
	FLUX_ASTC_BAD_SIZE = 4,    /* ancho o alto en 0 o de más de 16384 */
	FLUX_ASTC_TRUNCATED = 5,   /* faltan bloques al final */
	FLUX_ASTC_UNREADABLE = 6   /* ningún bloque se pudo leer (por ejemplo, ASTC HDR) */
};

/* La cabecera: ancho, alto y tamaño de los bloques. Devuelve FLUX_ASTC_OK o el problema. */
int flux_astc_info(const unsigned char *file, int length, int *width, int *height, int *blockWidth, int *blockHeight);

/*
 * Decodifica un .astc 2D LDR a RGBA de 8 bits sin premultiplicar: `out` tiene que tener
 * ancho * alto * 4 bytes. Los bloques que no se pueden leer quedan transparentes y se cuentan
 * en `failedBlocks` (puede ser NULL). Devuelve FLUX_ASTC_OK o el problema.
 */
int flux_astc_decode(const unsigned char *file, int length, unsigned char *out, int *failedBlocks);

#ifdef __cplusplus
}
#endif

#endif
