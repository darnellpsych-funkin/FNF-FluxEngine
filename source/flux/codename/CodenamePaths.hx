package flux.codename;

#if FLUX_CODENAME_SCRIPTS
import flixel.graphics.FlxGraphic;
import flixel.graphics.frames.FlxAtlasFrames;
import flixel.graphics.frames.FlxFramesCollection;
import flux.codename.CodenameBase.CodenameBaseFile;
import haxe.io.Path;
import openfl.display.BitmapData;
import openfl.media.Sound;

using StringTools;

/**
 * Flux Engine: `Paths` de Codename Engine para los scripts de sus mods.
 *
 * Los archivos se buscan en el mod, como en Psych. `Paths.image` da el nombre de la imagen (en Codename es un texto: sirve para
 * `loadGraphic`, `FlxBackdrop` o `Assets.exists`) y los sonidos, el sonido ya cargado.
 */
@:keep
class CodenamePaths
{
	public static var assetsTree:Dynamic = {existsSpecific: function(path:String, ?_:Dynamic, ?_:Dynamic):Bool return CodenameAssets.exists(path)};

	/** Dónde está un archivo del mod, o `assets/<archivo>` si no está. */
	public static function getPath(file:String, ?library:String):String
	{
		var found:String = FluxCodename.find(file);
		return found != null ? found : 'assets/$file';
	}

	public static function file(key:String, ?library:String):String return getPath(key);
	public static function txt(key:String, ?library:String):String return getPath('data/$key.txt');
	public static function xml(key:String, ?library:String):String return getPath('data/$key.xml');
	public static function json(key:String, ?library:String):String return getPath('data/$key.json');
	public static function ini(key:String, ?library:String):String return getPath('data/$key.ini');
	public static function pack(key:String, ?library:String):String return getPath('data/$key.pack');
	public static function fragShader(key:String, ?library:String):String return getPath('shaders/$key.frag');
	public static function vertShader(key:String, ?library:String):String return getPath('shaders/$key.vert');
	public static function character(name:String, ?library:String):String return getPath('data/characters/$name.xml');
	public static function chart(song:String, ?difficulty:String, ?variant:String):String
		return getPath('songs/$song/charts/${difficulty == null ? 'normal' : difficulty}.json');
	public static function video(key:String, ?extension:String):String return getPath('videos/$key.${extension == null ? 'mp4' : extension}');
	public static function script(key:String, ?library:String, ?_:Bool):String
	{
		var found:String = CodenameScript.find(key);
		return found != null ? found : 'assets/$key.hx';
	}

	public static function font(key:String):String return Paths.font(key);

	public static function getFontName(font:String):String return font;

	/** El nombre de la imagen; queda cargada, así `loadGraphic(Paths.image('x'))` la encuentra. */
	public static function image(key:String, ?library:String, ?checkForAtlas:Bool, ?extension:String):String
	{
		key = clean(key);
		if (checkForAtlas == true && (FluxCodename.find('images/$key/Animation.json') != null || FluxCodename.find('images/$key/1.png') != null))
			return 'images/$key';
		var graphic:FlxGraphic = null;
		if (Paths.fileExists('images/$key.png', IMAGE)) graphic = Paths.image(key);
		else
		{
			var base:CodenameBaseFile = CodenameBase.image(key); // una de las que trae Codename
			if (base != null) graphic = Paths.image(base.key, base.folder);
		}
		return graphic != null ? graphic.key : 'images/$key.png';
	}

	public static function sound(key:String, ?library:String):Sound
	{
		var found:Sound = Paths.returnSound('sounds/${clean(key)}', null, true, false);
		if (found != null) return found;
		var base:CodenameBaseFile = CodenameBase.sound(clean(key));
		return base != null ? Paths.returnSound('sounds/${base.key}', base.folder, false, false) : null;
	}

	public static function soundRandom(key:String, min:Int, max:Int, ?library:String):Sound
		return sound(key + FlxG.random.int(min, max));

	public static function music(key:String, ?library:String):Sound
	{
		var found:Sound = Paths.returnSound('music/${clean(key)}', null, true, false);
		if (found != null) return found;
		var base:CodenameBaseFile = CodenameBase.music(clean(key));
		return base != null ? Paths.returnSound('music/${base.key}', base.folder, false, false) : null;
	}

	public static function inst(song:String, ?difficulty:String, ?suffix:String):Sound return Paths.inst(song);
	public static function voices(song:String, ?difficulty:String, ?suffix:String):Sound return Paths.voices(song);

	public static function getSparrowAtlas(key:String, ?library:String, ?extension:String):FlxAtlasFrames
	{
		var base:CodenameBaseFile = baseOf(key = clean(key));
		return base != null ? Paths.getSparrowAtlas(base.key, base.folder) : Paths.getSparrowAtlas(key);
	}

	public static function getPackerAtlas(key:String, ?library:String, ?extension:String):FlxAtlasFrames
	{
		var base:CodenameBaseFile = baseOf(key = clean(key));
		return base != null ? Paths.getPackerAtlas(base.key, base.folder) : Paths.getPackerAtlas(key);
	}

	public static function getAsepriteAtlas(key:String, ?library:String, ?extension:String):FlxAtlasFrames return Paths.getAsepriteAtlas(clean(key));

	/** Los cuadros de una imagen: de su atlas (también de Animate), o de la carpeta con `1.png`, `2.png`... */
	public static function getFrames(key:String, ?assetsPath:Bool, ?library:String, ?extension:String, ?_:Dynamic):FlxFramesCollection
	{
		key = clean(key);
		#if FLUX_ANIMATE
		if (FluxCodename.find('images/$key/Animation.json') != null) return cast flux.vslice.FluxVSliceAtlas.load(key);
		#end
		if (FluxCodename.find('images/$key/1.png') != null)
		{
			var list:Array<String> = [];
			while (FluxCodename.find('images/$key/${list.length + 1}.png') != null) list.push('$key/${list.length + 1}');
			return Paths.getMultiAtlas(list);
		}
		var folder:String = null;
		var base:CodenameBaseFile = baseOf(key);
		if (base != null)
		{
			key = base.key;
			folder = base.folder;
		}
		for (extension in ['xml', 'txt', 'json'])
			if (Paths.fileExists('images/$key.$extension', TEXT, false, folder)) return Paths.getAtlas(key, folder);
		var graphic:FlxGraphic = Paths.image(key, folder);
		return graphic != null ? graphic.imageFrame : null;
	}

	/** La imagen de Psych que va en lugar de una que Codename trae de fábrica, si el mod no tiene la suya. */
	public static function baseOf(key:String):CodenameBaseFile
		return Paths.fileExists('images/$key.png', IMAGE) ? null : CodenameBase.image(key);

	/** `assets/images/algo.png` -> `algo` */
	public static function clean(key:String):String
	{
		if (key == null) return '';
		key = CodenameAssets.inside(key);
		for (folder in ['images/', 'sounds/', 'music/'])
			if (key.startsWith(folder)) key = key.substr(folder.length);
		for (extension in ['.png', '.ogg', '.wav', '.mp3'])
			if (key.toLowerCase().endsWith(extension)) key = key.substr(0, key.length - extension.length);
		return key.contains('../') ? Path.normalize(key) : key;
	}

	/** Los archivos de una carpeta del mod. */
	public static function getFolderContent(folder:String, ?addPath:Bool, ?source:Dynamic, ?noExtension:Bool):Array<String>
		return listed(folder, addPath == true, noExtension == true, false);

	/** Las carpetas que tiene adentro. */
	public static function getFolderDirectories(folder:String, ?addPath:Bool, ?source:Dynamic):Array<String>
		return listed(folder, addPath == true, false, true);

	static function listed(folder:String, addPath:Bool, noExtension:Bool, folders:Bool):Array<String>
	{
		while (folder.endsWith('/')) folder = folder.substr(0, folder.length - 1);
		folder = CodenameAssets.inside(folder);
		var path:String = FluxCodename.find(folder);
		if (path == null || !FileSystem.isDirectory(path)) return [];
		var result:Array<String> = [];
		for (file in FileSystem.readDirectory(path))
		{
			if (FileSystem.isDirectory('$path/$file') != folders) continue;
			var name:String = noExtension ? Path.withoutExtension(file) : file;
			result.push(addPath ? '$folder/$name' : name);
		}
		result.sort((a, b) -> a < b ? -1 : (a > b ? 1 : 0));
		return result;
	}

	public static function getFilenameFromLibFile(path:String):String return Path.withoutDirectory(path);
}

/** `Assets` de OpenFL para los scripts de Codename: también encuentra los archivos del mod. */
@:keep
class CodenameAssets
{
	/** La ruta sin `assets/` ni la carpeta del mod. */
	public static function inside(path:String):String
	{
		if (path == null) return '';
		path = path.replace('\\', '/');
		for (root in ['assets/shared/', 'assets/'])
			if (path.startsWith(root)) return path.substr(root.length);
		var mod:String = Paths.mods();
		if (!path.startsWith(mod)) return path;
		path = path.substr(mod.length);
		var folder:String = Mods.currentModDirectory;
		return folder != null && folder.length > 0 && path.startsWith('$folder/') ? path.substr(folder.length + 1) : path;
	}

	/** El archivo de verdad, o null. */
	static function real(path:String):String
	{
		if (path == null || path.length == 0) return null;
		var found:String = FluxCodename.find(inside(path));
		if (found == null)
		{
			var shared:String = Paths.getSharedPath(inside(path));
			if (FileSystem.exists(shared)) found = shared;
		}
		return found != null && !FileSystem.isDirectory(found) ? found : null;
	}

	public static function exists(path:String, ?type:Dynamic):Bool
	{
		if (path == null) return false;
		if (real(path) != null || openfl.utils.Assets.exists(path)) return true;
		// lo que Codename trae de fábrica
		var file:String = inside(path);
		return (file.startsWith('images/') && file.endsWith('.png') && CodenameBase.image(CodenamePaths.clean(file)) != null)
			|| (file.startsWith('sounds/') && CodenameBase.sound(CodenamePaths.clean(file)) != null);
	}

	public static function getText(path:String):String
	{
		var file:String = real(path);
		if (file != null) return File.getContent(file);
		return openfl.utils.Assets.exists(path) ? openfl.utils.Assets.getText(path) : null;
	}

	public static function getBytes(path:String):Dynamic
	{
		var file:String = real(path);
		return file != null ? File.getBytes(file) : openfl.utils.Assets.getBytes(path);
	}

	public static function getBitmapData(path:String, ?_:Bool):BitmapData
	{
		var key:String = CodenamePaths.clean(path);
		var base:CodenameBaseFile = CodenamePaths.baseOf(key);
		var graphic:FlxGraphic = base != null ? Paths.image(base.key, base.folder, false) : Paths.image(key, false);
		return graphic != null ? graphic.bitmap : null;
	}

	public static function getSound(path:String, ?_:Bool):Sound
		return inside(path).startsWith('music/') ? CodenamePaths.music(path) : CodenamePaths.sound(path);

	public static function getMusic(path:String, ?_:Bool):Sound return CodenamePaths.music(path);
	public static function getPath(path:String):String return CodenamePaths.getPath(inside(path));
	public static function getFont(path:String, ?_:Bool):Dynamic return openfl.utils.Assets.getFont(Paths.font(Path.withoutDirectory(path)));
	public static function list(?_:Dynamic):Array<String> return openfl.utils.Assets.list();
}
#end
