# pocketpy (en los engines de Flux)

[pocketpy](https://github.com/pocketpy/pocketpy) es un Python 3 chico hecho en C por **blueloveTH** y colaboradores (licencia MIT, en
`LICENSE`). Acá está la versión **2.2.1** (`include/` y `src/`). Los archivos salen de
[extension-python](https://github.com/MultiSliceCrew/extension-python) de MultiSlice (BrenoCooler98), de donde viene la idea de tener Python en un
engine de FNF.

Lo compila `source/flux/vm/native/fluxvm_pocketpy.c` (todo en un solo archivo, con `pocketpy.c`, que es nuestro), y lo une con el juego
`fluxvm_py.c`: es nuestro, y no el de extension-python. Se compila con `PK_ENABLE_OS=0`: un script no puede abrir archivos, usar internet
ni correr programas.

Los cambios están marcados con `Flux:` en el código, y son para nuestros engines: si algo de los `.py` falla acá, el aviso es para Flux y
no para pocketpy.

**Para hablar con el juego**
- `callbacks.getglobal`, `setglobal` e `importvalue`: los nombres que no son del script los tiene el juego (`boyfriend`, `global health`,
  `from flixel import FlxSprite`).
- `callbacks.interrupt`: para cortar un `while True` sin fin.
- `py_getattr_nohook` y `py_setattr_nohook`, y una clase que hereda de otra con `py_tphookattributes` también tiene sus ganchos: así un
  script puede heredar de `FlxSprite`.
- `py_closevm`, y hasta 64 máquinas a la vez (`PK_MAX_VMS`): cada script tiene la suya.
- `native_stack_limit`: si una función se llama a sí misma pasando por el juego, da un error antes de quedarse sin pila.

**Lo que cambia para el script**
- `health += 1` en una función, sin `global health`, es un `UnboundLocalError`, como en Python. En pocketpy leía la de afuera y guardaba en
  una local: no fallaba ni hacía nada.
- `None.x = 1` dice qué campo es (`AttributeError`), en vez de "cannot set attribute".
- Una carpeta sin `__init__.py` también se puede importar (`import lib.cosas`).
- El módulo `stdc` (leer y escribir en cualquier parte de la memoria) no se puede importar.
- Hasta 256 variables por función, en vez de 64 (`PK_MAX_CO_VARNAMES`).
