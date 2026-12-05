@echo off
color 0a
rem la carpeta de Flux, aunque se abra desde otro lado
cd /d "%~dp0..\.."
if not exist ".haxelib\" (
	echo Falta la carpeta de librerias de Flux: primero abre setup\windows.bat
	echo.
	pause
	exit /b 1
)
call setup\revisar_librerias.bat
if errorlevel 1 (
	pause
	exit /b 1
)
echo BUILDING GAME
haxelib run lime build windows -32 -release -D 32bits -D HXCPP_M32
if errorlevel 1 (
	echo.
	echo No se pudo compilar: revisa el error de arriba.
	pause
	exit /b 1
)
echo.
echo done.
pause
explorer.exe export\32bit\windows\bin
