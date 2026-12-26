/*
 * Flux: pasa a DXT, que leen todas las tarjetas de video de PC, una textura comprimida que la tarjeta no lee (ASTC, ETC2, BC7...).
 *
 * Usa el lector de esta carpeta y el compresor de stb_dxt.
 */
#pragma once

/*
 * `out` necesita 16 bytes por cada bloque de 4x4.
 *
 * Con `multiply`, los colores quedan multiplicados por la transparencia (como los espera OpenFL), salvo que ya vengan así.
 *
 * Devuelve 5 si quedó en DXT5, 1 si la imagen no tiene transparencia y quedó en DXT1 (en la primera mitad de `out`), o 0 si no se
 * pudo. `kind` es el de `flux_texture_decode`.
 */
int flux_texture_to_dxt(int kind, const unsigned char *data, int width, int height, int blockX, int blockY, unsigned char *out, bool multiply = false);
