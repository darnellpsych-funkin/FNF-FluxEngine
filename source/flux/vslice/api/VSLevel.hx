package flux.vslice.api;

#if FLUX_VSLICE_SCRIPTS
import flux.vslice.FluxVSliceStory;
import flux.vslice.VSliceProp;
import flux.vslice.api.VSDialogue.IVSliceScripted;
import flux.vslice.modules.FluxVSliceModules.VSliceClassInfo;
import rulescript.RuleScriptInterp;

/**
 * Level de V-Slice: una semana del modo historia.
 *
 * Con script (`class X extends Level` en un .hxc) son una clase que extiende esta (FluxScriptedLevel): puede cambiar
 * las canciones, los nombres, si está bloqueada, el fondo y los props. Lo usa FluxVSliceStory.
 */
@:keep
class VSLevel implements IVSliceScripted
{
	/** De qué mod y archivo viene el script (null si no tiene). */
	public var scriptInfo:VSliceClassInfo;

	/** El intérprete del script (null si no tiene). Lo pone FluxVSliceModules. */
	public var scriptInterp:RuleScriptInterp;

	public var id(default, null):String;

	/** Lo que dice su JSON (data/levels/<id>.json). */
	public var _data:Dynamic = {};

	public function new(id:String, ?params:Dynamic)
		this.id = id;

	public function getSongs():Array<String>
		return Std.isOfType(_data.songs, Array) ? [for (song in (_data.songs : Array<Dynamic>)) Std.string(song)] : [];

	public function getTitle():String
		return _data.name != null ? Std.string(_data.name) : id;

	public function getCapsuleTitle():String
		return _data.capsule != null && _data.capsule.name != null ? Std.string(_data.capsule.name) : getTitle();

	/** Los nombres para la lista de canciones del modo historia. */
	public function getSongDisplayNames(difficulty:String):Array<String>
		return FluxVSliceStory.songNames(getSongs(), difficulty);

	public function isUnlocked():Bool
		return true;

	public function isVisible():Bool
		return _data.visible != false;

	/** Si el fondo es un color (y no un dibujo). */
	public function isBackgroundSimple():Bool
		return FluxVSliceStory.colorOf(_data.background) != null;

	public function getBackgroundColor():Int
	{
		var color:Null<Int> = FluxVSliceStory.colorOf(_data.background);
		return color != null ? color : FlxColor.WHITE;
	}

	public function buildBackground():FlxSprite
		return FluxVSliceStory.makeBackground(_data.background);

	public function buildProps(?existingProps:Array<VSliceProp>):Array<VSliceProp>
		return FluxVSliceStory.makeProps(_data.props);

	/** Las que están en todas sus canciones (las pone FluxVSliceWeeks). */
	public var _difficulties:Array<String>;

	public function getDifficulties():Array<String>
		return _difficulties != null ? _difficulties : [for (difficulty in backend.Difficulty.list) Paths.formatToSongPath(difficulty)];

	public function buildTitleGraphic():FlxSprite
		return new FlxSprite().loadGraphic(Paths.image(FluxVSliceAssets.imageKey(Std.string(_data.titleAsset))));

	public function toString():String
		return 'Level($id)';
}

/** LevelRegistry de V-Slice: las semanas de los mods de V-Slice (`LevelRegistry.instance.fetchEntry('week1')`). */
@:keep
class VSLevelRegistry
{
	public static var instance(get, never):VSLevelRegistry;
	static var _instance:VSLevelRegistry;

	static function get_instance():VSLevelRegistry
	{
		if (_instance == null)
			_instance = new VSLevelRegistry();
		return _instance;
	}

	function new() {}

	public function fetchEntry(id:String):VSLevel
	{
		for (level in FluxVSliceStory.levels)
			if (level.id == id)
			{
				var script:VSLevel = flux.vslice.modules.FluxVSliceModules.levelFor(id);
				var entry:VSLevel = script != null ? script : new VSLevel(id);
				entry._data = level.data;
				return entry;
			}
		return null;
	}

	public function hasEntry(id:String):Bool
		return fetchEntry(id) != null;

	public function listEntryIds():Array<String>
	{
		var ids:Array<String> = [];
		for (level in FluxVSliceStory.levels)
			if (!ids.contains(level.id))
				ids.push(level.id);
		return ids;
	}

	public function listSortedLevelIds():Array<String>
		return listEntryIds();
}
#end
