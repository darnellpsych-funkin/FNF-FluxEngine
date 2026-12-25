#!/bin/sh
# web.sh: compila las máquinas virtuales para el navegador (HTML5). Necesita Emscripten (emcc).
# Deja fluxvm_web.js, que se carga antes que el juego:
#
#   source/flux/vm/native/web.sh carpeta [javascript] [python]
set -e
cd "$(dirname "$0")"
out="${1:-.}"
[ $# -gt 0 ] && shift
vendor=../../vendor
flags=""
files="fluxvm_core.c"
for language in ${*:-javascript python}; do
	case "$language" in
		javascript)
			flags="$flags -DFLUXVM_WITH_JAVASCRIPT -I$vendor/quickjs"
			files="$files fluxvm_js.c fluxvm_quickjs.c"
			;;
		python)
			flags="$flags -DFLUXVM_WITH_PYTHON -DPK_ENABLE_OS=0 -DPK_MAX_CO_VARNAMES=256 -I$vendor/pocketpy -I$vendor/pocketpy/include"
			files="$files fluxvm_py.c fluxvm_pocketpy.c"
			;;
	esac
done
funcs=$(grep -oE '\bfluxvm_[a-z]+ \(' fluxvm_api.h | sed 's/ (//' | sort -u | sed "s/.*/'_&'/" | tr '\n' ',' | sed 's/,$//')
emcc -O2 -std=gnu11 -D_GNU_SOURCE -DNDEBUG -fno-strict-aliasing -funsigned-char -w $flags $files -o "$out/fluxvm_web.js" \
	-s SINGLE_FILE=1 -s WASM_ASYNC_COMPILATION=0 -s MODULARIZE=0 \
	-s ALLOW_MEMORY_GROWTH=1 -s ALLOW_TABLE_GROWTH=1 \
	-s TOTAL_STACK=5MB -s ENVIRONMENT=web,node -s FILESYSTEM=0 \
	-s EXPORTED_FUNCTIONS="[$funcs,'_malloc','_free']" \
	-s EXPORTED_RUNTIME_METHODS="['addFunction','UTF8ToString','stringToUTF8','lengthBytesUTF8','getValue']"
{
	echo '(function () {'
	cat "$out/fluxvm_web.js"
	echo
	echo 'globalThis.FluxVMModule = Module;'
	echo '})();'
} > "$out/fluxvm_web.tmp"
mv "$out/fluxvm_web.tmp" "$out/fluxvm_web.js"
echo "$out/fluxvm_web.js"
