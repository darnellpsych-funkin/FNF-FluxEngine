#!/bin/sh
cd "$(dirname "$0")/../.." || exit 1
if [ ! -d ".haxelib" ]; then
	echo "Falta la carpeta de librerias de SKEngine: primero abre setup/unix.sh"
	exit 1
fi
# hxcpp busca las librerias desde la carpeta de Haxe (HAXEPATH, si existe) y ahi no ve la carpeta .haxelib
export HAXELIB_PATH="$PWD/.haxelib"
sh setup/revisar_librerias.sh debug || exit 1
echo "BUILDING GAME"
haxelib run lime build cpp -debug || { echo "No se pudo compilar: revisa el error de arriba."; exit 1; }
echo "done. El juego queda en export/debug/"
