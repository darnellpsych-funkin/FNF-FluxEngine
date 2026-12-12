@echo off
rem Flux Engine: revisa que esten las herramientas de C++ de Visual Studio (el compilador MSVC),
rem que hxcpp usa para compilar en Windows. Las busca con vswhere, igual que hxcpp.
rem Devuelve 0 si estan y 1 si no. Con "mostrar" dice donde estan.
setlocal
set "vswhere=%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe"
if not exist "%vswhere%" exit /b 1
set "vspath="
for /f "usebackq tokens=*" %%i in (`"%vswhere%" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath`) do set "vspath=%%i"
if not defined vspath exit /b 1
if /i "%~1"=="mostrar" echo Herramientas de C++ de Visual Studio: %vspath%
exit /b 0
