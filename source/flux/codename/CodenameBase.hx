package flux.codename;

#if FLUX_CODENAME
import openfl.utils.AssetType;

using StringTools;

typedef CodenameBaseFile = {
	/** El archivo en Psych, sin la extensión ni `images/` o `sounds/`. */
	var key:String;

	/** La carpeta de su semana (`week4`), o null si está con los de todo el juego. */
	var folder:String;
}

/**
 * Flux Engine: lo que Codename Engine trae de fábrica y sus mods usan sin incluirlo (`stages/limo/limoSunset`, `characters/bf`,
 * `game/ready`, `pixel/gameOver`...). Son las imágenes y los sonidos del juego: Psych los tiene con otro nombre o en otra carpeta.
 */
class CodenameBase
{
	static final WEEKS:Array<String> = [null, 'week1', 'week2', 'week3', 'week4', 'week5', 'week6', 'week7'];

	/** La carpeta en Codename, la de Psych y lo que ahí lleva el nombre al final. */
	static final IMAGE_FOLDERS:Array<Array<String>> = [
		['stages/default/', '', ''], ['stages/spooky/', '', ''], ['stages/philly/', 'philly/', ''], ['stages/limo/', 'limo/', ''],
		['stages/mall/', 'christmas/', ''], ['stages/school/ui/', 'pixelUI/', '-pixel'], ['stages/school/', 'weeb/', ''], ['stages/tank/', '', ''],
		['game/score/', '', ''], ['game/', '', ''], ['menus/', '', '']
	];

	static final IMAGES:Map<String, String> = [
		'stages/philly/win' => 'philly/window',
		'stages/school/ui/go' => 'pixelUI/date-pixel',
		'characters/bf' => 'characters/BOYFRIEND',
		'characters/bf-dead' => 'characters/BOYFRIEND_DEAD',
		'characters/bf-car' => 'characters/bfCar',
		'characters/bf-christmas' => 'characters/bfChristmas',
		'characters/bf-pixel' => 'characters/bfPixel',
		'characters/bf-pixel-dead' => 'characters/bfPixelsDEAD',
		'characters/bf-holding-gf' => 'characters/bfAndGF',
		'characters/bf-holding-gf-dead' => 'characters/bfHoldingGF-DEAD',
		'characters/gf' => 'characters/GF_assets',
		'characters/gf-car' => 'characters/gfCar',
		'characters/gf-christmas' => 'characters/gfChristmas',
		'characters/gf-pixel' => 'characters/gfPixel',
		'characters/gf-tankmen' => 'characters/gfTankmen',
		'characters/dad' => 'characters/DADDY_DEAREST',
		'characters/mom' => 'characters/Mom_Assets',
		'characters/mom-car' => 'characters/momCar',
		'characters/parents-christmas' => 'characters/mom_dad_christmas_assets',
		'characters/monster' => 'characters/Monster_Assets',
		'characters/monster-christmas' => 'characters/monsterChristmas',
		'characters/spooky' => 'characters/spooky_kids_assets',
		'characters/pico' => 'characters/Pico_FNF_assetss',
		'characters/pico-speakers' => 'characters/picoSpeaker',
		'characters/tankman' => 'characters/tankmanCaptain'
	];

	static final SOUND_FOLDERS:Array<Array<String>> = [['pixel/', '', '-pixel']];

	static final SOUNDS:Map<String, String> = [
		'gameOverSFX' => 'fnf_loss_sfx',
		'pixel/gameOverSFX' => 'fnf_loss_sfx-pixel',
		'pixel/pixelText' => 'pixelText',
		'menu/scroll' => 'scrollMenu',
		'menu/confirm' => 'confirmMenu',
		'menu/cancel' => 'cancelMenu',
		'dialogue/next' => 'clickText',
		'dialogue/text-pixel' => 'pixelText',
		'cutscenes/weeb/Senpai_Dies' => 'Senpai_Dies'
	];

	static final MUSIC:Map<String, String> = ['pixel/breakfast' => 'breakfast', 'pixel/Lunchbox' => 'Lunchbox', 'pixel/LunchboxScary' => 'LunchboxScary'];

	static final ICONS:Map<String, String> = ['senpai' => 'senpai-pixel', 'spirit' => 'spirit-pixel', 'parents-christmas' => 'parents', 'gf-pixel' => 'gf'];

	/** La imagen de Psych que es la misma que `images/<key>.png` de Codename, o null. (Antes hay que ver si el mod trae la suya.) */
	public static function image(key:String):CodenameBaseFile
		return look(key, IMAGES, IMAGE_FOLDERS, 'images', 'png', IMAGE);

	public static function sound(key:String):CodenameBaseFile
		return look(key, SOUNDS, SOUND_FOLDERS, 'sounds', Paths.SOUND_EXT, SOUND);

	public static function music(key:String):CodenameBaseFile
		return look(key, MUSIC, SOUND_FOLDERS, 'music', Paths.SOUND_EXT, SOUND);

	/** El ícono de Psych de un personaje de Codename, si el mod no trae el suyo. */
	public static function icon(name:String):String
		return ICONS.exists(name) && !Paths.fileExists('images/icons/$name.png', IMAGE) && !Paths.fileExists('images/icons/$name/icon.png', IMAGE)
			? ICONS.get(name) : name;

	/** Si el mod trae los cuadros de un personaje: la imagen, las de `1.png`, `2.png`... o un atlas de Animate. */
	public static function hasFrames(image:String):Bool
		return Paths.fileExists('images/$image.png', IMAGE) || Paths.fileExists('images/$image/Animation.json', TEXT)
			|| Paths.fileExists('images/$image/1.png', IMAGE);

	/**
	 * Un personaje del mod (su JSON de Psych) que usa la imagen de fábrica de Codename: queda con la de Psych, y los nombres de las
	 * animaciones como los tiene ella. `false` si esa imagen no está en ningún lado.
	 */
	public static function character(json:Dynamic):Bool
	{
		if (hasFrames(json.image)) return true;
		var base:CodenameBaseFile = image(json.image);
		if (base == null) return false;
		json.image = base.key;
		var file:String = Paths.getPath('images/${base.key}.xml', TEXT, base.folder);
		if (!FileSystem.exists(file)) return true; // (un .txt: los nombres son los mismos)
		var names:Array<String> = [];
		var finder:EReg = ~/name="([^"]*)"/g;
		var text:String = File.getContent(file);
		while (finder.match(text))
		{
			names.push(finder.matched(1));
			text = finder.matchedRight();
		}
		for (animation in (json.animations : Array<Dynamic>))
		{
			var wanted:String = animation.name;
			if (wanted == null || wanted.length == 0 || names.filter(name -> name.startsWith(wanted)).length > 0) continue;
			// con otras mayúsculas, o sin el "instance 1000" que agrega Adobe Animate
			var loose:String = ~/ instance 1\d*$/.replace(wanted, '').toLowerCase();
			for (name in names)
				if (name.toLowerCase().startsWith(loose))
				{
					animation.name = name.substr(0, loose.length);
					break;
				}
		}
		return true;
	}

	static function look(key:String, names:Map<String, String>, folders:Array<Array<String>>, kind:String, extension:String, type:AssetType):CodenameBaseFile
	{
		if (key == null) return null;
		var name:String = names.get(key);
		if (name == null)
		{
			name = key;
			for (folder in folders)
				if (key.startsWith(folder[0]))
				{
					name = folder[1] + key.substr(folder[0].length) + folder[2];
					break;
				}
		}
		for (week in WEEKS)
			if (Paths.fileExists('$kind/$name.$extension', type, true, week)) return {key: name, folder: week};
		return null;
	}
}
#end
