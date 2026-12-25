# ALE-HScript (en los engines de Flux)

[ALE-HScript](https://github.com/ALE-Foundation/ALE-HScript) es el HScript de ALE Psych, de **AlejoGDOfficial** (licencia MIT, según su
`haxelib.json`: el repo no trae un archivo `LICENSE`). Parte de sus macros vienen de [RuleScript](https://github.com/Kriptel/RuleScript), de
Kriptel. Acá está el commit `a2c080ce` (`src/`), con su README en `README-original.md`.

Los cambios están marcados con `Flux:` en el código, y son para nuestros engines: si algo de los `.ale` falla acá, el aviso es para Flux
y no para ALE-HScript. Lo une con el juego `flux.scripting.FluxALEScript`.

**Lo que se sacó**: `bytecode/` (otra forma de correr los scripts, que acá no se usa) y sus pruebas.

**Para que se pueda compilar con el resto**
- Solo se pueden heredar las clases que dice `-D ALE_HS_EXTENDABLE=` (en `Project.xml`), y no se hace una lista con todos los tipos del
  juego: con todas, la compilación tarda mucho más y el juego pesa más.
- Las clases, los archivos y los errores salen por `Config` (`CLASS_RESOLVER`, `MODULE_RESOLVER`, `FILE_READER`, `IMPORT_FAILED`...).

**Arreglos**
- `import paquete.*` busca cada clase cuando se usa, y `import` también trae los `enum`.
- Los constructores de un `enum` del script se pueden usar sin el nombre del `enum` (`Fuego(3)`), también en un `switch`.
- `new Map()` elige el tipo de mapa con la primera clave, y `cast(x, Tipo)` funciona.
- Los métodos se llaman con su objeto (`receiver()`): en C++, `sprite.kill` guardado en una variable perdía a quién pertenece.
- Una función del script que llama el juego (un tween, un timer) avisa el error en vez de cerrar el juego.
- El valor de la última línea se devuelve también si es una llamada o un `if`.
- `Reflect` y `Type` ven los campos de los objetos hechos con clases del script.
- Varios errores del lexer y del parser: `${ }` con llaves adentro, `a ? b : c` en un texto, comentarios al final del archivo...
