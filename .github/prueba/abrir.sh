#!/bin/bash
# abrir.sh CARPETA_DEL_JUEGO
# Abre el juego recién compilado en una pantalla virtual y corre tres canciones con los ejemplos de todos los lenguajes
# y una escena en 3D (docs/flux-examples). Falla si el juego se cierra solo o si un ejemplo da error. Las fotos quedan en CARPETA/fotos.
AQUI=$(cd "$(dirname "$0")" && pwd); EJEMPLOS=$AQUI/../../docs/flux-examples
cd "$1" || exit 1
mkdir -p mods/Ejemplos/scripts fotos casa
cp -r "$AQUI/Prueba" mods/
cp "$EJEMPLOS"/ejemplo* "$EJEMPLOS"/estilo-* "$EJEMPLOS"/clases.* "$EJEMPLOS"/{utilidades.luau,cancion.luaj,modchart.luajxx,mundo3d.luaj,palancas.flux} mods/Ejemplos/scripts/
cp -r "$EJEMPLOS"/scripts/. mods/Ejemplos/scripts/
cp -r "$EJEMPLOS"/modules mods/Ejemplos/
mkdir -p mods/Ejemplos/data/fresh # (sin placa de video, la calidad baja)
sed "s/makeRTXScene('escena')/makeRTXScene('escena', 'low')/" "$EJEMPLOS"/escenario-rtx.lua > mods/Ejemplos/data/fresh/escenario-rtx.lua
echo '{"name": "Ejemplos", "description": "", "runsGlobally": true}' > mods/Ejemplos/pack.json
echo "${2:-bopeebo|hard|12000; darnell|hard|8000; fresh|hard|6000}" > lista.txt
rm -f mods/Prueba/termino afuera.txt # (con el modo seguro, un script solo guarda adentro de mods/)

# sin parlantes ni placa de video
export ALSOFT_DRIVERS=null LIBGL_ALWAYS_SOFTWARE=1 DISPLAY=:77 HOME="$PWD/casa"
Xvfb :77 -screen 0 1280x720x24 +extension GLX > /dev/null 2>&1 &
pantalla=$!
sleep 2
chmod +x SKEngine
timeout -k 5 240 ./SKEngine > salida.txt 2>&1 &
juego=$!
for n in $(seq 1 240); do
	sleep 1
	[ -f mods/Prueba/termino ] && break
	ls crash/*.txt > /dev/null 2>&1 && break # (un error deja el juego esperando en una ventana con un botón)
	kill -0 $juego 2> /dev/null || break
	if [ $((n % 6)) = 0 ]; then import -window root -resize 960x540 -quality 80 "fotos/$(printf %03d "$n")_$(tr -c 'a-zA-Z0-9_\n-' '_' < mods/Prueba/estado.txt 2> /dev/null).jpg" 2> /dev/null; fi
done
sleep 2
pkill -9 SKEngine
wait $juego
codigo=$?
kill $pantalla 2> /dev/null

echo "===== lo que escribió el juego ====="
cut -c1-400 salida.txt
echo "===================================="
malo=0
if ls crash/*.txt > /dev/null 2>&1; then echo "::error::El juego dio un error"; cat crash/*.txt; malo=1; fi
if ! grep -q "\[prueba\] fin" salida.txt; then echo "::error::El juego no llegó al final de la prueba (código $codigo)"; malo=1; fi
if [ -f afuera.txt ]; then echo "::error::El modo seguro dejó que un script guarde fuera de mods/"; malo=1; fi
if grep "\[prueba\] ERROR\|: Error al cargar\|: Error en \|\[RTX\]\|RTX[A-Za-z]*: " salida.txt | sort -u | head -20 | grep .; then echo "::error::Un ejemplo de docs/flux-examples dio error en el juego compilado"; malo=1; fi
exit $malo
