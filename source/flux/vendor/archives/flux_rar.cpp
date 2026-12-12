/*
 * Flux Engine: leer y extraer .rar con unrar (carpeta unrar/, licencia de unRAR: unrar/license.txt).
 * Ver flux_archives.h.
 *
 * Adaptado de native/unrar/ms_rar.cpp de MultiSlice (https://github.com/MultiSliceCrew/MultiSlice,
 * commit 502e63e), de BrenoCooler98 y StefanDeluxe93, licencia Apache 2.0 (ver
 * source/flux/gamebanana/LICENSE-MultiSlice.txt).
 * Cambios: los datos salen en pedazos por un sink en vez de juntar todo el archivo en memoria (así se
 * escriben al disco a medida que salen y se puede cancelar en medio); se puede abrir solo para leer
 * la lista (RAR_OM_LIST); el callback se pone al abrir, así un .rar con los nombres protegidos con
 * contraseña falla ahí mismo; en Linux la ruta pasa por CharToWide para que unrar la devuelva byte
 * por byte aunque tenga tildes; el archivo actual queda en el handle, con a qué apunta si es un enlace.
 */
#include "rar.hpp"
#include "flux_archives.h"

struct FluxRarHandle
{
  HANDLE archive;
  RARHeaderDataEx header;
  std::string name;
  wchar_t linkTarget[1024];
  std::string linkTargetUtf8;
  flux_archive_sink sink;
  void *context;
  bool cancelled;
};

static int CALLBACK fluxRarCallback(UINT message, LPARAM userData, LPARAM p1, LPARAM p2)
{
  FluxRarHandle *handle = (FluxRarHandle *)userData;
  switch (message)
  {
    case UCM_NEEDPASSWORD:
    case UCM_NEEDPASSWORDW:
    case UCM_CHANGEVOLUME:
    case UCM_CHANGEVOLUMEW:
      return -1; // no hay contraseña ni las otras partes de un .rar dividido
    case UCM_LARGEDICT:
      return 0; // diccionarios de más de 4 GB (RAR 7): demasiada memoria
    case UCM_PROCESSDATA:
      if (handle != NULL && handle->sink != NULL && p2 > 0)
      {
        if (handle->sink(handle->context, (const unsigned char *)p1, (double)p2) == 0)
        {
          handle->cancelled = true;
          return -1;
        }
      }
      return 1;
  }
  return 1;
}

extern "C" void *flux_rar_open(const char *path, int extract, int *error)
{
  FluxRarHandle *handle = new FluxRarHandle();
  memset(&handle->header, 0, sizeof(handle->header));
  handle->archive = NULL;
  handle->sink = NULL;
  handle->context = NULL;
  handle->cancelled = false;

  std::wstring widePath;
#ifdef _WIN_ALL
  UtfToWide(path, widePath);
#else
  // unrar vuelve a pasar la ruta a bytes con WideToChar, que deshace exactamente lo que hace CharToWide
  // (en Mac los dos usan UTF-8)
  CharToWide(std::string(path), widePath);
#endif

  RAROpenArchiveDataEx data;
  memset(&data, 0, sizeof(data));
  data.ArcNameW = (wchar_t *)widePath.c_str();
  data.OpenMode = extract != 0 ? RAR_OM_EXTRACT : RAR_OM_LIST;
  data.Callback = fluxRarCallback;
  data.UserData = (LPARAM)handle;
  handle->archive = RAROpenArchiveEx(&data);
  if (handle->archive == NULL || data.OpenResult != ERAR_SUCCESS)
  {
    *error = data.OpenResult == ERAR_SUCCESS ? ERAR_UNKNOWN : (int)data.OpenResult;
    if (handle->archive != NULL)
      RARCloseArchive(handle->archive);
    delete handle;
    return NULL;
  }
  *error = ERAR_SUCCESS;
  return handle;
}

extern "C" int flux_rar_next(void *raw)
{
  FluxRarHandle *handle = (FluxRarHandle *)raw;
  memset(&handle->header, 0, sizeof(handle->header));
  handle->name.clear();
  handle->linkTargetUtf8.clear();
  handle->linkTarget[0] = 0;
  handle->header.RedirName = handle->linkTarget;
  handle->header.RedirNameSize = ASIZE(handle->linkTarget);
  int result = RARReadHeaderEx(handle->archive, &handle->header);
  if (result == ERAR_END_ARCHIVE)
    return FLUX_ARCHIVE_END;
  if (result != ERAR_SUCCESS)
    return result;
  handle->header.FileNameW[ASIZE(handle->header.FileNameW) - 1] = 0;
  WideToUtf(std::wstring(handle->header.FileNameW), handle->name);
  if (handle->header.RedirType != 0)
  {
    handle->linkTarget[ASIZE(handle->linkTarget) - 1] = 0;
    WideToUtf(std::wstring(handle->linkTarget), handle->linkTargetUtf8);
  }
  return FLUX_ARCHIVE_OK;
}

extern "C" int flux_rar_link(void *raw)
{
  return (int)((FluxRarHandle *)raw)->header.RedirType;
}

extern "C" const char *flux_rar_link_target(void *raw)
{
  return ((FluxRarHandle *)raw)->linkTargetUtf8.c_str();
}

extern "C" const char *flux_rar_name(void *raw)
{
  return ((FluxRarHandle *)raw)->name.c_str();
}

extern "C" int flux_rar_is_directory(void *raw)
{
  return (((FluxRarHandle *)raw)->header.Flags & RHDF_DIRECTORY) != 0 ? 1 : 0;
}

extern "C" double flux_rar_size(void *raw)
{
  FluxRarHandle *handle = (FluxRarHandle *)raw;
  return (double)handle->header.UnpSize + (double)handle->header.UnpSizeHigh * 4294967296.0;
}

extern "C" int flux_rar_extract(void *raw, flux_archive_sink sink, void *context)
{
  FluxRarHandle *handle = (FluxRarHandle *)raw;
  handle->sink = sink;
  handle->context = context;
  handle->cancelled = false;
  // RAR_TEST: descomprime y revisa el CRC, pero no escribe nada (los datos salen por UCM_PROCESSDATA)
  int result = RARProcessFileW(handle->archive, RAR_TEST, NULL, NULL);
  handle->sink = NULL;
  handle->context = NULL;
  if (handle->cancelled)
    return FLUX_ARCHIVE_CANCELLED;
  return result == ERAR_SUCCESS ? FLUX_ARCHIVE_OK : result;
}

extern "C" int flux_rar_skip(void *raw)
{
  FluxRarHandle *handle = (FluxRarHandle *)raw;
  handle->sink = NULL;
  int result = RARProcessFileW(handle->archive, RAR_SKIP, NULL, NULL);
  return result == ERAR_SUCCESS ? FLUX_ARCHIVE_OK : result;
}

extern "C" void flux_rar_close(void *raw)
{
  FluxRarHandle *handle = (FluxRarHandle *)raw;
  if (handle == NULL)
    return;
  if (handle->archive != NULL)
    RARCloseArchive(handle->archive);
  delete handle;
}
