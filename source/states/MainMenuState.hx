package states;

import flixel.FlxObject;
import flixel.effects.FlxFlicker;
import lime.app.Application;
import states.editors.MasterEditorMenu;
import options.OptionsState;

enum MainMenuColumn {
	LEFT;
	CENTER;
	RIGHT;
}

class MainMenuState extends MusicBeatState
{
	public static var fluxEngineVersion:String = flux.FluxInfo.VERSION; // Versión de Flux Engine (fork de Psych)
	public static var psychEngineVersion:String = '1.0.4'; // This is also used for Discord RPC
	public static var curSelected:Int = 0;
	public static var curColumn:MainMenuColumn = CENTER;
	var allowMouse:Bool = true; //Turn this off to block mouse movement in menus

	var menuItems:FlxTypedGroup<FlxSprite>;
	var leftItem:FlxSprite;
	var rightItem:FlxSprite;

	//Centered/Text options
	var optionShit:Array<String> = [
		'story_mode',
		'freeplay',
		#if MODS_ALLOWED 'mods', #end
		'credits'
	];

	var leftOption:String = #if ACHIEVEMENTS_ALLOWED 'achievements' #else null #end;
	var rightOption:String = 'options';

	var magenta:FlxSprite;
	var camFollow:FlxObject;

	// Flux Engine: el menú propio de un mod (data/mainmenu.json, ver source/flux/menus); null si es el de siempre
	var look:flux.menus.FluxMenuData = null;
	var lookButtons:Map<String, Dynamic> = [];
	var freeKeys:Bool = false;
	var problemText:FlxText;

	static var showOutdatedWarning:Bool = true;
	override function create()
	{
		super.create();

		#if MODS_ALLOWED
		Mods.pushGlobalMods();
		#end
		Mods.loadTopMod();

		#if DISCORD_ALLOWED
		// Updating Discord Rich Presence
		DiscordClient.changePresence("In the Menus", null);
		#end

		persistentUpdate = persistentDraw = true;

		var yScroll:Float = 0.25;
		var bgImage:String = 'menuBG';
		var flashImage:String = 'menuDesat';
		look = flux.menus.FluxMenuLook.main; // Flux Engine
		if (look != null)
		{
			Mods.currentModDirectory = look.mod;
			optionShit = look.items();
			leftOption = look.side('leftOption');
			rightOption = look.side('rightOption');
			yScroll = flux.menus.FluxMenuData.number(look.main, 'bgScrollSpeed', yScroll);
			bgImage = look.image('bgImage', bgImage);
			flashImage = look.image('flashImage', flashImage);
			freeKeys = look.free();
		}
		var bg:FlxSprite = new FlxSprite(-80).loadGraphic(Paths.image(bgImage));
		bg.antialiasing = ClientPrefs.data.antialiasing;
		bg.scrollFactor.set(0, yScroll);
		bg.setGraphicSize(Std.int(bg.width * 1.175));
		bg.updateHitbox();
		bg.screenCenter();
		add(bg);

		camFollow = new FlxObject(0, 0, 1, 1);
		add(camFollow);

		magenta = new FlxSprite(-80).loadGraphic(Paths.image(flashImage));
		magenta.antialiasing = ClientPrefs.data.antialiasing;
		magenta.scrollFactor.set(0, yScroll);
		magenta.setGraphicSize(Std.int(magenta.width * 1.175));
		magenta.updateHitbox();
		magenta.screenCenter();
		magenta.visible = false;
		magenta.color = 0xFFfd719b;
		if (look != null) magenta.color = flux.menus.FluxMenuData.color(flux.menus.FluxMenuData.string(look.main, 'flashColor'), magenta.color);
		add(magenta);

		menuItems = new FlxTypedGroup<FlxSprite>();
		add(menuItems);

		for (num => option in optionShit)
		{
			var item:FlxSprite = createMenuItem(option, 0, (num * 140) + 90);
			item.y += (4 - optionShit.length) * 70; // Offsets for when you have anything other than 4 items
			item.screenCenter(X);
			if (look != null) flux.menus.FluxMenuLook.place(look, item, option, num, optionShit.length);
		}
		if (look != null)
			for (num => button in look.buttons()) // los botones propios van después de las opciones
			{
				menuItems.add(flux.menus.FluxMenuButton.make(button));
				optionShit.push('custom:$num');
				lookButtons.set('custom:$num', button);
			}

		if (leftOption != null)
			leftItem = createMenuItem(leftOption, 60, 490);
		if (rightOption != null)
		{
			rightItem = createMenuItem(rightOption, FlxG.width - 60, 490);
			rightItem.x -= rightItem.width;
		}
		if (look != null)
		{
			if (leftItem != null) flux.menus.FluxMenuLook.place(look, leftItem, 'leftItem', -1, 0);
			if (rightItem != null) flux.menus.FluxMenuLook.place(look, rightItem, 'rightItem', -1, 0);
		}

		var fluxVer:FlxText = new FlxText(12, FlxG.height - 64, 0, flux.FluxInfo.NAME + " v" + fluxEngineVersion, 12);
		fluxVer.scrollFactor.set();
		fluxVer.setFormat(Paths.font("vcr.ttf"), 16, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		add(fluxVer);
		var psychVer:FlxText = new FlxText(12, FlxG.height - 44, 0, "Psych Engine v" + psychEngineVersion, 12);
		psychVer.scrollFactor.set();
		psychVer.setFormat(Paths.font("vcr.ttf"), 16, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		add(psychVer);
		var fnfVer:FlxText = new FlxText(12, FlxG.height - 24, 0, "Friday Night Funkin' v" + Application.current.meta.get('version'), 12);
		fnfVer.scrollFactor.set();
		fnfVer.setFormat(Paths.font("vcr.ttf"), 16, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		add(fnfVer);
		if (look != null) // Flux Engine
			fluxVer.visible = psychVer.visible = fnfVer.visible = flux.menus.FluxMenuData.bool(look.main, 'showVersion', true);
		changeItem();

		#if ACHIEVEMENTS_ALLOWED
		// Unlocks "Freaky on a Friday Night" achievement if it's a Friday and between 18:00 PM and 23:59 PM
		var leDate = Date.now();
		if (leDate.getDay() == 5 && leDate.getHours() >= 18)
			Achievements.unlock('friday_night_play');

		#if MODS_ALLOWED
		Achievements.reloadList();
		#end
		#end

		#if CHECK_FOR_UPDATES
		if (showOutdatedWarning && ClientPrefs.data.checkForUpdates && substates.OutdatedSubState.updateVersion != psychEngineVersion) {
			persistentUpdate = false;
			showOutdatedWarning = false;
			openSubState(new substates.OutdatedSubState());
		}
		#end

		FlxG.camera.follow(camFollow, null, 0.15);
	}

	function createMenuItem(name:String, x:Float, y:Float):FlxSprite
	{
		var menuItem:FlxSprite = new FlxSprite(x, y);
		menuItem.frames = Paths.getSparrowAtlas('mainmenu/menu_$name');
		menuItem.animation.addByPrefix('idle', '$name idle', 24, true);
		menuItem.animation.addByPrefix('selected', '$name selected', 24, true);
		menuItem.animation.play('idle');
		menuItem.updateHitbox();
		
		menuItem.antialiasing = ClientPrefs.data.antialiasing;
		menuItem.scrollFactor.set();
		menuItems.add(menuItem);
		return menuItem;
	}

	var selectedSomethin:Bool = false;

	var timeNotMoving:Float = 0;
	override function update(elapsed:Float)
	{
		if (FlxG.sound.music.volume < 0.8)
			FlxG.sound.music.volume = Math.min(FlxG.sound.music.volume + 0.5 * elapsed, 0.8);

		if (!selectedSomethin)
		{
			if (freeKeys) moveFree(); // Flux Engine: las opciones no están en una columna
			else
			{
				if (controls.UI_UP_P)
					changeItem(-1);

				if (controls.UI_DOWN_P)
					changeItem(1);
			}

			var allowMouse:Bool = allowMouse;
			if (allowMouse && ((FlxG.mouse.deltaScreenX != 0 && FlxG.mouse.deltaScreenY != 0) || FlxG.mouse.justPressed)) //FlxG.mouse.deltaScreenX/Y checks is more accurate than FlxG.mouse.justMoved
			{
				allowMouse = false;
				FlxG.mouse.visible = true;
				timeNotMoving = 0;

				var selectedItem:FlxSprite;
				switch(curColumn)
				{
					case CENTER:
						selectedItem = menuItems.members[curSelected];
					case LEFT:
						selectedItem = leftItem;
					case RIGHT:
						selectedItem = rightItem;
				}

				if(leftItem != null && FlxG.mouse.overlaps(leftItem))
				{
					allowMouse = true;
					if(selectedItem != leftItem)
					{
						curColumn = LEFT;
						changeItem();
					}
				}
				else if(rightItem != null && FlxG.mouse.overlaps(rightItem))
				{
					allowMouse = true;
					if(selectedItem != rightItem)
					{
						curColumn = RIGHT;
						changeItem();
					}
				}
				else
				{
					var dist:Float = -1;
					var distItem:Int = -1;
					for (i in 0...optionShit.length)
					{
						var memb:FlxSprite = menuItems.members[i];
						if(FlxG.mouse.overlaps(memb))
						{
							var distance:Float = Math.sqrt(Math.pow(memb.getGraphicMidpoint().x - FlxG.mouse.screenX, 2) + Math.pow(memb.getGraphicMidpoint().y - FlxG.mouse.screenY, 2));
							if (dist < 0 || distance < dist)
							{
								dist = distance;
								distItem = i;
								allowMouse = true;
							}
						}
					}

					if(distItem != -1 && selectedItem != menuItems.members[distItem])
					{
						curColumn = CENTER;
						curSelected = distItem;
						changeItem();
					}
				}
			}
			else
			{
				timeNotMoving += elapsed;
				if(timeNotMoving > 2) FlxG.mouse.visible = false;
			}
			if(FlxG.mouse.visible) for (memb in menuItems) if(flux.input.FluxCursor.over(memb)) break; // Flux Engine: el cursor cambia

			if (!freeKeys) switch(curColumn)
			{
				case CENTER:
					if(controls.UI_LEFT_P && leftOption != null)
					{
						curColumn = LEFT;
						changeItem();
					}
					else if(controls.UI_RIGHT_P && rightOption != null)
					{
						curColumn = RIGHT;
						changeItem();
					}

				case LEFT:
					if(controls.UI_RIGHT_P)
					{
						curColumn = CENTER;
						changeItem();
					}

				case RIGHT:
					if(controls.UI_LEFT_P)
					{
						curColumn = CENTER;
						changeItem();
					}
			}

			if (controls.BACK)
			{
				selectedSomethin = true;
				FlxG.mouse.visible = false;
				FlxG.sound.play(Paths.sound('cancelMenu'));
				MusicBeatState.switchState(new TitleState());
			}

			if ((controls.ACCEPT || (FlxG.mouse.justPressed && allowMouse)) && !openPage())
			{
				FlxG.sound.play(Paths.sound('confirmMenu'));
				selectedSomethin = true;
				FlxG.mouse.visible = false;

				if (ClientPrefs.data.flashing)
					FlxFlicker.flicker(magenta, 1.1, 0.15, false);

				var item:FlxSprite;
				var option:String;
				switch(curColumn)
				{
					case CENTER:
						option = optionShit[curSelected];
						item = menuItems.members[curSelected];

					case LEFT:
						option = leftOption;
						item = leftItem;

					case RIGHT:
						option = rightOption;
						item = rightItem;
				}

				FlxFlicker.flicker(item, 1, 0.06, false, false, function(flick:FlxFlicker)
				{
					switch (option)
					{
						case 'story_mode':
							MusicBeatState.switchState(new StoryMenuState());
						case 'freeplay':
							MusicBeatState.switchState(new FreeplayState());

						#if MODS_ALLOWED
						case 'mods':
							MusicBeatState.switchState(new ModsMenuState());
						#end

						#if ACHIEVEMENTS_ALLOWED
						case 'achievements':
							MusicBeatState.switchState(new AchievementsMenuState());
						#end

						case 'credits':
							MusicBeatState.switchState(new CreditsState());
						case 'options':
							MusicBeatState.switchState(new OptionsState());
							OptionsState.onPlayState = false;
							if (PlayState.SONG != null)
							{
								PlayState.SONG.arrowSkin = null;
								PlayState.SONG.splashSkin = null;
								PlayState.stageUI = 'normal';
							}
						case 'donate':
							CoolUtil.browserLoad('https://ninja-muffin24.itch.io/funkin');
							selectedSomethin = false;
							item.visible = true;
						default:
							var problem:String = null;
							if (lookButtons.exists(option)) problem = flux.menus.FluxMenuButton.run(lookButtons.get(option), look.mod); // Flux Engine
							else trace('Menu Item ${option} doesn\'t do anything');
							if (problem != null || !lookButtons.exists(option)) stay(item, problem);
					}
				});
				
				for (memb in menuItems)
				{
					if(memb == item)
						continue;

					FlxTween.tween(memb, {alpha: 0}, 0.4, {ease: FlxEase.quadOut});
				}
			}
			#if desktop
			if (controls.justPressed('debug_1'))
			{
				selectedSomethin = true;
				FlxG.mouse.visible = false;
				MusicBeatState.switchState(new MasterEditorMenu());
			}
			#end
		}

		super.update(elapsed);
	}

	// Flux Engine: los botones propios que abren una página no salen del menú
	function openPage():Bool
	{
		var data:Dynamic = curColumn == CENTER ? lookButtons.get(optionShit[curSelected]) : null;
		if (data == null || flux.menus.FluxMenuData.string(data, 'action') != 'url') return false;
		FlxG.sound.play(Paths.sound('confirmMenu'));
		showProblem(flux.menus.FluxMenuButton.run(data, look.mod));
		return true;
	}

	// la opción elegida no abrió nada: vuelven las demás
	function stay(item:FlxSprite, problem:String)
	{
		selectedSomethin = false;
		item.visible = true;
		for (memb in menuItems)
		{
			FlxTween.cancelTweensOf(memb);
			memb.alpha = 1;
		}
		changeItem();
		showProblem(problem);
	}

	function showProblem(problem:String)
	{
		if (problem == null || problem.length < 1) return;
		if (problemText == null)
		{
			problemText = new FlxText(0, 24, FlxG.width, '', 20);
			problemText.setFormat(Paths.font("vcr.ttf"), 20, 0xFFFFB347, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
			problemText.scrollFactor.set();
			add(problemText);
		}
		problemText.text = problem;
		FlxTween.cancelTweensOf(problemText);
		problemText.alpha = 1;
		FlxTween.tween(problemText, {alpha: 0}, 1, {startDelay: 4});
	}

	// las flechas van al botón más cercano de ese lado
	function moveFree()
	{
		var x:Int = (controls.UI_RIGHT_P ? 1 : 0) - (controls.UI_LEFT_P ? 1 : 0);
		var y:Int = (controls.UI_DOWN_P ? 1 : 0) - (controls.UI_UP_P ? 1 : 0);
		if (x == 0 && y == 0) return;
		var to:Int = flux.menus.FluxMenuLook.nearest(menuItems.members, curColumn == LEFT ? leftItem : curColumn == RIGHT ? rightItem : menuItems.members[curSelected], x, y);
		if (to < 0) return;
		var item:FlxSprite = menuItems.members[to];
		curColumn = item == leftItem ? LEFT : item == rightItem ? RIGHT : CENTER;
		if (curColumn == CENTER) curSelected = to;
		changeItem();
	}

	function changeItem(change:Int = 0)
	{
		if(change != 0) curColumn = CENTER;
		if((curColumn == LEFT && leftItem == null) || (curColumn == RIGHT && rightItem == null)) curColumn = CENTER; // Flux Engine: el menú de un mod puede no tenerlas
		curSelected = FlxMath.wrap(curSelected + change, 0, optionShit.length - 1);
		FlxG.sound.play(Paths.sound('scrollMenu'));

		for (item in menuItems)
		{
			if (look != null) // Flux Engine: los botones de un mod pueden no tener animaciones
			{
				flux.menus.FluxMenuButton.select(item, false);
				continue;
			}
			item.animation.play('idle');
			item.centerOffsets();
		}

		var selectedItem:FlxSprite;
		switch(curColumn)
		{
			case CENTER:
				selectedItem = menuItems.members[curSelected];
			case LEFT:
				selectedItem = leftItem;
			case RIGHT:
				selectedItem = rightItem;
		}
		if (look != null) // Flux Engine
		{
			flux.menus.FluxMenuButton.select(selectedItem, true);
			camFollow.y = selectedItem.getMidpoint().y;
			return;
		}
		selectedItem.animation.play('selected');
		selectedItem.centerOffsets();
		camFollow.y = selectedItem.getGraphicMidpoint().y;
	}
}
