# texture2ddecoder

El lector de texturas comprimidas de [K0lb3/texture2ddecoder](https://github.com/K0lb3/texture2ddecoder) 1.0.6 (licencia MIT,
ver `LICENSE`), sin cambios. Flux lo usa para las texturas comprimidas que la tarjeta de video no lee, como los `.astc` de los
teléfonos en una PC: `flux.textures.FluxTextureDecoder` en basegame Flux Slice, y `flux.graphics.FluxDXT` en Flux Engine y Flux Slice.

De dónde sale cada parte (todas MIT):

- `astc.cpp` y `etc.cpp`: [Ishotihadus/mikunyan](https://github.com/Ishotihadus/mikunyan)
- `bcn.cpp`: [Perfare/AssetStudio](https://github.com/Perfare/AssetStudio)
- `fp16`: [Maratyszcza/FP16](https://github.com/Maratyszcza/FP16)

De Flux:

- `flux_textures.cpp` y `flux_textures.h`: el puente con el juego y los formatos BC1, BC2 y BC3. También revisa los bloques de los
  `.astc`: el lector confía en lo que dice el archivo, y con uno dañado se saldría de la memoria. Los que están mal armados quedan
  transparentes.
- `flux_dxt.cpp` y `flux_dxt.h`: pasan una textura a DXT con `../stb_dxt`.
- `textures.xml`: cómo se compila.
