package flux.vslice;

import openfl.display.BitmapData;
import openfl.geom.Matrix;

/**
 * Flux Engine: el ícono, el nombre y la descripción de los mods de V-Slice (o de cualquier engine con
 * Polymod) para el menú de mods, cuando el mod no trae los archivos de Psych (`pack.png` y `pack.json`).
 *
 * - `_polymod_icon.png` puede tener cualquier tamaño y no es una tira de cuadros de 150x150 como
 *   `pack.png`: se achica (o se agranda) para que entre en un cuadro de 150x150, centrado y sin
 *   deformarse. Así el menú lo usa igual que un `pack.png` de un solo cuadro.
 * - De `_polymod_meta.json` salen el nombre (`title`) y la descripción (`description`).
 *
 * No depende de FLUX_VSLICE: aunque esté desactivado, los mods de V-Slice (y los de LuaSlice, que también
 * traen `_polymod_meta.json`) se ven en el menú con su ícono y su nombre.
 */
class FluxPolymodPack
{
	/** El tamaño de un cuadro de `pack.png` en el menú de mods. */
	public static inline var ICON_SIZE:Int = 150;

	/** El ícono de Polymod del mod, ya en 150x150, o null si no tiene (o no se puede leer). */
	public static function getIcon(folder:String):BitmapData
	{
		#if MODS_ALLOWED
		return loadIcon(Paths.mods('$folder/_polymod_icon.png'));
		#else
		return null;
		#end
	}

	/** Una imagen de cualquier tamaño como ícono del menú de mods (150x150), o null si no se puede leer. */
	public static function loadIcon(path:String):BitmapData
	{
		#if MODS_ALLOWED
		if (path == null || !FileSystem.exists(path)) return null;

		var source:BitmapData = null;
		try
		{
			source = BitmapData.fromFile(path);
		}
		catch (e:Dynamic)
		{
			trace('No se pudo leer $path: $e');
		}
		if (source == null) return null;
		if (source.width < 1 || source.height < 1)
		{
			source.dispose();
			return null;
		}

		var icon:BitmapData = fit(source, ICON_SIZE);
		source.dispose();
		return icon;
		#else
		return null;
		#end
	}

	/**
	 * Copia `source` a un cuadro transparente de `size`x`size`, lo más grande que entre sin deformarse y
	 * centrado. Para achicar mucho (por ejemplo de 1024 a 150) va de a la mitad: cada paso promedia 2x2
	 * píxeles, así el ícono no queda serruchado.
	 */
	public static function fit(source:BitmapData, size:Int):BitmapData
	{
		var current:BitmapData = source;
		var scale:Float = size / Math.max(current.width, current.height);
		while (scale < 0.5)
		{
			var half:BitmapData = new BitmapData(Std.int(Math.max(1, Math.ceil(current.width / 2))),
				Std.int(Math.max(1, Math.ceil(current.height / 2))), true, 0);
			half.draw(current, new Matrix(0.5, 0, 0, 0.5), null, null, null, true);
			if (current != source) current.dispose();
			current = half;
			scale = size / Math.max(current.width, current.height);
		}

		var x:Float = Math.round((size - current.width * scale) / 2);
		var y:Float = Math.round((size - current.height * scale) / 2);
		var icon:BitmapData = new BitmapData(size, size, true, 0);
		icon.draw(current, new Matrix(scale, 0, 0, scale, x, y), null, null, null, true);
		if (current != source) current.dispose();
		return icon;
	}

	/**
	 * El nombre y la descripción de `_polymod_meta.json`, con los nombres de `pack.json` (`name` y
	 * `description`), o null si el mod no lo tiene o no se puede leer. `runsGlobally`: si vale para todas las canciones.
	 */
	public static function getPack(folder:String):Dynamic
	{
		#if MODS_ALLOWED
		var path:String = Paths.mods('$folder/_polymod_meta.json');
		if (!FileSystem.exists(path)) return null;

		try
		{
			var meta:Dynamic = tjson.TJSON.parse(File.getContent(path));
			if (meta == null) return null;
			return {
				name: text(Reflect.field(meta, 'title')),
				description: text(Reflect.field(meta, 'description')),
				runsGlobally: !hasSongs(folder)
			};
		}
		catch (e:Dynamic)
		{
			trace('No se pudo leer $path: $e');
		}
		#end
		return null;
	}

	/**
	 * Las filas del mod para el menú de créditos: su título y sus "contributors" de `_polymod_meta.json` (nombre, qué hizo y
	 * su página). Si uno trae varios nombres juntos ("Ana, Beto"), va una fila por cada uno.
	 */
	public static function credits(folder:String):Array<Array<String>>
	{
		var rows:Array<Array<String>> = [];
		#if MODS_ALLOWED
		var path:String = Paths.mods('$folder/_polymod_meta.json');
		if (!FileSystem.exists(path)) return rows;
		try
		{
			var meta:Dynamic = tjson.TJSON.parse(File.getContent(path));
			var people:Dynamic = meta != null ? Reflect.field(meta, 'contributors') : null;
			if (!Std.isOfType(people, Array)) return rows;
			for (person in (people : Array<Dynamic>))
			{
				var names:String = person != null ? text(Reflect.field(person, 'name')) : null;
				if (names == null) continue;
				var role:String = text(Reflect.field(person, 'role'));
				var url:String = text(Reflect.field(person, 'url'));
				for (name in names.split(','))
					if (name.trim().length > 0)
						rows.push([name.trim(), '-', role != null ? role : '', url != null ? url : '', '6A5ACD', folder]);
			}
			if (rows.length == 0) return rows;
			var title:String = text(Reflect.field(meta, 'title'));
			rows.unshift([title != null ? title : folder]);
			rows.push(['']);
		}
		catch (e:Dynamic)
		{
			trace('No se pudo leer $path: $e');
		}
		#end
		return rows;
	}

	/**
	 * Un mod de V-Slice sin canciones propias (una skin, sonidos, módulos...) es para todo el juego: en V-Slice los mods activos
	 * siempre valen para todas las canciones.
	 */
	static function hasSongs(folder:String):Bool
	{
		#if MODS_ALLOWED
		for (path in ['songs', 'data/songs', 'data/levels', 'gameplay/songs', 'ui/story-mode/levels', 'weeks'])
			if (FileSystem.exists(Paths.mods('$folder/$path')))
				return true;
		#end
		return false;
	}

	static function text(value:Dynamic):String
	{
		if (value == null) return null;
		var str:String = Std.string(value);
		return str.trim().length > 0 ? str : null;
	}
}
