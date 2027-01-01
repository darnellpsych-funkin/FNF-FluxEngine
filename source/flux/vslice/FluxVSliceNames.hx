package flux.vslice;

#if FLUX_VSLICE
using StringTools;

/**
 * Los archivos del juego que en V-Slice 0.9 cambiaron de nombre: un mod de la 0.9 pide `gameplay/characters/bf/bf`, que antes
 * era `characters/BOYFRIEND`. Solo están los que trae Flux.
 *
 * Sale de la lista de funkin/modding/compat/Paths.hx de V-Slice (The Funkin' Crew, Apache 2.0), que hace lo mismo al revés.
 */
class FluxVSliceNames
{
	/** El principio nuevo y el de antes. */
	static var FOLDERS:Array<Array<String>> = [
		['gameplay/notestyles/funkin/popup/digit-', 'ui/popup/funkin/num'],
		['gameplay/notestyles/funkin/popup/', 'ui/popup/funkin/'],
		['gameplay/notestyles/pixel/popup/digit-', 'ui/popup/pixel/num'],
		['gameplay/notestyles/pixel/popup/', 'ui/popup/pixel/'],
		['gameplay/notestyles/funkin/countdown/graphics/', 'ui/countdown/funkin/'],
		['gameplay/notestyles/pixel/countdown/graphics/', 'ui/countdown/pixel/'],
		['gameplay/characters/bf-holding-gf/sounds/jeff-gameover-', 'jeffGameover/jeffGameover-']
	];

	static var NAMES:Map<String, String> = [
		'gameplay/characters/bf-christmas/bf-christmas' => 'characters/bfChristmas',
		'gameplay/characters/bf-holding-gf/bf-holding-gf' => 'characters/bfAndGF',
		'gameplay/characters/bf-holding-gf/bf-holding-gf-dead' => 'characters/bfHoldingGF-DEAD',
		'gameplay/characters/bf-pixel/bf-pixel' => 'characters/bfPixel', 'gameplay/characters/bf-pixel/bf-pixel-dead' => 'characters/bfPixelsDEAD',
		'gameplay/characters/bf/bf' => 'characters/BOYFRIEND', 'gameplay/characters/darnell-blazin/darnell-blazin' => 'characters/darnellBlazin',
		'gameplay/characters/gf-pixel/gf-pixel' => 'characters/gfPixel', 'gameplay/characters/gf-tankmen/gf-tankmen' => 'characters/gfTankmen',
		'gameplay/characters/nene-dark/abot-system-dark' => 'characters/abot/dark/abotSystem',
		'gameplay/characters/nene-pixel/abot-pixel/abot-pixel' => 'characters/abotPixel/aBotPixel',
		'gameplay/characters/nene-pixel/abot-pixel/abot-pixel-back' => 'characters/abotPixel/aBotPixelBack',
		'gameplay/characters/nene-pixel/abot-pixel/abot-pixel-body' => 'characters/abotPixel/aBotPixelBody',
		'gameplay/characters/nene-pixel/abot-pixel/abot-pixel-head' => 'characters/abotPixel/abotHead',
		'gameplay/characters/nene-pixel/abot-pixel/abot-pixel-speaker' => 'characters/abotPixel/aBotPixelSpeaker',
		'gameplay/characters/nene-pixel/abot-pixel/abot-pixel-viz' => 'characters/abotPixel/aBotVizPixel',
		'gameplay/characters/nene/abot-eyes' => 'characters/abot/systemEyes', 'gameplay/characters/nene/abot-system' => 'characters/abot/abotSystem',
		'gameplay/characters/nene/abot-viz' => 'characters/abot/aBotViz', 'gameplay/characters/nene/nene-knifetoss' => 'characters/NeneKnifeToss',
		'gameplay/characters/nene/stereo-bg' => 'characters/abot/stereoBG', 'gameplay/characters/pico-blazin/pico-blazin' => 'characters/picoBlazin',
		'gameplay/characters/pico-playable/pico-casing' => 'PicoBullet', 'gameplay/characters/pico-playable/sounds/bonk' => 'Pico_Bonk',
		'gameplay/characters/pico-playable/sounds/gun-prep' => 'Gun_Prep', 'gameplay/characters/senpai/senpai' => 'characters/senpai',
		'gameplay/characters/spirit/spirit' => 'characters/spirit', 'gameplay/dialogue/boxes/roses/angry-appear' => 'ANGRY_TEXT_BOX',
		'gameplay/dialogue/boxes/roses/angry-click' => 'ANGRY', 'gameplay/dialogue/boxes/roses/click' => 'clickText',
		'gameplay/dialogue/boxes/roses/click-advance' => 'pixelText', 'gameplay/dialogue/boxes/roses/dialogue-box' => 'weeb/pixelUI/dialogueBox-pixel',
		'gameplay/dialogue/boxes/roses/dialogue-hand' => 'weeb/pixelUI/hand_textbox',
		'gameplay/dialogue/boxes/thorns/dialogue-box' => 'weeb/pixelUI/dialogueBox-evil',
		'gameplay/dialogue/conversations/senpai/lunchbox/lunchbox' => 'Lunchbox',
		'gameplay/dialogue/conversations/thorns/lunchbox-scary/lunchbox-scary' => 'LunchboxScary',
		'gameplay/dialogue/speakers/senpai-angry/portrait-senpai-angry' => 'weeb/senpaiCrazy',
		'gameplay/dialogue/speakers/spirit/spirit' => 'weeb/spiritFaceForward', 'gameplay/general/health-bar' => 'healthBar',
		'gameplay/general/sounds/miss-note-1' => 'missnote1', 'gameplay/general/sounds/miss-note-2' => 'missnote2',
		'gameplay/general/sounds/miss-note-3' => 'missnote3', 'gameplay/notestyles/funkin/note-splashes' => 'noteSplashes',
		'gameplay/notestyles/funkin/notes' => 'NOTE_assets', 'gameplay/songs/2hot/graphics/can-impact' => 'CanImpactParticle',
		'gameplay/songs/2hot/graphics/spraycan-explosion' => 'spraypaintExplosionEZ', 'gameplay/songs/2hot/sounds/darnell-lighter' => 'Darnell_Lighter',
		'gameplay/songs/2hot/sounds/kick-can-forward' => 'Kick_Can_FORWARD', 'gameplay/songs/2hot/sounds/kick-can-up' => 'Kick_Can_UP',
		'gameplay/songs/2hot/spraycan' => 'spraycanAtlas', 'gameplay/songs/darnell/cutscene/darnell-laugh' => 'cutscene/darnell_laugh',
		'gameplay/songs/darnell/cutscene/nene-laugh' => 'cutscene/nene_laugh', 'gameplay/songs/guns/sounds/cutscene-dialog' => 'tankSong2',
		'gameplay/songs/stress/story/sounds/cutscene-dialog' => 'stressCutscene', 'gameplay/songs/thorns/cutscene/senpai-fucking-dies' => 'Senpai_Dies',
		'gameplay/songs/ugh/sounds/bf-beep' => 'bfBeep', 'gameplay/songs/ugh/sounds/cutscene-dialog-1' => 'wellWellWell',
		'gameplay/songs/ugh/sounds/cutscene-dialog-2' => 'killYou', 'gameplay/stages/limoRide/bg-limo' => 'limo/bgLimo',
		'gameplay/stages/limoRide/fast-car' => 'limo/fastCarLol', 'gameplay/stages/limoRide/limo-dancer' => 'limo/limoDancer',
		'gameplay/stages/limoRide/limo-drive' => 'limo/limoDrive', 'gameplay/stages/limoRide/limo-sunset' => 'limo/limoSunset',
		'gameplay/stages/limoRide/sounds/car-pass-1' => 'carPass0', 'gameplay/stages/limoRide/sounds/car-pass-2' => 'carPass1',
		'gameplay/stages/mainStage/lol' => 'lol', 'gameplay/stages/mainStage/screencap-tier-image' => 'screencapTierImage',
		'gameplay/stages/mainStage/stage-back' => 'stageback', 'gameplay/stages/mainStage/stage-curtains' => 'stagecurtains',
		'gameplay/stages/mainStage/stage-front' => 'stagefront', 'gameplay/stages/mainStage/stage-light' => 'stage_light',
		'gameplay/stages/mainStage/week-54-prototype' => 'week54prototype', 'gameplay/stages/mainStage/zzzzzzzz' => 'zzzzzzzz',
		'gameplay/stages/mallEvil/background' => 'christmas/evilBG', 'gameplay/stages/mallEvil/snow' => 'christmas/evilSnow',
		'gameplay/stages/mallEvil/sounds/lights-off' => 'Lights_Shut_off', 'gameplay/stages/mallEvil/sounds/lights-on' => 'Lights_Turn_On',
		'gameplay/stages/mallEvil/tree' => 'christmas/evilTree', 'gameplay/stages/mallXmas/boppers-bottom' => 'christmas/bottomBop',
		'gameplay/stages/mallXmas/boppers-upper' => 'christmas/upperBop', 'gameplay/stages/mallXmas/escalator' => 'christmas/bgEscalator',
		'gameplay/stages/mallXmas/santa' => 'christmas/santa', 'gameplay/stages/mallXmas/snow-foreground' => 'christmas/fgSnow',
		'gameplay/stages/mallXmas/tree' => 'christmas/christmasTree', 'gameplay/stages/mallXmas/walls' => 'christmas/bgWalls',
		'gameplay/stages/phillyBlazin/lightning' => 'phillyBlazin/lightning', 'gameplay/stages/phillyBlazin/sky-blur' => 'phillyBlazin/skyBlur',
		'gameplay/stages/phillyBlazin/street-blur' => 'phillyBlazin/streetBlur', 'gameplay/stages/phillyStreets/philly-cars' => 'phillyStreets/phillyCars',
		'gameplay/stages/phillyStreets/philly-construction' => 'phillyStreets/phillyConstruction',
		'gameplay/stages/phillyStreets/philly-foreground' => 'phillyStreets/phillyForeground',
		'gameplay/stages/phillyStreets/philly-foreground-city' => 'phillyStreets/phillyForegroundCity',
		'gameplay/stages/phillyStreets/philly-highway' => 'phillyStreets/phillyHighway',
		'gameplay/stages/phillyStreets/philly-highway-lightmap' => 'phillyStreets/phillyHighwayLights_lightmap',
		'gameplay/stages/phillyStreets/philly-highway-lights' => 'phillyStreets/phillyHighwayLights',
		'gameplay/stages/phillyStreets/philly-skybox' => 'phillyStreets/phillySkybox',
		'gameplay/stages/phillyStreets/philly-skyline' => 'phillyStreets/phillySkyline',
		'gameplay/stages/phillyStreets/philly-smog' => 'phillyStreets/phillySmog',
		'gameplay/stages/phillyStreets/philly-traffic' => 'phillyStreets/phillyTraffic',
		'gameplay/stages/phillyStreets/philly-traffic-lightmap' => 'phillyStreets/phillyTraffic_lightmap',
		'gameplay/stages/phillyStreets/puddle' => 'phillyStreets/puddle', 'gameplay/stages/phillyStreets/spraycans' => 'SpraycanPile',
		'gameplay/stages/phillyTrain/behind-train' => 'philly/behindTrain', 'gameplay/stages/phillyTrain/city' => 'philly/city',
		'gameplay/stages/phillyTrain/sky' => 'philly/sky', 'gameplay/stages/phillyTrain/sounds/train-passes' => 'train_passes',
		'gameplay/stages/phillyTrain/street' => 'philly/street', 'gameplay/stages/phillyTrain/train' => 'philly/train',
		'gameplay/stages/school/bg-freaks' => 'weeb/bgFreaks', 'gameplay/stages/school/petals' => 'weeb/petals',
		'gameplay/stages/schoolErect/weeb-back-trees' => 'weeb/weebTreesBack', 'gameplay/stages/schoolErect/weeb-school' => 'weeb/weebSchool',
		'gameplay/stages/schoolErect/weeb-sky' => 'weeb/weebSky', 'gameplay/stages/schoolErect/weeb-street' => 'weeb/weebStreet',
		'gameplay/stages/schoolErect/weeb-trees' => 'weeb/weebTrees', 'gameplay/stages/schoolEvil/evil-school' => 'weeb/animatedEvilSchool',
		'gameplay/stages/spookyMansion/sounds/thunder-1' => 'thunder_1', 'gameplay/stages/spookyMansion/sounds/thunder-2' => 'thunder_2',
		'gameplay/stages/tankmanBattlefield/distorto/distorto' => 'DISTORTO', 'gameplay/stages/tankmanBattlefield/smoke-left' => 'smokeLeft',
		'gameplay/stages/tankmanBattlefield/smoke-right' => 'smokeRight', 'gameplay/stages/tankmanBattlefield/tank-0' => 'tank0',
		'gameplay/stages/tankmanBattlefield/tank-1' => 'tank1', 'gameplay/stages/tankmanBattlefield/tank-2' => 'tank2',
		'gameplay/stages/tankmanBattlefield/tank-3' => 'tank3', 'gameplay/stages/tankmanBattlefield/tank-4' => 'tank4',
		'gameplay/stages/tankmanBattlefield/tank-5' => 'tank5', 'gameplay/stages/tankmanBattlefield/tank-buildings' => 'tankBuildings',
		'gameplay/stages/tankmanBattlefield/tank-clouds' => 'tankClouds', 'gameplay/stages/tankmanBattlefield/tank-ground' => 'tankGround',
		'gameplay/stages/tankmanBattlefield/tank-mountains' => 'tankMountains', 'gameplay/stages/tankmanBattlefield/tank-rolling' => 'tankRolling',
		'gameplay/stages/tankmanBattlefield/tank-ruins' => 'tankRuins', 'gameplay/stages/tankmanBattlefield/tank-sky' => 'tankSky',
		'gameplay/stages/tankmanBattlefield/tank-watchtower' => 'tankWatchtower', 'gameplay/stages/tankmanBattlefield/tankman-killed' => 'tankmanKilled1',
		'ui/backspace' => 'backspace', 'ui/input-offsets/sound-test' => 'soundTest', 'ui/loading/funkay' => 'funkay',
		'ui/main-menu/cancel-menu' => 'cancelMenu', 'ui/main-menu/confirm-menu' => 'confirmMenu', 'ui/main-menu/menu-bg' => 'menuBG',
		'ui/main-menu/menu-bg-magenta' => 'menuBGMagenta', 'ui/main-menu/menu-desat' => 'menuDesat', 'ui/main-menu/scroll-menu' => 'scrollMenu',
		'ui/options/alphabet' => 'alphabet', 'ui/pause/music/alternate/bf-lol' => 'pauseAlt/bfLol',
		'ui/pause/music/alternate/pause-bg' => 'pauseAlt/pauseBG', 'ui/pause/music/alternate/pause-ui' => 'pauseAlt/pauseUI',
		'ui/pause/music/breakfast/breakfast' => 'breakfast', 'ui/story-mode/levels/tutorial' => 'storymenu/titles/tutorial',
		'ui/story-mode/levels/week1' => 'storymenu/titles/week1', 'ui/story-mode/levels/week2' => 'storymenu/titles/week2',
		'ui/story-mode/levels/week3' => 'storymenu/titles/week3', 'ui/story-mode/levels/week4' => 'storymenu/titles/week4',
		'ui/story-mode/levels/week5' => 'storymenu/titles/week5', 'ui/story-mode/levels/week6' => 'storymenu/titles/week6',
		'ui/story-mode/levels/week7' => 'storymenu/titles/week7', 'ui/story-mode/levels/weekend1' => 'storymenu/titles/weekend1',
		'ui/title/gf-dance-title' => 'gfDanceTitle', 'ui/title/logo-bumpin' => 'logoBumpin', 'ui/title/newgrounds-logo' => 'newgrounds_logo'
	];

	/** El nombre de antes de una imagen, un atlas o un sonido del juego (sin extensión); null si no es uno de esos. */
	public static function old(key:String):String
	{
		if (!key.startsWith('gameplay/') && !key.startsWith('ui/'))
			return null;
		var name:String = NAMES.get(key);
		if (name != null)
			return name;
		for (folder in FOLDERS)
			if (key.startsWith(folder[0]))
				return folder[1] + key.substr(folder[0].length);
		return null;
	}
}
#end
