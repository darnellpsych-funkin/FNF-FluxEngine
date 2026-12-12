# .rar y .7z para el navegador de GameBanana

Esta carpeta se compila dentro del juego cuando está `FLUX_RAR_7Z` (en `Project.xml`), para instalar desde el juego mods que vienen en `.rar` o `.7z`. Lo incluye `flux.gamebanana.GameBananaNative` (ver `archives.xml`). Si alguna vez no compila, comenta `FLUX_RAR_7Z` y quedan solo los `.zip`.

| Carpeta o archivo | Qué es | De dónde | Licencia |
|---|---|---|---|
| `unrar/` | unrar 7.13, de Alexander Roshal | El código de unrar de RARLAB (unrarsrc 7.13), sin cambios | La de unRAR (`unrar/license.txt`): se puede usar para leer archivos RAR, no para hacer un compresor de RAR |
| `7zip/` | El decodificador de `.7z` de 7-Zip 26.06, de Igor Pavlov | La carpeta `C/` de [7-Zip 26.06](https://github.com/ip7z/7zip/tree/26.06/C), sin cambios (solo los archivos que hacen falta para leer `.7z`) | Dominio público |
| `flux_archives.h`, `flux_rar.cpp`, `flux_7z.c` | Lo que usa Flux | Adaptado de `native/unrar/ms_rar.cpp` y `native/sevenzip/ms_7z.c` de [MultiSlice](https://github.com/MultiSliceCrew/MultiSlice) (commit 502e63e), de BrenoCooler98 y StefanDeluxe93 | Apache 2.0 (ver `source/flux/gamebanana/LICENSE-MultiSlice.txt`) |
| `archives.xml` | Cómo se compila todo (con las opciones de `unrar/makefile`, `unrar/UnRARDll.vcxproj` y del makefile del decodificador de 7-Zip) | Flux | Apache 2.0 |

El código de unrar es el de RARLAB tal cual; como no se llega a rarlab.com desde donde se armó, se tomó de la copia de [aawc/unrar](https://github.com/aawc/unrar) (versión v7.13.0). Antes se comparó esa copia con otra independiente de la misma versión de unrar (la 7.01 que trae el crate `unrar_sys` 0.5.8): son iguales salvo los parches propios del crate.

Lo que se puede instalar:

- `.rar` de RAR 4 y RAR 5, sólidos o no. Sin contraseña, y no los divididos en partes (`.part1.rar`...).
- `.7z` con LZMA, LZMA2 o PPMd, con o sin sus filtros (BCJ, BCJ2, ARM, ARM64, RISC-V, Delta...): lo que usa 7-Zip normalmente. No sirven los `.7z` con Deflate, BZip2 o Zstandard, ni los que tienen contraseña.

Cómo lo usa Flux:

- unrar y 7-Zip nunca escriben en el disco: cada archivo sale en pedazos y Flux lo escribe donde dice el instalador, revisando que ningún nombre se salga de la carpeta del mod.
- Los enlaces simbólicos no se extraen. Los enlaces duros y las referencias de WinRAR ("guardar archivos idénticos como referencias") se copian del original.
- unrar y 7-Zip corren en una zona libre del GC de hxcpp, así el juego no se congela mientras descomprimen en el hilo del instalador.
