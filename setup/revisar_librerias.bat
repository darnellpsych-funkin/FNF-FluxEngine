@echo off
rem Flux Engine: revisa que esten las librerias para compilar (en la carpeta .haxelib).
rem La usan setup\windows.bat al final y los .bat de art\buildScripts antes de compilar.
rem Con "debug" tambien revisa la del debug (hxcpp-debug-server).
rem No pide las opcionales, porque sin ellas el juego se compila igual: hxdiscord_rpc (el estado de Discord)
rem y funkin.vis con grig.audio (solo los usan los builds con -D officialBuild).
setlocal
cd /d "%~dp0.."
set "libs=hxcpp lime openfl flixel flixel-addons tjson hscript-iris hscript rulescript nxscript hxvlc flxanimate linc_luajit"
if /i "%~1"=="debug" set "libs=%libs% hxcpp-debug-server"
set "faltan="
for %%L in (%libs%) do (
	haxelib path %%L >nul 2>&1
	if errorlevel 1 call set "faltan=%%faltan%% %%L"
)
if not defined faltan (
	haxelib path hxdiscord_rpc:1.2.4 >nul 2>&1
	if errorlevel 1 echo Discord: no esta hxdiscord_rpc, asi que el juego se compila sin el estado de Discord. No hace falta para jugar.
	exit /b 0
)
echo.
echo Faltan estas librerias de Flux:%faltan%
echo Vuelve a abrir setup\windows.bat y espera a que diga Listo.
echo Si alguna linea dice Error, revisa tu internet y abrelo otra vez
echo (las que ya se instalaron no se vuelven a bajar).
echo.
exit /b 1
