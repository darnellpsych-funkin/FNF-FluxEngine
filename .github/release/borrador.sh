#!/bin/bash
# borrador.sh: hace el release en borrador de esta versión, si todavía no está
set -e
. .github/release/datos.sh
[ -n "$VERSION" ] || { echo "No encontré la versión"; exit 1; }
estado=$(gh release view "$ETIQUETA" -R "$GITHUB_REPOSITORY" --json isDraft --jq .isDraft 2>/dev/null || true)
if [ "$estado" = "false" ]; then echo "::error::El release $ETIQUETA ya está publicado: sube la versión en source/flux/FluxInfo.hx"; exit 1; fi
if [ -z "$estado" ]; then
  gh release create "$ETIQUETA" -R "$GITHUB_REPOSITORY" --draft --target "$GITHUB_SHA" --title "$NOMBRE $VERSION" --notes-file .github/release/notas.md
else
  gh release edit "$ETIQUETA" -R "$GITHUB_REPOSITORY" --draft --target "$GITHUB_SHA" --title "$NOMBRE $VERSION" --notes-file .github/release/notas.md
fi
echo "etiqueta=$ETIQUETA" >> "$GITHUB_OUTPUT"
