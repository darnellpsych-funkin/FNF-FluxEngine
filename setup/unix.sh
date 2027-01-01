#!/bin/sh
# SKEngine: instala las librerias en Linux y Mac.
# Antes necesitas Haxe 4.3 (https://haxe.org/download). En Linux tambien g++ y VLC para los videos:
#   sudo apt install build-essential libvlc-dev libvlccore-dev vlc-bin
cd "$(dirname "$0")/.." || exit 1
for programa in haxelib git; do
	if ! command -v $programa >/dev/null 2>&1; then
		echo "Falta $programa: instala Haxe 4.3 (https://haxe.org/download) y Git, y abre este archivo otra vez."
		exit 1
	fi
done
echo "SKEngine: instalando las librerias..."
echo "Puede tardar unos minutos segun tu internet."
echo

# SKEngine guarda sus librerias en su propia carpeta (.haxelib), separadas de las de otros
# engines. Asi no se mezcla con, por ejemplo, el Lime de Git de V-Slice.
if [ ! -d ".haxelib" ]; then
	echo "Creando la carpeta de librerias de SKEngine: .haxelib"
	haxelib newrepo
fi

# Las mismas que setup/windows.bat (y las de Project.xml)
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

sh setup/revisar_librerias.sh debug || exit 1
echo
echo "Listo. Ahora abre art/buildScripts/build_unix.sh para compilar."
