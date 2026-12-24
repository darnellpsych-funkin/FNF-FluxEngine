package flux.scripting;

#if GDSCRIPT_ALLOWED
import flixel.FlxBasic;
import flixel.FlxCamera;
import flixel.FlxG;
import flixel.FlxObject;
import flixel.FlxSprite;
import flixel.graphics.FlxGraphic;
import flixel.graphics.frames.FlxFramesCollection;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.group.FlxSpriteGroup;
import flixel.input.keyboard.FlxKey;
import flixel.math.FlxPoint;
import flixel.math.FlxPoint.FlxBasePoint;
import flixel.sound.FlxSound;
import flixel.text.FlxText;
import flixel.tweens.FlxTween;
import flixel.util.FlxColor;
import flixel.util.FlxTimer;
import flux.langs.gdscript.GdClass;
import flux.langs.gdscript.GdHost;
import flux.langs.gdscript.GdInput;
import flux.langs.gdscript.GdInterp;
import flux.langs.gdscript.GdKeys;
import flux.langs.gdscript.GdLib;
import flux.langs.gdscript.GdNodes;
import flux.langs.gdscript.GdOps;
import flux.langs.gdscript.GdParser;
import flux.langs.gdscript.GdTree;
import flux.langs.gdscript.GdValues;
import haxe.ds.ObjectMap;

using StringTools;

/** Sprite2D, AnimatedSprite2D y TextureRect. */
class FluxGDSprite extends FlxSprite
{
	/** `position` es el centro, como en un Sprite2D */
	public var centered:Bool;

	public var hframes:Int = 1;
	public var vframes:Int = 1;

	/** El que se cortó con hframes y vframes */
	public var sheet:FlxGraphic = null;

	/** Sprite2D, AnimatedSprite2D o TextureRect */
	public var kind(default, null):String;

	public function new(kind:String)
	{
		super();
		this.kind = kind;
		centered = kind != 'TextureRect';
		antialiasing = FluxGDHooks.antialiasing();
	}

	override public function draw():Void
		if (frames != null) // sin imagen, Flixel mostraría su logo
			super.draw();
}

/** ColorRect: un rectángulo liso. */
class FluxGDRect extends FlxSprite
{
	public var boxWidth(default, null):Float = 0;
	public var boxHeight(default, null):Float = 0;
	public var stretch(default, null):FlxPoint = new FlxPoint(1, 1);

	public function new()
	{
		super();
		makeGraphic(1, 1, FlxColor.WHITE);
		resize(0, 0);
	}

	public function resize(width:Float, height:Float):Void
	{
		boxWidth = width;
		boxHeight = height;
		scale.set(width * stretch.x, height * stretch.y);
		updateHitbox();
	}

	public function setStretch(x:Float, y:Float):Void
	{
		stretch.set(x, y);
		resize(boxWidth, boxHeight);
	}
}

/** Label: guarda el texto entero, para mostrarlo de a poco (visible_ratio). */
class FluxGDLabel extends FlxText
{
	public var fullText(default, set):String = '';

	/** Cuántas letras se ven; -1: todas */
	public var visibleCharacters(default, set):Int = -1;

	public var boxHeight:Float = 0;
	public var wrap:Bool = false;
	public var ready:Bool = false;

	public function new()
	{
		super(0, 0, 0, '', 16);
		setFormat(FluxGDHooks.defaultFont(), 16, FlxColor.WHITE);
		ready = true;
	}

	function set_fullText(value:String):String
	{
		fullText = value;
		refresh();
		return value;
	}

	function set_visibleCharacters(value:Int):Int
	{
		if (visibleCharacters != value)
		{
			visibleCharacters = value;
			refresh();
		}
		return value;
	}

	function refresh():Void
		text = visibleCharacters < 0 || visibleCharacters >= fullText.length ? fullText : fullText.substr(0, visibleCharacters);
}

/** Node2D, Control y CanvasLayer: algo que tiene otros adentro. */
class FluxGDGroup extends FlxSpriteGroup
{
	/** CanvasLayer: 1 es el HUD */
	public var layer:Int = 0;

	public var isLayer:Bool = false;
	public var boxWidth:Float = 0;
	public var boxHeight:Float = 0;
}

/** Dónde quedó puesto un nodo. */
private class FluxGDPlace
{
	public var interp:GdInterp;
	public var obj:FlxBasic;

	/** El nodo: el objeto, o el del script que lo tiene */
	public var child:Dynamic;

	public var node:GdNode;

	/** El grupo en el que está */
	public var group:FlxTypedGroup<Dynamic> = null;

	public var spriteGroup:FlxSpriteGroup = null;

	/** Si está suelto en el juego: el estado (o el substate) */
	public var base:FlxTypedGroup<FlxBasic> = null;

	/** Lo puso el script (si no, ya estaba en el juego y no se destruye) */
	public var owned:Bool = true;

	/** Sigue a un sprite que no es un grupo: cómo estaba en el cuadro anterior */
	public var follows:FlxObject = null;

	public var lastX:Float = 0;
	public var lastY:Float = 0;
	public var lastVisible:Bool = true;
	public var lastAlpha:Float = 1;

	/** El nombre con el que lo ven los otros scripts ($nombre, getProperty) */
	public var tag:String = null;

	public function new(interp:GdInterp, obj:FlxBasic, child:Dynamic, node:GdNode)
	{
		this.interp = interp;
		this.obj = obj;
		this.child = child;
		this.node = node;
	}
}

/**
 * GDScript con Flixel: los nodos de Godot hechos con los objetos del juego, los nombres de Godot (`position`,
 * `modulate`, `flip_h`...) en cualquier FlxSprite, el teclado y los archivos.
 *
 * Es igual en los tres engines de Flux; lo que cambia en cada uno está en FluxGDHooks.
 */
class FluxGDNodes extends GdPlatform
{
	static var instance:FluxGDNodes = null;

	/** Conecta GDScript con el juego (una sola vez). */
	public static function init():Void
	{
		if (instance != null)
			return;
		FluxGDHooks.init();
		instance = new FluxGDNodes();
		GdHost.platform = instance;
	}

	var classes:Map<String, GdNodeClass> = new Map();
	var places:ObjectMap<FlxBasic, FluxGDPlace> = new ObjectMap();

	function new()
	{
		super();
		installClasses();
	}

	// ---------- clases ----------

	function add(name:String, parents:Array<String>, ?make:(interp:GdInterp, args:Array<Dynamic>) -> Dynamic, ?match:(v:Dynamic) -> Bool):GdNodeClass
	{
		var cls:GdNodeClass = new GdNodeClass(name, parents, make, match);
		classes.set(name, cls);
		return cls;
	}

	function installClasses():Void
	{
		var item:Array<String> = ['CanvasItem', 'Node', 'Object'];
		var node2D:Array<String> = ['Node2D'].concat(item);
		var control:Array<String> = ['Control'].concat(item);
		function isSprite(v:Dynamic):Bool
			return Std.isOfType(v, FlxSprite);

		add('CanvasItem', ['Node', 'Object'], null, function(v) return Std.isOfType(v, FlxObject));
		add('Node2D', item, function(_, _) return new FluxGDGroup(), function(v) return isSprite(v) && !Std.isOfType(v, FlxText) && !Std.isOfType(v, FluxGDRect));
		add('Sprite2D', node2D, function(_, args) return spriteOf(new FluxGDSprite('Sprite2D'), args),
			function(v) return isSprite(v) && !Std.isOfType(v, FlxText) && !Std.isOfType(v, FlxSpriteGroup) && !Std.isOfType(v, FluxGDRect));
		classes.set('Sprite', classes.get('Sprite2D')); // (Godot 3)
		add('AnimatedSprite2D', node2D, function(_, args) return spriteOf(new FluxGDSprite('AnimatedSprite2D'), args), function(v) return isSprite(v)
			&& (v : FlxSprite).animation != null
			&& (v : FlxSprite).animation.getNameList().length > 0);
		classes.set('AnimatedSprite', classes.get('AnimatedSprite2D'));
		var controlClass:GdNodeClass = add('Control', item, function(_, _) return new FluxGDGroup(),
			function(v) return Std.isOfType(v, FlxText) || Std.isOfType(v, FluxGDRect) || Std.isOfType(v, FluxGDGroup));
		for (name => value in ['MOUSE_FILTER_STOP' => 0, 'MOUSE_FILTER_PASS' => 1, 'MOUSE_FILTER_IGNORE' => 2])
			controlClass.statics.set(name, value);
		add('Label', control, function(_, _) return new FluxGDLabel(), function(v) return Std.isOfType(v, FlxText));
		add('RichTextLabel', control, function(_, _) return new FluxGDLabel(), function(v) return Std.isOfType(v, FluxGDLabel));
		add('ColorRect', control, function(_, _) return new FluxGDRect(), function(v) return Std.isOfType(v, FluxGDRect));
		add('TextureRect', control, function(_, args) return spriteOf(new FluxGDSprite('TextureRect'), args), function(v) return Std.isOfType(v, FluxGDSprite));
		add('CanvasLayer', ['Node', 'Object'], function(_, _) {
			var layer:FluxGDGroup = new FluxGDGroup();
			layer.isLayer = true;
			setLayer(layer, 1);
			return layer;
		}, function(v) return Std.isOfType(v, FluxGDGroup) && (v : FluxGDGroup).isLayer);
		add('AudioStreamPlayer', ['Node', 'Object'], function(_, _) return new FluxGDAudio('AudioStreamPlayer'),
			function(v) return Std.isOfType(v, FluxGDAudio) || Std.isOfType(v, FlxSound));
		add('AudioStreamPlayer2D', node2D, function(_, _) return new FluxGDAudio('AudioStreamPlayer2D'), function(v) return Std.isOfType(v, FluxGDAudio));
		add('LabelSettings', ['Resource', 'RefCounted', 'Object'], function(_, _) return new FluxGDLabelSettings(),
			function(v) return Std.isOfType(v, FluxGDLabelSettings));
		add('Texture2D', ['Resource', 'RefCounted', 'Object'], null, function(v) return Std.isOfType(v, FlxGraphic));
		add('AudioStream', ['Resource', 'RefCounted', 'Object'], null, function(v) return Std.isOfType(v, openfl.media.Sound));
		add('Font', ['Resource', 'RefCounted', 'Object'], null, function(v) return Std.isOfType(v, String));
		classes.set('Texture', classes.get('Texture2D'));
		classes.set('FontFile', classes.get('Font'));
	}

	/** Lo que tiene Godot y acá no, con lo que se usa en vez de eso. */
	static function instead(name:String):String
	{
		return switch (name)
		{
			case 'Camera2D' | 'Camera': 'la cámara de la canción es camGame (camGame.zoom, camGame.shake(0.01, 0.2)...)';
			case 'AnimationPlayer' | 'AnimationTree': 'para animar está create_tween()';
			case 'CPUParticles2D' | 'GPUParticles2D' | 'Particles2D': 'se pueden crear varios Sprite2D y moverlos en _process()';
			case 'VideoStreamPlayer' | 'VideoPlayer': 'para los videos está startVideo("nombre")';
			case 'Area2D' | 'CollisionShape2D' | 'CharacterBody2D' | 'KinematicBody2D' | 'RigidBody2D' | 'StaticBody2D' | 'RayCast2D':
				'no hay física; para saber si dos cosas se tocan está Rect2.intersects() o objeto.overlaps(otro)';
			case 'Button' | 'TextureButton' | 'LineEdit' | 'CheckBox' | 'ProgressBar' | 'Panel' | 'VBoxContainer' | 'HBoxContainer':
				'de la interfaz de Godot están Label, ColorRect, TextureRect y Control';
			case 'Line2D' | 'Polygon2D': 'está ColorRect, o un Sprite2D con una imagen';
			case 'TileMap' | 'TileMapLayer' | 'Path2D' | 'PathFollow2D' | 'ParallaxBackground' | 'ParallaxLayer':
				'para que un fondo se mueva más lento está sprite.scrollFactor.set(0.5, 0.5)';
			case 'Node3D' | 'Spatial' | 'MeshInstance3D' | 'Camera3D' | 'Sprite3D': 'para el 3D está make3DScene (FoxLite)';
			default: null;
		}
	}

	override public function findClass(name:String):Dynamic
	{
		var cls:GdNodeClass = classes.get(name);
		if (cls != null)
			return cls;
		var found:Dynamic = FluxGDHooks.resolveClass(name);
		if (found == null)
		{
			var other:String = instead(name);
			if (other != null)
				throw '"$name" de Godot no está en este juego: $other';
		}
		return found;
	}

	static function spriteOf(sprite:FluxGDSprite, args:Array<Dynamic>):FluxGDSprite
	{
		// Sprite2D.new("fondo") no es de Godot, pero ahorra dos líneas
		if (args.length > 0 && args[0] != null)
			setTexture(sprite, args[0]);
		return sprite;
	}

	// ---------- valores ----------

	override public function vectorToHaxe(v:GdVector2):Dynamic
		return FlxPoint.get(v.x, v.y);

	override public function toVector(v:Dynamic):GdVector2
	{
		if (!Std.isOfType(v, FlxBasePoint))
			return null;
		var point:FlxPoint = v;
		return new GdVector2(point.x, point.y, false, point);
	}

	override public function setVector(point:Dynamic, v:GdVector2):Void
		(point : FlxPoint).set(v.x, v.y);

	/** El color que entiende GDScript de un FlxColor sin transparencia. */
	static function colorOf(rgb:Int, alpha:Float):GdColor
		return new GdColor(((rgb >> 16) & 0xFF) / 255, ((rgb >> 8) & 0xFF) / 255, (rgb & 0xFF) / 255, alpha);

	static function toColor(v:Dynamic):GdColor
	{
		if (Std.isOfType(v, GdColor))
			return cast v;
		if (GdOps.isNumber(v))
			return colorOf(GdOps.toInt(v), 1);
		var made:GdColor = GdOps.isString(v) ? GdColor.parse(v) : null;
		if (made == null)
			throw 'Acá va un Color (hay ${GdOps.typeName(v)})';
		return made;
	}

	static function toPoint(v:Dynamic, what:String):GdVector2
	{
		if (Std.isOfType(v, GdVector2))
			return cast v;
		throw '$what es un Vector2 (hay ${GdOps.typeName(v)})';
	}

	// ---------- campos de Godot ----------

	/** Dónde está de verdad (en un Sprite2D, el centro). */
	static function globalOf(obj:FlxObject):GdVector2
	{
		if (Std.isOfType(obj, FluxGDSprite) && (cast obj : FluxGDSprite).centered)
		{
			var sprite:FluxGDSprite = cast obj;
			return new GdVector2(sprite.x + sprite.origin.x - sprite.offset.x, sprite.y + sprite.origin.y - sprite.offset.y);
		}
		return new GdVector2(obj.x, obj.y);
	}

	static function moveTo(obj:FlxObject, x:Float, y:Float):Void
	{
		var now:GdVector2 = globalOf(obj);
		obj.setPosition(obj.x + x - now.x, obj.y + y - now.y);
	}

	/** El objeto del juego del padre de un nodo, si la posición es relativa a él. */
	function parentOf(obj:FlxBasic):FlxObject
	{
		var place:FluxGDPlace = places.get(obj);
		if (place == null)
			return null;
		return place.follows != null ? place.follows : place.spriteGroup;
	}

	static function curAnim(sprite:FlxSprite):flixel.animation.FlxAnimation
		return sprite.animation != null ? sprite.animation.curAnim : null;

	override public function godotFirst(name:String):Bool
	{
		return switch (name)
		{
			case 'frame' | 'color' | 'size' | 'scale' | 'text' | 'layer': true;
			default: false;
		}
	}

	override public function extraField(obj:Dynamic, name:String):Dynamic
	{
		if (!Std.isOfType(obj, FlxObject))
			return Std.isOfType(obj, FlxCamera) ? cameraField(cast obj, name) : GdValue.NONE;
		var object:FlxObject = cast obj;
		switch (name)
		{
			case 'position' | 'global_position':
				var at:GdVector2 = globalOf(object);
				var parent:FlxObject = name == 'position' ? parentOf(object) : null;
				if (parent == null)
					return at;
				var from:GdVector2 = globalOf(parent);
				return new GdVector2(at.x - from.x, at.y - from.y);
			case 'rotation' | 'global_rotation':
				return object.angle * Math.PI / 180;
			case 'rotation_degrees' | 'global_rotation_degrees':
				return object.angle;
			case 'size':
				if (Std.isOfType(obj, FluxGDRect))
					return new GdVector2((obj : FluxGDRect).boxWidth, (obj : FluxGDRect).boxHeight);
				if (Std.isOfType(obj, FluxGDGroup) && (obj : FluxGDGroup).boxWidth > 0)
					return new GdVector2((obj : FluxGDGroup).boxWidth, (obj : FluxGDGroup).boxHeight);
				if (Std.isOfType(obj, FlxText) && !Std.isOfType(obj, FluxGDLabel)) // el tamaño de la letra, como siempre
					return GdValue.NONE;
				return new GdVector2(object.width, object.height);
			case 'top_level' | 'show_behind_parent':
				return false;
			default:
		}
		if (!Std.isOfType(obj, FlxSprite))
			return GdValue.NONE;
		var sprite:FlxSprite = cast obj;
		if (Std.isOfType(obj, FlxText))
		{
			var value:Dynamic = labelField(cast obj, name);
			if (value != GdValue.NONE)
				return value;
		}
		switch (name)
		{
			case 'modulate' | 'self_modulate' | 'color':
				return colorOf(sprite.color, sprite.alpha);
			case 'flip_h':
				return sprite.flipX;
			case 'flip_v':
				return sprite.flipY;
			case 'global_scale':
				return new GdVector2(sprite.scale.x, sprite.scale.y);
			case 'scale':
				return Std.isOfType(obj, FluxGDRect) ? new GdVector2((obj : FluxGDRect).stretch.x, (obj : FluxGDRect).stretch.y) : GdValue.NONE;
			case 'pivot_offset':
				return toVector(sprite.origin);
			case 'texture':
				return sprite.graphic;
			case 'sprite_frames':
				return sprite.frames;
			case 'frame':
				var anim = curAnim(sprite);
				return anim != null ? anim.curFrame : sprite.animation != null ? sprite.animation.frameIndex : 0;
			case 'speed_scale':
				return sprite.animation != null ? sprite.animation.timeScale : 1;
			case 'centered':
				return Std.isOfType(obj, FluxGDSprite) && (obj : FluxGDSprite).centered;
			case 'hframes' if (Std.isOfType(obj, FluxGDSprite)):
				return (obj : FluxGDSprite).hframes;
			case 'vframes' if (Std.isOfType(obj, FluxGDSprite)):
				return (obj : FluxGDSprite).vframes;
			case 'layer' if (Std.isOfType(obj, FluxGDGroup)):
				return (obj : FluxGDGroup).layer;
			default:
				return GdValue.NONE;
		}
	}

	static function labelField(text:FlxText, name:String):Dynamic
	{
		var own:FluxGDLabel = Std.isOfType(text, FluxGDLabel) ? cast text : null;
		return switch (name)
		{
			case 'text' if (own != null): own.fullText;
			case 'visible_characters' if (own != null): own.visibleCharacters;
			case 'visible_ratio' if (own != null):
				own.visibleCharacters < 0 || own.fullText.length == 0 ? 1.0 : own.visibleCharacters / own.fullText.length;
			case 'horizontal_alignment' | 'align':
				switch (text.alignment)
				{
					case CENTER: 1;
					case RIGHT: 2;
					case JUSTIFY: 3;
					default: 0;
				}
			case 'autowrap_mode' if (own != null): own.wrap ? 2 : 0;
			case 'font_size': text.size;
			case 'custom_minimum_size': new GdVector2(text.fieldWidth, own != null ? own.boxHeight : 0);
			default: GdValue.NONE;
		}
	}

	static function cameraField(camera:FlxCamera, name:String):Dynamic
	{
		return switch (name)
		{
			case 'position' | 'global_position': new GdVector2(camera.scroll.x + camera.width / 2, camera.scroll.y + camera.height / 2);
			case 'rotation': camera.angle * Math.PI / 180;
			case 'rotation_degrees': camera.angle;
			case 'offset': new GdVector2(camera.x, camera.y);
			default: GdValue.NONE;
		}
	}

	override public function setExtraField(obj:Dynamic, name:String, value:Dynamic):Bool
	{
		if (Std.isOfType(obj, FlxCamera))
		{
			var camera:FlxCamera = cast obj;
			switch (name)
			{
				case 'position' | 'global_position':
					var v:GdVector2 = toPoint(value, name);
					camera.scroll.set(v.x - camera.width / 2, v.y - camera.height / 2);
				case 'rotation':
					camera.angle = GdOps.toFloat(value) * 180 / Math.PI;
				case 'rotation_degrees':
					camera.angle = GdOps.toFloat(value);
				case 'offset':
					var v:GdVector2 = toPoint(value, name);
					camera.setPosition(v.x, v.y);
				default:
					return false;
			}
			return true;
		}
		if (!Std.isOfType(obj, FlxObject))
			return false;
		var object:FlxObject = cast obj;
		switch (name)
		{
			case 'position' | 'global_position':
				var v:GdVector2 = toPoint(value, name);
				var parent:FlxObject = name == 'position' ? parentOf(object) : null;
				var from:GdVector2 = parent != null ? globalOf(parent) : null;
				moveTo(object, v.x + (from != null ? from.x : 0), v.y + (from != null ? from.y : 0));
				return true;
			case 'rotation' | 'global_rotation':
				object.angle = GdOps.toFloat(value) * 180 / Math.PI;
				return true;
			case 'rotation_degrees' | 'global_rotation_degrees':
				object.angle = GdOps.toFloat(value);
				return true;
			case 'size' | 'custom_minimum_size':
				return resize(object, value);
			default:
		}
		if (!Std.isOfType(obj, FlxSprite))
			return false;
		var sprite:FlxSprite = cast obj;
		if (Std.isOfType(obj, FlxText) && setLabelField(cast obj, name, value))
			return true;
		switch (name)
		{
			case 'modulate' | 'self_modulate' | 'color':
				if (name == 'color' && !Std.isOfType(obj, FluxGDRect)) // el de Flixel no cambia la transparencia
				{
					sprite.color = GdOps.isNumber(value) ? GdOps.toInt(value) : toColor(value).toInt();
					return true;
				}
				var color:GdColor = toColor(value);
				sprite.color = color.toInt();
				sprite.alpha = color.a;
			case 'flip_h':
				sprite.flipX = GdOps.truthy(value);
			case 'flip_v':
				sprite.flipY = GdOps.truthy(value);
			case 'global_scale':
				var v:GdVector2 = toPoint(value, name);
				sprite.scale.set(v.x, v.y);
			case 'scale':
				if (!Std.isOfType(obj, FluxGDRect))
					return false;
				var v:GdVector2 = toPoint(value, name);
				(obj : FluxGDRect).setStretch(v.x, v.y);
			case 'pivot_offset':
				var v:GdVector2 = toPoint(value, name);
				sprite.origin.set(v.x, v.y);
			case 'texture' | 'sprite_frames':
				setTexture(sprite, value);
			case 'frame':
				var anim = curAnim(sprite);
				if (anim != null)
					anim.curFrame = GdOps.toInt(value);
				else
					sprite.animation.frameIndex = GdOps.toInt(value);
			case 'speed_scale':
				sprite.animation.timeScale = GdOps.toFloat(value);
			case 'centered' if (Std.isOfType(obj, FluxGDSprite)):
				setCentered(cast obj, GdOps.truthy(value));
			case 'hframes' | 'vframes' if (Std.isOfType(obj, FluxGDSprite)):
				var own:FluxGDSprite = cast obj;
				if (name == 'hframes')
					own.hframes = GdOps.toInt(value);
				else
					own.vframes = GdOps.toInt(value);
				if (own.sheet != null)
					setTexture(own, own.sheet);
			case 'layer' if (Std.isOfType(obj, FluxGDGroup)):
				setLayer(cast obj, GdOps.toInt(value));
			case 'top_level' | 'show_behind_parent' | 'mouse_filter' | 'texture_filter' | 'focus_mode' | 'process_mode' | 'z_as_relative':
			default:
				return false;
		}
		return true;
	}

	static function resize(object:FlxObject, value:Dynamic):Bool
	{
		if (Std.isOfType(object, FlxText) && !Std.isOfType(object, FluxGDLabel))
			return false;
		var v:GdVector2 = toPoint(value, 'size');
		if (Std.isOfType(object, FluxGDRect))
			(cast object : FluxGDRect).resize(v.x, v.y);
		else if (Std.isOfType(object, FluxGDLabel))
		{
			(cast object : FluxGDLabel).fieldWidth = v.x;
			(cast object : FluxGDLabel).boxHeight = v.y;
		}
		else if (Std.isOfType(object, FluxGDGroup))
		{
			(cast object : FluxGDGroup).boxWidth = v.x;
			(cast object : FluxGDGroup).boxHeight = v.y;
		}
		else if (Std.isOfType(object, FlxSprite))
		{
			var sprite:FlxSprite = cast object;
			var at:GdVector2 = globalOf(sprite);
			sprite.setGraphicSize(v.x, v.y);
			sprite.updateHitbox();
			moveTo(sprite, at.x, at.y);
		}
		else
			object.setSize(v.x, v.y);
		return true;
	}

	static function setLabelField(text:FlxText, name:String, value:Dynamic):Bool
	{
		var own:FluxGDLabel = Std.isOfType(text, FluxGDLabel) ? cast text : null;
		switch (name)
		{
			case 'text' if (own != null):
				own.fullText = GdOps.str(value);
			case 'bbcode_text' if (own != null):
				own.fullText = ~/\[\/?[a-z_]+(=[^\]]*)?\]/g.replace(GdOps.str(value), '');
			case 'bbcode_enabled' | 'fit_content' | 'clip_text' | 'vertical_alignment' | 'valign':
			case 'visible_characters' if (own != null):
				own.visibleCharacters = GdOps.toInt(value);
			case 'visible_ratio' if (own != null):
				var ratio:Float = GdOps.toFloat(value);
				own.visibleCharacters = ratio >= 1 ? -1 : Std.int(own.fullText.length * (ratio < 0 ? 0 : ratio));
			case 'horizontal_alignment' | 'align':
				text.alignment = switch (GdOps.toInt(value))
				{
					case 1: CENTER;
					case 2: RIGHT;
					case 3: JUSTIFY;
					default: LEFT;
				}
			case 'autowrap_mode' if (own != null):
				own.wrap = GdOps.toInt(value) != 0;
			case 'font_size':
				text.size = GdOps.toInt(value);
			case 'label_settings':
				if (Std.isOfType(value, FluxGDLabelSettings))
					(cast value : FluxGDLabelSettings).applyTo(text);
			case 'font':
				text.font = FluxGDHooks.font(GdOps.str(value));
			default:
				return false;
		}
		return true;
	}

	static function setLayer(group:FluxGDGroup, layer:Int):Void
	{
		group.layer = layer;
		var camera:FlxCamera = FluxGDHooks.layerCamera(layer);
		group.cameras = camera != null ? [camera] : null;
		if (layer > 0)
			group.scrollFactor.set(0, 0);
	}

	static function setCentered(sprite:FluxGDSprite, centered:Bool):Void
	{
		if (sprite.centered == centered)
			return;
		var at:GdVector2 = globalOf(sprite);
		sprite.centered = centered;
		if (centered)
			sprite.centerOrigin();
		else
			sprite.origin.set(0, 0); // se agranda y gira desde la esquina
		moveTo(sprite, at.x, at.y);
	}

	/** Le pone una imagen (o un atlas) sin moverlo. */
	static function setTexture(sprite:FlxSprite, value:Dynamic):Void
	{
		if (GdOps.isString(value))
			value = FluxGDHooks.texture(value);
		var at:GdVector2 = globalOf(sprite);
		var own:FluxGDSprite = Std.isOfType(sprite, FluxGDSprite) ? cast sprite : null;
		if (value == null)
		{
			if (own != null)
			{
				own.sheet = null;
				own.frames = null;
			}
			return;
		}
		if (Std.isOfType(value, FlxGraphic))
		{
			var graphic:FlxGraphic = cast value;
			if (own != null && (own.hframes > 1 || own.vframes > 1))
				sprite.loadGraphic(graphic, true, Std.int(graphic.width / own.hframes), Std.int(graphic.height / own.vframes));
			else
				sprite.loadGraphic(graphic);
			if (own != null)
				own.sheet = graphic;
		}
		else if (Std.isOfType(value, FlxFramesCollection))
			sprite.frames = cast value;
		else if (Std.isOfType(value, openfl.display.BitmapData))
			sprite.loadGraphic((value : openfl.display.BitmapData));
		else
			throw 'texture es una imagen: load("res://images/fondo.png") (hay ${GdOps.typeName(value)})';
		sprite.updateHitbox();
		if (own != null && !own.centered)
			own.origin.set(0, 0);
		moveTo(sprite, at.x, at.y);
	}

	// ---------- funciones de Godot ----------

	override public function callExtra(interp:GdInterp, obj:Dynamic, name:String, args:Array<Dynamic>):Dynamic
	{
		if (Std.isOfType(obj, FlxGraphic))
			return name == 'get_size' ? new GdVector2((obj : FlxGraphic).width, (obj : FlxGraphic).height) : GdValue.NONE;
		if (!Std.isOfType(obj, FlxObject))
			return GdValue.NONE;
		var object:FlxObject = cast obj;
		switch (name)
		{
			case 'show':
				object.visible = true;
				return null;
			case 'hide':
				object.visible = false;
				return null;
			case 'is_visible' | 'is_visible_in_tree':
				return object.visible;
			case 'rotate':
				object.angle += GdOps.toFloat(args[0]) * 180 / Math.PI;
				return null;
			case 'translate' | 'global_translate':
				var by:GdVector2 = toPoint(args[0], '$name()');
				object.setPosition(object.x + by.x, object.y + by.y);
				return null;
			case 'move_local_x' | 'move_local_y':
				var by:GdVector2 = (name == 'move_local_x' ? new GdVector2(GdOps.toFloat(args[0]), 0) : new GdVector2(0,
					GdOps.toFloat(args[0]))).rotated(object.angle * Math.PI / 180);
				object.setPosition(object.x + by.x, object.y + by.y);
				return null;
			case 'look_at':
				var at:GdVector2 = globalOf(object);
				var to:GdVector2 = toPoint(args[0], 'look_at()');
				object.angle = Math.atan2(to.y - at.y, to.x - at.x) * 180 / Math.PI;
				return null;
			case 'get_angle_to':
				var at:GdVector2 = globalOf(object);
				var to:GdVector2 = toPoint(args[0], 'get_angle_to()');
				return Math.atan2(to.y - at.y, to.x - at.x) - object.angle * Math.PI / 180;
			case 'get_rect' | 'get_global_rect':
				return new GdRect2(new GdVector2(object.x, object.y), new GdVector2(object.width, object.height));
			case 'set_position' | 'set_global_position' | 'set_size' | 'set_scale' if (Std.isOfType(args[0], GdVector2)):
				interp.setField(obj, name.substr(4), args[0]);
				return null;
			default:
		}
		if (!Std.isOfType(obj, FlxSprite))
			return GdValue.NONE;
		var sprite:FlxSprite = cast obj;
		if (Std.isOfType(obj, FlxText))
		{
			var text:FlxText = cast obj;
			switch (name)
			{
				case 'add_theme_font_size_override' | 'add_theme_constant_override' | 'add_theme_color_override' | 'add_theme_font_override':
					FluxGDLabelSettings.put(text, GdOps.str(args[0]), args[1]);
					return null;
				case 'get_total_character_count':
					return interp.getField(obj, 'text').length;
				case 'append_text' | 'append_bbcode' | 'add_text':
					interp.setField(obj, 'text',
						interp.getField(obj, 'text') + (name == 'add_text' ? GdOps.str(args[0]) : ~/\[\/?[a-z_]+(=[^\]]*)?\]/g.replace(GdOps.str(args[0]), '')));
					return null;
				default:
			}
			return GdValue.NONE;
		}
		if (sprite.animation == null)
			return GdValue.NONE;
		switch (name)
		{
			case 'play':
				if (args.length == 0 || args[0] == null || args[0] == '')
				{
					if (curAnim(sprite) != null)
						curAnim(sprite).play(false);
				}
				else
					playAnimation(sprite, GdOps.str(args[0]), args.length > 1 ? GdOps.toFloat(args[1]) : 1, args.length > 2 && GdOps.truthy(args[2]));
				return null;
			case 'play_backwards':
				playAnimation(sprite, args.length > 0 ? GdOps.str(args[0]) : curAnim(sprite) != null ? curAnim(sprite).name : '', -1, true);
				return null;
			case 'stop':
				sprite.animation.stop();
				return null;
			case 'pause':
				sprite.animation.pause();
				return null;
			case 'is_playing':
				return curAnim(sprite) != null && !curAnim(sprite).finished && !curAnim(sprite).paused;
			case 'get_animation':
				return curAnim(sprite) != null ? curAnim(sprite).name : '';
			case 'has_animation':
				return sprite.animation.exists(GdOps.str(args[0]));
			case 'add_animation': // (no es así en Godot: ahí las animaciones se hacen en el editor)
				addAnimation(sprite, args);
				return null;
			default:
				return GdValue.NONE;
		}
	}

	/** add_animation("nombre", "prefijo del xml", 24, false, [0, 1, 2]) */
	static function addAnimation(sprite:FlxSprite, args:Array<Dynamic>):Void
	{
		var name:String = GdOps.str(args[0]);
		var fps:Float = args.length > 2 ? GdOps.toFloat(args[2]) : 24;
		var loop:Bool = args.length <= 3 || GdOps.truthy(args[3]);
		if (args.length > 1 && GdOps.isArray(args[1])) // los números de los cuadros de una hoja
			sprite.animation.add(name, [for (i in (args[1] : Array<Dynamic>)) GdOps.toInt(i)], fps, loop);
		else
		{
			var prefix:String = args.length > 1 ? GdOps.str(args[1]) : name;
			if (args.length > 4 && GdOps.isArray(args[4]))
				sprite.animation.addByIndices(name, prefix, [for (i in (args[4] : Array<Dynamic>)) GdOps.toInt(i)], '', fps, loop);
			else
				sprite.animation.addByPrefix(name, prefix, fps, loop);
		}
		if (!sprite.animation.exists(name))
			throw 'add_animation(): la imagen no tiene ninguna animación que empiece con "${args.length > 1 ? args[1] : name}"';
	}

	static function playAnimation(sprite:FlxSprite, name:String, speed:Float, fromEnd:Bool):Void
	{
		if (FluxGDHooks.playAnim(sprite, name)) // un personaje
			return;
		if (!sprite.animation.exists(name)) // si el atlas tiene una que empieza así, se arma sola
		{
			sprite.animation.addByPrefix(name, name, 24, true);
			if (!sprite.animation.exists(name))
				throw 'No existe la animación "$name" (se crean con add_animation("nombre", "prefijo", 24, true))';
		}
		var same:Bool = curAnim(sprite) != null && curAnim(sprite).name == name && !curAnim(sprite).finished; // en Godot no empieza de nuevo
		sprite.animation.play(name, !same || fromEnd, speed < 0);
		if (speed != 1 && speed != -1 && speed != 0)
			sprite.animation.timeScale = Math.abs(speed);
	}

	override public function signalOf(obj:Dynamic, name:String):GdSignal
	{
		if (GdInterp.current == null || !Std.isOfType(obj, FlxSprite))
			return null;
		switch (name)
		{
			case 'animation_finished' | 'frame_changed' | 'animation_looped':
				var sprite:FlxSprite = cast obj;
				var node:GdNode = GdInterp.current.tree.nodeOf(obj);
				var isNew:Bool = node.signals == null || !node.signals.exists(name);
				var signal:GdSignal = node.signal(name, obj);
				if (isNew && sprite.animation != null)
					connectAnimation(sprite, name, signal);
				return signal;
			default:
				return null;
		}
	}

	static function connectAnimation(sprite:FlxSprite, name:String, signal:GdSignal):Void
	{
		if (name == 'frame_changed')
		{
			#if (flixel >= "5.9.0")
			sprite.animation.onFrameChange.add(function(_, _, _) signal.emit([]));
			#else
			var old = sprite.animation.callback;
			sprite.animation.callback = function(anim, frame, index) {
				if (old != null)
					old(anim, frame, index);
				signal.emit([]);
			}
			#end
			return;
		}
		#if (flixel >= "5.9.0")
		sprite.animation.onFinish.add(function(_) signal.emit([]));
		#else
		var old = sprite.animation.finishCallback;
		sprite.animation.finishCallback = function(anim) {
			if (old != null)
				old(anim);
			signal.emit([]);
		}
		#end
	}

	override public function typeName(obj:Dynamic):String
	{
		if (Std.isOfType(obj, FluxGDSprite))
			return (cast obj : FluxGDSprite).kind;
		if (Std.isOfType(obj, FluxGDLabel))
			return 'Label';
		if (Std.isOfType(obj, FluxGDRect))
			return 'ColorRect';
		if (Std.isOfType(obj, FluxGDGroup))
			return (cast obj : FluxGDGroup).isLayer ? 'CanvasLayer' : 'Node2D';
		return null;
	}

	override public function isDestroyed(obj:Dynamic):Bool
	{
		if (Std.isOfType(obj, FlxObject))
			return (cast obj : FlxObject).velocity == null; // destroy() lo deja en null
		return Std.isOfType(obj, FlxTypedGroup) && (cast obj : FlxTypedGroup<Dynamic>).members == null;
	}

	override public function itemsOf(obj:Dynamic):Array<Dynamic>
	{
		if (Std.isOfType(obj, FlxTypedGroup))
			return [for (item in ((cast obj : FlxTypedGroup<Dynamic>).members : Array<Dynamic>)) if (item != null) item];
		if (Std.isOfType(obj, FlxSpriteGroup))
			return [for (item in ((cast obj : FlxSpriteGroup).members : Array<Dynamic>)) if (item != null) item];
		return null;
	}

	override public function awaitable(v:Dynamic, resume:Dynamic->Void):Bool
	{
		if (Std.isOfType(v, FlxTween))
		{
			var tween:FlxTween = cast v;
			if (tween.finished)
				resume(null);
			else
			{
				var old = tween.onComplete;
				tween.onComplete = function(t) {
					tween.onComplete = old;
					if (old != null)
						old(t);
					resume(null);
				}
			}
			return true;
		}
		if (Std.isOfType(v, FlxTimer))
		{
			var timer:FlxTimer = cast v;
			if (timer.finished)
				resume(null);
			else
			{
				var old = timer.onComplete;
				timer.onComplete = function(t) {
					timer.onComplete = old;
					if (old != null)
						old(t);
					resume(null);
				}
			}
			return true;
		}
		if (Std.isOfType(v, FlxSound))
		{
			var sound:FlxSound = cast v;
			var old = sound.onComplete;
			sound.onComplete = function() {
				sound.onComplete = old;
				if (old != null)
					old();
				resume(null);
			}
			return true;
		}
		return false;
	}

	// ---------- archivos ----------

	override public function findObject(interp:GdInterp, name:String):Dynamic
	{
		var found:Dynamic = FluxGDHooks.findObject(name);
		return found != null ? found : GdValue.NONE;
	}

	override public function loadFile(interp:GdInterp, path:String):Dynamic
	{
		var found:Dynamic = switch (haxe.io.Path.extension(path).toLowerCase())
		{
			case 'ogg' | 'mp3' | 'wav': FluxGDHooks.sound(path);
			case 'ttf' | 'otf': FluxGDHooks.font(path);
			case 'xml' | 'plist': FluxGDHooks.atlas(path);
			case 'frag' | 'vert' | 'glsl':
				var file = FluxGDHooks.readFile(path, null);
				file != null ? file.code : null;
			default: FluxGDHooks.image(path);
		}
		return found != null ? found : GdValue.NONE;
	}

	override public function readFile(path:String, from:String):{file:String, code:String}
		return FluxGDHooks.readFile(path, from);

	/** Los archivos con class_name de las carpetas de scripts. Se vuelven a buscar en cada menú o canción. */
	var named:Map<String, Map<String, String>> = new Map();

	var namedState:FlxBasic = null;

	override public function findScript(interp:GdInterp, name:String):{file:String, code:String}
	{
		if (!Std.isOfType(interp.owner, FluxScript))
			return null;
		if (namedState != FlxG.state)
		{
			namedState = FlxG.state;
			named = new Map();
		}
		var folders:Array<String> = FluxGDHooks.scriptFolders(cast interp.owner);
		var key:String = folders.join('|');
		var files:Map<String, String> = named.get(key);
		if (files == null || (files.exists(name) && !flux.FluxFiles.exists(files.get(name))))
		{
			files = new Map();
			for (folder in folders)
				listNamed(folder, files, 0);
			named.set(key, files);
		}
		var file:String = files.get(name);
		return file != null ? {file: file, code: flux.FluxFiles.getContent(file)} : null;
	}

	static function listNamed(folder:String, out:Map<String, String>, depth:Int):Void
	{
		if (depth > 4 || !flux.FluxFiles.exists(folder) || !flux.FluxFiles.isDirectory(folder))
			return;
		for (entry in flux.FluxFiles.readDirectory(folder))
		{
			var path:String = '$folder/$entry';
			if (flux.FluxFiles.isDirectory(path))
				listNamed(path, out, depth + 1);
			else if (entry.toLowerCase().endsWith('.gd'))
			{
				var name:String = GdParser.classNameOf(flux.FluxFiles.getContent(path));
				if (name != null && !out.exists(name))
					out.set(name, path);
			}
		}
	}

	// ---------- nodos en el juego ----------

	override public function root():Dynamic
		return FluxGDHooks.root(GdInterp.current != null ? GdInterp.current.parent : null);

	override public function isInGame(obj:Dynamic):Bool
	{
		if (!Std.isOfType(obj, FlxBasic))
			return false;
		if (Std.isOfType(obj, FlxCamera))
			return FlxG.cameras.list.indexOf(cast obj) >= 0;
		var state:FlxTypedGroup<FlxBasic> = root();
		return obj == state || contains(cast state, obj, 0);
	}

	static function contains(group:FlxTypedGroup<Dynamic>, obj:Dynamic, depth:Int):Bool
	{
		var members:Array<Dynamic> = group.members;
		if (members == null)
			return false;
		if (members.indexOf(obj) >= 0)
			return true;
		if (depth >= 3)
			return false;
		for (member in members)
		{
			if (Std.isOfType(member, FlxTypedGroup) && contains(cast member, obj, depth + 1))
				return true;
			if (Std.isOfType(member, FlxSpriteGroup) && (cast member : FlxSpriteGroup).group != null
				&& contains(cast(cast member : FlxSpriteGroup).group, obj, depth + 1))
				return true;
		}
		return false;
	}

	override public function addNode(interp:GdInterp, obj:Dynamic, child:Dynamic, node:GdNode):Void
	{
		if (!Std.isOfType(obj, FlxBasic))
			return;
		var basic:FlxBasic = cast obj;
		if (Std.isOfType(obj, FlxCamera))
		{
			if (FlxG.cameras.list.indexOf(cast obj) < 0)
				FlxG.cameras.add(cast obj, false);
			return;
		}
		if (Std.isOfType(obj, FlxSound))
		{
			if (!FlxG.sound.list.members.contains(cast obj))
				FlxG.sound.list.add(cast obj);
			return;
		}
		var place:FluxGDPlace = new FluxGDPlace(interp, basic, child, node);
		var parent:Dynamic = node.parent != null ? GdNodes.nativeOf(node.parent) : null;
		if (Std.isOfType(parent, FlxSpriteGroup) && Std.isOfType(obj, FlxSprite))
			place.spriteGroup = cast parent;
		else if (Std.isOfType(parent, FlxTypedGroup))
			place.group = cast parent;
		else
		{
			place.base = root();
			place.group = FluxGDHooks.listFor(place.base, depthOf(place) < 0);
		}
		if (isPlaced(place))
		{
			place.owned = false;
			place.base = null;
		}
		else
		{
			if (place.base != null && Std.isOfType(parent, FlxCamera))
				basic.cameras = [cast parent];
			else if (place.base != null && Std.isOfType(parent, FlxObject) && Std.isOfType(obj, FlxObject))
				follow(place, cast parent);
			if (place.spriteGroup != null)
				place.spriteGroup.add(cast obj);
			else
				place.group.add(basic);
		}
		places.set(basic, place);
		if (place.owned)
			sort(place);
		// los otros scripts lo ven con su nombre
		if (node.named && node.name != '')
		{
			place.tag = node.name;
			FluxGDHooks.register(node.name, obj);
		}
	}

	/** Si ya estaba puesto: add(sprite) y después add_child(sprite). */
	static function isPlaced(place:FluxGDPlace):Bool
	{
		if (place.spriteGroup != null)
			return hasMember(cast place.spriteGroup.group, place.obj);
		if (place.base == null)
			return hasMember(place.group, place.obj);
		return hasMember(cast place.base, place.obj) || hasMember(FluxGDHooks.listFor(place.base, true), place.obj);
	}

	static function hasMember(group:FlxTypedGroup<Dynamic>, obj:FlxBasic):Bool
		return group != null && group.members != null && group.members.indexOf(obj) >= 0;

	/** Un hijo de un sprite que no es un grupo: se mueve con él. */
	static function follow(place:FluxGDPlace, parent:FlxObject):Void
	{
		var child:FlxObject = cast place.obj;
		var from:GdVector2 = globalOf(parent);
		place.follows = parent;
		place.lastX = from.x;
		place.lastY = from.y;
		place.lastVisible = parent.visible;
		place.lastAlpha = Std.isOfType(parent, FlxSprite) ? (cast parent : FlxSprite).alpha : 1;
		child.setPosition(child.x + from.x, child.y + from.y);
		child.cameras = parent.cameras;
		child.scrollFactor.set(parent.scrollFactor.x, parent.scrollFactor.y);
		if (!parent.visible)
			child.visible = false;
	}

	/** El z_index de verdad: el suyo más el de los nodos en los que está. */
	static function depthOf(place:FluxGDPlace):Int
	{
		var z:Int = place.node.zIndex;
		var parent:Dynamic = place.node.parent;
		while (parent != null)
		{
			var node:GdNode = place.interp.tree.nodeOf(parent);
			z += node.zIndex;
			parent = node.parent;
		}
		return z;
	}

	/** Su lugar en el árbol: el número de hijo de cada padre, desde el script (null si cuelga de algo del juego). */
	static function pathOf(place:FluxGDPlace):Array<Int>
	{
		var path:Array<Int> = [];
		var child:Dynamic = place.child;
		var parent:Dynamic = place.node.parent;
		while (parent != null)
		{
			var node:GdNode = place.interp.tree.nodeOf(parent);
			path.unshift(node.children.indexOf(child));
			child = parent;
			parent = node.parent;
		}
		return child == place.interp.main ? path : null;
	}

	/** Si `a` se dibuja antes (abajo) que `b`: primero el z_index, después el orden del árbol, con el padre antes que sus hijos. */
	static function isBefore(a:FluxGDPlace, b:FluxGDPlace):Bool
	{
		var za:Int = depthOf(a);
		var zb:Int = depthOf(b);
		if (za != zb)
			return za < zb;
		var pa:Array<Int> = pathOf(a);
		var pb:Array<Int> = pathOf(b);
		if (pa == null || pb == null)
			return false;
		for (i in 0...(pa.length < pb.length ? pa.length : pb.length))
			if (pa[i] != pb[i])
				return pa[i] < pb[i];
		return pa.length < pb.length;
	}

	/** Lo pone en su lugar entre los demás del script. Con z_index menor que 0 va atrás de los personajes. */
	function sort(place:FluxGDPlace):Void
	{
		var behind:Bool = place.spriteGroup == null && depthOf(place) < 0;
		if (place.base != null)
		{
			var group:FlxTypedGroup<Dynamic> = FluxGDHooks.listFor(place.base, behind);
			if (group != place.group)
			{
				takeOut(place);
				place.group = group;
				group.add(place.obj);
			}
		}
		var members:Array<Dynamic> = cast(place.spriteGroup != null ? cast place.spriteGroup.group.members : cast place.group.members);
		if (!members.remove(place.obj))
			return;
		var at:Int = place.base != null ? FluxGDHooks.frontIndex(place.group) : members.length;
		if (behind)
		{
			var first:Int = FluxGDHooks.behindIndex(place.group);
			if (first >= 0)
				at = first;
		}
		while (at > 0)
		{
			var before:FluxGDPlace = members[at - 1] != null ? places.get(members[at - 1]) : null;
			if (before == null || before.interp != place.interp || !isBefore(place, before))
				break;
			at--;
		}
		members.insert(at, place.obj);
		if (place.base != null)
			FluxGDHooks.placed(place.obj, place.group, at, behind);
	}

	/** Lo saca del grupo en el que está (otro script lo pudo cambiar de lugar con setObjectOrder). */
	static function takeOut(place:FluxGDPlace):Void
	{
		var groups:Array<FlxTypedGroup<Dynamic>> = [place.group];
		if (place.base != null)
		{
			groups.push(cast place.base);
			groups.push(FluxGDHooks.listFor(place.base, true));
		}
		for (group in groups)
			if (hasMember(group, place.obj))
			{
				group.remove(place.obj, true);
				return;
			}
	}

	override public function sortNode(interp:GdInterp, obj:Dynamic, node:GdNode):Void
	{
		var place:FluxGDPlace = Std.isOfType(obj, FlxBasic) ? places.get(cast obj) : null;
		if (place != null)
			sort(place);
	}

	override public function removeNode(interp:GdInterp, obj:Dynamic, node:GdNode, destroy:Bool):Void
	{
		if (!Std.isOfType(obj, FlxBasic))
			return;
		var basic:FlxBasic = cast obj;
		var place:FluxGDPlace = places.get(basic);
		if (place == null)
		{
			// uno del juego que no puso el script (boyfriend.queue_free()): se apaga, pero el juego lo sigue usando
			if (destroy && isInGame(obj))
				basic.kill();
			return;
		}
		places.remove(basic);
		if (place.tag != null)
			FluxGDHooks.unregister(place.tag, obj);
		if (!place.owned)
		{
			if (destroy)
				basic.kill();
			return;
		}
		if (place.spriteGroup != null)
		{
			if (place.spriteGroup.group != null) // (si el grupo ya no está, sus hijos tampoco)
				place.spriteGroup.remove(cast obj, true);
		}
		else
			takeOut(place);
		if (place.follows != null && !destroy)
		{
			var child:FlxObject = cast obj;
			child.setPosition(child.x - place.lastX, child.y - place.lastY);
		}
		if (destroy)
		{
			FlxTween.cancelTweensOf(obj);
			basic.destroy();
		}
	}

	override public function update(interp:GdInterp, delta:Float):Void
	{
		for (place in places)
		{
			var parent:FlxObject = place.follows;
			if (parent == null || place.interp != interp || !parent.exists)
				continue;
			var child:FlxObject = cast place.obj;
			var at:GdVector2 = globalOf(parent);
			if (at.x != place.lastX || at.y != place.lastY)
			{
				child.setPosition(child.x + at.x - place.lastX, child.y + at.y - place.lastY);
				place.lastX = at.x;
				place.lastY = at.y;
			}
			if (parent.visible != place.lastVisible)
				child.visible = place.lastVisible = parent.visible;
			if (Std.isOfType(parent, FlxSprite) && Std.isOfType(child, FlxSprite))
			{
				var alpha:Float = (cast parent : FlxSprite).alpha;
				if (alpha != place.lastAlpha)
				{
					(cast child : FlxSprite).alpha = place.lastAlpha > 0 ? (cast child : FlxSprite).alpha * alpha / place.lastAlpha : alpha;
					place.lastAlpha = alpha;
				}
			}
		}
	}

	override public function forget(interp:GdInterp):Void
		for (obj in [for (place in places) if (place.interp == interp) place.obj])
			places.remove(obj);

	override public function reloadScene():Void
		FluxGDHooks.reload();

	override public function changeScene(path:String):Void
		FluxGDHooks.changeState(haxe.io.Path.withoutExtension(haxe.io.Path.withoutDirectory(path)));

	override public function quit():Void
		FluxGDHooks.quit();

	override public function isPaused():Bool
		return FluxGDHooks.isPaused();

	override public function setPaused(paused:Bool):Void
		FluxGDHooks.setPaused(paused);

	// ---------- pantalla, teclado y mouse ----------

	override public function screenSize():GdVector2
		return new GdVector2(FlxG.width, FlxG.height);

	override public function mousePosition(node:Dynamic):GdVector2
	{
		#if FLX_MOUSE
		if (node == null)
			return new GdVector2(#if (flixel >= "5.9.0") FlxG.mouse.viewX, FlxG.mouse.viewY #else FlxG.mouse.screenX, FlxG.mouse.screenY #end);
		var native:Dynamic = GdNodes.nativeOf(node);
		var camera:FlxCamera = Std.isOfType(native, FlxBasic) ? (cast native : FlxBasic).camera : FlxG.camera;
		var point:FlxPoint = FlxG.mouse.getWorldPosition(camera);
		var at:GdVector2 = new GdVector2(point.x, point.y);
		point.put();
		return at;
		#else
		return new GdVector2(0, 0);
		#end
	}

	static final KEYS:Map<String, String> = [
		'CTRL' => 'CONTROL', 'EQUAL' => 'PLUS', 'APOSTROPHE' => 'QUOTE', 'BRACKETLEFT' => 'LBRACKET', 'BRACKETRIGHT' => 'RBRACKET',
		'QUOTELEFT' => 'GRAVEACCENT', 'KP_ADD' => 'NUMPADPLUS', 'KP_SUBTRACT' => 'NUMPADMINUS', 'KP_MULTIPLY' => 'NUMPADMULTIPLY',
		'KP_PERIOD' => 'NUMPADPERIOD', 'KP_DIVIDE' => 'NUMPADSLASH', 'KP_ENTER' => 'ENTER', 'META' => 'WINDOWS', 'NUMLOCK' => 'NUMLOCK',
		'SCROLLLOCK' => 'SCROLL_LOCK', 'PRINT' => 'PRINTSCREEN'
	];

	static final DIGITS:Array<String> = ['ZERO', 'ONE', 'TWO', 'THREE', 'FOUR', 'FIVE', 'SIX', 'SEVEN', 'EIGHT', 'NINE'];

	static var flxKeys:Map<Int, FlxKey> = null;

	/** Las teclas de Flixel por su número de Godot. */
	static function keyMap():Map<Int, FlxKey>
	{
		if (flxKeys != null)
			return flxKeys;
		flxKeys = new Map();
		for (name => code in GdKeys.CODES)
		{
			var other:String = KEYS.exists(name) ? KEYS.get(name) : name.length == 1 && name >= '0' && name <= '9' ? DIGITS[Std.parseInt(name)] : name.length == 4
				&& name.startsWith('KP_') ? 'NUMPAD' + DIGITS[Std.parseInt(name.substr(3))] : name;
			var key:FlxKey = FlxKey.fromStringMap.exists(other) ? FlxKey.fromStringMap.get(other) : FlxKey.NONE;
			if (key != FlxKey.NONE && key != FlxKey.ANY)
				flxKeys.set(code, key);
		}
		return flxKeys;
	}

	override public function key(code:Int, what:String):Bool
	{
		#if FLX_KEYBOARD
		var key:Null<FlxKey> = keyMap().get(code);
		if (key == null)
			return false;
		return switch (what)
		{
			case 'just_pressed': FlxG.keys.checkStatus(key, JUST_PRESSED);
			case 'just_released': FlxG.keys.checkStatus(key, JUST_RELEASED);
			default: FlxG.keys.checkStatus(key, PRESSED);
		}
		#else
		return false;
		#end
	}

	override public function action(name:String, what:String):Bool
		return FluxGDHooks.action(name, what);

	override public function actionHasKey(name:String, code:Int):Bool
	{
		var key:Null<FlxKey> = keyMap().get(code);
		return key != null && FluxGDHooks.actionHasKey(name, key);
	}

	override public function mouseButton(button:Int, what:String):Bool
	{
		#if FLX_MOUSE
		return switch (button)
		{
			case 1: what == 'just_pressed' ? FlxG.mouse.justPressed : what == 'just_released' ? FlxG.mouse.justReleased : FlxG.mouse.pressed;
			#if FLX_MOUSE_ADVANCED
			case 2: what == 'just_pressed' ? FlxG.mouse.justPressedRight : what == 'just_released' ? FlxG.mouse.justReleasedRight : FlxG.mouse.pressedRight;
			case 3: what == 'just_pressed' ? FlxG.mouse.justPressedMiddle : what == 'just_released' ? FlxG.mouse.justReleasedMiddle : FlxG.mouse.pressedMiddle;
			#end
			case 4: FlxG.mouse.wheel > 0;
			case 5: FlxG.mouse.wheel < 0;
			default: false;
		}
		#else
		return false;
		#end
	}

	var eventsAt:Float = -1;
	var events:Array<Dynamic> = [];
	var lastMouse:GdVector2 = null;

	override public function inputEvents():Array<Dynamic>
	{
		if (eventsAt == FlxG.game.ticks)
			return events;
		eventsAt = FlxG.game.ticks;
		events = [];
		#if FLX_KEYBOARD
		if (FlxG.keys.justPressed.ANY || FlxG.keys.justReleased.ANY)
			for (code => key in keyMap())
			{
				if (FlxG.keys.checkStatus(key, JUST_PRESSED))
					events.push(new GdInputEvent('InputEventKey', code, true));
				else if (FlxG.keys.checkStatus(key, JUST_RELEASED))
					events.push(new GdInputEvent('InputEventKey', code, false));
			}
		#end
		#if FLX_MOUSE
		var mouse:GdVector2 = mousePosition(null);
		if (lastMouse != null && (lastMouse.x != mouse.x || lastMouse.y != mouse.y))
			events.push(new GdInputEvent('InputEventMouseMotion', 0, FlxG.mouse.pressed, mouse, new GdVector2(mouse.x - lastMouse.x, mouse.y - lastMouse.y)));
		lastMouse = mouse;
		for (button in 1...6)
		{
			if (mouseButton(button, 'just_pressed'))
				events.push(new GdInputEvent('InputEventMouseButton', button, true, mouse));
			else if (button < 4 && mouseButton(button, 'just_released'))
				events.push(new GdInputEvent('InputEventMouseButton', button, false, mouse));
		}
		#end
		return events;
	}

	override public function hasFeature(name:String):Bool
	{
		return switch (name)
		{
			case 'mobile': #if mobile true #else false #end;
			case 'android': #if android true #else false #end;
			case 'pc' | 'desktop': #if desktop true #else false #end;
			case 'web': #if web true #else false #end;
			case 'windows': #if windows true #else false #end;
			case 'linux': #if linux true #else false #end;
			case 'macos': #if mac true #else false #end;
			case 'debug': #if debug true #else false #end;
			case 'release': #if debug false #else true #end;
			default: false;
		}
	}

	override public function osName():String
		return #if windows 'Windows' #elseif linux 'Linux' #elseif mac 'macOS' #elseif android 'Android' #elseif ios 'iOS' #else 'Web' #end;

	override public function framesPerSecond():Float
		return FlxG.updateFramerate;

	override public function timeScale():Float
		return FlxG.timeScale;

	override public function setTimeScale(value:Float):Void
		FluxGDHooks.setTimeScale(value);
}

/** LabelSettings, y las funciones add_theme_..._override de un Label. */
class FluxGDLabelSettings extends GdValue
{
	var values:Map<String, Dynamic> = ['font_size' => 16, 'font_color' => new GdColor(1, 1, 1)];
	var used:Array<FlxText> = [];

	public function new() {}

	public function applyTo(text:FlxText):Void
	{
		if (used.indexOf(text) < 0)
			used.push(text);
		for (name => value in values)
			put(text, name, value);
	}

	override public function getField(name:String):Dynamic
		return values.exists(name) ? values.get(name) : GdValue.NONE;

	override public function setField(name:String, value:Dynamic):Bool
	{
		values.set(name, value);
		for (text in used)
			if (text.exists)
				put(text, name, value);
		return true;
	}

	public static function put(text:FlxText, name:String, value:Dynamic):Void
	{
		switch (name)
		{
			case 'font_size' | 'normal_font_size':
				text.size = GdOps.toInt(value);
			case 'font_color' | 'default_color':
				text.color = colorInt(value);
			case 'font':
				if (value != null)
					text.font = FluxGDHooks.font(GdOps.str(value));
			case 'outline_size':
				text.borderStyle = GdOps.toFloat(value) > 0 ? OUTLINE : NONE;
				text.borderSize = GdOps.toFloat(value) / 2; // en Godot se cuenta de los dos lados
			case 'outline_color' | 'font_outline_color':
				text.borderColor = colorInt(value);
			case 'shadow_size' | 'shadow_offset_x' | 'shadow_offset_y':
			case 'shadow_color' | 'font_shadow_color':
				text.borderStyle = SHADOW;
				text.borderColor = colorInt(value);
			default:
		}
	}

	static function colorInt(value:Dynamic):Int
		return Std.isOfType(value, GdColor) ? (cast value : GdColor).toInt() : GdOps.toInt(value);

	override public function typeName():String
		return 'LabelSettings';
}

/** AudioStreamPlayer: un FlxSound con las funciones de Godot. */
class FluxGDAudio extends GdObject
{
	public var sound(default, null):FlxSound = new FlxSound();

	var kind:String;
	var stream:Dynamic = null;
	var autoplay:Bool = false;
	var volumeDb:Float = 0;
	var started:Bool = false;

	public function new(kind:String)
	{
		this.kind = kind;
		sound.onComplete = function() {
			started = false;
			node.signal('finished', this).emit([]);
		}
	}

	function setStream(value:Dynamic):Void
	{
		if (GdOps.isString(value))
			value = FluxGDHooks.sound(value);
		stream = value;
		if (value == null)
			return;
		var done = sound.onComplete;
		sound.loadEmbedded(value, false, false);
		sound.onComplete = done;
		sound.volume = Math.pow(10, volumeDb / 20);
	}

	override public function entered(interp:GdInterp):Void
	{
		if (!FlxG.sound.list.members.contains(sound))
			FlxG.sound.list.add(sound);
		if (autoplay)
			play(0);
	}

	override public function left(interp:GdInterp, destroy:Bool):Void
	{
		started = false;
		sound.stop();
		FlxG.sound.list.remove(sound, true);
		if (destroy)
			sound.destroy();
	}

	function play(from:Float):Void
	{
		if (stream == null)
			throw 'A este $kind le falta el sonido: stream = load("res://sounds/nombre.ogg")';
		started = true;
		sound.play(true, from * 1000);
	}

	override public function getField(name:String):Dynamic
	{
		return switch (name)
		{
			case 'stream': stream;
			case 'playing': sound.playing;
			case 'volume_db': volumeDb;
			case 'volume_linear': sound.volume;
			case 'pitch_scale': #if FLX_PITCH sound.pitch #else 1.0 #end;
			case 'stream_paused': started && !sound.playing;
			case 'autoplay': autoplay;
			case 'finished': node.signal('finished', this);
			default: super.getField(name);
		}
	}

	override public function setField(name:String, value:Dynamic):Bool
	{
		switch (name)
		{
			case 'stream':
				setStream(value);
			case 'volume_db':
				volumeDb = GdOps.toFloat(value);
				sound.volume = Math.pow(10, volumeDb / 20);
			case 'volume_linear':
				sound.volume = GdOps.toFloat(value);
			case 'pitch_scale':
				#if FLX_PITCH
				sound.pitch = GdOps.toFloat(value);
				#end
			case 'stream_paused':
				if (GdOps.truthy(value))
					sound.pause();
				else if (started)
					sound.resume();
			case 'autoplay':
				autoplay = GdOps.truthy(value);
			case 'playing':
				if (GdOps.truthy(value))
					play(0);
				else
					sound.stop();
			case 'bus' | 'max_polyphony' | 'mix_target' | 'position' | 'max_distance' | 'attenuation':
			default:
				return super.setField(name, value);
		}
		return true;
	}

	override public function callMethod(interp:GdInterp, name:String, args:Array<Dynamic>):Dynamic
	{
		switch (name)
		{
			case 'play':
				if (!node.inTree)
				{
					interp.warn('Un $kind necesita estar en el juego antes de play(): add_child(sonido)');
					if (!FlxG.sound.list.members.contains(sound))
						FlxG.sound.list.add(sound);
				}
				play(args.length > 0 ? GdOps.toFloat(args[0]) : 0);
			case 'stop':
				started = false;
				sound.stop();
			case 'seek':
				sound.time = GdOps.toFloat(args[0]) * 1000;
			case 'is_playing':
				return sound.playing;
			case 'get_playback_position':
				return sound.time / 1000;
			default:
				return GdValue.NONE;
		}
		return null;
	}

	override public function toHaxe():Dynamic
		return sound;

	override public function typeName():String
		return kind != null ? kind : 'AudioStreamPlayer';
}
#end
