@echo off
color 0a
rem la carpeta de SKEngine, aunque se abra desde otro lado
cd /d "%~dp0..\.."
if not exist ".haxelib\" (
	echo Falta la carpeta de librerias de SKEngine: primero abre setup\windows.bat
	echo.
	pause
	exit /b 1
)
rem hxcpp busca las librerias desde la carpeta de Haxe (HAXEPATH) y ahi no ve la carpeta .haxelib: sin
rem esta linea dice "Could not find haxelib hxdiscord_rpc" (o hxvlc) aunque esten instaladas
set "HAXELIB_PATH=%CD%\.haxelib"
call setup\revisar_librerias.bat
if errorlevel 1 (
	pause
	exit /b 1
)
rem sin las herramientas de C++ de Visual Studio, hxcpp no puede compilar en Windows
set "flux_vs=1"
call setup\revisar_msvc.bat
if errorlevel 1 set "flux_vs="
if not defined flux_vs echo Ojo: no encontre las herramientas de C++ de Visual Studio. Si no compila, abre setup\windows-msvc.bat
echo BUILDING GAME
haxelib run lime build windows -32 -release -D 32bits -D HXCPP_M32
if errorlevel 1 (
	echo.
	echo No se pudo compilar: revisa el error de arriba.
	if not defined flux_vs echo Seguramente falta Visual Studio: abre setup\windows-msvc.bat
	echo Si no sabes que significa el error, abre setup\read_this_if_you_cant_compile.html
	pause
	exit /b 1
)
echo.
echo done.
pause
explorer.exe export\32bit\windows\bin
