package options;

import states.MainMenuState;
import backend.StageData;

class OptionsState extends MusicBeatState
{
	var options:Array<String> = [
		'Note Colors',
		'Controls',
		'Adjust Delay and Combo',
		'Graphics',
		'Visuals',
		'Gameplay',
		'SK Options' // Flux Engine: optimización, accesibilidad y pantalla, con subcategorías (source/flux/options)
		#if FLUX_SCRIPTS_ALLOWED , 'Custom Scripts' #end // Flux Engine: los scripts de los jugadores (source/flux/scripting/custom)
		#if TRANSLATIONS_ALLOWED , 'Language' #end
	];
	private var grpOptions:FlxTypedGroup<Alphabet>;
	private static var curSelected:Int = 0;
	public static var menuBG:FlxSprite;
	public static var onPlayState:Bool = false;

	#if FLUX_VSLICE_SCRIPTS
	/** Flux Engine: el menú abierto y sus páginas, para los módulos .hxc de V-Slice que agregan opciones (flux.vslice.api.VSliceOptions) */
	public static var instance:OptionsState;
	public var optionsCodex(get, never):flux.vslice.api.VSliceOptions.VSCodex;
	var vsliceCodex:flux.vslice.api.VSliceOptions.VSCodex = null;

	function get_optionsCodex():flux.vslice.api.VSliceOptions.VSCodex
	{
		if (vsliceCodex == null) vsliceCodex = new flux.vslice.api.VSliceOptions.VSCodex();
		return vsliceCodex;
	}
	#end

	function openSelectedSubstate(label:String) {
		switch(label)
		{
			case 'Note Colors':
				openSubState(new options.NotesColorSubState());
			case 'Controls':
				openSubState(new options.ControlsSubState());
			case 'Graphics':
				openSubState(new options.GraphicsSettingsSubState());
			case 'Visuals':
				openSubState(new options.VisualsSettingsSubState());
			case 'Gameplay':
				openSubState(new options.GameplaySettingsSubState());
			case 'Adjust Delay and Combo':
				MusicBeatState.switchState(new options.NoteOffsetState());
			case 'Language':
				openSubState(new options.LanguageSubState());
			case 'SK Options': // Flux Engine
				openSubState(new flux.options.FluxOptionsMenu());
			#if FLUX_SCRIPTS_ALLOWED
			case 'Custom Scripts': // Flux Engine
				openSubState(new flux.scripting.custom.FluxCustomMenu());
			#end
			default: // Flux Engine: páginas de opciones de los scripts de LuaSlice y de los módulos de V-Slice
				#if FLUX_LUASLICE
				if (flux.luaslice.FluxLuaSliceOptions.open(this, label)) return;
				#end
				#if FLUX_VSLICE_SCRIPTS
				flux.vslice.api.VSliceOptions.FluxVSliceOptions.open(this, label);
				#end
		}
	}

	var selectorLeft:Alphabet;
	var selectorRight:Alphabet;

	override function create()
	{
		#if FLUX_VSLICE_SCRIPTS instance = this; #end
		#if DISCORD_ALLOWED
		DiscordClient.changePresence("Options Menu", null);
		#end

		var bg:FlxSprite = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
		bg.antialiasing = ClientPrefs.data.antialiasing;
		bg.color = 0xFFea71fd;
		bg.updateHitbox();

		bg.screenCenter();
		add(bg);

		grpOptions = new FlxTypedGroup<Alphabet>();
		add(grpOptions);

		#if FLUX_LUASLICE
		flux.luaslice.FluxLuaSliceOptions.prepare(this, options); // Flux Engine: scripts/options de LuaSlice y sus páginas
		#end
		regenOptions();

		selectorLeft = new Alphabet(0, 0, '>', true);
		add(selectorLeft);
		selectorRight = new Alphabet(0, 0, '<', true);
		add(selectorRight);

		changeSelection();
		ClientPrefs.saveSettings();

		super.create();
	}

	// Flux Engine: aparte, para rehacer la lista cuando un módulo agrega la suya (si son muchas, se achican para que entren)
	function regenOptions()
	{
		for (text in grpOptions.members) text.destroy();
		grpOptions.clear();

		var gap:Float = Math.min(92, 720 / options.length);
		for (num => option in options)
		{
			var optionText:Alphabet = new Alphabet(0, 0, Language.getPhrase('options_$option', option), true);
			if (gap < 90) optionText.setScale(optionText.scaleX * gap / 92);
			optionText.screenCenter();
			optionText.y += (gap * (num - (options.length / 2))) + 45 * gap / 92;
			grpOptions.add(optionText);
		}
		if (selectorLeft != null) changeSelection();
	}

	override function closeSubState()
	{
		super.closeSubState();
		ClientPrefs.saveSettings();
		#if DISCORD_ALLOWED
		DiscordClient.changePresence("Options Menu", null);
		#end
	}

	override function update(elapsed:Float) {
		super.update(elapsed);
		#if FLUX_VSLICE_SCRIPTS flux.vslice.api.VSliceOptions.FluxVSliceOptions.update(this); #end

		if (controls.UI_UP_P)
			changeSelection(-1);
		if (controls.UI_DOWN_P)
			changeSelection(1);

		if (controls.BACK)
		{
			FlxG.sound.play(Paths.sound('cancelMenu'));
			if(onPlayState)
			{
				StageData.loadDirectory(PlayState.SONG);
				LoadingState.loadAndSwitchState(new PlayState());
				FlxG.sound.music.volume = 0;
			}
			else MusicBeatState.switchState(new MainMenuState());
		}
		else if (controls.ACCEPT) openSelectedSubstate(options[curSelected]);
	}
	
	function changeSelection(change:Int = 0)
	{
		curSelected = FlxMath.wrap(curSelected + change, 0, options.length - 1);

		for (num => item in grpOptions.members)
		{
			item.targetY = num - curSelected;
			item.alpha = 0.6;
			if (item.targetY == 0)
			{
				item.alpha = 1;
				selectorLeft.x = item.x - 63;
				selectorLeft.y = item.y;
				selectorRight.x = item.x + item.width + 15;
				selectorRight.y = item.y;
			}
		}
		FlxG.sound.play(Paths.sound('scrollMenu'));
	}

	override function destroy()
	{
		ClientPrefs.loadPrefs();
		#if FLUX_VSLICE_SCRIPTS if (instance == this) instance = null; #end
		super.destroy();
	}
}