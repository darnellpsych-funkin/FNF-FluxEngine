package flux.graphics;

import haxe.io.Bytes;

/*
 * Flux Engine: el decodificador de las texturas .astc, compilado dentro del juego
 * (source/flux/vendor/astc). Lo usa FluxAstc, que las carga como un .png.
 * Basado en AstcDecoder.hx de MultiSlice (https://github.com/MultiSliceCrew/MultiSlice, commit 30f0decb1),
 * de BrenoCooler98 y StefanDeluxe93, licencia Apache 2.0 (ver source/flux/gamebanana/LICENSE-MultiSlice.txt).
 * Cambios: el decodificador corre en una zona libre del GC de hxcpp (así no congela al resto del juego
 * si se decodifica en el hilo de la pantalla de carga), dice por qué no se pudo leer un archivo y
 * cuántos bloques salieron mal, y no usa lime (lo que arma la imagen está en FluxAstc).
 */

/** Un .astc decodificado: RGBA de 8 bits sin premultiplicar. */
typedef FluxAstcPixels =
{
	var width:Int;
	var height:Int;
	var pixels:Bytes;

	/** Los bloques que no se pudieron leer (quedan transparentes). */
	var failedBlocks:Int;
}

#if (cpp && FLUX_ASTC)
@:build(flux.graphics.FluxAstcBuild.inject())
@:cppFileCode('
#include "flux_astc.h"

static ::Array< int > fluxAstcInfo(::Array< unsigned char > data, int length)
{
	int width = 0, height = 0, blockWidth = 0, blockHeight = 0;
	int status = flux_astc_info((const unsigned char *)data->getBase(), length, &width, &height, &blockWidth, &blockHeight);
	::Array< int > result = ::Array_obj< int >::__new(5, 5);
	result[0] = status;
	result[1] = width;
	result[2] = height;
	result[3] = blockWidth;
	result[4] = blockHeight;
	return result;
}

// El decodificador no toca objetos de Haxe: lee y escribe los bytes de los dos arrays, que la
// función de Haxe que llama sigue teniendo (así no se liberan ni se mueven mientras tanto).
static int fluxAstcDecode(::Array< unsigned char > data, int length, ::Array< unsigned char > out, ::Array< int > failed)
{
	const unsigned char *file = (const unsigned char *)data->getBase();
	unsigned char *pixels = (unsigned char *)out->getBase();
	int bad = 0;
	hx::EnterGCFreeZone();
	int status = flux_astc_decode(file, length, pixels, &bad);
	hx::ExitGCFreeZone();
	failed[0] = bad;
	return status;
}
')
#end
class FluxAstcNative
{
	public static inline final OK:Int = 0;
	public static inline final TOO_SHORT:Int = 1;
	public static inline final NOT_ASTC:Int = 2;
	public static inline final BAD_BLOCK:Int = 3;
	public static inline final BAD_SIZE:Int = 4;
	public static inline final TRUNCATED:Int = 5;
	public static inline final UNREADABLE:Int = 6;

	/** Si esta versión de Flux puede leer .astc (en C++ con FLUX_ASTC). */
	public static inline final SUPPORTED:Bool = #if (cpp && FLUX_ASTC) true #else false #end;

	/** Si los bytes empiezan con la firma de los .astc. */
	public static function isAstc(bytes:Null<Bytes>):Bool
		return bytes != null && bytes.length >= 16 && bytes.get(0) == 0x13 && bytes.get(1) == 0xAB && bytes.get(2) == 0xA1 && bytes.get(3) == 0x5C;

	/**
	 * Decodifica un .astc (2D, LDR). `status` queda con OK o con el problema (ver `describe`); sin
	 * soporte de ASTC devuelve null.
	 */
	public static function decode(bytes:Null<Bytes>, ?status:Array<Int>):Null<FluxAstcPixels>
	{
		inline function fail(code:Int):Null<FluxAstcPixels>
		{
			if (status != null)
				status[0] = code;
			return null;
		}
		#if (cpp && FLUX_ASTC)
		if (bytes == null)
			return fail(TOO_SHORT);
		final info:Array<Int> = untyped __cpp__('fluxAstcInfo({0}, {1})', bytes.getData(), bytes.length);
		if (info[0] != OK)
			return fail(info[0]);
		final width:Int = info[1];
		final height:Int = info[2];
		final pixels:Bytes = Bytes.alloc(width * height * 4);
		final failed:Array<Int> = [0];
		final code:Int = untyped __cpp__('fluxAstcDecode({0}, {1}, {2}, {3})', bytes.getData(), bytes.length, pixels.getData(), failed);
		if (code != OK)
			return fail(code);
		if (status != null)
			status[0] = OK;
		return {width: width, height: height, pixels: pixels, failedBlocks: failed[0]};
		#else
		return fail(NOT_ASTC);
		#end
	}

	/** Por qué no se pudo leer un .astc. */
	public static function describe(code:Int):String
	{
		return switch (code)
		{
			case OK: 'bien';
			case TOO_SHORT: 'el archivo está vacío o cortado';
			case NOT_ASTC: SUPPORTED ? 'no es un .astc' : 'esta versión de SKEngine no lee .astc';
			case BAD_BLOCK: 'usa bloques que SKEngine no lee (una textura 3D o un tamaño de bloque raro)';
			case BAD_SIZE: 'el tamaño de la imagen no sirve (0 o más de 16384)';
			case TRUNCATED: 'el archivo está cortado (le faltan bloques)';
			case UNREADABLE: 'no se pudo leer ningún bloque (¿es un ASTC HDR?)';
			default: 'error $code';
		}
	}
}
