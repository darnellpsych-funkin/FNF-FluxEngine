package flux.codename;

#if FLUX_CODENAME
import backend.BaseStage;
import backend.StageData.StageFile;
import flixel.FlxBasic;
import flixel.FlxObject;
import psychlua.LuaUtils;
import psychlua.ModchartSprite;

/**
 * Escenarios de Codename Engine (data/stages/<nombre>.xml).
 *
 * PlayState lo usa cuando no hay un escenario de Psych (stages/<nombre>.json) ni de V-Slice.
 * Arma los sprites como Codename: sin updateHitbox (salvo `updateHitbox="true"`), los offsets
 * de las animaciones escalados, `type="beat"` (baila en el beat) o `"loop"`, los grupos
 * `high-memory`/`low-memory` (con "Low Quality") y los personajes en el orden del XML.
 * Cada sprite queda en `game.variables` con su nombre (getProperty('bg') en Lua).
 */
class CodenameStage extends BaseStage
{
	/** El escenario de Codename de la canción actual (null si no es de Codename). */
	public static var current(default, null):CodenameStage = null;

	/** El script de Codename que pone las flechas y lo demás pixeladas: acá eso ya lo hace el motor. */
	public static inline final PIXEL:String = 'data/scripts/pixel';

	public var id(default, null):String;
	public var data(default, null):Dynamic;
	public var stageFile(default, null):StageFile;

	/** Los sprites del escenario por nombre. */
	public var sprites(default, null):Map<String, FlxSprite> = new Map();

	/** Los lugares de los personajes por su nombre: `boyfriend`, `girlfriend`, `dad` y los que tienen uno propio. */
	public var spots(default, null):Map<String, CodenameSpot> = new Map();

	var beatSprites:Array<Dynamic> = [];

	/**
	 * El escenario de Codename con ese nombre, o null. Si hay uno de Psych se usa ese, salvo en una canción de Codename: ahí el del
	 * mod reemplaza a los de fábrica (`philly`, `school`...).
	 */
	public static function load(id:String):CodenameStage
	{
		current = null;
		if (id == null || id.length == 0) return null;
		var own:Bool = CodenameCharts.infoOf(PlayState.SONG) != null;
		if (own ? FluxCodename.find('stages/$id.json') != null : Paths.fileExists('stages/$id.json', TEXT)) return null;
		var data:Dynamic = CodenameData.stage(FluxCodename.readXml('data/stages/$id.xml'));
		#if FLUX_CODENAME_SCRIPTS
		if (data == null && own && CodenameScript.find('data/stages/$id') != null)
			data = CodenameData.stage(CodenameData.parse('<codename-engine-stage/>')); // lo arma todo su script
		#end
		if (data == null) return null;
		var stage:CodenameStage = new CodenameStage();
		stage.id = id;
		stage.data = data;
		stage.stageFile = stage.makeStageFile();
		trace('[SK Codename] escenario $id');
		return current = stage;
	}

	function makeStageFile():StageFile
	{
		var bf:Dynamic = roleNode('boyfriend');
		var gf:Dynamic = roleNode('girlfriend');
		var dad:Dynamic = roleNode('dad');
		var pixel:Bool = isPixel();
		if (pixel) Paths.setCurrentLevel('week6'); // las imágenes y los sonidos pixelados
		return {
			directory: '',
			defaultZoom: data.zoom,
			isPixelStage: pixel,
			stageUI: pixel ? 'pixel' : 'normal',
			boyfriend: [bf.x, bf.y],
			girlfriend: [gf.x, gf.y],
			opponent: [dad.x, dad.y],
			hide_girlfriend: false,
			camera_boyfriend: [bf.camX, bf.camY],
			camera_opponent: [dad.camX, dad.camY],
			camera_girlfriend: [gf.camX, gf.camY],
			camera_speed: null
		};
	}

	/** Si usa el script que pone todo pixelado (`PIXEL`): desde el XML, desde su propio script o desde uno de la canción. */
	function isPixel():Bool
	{
		for (extension in (data.extensions : Array<String>))
			if (extension == PIXEL || extension == '$PIXEL.hx') return true;
		#if FLUX_CODENAME_SCRIPTS
		var scripts:Array<String> = CodenameSongs.scriptsOf(PlayState.SONG);
		scripts.push(CodenameScript.find('data/stages/$id'));
		for (script in scripts)
			if (script != null && ~/importScript\s*\(\s*["']data\/scripts\/pixel(\.hx)?["']/.match(File.getContent(script))) return true;
		#end
		return false;
	}

	function roleNode(role:String):Dynamic
	{
		for (node in (data.nodes : Array<Dynamic>))
			if (node.kind == role) return node;
		return {x: 0, y: 0, camX: 0, camY: 0};
	}

	/** Agrega los sprites y los grupos de personajes al PlayState en el orden del XML. */
	public function build(game:PlayState):Void
	{
		for (node in (data.nodes : Array<Dynamic>))
		{
			if (node.quality == 'high' && ClientPrefs.data.lowQuality) continue;
			if (node.quality == 'low' && !ClientPrefs.data.lowQuality) continue;
			switch (node.kind)
			{
				case 'sprite', 'box':
					var spr:FlxSprite = node.kind == 'sprite' ? makeSprite(node) : makeBox(node);
					if (spr == null) continue;
					game.add(spr);
					sprites.set(node.name, spr);
					game.variables.set(node.name, spr);
				case 'boyfriend':
					game.add(game.boyfriendGroup);
					applyCharNode(game.boyfriendGroup, node);
				case 'girlfriend':
					game.add(game.gfGroup);
					applyCharNode(game.gfGroup, node);
				case 'dad':
					game.add(game.dadGroup);
					applyCharNode(game.dadGroup, node);
				case 'character':
					// el lugar de un personaje con su nombre: una marca que no se ve, para saber en qué capa va
					var mark:FlxObject = new FlxObject(node.x, node.y);
					mark.active = mark.visible = false;
					game.add(mark);
					spots.set(node.name, new CodenameSpot(node.name, node, mark));
			}
		}
		spots.set('boyfriend', new CodenameSpot('boyfriend', roleNode('boyfriend'), game.boyfriendGroup));
		spots.set('girlfriend', new CodenameSpot('girlfriend', roleNode('girlfriend'), game.gfGroup));
		spots.set('dad', new CodenameSpot('dad', roleNode('dad'), game.dadGroup));
	}

	/** Cada cuántos beats baila un sprite `type="beat"` (`interval`) y su desfase (`offset`). */
	public function beatField(sprite:FlxSprite, field:String, fallback:Dynamic):Dynamic
	{
		for (entry in beatSprites)
			if (entry.sprite == sprite) return Reflect.field(entry, field);
		return fallback;
	}

	public function setBeatField(sprite:FlxSprite, field:String, value:Dynamic):Void
		for (entry in beatSprites)
			if (entry.sprite == sprite && (field != 'interval' || value > 0)) Reflect.setField(entry, field, value);

	function applyCharNode(group:FlxSpriteGroup, node:Dynamic):Void
	{
		group.scrollFactor.set(node.scrollX, node.scrollY);
		if (node.alpha != null) group.alpha = node.alpha;
	}

	function makeSprite(node:Dynamic):FlxSprite
	{
		var path:String = node.sprite;
		#if FLUX_CODENAME_SCRIPTS
		if (Paths.fileExists('images/$path/Animation.json', TEXT)) return makeAtlas(node); // un atlas de Animate
		#end
		var folder:String = null;
		var base:CodenameBase.CodenameBaseFile = Paths.fileExists('images/$path.png', IMAGE) ? null : CodenameBase.image(path);
		if (base != null) // una imagen de las que Codename trae de fábrica
		{
			path = base.key;
			folder = base.folder;
		}
		var spr:ModchartSprite = new ModchartSprite(node.x, node.y);
		var atlas:Bool = Paths.fileExists('images/$path.xml', TEXT, false, folder) || Paths.fileExists('images/$path.txt', TEXT, false, folder)
			|| Paths.fileExists('images/$path.json', TEXT, false, folder);
		if (atlas) spr.frames = Paths.getAtlas(path, folder);
		else
		{
			var graphic = Paths.image(path, folder);
			if (graphic == null)
			{
				trace('[SK Codename] falta la imagen $path del escenario $id');
				return null;
			}
			spr.loadGraphic(graphic);
		}
		spr.antialiasing = ClientPrefs.data.antialiasing && node.antialiasing != false;

		var scaleX:Float = node.scaleX;
		var scaleY:Float = node.scaleY;
		var anims:Array<Dynamic> = node.anims;
		var names:Array<String> = [];
		var forced:Array<Bool> = [];
		for (anim in anims)
		{
			var indices:Array<Int> = anim.indices;
			if (indices != null && indices.length > 0)
			{
				if (anim.prefix == null) spr.animation.add(anim.name, indices, anim.fps, anim.loop);
				else spr.animation.addByIndices(anim.name, anim.prefix, indices, '', anim.fps, anim.loop);
			}
			else if (anim.prefix != null) spr.animation.addByPrefix(anim.name, anim.prefix, anim.fps, anim.loop);
			if (!spr.animation.exists(anim.name)) continue;
			// en Codename los offsets se escalan con el sprite
			spr.addOffset(anim.name, anim.x * scaleX, anim.y * scaleY);
			names.push(anim.name);
			forced.push(anim.forced != false); // en Codename las del beat se fuerzan salvo forced="false"
		}
		if (names.length == 0 && atlas && spr.frames != null && spr.frames.frames.length > 1)
		{
			spr.animation.add('idle', [for (i in 0...spr.frames.frames.length) i], 24, node.animType == 'loop');
			names.push('idle');
			forced.push(true);
		}

		switch (node.animType)
		{
			case 'loop':
				// Codename la arranca al agregarla: queda la última
				if (names.length > 0) spr.playAnim(names[names.length - 1], true);
			case 'beat':
				if (names.length > 0)
				{
					addBeat(spr, node, names, forced);
					spr.playAnim(names[0], true);
				}
		}

		spr.scrollFactor.set(node.scrollX, node.scrollY);
		spr.scale.set(scaleX, scaleY);
		if (node.graphicSize != null) spr.setGraphicSize(node.graphicSize, node.graphicSize);
		if (node.flipX != null) spr.flipX = node.flipX;
		if (node.flipY != null) spr.flipY = node.flipY;
		if (node.updateHitbox == true)
		{
			var offsets:Array<Float> = spr.animOffsets.get(spr.animation.name);
			spr.updateHitbox();
			// (el offset de cada animación se suma a este: en Codename van aparte)
			for (own in spr.animOffsets)
			{
				own[0] += spr.offset.x;
				own[1] += spr.offset.y;
			}
			if (offsets != null) spr.offset.set(offsets[0], offsets[1]);
		}
		applyCommon(spr, node);
		return spr;
	}

	#if FLUX_CODENAME_SCRIPTS
	/** Un sprite hecho con Adobe Animate (una carpeta con Animation.json). */
	function makeAtlas(node:Dynamic):FlxSprite
	{
		var spr:CodenameObjects.CodenameSprite = new CodenameObjects.CodenameSprite(node.x, node.y, node.sprite);
		spr.antialiasing = ClientPrefs.data.antialiasing && node.antialiasing != false;
		spr.scale.set(node.scaleX, node.scaleY);
		spr.scrollFactor.set(node.scrollX, node.scrollY);
		var names:Array<String> = [];
		var forced:Array<Bool> = [];
		for (anim in (node.anims : Array<Dynamic>))
		{
			if (anim.prefix == null) continue;
			spr.addAnim(anim.name, anim.prefix, anim.fps, anim.loop, null, anim.indices, anim.x, anim.y, null, anim.label);
			if (!spr.animation.exists(anim.name)) continue;
			names.push(anim.name);
			forced.push(anim.forced != false);
		}
		if (names.length > 0)
		{
			if (node.animType == 'beat') addBeat(spr, node, names, forced);
			if (node.animType != 'none') spr.playAnim(names[node.animType == 'beat' ? 0 : names.length - 1], true, 'DANCE');
		}
		if (node.flipX != null) spr.flipX = node.flipX;
		if (node.flipY != null) spr.flipY = node.flipY;
		if (node.updateHitbox == true) spr.updateHitbox();
		applyCommon(spr, node);
		return spr;
	}
	#end

	function addBeat(spr:FlxSprite, node:Dynamic, names:Array<String>, forced:Array<Bool>):Void
		beatSprites.push({
			sprite: spr,
			anims: names,
			forced: forced,
			interval: node.beatInterval,
			offset: node.beatOffset,
			skipNegative: node.skipNegativeBeats == true,
			count: 0
		});

	function makeBox(node:Dynamic):FlxSprite
	{
		var spr:FlxSprite = new FlxSprite(node.x, node.y);
		spr.makeGraphic(Std.int(Math.max(1, node.width)), Std.int(Math.max(1, node.height)), FlxColor.WHITE);
		spr.scrollFactor.set(node.scrollX, node.scrollY);
		applyCommon(spr, node);
		return spr;
	}

	function applyCommon(spr:FlxSprite, node:Dynamic):Void
	{
		if (node.alpha != null) spr.alpha = node.alpha;
		if (node.angle != null) spr.angle = node.angle;
		if (node.color != null)
		{
			var color:Null<FlxColor> = FlxColor.fromString(node.color);
			if (color != null) spr.color = color;
		}
		if (node.blend != null) spr.blend = LuaUtils.blendModeFromString(node.blend);
		var props:Array<Dynamic> = node.properties;
		if (props != null)
			for (prop in props)
			{
				try
				{
					setProperty(spr, prop.name, CodenameData.propertyValue(prop.type, prop.value));
				}
				catch (e:Dynamic)
				{
					trace('[SK Codename] no se pudo poner ${prop.name} en ${node.name}: $e');
				}
			}
	}

	/** Pone una propiedad (también con puntos: "scale.x"). */
	static function setProperty(target:Dynamic, name:String, value:Dynamic):Void
	{
		var parts:Array<String> = name.split('.');
		for (i in 0...parts.length - 1)
		{
			target = Reflect.getProperty(target, parts[i]);
			if (target == null) return;
		}
		Reflect.setProperty(target, parts[parts.length - 1], value);
	}

	override function createPost()
	{
		// startCamPosX / startCamPosY: dónde arranca la cámara
		if (data.startCamX != null || data.startCamY != null)
		{
			camFollow.setPosition(data.startCamX != null ? data.startCamX : camFollow.x, data.startCamY != null ? data.startCamY : camFollow.y);
			FlxG.camera.snapToTarget();
		}
	}

	override function beatHit()
	{
		for (entry in beatSprites)
		{
			if (entry.skipNegative && curBeat < 0) continue;
			var interval:Int = entry.interval;
			var offset:Int = entry.offset;
			if ((curBeat + offset) % interval != 0) continue;
			var names:Array<String> = entry.anims;
			var count:Int = entry.count;
			entry.count = count + 1;
			var index:Int = count % names.length;
			var spr:FlxSprite = entry.sprite;
			if (!spr.exists) continue;
			#if FLUX_CODENAME_SCRIPTS
			if (CodenameNames.isLocked(spr)) continue;
			if (Std.isOfType(spr, CodenameObjects.CodenameSprite))
			{
				(cast spr : CodenameObjects.CodenameSprite).playAnim(names[index], entry.forced[index] != false, 'DANCE');
				continue;
			}
			#end
			(cast spr : ModchartSprite).playAnim(names[index], entry.forced[index] != false);
		}
	}

	override function destroy()
	{
		if (current == this) current = null;
		beatSprites = [];
		super.destroy();
	}
}

/** El lugar de un personaje en el escenario: su posición (`node`, ver `CodenameData.stage`) y su capa. */
class CodenameSpot
{
	public var name(default, null):String;
	public var node(default, null):Dynamic;

	/** El grupo de Psych, o la marca que no se ve. */
	public var layer(default, null):FlxBasic;

	/** Cuántos personajes de más hay delante del de siempre. */
	var count:Int = 0;

	public function new(name:String, node:Dynamic, layer:FlxBasic)
	{
		this.name = name;
		this.node = node;
		this.layer = layer;
	}

	/** Pone un personaje de más: delante de los que ya están en este lugar. */
	public function insert(game:PlayState, object:FlxBasic):Void
	{
		var at:Int = game.members.indexOf(layer);
		if (at < 0) game.add(object);
		else if (Std.isOfType(layer, FlxSpriteGroup)) game.insert(at + 1 + count++, object);
		else game.insert(at, object);
	}

	/** Trae a esta capa a un personaje de siempre. */
	public function replace(game:PlayState, object:FlxBasic):Void
	{
		if (object == layer || game.members.indexOf(layer) < 0) return;
		game.remove(object, true);
		game.insert(game.members.indexOf(layer), object);
	}
}
#end
