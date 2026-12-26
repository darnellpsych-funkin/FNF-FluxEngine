# datos.sh: lo que cambia de un engine a otro
NOMBRE="Flux Engine"
ARCHIVO=FluxEngine
VERSION=$(sed -n "s/.*VERSION:String = '\([^']*\)'.*/\1/p" source/flux/FluxInfo.hx | head -1)
ETIQUETA=v$VERSION
