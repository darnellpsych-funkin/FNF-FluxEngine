@echo off
rem Flux Engine: revisa que esten las librerias para compilar (en la carpeta .haxelib).
rem La usan setup\windows.bat al final y los .bat de art\buildScripts antes de compilar.
rem Con "debug" tambien revisa la del debug (hxcpp-debug-server).
setlocal
cd /d "%~dp0.."
set "libs=hxcpp lime openfl flixel flixel-addons tjson hscript-iris hscript rulescript nxscript hxvlc hxdiscord_rpc flxanimate linc_luajit funkin.vis grig.audio"
if /i "%~1"=="debug" set "libs=%libs% hxcpp-debug-server"
set "faltan="
for %%L in (%libs%) do (
	haxelib path %%L >nul 2>&1
	if errorlevel 1 call set "faltan=%%faltan%% %%L"
)
if not defined faltan exit /b 0
echo.
echo Faltan estas librerias de Flux:%faltan%
echo Vuelve a abrir setup\windows.bat y espera a que diga Listo.
echo Si alguna linea dice Error, revisa tu internet y abrelo otra vez
echo (las que ya se instalaron no se vuelven a bajar).
echo.
exit /b 1
