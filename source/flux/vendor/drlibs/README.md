# dr_libs para el audio de los mods

`dr_mp3.h` (v0.7.4), `dr_flac.h` (v0.13.4) y `dr_wav.h` (v0.14.6) son de
[dr_libs](https://github.com/mackron/dr_libs), de David Reid. Se pueden usar como dominio público
o con la licencia MIT-0 (ver `LICENSE`); están sin cambios.

`flux_audio.c` y `flux_audio.h` son de Flux: decodifican un `.mp3`, `.flac` o `.wav` entero a PCM
de 16 bits (mono o estéreo; con más canales se mezclan en dos) para `flux.audio.FluxAudio`.
`drlibs.xml` los compila dentro del juego.
