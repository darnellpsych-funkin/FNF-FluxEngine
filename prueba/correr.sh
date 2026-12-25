#!/bin/bash
# correr.sh CARPETA_DEL_JUEGO LISTA: abre el juego compilado en una pantalla virtual, le saca fotos y las escribe en el registro
cd "$1" || exit 1
cp -r "$GITHUB_WORKSPACE/prueba/mods/." mods/
if [ -n "$MAS" ]; then cp -r "$GITHUB_WORKSPACE/prueba/$MAS/." mods/; fi
echo "$2" > lista.txt
export ALSOFT_DRIVERS=null LIBGL_ALWAYS_SOFTWARE=1 DISPLAY=:77 HOME="$PWD/casa"; mkdir -p casa fotos
Xvfb :77 -screen 0 1280x720x24 +extension GLX > /dev/null 2>&1 & sleep 2
glxinfo -B 2>/dev/null | grep -i "version\|renderer" | head -6
chmod +x FluxEngine; ldd ./FluxEngine | grep "not found"
if [ -n "$DEPURAR" ]; then JUEGO='gdb -batch -ex run -ex bt -ex "info threads" ./FluxEngine'; else JUEGO=./FluxEngine; fi
( timeout 330 bash -c "$JUEGO" > salida.txt 2>&1; echo "el juego termino con $?" >> salida.txt; touch termino ) & sleep 1
n=0; while [ ! -f termino ] && [ $n -lt 340 ]; do
	sleep 1; n=$((n + 1))
	if [ $((n % 5)) = 0 ]; then import -window root -resize 960x540 -quality 82 "fotos/$(printf %03d $n)_$(cat estado.txt 2>/dev/null | tr -c 'a-zA-Z0-9_\n-' '_').jpg" 2>/dev/null; fi
done
cp salida.txt salida2.txt; echo "===== salida ====="; grep -v "^$" salida.txt | cut -c1-600 | tail -${LINEAS:-220}
ls crash 2>/dev/null && tail -n 60 crash/* 2>/dev/null
echo "===== fotos ====="; ls fotos | tr '\n' ' '; echo
for f in $(ls fotos | grep -v "${MENOS:-antes}" | awk "NR % ${CADA:-2} == 0" | head -${MAXIMO:-14}); do echo "FOTO $f"; base64 -w 3000 "fotos/$f"; echo "FINFOTO"; done
