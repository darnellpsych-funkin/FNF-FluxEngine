@echo off
rem SKEngine: revisa que esten las librerias para compilar (en la carpeta .haxelib).
rem La usan setup\windows.bat al final y los .bat de art\buildScripts antes de compilar.
rem Con "debug" tambien revisa la del debug (hxcpp-debug-server).
rem No pide las opcionales, porque sin ellas el juego se compila igual: hxdiscord_rpc (el estado de Discord)
rem y funkin.vis con grig.audio (solo los usan los builds con -D officialBuild).
setlocal
cd /d "%~dp0.."
set "libs=hxcpp lime openfl flixel flixel-addons tjson hscript-iris hscript rulescript nxscript hxvlc flxanimate linc_luajit"
if /i "%~1"=="debug" set "libs=%libs% hxcpp-debug-server"
set "faltan="
set "sin_discord="
for %%L in (%libs%) do (
	haxelib path %%L >nul 2>&1
	if errorlevel 1 call set "faltan=%%faltan%% %%L"
)
rem hxcpp usa la version que este puesta de estas dos, y no la que pide Project.xml: que sea la misma
haxelib path hxvlc:2.0.1 >nul 2>&1
if not errorlevel 1 haxelib set hxvlc 2.0.1 >nul 2>&1
haxelib path hxdiscord_rpc:1.2.4 >nul 2>&1
if errorlevel 1 (
	set "sin_discord=1"
) else (
	haxelib set hxdiscord_rpc 1.2.4 >nul 2>&1
)
if not defined faltan (
	if defined sin_discord echo Discord: no esta hxdiscord_rpc, asi que el juego se compila sin el estado de Discord. No hace falta para jugar.
	exit /b 0
)
echo.
echo Faltan estas librerias de SKEngine:%faltan%
echo Vuelve a abrir setup\windows.bat y espera a que diga Listo.
echo Si alguna linea dice Error, revisa tu internet y abrelo otra vez
echo (las que ya se instalaron no se vuelven a bajar).
echo.
exit /b 1
