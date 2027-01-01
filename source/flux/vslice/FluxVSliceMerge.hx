package flux.vslice;

#if FLUX_VSLICE
import backend.Song;
import flixel.math.FlxRect;

using StringTools;

/**
 * Los mods de V-Slice que cambian cosas del juego (o de otro mod) en vez de traer las suyas:
 *
 *  - `_merge/data/characters/bf.json`: un parche para el JSON que ya existe (ver FluxJsonPatch).
 *  - `_append/data/...`: campos que se agregan al JSON.
 *  - Un atlas de Animate con el nombre de uno del juego (`shared/images/characters/bf/`): una skin.
 *
 * Los JSON de los personajes del juego base de V-Slice no vienen con Flux (no son de código abierto): si un mod le cambia los
 * dibujos a uno, sus datos se arman solos mirando las etiquetas del atlas ("Idle", "Left", "Left Miss"...).
 */
class FluxVSliceMerge
{
	/**
	 * Los datos con los parches de los mods activos. `key`: "data/characters/bf.json". `loose`: los datos los armó Flux y no son
	 * iguales a los de V-Slice, así que de cada parche se usa lo que se pueda (las animaciones, por su nombre).
	 */
	public static function apply(key:String, data:Dynamic, loose:Bool = false):Dynamic
	{
		#if MODS_ALLOWED
		if (data == null)
			return null;
		for (mod in FluxVSliceAssets.modsToCheck())
		{
			var patch:Dynamic = readPatch(mod, '_merge', key);
			if (Std.isOfType(patch, Array))
				data = loose ? applyLoose(data, patch) : FluxJsonPatch.apply(data, patch, error -> trace('[Flux V-Slice] $mod/_merge/$key: $error'));
			var extra:Dynamic = readPatch(mod, '_append', key);
			if (extra != null && Type.typeof(extra) == TObject)
			{
				data = FluxJsonPatch.clone(data);
				for (field in Reflect.fields(extra))
					Reflect.setField(data, field, Reflect.field(extra, field));
			}
		}
		#end
		return data;
	}

	/** Lee un JSON de un mod y le pone los parches de los demás. */
	public static function read(path:String, key:String):Dynamic
		return apply(key, FluxVSliceAssets.readJson(path));

	static function readPatch(mod:String, folder:String, key:String):Dynamic
	{
		#if MODS_ALLOWED
		var file:String = Paths.mods('$mod/$folder/$key');
		if (!FileSystem.exists(file) && FluxVSliceLayout.isNew(Paths.mods(mod)))
			for (name in FluxVSliceLayout.names(key)) // el mismo archivo en las carpetas de la 0.9
				if (FileSystem.exists(Paths.mods('$mod/$folder/$name')))
				{
					file = Paths.mods('$mod/$folder/$name');
					break;
				}
		return FileSystem.exists(file) ? FluxVSliceAssets.readJson(file) : null;
		#else
		return null;
		#end
	}

	static function applyLoose(data:Dynamic, patch:Array<Dynamic>):Dynamic
	{
		var operations:Array<Dynamic> = [];
		for (entry in patch)
			if (Std.isOfType(entry, Array))
				operations = operations.concat(entry);
			else
				operations.push(entry);
		for (operation in operations)
		{
			var path:String = operation.path != null ? Std.string(operation.path) : '';
			var value:Dynamic = operation.value;
			if (operation.op == 'test' || operation.op == 'remove')
				continue;
			if (path.startsWith('/animations/') && value != null && Type.typeof(value) == TObject && value.name != null)
				setAnimation(data, value);
			else if (!path.startsWith('/animations/'))
				data = FluxJsonPatch.apply(data, [operation]); // si no se puede, queda igual
		}
		return data;
	}

	/** Pone una animación: en el lugar de la que se llama igual, o al final. */
	static function setAnimation(data:Dynamic, animation:Dynamic):Void
	{
		var list:Array<Dynamic> = data.animations;
		for (i in 0...list.length)
			if (list[i].name == animation.name)
			{
				list[i] = animation;
				return;
			}
		list.push(animation);
	}

	// ----- Skins de los personajes del juego base -----

	/** Los personajes que en V-Slice usan un atlas que no se llama como ellos. */
	static var ATLAS:Map<String, String> = [
		'pico-playable' => 'pico/basic-animations', 'pico-player' => 'pico/basic-animations', 'pico' => 'pico/basic-animations', 'gf-car' => 'gfCar',
		'gf-tankmen' => 'gf-tankmen/gf-gunpoint'
	];

	/** Etiqueta del atlas -> animaciones. Las que no están acá quedan con el nombre de la etiqueta. */
	static var LABELS:Map<String, Array<String>> = [
		'idle' => ['idle'], 'left' => ['singLEFT'], 'down' => ['singDOWN'], 'up' => ['singUP'], 'right' => ['singRIGHT'],
		'left miss' => ['singLEFTmiss'], 'down miss' => ['singDOWNmiss'], 'up miss' => ['singUPmiss'], 'right miss' => ['singRIGHTmiss'],
		'left alt' => ['singLEFT-alt'], 'down alt' => ['singDOWN-alt'], 'up alt' => ['singUP-alt'], 'right alt' => ['singRIGHT-alt'],
		'hey' => ['hey'], 'cheer' => ['cheer', 'combo50'], 'scared' => ['scared'], 'fear' => ['scared'], 'crying' => ['sad', 'drop70'],
		'idle (hair blowing)' => ['hairBlow'], 'hair landing' => ['hairFall'], 'duck' => ['duck'], 'death intro' => ['firstDeath'],
		'death loop' => ['deathLoop'], 'death confirm' => ['deathConfirm'], 'gun reload' => ['cock'], 'shoot' => ['shoot'], 'hit' => ['shootMISS']
	];

	/** El segundo atlas de los que tienen más de uno. */
	static var EXTRA_ATLAS:Map<String, Array<String>> = ['pico-playable' => ['pico/playable-animations'], 'pico-player' => ['pico/playable-animations']];

	/**
	 * Los datos de un personaje del juego base al que un mod le cambió los dibujos, o null si no es uno.
	 * Ya vienen con los parches (`_merge`) de los mods.
	 */
	public static function character(id:String):Dynamic
	{
		#if (FLUX_ANIMATE && MODS_ALLOWED)
		var asset:String = 'characters/' + (ATLAS.exists(id) ? ATLAS.get(id) : id);
		if (!Paths.modFolders('images/$asset/Animation.json').startsWith(Paths.mods()) || !FileSystem.exists(Paths.modFolders('images/$asset/Animation.json')))
			return null;
		var atlas:animate.FlxAnimateFrames = FluxVSliceAtlas.load(asset, null, {swfMode: true});
		if (atlas == null)
			return null;

		// lo que ya sabe Psych de ese personaje: hacia dónde mira, su ícono y si baila a los dos lados
		var psych:Dynamic = FluxVSliceAssets.readJson(Paths.getPath('characters/$id.json', TEXT));
		var side:String = id.split('-')[0];
		var dances:Bool = side == 'gf' || side == 'nene';
		if (psych != null && Std.isOfType(psych.animations, Array))
			dances = Lambda.exists((psych.animations : Array<Dynamic>), animation -> animation.anim == 'danceLeft');

		var data:Dynamic = {
			version: '1.0.0',
			name: id,
			renderType: 'multianimateatlas',
			assetPath: 'shared:$asset',
			startingAnimation: dances ? 'danceRight' : 'idle',
			flipX: psych != null ? psych.flip_x == true : (side == 'bf' || side == 'pico'),
			healthIcon: {id: psych != null && psych.healthicon != null ? psych.healthicon : side},
			offsets: [0, 0],
			cameraOffsets: [0, 0],
			atlasSettings: {swfMode: true},
			animations: []
		};
		addLabels(data, atlas, null, dances);
		if (EXTRA_ATLAS.exists(id))
			for (extra in EXTRA_ATLAS.get(id))
				addLabels(data, FluxVSliceAtlas.load('characters/$extra', null, {swfMode: true}), 'shared:characters/$extra', false);
		if ((data.animations : Array<Dynamic>).length == 0)
			return null;
		standOnFeet(data, atlas);
		return apply('data/characters/$id.json', data, true);
		#else
		return null;
		#end
	}

	#if FLUX_ANIMATE
	static function addLabels(data:Dynamic, atlas:animate.FlxAnimateFrames, assetPath:String, dances:Bool):Void
	{
		if (atlas == null)
			return;
		for (layer in atlas.timeline.layers)
			for (frame in layer.frames)
			{
				var label:String = frame.name.trim();
				if (label.length == 0)
					continue;
				if (dances && label == 'Idle')
				{
					// la misma animación baila a los dos lados: una mitad para cada uno
					var half:Int = Std.int(frame.duration / 2);
					setAnimation(data, {name: 'danceLeft', prefix: label, frameIndices: [for (i in 0...half) i]});
					setAnimation(data, {name: 'danceRight', prefix: label, frameIndices: [for (i in half...frame.duration) i]});
					continue;
				}
				var names:Array<String> = LABELS.get(label.toLowerCase());
				for (name in (names != null ? names : [label]))
				{
					var animation:Dynamic = {name: name, prefix: label};
					if (assetPath != null)
						animation.assetPath = assetPath;
					if (name == 'deathLoop')
						animation.looped = true;
					setAnimation(data, animation);
				}
			}
	}

	/**
	 * El tamaño del personaje es el de todo el atlas (con sus animaciones más grandes), pero tiene que quedar parado donde se lo ve
	 * al esperar: se corre lo que haya entre el medio de abajo de una cosa y de la otra (la mitad, porque V-Slice usa los "offsets"
	 * dos veces: al ponerlo en el escenario y al dibujarlo). La cámara mira al medio de lo que se ve.
	 */
	static function standOnFeet(data:Dynamic, atlas:animate.FlxAnimateFrames):Void
	{
		var whole:FlxRect = atlas.timeline.getWholeBounds(false);
		var idle:FlxRect = atlas.timeline.getBounds(0, false);
		if (whole == null || idle == null || idle.width <= 0 || idle.height <= 0)
			return;
		var x:Float = ((whole.x + whole.width / 2) - (idle.x + idle.width / 2)) / 2;
		var y:Float = (whole.bottom - idle.bottom) / 2;
		data.offsets = [Math.round(x), Math.round(y)];
		data.cameraOffsets = [Math.round(-x), Math.round(y + (idle.y + idle.height / 2) - (whole.y + whole.height / 2))];
	}
	#end

	// ----- Canciones -----

	/**
	 * Un `_merge/data/songs/<canción>/<canción>-metadata.json` para una canción que en Flux es de Psych (las del juego base): el
	 * parche se aplica sobre los datos que tienen en común (personajes, escenario, autor).
	 */
	public static function song(id:String, difficulty:String, song:SwagSong):Void
	{
		#if MODS_ALLOWED
		if (song == null || FluxVSlice.isVSlice(song))
			return;
		var variation:String = difficulty == 'erect' || difficulty == 'nightmare' ? '-erect' : '';
		var key:String = 'data/songs/$id/$id-metadata$variation.json';
		if (!Lambda.exists(FluxVSliceAssets.modsToCheck(), mod -> FileSystem.exists(Paths.mods('$mod/_merge/$key'))))
			return;
		var stage:String = FluxVSliceStage.vsliceName(song.stage);
		var before:Dynamic = {
			songName: song.song,
			playData: {stage: stage, characters: {player: song.player1, opponent: song.player2, girlfriend: song.gfVersion}}
		};
		var after:Dynamic = apply(key, before);
		if (after == before || after.playData == null)
			return;
		var characters:Dynamic = after.playData.characters;
		if (characters != null)
		{
			if (characters.player != null)
				song.player1 = FluxVSliceCharacters.available(characters.player);
			if (characters.opponent != null)
				song.player2 = FluxVSliceCharacters.available(characters.opponent);
			if (characters.girlfriend != null)
				song.gfVersion = FluxVSliceCharacters.available(characters.girlfriend);
		}
		if (after.playData.stage != null && after.playData.stage != stage)
			song.stage = FluxVSliceStage.available(FluxVSliceStage.psychName(after.playData.stage));
		#end
	}
}
#end
