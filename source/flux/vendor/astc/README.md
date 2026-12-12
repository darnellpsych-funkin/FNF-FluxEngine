# Texturas .astc

Esta carpeta se compila dentro del juego cuando está `FLUX_ASTC` (en `Project.xml`), para leer las imágenes `.astc` de los mods hechos para celular. Lo incluye `flux.graphics.FluxAstcNative` (ver `astc.xml`). Si alguna vez no compila, comenta `FLUX_ASTC` y Flux vuelve a leer solo `.png`.

| Archivo | Qué es | De dónde | Licencia |
|---|---|---|---|
| `android_astc_decomp.cpp` | El decodificador de bloques ASTC | `encoder/3rdparty/android_astc_decomp.cpp` de [basis_universal](https://github.com/BinomialLLC/basis_universal) (Binomial LLC, commit c9891ef, 17 de noviembre de 2026), sin cambios. Es el decodificador de ASTC de dEQP (Android Open Source Project) con cambios de Rich Geldreich | Apache 2.0 (`LICENSE` y `NOTICE`, los de basis_universal) |
| `flux_astc.h`, `flux_astc.cpp` | Lo que usa Flux: lee la cabecera del `.astc`, revisa el tamaño y decodifica los bloques (en varios hilos si la textura es grande) | Adaptado de `native/astc/ms_astc.cpp` de [MultiSlice](https://github.com/MultiSliceCrew/MultiSlice) (commit 30f0decb1), de BrenoCooler98 y StefanDeluxe93 | Apache 2.0 (ver `source/flux/gamebanana/LICENSE-MultiSlice.txt`) |
| `astc.xml` | Cómo se compila | Flux | Apache 2.0 |

MultiSlice trae el mismo `android_astc_decomp.cpp`. Antes de copiarlo se lo comparó con el del repo oficial de basis_universal: son iguales.

Lo que se puede leer: `.astc` 2D de LDR (los normales), con los tamaños de bloque de ASTC 2D (de 4x4 a 12x12), de hasta 16384x16384. No sirven los ASTC HDR ni las texturas 3D: para esos sale en la consola por qué no se pudo leer. Un bloque dañado queda transparente y se avisa cuántos hubo.

Cómo lo usa Flux:

- El decodificador corre en una zona libre del GC de hxcpp, así el resto del juego no se congela si se decodifica en un hilo de la pantalla de carga.
- Se compila con `NDEBUG`, así un `.astc` dañado no puede cortar el juego con un `assert`.
