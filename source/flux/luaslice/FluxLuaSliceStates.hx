package flux.luaslice;

#if FLUX_LUASLICE
import flixel.FlxState;
import states.PlayState;

/**
 * Los scripts de LuaSlice de los menús, uno por pantalla (como en LuaSlice):
 *
 *  - `<Clase>.luag` (MainMenuState.luag, FreeplayState.luag, TitleState.luag...): onCreate.
 *  - `scripts/menu` en el menú principal (onCreate), `scripts/freeplay` (onFreeplayCreate,
 *    onFreeplayUpdate, onFreeplayClose) y `scripts/story` (onStoryCreate, onStoryUpdate,
 *    onStoryClose). `scripts/options` lo carga FluxLuaSliceOptions al abrir las opciones.
 *
 * Todos reciben onUpdate(elapsed), onBeatHit(beat), onStepHit(step) y onDestroy, y los
 * eventos de V-Slice de su pantalla.
 */
class FluxLuaSliceStates
{
	public static var managers(default, null):Array<FluxLuaSlice> = [];

	static var initialized:Bool = false;

	public static function init():Void
	{
		if (initialized)
			return;
		initialized = true;
		FlxG.signals.preStateSwitch.add(onPreStateSwitch);
		FlxG.signals.postStateSwitch.add(onPostStateSwitch);
		FlxG.signals.postUpdate.add(onPostUpdate);
	}

	static function onPreStateSwitch():Void
	{
		for (manager in managers.copy())
		{
			switch (manager.kind)
			{
				case 'freeplay':
					manager.callHook('onFreeplayClose');
				case 'story':
					manager.callHook('onStoryClose');
				default:
			}
			manager.destroy();
		}
		managers = [];
	}

	static function onPostStateSwitch():Void
	{
		var state:FlxState = FlxG.state;
		if (state == null || Std.isOfType(state, PlayState) || FluxLuaSliceMods.list().length == 0)
			return;
		var name:String = Type.getClassName(Type.getClass(state)).split('.').pop();
		start(state, 'state', FluxLuaSliceMods.classScripts(name), 'onCreate');
		switch (name)
		{
			case 'MainMenuState':
				start(state, 'menu', FluxLuaSliceMods.stateScripts('menu'), 'onCreate');
			case 'FreeplayState':
				start(state, 'freeplay', FluxLuaSliceMods.stateScripts('freeplay'), 'onFreeplayCreate');
			case 'StoryMenuState':
				start(state, 'story', FluxLuaSliceMods.stateScripts('story'), 'onStoryCreate');
			default:
		}
	}

	/** Carga los scripts para esa pantalla y llama a su función de inicio (null si no hay scripts). */
	public static function start(state:FlxState, kind:String, files:Array<FluxLuaSliceMods.LuaSliceFile>, createHook:String):FluxLuaSlice
	{
		if (state == null || files == null || files.length == 0)
			return null;
		var manager:FluxLuaSlice = new FluxLuaSlice(state, kind);
		for (file in files)
			manager.load(file.path, file.mod);
		managers.push(manager);
		manager.callHook(createHook);
		return manager;
	}

	static function onPostUpdate():Void
	{
		if (managers.length == 0)
			return;
		var elapsed:Float = FlxG.elapsed;
		for (manager in managers.copy())
		{
			if (manager.destroyed || manager.owner != FlxG.state)
				continue;
			manager.callHook('onUpdate', [elapsed]);
			switch (manager.kind)
			{
				case 'freeplay':
					manager.callHook('onFreeplayUpdate', [elapsed]);
				case 'story':
					manager.callHook('onStoryUpdate', [elapsed]);
				default:
			}
		}
	}

	/** Lo llama MusicBeatState.beatHit. */
	public static function beatHit(state:FlxState, beat:Int):Void
	{
		for (manager in managers.copy())
			if (!manager.destroyed && manager.owner == state)
				manager.callHook('onBeatHit', [beat]);
	}

	/** Lo llama MusicBeatState.stepHit. */
	public static function stepHit(state:FlxState, step:Int):Void
	{
		for (manager in managers.copy())
			if (!manager.destroyed && manager.owner == state)
				manager.callHook('onStepHit', [step]);
	}
}
#end
