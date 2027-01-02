package flux.gamebanana;

/*
 * Flux Engine: el navegador de mods de GameBanana (menú de mods > GAMEBANANA).
 * Basado en el GameBananaState de MultiSlice (https://github.com/MultiSliceCrew/MultiSlice,
 * commit 502e63e), de BrenoCooler98 y StefanDeluxe93, licencia Apache 2.0 (ver LICENSE-MultiSlice.txt
 * en esta carpeta): las pestañas (explorar, favoritos, instalados, actualizaciones y descargas), la
 * grilla de 5 x 3, los filtros (búsqueda, orden, categoría, +18), la página del mod con las
 * capturas, los archivos y las acciones, y los atajos de teclado.
 * Cambios: hecho de nuevo con los menús de Flux (textos en español, la fuente y los sonidos de Psych,
 * mouse y teclado); abre en las carpetas de mods de Psych; se elige qué archivo instalar.
 */

import flux.input.FluxCursor;
import flixel.FlxSprite;
import flixel.graphics.FlxGraphic;
import flixel.group.FlxSpriteGroup;
import flixel.math.FlxRect;
import flixel.util.FlxSpriteUtil;
import flux.gamebanana.GameBananaAPI;
import flux.gamebanana.GameBananaInstaller.GameBananaStage;
import flux.gamebanana.GameBananaInstaller.GameBananaTask;
import openfl.display.BitmapData;
import openfl.geom.Matrix;
import openfl.geom.Rectangle;
import openfl.utils.ByteArray;
import backend.ui.PsychUIInputText;
import states.ModsMenuState;

using StringTools;

private typedef Chip =
{
	id:String,
	bg:FlxSprite,
	text:FlxText
}

private typedef Action =
{
	id:String,
	text:FlxText
}

class GameBananaState extends MusicBeatState
{
	static inline final YELLOW:FlxColor = 0xFFFFD232;
	static inline final COLUMNS:Int = 5;
	static inline final ROWS:Int = 3;
	static inline final MARGIN:Int = 28;
	static inline final GAP:Int = 14;
	static inline final GRID_TOP:Float = 116;
	static inline final GRID_BOTTOM:Float = 656;
	static inline final THUMB_HEIGHT:Int = 118;

	static inline final TAB_BROWSE:Int = 0;
	static inline final TAB_FAVORITES:Int = 1;
	static inline final TAB_INSTALLED:Int = 2;
	static inline final TAB_UPDATES:Int = 3;
	static inline final TAB_DOWNLOADS:Int = 4;
	static final TAB_NAMES:Array<String> = ['EXPLORAR', 'FAVORITOS', 'INSTALADOS', 'ACTUALIZACIONES', 'DESCARGAS'];
	static final TAB_COLORS:Array<FlxColor> = [0xFFE0B13A, 0xFFE86F9A, 0xFF4FBF7A, 0xFFF08A3C, 0xFF4F8CF0];

	static inline final DOWNLOAD_ROW:Int = 74;
	static inline final DOWNLOAD_ROWS:Int = 7;

	// lo que se recuerda al volver
	static var lastQuery:String = '';
	static var lastSort:GameBananaSort = Featured;
	static var lastCategory:Int = GameBananaAPI.DEFAULT_CATEGORY;
	static var lastPage:Int = 1;
	static var lastTab:Int = TAB_BROWSE;
	static var lastMature:Bool = false;
	static var refreshedInstalled:Bool = false;

	var font:String;
	var bg:FlxSprite;
	var tabTexts:Array<FlxText> = [];
	var tabLine:FlxSprite;
	var chips:Array<Chip> = [];
	var chipGroup:FlxSpriteGroup;
	var gridGroup:FlxSpriteGroup;
	var cards:Array<GameBananaCard> = [];
	var downloadsGroup:FlxSpriteGroup;
	var statusText:FlxText;
	var hintText:FlxText;
	var searchInput:PsychUIInputText;

	var tab:Int = TAB_BROWSE;
	var page:Int = 1;
	var query:String = '';
	var sortMode:GameBananaSort = Featured;
	var category:Int = GameBananaAPI.DEFAULT_CATEGORY;
	var showMature:Bool = false;
	var tags:Array<GameBananaTag> = [{id: GameBananaAPI.DEFAULT_CATEGORY, name: 'Psych'}];

	var loadedMods:Array<GameBananaMod> = [];
	var totalResults:Int = 0;
	var hasMore:Bool = false;
	var loading:Bool = false;
	var requestId:Int = 0;
	var selectedIndex:Int = 0;
	var downloadIndex:Int = 0;
	var downloadsDirty:Bool = true;
	var downloadBars:Array<{task:GameBananaTask, bar:FlxSprite, text:FlxText}> = [];

	// la página del mod
	var detailGroup:FlxSpriteGroup;
	var detailOpen:Bool = false;
	var selected:Null<GameBananaMod> = null;
	var details:Null<GameBananaDetails> = null;
	var preview:FlxSprite;
	var previewText:FlxText;
	var previewImages:Array<String> = [];
	var previewIndex:Int = 0;
	var previewToken:Int = 0;
	var arrowLeft:FlxText;
	var arrowRight:FlxText;
	var nameText:FlxText;
	var infoText:FlxText;
	var filesText:FlxText;
	var descriptionText:FlxText;
	var descriptionScroll:Float = 0;
	var progressBack:FlxSprite;
	var progressBar:FlxSprite;
	var progressText:FlxText;
	var actions:Array<Action> = [];
	var actionIndex:Int = 0;
	var fileIndex:Int = 0;
	var wasTyping:Bool = false;

	override public function create():Void
	{
		font = Paths.font('vcr.ttf');
		FlxG.mouse.visible = true;
		persistentUpdate = true;
		#if DISCORD_ALLOWED
		DiscordClient.changePresence('Buscando mods en GameBanana', null);
		#end

		tab = lastTab;
		page = lastPage;
		query = lastQuery;
		sortMode = lastSort;
		category = lastCategory;
		showMature = lastMature;

		#if (sys && MODS_ALLOWED)
		GameBananaLibrary.forgetMissing(folder -> sys.FileSystem.exists(Paths.mods(folder)));
		#end

		bg = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
		bg.color = 0xFF6B5A1E;
		bg.antialiasing = ClientPrefs.data.antialiasing;
		bg.setGraphicSize(FlxG.width, FlxG.height);
		bg.updateHitbox();
		bg.screenCenter();
		add(bg);
		add(box(0, 0, FlxG.width, FlxG.height, FlxColor.BLACK, 0.35, 0));

		// arriba: el título y las pestañas
		add(box(0, 0, FlxG.width, 56, FlxColor.BLACK, 0.65, 0));
		final title:FlxText = label(MARGIN, 10, 300, 30, 'GAMEBANANA', YELLOW);
		add(title);
		var tabX:Float = 300;
		for (i in 0...TAB_NAMES.length)
		{
			final text:FlxText = label(tabX, 17, 0, 18, TAB_NAMES[i], FlxColor.WHITE);
			add(text);
			tabTexts.push(text);
			tabX += text.width + 28;
		}
		tabLine = new FlxSprite();
		add(tabLine);

		chipGroup = new FlxSpriteGroup();
		add(chipGroup);
		gridGroup = new FlxSpriteGroup();
		add(gridGroup);
		downloadsGroup = new FlxSpriteGroup();
		add(downloadsGroup);

		// abajo: el estado y los atajos
		add(box(0, FlxG.height - 52, FlxG.width, 52, FlxColor.BLACK, 0.65, 0));
		statusText = label(MARGIN, FlxG.height - 48, FlxG.width - MARGIN * 2, 16, '', YELLOW);
		add(statusText);
		hintText = label(MARGIN, FlxG.height - 26, FlxG.width - MARGIN * 2, 14, '', 0xFFCCCCCC);
		add(hintText);

		buildDetails();

		searchInput = new PsychUIInputText(MARGIN + 110, 75, 300, query, 16);
		searchInput.visible = searchInput.active = false;
		searchInput.onPressEnter = function(_) runSearch(searchInput.text);
		add(searchInput);

		GameBananaInstaller.onChange.push(onQueueChange);
		GameBananaInstaller.onInstalled.push(onQueueInstalled);

		GameBananaAPI.categories(list ->
		{
			if (!exists)
				return;
			tags = list;
			refreshChips();
		});

		switchTab(tab, true);
		super.create();
	}

	// ---------- ayudas ----------

	function box(x:Float, y:Float, width:Int, height:Int, color:FlxColor, alpha:Float, radius:Float):FlxSprite
	{
		final sprite:FlxSprite = new FlxSprite(x, y);
		if (radius > 0)
		{
			sprite.makeGraphic(width, height, FlxColor.TRANSPARENT, true);
			FlxSpriteUtil.drawRoundRect(sprite, 0, 0, width, height, radius, radius, color);
		}
		else
			sprite.makeGraphic(width, height, color);
		sprite.alpha = alpha;
		return sprite;
	}

	function label(x:Float, y:Float, width:Float, size:Int, text:String, color:FlxColor, ?align:FlxTextAlign):FlxText
	{
		final result:FlxText = new FlxText(x, y, width, text, size);
		result.setFormat(font, size, color, align != null ? align : LEFT, OUTLINE, FlxColor.BLACK);
		result.borderSize = 1.25;
		return result;
	}

	function setStatus(text:String, color:FlxColor = YELLOW):Void
	{
		statusText.text = text;
		statusText.color = color;
	}

	function updateHint():Void
	{
		hintText.text = if (detailOpen)
			'Izq/Der: capturas  Arriba/Abajo: acciones  Tab: otro archivo  Enter: elegir  F: favorito  Esc: volver';
		else if (tab == TAB_DOWNLOADS)
			'Arriba/Abajo: elegir  Enter: reintentar o ver el mod  Supr: cancelar o sacar  C: limpiar lo terminado  Q/E: pestañas  Esc: salir';
		else
			'Flechas: moverse  Enter: abrir  [ ]: página  F: favorito  M: +18  /: buscar  Tab: orden  T: categoría  Q/E: pestañas  Esc: salir';
	}

	function categoryName():String
	{
		for (tag in tags)
			if (tag.id == category)
				return tag.name;
		return category == 0 ? 'Todo' : '#$category';
	}

	function totalPages():Int
	{
		if (tab != TAB_BROWSE)
			return Std.int(Math.max(1, Math.ceil(loadedModsForTab().length / (COLUMNS * ROWS))));
		final pages:Int = Std.int(Math.ceil(totalResults / GameBananaAPI.PER_PAGE));
		return Std.int(Math.max(page + (hasMore ? 1 : 0), pages));
	}

	// ---------- pestañas y filtros ----------

	function switchTab(next:Int, initial:Bool = false):Void
	{
		if (next < 0)
			next = TAB_NAMES.length - 1;
		if (next >= TAB_NAMES.length)
			next = 0;
		if (!initial && next == tab)
			return;
		if (!initial)
		{
			FlxG.sound.play(Paths.sound('scrollMenu'), 0.6);
			page = 1;
		}
		tab = next;
		lastTab = tab;
		selectedIndex = 0;
		for (i in 0...tabTexts.length)
		{
			tabTexts[i].color = i == tab ? TAB_COLORS[i] : 0xFF999999;
			if (i == TAB_DOWNLOADS)
			{
				final pending:Int = GameBananaInstaller.pendingCount();
				tabTexts[i].text = pending > 0 ? 'DESCARGAS ($pending)' : 'DESCARGAS';
			}
		}
		// el color se dibuja (no se tiñe): teñido, en el render de canvas los colores salen cambiados
		tabLine.makeGraphic(Std.int(tabTexts[tab].width), 4, TAB_COLORS[tab]);
		tabLine.x = tabTexts[tab].x;
		tabLine.y = tabTexts[tab].y + tabTexts[tab].height + 2;

		if ((tab == TAB_INSTALLED || tab == TAB_UPDATES) && !refreshedInstalled)
			refreshInstalled();

		gridGroup.visible = tab != TAB_DOWNLOADS;
		downloadsGroup.visible = tab == TAB_DOWNLOADS;
		downloadsDirty = true;
		refreshChips();
		updateHint();
		if (tab == TAB_DOWNLOADS)
		{
			clearCards();
			buildDownloads();
			setStatus(GameBananaInstaller.tasks.length == 0 ? 'No bajaste nada todavía.' : '');
		}
		else
			load();
	}

	function refreshChips():Void
	{
		chipGroup.forEach(sprite -> sprite.destroy());
		chipGroup.clear();
		chips = [];
		final ids:Array<String> = if (tab == TAB_DOWNLOADS) ['clear'] else if (tab == TAB_BROWSE) ['search', 'sort', 'category', 'mature', 'page'] else ['mature', 'page'];
		var x:Float = MARGIN;
		for (id in ids)
		{
			final text:FlxText = label(0, 0, 0, 16, chipLabel(id), FlxColor.WHITE);
			final width:Int = Std.int(Math.max(80, text.width + 24));
			final chipBg:FlxSprite = box(x, 68, width, 36, FlxColor.BLACK, 0.6, 12);
			text.x = x + (width - text.width) / 2;
			text.y = 68 + (36 - text.height) / 2;
			chipGroup.add(chipBg);
			chipGroup.add(text);
			chips.push({id: id, bg: chipBg, text: text});
			x += width + 10;
		}
	}

	function chipLabel(id:String):String
	{
		return switch (id)
		{
			case 'search': query.length > 0 ? 'Buscar: $query' : 'Buscar...';
			case 'sort': 'Orden: ' + GameBananaAPI.sortName(sortMode);
			case 'category': 'Categoría: ' + categoryName();
			case 'mature': '+18: ' + (showMature ? 'SÍ' : 'NO');
			case 'page': 'Página $page de ${totalPages()}';
			case 'clear': 'Limpiar lo terminado';
			default: id;
		}
	}

	function pressChip(id:String, delta:Int = 1):Void
	{
		switch (id)
		{
			case 'search':
				openSearch();
			case 'sort':
				cycleSort(delta);
			case 'category':
				cycleCategory(delta);
			case 'mature':
				toggleMature();
			case 'page':
				changePage(delta);
			case 'clear':
				GameBananaInstaller.clearFinished();
		}
	}

	function cycleSort(delta:Int):Void
	{
		final sorts:Array<GameBananaSort> = GameBananaAPI.allSorts();
		var index:Int = sorts.indexOf(sortMode) + delta;
		if (index < 0)
			index = sorts.length - 1;
		if (index >= sorts.length)
			index = 0;
		sortMode = sorts[index];
		lastSort = sortMode;
		query = '';
		lastQuery = '';
		page = 1;
		selectedIndex = 0;
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.6);
		load();
	}

	function cycleCategory(delta:Int):Void
	{
		var index:Int = 0;
		for (i in 0...tags.length)
			if (tags[i].id == category)
				index = i;
		index += delta;
		if (index < 0)
			index = tags.length - 1;
		if (index >= tags.length)
			index = 0;
		category = tags[index].id;
		lastCategory = category;
		query = '';
		lastQuery = '';
		page = 1;
		selectedIndex = 0;
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.6);
		load();
	}

	function toggleMature():Void
	{
		showMature = !showMature;
		lastMature = showMature;
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.6);
		selectedIndex = 0;
		buildCards();
		refreshChips();
		if (tab == TAB_BROWSE && !loading)
			countStatus();
		else if (tab != TAB_BROWSE)
			load();
	}

	/** Cuántos mods hay (y cuántos +18 quedan ocultos). */
	function countStatus():Void
	{
		final hidden:Int = loadedMods.length - visibleMods().length;
		setStatus(loadedMods.length == 0 ? 'No hay mods acá.' : (query.length > 0 ? '$totalResults resultados para "$query"' : '$totalResults mods')
			+ (hidden > 0 ? '  ($hidden +18 ocultos, M para verlos)' : ''));
	}

	function changePage(delta:Int):Void
	{
		final next:Int = page + delta;
		if (next < 1 || next > totalPages() || loading)
			return;
		page = next;
		lastPage = page;
		selectedIndex = 0;
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.6);
		if (tab == TAB_BROWSE)
			load();
		else
		{
			buildCards();
			refreshChips();
		}
	}

	function openSearch():Void
	{
		if (tab != TAB_BROWSE)
			switchTab(TAB_BROWSE);
		searchInput.text = query;
		searchInput.visible = searchInput.active = true;
		PsychUIInputText.focusOn = searchInput;
		searchInput.selectIndex = query.length > 0 ? 0 : -1;
		searchInput.caretIndex = query.length;
		setStatus('Escribe lo que buscas y aprieta Enter (Esc para cancelar).');
	}

	function closeSearch():Void
	{
		searchInput.visible = searchInput.active = false;
		if (PsychUIInputText.focusOn == searchInput)
			PsychUIInputText.focusOn = null;
	}

	function runSearch(text:String):Void
	{
		closeSearch();
		query = text.trim();
		lastQuery = query;
		page = 1;
		lastPage = 1;
		selectedIndex = 0;
		FlxG.sound.play(Paths.sound('confirmMenu'), 0.5);
		load();
	}

	// ---------- cargar mods ----------

	function loadedModsForTab():Array<GameBananaMod>
	{
		final list:Array<GameBananaMod> = switch (tab)
		{
			case TAB_FAVORITES: GameBananaLibrary.favorites();
			case TAB_INSTALLED: GameBananaLibrary.installed();
			case TAB_UPDATES: GameBananaLibrary.updatesAvailable();
			default: loadedMods;
		}
		return [for (mod in list) if (showMature || !mod.mature) mod];
	}

	function visibleMods():Array<GameBananaMod>
	{
		final list:Array<GameBananaMod> = loadedModsForTab();
		if (tab == TAB_BROWSE)
			return list;
		final perPage:Int = COLUMNS * ROWS;
		final start:Int = (page - 1) * perPage;
		return list.slice(start, start + perPage);
	}

	function load():Void
	{
		refreshChips();
		if (tab != TAB_BROWSE)
		{
			loading = false;
			final count:Int = loadedModsForTab().length;
			if (page > totalPages())
				page = totalPages();
			buildCards();
			refreshChips();
			setStatus(switch (tab)
			{
				case TAB_FAVORITES: count == 0 ? 'No tienes favoritos (F en un mod para agregarlo).' : '$count favoritos';
				case TAB_INSTALLED: count == 0 ? 'No instalaste mods desde acá todavía.' : '$count mods instalados desde GameBanana';
				case TAB_UPDATES: count == 0 ? 'Todo al día.' : '$count mods tienen una versión nueva';
				default: '';
			});
			return;
		}
		final id:Int = ++requestId;
		loading = true;
		GameBananaAPI.cancelImages();
		setStatus(query.length > 0 ? 'Buscando "$query"...' : 'Cargando ${categoryName()}...');
		final onPage = (result:GameBananaPage) ->
		{
			if (!exists || id != requestId)
				return;
			loading = false;
			loadedMods = result.mods;
			totalResults = result.total;
			hasMore = !result.complete;
			buildCards();
			refreshChips();
			countStatus();
			// la página siguiente, para que cambiar sea rápido
			if (hasMore)
				GameBananaAPI.prefetchPage(page + 1, sortMode, category, query);
		};
		final onError = (reason:String) ->
		{
			if (!exists || id != requestId)
				return;
			loading = false;
			loadedMods = [];
			buildCards();
			setStatus(reason + '  (R para reintentar)', 0xFFFF7070);
		};
		if (query.length > 0)
			GameBananaAPI.search(query, page, onPage, onError);
		else
			GameBananaAPI.browse(page, sortMode, category, onPage, onError);
	}

	/** Pide la página de cada mod instalado, para saber si tiene una versión nueva. */
	function refreshInstalled():Void
	{
		refreshedInstalled = true;
		for (mod in GameBananaLibrary.installed())
		{
			GameBananaAPI.details(mod.id, result ->
			{
				GameBananaLibrary.refresh(result);
				if (exists && (tab == TAB_INSTALLED || tab == TAB_UPDATES) && !detailOpen)
				{
					buildCards();
					refreshChips();
				}
			}, _ -> {});
		}
	}

	// ---------- la grilla ----------

	function clearCards():Void
	{
		for (card in cards)
		{
			gridGroup.remove(card, true);
			card.destroy();
		}
		cards = [];
	}

	function buildCards():Void
	{
		clearCards();
		final mods:Array<GameBananaMod> = visibleMods();
		final cardWidth:Int = Std.int((FlxG.width - MARGIN * 2 - GAP * (COLUMNS - 1)) / COLUMNS);
		final cardHeight:Int = Std.int((GRID_BOTTOM - GRID_TOP - GAP * (ROWS - 1)) / ROWS);
		for (i in 0...mods.length)
		{
			if (i >= COLUMNS * ROWS)
				break;
			final x:Float = MARGIN + (i % COLUMNS) * (cardWidth + GAP);
			final y:Float = GRID_TOP + Std.int(i / COLUMNS) * (cardHeight + GAP);
			final card:GameBananaCard = new GameBananaCard(this, mods[i], x, y, cardWidth, cardHeight, font);
			gridGroup.add(card);
			cards.push(card);
			card.refreshBadges(showMature);
			loadThumbnail(card);
		}
		if (selectedIndex >= cards.length)
			selectedIndex = cards.length - 1;
		if (selectedIndex < 0)
			selectedIndex = 0;
		highlight(selectedIndex, false);
	}

	function loadThumbnail(card:GameBananaCard):Void
	{
		final url:Null<String> = card.mod.thumbnail;
		if (url == null)
			return;
		GameBananaAPI.image(url, bytes -> decode(bytes, bitmap ->
		{
			if (card.exists && card.thumb != null)
				card.setThumbnail(bitmap);
		}));
	}

	/** Pasa los bytes de una imagen (jpg o png) a BitmapData. */
	static function decode(bytes:ByteArray, onReady:BitmapData->Void):Void
	{
		try
		{
			BitmapData.loadFromBytes(bytes).onComplete(bitmap ->
			{
				if (bitmap != null)
					onReady(bitmap);
			}).onError(_ -> {});
		}
		catch (e:Dynamic) {}
	}

	/** La imagen recortada para llenar `width` x `height` (o entera, si `contain`). */
	public static function fitBitmap(source:BitmapData, width:Int, height:Int, contain:Bool):BitmapData
	{
		final result:BitmapData = new BitmapData(width, height, true, contain ? 0xFF000000 : 0xFF202020);
		final scale:Float = contain ? Math.min(width / source.width, height / source.height) : Math.max(width / source.width, height / source.height);
		final matrix:Matrix = new Matrix();
		matrix.scale(scale, scale);
		matrix.translate((width - source.width * scale) / 2, (height - source.height * scale) / 2);
		result.draw(source, matrix, null, null, new Rectangle(0, 0, width, height), true);
		return result;
	}

	function highlight(index:Int, sound:Bool = true):Void
	{
		if (cards.length == 0)
			return;
		selectedIndex = Std.int(Math.max(0, Math.min(cards.length - 1, index)));
		for (i in 0...cards.length)
			cards[i].setSelected(i == selectedIndex);
		if (sound)
			FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
		final mod:GameBananaMod = cards[selectedIndex].mod;
		if (!loading && tab == TAB_BROWSE && statusText.color == YELLOW)
			GameBananaAPI.prefetchDetails(mod.id);
	}

	function moveSelection(dx:Int, dy:Int):Void
	{
		if (cards.length == 0)
			return;
		var next:Int = selectedIndex + dx + dy * COLUMNS;
		if (dx > 0 && selectedIndex == cards.length - 1)
		{
			changePage(1);
			return;
		}
		if (dx < 0 && selectedIndex == 0 && page > 1)
		{
			changePage(-1);
			return;
		}
		if (next < 0 || next >= cards.length)
		{
			if (dy > 0 && next >= cards.length && Std.int(selectedIndex / COLUMNS) < Std.int((cards.length - 1) / COLUMNS))
				next = cards.length - 1;
			else
				return;
		}
		highlight(next);
	}

	public function onCardBadgesChanged():Void
		for (card in cards)
			card.refreshBadges(showMature);

	function toggleFavorite(mod:GameBananaMod):Void
	{
		final added:Bool = GameBananaLibrary.toggleFavorite(mod);
		FlxG.sound.play(Paths.sound(added ? 'confirmMenu' : 'cancelMenu'), 0.5);
		setStatus(added ? 'Agregado a favoritos: ${mod.name}' : 'Sacado de favoritos: ${mod.name}');
		if (tab == TAB_FAVORITES && !detailOpen)
			buildCards();
		else
			onCardBadgesChanged();
		if (detailOpen)
			refreshActions();
	}

	// ---------- la página del mod ----------

	function buildDetails():Void
	{
		detailGroup = new FlxSpriteGroup();
		detailGroup.add(box(0, 56, FlxG.width, FlxG.height - 108, FlxColor.BLACK, 0.88, 0));

		detailGroup.add(box(40, 70, 640, 360, FlxColor.BLACK, 1, 0));
		preview = new FlxSprite(40, 70).makeGraphic(640, 360, 0xFF101010);
		detailGroup.add(preview);
		previewText = label(40, 410, 640, 14, '', 0xFFCCCCCC, CENTER);
		detailGroup.add(previewText);
		arrowLeft = label(46, 230, 40, 32, '<', YELLOW);
		arrowRight = label(640, 230, 40, 32, '>', YELLOW, RIGHT);
		detailGroup.add(arrowLeft);
		detailGroup.add(arrowRight);

		detailGroup.add(box(40, 442, 640, 210, 0xFF1A1A1A, 1, 10));
		descriptionText = label(52, 450, 616, 15, '', FlxColor.WHITE);
		descriptionText.clipRect = new FlxRect(0, 0, 616, 194);
		detailGroup.add(descriptionText);

		nameText = label(710, 70, 530, 24, '', YELLOW);
		detailGroup.add(nameText);
		infoText = label(710, 130, 530, 15, '', FlxColor.WHITE);
		detailGroup.add(infoText);
		filesText = label(710, 262, 530, 14, '', 0xFFDDDDDD);
		detailGroup.add(filesText);

		progressBack = box(710, 612, 530, 14, 0xFF333333, 1, 0);
		progressBar = new FlxSprite(710, 612).makeGraphic(1, 14, YELLOW);
		progressText = label(710, 630, 530, 14, '', 0xFFCCCCCC);
		detailGroup.add(progressBack);
		detailGroup.add(progressBar);
		detailGroup.add(progressText);

		detailGroup.visible = false;
		add(detailGroup);
	}

	function openDetails(mod:GameBananaMod):Void
	{
		selected = mod;
		details = null;
		detailOpen = true;
		detailGroup.visible = true;
		gridGroup.visible = false;
		downloadsGroup.visible = false;
		chipGroup.visible = false;
		actionIndex = 0;
		fileIndex = 0;
		descriptionScroll = 0;
		previewImages = mod.thumbnail != null ? [mod.thumbnail] : [];
		previewIndex = 0;
		FlxG.sound.play(Paths.sound('confirmMenu'), 0.5);

		nameText.text = mod.name;
		infoText.text = basicInfo(mod);
		filesText.text = 'Cargando los archivos...';
		descriptionText.text = '';
		showPreview();
		refreshActions();
		updateHint();
		setStatus('Cargando la página de ${mod.name}...');

		final id:Int = mod.id;
		GameBananaAPI.details(id, result ->
		{
			if (!exists || !detailOpen || selected == null || selected.id != id)
				return;
			details = result;
			selected = result.mod;
			GameBananaLibrary.refresh(result);
			previewImages = result.screenshots.length > 0 ? result.screenshots : previewImages;
			previewIndex = 0;
			fileIndex = firstInstallable();
			infoText.text = fullInfo(result);
			descriptionText.text = result.description.length > 0 ? result.description : '(sin descripción)';
			if (result.credits.length > 0)
				descriptionText.text += '\n\nCréditos:\n' + result.credits.join('\n');
			descriptionScroll = 0;
			scrollDescription(0);
			showPreview();
			refreshFiles();
			refreshActions();
			setStatus(mod.name);
		}, reason ->
		{
			if (!exists || !detailOpen || selected == null || selected.id != id)
				return;
			filesText.text = 'No se pudo cargar: $reason';
			setStatus(reason, 0xFFFF7070);
		});
	}

	function closeDetails():Void
	{
		detailOpen = false;
		detailGroup.visible = false;
		chipGroup.visible = true;
		gridGroup.visible = tab != TAB_DOWNLOADS;
		downloadsGroup.visible = tab == TAB_DOWNLOADS;
		previewToken++;
		FlxG.sound.play(Paths.sound('cancelMenu'), 0.5);
		if (tab == TAB_DOWNLOADS)
			downloadsDirty = true;
		else if (tab != TAB_BROWSE)
			buildCards();
		else
			onCardBadgesChanged();
		updateHint();
		setStatus('');
	}

	function basicInfo(mod:GameBananaMod):String
	{
		final lines:Array<String> = ['por ${mod.author}'];
		final where:String = [for (part in [mod.category, mod.subCategory]) if (part.length > 0) part].join(' > ');
		if (where.length > 0)
			lines.push(where);
		lines.push('${GameBananaAPI.formatCount(mod.likes)} likes   ${GameBananaAPI.formatCount(mod.views)} vistas');
		if (mod.dateModified > 0)
			lines.push('Actualizado: ' + GameBananaAPI.formatDate(mod.dateModified));
		if (mod.mature)
			lines.push('Contenido +18');
		return lines.join('\n');
	}

	function fullInfo(result:GameBananaDetails):String
	{
		var text:String = basicInfo(result.mod);
		text += '\n${GameBananaAPI.formatCount(result.downloads)} descargas' + (result.version.length > 0 ? '   Versión ${result.version}' : '');
		if (result.requirements.length > 0)
			text += '\nNecesita: ' + result.requirements.join(', ');
		return text;
	}

	function firstInstallable():Int
	{
		if (details == null)
			return 0;
		for (i in 0...details.files.length)
			if (details.files[i].installable && !details.files[i].archived)
				return i;
		for (i in 0...details.files.length)
			if (details.files[i].installable)
				return i;
		return 0;
	}

	function selectedFile():Null<GameBananaFile>
	{
		if (details == null || details.files.length == 0)
			return null;
		return details.files[Std.int(Math.max(0, Math.min(details.files.length - 1, fileIndex)))];
	}

	function refreshFiles():Void
	{
		if (details == null)
			return;
		if (details.files.length == 0)
		{
			filesText.text = 'Este mod no tiene archivos para bajar acá.' + (details.elsewhere.length > 0 ? '\nSe baja de ${details.elsewhere[0].site}: elige la última opción.' : '');
			return;
		}
		final lines:Array<String> = ['Archivos (' + details.files.length + ')' + (details.files.length > 1 ? ', Tab para cambiar:' : ':')];
		final shown:Int = details.elsewhere.length > 0 ? 3 : 5; // (abajo va el aviso de la otra descarga)
		final start:Int = Std.int(Math.max(0, Math.min(fileIndex - Std.int(shown / 2), details.files.length - shown)));
		for (i in start...Std.int(Math.min(details.files.length, start + shown)))
		{
			final file:GameBananaFile = details.files[i];
			var line:String = (i == fileIndex ? '> ' : '  ') + file.name + '  (' + GameBananaAPI.formatSize(file.size) + ')';
			if (file.archived)
				line += '  [viejo]';
			lines.push(line);
			if (i == fileIndex)
			{
				if (file.description.length > 0)
					lines.push('    ' + file.description);
				if (file.problem != null)
					lines.push('    ' + file.problem);
			}
		}
		if (details.elsewhere.length > 0)
			lines.push('Ojo: la descripción tiene un enlace a ${details.elsewhere[0].site}. Quizás el mod completo está ahí.');
		filesText.text = lines.join('\n');
	}

	function installState():String
	{
		final mod:Null<GameBananaMod> = selected;
		if (mod == null)
			return 'install';
		final task:Null<GameBananaTask> = GameBananaInstaller.forMod(mod.id);
		if (task != null && !task.finished)
			return 'cancel';
		if (GameBananaLibrary.hasUpdate(mod))
			return 'update';
		if (GameBananaLibrary.linkedFolders(mod.id).length > 0)
			return 'reinstall';
		return 'install';
	}

	function actionLabel(id:String):String
	{
		return switch (id)
		{
			case 'install': 'INSTALAR';
			case 'update': 'ACTUALIZAR';
			case 'reinstall': 'INSTALAR DE NUEVO';
			case 'cancel': 'CANCELAR LA DESCARGA';
			case 'favorite': selected != null && GameBananaLibrary.isFavorite(selected.id) ? 'QUITAR DE FAVORITOS' : 'AGREGAR A FAVORITOS';
			case 'website': 'ABRIR LA PÁGINA';
			case 'author': 'MÁS DE ESTE AUTOR';
			case 'videos': 'VER EL VIDEO';
			case 'mirror': details != null && details.elsewhere.length > 0 ? 'ABRIR ${details.elsewhere[0].site.toUpperCase()} EN EL NAVEGADOR' : 'OTRA DESCARGA (FUERA DE GAMEBANANA)';
			default: id.toUpperCase();
		}
	}

	function refreshActions():Void
	{
		final ids:Array<String> = [installState(), 'favorite', 'website', 'author'];
		if (details != null && details.videos.length > 0)
			ids.push('videos');
		if (details != null && (details.alternateSources.length > 0 || details.elsewhere.length > 0))
			ids.push('mirror');
		for (action in actions)
		{
			detailGroup.remove(action.text, true);
			action.text.destroy();
		}
		actions = [];
		final startY:Float = 400;
		for (i in 0...ids.length)
		{
			final text:FlxText = label(710, startY + i * 34, 530, 20, actionLabel(ids[i]), FlxColor.WHITE);
			detailGroup.add(text);
			actions.push({id: ids[i], text: text});
		}
		actionIndex = Std.int(Math.max(0, Math.min(actions.length - 1, actionIndex)));
		selectAction(actionIndex, false);
		refreshProgress();
	}

	function selectAction(index:Int, sound:Bool = true):Void
	{
		if (actions.length == 0)
			return;
		actionIndex = (index + actions.length) % actions.length;
		for (i in 0...actions.length)
		{
			final text:FlxText = actions[i].text;
			text.color = i == actionIndex ? YELLOW : FlxColor.WHITE;
			final base:String = actionLabel(actions[i].id);
			text.text = i == actionIndex ? '> $base' : '  $base';
		}
		if (sound)
			FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
	}

	function runAction():Void
	{
		if (selected == null || actions.length == 0)
			return;
		final mod:GameBananaMod = selected;
		switch (actions[actionIndex].id)
		{
			case 'install' | 'update' | 'reinstall':
				installSelected();
			case 'cancel':
				final task:Null<GameBananaTask> = GameBananaInstaller.forMod(mod.id);
				if (task != null)
					GameBananaInstaller.cancel(task);
				FlxG.sound.play(Paths.sound('cancelMenu'), 0.5);
				refreshActions();
			case 'favorite':
				toggleFavorite(mod);
			case 'website':
				CoolUtil.browserLoad(mod.url);
			case 'author':
				final author:String = mod.author;
				closeDetails();
				if (tab != TAB_BROWSE)
					switchTab(TAB_BROWSE);
				runSearch(author);
			case 'videos':
				if (details != null && details.videos.length > 0)
					CoolUtil.browserLoad('https://www.youtube.com/watch?v=' + details.videos[0]);
			case 'mirror':
				if (details != null && details.elsewhere.length > 0)
					CoolUtil.browserLoad(details.elsewhere[0].url);
				else if (details != null && details.alternateSources.length > 0)
					CoolUtil.browserLoad(details.alternateSources[0]);
		}
	}

	function installSelected():Void
	{
		if (selected == null)
			return;
		if (details == null)
		{
			setStatus('Espera a que cargue la página del mod.');
			return;
		}
		final file:Null<GameBananaFile> = selectedFile();
		if (file == null)
		{
			setStatus('Este mod no tiene archivos para bajar acá.', 0xFFFF7070);
			FlxG.sound.play(Paths.sound('cancelMenu'), 0.5);
			return;
		}
		if (!file.installable)
		{
			setStatus(file.problem != null ? file.problem : 'Este archivo no se puede instalar acá.', 0xFFFF7070);
			FlxG.sound.play(Paths.sound('cancelMenu'), 0.5);
			return;
		}
		if (!GameBananaInstaller.canInstall)
		{
			setStatus('Instalar mods solo funciona en la versión de PC y de celular.', 0xFFFF7070);
			return;
		}
		GameBananaInstaller.enqueue(selected, file, details.latestFile, details.elsewhere.length > 0 ? details.elsewhere[0].site : null);
		FlxG.sound.play(Paths.sound('confirmMenu'), 0.6);
		setStatus('Bajando ${file.name}: sigue aunque salgas de acá (pestaña DESCARGAS).');
		refreshActions();
	}

	function refreshProgress():Void
	{
		final task:Null<GameBananaTask> = selected == null ? null : GameBananaInstaller.forMod(selected.id);
		final show:Bool = task != null && (!task.finished || task.stage == Failed || task.stage == Done);
		progressBack.visible = progressBar.visible = progressText.visible = show;
		if (!show)
			return;
		paintBar(progressBar, 710, 530, 14, task);
		progressText.text = task.describe();
	}

	function showPreview():Void
	{
		final token:Int = ++previewToken;
		arrowLeft.visible = arrowRight.visible = previewImages.length > 1;
		previewText.text = previewImages.length > 1 ? '${previewIndex + 1} / ${previewImages.length}' : '';
		if (previewImages.length == 0)
		{
			preview.makeGraphic(640, 360, 0xFF101010);
			return;
		}
		GameBananaAPI.image(previewImages[previewIndex], bytes -> decode(bytes, bitmap ->
		{
			if (!exists || token != previewToken)
				return;
			preview.loadGraphic(FlxGraphic.fromBitmapData(fitBitmap(bitmap, 640, 360, true), false, null, false));
		}));
	}

	function changePreview(delta:Int):Void
	{
		if (previewImages.length < 2)
			return;
		previewIndex = (previewIndex + delta + previewImages.length) % previewImages.length;
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
		showPreview();
	}

	function scrollDescription(delta:Float):Void
	{
		final maxScroll:Float = Math.max(0, descriptionText.height - 194);
		descriptionScroll = Math.max(0, Math.min(maxScroll, descriptionScroll + delta));
		descriptionText.y = 450 - descriptionScroll;
		descriptionText.clipRect = new FlxRect(0, descriptionScroll, 616, 194);
	}

	// ---------- descargas ----------

	function onQueueChange():Void
	{
		downloadsDirty = true;
		final pending:Int = GameBananaInstaller.pendingCount();
		tabTexts[TAB_DOWNLOADS].text = pending > 0 ? 'DESCARGAS ($pending)' : 'DESCARGAS';
		if (detailOpen)
			refreshActions();
	}

	function onQueueInstalled(task:GameBananaTask):Void
	{
		final folders:Array<String> = task.folders;
		setStatus('Instalado: ${task.mod.name} (mods/${folders.join(', mods/')}). Ya está activado en el menú de mods.', 0xFF7CFF9A);
		FlxG.sound.play(Paths.sound('confirmMenu'), 0.6);
		if (!detailOpen && tab != TAB_DOWNLOADS)
			buildCards();
	}

	function buildDownloads():Void
	{
		downloadsDirty = false;
		downloadsGroup.forEach(sprite -> sprite.destroy());
		downloadsGroup.clear();
		downloadBars = [];
		final tasks:Array<GameBananaTask> = GameBananaInstaller.tasks;
		if (downloadIndex >= tasks.length)
			downloadIndex = tasks.length - 1;
		if (downloadIndex < 0)
			downloadIndex = 0;
		final start:Int = Std.int(Math.max(0, Math.min(downloadIndex - 3, tasks.length - DOWNLOAD_ROWS)));
		for (row in 0...DOWNLOAD_ROWS)
		{
			final index:Int = start + row;
			if (index >= tasks.length)
				break;
			final task:GameBananaTask = tasks[index];
			final y:Float = GRID_TOP + row * DOWNLOAD_ROW;
			final selectedRow:Bool = index == downloadIndex;
			downloadsGroup.add(box(MARGIN, y, FlxG.width - MARGIN * 2, DOWNLOAD_ROW - 8, selectedRow ? 0xFF3A3A3A : FlxColor.BLACK, 0.7, 10));
			downloadsGroup.add(label(MARGIN + 14, y + 6, 760, 18, (selectedRow ? '> ' : '') + task.mod.name, selectedRow ? YELLOW : FlxColor.WHITE));
			downloadsGroup.add(label(MARGIN + 14, y + 30, 760, 14, task.file.name + '  (' + GameBananaAPI.formatSize(task.file.size) + ')', 0xFFBBBBBB));
			final barBack:FlxSprite = box(820, y + 14, 400, 12, 0xFF333333, 1, 0);
			final bar:FlxSprite = new FlxSprite(820, y + 14).makeGraphic(1, 12, YELLOW);
			final text:FlxText = label(820, y + 32, 400, 14, '', 0xFFCCCCCC);
			downloadsGroup.add(barBack);
			downloadsGroup.add(bar);
			downloadsGroup.add(text);
			downloadBars.push({task: task, bar: bar, text: text});
		}
		updateDownloadBars();
		refreshChips();
	}

	function updateDownloadBars():Void
	{
		for (entry in downloadBars)
		{
			final task:GameBananaTask = entry.task;
			paintBar(entry.bar, 820, 400, 12, task);
			entry.text.text = task.describe();
		}
	}

	/** Una barra de progreso: el ancho y el color (dibujado) según cómo va la tarea. */
	function paintBar(bar:FlxSprite, x:Float, width:Int, height:Int, task:GameBananaTask):Void
	{
		final color:FlxColor = switch (task.stage)
		{
			case Failed: 0xFFFF6060;
			case Cancelled: 0xFF888888;
			case Done: 0xFF4FBF7A;
			default: YELLOW;
		}
		final size:Int = Std.int(Math.max(1, width * task.ratio()));
		if (bar.width != size || bar.pixels.getPixel32(0, 0) != color)
			bar.makeGraphic(size, height, color, true);
		bar.x = x;
	}

	function downloadAction(remove:Bool):Void
	{
		final tasks:Array<GameBananaTask> = GameBananaInstaller.tasks;
		if (tasks.length == 0)
			return;
		final task:GameBananaTask = tasks[Std.int(Math.max(0, Math.min(tasks.length - 1, downloadIndex)))];
		if (remove)
		{
			GameBananaInstaller.remove(task);
			FlxG.sound.play(Paths.sound('cancelMenu'), 0.5);
		}
		else if (task.stage == Failed || task.stage == Cancelled)
		{
			GameBananaInstaller.retry(task);
			FlxG.sound.play(Paths.sound('confirmMenu'), 0.5);
		}
		else
			openDetails(task.mod);
		downloadsDirty = true;
	}

	// ---------- update ----------

	override public function update(elapsed:Float):Void
	{
		super.update(elapsed);

		if (detailOpen)
			refreshProgress();
		if (tab == TAB_DOWNLOADS && !detailOpen)
		{
			if (downloadsDirty)
				buildDownloads();
			else
				updateDownloadBars();
		}

		final typing:Bool = PsychUIInputText.focusOn != null || wasTyping;
		wasTyping = PsychUIInputText.focusOn != null;
		if (searchInput.visible)
		{
			// el campo de Psych no suelta el foco con Esc: se cierra acá
			if (FlxG.keys.justPressed.ESCAPE || PsychUIInputText.focusOn != searchInput)
			{
				closeSearch();
				setStatus('');
			}
			return;
		}
		if (typing)
			return;

		mouse();
		keys();
	}

	/** El cursor cambia sobre lo que se puede tocar. */
	function pointer():Void
	{
		for (one in tabTexts) if (FluxCursor.over(one)) return;
		if (details != null)
		{
			if (FluxCursor.over(arrowLeft) || FluxCursor.over(arrowRight)) return;
			for (one in actions) if (FluxCursor.over(one.text)) return;
			return;
		}
		for (one in chips) if (FluxCursor.over(one.bg)) return;
		for (one in cards) if (FluxCursor.over(one)) return;
	}

	function mouse():Void
	{
		pointer();
		if (FlxG.mouse.justPressed)
		{
			for (i in 0...tabTexts.length)
				if (FlxG.mouse.overlaps(tabTexts[i]))
				{
					if (detailOpen)
						closeDetails();
					switchTab(i);
					return;
				}
		}
		if (detailOpen)
		{
			if (FlxG.mouse.wheel != 0)
				scrollDescription(-FlxG.mouse.wheel * 40);
			if (FlxG.mouse.justPressed)
			{
				if (FlxG.mouse.overlaps(arrowLeft) && arrowLeft.visible)
					changePreview(-1);
				else if (FlxG.mouse.overlaps(arrowRight) && arrowRight.visible)
					changePreview(1);
				else if (FlxG.mouse.overlaps(filesText) && details != null && details.files.length > 1)
				{
					fileIndex = (fileIndex + 1) % details.files.length;
					refreshFiles();
				}
				else
				{
					for (i in 0...actions.length)
						if (FlxG.mouse.overlaps(actions[i].text))
						{
							selectAction(i, false);
							runAction();
							return;
						}
				}
			}
			return;
		}
		if (FlxG.mouse.justPressed || FlxG.mouse.justPressedRight)
		{
			for (chip in chips)
				if (FlxG.mouse.overlaps(chip.bg))
				{
					pressChip(chip.id, FlxG.mouse.justPressedRight ? -1 : 1);
					return;
				}
		}
		if (tab == TAB_DOWNLOADS)
		{
			if (FlxG.mouse.wheel != 0)
			{
				downloadIndex -= FlxG.mouse.wheel > 0 ? 1 : -1;
				downloadsDirty = true;
			}
			return;
		}
		if (FlxG.mouse.wheel != 0)
			changePage(FlxG.mouse.wheel > 0 ? -1 : 1);
		if (FlxG.mouse.justMoved || FlxG.mouse.justPressed)
		{
			for (i in 0...cards.length)
			{
				if (FlxG.mouse.overlaps(cards[i]))
				{
					if (FlxG.mouse.justPressed)
					{
						highlight(i, false);
						openDetails(cards[i].mod);
					}
					else if (i != selectedIndex)
						highlight(i);
					return;
				}
			}
		}
	}

	function keys():Void
	{
		if (detailOpen)
		{
			if (controls.BACK)
				closeDetails();
			else if (controls.UI_LEFT_P)
				changePreview(-1);
			else if (controls.UI_RIGHT_P)
				changePreview(1);
			else if (controls.UI_UP_P)
				selectAction(actionIndex - 1);
			else if (controls.UI_DOWN_P)
				selectAction(actionIndex + 1);
			else if (controls.ACCEPT)
				runAction();
			else if (FlxG.keys.justPressed.TAB && details != null && details.files.length > 1)
			{
				fileIndex = (fileIndex + (FlxG.keys.pressed.SHIFT ? details.files.length - 1 : 1)) % details.files.length;
				FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
				refreshFiles();
			}
			else if (FlxG.keys.justPressed.F && selected != null)
				toggleFavorite(selected);
			else if (FlxG.keys.justPressed.PAGEDOWN)
				scrollDescription(120);
			else if (FlxG.keys.justPressed.PAGEUP)
				scrollDescription(-120);
			return;
		}

		if (controls.BACK)
		{
			if (tab == TAB_BROWSE && query.length > 0)
			{
				query = '';
				lastQuery = '';
				page = 1;
				FlxG.sound.play(Paths.sound('cancelMenu'), 0.5);
				load();
			}
			else
				leave();
			return;
		}
		if (FlxG.keys.justPressed.Q)
			switchTab(tab - 1);
		else if (FlxG.keys.justPressed.E)
			switchTab(tab + 1);

		if (tab == TAB_DOWNLOADS)
		{
			final count:Int = GameBananaInstaller.tasks.length;
			if (count > 0)
			{
				if (controls.UI_UP_P)
				{
					downloadIndex = (downloadIndex - 1 + count) % count;
					downloadsDirty = true;
					FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
				}
				else if (controls.UI_DOWN_P)
				{
					downloadIndex = (downloadIndex + 1) % count;
					downloadsDirty = true;
					FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
				}
				else if (controls.ACCEPT)
					downloadAction(false);
				else if (FlxG.keys.justPressed.DELETE)
					downloadAction(true);
			}
			if (FlxG.keys.justPressed.C)
				GameBananaInstaller.clearFinished();
			return;
		}

		if (controls.UI_RIGHT_P)
			moveSelection(1, 0);
		else if (controls.UI_LEFT_P)
			moveSelection(-1, 0);
		else if (controls.UI_DOWN_P)
			moveSelection(0, 1);
		else if (controls.UI_UP_P)
			moveSelection(0, -1);
		else if (controls.ACCEPT && cards.length > 0)
			openDetails(cards[selectedIndex].mod);
		else if (FlxG.keys.justPressed.LBRACKET)
			changePage(-1);
		else if (FlxG.keys.justPressed.RBRACKET)
			changePage(1);
		else if (FlxG.keys.justPressed.F && cards.length > 0)
			toggleFavorite(cards[selectedIndex].mod);
		else if (FlxG.keys.justPressed.M)
			toggleMature();
		else if (FlxG.keys.justPressed.R && tab == TAB_BROWSE)
			load();
		else if (tab == TAB_BROWSE)
		{
			if (FlxG.keys.justPressed.SLASH || (FlxG.keys.pressed.CONTROL && FlxG.keys.justPressed.F))
				openSearch();
			else if (FlxG.keys.justPressed.TAB)
				cycleSort(FlxG.keys.pressed.SHIFT ? -1 : 1);
			else if (FlxG.keys.justPressed.T)
				cycleCategory(FlxG.keys.pressed.SHIFT ? -1 : 1);
		}
	}

	function leave():Void
	{
		GameBananaAPI.cancelImages();
		FlxG.sound.play(Paths.sound('cancelMenu'));
		MusicBeatState.switchState(new ModsMenuState());
	}

	override public function destroy():Void
	{
		GameBananaInstaller.onChange.remove(onQueueChange);
		GameBananaInstaller.onInstalled.remove(onQueueInstalled);
		if (PsychUIInputText.focusOn == searchInput)
			PsychUIInputText.focusOn = null;
		super.destroy();
	}
}

/** Un mod en la grilla: la miniatura, el nombre, el autor y las etiquetas. */
class GameBananaCard extends FlxSpriteGroup
{
	public final mod:GameBananaMod;

	public var thumb:FlxSprite;

	var outline:FlxSprite;
	var badgeText:FlxText;
	final cardWidth:Int;
	final cardHeight:Int;
	final thumbHeight:Int = 118;

	public function new(state:GameBananaState, mod:GameBananaMod, x:Float, y:Float, width:Int, height:Int, font:String)
	{
		super(x, y);
		this.mod = mod;
		this.cardWidth = width;
		this.cardHeight = height;

		outline = new FlxSprite(-3, -3).makeGraphic(width + 6, height + 6, 0xFFFFD232);
		outline.visible = false;
		add(outline);
		add(new FlxSprite().makeGraphic(width, height, 0xFF141414));

		thumb = new FlxSprite().makeGraphic(width, thumbHeight, 0xFF262626);
		add(thumb);

		final name:FlxText = new FlxText(6, thumbHeight + 4, width - 12, mod.name, 14);
		name.setFormat(font, 14, FlxColor.WHITE, LEFT, OUTLINE, FlxColor.BLACK);
		if (name.height > 36)
		{
			// dos líneas como mucho
			var cut:String = mod.name;
			while (name.height > 36 && cut.length > 4)
			{
				cut = cut.substr(0, cut.length - 2);
				name.text = cut + '...';
			}
		}
		add(name);
		final author:FlxText = new FlxText(6, height - 18, width - 12, mod.author, 12);
		author.setFormat(font, 12, 0xFFAAAAAA, LEFT);
		add(author);

		badgeText = new FlxText(4, 4, width - 8, '', 12);
		badgeText.setFormat(font, 12, FlxColor.WHITE, RIGHT, OUTLINE, FlxColor.BLACK);
		badgeText.borderSize = 1.5;
		add(badgeText);
	}

	public function setThumbnail(bitmap:BitmapData):Void
	{
		thumb.loadGraphic(FlxGraphic.fromBitmapData(GameBananaState.fitBitmap(bitmap, cardWidth, thumbHeight, false), false, null, false));
	}

	public function setSelected(value:Bool):Void
		outline.visible = value;

	public function refreshBadges(showMature:Bool):Void
	{
		final badges:Array<String> = [];
		final task:Null<GameBananaTask> = GameBananaInstaller.forMod(mod.id);
		if (task != null && !task.finished)
			badges.push('BAJANDO');
		else if (GameBananaLibrary.hasUpdate(mod))
			badges.push('ACTUALIZAR');
		else if (GameBananaLibrary.linkedFolders(mod.id).length > 0)
			badges.push('INSTALADO');
		if (GameBananaLibrary.isFavorite(mod.id))
			badges.push('FAVORITO');
		if (mod.mature && showMature)
			badges.push('+18');
		badgeText.text = badges.join(' | ');
		badgeText.color = badges.length > 0 && badges[0] == 'ACTUALIZAR' ? 0xFFF08A3C : (badges.length > 0 && badges[0] == 'INSTALADO' ? 0xFF7CFF9A : FlxColor.WHITE);
	}
}
