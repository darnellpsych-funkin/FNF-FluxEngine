package flux.vslice;

#if FLUX_ANIMATE
import animate.FlxAnimate;
import animate.FlxAnimateAssets;
import animate.FlxAnimateController;
import animate.FlxAnimateFrames;
import flixel.graphics.FlxGraphic;
import flixel.graphics.frames.FlxAtlasFrames;
import haxe.io.Path;

using StringTools;

/**
 * Los atlas de Adobe Animate de V-Slice: una carpeta con Animation.json y spritemap1.png + spritemap1.json.
 *
 * V-Slice los dibuja con flixel-animate, de MaybeMaru (licencia MIT, en source/flux/vendor/flixelanimate), y los
 * offsets de sus personajes están pensados para esa librería: por eso Flux usa la misma, y no el flxanimate de Psych.
 * Con ella un FlxSprite común también puede ser un atlas (personajes, props y FunkinSprite de los scripts).
 *
 * Cada archivo se busca por separado, como hace Polymod: un mod que solo trae el spritemap1.png cambia los dibujos
 * del atlas de otro mod (o del juego), y el resto sale de donde esté.
 */
@:access(animate.FlxAnimateFrames)
class FluxVSliceAtlas
{
	/** Los símbolos que se leen aparte (la carpeta LIBRARY) se piden con esta "ruta". */
	static inline var PREFIX:String = 'flux-atlas|';

	static var hooked:Bool = false;

	/** "shared:characters/bf" -> "characters/bf". */
	public static function stripLibrary(path:String):String
	{
		var colon:Int = path.indexOf(':');
		return colon >= 0 ? path.substr(colon + 1) : path;
	}

	/** "shared:characters/bf" -> "shared" (null si no dice). */
	public static function libraryOf(path:String):String
	{
		var colon:Int = path.indexOf(':');
		return colon > 0 ? path.substr(0, colon) : null;
	}

	/** La ruta de un archivo de images/ (en los mods o en el juego), o null si no está. */
	static function find(file:String, ?library:String):String
	{
		var key:String = 'images/$file';
		#if MODS_ALLOWED
		if (library != null && library != 'shared' && library != 'preload' && library != 'default')
		{
			var inLibrary:String = Paths.modFolders('$library/$key'); // "week3:philly/..." -> mods/x/week3/images/philly/...
			if (FileSystem.exists(inLibrary))
				return inLibrary;
		}
		#end
		var path:String = Paths.getPath(key, TEXT);
		if (#if MODS_ALLOWED FileSystem.exists(path) || #end openfl.utils.Assets.exists(path))
			return path;
		return null;
	}

	static function read(path:String):String
	{
		if (path == null)
			return null;
		var text:String = #if MODS_ALLOWED FileSystem.exists(path) ? File.getContent(path) : #end openfl.utils.Assets.getText(path);
		return text != null && text.length > 0 && text.charCodeAt(0) == 0xFEFF ? text.substr(1) : text; // sin la marca BOM
	}

	/** Si hay un atlas en `images/<path>/`. */
	public static function exists(path:String, ?library:String):Bool
	{
		if (path == null)
			return false;
		return find(stripLibrary(path) + '/Animation.json', library != null ? library : libraryOf(path)) != null;
	}

	/**
	 * Carga el atlas de `images/<path>/`; null si no está completo. `settings`: el "atlasSettings" del JSON
	 * (swfMode, cacheOnLoad y filterQuality).
	 */
	public static function load(path:String, ?library:String, ?settings:Dynamic):FlxAnimateFrames
	{
		if (path == null)
			return null;
		if (library == null || library.length == 0)
			library = libraryOf(path);
		path = stripLibrary(path);
		if (path.startsWith('images/'))
			path = path.substr('images/'.length);
		if (find('$path/Animation.json', library) == null)
			path = FluxVSliceAssets.imageKey(path);

		var animation:String = find('$path/Animation.json', library);
		if (animation == null)
			return null;

		// las imágenes con Paths.image: así sirven también en .astc, .dds o .ktx y Psych las cuida como a las demás
		var spritemaps:Array<SpritemapInput> = [];
		var used:String = '';
		var i:Int = 0;
		while (true)
		{
			i++;
			var name:String = 'spritemap$i';
			var data:String = find('$path/$name.json', library);
			if (data == null && i == 1)
			{
				name = 'spritemap'; // los de versiones viejas de Animate no tienen número
				data = find('$path/$name.json', library);
			}
			if (data == null)
				break;
			var graphic:FlxGraphic = Paths.image('$path/$name', libraryFolder(library, '$path/$name'));
			if (graphic == null)
				break;
			spritemaps.push({source: graphic, json: data});
			used += '|' + data + '|' + graphic.key;
		}
		if (spritemaps.length == 0)
		{
			trace('[Flux V-Slice] El atlas "$path" no tiene su spritemap1.png (o su .json).');
			return null;
		}

		var key:String = PREFIX + (library != null ? library : '') + '|' + path + '|' + animation + used;
		var cached:FlxAnimateFrames = FlxAnimateFrames._cachedAtlases.get(key);
		if (cached != null)
		{
			if (isAlive(cached, spritemaps))
				return cached;
			FlxAnimateFrames._cachedAtlases.remove(key); // Psych ya sacó sus imágenes de la memoria
		}

		hook();
		var metadata:String = find('$path/metadata.json', library);
		var symbols:Array<String> = metadata != null ? listSymbols(path, library) : null;
		for (spritemap in spritemaps)
			spritemap.json = read(spritemap.json);
		var frames:FlxAnimateFrames = null;
		try
		{
			frames = FlxAnimateFrames._fromAnimateInput(read(animation), spritemaps, read(metadata), key, metadata == null, symbols, {
				swfMode: settings != null && settings.swfMode == true,
				cacheOnLoad: settings != null && settings.cacheOnLoad == true,
				filterQuality: quality(settings != null ? settings.filterQuality : null)
			});
		}
		catch (e:Dynamic)
		{
			trace('[Flux V-Slice] No se pudo leer el atlas "$path": $e');
		}
		if (frames != null)
			frames.parent.persist = true; // las imágenes las libera Psych
		return frames;
	}

	/** La carpeta de la biblioteca, si la imagen está ahí ("week3"). */
	static function libraryFolder(library:String, key:String):String
	{
		#if MODS_ALLOWED
		if (library != null && library != 'shared' && library != 'preload' && library != 'default')
			for (ext in ['png', 'astc'])
				if (FileSystem.exists(Paths.modFolders('$library/images/$key.$ext')))
					return library;
		#end
		return null;
	}

	static function isAlive(frames:FlxAnimateFrames, spritemaps:Array<SpritemapInput>):Bool
	{
		if (frames.parent == null || frames.timeline == null || frames.timeline.layers == null || frames.dictionary == null)
			return false;
		var graphics:Array<FlxGraphic> = @:privateAccess (cast frames.parent : FlxAnimateSpritemapCollection).spritemaps;
		if (graphics == null)
			return false;
		for (spritemap in spritemaps)
			if (!graphics.contains(cast spritemap.source))
				return false;
		for (graphic in graphics)
			if (graphic.isDestroyed || graphic.bitmap == null)
				return false;
		return true;
	}

	static function quality(value:Dynamic):FilterQuality
	{
		if (value == null)
			return MEDIUM;
		return switch (Std.string(value).toUpperCase())
		{
			case '0' | 'HIGH': HIGH;
			case '2' | 'LOW': LOW;
			case '3' | 'RUDY': RUDY;
			default: MEDIUM;
		}
	}

	/** Los símbolos de la carpeta LIBRARY (los atlas exportados con BetterTextureAtlas los guardan aparte). */
	static function listSymbols(path:String, library:String):Array<String>
	{
		var result:Array<String> = [];
		#if MODS_ALLOWED
		var root:String = find('$path/metadata.json', library);
		root = root.substr(0, root.length - 'metadata.json'.length) + 'LIBRARY';
		function walk(folder:String, name:String):Void
		{
			if (!FileSystem.exists(folder) || !FileSystem.isDirectory(folder))
				return;
			for (entry in FileSystem.readDirectory(folder))
				if (FileSystem.isDirectory('$folder/$entry'))
					walk('$folder/$entry', name + entry + '/');
				else if (entry.endsWith('.json'))
					result.push(name + Path.withoutExtension(entry));
		}
		walk(root, '');
		#end
		return result;
	}

	/** flixel-animate pide los símbolos de LIBRARY con FlxAnimateAssets.getText: los nuestros se buscan como los demás. */
	static function hook():Void
	{
		if (hooked)
			return;
		hooked = true;
		var original:String->String = FlxAnimateAssets.getText;
		FlxAnimateAssets.getText = function(path:String):String {
			if (!path.startsWith(PREFIX))
				return original(path);
			var parts:Array<String> = path.split('|'); // prefijo | biblioteca | ruta | ... /LIBRARY/símbolo.json
			var symbol:Int = path.indexOf('/LIBRARY/');
			var text:String = symbol >= 0 ? read(find(parts[2] + path.substr(symbol), parts[1].length > 0 ? parts[1] : null)) : null;
			return text != null ? text : '';
		};
	}

	/** Junta varios atlas (de Animate o Sparrow) en uno. El primero tiene que ser de Animate si hay alguno. */
	public static function combine(list:Array<FlxAtlasFrames>):FlxAtlasFrames
	{
		var main:FlxAtlasFrames = null;
		for (frames in list)
			if (frames != null && (main == null || (!Std.isOfType(main, FlxAnimateFrames) && Std.isOfType(frames, FlxAnimateFrames))))
				main = frames;
		if (main == null)
			return null;
		if (!Std.isOfType(main, FlxAnimateFrames))
		{
			// todos de Sparrow: como Paths.getMultiAtlas, sin tocar el original
			var result:FlxAtlasFrames = new FlxAtlasFrames(main.parent);
			for (frames in list)
				if (frames != null)
					result.addAtlas(frames, true);
			return result;
		}
		var atlas:FlxAnimateFrames = cast main;
		for (frames in list)
		{
			if (frames == null || frames == main)
				continue;
			// el atlas queda guardado y lo usan varios personajes: cada parte se suma una sola vez
			if (Std.isOfType(frames, FlxAnimateFrames) ? atlas.addedCollections.contains(cast frames) : atlas.usedGraphics.contains(frames.parent))
				continue;
			atlas.addAtlas(frames);
		}
		return atlas;
	}

	/**
	 * Agrega una animación con los datos de V-Slice (name, prefix, animType, frameIndices, frameRate, looped...).
	 * animType: "framelabel" (el prefijo es una etiqueta de la línea de tiempo) o "symbol" (es un símbolo).
	 * Devuelve false si no está en el atlas.
	 */
	public static function addAnimation(sprite:FlxAnimate, data:Dynamic):Bool
	{
		var name:String = Std.string(data.name);
		var prefix:String = Std.string(data.prefix);
		var fps:Int = data.frameRate != null ? Std.int(data.frameRate) : 24;
		var loop:Bool = data.looped == true;
		var indices:Array<Int> = [];
		if (Std.isOfType(data.frameIndices, Array))
			for (index in (data.frameIndices : Array<Dynamic>))
				indices.push(Std.int(index));

		if (data.renderType == 'sparrow' || sprite.library == null)
		{
			if (indices.length > 0)
				sprite.animation.addByIndices(name, prefix, indices, '', fps, loop, data.flipX == true, data.flipY == true);
			else
				sprite.animation.addByPrefix(name, prefix, fps, loop, data.flipX == true, data.flipY == true);
			return sprite.animation.exists(name);
		}

		if (data.animType == 'symbol')
		{
			if (!hasSymbol(sprite, prefix))
				return false;
			if (indices.length > 0)
				sprite.anim.addBySymbolIndices(name, prefix, indices, fps, loop, data.flipX == true, data.flipY == true);
			else
				sprite.anim.addBySymbol(name, prefix, fps, loop, data.flipX == true, data.flipY == true);
		}
		else if (indices.length > 0)
			sprite.anim.addByFrameLabelIndices(name, prefix, indices, fps, loop, data.flipX == true, data.flipY == true);
		else
			sprite.anim.addByFrameLabel(name, prefix, fps, loop, data.flipX == true, data.flipY == true);

		// si la etiqueta no está en ninguno de los atlas, quedaría una animación sin cuadros
		var added = sprite.animation.getByName(name);
		if (added != null && added.numFrames == 0)
			sprite.animation.remove(name);
		return sprite.animation.exists(name);
	}

	static function hasSymbol(sprite:FlxAnimate, name:String):Bool
	{
		if (sprite.library.getSymbol(name) != null)
			return true;
		for (collection in sprite.library.addedCollections)
			if (collection != null && collection.dictionary != null && collection.getSymbol(name) != null)
				return true;
		return false;
	}
}

/** Las animaciones de un atlas con la velocidad de Psych (las cosas de una canción siguen su playbackRate). */
class FluxAnimateController extends FlxAnimateController
{
	public var followGlobalSpeed:Bool = true;

	override public function update(elapsed:Float):Void
	{
		if (_curAnim != null)
			_curAnim.update(elapsed * timeScale * (followGlobalSpeed ? FlxG.animationTimeScale : 1));
		else if (_prerotated != null)
			_prerotated.angle = _sprite.angle;
	}
}
#end
