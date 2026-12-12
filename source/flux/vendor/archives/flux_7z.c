/*
 * Flux Engine: leer y extraer .7z con el decodificador de 7-Zip (carpeta 7zip/, de Igor Pavlov,
 * dominio público). Ver flux_archives.h.
 *
 * Adaptado de native/sevenzip/ms_7z.c de MultiSlice (https://github.com/MultiSliceCrew/MultiSlice,
 * commit 502e63e), de BrenoCooler98 y StefanDeluxe93, licencia Apache 2.0 (ver
 * source/flux/gamebanana/LICENSE-MultiSlice.txt).
 * Cambios: los datos salen en pedazos por un sink; mientras se descomprime un bloque, el sink recibe
 * cuánto se leyó del .7z (para el avance y para poder cancelar en medio); se elige el archivo por
 * número y queda en el handle; se sabe si es un enlace simbólico; sin límite de tamaño de bloque (Flux instala mods solo en PC); si una
 * extracción falla o se cancela, el bloque se vuelve a descomprimir la próxima vez.
 */
#include "Precomp.h"

#include <stdlib.h>
#include <string.h>

#include "7z.h"
#include "7zAlloc.h"
#include "7zCrc.h"
#include "7zFile.h"

#include "flux_archives.h"

#ifdef _WIN32
#include <windows.h>
#endif

/* lo que se lee del .7z de una vez */
#define FLUX7Z_INPUT_BUFFER ((size_t)1 << 18)
/* los pedazos que se le pasan al sink */
#define FLUX7Z_PIECE ((size_t)1 << 22)
#define FLUX7Z_NONE ((UInt32)0xFFFFFFFF)

static const ISzAlloc flux7zAlloc = { SzAlloc, SzFree };
static int flux7zCrcReady = 0;

/* Lee del .7z contando lo leído; si hay un sink, se lo pasa (y si el sink dice que no, corta). */
typedef struct
{
  ISeekInStream vt;
  ISeekInStreamPtr inner;
  UInt64 read;
  flux_archive_sink sink;
  void *context;
  int cancelled;
} Flux7zCounter;

typedef struct
{
  CFileInStream archiveStream;
  Flux7zCounter counter;
  CLookToRead2 lookStream;
  CSzArEx db;
  int fileOpen;
  UInt32 current;
  UInt32 blockIndex;
  Byte *outBuffer;
  size_t outBufferSize;
  UInt16 *name16;
  size_t name16Capacity;
  char *name;
  size_t nameCapacity;
} Flux7zHandle;

static SRes Flux7zCounter_Read(ISeekInStreamPtr pp, void *buf, size_t *size)
{
  Z7_CONTAINER_FROM_VTBL_TO_DECL_VAR_pp_vt_p(Flux7zCounter)
  SRes res = ISeekInStream_Read(p->inner, buf, size);
  if (res == SZ_OK && p->sink != NULL)
  {
    p->read += *size;
    if (p->sink(p->context, NULL, (double)p->read) == 0)
    {
      p->cancelled = 1;
      return SZ_ERROR_PROGRESS;
    }
  }
  return res;
}

static SRes Flux7zCounter_Seek(ISeekInStreamPtr pp, Int64 *pos, ESzSeek origin)
{
  Z7_CONTAINER_FROM_VTBL_TO_DECL_VAR_pp_vt_p(Flux7zCounter)
  return ISeekInStream_Seek(p->inner, pos, origin);
}

/* UTF-16 (como guarda los nombres el .7z) a UTF-8; `dest` tiene que tener lugar para 3 bytes por letra. */
static void flux7zUtf8(const UInt16 *src, char *dest)
{
  size_t out = 0;
  size_t i = 0;
  while (src[i] != 0)
  {
    UInt32 code = src[i++];
    if (code >= 0xD800 && code <= 0xDBFF && src[i] >= 0xDC00 && src[i] <= 0xDFFF)
    {
      code = 0x10000 + ((code - 0xD800) << 10) + (src[i] - 0xDC00);
      i++;
    }
    if (code < 0x80)
      dest[out++] = (char)code;
    else if (code < 0x800)
    {
      dest[out++] = (char)(0xC0 | (code >> 6));
      dest[out++] = (char)(0x80 | (code & 0x3F));
    }
    else if (code < 0x10000)
    {
      dest[out++] = (char)(0xE0 | (code >> 12));
      dest[out++] = (char)(0x80 | ((code >> 6) & 0x3F));
      dest[out++] = (char)(0x80 | (code & 0x3F));
    }
    else
    {
      dest[out++] = (char)(0xF0 | (code >> 18));
      dest[out++] = (char)(0x80 | ((code >> 12) & 0x3F));
      dest[out++] = (char)(0x80 | ((code >> 6) & 0x3F));
      dest[out++] = (char)(0x80 | (code & 0x3F));
    }
  }
  dest[out] = 0;
}

static WRes flux7zOpenFile(CSzFile *file, const char *path)
{
#ifdef _WIN32
  WRes result;
  WCHAR *wide;
  int length = MultiByteToWideChar(CP_UTF8, 0, path, -1, NULL, 0);
  if (length <= 0)
    return InFile_Open(file, path);
  wide = (WCHAR *)malloc((size_t)length * sizeof(WCHAR));
  if (wide == NULL)
    return 1;
  MultiByteToWideChar(CP_UTF8, 0, path, -1, wide, length);
  result = InFile_OpenW(file, wide);
  free(wide);
  return result;
#else
  return InFile_Open(file, path);
#endif
}

void flux_7z_close(void *raw)
{
  Flux7zHandle *handle = (Flux7zHandle *)raw;
  if (handle == NULL)
    return;
  ISzAlloc_Free(&flux7zAlloc, handle->outBuffer);
  SzArEx_Free(&handle->db, &flux7zAlloc);
  ISzAlloc_Free(&flux7zAlloc, handle->lookStream.buf);
  if (handle->fileOpen)
    File_Close(&handle->archiveStream.file);
  free(handle->name16);
  free(handle->name);
  free(handle);
}

void *flux_7z_open(const char *path, int *error)
{
  Flux7zHandle *handle;
  SRes res;

  handle = (Flux7zHandle *)calloc(1, sizeof(Flux7zHandle));
  if (handle == NULL)
  {
    *error = SZ_ERROR_MEM;
    return NULL;
  }
  if (!flux7zCrcReady)
  {
    CrcGenerateTable();
    flux7zCrcReady = 1;
  }
  SzArEx_Init(&handle->db);
  handle->current = FLUX7Z_NONE;
  handle->blockIndex = FLUX7Z_NONE;

  if (flux7zOpenFile(&handle->archiveStream.file, path) != 0)
  {
    flux_7z_close(handle);
    *error = FLUX_ARCHIVE_OPEN_FAILED;
    return NULL;
  }
  handle->fileOpen = 1;
  FileInStream_CreateVTable(&handle->archiveStream);
  handle->archiveStream.wres = 0;

  handle->counter.vt.Read = Flux7zCounter_Read;
  handle->counter.vt.Seek = Flux7zCounter_Seek;
  handle->counter.inner = &handle->archiveStream.vt;

  LookToRead2_CreateVTable(&handle->lookStream, False);
  handle->lookStream.buf = (Byte *)ISzAlloc_Alloc(&flux7zAlloc, FLUX7Z_INPUT_BUFFER);
  if (handle->lookStream.buf == NULL)
  {
    flux_7z_close(handle);
    *error = SZ_ERROR_MEM;
    return NULL;
  }
  handle->lookStream.bufSize = FLUX7Z_INPUT_BUFFER;
  handle->lookStream.realStream = &handle->counter.vt;
  LookToRead2_INIT(&handle->lookStream)

  res = SzArEx_Open(&handle->db, &handle->lookStream.vt, &flux7zAlloc, &flux7zAlloc);
  if (res != SZ_OK)
  {
    flux_7z_close(handle);
    *error = res;
    return NULL;
  }
  *error = SZ_OK;
  return handle;
}

int flux_7z_count(void *raw)
{
  return (int)((Flux7zHandle *)raw)->db.NumFiles;
}

int flux_7z_entry(void *raw, int index)
{
  Flux7zHandle *handle = (Flux7zHandle *)raw;
  size_t length;
  if (index < 0 || (UInt32)index >= handle->db.NumFiles)
    return SZ_ERROR_PARAM;
  handle->current = (UInt32)index;

  /* el largo incluye el 0 del final */
  length = SzArEx_GetFileNameUtf16(&handle->db, handle->current, NULL);
  if (length == 0)
    length = 1;
  if (handle->name16 == NULL || length > handle->name16Capacity)
  {
    free(handle->name16);
    free(handle->name);
    handle->name16 = (UInt16 *)malloc(length * sizeof(UInt16));
    handle->name = (char *)malloc(length * 3 + 1);
    if (handle->name16 == NULL || handle->name == NULL)
    {
      free(handle->name16);
      free(handle->name);
      handle->name16 = NULL;
      handle->name = NULL;
      handle->name16Capacity = 0;
      handle->nameCapacity = 0;
      return SZ_ERROR_MEM;
    }
    handle->name16Capacity = length;
    handle->nameCapacity = length * 3 + 1;
  }
  handle->name16[0] = 0;
  SzArEx_GetFileNameUtf16(&handle->db, handle->current, handle->name16);
  handle->name16[length - 1] = 0;
  flux7zUtf8(handle->name16, handle->name);
  return SZ_OK;
}

const char *flux_7z_name(void *raw)
{
  Flux7zHandle *handle = (Flux7zHandle *)raw;
  return handle->name == NULL ? "" : handle->name;
}

int flux_7z_is_directory(void *raw)
{
  Flux7zHandle *handle = (Flux7zHandle *)raw;
  if (handle->current == FLUX7Z_NONE)
    return 0;
  return SzArEx_IsDir(&handle->db, handle->current) ? 1 : 0;
}

double flux_7z_size(void *raw)
{
  Flux7zHandle *handle = (Flux7zHandle *)raw;
  if (handle->current == FLUX7Z_NONE || SzArEx_IsDir(&handle->db, handle->current))
    return 0;
  return (double)SzArEx_GetFileSize(&handle->db, handle->current);
}

int flux_7z_is_link(void *raw)
{
  Flux7zHandle *handle = (Flux7zHandle *)raw;
  UInt32 attrib;
  if (handle->current == FLUX7Z_NONE || !SzBitWithVals_Check(&handle->db.Attribs, handle->current))
    return 0;
  attrib = handle->db.Attribs.Vals[handle->current];
  /* con FILE_ATTRIBUTE_UNIX_EXTENSION (0x8000), los 16 bits de arriba son el modo de Unix: S_IFLNK */
  return ((attrib & 0x8000) != 0 && ((attrib >> 16) & 0xF000) == 0xA000) ? 1 : 0;
}

int flux_7z_extract(void *raw, flux_archive_sink sink, void *context)
{
  Flux7zHandle *handle = (Flux7zHandle *)raw;
  size_t offset = 0;
  size_t processed = 0;
  size_t left;
  const Byte *data;
  SRes res;

  if (handle->current == FLUX7Z_NONE)
    return SZ_ERROR_PARAM;
  if (SzArEx_IsDir(&handle->db, handle->current))
    return FLUX_ARCHIVE_OK;

  handle->counter.sink = sink;
  handle->counter.context = context;
  handle->counter.cancelled = 0;
  res = SzArEx_Extract(&handle->db, &handle->lookStream.vt, handle->current, &handle->blockIndex, &handle->outBuffer,
      &handle->outBufferSize, &offset, &processed, &flux7zAlloc, &flux7zAlloc);
  handle->counter.sink = NULL;
  handle->counter.context = NULL;
  if (handle->counter.cancelled || res != SZ_OK)
  {
    /* lo que quedó a medias no sirve: el bloque se vuelve a descomprimir si se pide otra vez */
    handle->blockIndex = FLUX7Z_NONE;
    return handle->counter.cancelled ? FLUX_ARCHIVE_CANCELLED : res;
  }

  data = handle->outBuffer == NULL ? NULL : handle->outBuffer + offset;
  left = data == NULL ? 0 : processed;
  while (left > 0)
  {
    size_t piece = left < FLUX7Z_PIECE ? left : FLUX7Z_PIECE;
    if (sink(context, data, (double)piece) == 0)
      return FLUX_ARCHIVE_CANCELLED;
    data += piece;
    left -= piece;
  }
  return FLUX_ARCHIVE_OK;
}
