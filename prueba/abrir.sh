#!/bin/bash
. prueba/datos.sh; P="$GITHUB_WORKSPACE/prueba"
D=$(ls -d C:/juego/*/ | head -1); cd "$D"; ls
cp C:/mesa/x64/opengl32.dll C:/mesa/x64/libgallium_wgl.dll . ; cp C:/mesa/x64/libglapi.dll . 2>/dev/null
export GALLIUM_DRIVER=llvmpipe LIBGL_ALWAYS_SOFTWARE=1
if [ "$GL" = viejo ]; then export MESA_GL_VERSION_OVERRIDE=3.1COMPAT MESA_GLSL_VERSION_OVERRIDE=140; fi
powershell -NoProfile -Command "try { Set-DisplayResolution -Width 1920 -Height 1080 -Force } catch { \$_ }"
"./$EXE" > C:/salida.txt 2>&1 &
PID=$!
foto() {
  powershell -NoProfile -File "$(cygpath -w "$P/foto.ps1")" "C:\\foto.jpg" "$2" 2>&1 | head -5
  echo "FOTO $1.jpg"; base64 -w 3000 C:/foto.jpg; echo FINFOTO
}
s=0
for paso in $PASOS; do
  IFS=: read -r espera tecla <<< "$paso"
  sleep "$espera"; s=$((s + espera))
  if ! kill -0 $PID 2>/dev/null; then echo "EL JUEGO SE CERRÓ a los $s s"; wait $PID; echo "código $?"; foto "cerrado_$s"; break; fi
  foto "s$s" "$tecla"
done
kill -0 $PID 2>/dev/null && echo "SIGUE ABIERTO a los $s s"
powershell -NoProfile -Command "Get-Process | Where-Object { \$_.MainWindowTitle } | Select-Object Name, MainWindowTitle, WorkingSet64 | Format-Table -AutoSize -Wrap"
taskkill //F //IM "$EXE" 2>/dev/null
echo "== salida"; tail -c 6000 C:/salida.txt
for f in $(ls -t logs/* crash/* 2>/dev/null | head -3); do echo "== $f"; tail -c 7000 "$f"; done
exit 0
