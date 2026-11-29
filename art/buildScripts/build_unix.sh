#!/bin/sh
cd "$(dirname "$0")/../.." || exit 1
if [ ! -d ".haxelib" ]; then
	echo "Falta la carpeta de librerias de Flux: primero abre setup/unix.sh"
	exit 1
fi
echo "BUILDING GAME"
haxelib run lime build cpp -release
echo "done. El juego queda en export/release/"
