#!/bin/bash
# compilar.sh SISTEMA OPCIONES...: compila el juego, muestra cómo va cada minuto y, si falla, los errores
L=/tmp/compilar.txt; F=/tmp/termino
if [ "$1" = android ]; then
  # Los encabezados precompilados no sirven de una vez para la otra (Clang mira la fecha de cada archivo)
  [ -d "$HXCPP_COMPILE_CACHE" ] && find "$HXCPP_COMPILE_CACHE" -name '*.pch' -delete
  # Hay archivos de C++ con expresiones tan anidadas que Clang se queda sin pila (8 MB)
  ulimit -s unlimited 2>/dev/null || ulimit -s "$(ulimit -H -s)"; echo "pila: $(ulimit -s)"
fi
for vez in 1 2 3; do
  rm -f "$F"; echo "== intento $vez =="
  ( haxelib run lime build "$@" > "$L" 2>&1; echo $? > "$F" ) &
  s=0
  while [ ! -e "$F" ]; do
    sleep 5; s=$((s + 5)); [ $((s % 60)) = 0 ] || continue
    echo "$(date -u +%H:%M) líneas: $(wc -l < "$L") | $(tail -c 400 "$L" | tr '\n\r\033' '   ' | tail -c 170)"
  done
  R=$(cat "$F")
  # Si uno de los archivos se corta solo se hace otra vuelta: los demás ya quedaron guardados
  [ "$R" != 0 ] && grep -q "killed by signal" "$L" || break
done
grep -v "^ *- \|^Creating \|Warning :\|warning C\|^\s*$" "$L" | cut -c1-300 | tail -80
if [ "$R" != 0 ]; then echo "===== errores (código $R) ====="; grep -n -i "error\|FAILURE\|went wrong" "$L" | cut -c1-400 | head -60; df -h; fi
exit "$R"
