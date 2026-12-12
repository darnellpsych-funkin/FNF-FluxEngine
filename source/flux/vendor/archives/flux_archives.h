/*
 * Flux Engine: leer y extraer .rar (con unrar, carpeta unrar/) y .7z (con el decodificador de 7-Zip,
 * carpeta 7zip/) para instalar los mods de GameBanana. Lo usa flux.gamebanana.GameBananaNative: el
 * código de hxcpp solo ve este header.
 *
 * Basado en ms_rar.cpp y ms_7z.c de MultiSlice (https://github.com/MultiSliceCrew/MultiSlice,
 * commit 502e63e), de BrenoCooler98 y StefanDeluxe93, licencia Apache 2.0 (ver
 * source/flux/gamebanana/LICENSE-MultiSlice.txt). Los cambios están en flux_rar.cpp y flux_7z.c.
 *
 * Los nombres y las rutas van en UTF-8. Ninguna de estas funciones escribe en el disco: los datos
 * de cada archivo salen en pedazos por el sink y Flux los escribe donde quiere.
 */
#ifndef FLUX_ARCHIVES_H
#define FLUX_ARCHIVES_H

#ifdef __cplusplus
extern "C" {
#endif

#define FLUX_ARCHIVE_OK 0
/** No hay más archivos adentro. */
#define FLUX_ARCHIVE_END (-2)
/** El sink devolvió 0. */
#define FLUX_ARCHIVE_CANCELLED (-3)
/** No se pudo abrir el archivo comprimido (.7z; en .rar es ERAR_EOPEN). */
#define FLUX_ARCHIVE_OPEN_FAILED 200

/**
 * Recibe lo que sale de un archivo comprimido. Si `data` no es NULL, es un pedazo del archivo que se
 * está extrayendo y `size` su largo; si es NULL, `size` es cuánto se leyó hasta ahora del archivo
 * comprimido (el .7z, mientras se descomprime un bloque), para mostrar el avance.
 * Devuelve 1 para seguir o 0 para cancelar.
 */
typedef int (*flux_archive_sink)(void *context, const unsigned char *data, double size);

/* ---------- .rar (los errores son los ERAR_ de unrar/dll.hpp) ---------- */

/** Abre un .rar: con `extract` en 0 solo para leer la lista de archivos (más rápido). NULL si falla. */
void *flux_rar_open(const char *path, int extract, int *error);
/** Pasa al siguiente archivo: FLUX_ARCHIVE_OK, FLUX_ARCHIVE_END o un error. */
int flux_rar_next(void *handle);
/** El archivo actual (el último de flux_rar_next). */
const char *flux_rar_name(void *handle);
int flux_rar_is_directory(void *handle);
double flux_rar_size(void *handle);
/**
 * Si el archivo actual es un enlace: 0 no; 1, 2 o 3 un enlace simbólico (de Unix o de Windows) o una
 * unión; 4 un enlace duro y 5 una referencia a otro archivo igual ("guardar archivos idénticos como
 * referencias" de WinRAR). Con RAR_TEST, unrar no da datos de los enlaces: el 4 y el 5 son copias de
 * flux_rar_link_target (la ruta adentro del .rar).
 */
int flux_rar_link(void *handle);
const char *flux_rar_link_target(void *handle);
/** Extrae el archivo actual por el sink (revisa el CRC). Después de cada flux_rar_next hay que llamar a esta o a flux_rar_skip. */
int flux_rar_extract(void *handle, flux_archive_sink sink, void *context);
int flux_rar_skip(void *handle);
void flux_rar_close(void *handle);

/* ---------- .7z (los errores son los SZ_ERROR_ de 7zip/7zTypes.h) ---------- */

/** Abre un .7z y lee su lista de archivos. NULL si falla. */
void *flux_7z_open(const char *path, int *error);
int flux_7z_count(void *handle);
/** Elige el archivo `index` (de 0 a flux_7z_count - 1). */
int flux_7z_entry(void *handle, int index);
const char *flux_7z_name(void *handle);
int flux_7z_is_directory(void *handle);
double flux_7z_size(void *handle);
/** Si el archivo actual es un enlace simbólico de Unix (sus datos son la ruta a la que apunta). */
int flux_7z_is_link(void *handle);
/**
 * Extrae el archivo actual por el sink (revisa el CRC). Si está en un bloque que todavía no se
 * descomprimió, primero lo descomprime (y mientras tanto llama al sink con `data` en NULL).
 * Conviene ir en orden: los archivos de un mismo bloque salen de lo ya descomprimido.
 */
int flux_7z_extract(void *handle, flux_archive_sink sink, void *context);
void flux_7z_close(void *handle);

#ifdef __cplusplus
}
#endif

#endif
