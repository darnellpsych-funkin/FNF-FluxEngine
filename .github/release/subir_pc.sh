#!/bin/bash
# subir_pc.sh CARPETA ETIQUETA: hace el zip de Windows y lo pone en el release
set -e
. .github/release/datos.sh
D="salida/$ARCHIVO-$VERSION"; mkdir -p salida
cp -r "$1" "$D"; sed "s/@VERSION@/$VERSION/" .github/release/LEEME-PC.txt > "$D/LEEME.txt"
ls -la "$D"; du -sh "$D"
cd salida; Z="$ARCHIVO-$VERSION-windows.zip"
7z a -tzip -mx=7 -bso0 -bsp0 "$Z" "$ARCHIVO-$VERSION"
gh release upload "$2" "$Z" -R "$GITHUB_REPOSITORY" --clobber
gh release view "$2" -R "$GITHUB_REPOSITORY" --json url,isDraft,assets --jq '.url, .isDraft, (.assets[] | [.name, .size] | @tsv)'
