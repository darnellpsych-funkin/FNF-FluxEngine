# QuickJS-ng (en los engines de Flux)

[QuickJS-ng](https://github.com/quickjs-ng/quickjs) es el motor de JavaScript de **Fabrice Bellard**, **Charlie Gordon**, **Ben Noordhuis** y
**Saúl Ibarra Corretgé** (licencia MIT, en `LICENSE`). Acá está la versión **0.18.0** (commit `6ec23107`), sin cambios y solo con lo que
hace falta para correr scripts. Los archivos salen de [extension-javascript](https://github.com/MultiSliceCrew/extension-javascript) de
MultiSlice (BrenoCooler98), de donde viene la idea de tener JavaScript en un engine de FNF.

Lo compila `source/flux/vm/native/fluxvm_quickjs.c` (todo en un solo archivo), y lo une con el juego `fluxvm_js.c`: es nuestro, y no el de
extension-javascript.
