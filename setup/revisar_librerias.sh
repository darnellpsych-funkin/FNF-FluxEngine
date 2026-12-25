#!/bin/sh
# Flux Engine: revisa que esten las librerias para compilar (en la carpeta .haxelib).
# La usan setup/unix.sh al final y los .sh de art/buildScripts antes de compilar.
# Con "debug" tambien revisa la del debug (hxcpp-debug-server).
# No pide las opcionales, porque sin ellas el juego se compila igual: hxdiscord_rpc (el estado de Discord)
# y funkin.vis con grig.audio (solo los usan los builds con -D officialBuild).
cd "$(dirname "$0")/.." || exit 1
libs="hxcpp lime openfl flixel flixel-addons tjson hscript-iris hscript rulescript nxscript hxvlc flxanimate linc_luajit"
if [ "$1" = "debug" ]; then
	libs="$libs hxcpp-debug-server"
fi
faltan=""
for lib in $libs; do
	haxelib path "$lib" >/dev/null 2>&1 || faltan="$faltan $lib"
done
if [ -z "$faltan" ]; then
	haxelib path hxdiscord_rpc:1.2.4 >/dev/null 2>&1 || echo "Discord: no esta hxdiscord_rpc, asi que el juego se compila sin el estado de Discord. No hace falta para jugar."
	exit 0
fi
echo
echo "Faltan estas librerias de Flux:$faltan"
echo "Vuelve a abrir setup/unix.sh y espera a que diga Listo."
echo "Si alguna linea dice Error, revisa tu internet y abrelo otra vez"
echo "(las que ya se instalaron no se vuelven a bajar)."
exit 1
