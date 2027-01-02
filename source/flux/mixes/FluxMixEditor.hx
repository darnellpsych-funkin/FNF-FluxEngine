package flux.mixes;

import backend.WeekData;
import flux.editors.FluxFormEditor;

/**
 * Flux Engine: el editor de mixes (menú de editores, tecla 7 > Mixes Editor). Dice de qué canción es cada mix cuando el nombre
 * no alcanza, y lo guarda en `data/mixes.json` del mod elegido abajo en el menú de editores (ver FluxMixConfig).
 *
 * La idea viene del Mixes Editor de Cheetah Engine (ver FluxMixes). Está hecho de nuevo: además de marcar canciones normales
 * y Erect, sirve para el mix de cualquier personaje.
 */
class FluxMixEditor extends FluxFormEditor
{
	static inline var AUTO:String = 'Automático (por el nombre)';
	static inline var ALONE:String = 'Canción aparte';
	static inline var MIX:String = 'Mix de otra canción';

	var config:FluxMixConfig;
	var songs:Map<String, String> = new Map(); // ruta => nombre
	var folders:Map<String, String> = new Map();
	var paths:Array<String> = [];

	override function create()
	{
		heading = 'Editor de mixes';
		config = FluxMixConfig.of(filePath());
		WeekData.reloadWeekFiles(false);
		for (name in WeekData.weeksList)
		{
			var week:WeekData = WeekData.weeksLoaded.get(name);
			if (week == null || week.songs == null) continue;
			for (song in week.songs)
			{
				var path:String = Paths.formatToSongPath(Std.string(song[0]));
				if (songs.exists(path)) continue;
				songs.set(path, Std.string(song[0]));
				folders.set(path, week.folder);
				paths.push(path);
			}
		}
		super.create();
	}

	override function filePath():String
	{
		var mod:String = Mods.currentModDirectory;
		return Paths.mods((mod != null && mod.length > 0 ? '$mod/' : '') + FluxMixes.FILE);
	}

	override function save():Bool
		return write(filePath(), config.toJson());

	/** Lo que sale del nombre. */
	function guess(path:String):FluxMixNames.FluxMixName
	{
		var folder:String = Mods.currentModDirectory;
		Mods.currentModDirectory = folders.get(path);
		var name = FluxMixNames.parse(songs.get(path), @:privateAccess FluxMixes.isCharacter);
		Mods.currentModDirectory = folder;
		return (name != null && songs.exists(Paths.formatToSongPath(name.base))) ? name : null;
	}

	function describe(path:String):{text:String, color:FlxColor}
	{
		var entry:FluxMixConfig.FluxMixEntry = config.get(path);
		var of:String = null, erect:Bool = false, character:String = null;
		if (entry != null)
		{
			of = entry.of;
			erect = entry.erect;
			character = entry.character;
			if (of == null) return {text: character != null ? 'se juega con ${FluxMixes.nameOf(character)}' : '', color: 0xFFFFE08A};
		}
		else
		{
			var name = guess(path);
			if (name == null) return {text: '', color: FlxColor.WHITE};
			of = Paths.formatToSongPath(name.base);
			erect = name.erect;
			character = name.character;
		}
		var base:String = songs.exists(of) ? songs.get(of) : of;
		var kind:String = (erect ? 'Erect' : 'mix') + (character != null ? ' de ${FluxMixes.nameOf(character)}' : '');
		return {text: '$kind de $base', color: erect ? 0xFFFF9AC8 : 0xFF9AE0FF};
	}

	override function listRows():Array<FluxRow>
		return [for (path in paths) {
			var info = describe(path);
			{id: path, label: songs.get(path) + (info.text.length > 0 ? '  -  ${info.text}' : ''), color: info.color};
		}];

	override function rowFields(row:FluxRow):Array<FluxField>
	{
		var path:String = row.id;
		var entry:FluxMixConfig.FluxMixEntry = config.get(path);
		var mod:String = folders.get(path);
		var list:Array<FluxField> = [
			{
				label: 'Qué es', kind: CHOICE, choices: () -> [AUTO, ALONE, MIX],
				help: 'Automático: sale del nombre, como "Bopeebo Erect" o "Bopeebo (Pico Mix)".',
				get: () -> entry == null ? AUTO : entry.of == null ? ALONE : MIX,
				set: function(value:Dynamic)
				{
					var name = guess(path);
					switch (Std.string(value))
					{
						case AUTO: config.remove(path);
						case ALONE: config.set(path, null, false, null, true);
						default: config.set(path, name != null ? Paths.formatToSongPath(name.base) : other(path), name != null && name.erect, name != null ? name.character : null, false);
					}
				}
			}
		];
		if (entry != null && entry.of != null)
		{
			list.push({
				label: 'Canción original', kind: CHOICE, choices: () -> [for (one in paths) if (one != path) songs.get(one)],
				help: 'En Freeplay, el mix sale con esta canción.',
				get: () -> songs.exists(entry.of) ? songs.get(entry.of) : entry.of,
				set: function(value:Dynamic) entry.of = Paths.formatToSongPath(Std.string(value))
			});
			list.push({
				label: 'Es la versión Erect', kind: BOOL,
				help: 'Sus dificultades salen después de las de la canción original.',
				get: () -> entry.erect, set: function(value:Dynamic) entry.erect = value == true
			});
		}
		if (entry != null)
			list.push({
				label: 'Se juega con', kind: TEXT,
				help: entry.of != null ? 'El personaje que se elige con TAB en Freeplay: bf, pico, gf... Vacío: el mismo que la original.' : 'El personaje de la canción: bf, pico, gf... Vacío: el de su semana.',
				get: () -> entry.character, set: function(value:Dynamic)
				{
					var text:String = Std.string(value).trim();
					entry.character = text.length > 0 ? FluxMixNames.characterId(text) : null;
				}
			});
		list.push({
			label: 'Viene de', kind: ACTION, get: () -> mod != null && mod.length > 0 ? mod : 'El juego', help: 'La ruta de la canción es $path'
		});
		return list;
	}

	function other(path:String):String
	{
		for (one in paths) if (one != path) return one;
		return path;
	}
}
