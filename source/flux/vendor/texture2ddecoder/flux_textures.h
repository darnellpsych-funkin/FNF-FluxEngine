#ifndef FLUX_TEXTURES_H
#define FLUX_TEXTURES_H

/*
 * Flux Slice: abre una textura comprimida (el puente entre flux.textures.FluxTextureDecoder y texture2ddecoder).
 * `kind` es el número de FluxTextureDecoder.kindOf. Deja en `out` los píxeles en rojo, verde, azul y transparencia.
 */
bool flux_texture_decode(int kind, const unsigned char *data, int width, int height, int blockX, int blockY, unsigned char *out);

#endif
