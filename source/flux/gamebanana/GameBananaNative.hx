package flux.gamebanana;

/*
 * Flux Engine: leer y extraer .rar y .7z con unrar y 7-Zip, compilados dentro del juego
 * (source/flux/vendor/archives). Lo usa GameBananaArchive para instalar mods.
 * Basado en RarNative.hx y SevenZipNative.hx de MultiSlice (https://github.com/MultiSliceCrew/MultiSlice,
 * commit 502e63e), de BrenoCooler98 y StefanDeluxe93, licencia Apache 2.0 (ver LICENSE-MultiSlice.txt
 * en esta carpeta).
 * Cambios: la lista y la extracción se recorren desde Haxe, y cada archivo sale en pedazos (se escribe
 * al disco a medida que sale, en vez de pasar el archivo entero); unrar y 7-Zip corren en una zona
 * libre del GC de hxcpp, porque si no, el juego se congela mientras se descomprime en el hilo del
 * instalador; los enlaces simbólicos no se extraen y los enlaces duros y las referencias de WinRAR
 * ("guardar archivos idénticos como referencias") se avisan para copiarlos (con RAR_TEST unrar no da
 * sus datos); los mensajes de error están en español.
 */

#if (cpp && FLUX_RAR_7Z)
import haxe.io.BytesData;

typedef GameBananaArchiveFile =
{
	name:String,
	size:Float
}

@:build(flux.gamebanana.GameBananaNativeBuild.inject())
@:cppFileCode('
#include "flux_archives.h"
#include <string>

struct FluxHaxeSink
{
	::Dynamic *onChunk;
	bool failed;
};

// unrar y 7-Zip llaman a esto desde la zona libre del GC: sale de la zona para llamar a Haxe y
// vuelve a entrar. Un error de Haxe no puede pasar por el código de C, así que se ataja acá.
static int fluxHaxeSink(void *raw, const unsigned char *data, double size)
{
	FluxHaxeSink *sink = (FluxHaxeSink *)raw;
	int keep = 1;
	hx::ExitGCFreeZone();
	try
	{
		if (data == NULL)
		{
			keep = (bool)(*sink->onChunk)(null(), size) ? 1 : 0;
		}
		else
		{
			int length = (int)size;
			::Array< unsigned char > bytes = ::Array_obj< unsigned char >::__new(length, length);
			if (length > 0)
				memcpy(bytes->GetBase(), data, (size_t)length);
			keep = (bool)(*sink->onChunk)(bytes, size) ? 1 : 0;
		}
	}
	catch (...)
	{
		sink->failed = true;
		keep = 0;
	}
	hx::EnterGCFreeZone();
	return keep;
}

static void *fluxHaxeOpen(bool rar, ::String path, bool extract, ::Array< int > error)
{
	std::string utf8(path.utf8_str());
	int code = 0;
	void *handle;
	hx::EnterGCFreeZone();
	handle = rar ? flux_rar_open(utf8.c_str(), extract ? 1 : 0, &code) : flux_7z_open(utf8.c_str(), &code);
	hx::ExitGCFreeZone();
	error[0] = code;
	return handle;
}

// el siguiente archivo del .rar (skip = false) o pasar de largo el actual (skip = true)
static int fluxHaxeRarStep(void *handle, bool skip)
{
	int result;
	hx::EnterGCFreeZone();
	result = skip ? flux_rar_skip(handle) : flux_rar_next(handle);
	hx::ExitGCFreeZone();
	return result;
}

static int fluxHaxeExtract(bool rar, void *handle, ::Dynamic onChunk, ::Array< bool > failed)
{
	FluxHaxeSink sink;
	int result;
	sink.onChunk = &onChunk;
	sink.failed = false;
	hx::EnterGCFreeZone();
	result = rar ? flux_rar_extract(handle, fluxHaxeSink, &sink) : flux_7z_extract(handle, fluxHaxeSink, &sink);
	hx::ExitGCFreeZone();
	failed[0] = sink.failed;
	return result;
}
')
class GameBananaNative
{
	static inline var END:Int = -2; // FLUX_ARCHIVE_END
	static inline var CANCELLED:Int = -3; // FLUX_ARCHIVE_CANCELLED

	/** Los archivos (sin las carpetas ni los enlaces simbólicos) de un .rar o un .7z. */
	public static function list(path:String, rar:Bool):Array<GameBananaArchiveFile>
	{
		final files:Array<GameBananaArchiveFile> = [];
		walk(path, rar, false, (name, size) ->
		{
			files.push({name: name, size: size});
			return false;
		}, null, null, null);
		return files;
	}

	/**
	 * Extrae un .rar o un .7z: para cada archivo, `begin(nombre, tamaño)` dice si se extrae; si dice que
	 * sí, sus datos llegan en pedazos a `chunk(datos, largo)` y al final se llama a `end()`. En un .7z,
	 * mientras se descomprime un bloque, `chunk` también recibe `datos` en null y cuánto se leyó del .7z.
	 * `chunk` no puede tirar errores (lo llama unrar o 7-Zip): devuelve false para cortar, y entonces
	 * `extract` tira "cancelado". `begin` sí puede tirarlos.
	 * Los enlaces duros y las referencias de un .rar no tienen datos: van a `copy(nombre, original)`.
	 */
	public static function extract(path:String, rar:Bool, begin:(name:String, size:Float) -> Bool, chunk:(data:Null<BytesData>, size:Float) -> Bool,
			end:Void->Void, copy:(name:String, original:String) -> Void):Void
		walk(path, rar, true, begin, chunk, end, copy);

	static function walk(path:String, rar:Bool, extracting:Bool, begin:(name:String, size:Float) -> Bool, chunk:Null<(data:Null<BytesData>,
			size:Float) -> Bool>, end:Null<Void->Void>, copy:Null<(name:String, original:String) -> Void>):Void
	{
		final error:Array<Int> = [0];
		final handle:cpp.RawPointer<cpp.Void> = untyped __cpp__('fluxHaxeOpen({0}, {1}, {2}, {3})', rar, path, extracting, error);
		if (error[0] != 0)
			throw describe(rar, error[0]);
		final failed:Array<Bool> = [false];
		try
		{
			final count:Int = rar ? 0 : untyped __cpp__('flux_7z_count({0})', handle);
			var index:Int = 0;
			while (true)
			{
				var status:Int = 0;
				if (rar)
					status = untyped __cpp__('fluxHaxeRarStep({0}, false)', handle);
				else if (index < count)
				{
					status = untyped __cpp__('flux_7z_entry({0}, {1})', handle, index);
					index++;
				}
				else
					status = END;
				if (status == END)
					break;
				if (status != 0)
					throw describe(rar, status);

				final isDirectory:Bool = rar ? untyped __cpp__('flux_rar_is_directory({0}) != 0', handle) : untyped __cpp__('flux_7z_is_directory({0}) != 0',
					handle);
				// 0: un archivo; 1, 2 o 3: un enlace simbólico o una unión (no se extrae); 4 o 5: copia de otro
				final link:Int = rar ? untyped __cpp__('flux_rar_link({0})', handle) : untyped __cpp__('flux_7z_is_link({0})', handle);
				var wanted:Bool = false;
				if (!isDirectory && (link == 0 || link >= 4))
				{
					final name:String = rar ? untyped __cpp__('::String::create(flux_rar_name({0}))', handle) : untyped __cpp__('::String::create(flux_7z_name({0}))',
						handle);
					final size:Float = rar ? untyped __cpp__('flux_rar_size({0})', handle) : untyped __cpp__('flux_7z_size({0})', handle);
					if (link >= 4 && extracting)
					{
						if (copy != null)
							copy(name, untyped __cpp__('::String::create(flux_rar_link_target({0}))', handle));
					}
					else
						wanted = begin(name, size);
				}
				if (!wanted || !extracting || chunk == null)
				{
					// en un .rar hay que pasar de largo cada archivo para llegar al siguiente
					if (rar)
					{
						final skipped:Int = untyped __cpp__('fluxHaxeRarStep({0}, true)', handle);
						if (skipped != 0)
							throw describe(true, skipped);
					}
					continue;
				}

				final result:Int = untyped __cpp__('fluxHaxeExtract({0}, {1}, {2}, {3})', rar, handle, chunk, failed);
				if (failed[0])
					throw 'Error al escribir un archivo del ' + (rar ? '.rar' : '.7z') + '.';
				if (result == CANCELLED)
					throw 'cancelado';
				if (result != 0)
					throw describe(rar, result);
				if (end != null)
					end();
			}
		}
		catch (e:Dynamic)
		{
			close(rar, handle);
			throw e;
		}
		close(rar, handle);
	}

	static function close(rar:Bool, handle:cpp.RawPointer<cpp.Void>):Void
	{
		if (rar)
			untyped __cpp__('flux_rar_close({0})', handle);
		else
			untyped __cpp__('flux_7z_close({0})', handle);
	}

	/** Lo que quiere decir un error de unrar (ERAR_ de unrar/dll.hpp) o de 7-Zip (SZ_ERROR_ de 7zip/7zTypes.h). */
	public static function describe(rar:Bool, code:Int):String
	{
		if (rar)
		{
			return switch (code)
			{
				case 11: 'No hay memoria suficiente para abrir el .rar.';
				case 12: 'El .rar está dañado: un archivo no pasó la revisión (CRC).';
				case 13: 'El .rar está dañado.';
				case 14: 'El archivo no es un .rar que se pueda leer.';
				case 15: 'No se pudo abrir el .rar (si está dividido en partes, no se puede instalar acá).';
				case 18: 'No se pudo leer el .rar.';
				case 22 | 24: 'El .rar tiene contraseña: no se puede instalar acá.';
				case 25: 'El .rar necesita demasiada memoria (usa un diccionario de más de 4 GB).';
				default: 'unrar dio el error $code.';
			}
		}
		return switch (code)
		{
			case 1: 'El .7z está dañado.';
			case 2: 'No hay memoria suficiente para descomprimir el .7z.';
			case 3: 'El .7z está dañado: un archivo no pasó la revisión (CRC).';
			case 4: 'El .7z usa una compresión que SKEngine no lee, o tiene contraseña (sirven LZMA, LZMA2, PPMd y sus filtros).';
			case 6 | 8: 'El .7z está incompleto o no se pudo leer.';
			case 16 | 17: 'El archivo no es un .7z que se pueda leer.';
			case 200: 'No se pudo abrir el .7z.';
			default: '7-Zip dio el error $code.';
		}
	}
}
#end
