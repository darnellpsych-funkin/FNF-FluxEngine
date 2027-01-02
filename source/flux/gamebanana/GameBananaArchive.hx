package flux.gamebanana;

/*
 * Flux Engine: leer un .zip, .rar o .7z descargado de GameBanana, encontrar dónde está cada mod
 * adentro y extraerlo a mods/ (los .rar y .7z, con GameBananaNative).
 * Adaptado de MultiSlice (https://github.com/MultiSliceCrew/MultiSlice, commit 502e63e), de
 * BrenoCooler98 y StefanDeluxe93, licencia Apache 2.0 (ver LICENSE-MultiSlice.txt en esta carpeta):
 * readArchiveEntries, findModRoots, findPsychRoots, fallbackRoots, extract y resolveEntry de su
 * ModInstaller.
 * Cambios: no depende del juego (se puede probar solo); busca a la vez mods de V-Slice/Polymod
 * (_polymod_meta.json) y de Psych/Codename (pack.json, weeks/, characters/, data/ con songs/...),
 * porque Flux carga los dos; los nombres de carpeta que Flux no acepta como mod (data, images...)
 * se cambian por el nombre del mod; los archivos de más de 2 GB y los .zip que dicen tener más de
 * 8 GB adentro se rechazan; se puede cancelar en medio; y si adentro no hay un mod sino otro .zip, .rar o .7z, se abre ese
 * (la idea es de Cheetah Engine, de Cheetah e IamDanteDev, https://github.com/Cheetahbrawl291/FNFCheetahEngine).
 */

#if (sys && !js)
import haxe.io.Bytes;
import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;

using Lambda;
using StringTools;

typedef GameBananaZipEntry =
{
	name:String,
	offset:Int,
	packedSize:Int,
	size:Int
}

/** Un mod adentro del .zip: `root` es la carpeta (`''` es la raíz del .zip). */
typedef GameBananaModRoot =
{
	root:String,
	kind:String
}

/** Un mod para instalar: de qué archivo sale, en qué carpeta de adentro está y el nombre para su carpeta de mods/. */
typedef GameBananaFoundMod =
{
	archive:String,
	root:String,
	kind:String,
	name:String
}

class GameBananaArchive
{
	/** Cuántas veces se abre un archivo que está adentro de otro, y cuántos de cada uno. */
	static inline var MAX_DEPTH:Int = 3;
	static inline var MAX_INNER:Int = 12;

	/** Lo más que puede decir tener un archivo comprimido adentro (para no llenar el disco con una bomba). */
	public static var MAX_TOTAL_SIZE:Float = 8.0 * 1024 * 1024 * 1024;

	/** Lo más que puede pesar cada archivo de adentro. */
	public static var MAX_ENTRY_SIZE:Float = 2147483647;

	/** Carpetas que delatan un mod de Psych (o de Codename, que usa data/ y songs/) */
	static final PSYCH_FOLDERS:Array<String> = [
		'weeks', 'characters', 'stages', 'custom_events', 'custom_notetypes', 'data', 'songs', 'images', 'scripts'
	];

	static final PSYCH_STRONG_FOLDERS:Array<String> = ['weeks', 'characters', 'stages', 'custom_events', 'custom_notetypes'];

	/** Lo que Flux no acepta como nombre de carpeta de un mod (Mods.ignoreModFolders) */
	public static var RESERVED_NAMES:Array<String> = [
		'characters', 'custom_events', 'custom_notetypes', 'data', 'songs', 'music', 'sounds', 'shaders', 'videos', 'images', 'stages',
		'weeks', 'fonts', 'scripts', 'achievements', 'states'
	];

	/**
	 * Qué es un archivo descargado ('zip', 'rar' o '7z') por sus primeros bytes, o por la extensión
	 * si no se reconocen (null si tampoco).
	 */
	public static function formatOf(path:String):Null<String>
	{
		var head:Null<Bytes> = null;
		try
		{
			final input:sys.io.FileInput = File.read(path, true);
			head = input.read(Std.int(Math.min(8, FileSystem.stat(path).size)));
			input.close();
		}
		catch (e:Dynamic) {}
		if (head != null && head.length >= 4 && head.get(0) == 0x50 && head.get(1) == 0x4B && (head.get(2) == 3 || head.get(2) == 5 || head.get(2) == 7))
			return 'zip';
		if (head != null && head.length >= 6 && head.getString(0, 4) == 'Rar!' && head.get(4) == 0x1A && head.get(5) == 0x07)
			return 'rar';
		if (head != null && head.length >= 6 && head.get(0) == 0x37 && head.get(1) == 0x7A && head.get(2) == 0xBC && head.get(3) == 0xAF
			&& head.get(4) == 0x27 && head.get(5) == 0x1C)
			return '7z';
		final ext:String = Path.extension(path).toLowerCase();
		return ['zip', 'rar', '7z'].contains(ext) ? ext : null;
	}

	/** Si esta versión de Flux puede abrir ese formato. */
	public static function canOpen(format:Null<String>):Bool
	{
		#if (cpp && FLUX_RAR_7Z)
		return format == 'zip' || format == 'rar' || format == '7z';
		#else
		return format == 'zip';
		#end
	}

	static function notSupported(format:Null<String>):String
		return format == null ? 'No se reconoce el tipo de archivo (sirven .zip, .rar y .7z).' : 'Esta versión de SKEngine no instala .$format.';

	/** Los nombres de los archivos que hay adentro de un .zip, .rar o .7z. */
	public static function listNames(path:String):Array<String>
	{
		final format:Null<String> = formatOf(path);
		if (format == 'zip')
			return [for (entry in readEntries(path)) entry.name];
		#if (cpp && FLUX_RAR_7Z)
		if (format == 'rar' || format == '7z')
			return [for (file in GameBananaNative.list(path, format == 'rar')) file.name];
		#end
		throw notSupported(format);
	}

	/** Los archivos que hay adentro, leídos del directorio central del .zip. */
	public static function readEntries(path:String):Array<GameBananaZipEntry>
	{
		final handle:sys.io.FileInput = File.read(path, true);
		try
		{
			final entries:Array<GameBananaZipEntry> = readEntriesFrom(handle, FileSystem.stat(path).size);
			handle.close();
			return entries;
		}
		catch (e:Dynamic)
		{
			handle.close();
			throw e;
		}
	}

	static function readEntriesFrom(handle:sys.io.FileInput, archiveSize:Int):Array<GameBananaZipEntry>
	{
		if (archiveSize < 22)
			throw 'El archivo no es un .zip.';
		final tailSize:Int = Std.int(Math.min(archiveSize, 66000));
		handle.seek(archiveSize - tailSize, SeekBegin);
		final tail:Bytes = handle.read(tailSize);

		var end:Int = tailSize - 22;
		while (end >= 0 && tail.getInt32(end) != 0x06054B50)
			end--;
		if (end < 0)
			throw 'El archivo no es un .zip (o está cortado).';

		final count:Int = tail.getUInt16(end + 10);
		final directorySize:Int = tail.getInt32(end + 12);
		final directoryOffset:Int = tail.getInt32(end + 16);
		if (directorySize < 0 || directoryOffset < 0 || directoryOffset + directorySize > archiveSize)
			throw 'El .zip está dañado o es de más de 2 GB.';

		handle.seek(directoryOffset, SeekBegin);
		final directory:Bytes = handle.read(directorySize);
		final entries:Array<GameBananaZipEntry> = [];
		var at:Int = 0;
		for (_ in 0...count)
		{
			if (at + 46 > directorySize || directory.getInt32(at) != 0x02014B50)
				break;
			final nameLength:Int = directory.getUInt16(at + 28);
			if (at + 46 + nameLength > directorySize)
				break;
			entries.push({
				name: directory.getString(at + 46, nameLength),
				offset: directory.getInt32(at + 42),
				packedSize: directory.getInt32(at + 20),
				size: directory.getInt32(at + 24)
			});
			at += 46 + nameLength + directory.getUInt16(at + 30) + directory.getUInt16(at + 32);
		}
		return entries;
	}

	static inline function normalizeName(name:String):String
		return name.replace('\\', '/');

	static function isJunk(name:String):Bool
	{
		final lower:String = name.toLowerCase();
		return lower.startsWith('__macosx/') || lower.indexOf('/__macosx/') >= 0 || lower.endsWith('/.ds_store') || lower == '.ds_store'
			|| lower.endsWith('/thumbs.db') || lower == 'thumbs.db';
	}

	/**
	 * Dónde están los mods adentro del .zip, a partir de los nombres de sus archivos.
	 * Un mod de V-Slice (o de otro engine con Polymod) es la carpeta con `_polymod_meta.json`; uno
	 * de Psych o Codename, la que tiene `pack.json` o sus carpetas (weeks/, characters/, stages/...,
	 * o data/ con songs/). Una carpeta `mods/` con varios mods adentro da un mod por cada uno.
	 * Si no hay ninguna de esas cosas, el mod es la carpeta de arriba (o la raíz del .zip).
	 */
	public static function findRoots(names:Array<String>):Array<GameBananaModRoot>
	{
		final files:Array<String> = [];
		for (raw in names)
		{
			final name:String = normalizeName(raw);
			if (name.length > 0 && !isJunk(name))
				files.push(name);
		}

		final found:Array<GameBananaModRoot> = [];
		for (name in files)
		{
			final lower:String = name.toLowerCase();
			if (lower == '_polymod_meta.json')
				addRoot(found, '', 'polymod');
			else if (lower.endsWith('/_polymod_meta.json'))
				addRoot(found, name.substr(0, name.length - '/_polymod_meta.json'.length), 'polymod');
		}
		for (root in findPsychRoots(files))
			addRoot(found, root, 'psych');

		// un mod adentro de otro es parte de ese otro, salvo que el de afuera sea una carpeta "mods"
		final roots:Array<GameBananaModRoot> = [];
		for (candidate in found)
		{
			var keep:Bool = true;
			for (other in found)
			{
				if (other == candidate || other.root == candidate.root)
					continue;
				final insideOther:Bool = other.root == '' || candidate.root.startsWith(other.root + '/');
				final containsOther:Bool = candidate.root == '' || other.root.startsWith(candidate.root + '/');
				if (insideOther && !isModsFolder(other.root))
					keep = false;
				if (containsOther && isModsFolder(candidate.root))
					keep = false;
			}
			if (keep && !roots.exists(r -> r.root == candidate.root))
				roots.push(candidate);
		}
		if (roots.length > 0)
		{
			roots.sort((a, b) -> a.root < b.root ? -1 : (a.root > b.root ? 1 : 0));
			return roots;
		}
		final fallback:Null<String> = fallbackRoot(files);
		return fallback == null ? [] : [{root: fallback, kind: 'unknown'}];
	}

	static function addRoot(list:Array<GameBananaModRoot>, root:String, kind:String):Void
	{
		for (entry in list)
			if (entry.root == root)
				return;
		list.push({root: root, kind: kind});
	}

	static inline function isModsFolder(root:String):Bool
		return Path.withoutDirectory(root).toLowerCase() == 'mods';

	/** Si todos los archivos están adentro de una sola carpeta, esa carpeta; si no, la raíz. */
	static function fallbackRoot(files:Array<String>):Null<String>
	{
		final real:Array<String> = [for (name in files) if (!name.endsWith('/')) name];
		if (real.length == 0)
			return null;
		var common:Null<String> = null;
		for (name in real)
		{
			final slash:Int = name.indexOf('/');
			if (slash <= 0)
				return '';
			final top:String = name.substr(0, slash);
			if (common == null)
				common = top;
			else if (common != top)
				return '';
		}
		return common != null ? common : '';
	}

	static function findPsychRoots(names:Array<String>):Array<String>
	{
		final markers:Map<String, Array<String>> = new Map();
		final mark = (root:String, marker:String) ->
		{
			var list:Null<Array<String>> = markers.get(root);
			if (list == null)
			{
				list = [];
				markers.set(root, list);
			}
			if (!list.contains(marker))
				list.push(marker);
		};

		for (name in names)
		{
			final parts:Array<String> = [for (part in name.split('/')) if (part.length > 0) part];
			if (parts.length == 0)
				continue;
			if (parts[parts.length - 1].toLowerCase() == 'pack.json')
				mark(parts.slice(0, parts.length - 1).join('/'), 'pack.json');
			for (i in 0...parts.length - 1)
			{
				final folder:String = parts[i].toLowerCase();
				// images/data/ no es la carpeta data de un mod
				if (i > 0 && PSYCH_FOLDERS.contains(parts[i - 1].toLowerCase()))
					continue;
				if (PSYCH_FOLDERS.contains(folder))
					mark(parts.slice(0, i).join('/'), folder);
			}
		}

		final candidates:Array<String> = [];
		for (root => list in markers)
		{
			var strong:Bool = list.contains('pack.json') || (list.contains('data') && list.contains('songs'));
			for (folder in PSYCH_STRONG_FOLDERS)
				if (list.contains(folder))
					strong = true;
			if (strong)
				candidates.push(root);
		}
		return candidates;
	}

	/** Los .zip, .rar y .7z que hay adentro de otro (de un .rar en partes, solo la primera). */
	public static function innerArchives(names:Array<String>):Array<String>
	{
		final found:Array<String> = [];
		for (raw in names)
		{
			final name:String = normalizeName(raw);
			if (isJunk(name) || !canOpen(Path.extension(name).toLowerCase()) || ~/\.part0*([2-9]|[1-9][0-9]+)\.rar$/i.match(name))
				continue;
			if (!found.contains(name) && found.length < MAX_INNER)
				found.push(name);
		}
		return found;
	}

	/**
	 * Los mods que trae un archivo. Si adentro no hay un mod sino otros .zip, .rar o .7z ("Mod.rar" con "Mod PC.zip"
	 * adentro), los extrae en `work` y busca en esos.
	 */
	public static function findMods(archive:String, modName:String, work:String, ?progress:Float->Void, ?cancelled:Void->Bool,
			depth:Int = 0):Array<GameBananaFoundMod>
	{
		final names:Array<String> = listNames(archive);
		final roots:Array<GameBananaModRoot> = findRoots(names);
		final own:Array<GameBananaFoundMod> = [for (root in roots) {archive: archive, root: root.root, kind: root.kind, name: folderName(root.root, modName)}];
		if (depth >= MAX_DEPTH || roots.exists(root -> root.kind != 'unknown'))
			return own;
		final inner:Array<String> = innerArchives(names);
		if (inner.length == 0)
			return own;

		final targets = [for (i => name in inner) {root: name, destination: Path.join([work, '$i.' + Path.extension(name).toLowerCase()])}];
		extract(archive, targets, progress, cancelled);
		var found:Array<GameBananaFoundMod> = [];
		for (i => target in targets)
		{
			if (!FileSystem.exists(target.destination))
				continue;
			try
			{
				final name:String = Path.withoutExtension(Path.withoutDirectory(target.root));
				found = found.concat(findMods(target.destination, inner.length == 1 && depth == 0 ? modName : name, Path.join([work, '$i']), progress, cancelled, depth + 1));
			}
			catch (e:Dynamic)
			{
				if (cancelled != null && cancelled())
					throw e;
				trace('GameBanana: no se pudo abrir "${target.root}": $e');
			}
		}
		// si algunos son mods y otros no (un engine, una carpeta con charts), van solo los mods
		final real:Array<GameBananaFoundMod> = found.filter(mod -> mod.kind != 'unknown');
		return real.length > 0 ? real : (found.length > 0 ? found : own);
	}

	/**
	 * Junta una ruta de adentro del .zip con la carpeta donde se escribe, o null si la ruta trata
	 * de salirse (`..`, rutas absolutas, `C:`).
	 */
	public static function resolveEntry(destination:String, relative:String):Null<String>
	{
		if (relative == '' || relative.startsWith('/'))
			return null;
		if (relative.indexOf(':') != -1)
			return null;
		for (part in relative.split('/'))
			if (part == '..')
				return null;
		return Path.join([destination, relative]);
	}

	/** Un nombre de carpeta que sirve en Windows, Linux y Android. */
	public static function sanitizeName(name:String):String
	{
		var result:String = ~/[<>:"\/\\|?*\x00-\x1F]/g.replace(name, '');
		result = ~/\s+/g.replace(result, ' ').trim();
		while (result.endsWith('.') || result.endsWith(' '))
			result = result.substr(0, result.length - 1);
		if (result.length > 64)
			result = result.substr(0, 64).trim();
		final upper:String = result.toUpperCase();
		if (['CON', 'PRN', 'AUX', 'NUL', 'COM1', 'COM2', 'COM3', 'COM4', 'LPT1', 'LPT2', 'LPT3'].contains(upper))
			result = '_' + result;
		return result;
	}

	/**
	 * El nombre de la carpeta en mods/ para un mod que está en `root` adentro del .zip: el nombre
	 * de esa carpeta, o el del mod de GameBanana si es la raíz del .zip o un nombre que Flux no
	 * acepta (data, images...).
	 */
	public static function folderName(root:String, modName:String):String
	{
		var name:String = root == '' ? '' : sanitizeName(Path.withoutDirectory(root));
		if (name.length == 0 || RESERVED_NAMES.contains(name.toLowerCase()) || name.startsWith('.'))
			name = sanitizeName(modName);
		if (name.length == 0 || RESERVED_NAMES.contains(name.toLowerCase()))
			name = 'Mod de GameBanana';
		return name;
	}

	/** `name`, o `name (2)`, `name (3)`... si ya hay una carpeta que se llama así. */
	public static function uniqueName(name:String, taken:String->Bool):String
	{
		if (!taken(name))
			return name;
		var n:Int = 2;
		while (taken('$name ($n)'))
			n++;
		return '$name ($n)';
	}

	/**
	 * Dónde va un archivo de adentro (con el nombre ya normalizado), según a qué mod pertenece, o
	 * null si no es de ningún mod o trata de salirse de la carpeta.
	 */
	static function destinationFor(name:String, targets:Array<{root:String, destination:String}>):Null<String>
	{
		if (name.endsWith('/') || isJunk(name))
			return null;
		for (candidate in targets)
		{
			var relative:Null<String> = null;
			if (candidate.root == name)
				return candidate.destination; // (un archivo solo, ver findMods)
			if (candidate.root == '')
				relative = name;
			else if (name.startsWith(candidate.root + '/'))
				relative = name.substr(candidate.root.length + 1);
			if (relative == null)
				continue;
			final path:Null<String> = resolveEntry(candidate.destination, relative);
			if (path == null)
				trace('GameBanana: se salta "$name", apunta afuera de la carpeta del mod');
			return path;
		}
		return null;
	}

	/**
	 * Extrae al disco los archivos que están adentro de `root` (en el .zip, .rar o .7z) a `destination`.
	 * `progress` recibe de 0 a 1; si `cancelled` devuelve true, se para (y tira un error).
	 */
	public static function extract(archivePath:String, targets:Array<{root:String, destination:String}>, ?progress:Float->Void,
			?cancelled:Void->Bool):Int
	{
		final format:Null<String> = formatOf(archivePath);
		if (format == 'zip')
			return extractZip(archivePath, targets, progress, cancelled);
		#if (cpp && FLUX_RAR_7Z)
		if (format == 'rar' || format == '7z')
			return extractNative(archivePath, format == 'rar', targets, progress, cancelled);
		#end
		throw notSupported(format);
	}

	static function extractZip(archivePath:String, targets:Array<{root:String, destination:String}>, ?progress:Float->Void, ?cancelled:Void->Bool):Int
	{
		final handle:sys.io.FileInput = File.read(archivePath, true);
		var written:Int = 0;
		try
		{
			final entries:Array<GameBananaZipEntry> = readEntriesFrom(handle, FileSystem.stat(archivePath).size);
			final reader:haxe.zip.Reader = new haxe.zip.Reader(handle);

			var total:Float = 0;
			for (entry in entries)
			{
				if (entry.size < 0 || entry.packedSize < 0)
					throw 'Hay un archivo de más de 2 GB adentro del .zip.';
				total += entry.size;
			}
			if (total > MAX_TOTAL_SIZE)
				throw 'El .zip dice tener ${Math.round(total / (1024 * 1024 * 1024))} GB adentro: es demasiado.';

			var done:Float = 0;
			for (entry in entries)
			{
				if (cancelled != null && cancelled())
					throw 'cancelado';
				final path:Null<String> = destinationFor(normalizeName(entry.name), targets);
				if (path == null)
					continue;

				handle.seek(entry.offset, SeekBegin);
				final header:Null<haxe.zip.Entry> = reader.readEntryHeader();
				if (header == null)
					continue;
				header.dataSize = entry.packedSize;
				header.fileSize = entry.size;
				header.data = handle.read(entry.packedSize);

				final directory:String = Path.directory(path);
				if (directory.length > 0 && !FileSystem.exists(directory))
					FileSystem.createDirectory(directory);
				File.saveBytes(path, header.compressed ? haxe.zip.Reader.unzip(header) : header.data);
				written++;

				done += entry.size;
				if (progress != null && total > 0)
					progress(done / total);
			}
		}
		catch (e:Dynamic)
		{
			handle.close();
			throw e;
		}
		handle.close();
		if (progress != null)
			progress(1);
		return written;
	}

	#if (cpp && FLUX_RAR_7Z)
	/**
	 * Lo mismo que extractZip, para un .rar o un .7z: cada archivo se escribe a medida que sale. Los
	 * enlaces duros y las referencias de un .rar se copian del original al final.
	 */
	static function extractNative(archivePath:String, rar:Bool, targets:Array<{root:String, destination:String}>, ?progress:Float->Void,
			?cancelled:Void->Bool):Int
	{
		final kind:String = rar ? '.rar' : '.7z';
		final files:Array<GameBananaNative.GameBananaArchiveFile> = GameBananaNative.list(archivePath, rar);
		var total:Float = 0;
		var wantedTotal:Float = 0;
		for (file in files)
		{
			if (file.size > MAX_ENTRY_SIZE)
				throw 'Hay un archivo de más de 2 GB adentro del $kind.';
			total += file.size;
			if (destinationFor(normalizeName(file.name), targets) != null)
				wantedTotal += file.size;
		}
		if (total > MAX_TOTAL_SIZE)
			throw 'El $kind dice tener ${Math.round(total / (1024 * 1024 * 1024))} GB adentro: es demasiado.';

		final archiveSize:Float = FileSystem.stat(archivePath).size;
		var written:Int = 0;
		var writtenBytes:Float = 0;
		var output:Null<sys.io.FileOutput> = null;
		var outputPath:String = '';
		var outputBytes:Float = 0;
		var problem:Null<String> = null;
		final copies:Array<{name:String, original:String}> = [];
		var shown:Float = 0;
		final show = (ratio:Float) ->
		{
			ratio = Math.min(ratio, 1);
			if (progress != null && ratio > shown + 0.001)
			{
				shown = ratio;
				progress(ratio);
			}
		};

		try
		{
			GameBananaNative.extract(archivePath, rar, (name, size) ->
			{
				if (cancelled != null && cancelled())
					throw 'cancelado';
				final path:Null<String> = destinationFor(normalizeName(name), targets);
				if (path == null)
					return false;
				final directory:String = Path.directory(path);
				if (directory.length > 0 && !FileSystem.exists(directory))
					FileSystem.createDirectory(directory);
				output = File.write(path, true);
				outputPath = path;
				outputBytes = 0;
				return true;
			}, (data, size) ->
			{
				// lo llama unrar o 7-Zip: acá no se puede tirar errores, se devuelve false para cortar
				if (cancelled != null && cancelled())
				{
					problem = 'cancelado';
					return false;
				}
				if (data == null)
				{
					// un .7z descomprimiendo un bloque: cuánto se leyó del .7z
					show(size / Math.max(archiveSize, 1));
					return true;
				}
				outputBytes += size;
				writtenBytes += size;
				if (outputBytes > MAX_ENTRY_SIZE || writtenBytes > MAX_TOTAL_SIZE)
				{
					problem = 'Hay más adentro del $kind de lo que dice: se cancela.';
					return false;
				}
				try
				{
					output.writeBytes(haxe.io.Bytes.ofData(data), 0, Std.int(size));
				}
				catch (e:Dynamic)
				{
					problem = 'No se pudo escribir ${Path.withoutDirectory(outputPath)}: $e';
					return false;
				}
				show(writtenBytes / Math.max(wantedTotal, 1));
				return true;
			}, () ->
			{
				output.close();
				output = null;
				written++;
			}, (name, original) -> copies.push({name: name, original: original}));
		}
		catch (e:Dynamic)
		{
			if (output != null)
			{
				try
				{
					output.close();
				}
				catch (_:Dynamic) {}
				output = null;
			}
			throw problem != null ? problem : e;
		}

		// las copias, con el original ya extraído (una copia de otra copia puede necesitar otra vuelta)
		var pending:Array<{name:String, original:String}> = copies;
		while (pending.length > 0)
		{
			final left:Array<{name:String, original:String}> = [];
			for (item in pending)
			{
				final path:Null<String> = destinationFor(normalizeName(item.name), targets);
				final source:Null<String> = destinationFor(normalizeName(item.original), targets);
				if (path == null)
					continue;
				if (source == null || !FileSystem.exists(source) || FileSystem.isDirectory(source))
				{
					left.push(item);
					continue;
				}
				final directory:String = Path.directory(path);
				if (directory.length > 0 && !FileSystem.exists(directory))
					FileSystem.createDirectory(directory);
				File.copy(source, path);
				written++;
			}
			if (left.length == pending.length)
			{
				for (item in left)
					trace('GameBanana: se salta "${item.name}", es una copia de "${item.original}" y ese no se extrajo');
				break;
			}
			pending = left;
		}

		if (progress != null)
			progress(1);
		return written;
	}
	#end

	/** Para qué versión de Psych dice ser un mod en su pack.json (null si no lo dice; `version` es la del mod). */
	public static function psychVersion(pack:String):Null<String>
	{
		try
		{
			if (!FileSystem.exists(pack))
				return null;
			final data:Dynamic = haxe.Json.parse(File.getContent(pack));
			for (field in ['psychVersion', 'psychEngineVersion', 'requiredPsychVersion', 'psychEngine', 'engineVersion'])
			{
				final value:Dynamic = Reflect.field(data, field);
				if (value != null && ~/[0-9]+\.[0-9]/.match(Std.string(value)))
					return Std.string(value).trim();
			}
		}
		catch (e:Dynamic) {}
		return null;
	}

	/** Borra una carpeta con todo lo que tiene adentro. */
	public static function removeTree(path:String):Void
	{
		if (!FileSystem.exists(path))
			return;
		if (!FileSystem.isDirectory(path))
		{
			FileSystem.deleteFile(path);
			return;
		}
		for (child in FileSystem.readDirectory(path))
			removeTree(Path.join([path, child]));
		FileSystem.deleteDirectory(path);
	}
}
#end
