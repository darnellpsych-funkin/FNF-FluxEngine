@echo off
color 0a
rem la carpeta de SKEngine, aunque se abra desde otro lado
cd /d "%~dp0.."
echo SKEngine: instalando las librerias...
echo Puede tardar unos minutos segun tu internet.
echo.
rem Haxe trae haxelib, y Git hace falta para las librerias que se bajan de GitHub y GitLab
set "flux_falta="
where haxelib >nul 2>&1
if errorlevel 1 (
	echo Falta Haxe: instala Haxe 4.3 desde https://haxe.org/download
	set "flux_falta=1"
)
where git >nul 2>&1
if errorlevel 1 (
	echo Falta Git: instalalo desde https://git-scm.com/install/windows
	set "flux_falta=1"
)
if defined flux_falta (
	echo.
	echo Despues de instalar, reinicia la PC y abre este archivo otra vez.
	pause
	exit /b 1
)
rem SKEngine guarda sus librerias en su propia carpeta (.haxelib), separadas de las de otros
rem engines. Asi no se mezcla con, por ejemplo, el Lime de Git de V-Slice, que no trae lime.ndll.
if not exist ".haxelib\" (
	echo Creando la carpeta de librerias de SKEngine: .haxelib
	haxelib newrepo
)
rem Las mismas que setup/unix.sh, hmm.json y Project.xml. FluxScript, SScript, Luau, hscript-improved,
rem hscript-plus, FunkinModchart, Moonchart y ZS vienen incluidos en source/flux/vendor (no se instalan).
rem Las herramientas de C++ de Visual Studio las instala setup\windows-msvc.bat (si faltan, se ofrece al final).
@echo on
haxelib install hxcpp 4.3.2
haxelib install hxcpp-debug-server
haxelib install lime 8.1.2
haxelib install openfl 9.3.3
haxelib install flixel 5.6.1
haxelib install flixel-addons 3.2.2
haxelib install flixel-tools 1.5.1
haxelib install hscript-iris 1.1.3
haxelib install hscript 2.6.0
haxelib install rulescript 0.2.0
haxelib install nxscript 0.5.8
haxelib install tjson 1.4.0
haxelib install hxdiscord_rpc 1.2.4
haxelib install hxvlc 2.0.1 --skip-dependencies
haxelib set hxcpp 4.3.2
haxelib set lime 8.1.2
haxelib set openfl 9.3.3
haxelib set flixel 5.6.1
haxelib set flixel-addons 3.2.2
haxelib set hscript 2.6.0
haxelib set hxvlc 2.0.1
haxelib set hxdiscord_rpc 1.2.4
haxelib git flxanimate https://github.com/Dot-Stuff/flxanimate 768740a56b26aa0c072720e0d1236b94afe68e3e
haxelib git linc_luajit https://github.com/superpowers04/linc_luajit 1906c4a96f6bb6df66562b3f24c62f4c5bba14a7
haxelib git funkin.vis https://github.com/FunkinCrew/funkVis 22b1ce089dd924f15cdc4632397ef3504d464e90
haxelib git grig.audio https://gitlab.com/haxe-grig/grig.audio.git cbf91e2180fd2e374924fe74844086aab7891666
@echo off
call setup\revisar_librerias.bat debug
if errorlevel 1 (
	pause
	exit /b 1
)
rem para compilar en Windows tambien hacen falta las herramientas de C++ de Visual Studio
call setup\revisar_msvc.bat mostrar
if errorlevel 1 (
	echo.
	echo Las librerias estan, pero falta Visual Studio: sus herramientas de C++ hacen falta para compilar.
	choice /c SN /m "Instalarlas ahora con setup\windows-msvc.bat"
	if errorlevel 1 if not errorlevel 2 call setup\windows-msvc.bat
)
echo.
echo Listo. Ahora abre art\buildScripts\build_x64.bat para compilar.
pause
