# hxScript (en los engines de Flux)

[hxScript](https://github.com/MeguminBOT/hxscript) es el intérprete de Haxe de **MeguminBOT** (licencia MIT, en `LICENSE`), el que usan
Infinite Engine y Super Plus Engine. Empezó como un fork de hscript-insanity cuando ese era MIT. Acá está el commit `66f9d822` (versión
2.1.0), con su README en `README-original.md`.

Los cambios están marcados con `Flux:` en el código, y son para nuestros engines: si algo de los `.hxscript` falla acá, el aviso es para
Flux y no para hxScript. Lo une con el juego `flux.scripting.FluxHxScript`.

**Lo que se sacó**: solo está el intérprete. No está la parte que compila los scripts mientras corre el juego (`compile`, `cppia` y `hl`: en
C++ necesita un hxcpp arreglado), ni lo que trae para Flixel, OpenFL, Ceramic, Heaps y Python, ni sus pruebas y ejemplos.

**Lo que cambia**
- `Config.typeResolver`: el juego dice qué clase es cada nombre (los de Psych 0.6, los de V-Slice, los que ya usan los otros lenguajes).
- Los tipos del juego se buscan cuando se usan, y no todos al empezar.
- `Defines` propio: no hace falta su macro de compilación.
- Los errores se escuchan con `Sink` (con `haxe.Log`) y guardan por dónde pasaron (`InterpException`).
- `Interp` tiene ganchos para el juego: `wrapFunction` (una función del script que llama el juego), `inherit` y `fillsArguments`.
- Las clases que se pueden heredar (`FlxSprite`, `MusicBeatState`...) leen y cambian los campos con `flux.scripting.FluxFields`, que en C++
  encuentra también los que Haxe no deja ver con `Reflect`.
- `macro/Scripted`: un constructor con un número con coma por defecto (`zoom = 0.0`, en el Flixel nuevo) queda `Float` (no compilaba).
