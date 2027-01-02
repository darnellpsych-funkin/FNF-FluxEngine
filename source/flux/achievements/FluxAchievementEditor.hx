package flux.achievements;

#if ACHIEVEMENTS_ALLOWED
import backend.WeekData;
import flux.editors.FluxFormEditor;

/**
 * Flux Engine: el editor de logros (menú de editores, tecla 7 > Achievement Editor). Crea y cambia los del
 * `data/achievements.json` del mod elegido abajo en el menú de editores, que es el archivo de logros de Psych, y elige cómo se
 * consiguen sin escribir un script (FluxAchievementRules).
 *
 * La idea viene del Achievement Editor de Cheetah Engine (https://github.com/Cheetahbrawl291/FNFCheetahEngine, licencia
 * Apache 2.0), de Cheetah e IamDanteDev. Está hecho de nuevo: allá los logros quedan en la partida guardada; acá van en el
 * mod, así que se pueden compartir.
 */
class FluxAchievementEditor extends FluxFormEditor
{
	static final WHENS:Array<String> = ['', 'song', 'week'];
	static final WHEN_NAMES:Array<String> = ['Con un evento o un script', 'Al terminar una canción', 'Al terminar una semana'];
	static inline var ANY:String = 'Cualquiera';

	var list:Array<Dynamic> = [];
	var songs:Array<String> = [ANY];
	var weeks:Array<String> = [ANY];
	var difficulties:Array<String> = [ANY];

	var icon:FlxSprite;
	var iconText:FlxText;

	override function create()
	{
		heading = 'Editor de logros';
		extraHelp = ['N: nuevo', 'Supr: borrar', 'Shift+Arriba / Abajo: mover'];
		load();

		WeekData.reloadWeekFiles(null);
		for (name in WeekData.weeksList)
		{
			weeks.push(name);
			var week:WeekData = WeekData.weeksLoaded.get(name);
			if (week == null) continue;
			if (week.songs != null)
				for (song in week.songs) if (!songs.contains(Std.string(song[0]))) songs.push(Std.string(song[0]));
			var own:Array<String> = (week.difficulties != null && week.difficulties.trim().length > 0) ? [for (one in week.difficulties.split(',')) one.trim()] : Difficulty.defaultList;
			for (one in own) if (one.length > 0 && !difficulties.contains(one)) difficulties.push(one);
		}
		super.create();
	}

	override function makeMore():Void
	{
		icon = new FlxSprite(FluxFormEditor.FIELD_X + 16, 546);
		add(icon);
		iconText = makeText(FluxFormEditor.FIELD_X + 130, 556, FluxFormEditor.FIELD_WIDTH - 150, 16, '');
	}

	override function filePath():String
	{
		var mod:String = Mods.currentModDirectory;
		return Paths.mods((mod != null && mod.length > 0 ? '$mod/' : '') + 'data/achievements.json');
	}

	function load():Void
	{
		#if sys
		if (!FileSystem.exists(filePath())) return;
		try
		{
			var data:Dynamic = tjson.TJSON.parse(File.getContent(filePath()));
			if (Std.isOfType(data, Array)) list = [for (one in (data : Array<Dynamic>)) if (one != null) one];
		}
		catch (e:Dynamic)
		{
			trace('[SK] ${filePath()}: $e');
		}
		#end
	}

	override function save():Bool
	{
		for (i => one in list)
			for (j => other in list)
				if (i != j && one.save == other.save)
				{
					say('Hay dos logros con el id "${one.save}". Cambia uno antes de guardar.', FlxColor.RED);
					return false;
				}
		if (!write(filePath(), haxe.Json.stringify(list, '\t'))) return false;
		#if MODS_ALLOWED Achievements.reloadList(); #end
		return true;
	}

	override function listRows():Array<FluxRow>
		return [for (i => one in list) {
			id: '$i', label: one.name != null ? Std.string(one.name) : '(sin nombre)',
			color: one.hidden == true ? 0xFFB8B0C4 : FlxColor.WHITE
		}];

	static function rule(one:Dynamic):Dynamic
		return Reflect.field(one, 'unlock');

	static function optional(object:Dynamic, name:String, value:Dynamic):Void
		if (value == null || value == '' || value == false || value == 0 || value == ANY) Reflect.deleteField(object, name); else Reflect.setField(object, name, value);

	override function rowFields(row:FluxRow):Array<FluxField>
	{
		var one:Dynamic = list[Std.parseInt(row.id)];
		if (one == null) return [];
		var own:Dynamic = rule(one);
		var when:Int = own != null ? Std.int(Math.max(0, WHENS.indexOf(Std.string(own.when)))) : 0;
		var fields:Array<FluxField> = [
			{label: 'Nombre', kind: TEXT, get: () -> one.name, set: function(v:Dynamic) one.name = v},
			{label: 'Descripción', kind: TEXT, help: 'Lo que hay que hacer para conseguirlo.', get: () -> one.description, set: function(v:Dynamic) one.description = v},
			{
				label: 'Id', kind: TEXT, help: 'Con qué nombre se guarda: letras, números, - y _. Es el que usan el evento Unlock Achievement y los scripts.',
				get: () -> one.save, set: function(v:Dynamic)
				{
					var id:String = ~/[^A-Za-z0-9_\-]+/g.replace(Std.string(v).trim(), '_');
					if (id.length > 0) one.save = id;
				}
			},
			{label: 'Secreto', kind: BOOL, help: 'En el menú de logros sale como ??? hasta conseguirlo.', get: () -> one.hidden == true, set: function(v:Dynamic) optional(one, 'hidden', v)},
			{
				label: 'Cómo se consigue', kind: CHOICE, choices: () -> WHEN_NAMES,
				help: 'Con un evento: agrega Unlock Achievement en el chart, con el id en Value 1. Con un script: unlockAchievement(\'id\').',
				get: () -> WHEN_NAMES[when], set: function(v:Dynamic)
				{
					var now:String = WHENS[Std.int(Math.max(0, WHEN_NAMES.indexOf(Std.string(v))))];
					if (now.length < 1) Reflect.deleteField(one, 'unlock');
					else if (own != null)
					{
						own.when = now;
						Reflect.deleteField(own, 'name');
					}
					else Reflect.setField(one, 'unlock', {when: now});
				}
			}
		];
		if (when > 0)
		{
			fields.push({
				label: when == 1 ? 'Qué canción' : 'Qué semana', kind: CHOICE, choices: () -> when == 1 ? songs : weeks,
				get: () -> own.name != null ? own.name : ANY, set: function(v:Dynamic) optional(own, 'name', v)
			});
			fields.push({
				label: 'Dificultad', kind: CHOICE, choices: () -> difficulties,
				get: () -> own.difficulty != null ? own.difficulty : ANY, set: function(v:Dynamic) optional(own, 'difficulty', v)
			});
			fields.push({label: 'Sin fallar', kind: BOOL, get: () -> own.noMiss == true, set: function(v:Dynamic) optional(own, 'noMiss', v)});
			fields.push({
				label: 'Precisión mínima (%)', kind: NUMBER, min: 0, max: 100, step: 5, help: '0: no importa.',
				get: () -> own.rating != null ? own.rating : 0, set: function(v:Dynamic) optional(own, 'rating', v)
			});
		}
		fields.push({
			label: 'Cuántas veces', kind: NUMBER, min: 0, max: 1000000, step: 1,
			help: '0: se consigue la primera vez. Más de 0: sale una barra de progreso, y cada vez suma 1.',
			get: () -> one.maxScore != null ? one.maxScore : 0, set: function(v:Dynamic)
			{
				optional(one, 'maxScore', v);
				if (one.maxScore == null) Reflect.deleteField(one, 'maxDecimals');
				else if (one.maxDecimals == null) one.maxDecimals = 0;
			}
		});
		fields.push({label: 'Ver cómo sale', kind: ACTION, help: 'Muestra el aviso del logro. No lo consigue.', run: () -> preview(one)});
		return fields;
	}

	function preview(one:Dynamic):Void
	{
		var id:String = Std.string(one.save);
		var old:Achievement = Achievements.get(id);
		var folder:String = Mods.currentModDirectory;
		Achievements.achievements.set(id, {name: one.name, description: one.description, mod: folder != null ? folder : ''});
		FlxG.sound.play(Paths.sound('confirmMenu'), 0.5);
		Achievements.startPopup(id);
		if (old != null) Achievements.achievements.set(id, old);
		else Achievements.achievements.remove(id);
	}

	override function onRefresh():Void
	{
		if (icon == null) return;
		var one:Dynamic = rows[selected] != null ? list[Std.parseInt(rows[selected].id)] : null;
		icon.visible = iconText.visible = one != null;
		if (one == null)
		{
			if (list.length < 1) say('Este mod no tiene logros. Aprieta N para crear uno.');
			return;
		}
		var image:String = 'achievements/${one.save}';
		var found:Bool = Paths.fileExists('images/$image.png', IMAGE);
		icon.loadGraphic(Paths.image(found ? image : 'unknownMod'));
		icon.setGraphicSize(100, 100);
		icon.updateHitbox();
		var folder:String = haxe.io.Path.directory(haxe.io.Path.directory(filePath()));
		iconText.text = found ? 'Su dibujo: images/$image.png' : 'Falta su dibujo. Ponlo en $folder/images/$image.png (150 x 150)';
		iconText.color = found ? 0xFFB8B0C4 : 0xFFFFB347;
	}

	override function onKeys():Void
	{
		if (FlxG.keys.justPressed.N)
		{
			var number:Int = 1;
			while (Lambda.exists(list, one -> one.save == 'logro_$number')) number++;
			list.push({save: 'logro_$number', name: 'Logro nuevo', description: 'Qué hay que hacer'});
			search.text = '';
			touched();
			select('${list.length - 1}');
			inFields = true;
			showFields();
		}
		else if (FlxG.keys.justPressed.DELETE && rows[selected] != null)
		{
			var index:Int = Std.parseInt(rows[selected].id);
			if (!confirm('borrar $index', 'Supr otra vez: borrar "${list[index].name}".')) return;
			list.splice(index, 1);
			touched();
		}
	}

	override function moveRow(by:Int):Void
	{
		if (rows[selected] == null || search.text.length > 0) return;
		var from:Int = Std.parseInt(rows[selected].id), to:Int = from + by;
		if (to < 0 || to >= list.length) return;
		var one:Dynamic = list[from];
		list[from] = list[to];
		list[to] = one;
		touched();
		select('$to');
	}
}
#end
