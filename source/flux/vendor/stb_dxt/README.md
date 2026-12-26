# stb_dxt

El compresor de DXT1 y DXT5 de [nothings/stb](https://github.com/nothings/stb) (`stb_dxt.h` 1.13, de Fabian "ryg" Giesen y Sean Barrett;
dominio público o MIT, ver `LICENSE`), sin cambios. Lo usa `../texture2ddecoder/flux_dxt.cpp` para pasar a DXT, mientras carga el juego,
las texturas que la tarjeta de video no lee (las `.astc` de los teléfonos en una PC).
