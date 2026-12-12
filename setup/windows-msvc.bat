@echo off
color 0a
rem Flux Engine: instala las herramientas de C++ de Visual Studio 2022 (Build Tools), que hxcpp usa
rem para compilar en Windows: el compilador MSVC y el SDK de Windows. No instala el editor de
rem Visual Studio. Si ya estan, no hace nada.
rem la carpeta de Flux, aunque se abra desde otro lado
cd /d "%~dp0.."
call setup\revisar_msvc.bat mostrar
if not errorlevel 1 (
	echo Ya tienes las herramientas de C++: no hace falta instalar nada.
	echo Ahora abre setup\windows.bat si no lo abriste antes, y despues art\buildScripts\build_x64.bat
	echo.
	pause
	exit /b 0
)
echo Flux Engine: instalando las herramientas de C++ de Visual Studio 2022.
echo Entre lo que se baja y lo que se instala son unos 5 GB: puede tardar bastante.
echo Va a aparecer el instalador de Microsoft. Si Windows pregunta si dejas que haga cambios, di que si.
echo.
set "installer=%TEMP%\vs_BuildTools_flux.exe"
curl -L -# -o "%installer%" https://aka.ms/vs/17/release/vs_BuildTools.exe
if errorlevel 1 (
	echo.
	echo No se pudo bajar el instalador de Microsoft: revisa tu internet y abre este archivo otra vez.
	pause
	exit /b 1
)
"%installer%" --passive --wait --norestart --add Microsoft.VisualStudio.Component.VC.Tools.x86.x64 --add Microsoft.VisualStudio.Component.Windows11SDK.22621
set "result=%errorlevel%"
del "%installer%" >nul 2>&1
echo.
rem 3010: se instalo, pero Windows pide reiniciar
if "%result%"=="3010" (
	echo Listo, pero Windows pide reiniciar la PC antes de compilar.
	pause
	exit /b 0
)
call setup\revisar_msvc.bat mostrar
if errorlevel 1 (
	echo No se termino de instalar: el instalador devolvio el codigo %result%.
	echo Abre este archivo otra vez. Si sigue fallando, abre el Visual Studio Installer y agrega
	echo "Desarrollo para el escritorio con C++".
	pause
	exit /b 1
)
echo Listo. Ahora abre setup\windows.bat si no lo abriste antes, y despues art\buildScripts\build_x64.bat
pause
