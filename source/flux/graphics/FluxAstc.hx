package flux.graphics;

import haxe.io.Bytes;
import openfl.display.BitmapData;
import openfl.utils.AssetType;
import openfl.utils.Assets as OpenFlAssets;
#if sys
import sys.FileSystem;
import sys.io.File;
#end

using StringTools;

/**
 * Flux Engine: las texturas .astc (las comprimidas para celulares) de los mods.
 *
 * Los mods hechos para V-Slice o P-Slice en celular a veces traen `imagen.astc` en vez de `imagen.png`.
 * Si no hay .png, Flux busca el .astc con el mismo nombre, así que se usa igual que un .png: Paths.image,
 * getSparrowAtlas, los atlas de Adobe Animate, Paths.fileExists, la pantalla de carga... Si están los dos,
 * se usa el .png.
 *
 * El .astc se pasa a DXT, que ocupa 4 u 8 veces menos en la memoria (FluxDXT). Si hacen falta los puntos de la
 * imagen, o si la placa de video no lee DXT, se decodifica en la CPU (FluxAstcNative) y ocupa lo mismo que un .png.
 *
 * La idea es de MultiSlice (https://github.com/MultiSliceCrew/MultiSlice, commit 30f0decb1), de
 * BrenoCooler98 y StefanDeluxe93, que decodifica en la CPU los .astc cuando la placa de video no los lee.
 */
class FluxAstc
{
	/** El .astc de una imagen (la misma ruta con .astc en vez de .png), o null si no es un .png. */
	public static function keyFor(pngKey:Null<String>):Null<String>
	{
		if (pngKey == null || !pngKey.toLowerCase().endsWith('.png'))
			return null;
		return pngKey.substr(0, pngKey.length - 4) + '.astc';
	}

	/** Para Paths.fileExists: si no está el .png pero sí su .astc. */
	public static function otherExists(key:String, type:AssetType, ignoreMods:Bool, ?parentFolder:String):Bool
	{
		if (!FluxAstcNative.SUPPORTED || type != IMAGE)
			return false;
		final astc:Null<String> = keyFor(key);
		return astc != null && Paths.fileExists(astc, BINARY, ignoreMods, parentFolder);
	}

	/**
	 * Para Paths.cacheBitmap: el .astc de esta imagen. null si no hay o no se pudo leer.
	 * Con `pixels` se decodifica, para poder leerle los puntos.
	 */
	public static function bitmapFor(pngKey:String, ?parentFolder:String, pixels:Bool = false):Null<BitmapData>
	{
		if (!FluxAstcNative.SUPPORTED)
			return null;
		final astc:Null<String> = keyFor(pngKey);
		if (astc == null)
			return null;
		final file:String = Paths.getPath(astc, BINARY, parentFolder, true);
		final bytes:Null<Bytes> = read(file);
		return bytes != null ? load(bytes, file, pixels) : null;
	}

	/** Un .astc en DXT, o decodificado si hacen falta los puntos (`pixels`) o si no se pudo. null si no se pudo leer. */
	public static function load(bytes:Null<Bytes>, ?name:String, pixels:Bool = false):Null<BitmapData>
	{
		final compressed:Null<BitmapData> = pixels ? null : FluxDXT.fromAstc(bytes);
		return compressed != null ? compressed : toBitmap(bytes, name);
	}

	/** Los bytes de un archivo de los mods o de assets, o null. */
	public static function read(file:Null<String>):Null<Bytes>
	{
		if (file == null)
			return null;
		try
		{
			#if sys
			if (FileSystem.exists(file) && !FileSystem.isDirectory(file))
				return File.getBytes(file);
			#end
			if (OpenFlAssets.exists(file, BINARY))
				return OpenFlAssets.getBytes(file);
		}
		catch (e:Dynamic) {}
		return null;
	}

	/** Un .astc decodificado, como si fuera un .png. null si no se pudo leer (el motivo sale en la consola). */
	public static function toBitmap(bytes:Bytes, ?name:String):Null<BitmapData>
	{
		final label:String = name != null ? name : 'el .astc';
		final status:Array<Int> = [0];
		final decoded:Null<FluxAstcNative.FluxAstcPixels> = FluxAstcNative.decode(bytes, status);
		if (decoded == null)
		{
			trace('No se pudo leer $label: ' + FluxAstcNative.describe(status[0]));
			return null;
		}
		if (decoded.failedBlocks > 0)
			trace('$label: ${decoded.failedBlocks} bloques no se pudieron leer (quedan transparentes)');
		final buffer = new lime.graphics.ImageBuffer(lime.utils.UInt8Array.fromBytes(decoded.pixels), decoded.width, decoded.height);
		return BitmapData.fromImage(new lime.graphics.Image(buffer, 0, 0, decoded.width, decoded.height));
	}
}
