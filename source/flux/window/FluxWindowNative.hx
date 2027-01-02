package flux.window;

import haxe.io.Bytes;

/**
 * Flux Engine: lo que solo se puede hacer hablando con Windows, para los eventos de la ventana (FluxWindowEvents): la barra de
 * título del juego, la barra de tareas, los íconos del escritorio, el fondo de pantalla y la foto de la pantalla. En los otros
 * sistemas no hace nada y devuelve false.
 *
 * Lo que toca el escritorio pregunta antes si el jugador lo permite (SK Options > Ventana y escritorio), así que un script no
 * puede usarlo por su cuenta. El fondo de pantalla se cambia sin guardarlo en Windows: al volver a entrar a la sesión está el de
 * siempre, aunque el juego se haya cerrado de golpe.
 */
#if (cpp && windows)
@:cppFileCode('
#include <windows.h>
#include <dwmapi.h>

static HWND fluxw_window = 0;

static BOOL CALLBACK fluxw_findGame(HWND handle, LPARAM) {
	DWORD process = 0;
	GetWindowThreadProcessId(handle, &process);
	if (process != GetCurrentProcessId() || GetWindow(handle, GW_OWNER) != 0 || !IsWindowVisible(handle)) return TRUE;
	wchar_t name[64];
	if (GetClassNameW(handle, name, 64) > 0 && lstrcmpW(name, L"ConsoleWindowClass") == 0) return TRUE;
	fluxw_window = handle;
	return FALSE;
}

static HWND fluxw_game() {
	if (fluxw_window == 0 || !IsWindow(fluxw_window)) {
		fluxw_window = 0;
		EnumWindows(fluxw_findGame, 0);
	}
	return fluxw_window;
}

static bool fluxw_attribute(int which, int value) {
	HWND window = fluxw_game();
	DWORD data = (DWORD)value;
	return window != 0 && SUCCEEDED(DwmSetWindowAttribute(window, (DWORD)which, &data, sizeof(data)));
}

static void fluxw_redrawFrame() {
	HWND window = fluxw_game();
	if (window != 0) SetWindowPos(window, 0, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED);
}

static bool fluxw_show(HWND window, bool show) {
	if (window == 0) return false;
	ShowWindow(window, show ? SW_SHOWNA : SW_HIDE);
	return true;
}

static bool fluxw_taskbar(bool show) {
	bool done = fluxw_show(FindWindowW(L"Shell_TrayWnd", 0), show);
	HWND other = 0;
	while ((other = FindWindowExW(0, other, L"Shell_SecondaryTrayWnd", 0)) != 0) fluxw_show(other, show);
	return done;
}

static HWND fluxw_iconList() {
	HWND desktop = FindWindowW(L"Progman", 0);
	HWND view = desktop != 0 ? FindWindowExW(desktop, 0, L"SHELLDLL_DefView", 0) : 0;
	HWND worker = 0;
	while (view == 0 && (worker = FindWindowExW(0, worker, L"WorkerW", 0)) != 0) view = FindWindowExW(worker, 0, L"SHELLDLL_DefView", 0);
	return view != 0 ? FindWindowExW(view, 0, L"SysListView32", 0) : 0;
}

static bool fluxw_moveIcons(int x, int y) {
	HWND list = fluxw_iconList();
	return list != 0 && SetWindowPos(list, 0, x, y, 0, 0, SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE) != 0;
}

static ::String fluxw_wallpaper() {
	wchar_t path[1024];
	path[0] = 0;
	if (!SystemParametersInfoW(SPI_GETDESKWALLPAPER, 1024, path, 0)) return ::String();
	path[1023] = 0;
	return ::String::create(path);
}

static bool fluxw_setWallpaper(::String path) {
	return SystemParametersInfoW(SPI_SETDESKWALLPAPER, 0, (void *)path.__WCStr(), SPIF_SENDCHANGE) != 0;
}

static RECT fluxw_screen() {
	MONITORINFO data;
	data.cbSize = sizeof(data);
	RECT none = {0, 0, 0, 0};
	return GetMonitorInfoW(MonitorFromWindow(fluxw_game(), MONITOR_DEFAULTTOPRIMARY), &data) ? data.rcMonitor : none;
}

static bool fluxw_capture(unsigned char *out, int width, int height) {
	RECT area = fluxw_screen();
	HDC screen = GetDC(0);
	HDC copy = CreateCompatibleDC(screen);
	HBITMAP picture = CreateCompatibleBitmap(screen, width, height);
	HGDIOBJ before = SelectObject(copy, picture);
	bool done = BitBlt(copy, 0, 0, width, height, screen, area.left, area.top, SRCCOPY) != 0;
	SelectObject(copy, before);
	BITMAPINFO info;
	ZeroMemory(&info, sizeof(info));
	info.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
	info.bmiHeader.biWidth = width;
	info.bmiHeader.biHeight = -height;
	info.bmiHeader.biPlanes = 1;
	info.bmiHeader.biBitCount = 32;
	info.bmiHeader.biCompression = BI_RGB;
	done = done && GetDIBits(copy, picture, 0, height, out, &info, DIB_RGB_COLORS) == height;
	DeleteObject(picture);
	DeleteDC(copy);
	ReleaseDC(0, screen);
	// de BGRX (Windows) a ARGB (BitmapData)
	for (int i = 0; done && i < width * height * 4; i += 4) {
		unsigned char blue = out[i], green = out[i + 1], red = out[i + 2];
		out[i] = 255;
		out[i + 1] = red;
		out[i + 2] = green;
		out[i + 3] = blue;
	}
	return done;
}
')
#end
class FluxWindowNative
{
	// los números de DwmSetWindowAttribute
	static inline var DARK:Int = 20;
	static inline var DARK_OLD:Int = 19; // Windows 10 antes de la 2004
	static inline var CORNER:Int = 33;
	static inline var BORDER:Int = 34;
	static inline var CAPTION:Int = 35;
	static inline var TEXT:Int = 36;
	static inline var NORMAL_COLOR:Int = -1;

	/** El color del borde de la ventana (0xRRGGBB, o -1 para el de siempre). Windows 11. */
	public static function borderColor(color:Int):Bool
		return attribute(BORDER, colorRef(color));

	/** El color de la barra de título. Windows 11. */
	public static function captionColor(color:Int):Bool
		return attribute(CAPTION, colorRef(color));

	/** El color del texto de la barra de título. Windows 11. */
	public static function textColor(color:Int):Bool
		return attribute(TEXT, colorRef(color));

	/** La barra de título oscura. Windows 10 (1809 o más nuevo) y 11. */
	public static function darkMode(dark:Bool):Bool
	{
		var done:Bool = attribute(DARK, dark ? 1 : 0) || attribute(DARK_OLD, dark ? 1 : 0);
		#if (cpp && windows) if (done) untyped __cpp__('fluxw_redrawFrame()'); #end
		return done;
	}

	/** Las esquinas de la ventana: 0 las de siempre, 1 rectas, 2 redondas, 3 poco redondas. Windows 11. */
	public static function corner(style:Int):Bool
		return attribute(CORNER, style);

	// Windows los lee como 0x00BBGGRR
	static function colorRef(color:Int):Int
		return color == NORMAL_COLOR ? NORMAL_COLOR : ((color & 0xFF) << 16) | (color & 0xFF00) | ((color >> 16) & 0xFF);

	static function attribute(which:Int, value:Int):Bool
	{
		#if (cpp && windows)
		return untyped __cpp__('fluxw_attribute({0}, {1})', which, value);
		#else
		return false;
		#end
	}

	// ------------------------------------------------------------------
	// El escritorio: esconder, mover o cambiar algo pregunta antes; devolverlo a como estaba, no
	// ------------------------------------------------------------------

	static function can(option:String):Bool
		return flux.safety.FluxFileGuard.option(option);

	/** Muestra o esconde la barra de tareas. */
	public static function taskbar(show:Bool):Bool
	{
		#if (cpp && windows)
		if (show || can('windowDesktop')) return untyped __cpp__('fluxw_taskbar({0})', show);
		#end
		return false;
	}

	/** Muestra o esconde los íconos del escritorio. */
	public static function desktopIcons(show:Bool):Bool
	{
		#if (cpp && windows)
		if (show || can('windowDesktop')) return untyped __cpp__('fluxw_show(fluxw_iconList(), {0})', show);
		#end
		return false;
	}

	/** Corre todos los íconos del escritorio (0, 0: su lugar). */
	public static function moveDesktopIcons(x:Int, y:Int):Bool
	{
		#if (cpp && windows)
		if ((x == 0 && y == 0) || can('windowDesktop')) return untyped __cpp__('fluxw_moveIcons({0}, {1})', x, y);
		#end
		return false;
	}

	static var ownWallpaper:String = null;

	/** Cambia el fondo de pantalla por una imagen (la ruta entera). */
	public static function wallpaper(file:String):Bool
	{
		#if (cpp && windows)
		if (!can('windowWallpaper')) return false;
		if (ownWallpaper == null) ownWallpaper = untyped __cpp__('fluxw_wallpaper()');
		if (ownWallpaper == null) return false; // sin saber cuál era no se cambia
		return untyped __cpp__('fluxw_setWallpaper({0})', file);
		#else
		return false;
		#end
	}

	/** Vuelve a poner el fondo de pantalla del jugador. */
	public static function restoreWallpaper():Bool
	{
		#if (cpp && windows)
		if (ownWallpaper == null) return true;
		var done:Bool = untyped __cpp__('fluxw_setWallpaper({0})', ownWallpaper);
		if (done) ownWallpaper = null;
		return done;
		#else
		return false;
		#end
	}

	/** Una foto de la pantalla donde está el juego, en ARGB; null si no se puede. */
	public static function screenshot():{width:Int, height:Int, pixels:Bytes}
	{
		#if (cpp && windows)
		if (!can('windowScreen')) return null;
		var width:Int = 0, height:Int = 0;
		untyped __cpp__('RECT area = fluxw_screen(); {0} = area.right - area.left; {1} = area.bottom - area.top', width, height);
		if (width < 1 || height < 1) return null;
		var pixels:Bytes = Bytes.alloc(width * height * 4);
		var done:Bool = untyped __cpp__('fluxw_capture((unsigned char *)&{0}[0], {1}, {2})', pixels.getData(), width, height);
		return done ? {width: width, height: height, pixels: pixels} : null;
		#else
		return null;
		#end
	}
}
