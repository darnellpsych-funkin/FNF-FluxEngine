# SKEngine

Antes se llamaba **Flux Engine**. Es el mismo engine: los mods, los `.flux` y los demás formatos siguen igual, y las opciones y los puntajes que tenías se copian solos la primera vez. Por dentro, su código sigue en `source/flux/`, y los cambios a los archivos de Psych están marcados con `// Flux Engine:`, el nombre de antes.

Fork de **Psych Engine 1.0.4** con más lenguajes de scripting, compatibilidad con mods de **V-Slice**, **LuaSlice**, **Codename Engine** y **Dave Engine**, **multi-keys** (4 a 17 teclas, y hasta 1000 con botplay), **modcharts** (FunkinModchart y los de Modcharting Tools con SKModChart), **3D** (FoxLite) y charts de **osu!mania, StepMania, Quaver y Codename** (Moonchart).

**F11** pone o saca la pantalla completa en cualquier menú o canción, y el juego la recuerda para la próxima vez. También se puede con **Alt+Enter** o en **Opciones > SK Options > Pantalla** (en algunas laptops F11 solo funciona con Fn).

Los mods de Lua hechos para **Psych 0.6** que usan los nombres viejos, como `getPropertyFromClass('ClientPrefs', 'globalAntialiasing')` o `'PlayState'` sin el paquete, también funcionan: SKEngine busca la clase en los paquetes de Psych 1.0 (`backend.ClientPrefs`, `states.PlayState`...) y las opciones en `ClientPrefs.data`.

## Scripting de SKEngine

| Lenguaje | Extensión | Librería |
|---|---|---|
| Lua | `.lua` | linc_luajit (Psych) |
| HScript | `.hx`, `.hscript` | hscript-iris (Psych). `.hscript` es lo mismo que `.hx` (como en otros engines) |
| NXScript | `.nx`, `.nxs` | [nxscript 0.5.8](https://github.com/senioritaelizabeth/NxScript) |
| RuleScript | `.rhx` | [rulescript 0.2.0](https://github.com/Kriptel/RuleScript) + hscript 2.6.0 |
| hscript-plus | `.hsp` | [hscript-plus](https://github.com/DleanJeans/hscript-plus) (incluido en `source/flux/vendor/hsplus`) |
| HScript expandido | `.hxs` | [hscript-improved](https://github.com/CodenameCrew/hscript-improved) de Codename Engine (incluido en `source/flux/vendor/hsimproved`) |
| Luau | `.luau` | [Luau](https://github.com/luau-lang/luau), el Lua de Roblox (incluido en `source/flux/vendor/luau`, se compila con el juego) |
| Luau clásico | `.luauc` | Los `.lua` de Psych (`getProperty`, `makeLuaSprite`...) corriendo en Luau |
| LuaJ | `.luaj` | [LuaJ](https://github.com/darnellpsych-funkin/luaj), el addon de Lua de SKEngine (incluido en `source/flux/vendor/luaj`, se compila con el juego): los `.lua` de Psych con sintaxis más corta, esperas y los objetos del juego directo |
| LuaJ X | `.luajx`, `.luajxx` | LuaJ expandido: `class`, `switch`, `try`/`catch`... `.luajxx` además trae los modcharts y los charts listos |
| SScript | `.ss` | [SScript 24.0.0](https://github.com/ThomasDarkson/SScript) (incluido en `source/flux/vendor/sscript`, se compila con el juego) |
| FluxScript | `.flux` | [FluxScript](https://github.com/darnellpsych-funkin/FluxScript), el addon de HScript de SKEngine (incluido en `source/flux/vendor/fluxscript`) |
| FluxScript X | `.fluxx` | FluxScript expandido: clases en el script (también de `FlxSprite`), propiedades, `is`, `cast`... lo de RuleScript y SScript |
| TScript | `.tscript` | [TScript](https://github.com/TGlas/tscript) de Tobias Glasmachers, hecho de cero en Haxe para SKEngine (`source/flux/langs/tscript`) |
| TScript clásico | `.tss` | El TScript tipo C de Kevery (2004, [tscripta.sourceforge.net](http://tscripta.sourceforge.net)), hecho de cero en Haxe para SKEngine (`source/flux/langs/tsclassic`) |
| FScript | `.fss` | [FScript](https://github.com/FScriptLang/FScript) de Magnus Opera, el lenguaje tipo F#/ML, hecho de cero en Haxe para SKEngine (`source/flux/langs/fscript`) |
| EScript | `.escript` | [EScript](https://github.com/EScript/EScript) de Claudius Jähn, hecho de cero en Haxe para SKEngine (`source/flux/langs/escript`) |
| MScript | `.mscript` | [mscript](https://github.com/chrisrink10/mscript) de Chris Rink, completado y hecho de cero en Haxe para SKEngine (`source/flux/langs/mscript`) |
| GDScript | `.gd` | El lenguaje de [Godot Engine](https://godotengine.org), hecho de cero en Haxe para SKEngine (`source/flux/langs/gdscript`), con sus señales, `await` y nodos hechos con los de Flixel |
| ALE-HScript | `.ale` | [ALE-HScript](https://github.com/ALE-Foundation/ALE-HScript) de AlejoGDOfficial, el HScript de ALE Psych (incluido en `source/flux/vendor/alehscript`) |
| hxScript | `.hxscript` | [hxScript](https://github.com/MeguminBOT/hxscript) de MeguminBOT, el de Infinite Engine y Super Plus Engine (incluido en `source/flux/vendor/hxscript`) |
| JavaScript | `.js` | JavaScript de verdad, con [QuickJS-ng](https://github.com/quickjs-ng/quickjs) (incluido en `source/flux/vendor/quickjs`, se compila con el juego) |
| Python | `.py` | Python 3, con [pocketpy](https://github.com/pocketpy/pocketpy) (incluido en `source/flux/vendor/pocketpy`, se compila con el juego) |
| Visual Script | `.vscript` | Nodos que se conectan en un editor dentro del juego, basado en [VisualScriptEngine](https://github.com/kovacsv/VisualScriptEngine) de Viktor Kovacs y hecho de cero en Haxe (`source/flux/visualscript`) |
| ZS Script | `.zs` | El transpilador de ZS a Lua de [ZS Engine](https://github.com/SuperHero2010/FNF-ZSEngine) (incluido en `source/flux/vendor/zsscript`): se corre como un `.lua` |
| Globales | `.hxsg`, `.luaug`, `.luajg`, `.luajgx`, `.ssg`, `.fluxg`, `.fluxgx`, `.tscriptg`, `.tssg`, `.fssg`, `.escriptg`, `.mscriptg`, `.gdg`, `.aleg`, `.hxscriptg`, `.jsg`, `.pyg`, `.vscriptg`... y `.luag` | Los mismos lenguajes, pero corren en todo el juego (ver abajo) |

También puedes inventar tu propio tipo de script, con tu extensión y tus palabras: ver [Custom scripts](#custom-scripts-custom_scripts).

Los scripts nuevos se cargan en los mismos lugares que los `.hx`: `scripts/`, `data/<canción>/`, `stages/`, `characters/`, `custom_notetypes/` y `custom_events/`. Reciben los mismos callbacks (`onCreate`, `onCreatePost`, `onUpdate`, `onBeatHit`, `goodNoteHit`, ...) y las mismas variables (`game`, `FlxG`, `FlxSprite`, `FlxTween`, `PlayState`, `setVar`, `debugPrint`, `Function_Stop`, ...). Corren después de HScript y respetan `Function_StopHScript` / `Function_StopAll`. Para cambiar valores del juego usa `game.` (`game.health`, `game.combo`...).

Si falla una función que el juego llama solo (el `onComplete` de un `FlxTween`, un `FlxTimer`, una señal...), el error se avisa en pantalla con el archivo y la línea, y el juego sigue: también en los `.hx` y en los `.hxc` de V-Slice (en Psych, ahí se cierra). Los lenguajes propios de SKEngine (TScript, TScript clásico, FScript, EScript, MScript y GDScript) y los `.ale`, `.hxscript`, `.js` y `.py` reciben además el número en `onStepHit(step)`, `onBeatHit(beat)` y `onSectionHit(sección)`.

En los `.hx`, `contador++` y `contador--` cambian la variable: con el HScript de Psych 1.0.4 quedaba igual, y un `while (i < 5) i++;` no terminaba nunca. Y un shader puede tener acentos o ñ (en el juego compilado no andaba, aunque estuvieran en un comentario).

- **NXScript**: sus diccionarios `{...}` y funciones se convierten a `null` al pasarlos a Haxe; usa `toHaxe(valor)` para pasarlos (ej. `FlxTween.tween(spr, toHaxe({"alpha": 0}), 1)`). Las funciones del preset (`setVar`, `debugPrint`...) ya lo hacen solas.
- **RuleScript**: los campos del PlayState (`boyfriend`, `camGame`, `add(...)`...) se pueden leer directo. Soporta `import ... as`, `using`, propiedades, interpolación `'${x}'`, `??=` y clases en script.
- **hscript-plus**: agrega clases con herencia (`class Jefe extends Enemigo`). Es una versión vieja de hscript (2017): no tiene `() -> {}`, `?.` ni `??`. Dentro de una clase usa `campo = campo + 1` en vez de `+=`. SKEngine corrige dos bugs del original: evaluaba dos veces el lado derecho de `a = b`, y llamaba dos veces a las funciones que no devuelven nada.
- **HScript expandido (`.hxs`)**: el más completo, ver la sección de abajo.
- **Luau (`.luau`)**: Lua con los objetos del juego directo (`game.boyfriend.alpha = 0.5`), ver la sección de abajo.
- **Luau clásico (`.luauc`)**: un `.lua` de Psych que corre en Luau, ver la sección de Luau.
- **LuaJ (`.luaj`, `.luajx`, `.luajxx`)**: nuestro propio Lua. Un `.lua` de Psych funciona igual con la extensión `.luaj`, y tiene mucho más. Ver la sección de abajo.
- **SScript (`.ss`)**: HScript que corre en su propia máquina virtual de C++ (rápido), ver la sección de abajo.
- **FluxScript (`.flux`)**: nuestro propio lenguaje, el HScript de Psych con cosas extra, ver la sección de abajo.
- **FluxScript X (`.fluxx`)**: FluxScript expandido, con clases y lo de RuleScript y SScript, ver la sección de abajo.
- **TScript (`.tscript`)**: el lenguaje para aprender a programar de Tobias Glasmachers, ver la sección de abajo.
- **TScript clásico (`.tss`)**: el otro TScript, el de Kevery, que se parece a C. Ver la sección de abajo.
- **FScript (`.fss`)**: el lenguaje tipo F# de Magnus Opera (`let`, `match`, listas, records, uniones, `|>`). Ver la sección de abajo.
- **EScript (`.escript`)**: el lenguaje de Claudius Jähn, donde todo es un objeto (tipos con `new Type`, `fn(){}`, `yield`, atributos `@(private)`...). Ver la sección de abajo.
- **MScript (`.mscript`)**: el lenguaje de Chris Rink parecido a Go, JavaScript y Python, con variables `@` que se guardan entre partidas. Ver la sección de abajo.
- **GDScript (`.gd`)**: el lenguaje de Godot, con `_ready()`, `_process(delta)`, señales, `await`, tweens y nodos (`Sprite2D`, `Label`, `Timer`...). Ver la sección de abajo.
- **ALE-HScript (`.ale`)**: el HScript de ALE Psych, con clases que heredan de las del juego y variables `public` entre scripts. Ver la sección de abajo.
- **hxScript (`.hxscript`)**: el que más se parece a Haxe: clases, `enum`, `abstract`, `switch` con patrones, `using`... Ver la sección de abajo.
- **JavaScript (`.js`)**: con clases, `async`/`await`, `import`/`export` y todo lo demás del lenguaje. Ver la sección de abajo.
- **Python (`.py`)**: Python 3, con clases que heredan de `FlxSprite`, `yield` para esperar y `import`. Ver la sección de abajo.
- **Visual Script (`.vscript`)**: sin escribir código, conectando nodos en el editor (menú de editores > Visual Script Editor). Ver la sección de abajo.
- **ZS Script (`.zs`)**: el lenguaje "natural" de ZS Engine, que se pasa a Lua. Ver la sección de abajo.

### HScript expandido (`.hxs`)

Usa el hscript-improved de Codename Engine y trae mucho más listo para usar:

- **Lenguaje**: clases propias (`class Enemigo { ... }`), herencia entre ellas con `super`, `static`, propiedades `(get, set)`, `is` (también con herencia), `enum` con argumentos y `switch` sobre ellos, `import` y `import ... as`, `using StringTools;`, `final`, regex `~/.../`, `?.`, `??`, `'${interpolación}'` y `for (k => v in mapa)`.
- **Los campos del estado se usan directo**: `boyfriend`, `health`, `camHUD`, `add(...)`... (igual que `game.boyfriend`).
- **`static var`** se comparten entre todos los `.hxs` y duran toda la sesión (sirven para contar partidas, guardar cosas entre canciones, etc.).
- **`import` que no existe**: no corta el script; avisa en amarillo y la variable queda en `null`. Algunos nombres de Codename y de V-Slice se cambian solos por los de Psych (`funkin.game.PlayState`, `funkin.backend.assets.Paths`, `funkin.Conductor`...).
- **Clases sin `import`**: casi todo Flixel (`FlxSprite`, `FlxText`, `FlxGroup`, `FlxSpriteGroup`, `FlxBackdrop`, `FlxTrail`, `FlxBar`, `FlxPoint`, `FlxRect`, `FlxSound`, `FlxGradient`, `FlxAxes`, `FlxTweenType`...), OpenFL (`BitmapData`, `BlurFilter`, `GlowFilter`, `ColorMatrixFilter`, `Matrix`, `BlendMode`...), Haxe (`Json`, `Reflect`, `Lambda`, `Date`, `DateTools`, `EReg`, `Timer`) y Psych (`Paths`, `Conductor`, `ClientPrefs`, `CoolUtil`, `Character`, `Note`, `StrumNote`, `HealthIcon`, `Bar`, `BGSprite`, `Song`, `WeekData`, `Highscore`, `Mods`, los menús, `PauseSubState`, `GameOverSubstate`...).

Funciones extra:

| Función | Qué hace |
|---|---|
| `getProperty('boyfriend.scale.x')` / `setProperty('dad.visible', false)` | Como en Lua (también `notes.members[0].alpha` y las variables de `setVar`) |
| `getPropertyFromClass('backend.ClientPrefs', 'data.downScroll')` / `setPropertyFromClass(...)` | Igual, en una clase |
| `makeSprite(x, y, 'imagen')` / `makeAnimatedSprite(x, y, 'atlas')` / `makeText(x, y, ancho, 'texto', 24)` | Crea sprites y texto (para agregarlos usa `add`) |
| `addAnim(sprite, 'idle', 'prefijo', 24, true)` / `playAnim(sprite, 'idle', true)` | Animaciones (`addAnim(..., '0,1,2')` usa índices) |
| `screenCenter(objeto, 'xy')` | Centra en pantalla (`'x'`, `'y'` o `'xy'`) |
| `tween(objeto, {alpha: 0}, 1, 'quadOut', fin)` / `tweenColor(objeto, 1, desde, hasta)` / `cancelTweens(objeto)` | Tweens con el nombre del ease como en Lua |
| `timer(1.5, function(t) {...}, 3)` / `wait(1, function() {...})` | Timers |
| `playSound('nombre', 0.7)` / `playMusic('nombre')` / `precacheImage(...)`, `precacheSound(...)`, `precacheMusic(...)` | Sonido |
| `getCamera('hud')` / `cameraShake('game', 0.01, 0.2)` / `cameraFlash('hud', color, 0.5)` / `cameraFade(...)` | Cámaras (`'game'`, `'hud'` u `'other'`) |
| `color('#FF0000')` / `lerp(a, b, t)` / `clamp(v, min, max)` / `randomInt(0, 10)` / `randomFloat(0, 1)` / `randomBool(50)` | Números y colores |
| `fileExists('data/x.json')` / `readFile('data/x.txt')` / `parseJson(texto)` / `toJson(valor, true)` | Archivos del mod y JSON |
| `callOnScripts('func', [args])` / `callOnLuas(...)` / `setOnScripts('var', valor)` / `triggerEvent('Hey!', 'bf', '0.6')` | Otros scripts y eventos (en las canciones) |
| `importScript('scripts/utilidades')` | Corre otro `.hxs` dentro de este (comparten variables y funciones) |
| `switchState('MainMenuState')` / `resetState()` / `openCustomSubstate('nombre', true)` | Cambiar de menú (también menús hechos con script, ver abajo) |
| `mouseX()`, `mouseY()`, `mouseClicked()`, `mousePressed()`, `mouseReleased()`, `mouseOverlaps(sprite)` | Mouse |

Desde Lua: `runHScriptImproved(código, ?función, ?argumentos)` y `runFluxFunction('hxs', función, argumentos)`.

### Luau (`.luau`)

[Luau](https://luau.org) es el Lua de Roblox. Va compilado dentro del juego (no necesita haxelib) y el código Lua corre en su propia máquina virtual de C++. A diferencia de los `.lua` de Psych, los objetos del juego **se usan directo**, sin `getProperty`/`setProperty`:

```lua
game.boyfriend.alpha = 0.5               -- leer y cambiar campos
local spr = FlxSprite.new(100, 100)      -- crear objetos (o FlxSprite(100, 100))
spr:makeGraphic(50, 50, 0xFFFF0000)      -- métodos con ':' (también anda con '.')
game:add(spr)
spr.cameras = {game.camHUD}              -- las tablas se convierten solas (lista o {x = 1})
for i, strum in game.opponentStrums.members do strum.alpha = 0.5 end
texto.text = `Puntos: {game.songScore}`  -- interpolación de Luau
```

- **Mismo preset que los `.hxs`**: `game`, `FlxG`, `Paths`, `Conductor`, casi todo Flixel/OpenFL/Psych y las funciones (`makeText`, `tween`, `playSound`, `getVar`/`setVar`, `debugPrint`, `color`, `switchState`...). Mismos callbacks y lugares que los demás scripts, también menús (`states/<Menú>.luau`) y globales (`scripts/global/*.luau`).
- **Listas y mapas de Haxe**: `#lista`, `lista[1]` (**empiezan en 1**, como en Lua), `lista:push(x)`, `mapa.clave` / `mapa:exists('clave')`, y `for k, v in objeto do` en listas, mapas, grupos y objetos. `toTable(lista)` las copia a una tabla normal de Luau (para `table.insert`, `ipairs`...).
- **Funciones de Luau en Haxe**: se pueden pasar como callbacks (`FlxTimer.new():start(1, function(t) ... end)`, `{onComplete = function() ... end}` en los tweens, señales...).
- **Como en Roblox**: `task.wait(seg)`, `task.spawn`, `task.delay`, `task.defer`, `task.cancel`, `wait(seg)`, `print`, `warn` y `typeof`. `task.wait` funciona en cualquier función del script: pausa solo esa función y sigue sola (se mueve con `onUpdate`, así que en pausa también se pausa).
- **Extras**: `require('utilidades')` carga `utilidades.luau` (primero al lado del script, después en el mod), `import('flixel.addons.display.FlxBackdrop')` trae cualquier clase, `loadstring(código)` e `importScript('scripts/otro')`.
- **Tipos de Roblox**: `Color3`, `BrickColor`, `Vector2`, `Vector3`, `UDim`, `UDim2`, `CFrame`, `Rect`, `Ray`, `NumberRange`, `NumberSequence`, `ColorSequence`, `DateTime` y `Enum` (`Enum.EasingStyle`, `Enum.EasingDirection`), como en Roblox. Un `Color3` o un `BrickColor` sirve directo como color (`spr.color = Color3.fromRGB(255, 0, 0)`), un `Vector2` llega a Haxe como `{x, y}` y un `Vector3` como `{x, y, z}`. También `require('@roblox')` y `typeof(v) == 'Vector3'`. Vienen de luau-roblox (ver `source/flux/vendor/luau-roblox`).
- Los números enteros llegan a Haxe como `Int` (`0xFFFF0000` sirve como color). Los errores muestran el archivo y la línea; el script sigue funcionando.

Desde Lua: `runLuau(código, ?función, ?argumentos)` y `runFluxFunction('luau', función, argumentos)`.

#### Luau clásico (`.luauc`)

Un `.luauc` es un script de Lua de Psych (con `getProperty`, `makeLuaSprite`, `doTweenX`, `onCreate`, `onBeatHit`...) que corre en Luau en vez de LuaJIT. Tiene las mismas funciones y callbacks que un `.lua` y se carga en los mismos lugares (`scripts/`, `data/<canción>/`, `stages/`, `characters/`, `custom_notetypes/`, `custom_events/` y `addLuaScript('scripts/x.luauc')`). Para pasar un `.lua` a Luau alcanza con cambiarle la extensión; además tiene lo de Luau:

```lua
function onCreate()
	makeLuaSprite('fondo', nil, 0, 0)
	makeGraphic('fondo', 1280, 720, Color3.fromRGB(20, 20, 40):ToHex())
	addLuaSprite('fondo')
	task.spawn(function()
		task.wait(2)                       -- espera sin timers
		doTweenAlpha('chau', 'fondo', 0, 1, 'quadOut')
	end)
end

function onBeatHit()
	if curBeat % 4 ~= 0 then return end   -- continue, +=, if-expresiones, tipos...
	setProperty('camGame.zoom', getProperty('camGame.zoom') + 0.015)
end
```

- Las listas y objetos que devuelven las funciones de Psych llegan como tablas, igual que en LuaJIT; los objetos de Haxe (`getProperty('boyfriend')`) se pueden usar directo.
- `bit` (`bit.band`, `bit.tohex`...) y `unpack` funcionan como en LuaJIT. Luau no tiene `io` ni `os.execute`.
- Los errores salen como en el Lua de Psych: con `luaDebugMode = true` aparecen en pantalla ("ERROR (onUpdate): ..."), y si el script no carga sale la ventana de error.
- También tiene `require`, `import` y los tipos de Roblox de los `.luau`.

Ejemplo: [`ejemplo.luauc`](docs/flux-examples/ejemplo.luauc).

Ejemplos: [`ejemplo.luau`](docs/flux-examples/ejemplo.luau) (usa [`utilidades.luau`](docs/flux-examples/utilidades.luau)) y [`states/MainMenuState.luau`](docs/flux-examples/states/MainMenuState.luau).

### LuaJ (`.luaj`)

LuaJ es el Lua de SKEngine: Lua 5.5 con una sintaxis más corta, las funciones de Lua de Psych y los objetos del juego directo. Para pasar un `.lua` a LuaJ alcanza con cambiarle la extensión. Se carga en los mismos lugares que un `.lua` (`scripts/`, `data/<canción>/`, `stages/`, `characters/`, `custom_notetypes/`, `custom_events/` y `addLuaScript('scripts/x.luaj')`), y también en los menús.

```lua
function onCreate()
	makeLuaSprite('luz', '', 0, 0)
	makeGraphic('luz', screenWidth, screenHeight, 'FFFFFF')
	setObjectCamera('luz', 'hud')
	addLuaSprite('luz', true)
	luz.alpha = 0                              -- lo que tiene nombre se usa directo
end

function onSongStart()
	hastaBeat(16)                              -- espera sin timers
	FlxTween.tween(bf, {alpha: 0.5}, 1, {onComplete: t -> bf.alpha = 1})
	esperar(2)
	camGame.zoom += 0.1
end

function onBeatHit()
	if curBeat % 4 != 0 then return end
	debugPrint(`Beat {curBeat}, vida {health * 50, 0}%`)
end
```

| Extensión | Qué es |
|---|---|
| `.luaj` | LuaJ normal |
| `.luajx` | Expandido: `class` (también `extends FlxSprite`), `switch`, `try`/`catch`/`finally` |
| `.luajxx` | Expandido, con los modcharts y los charts listos para usar |
| `.luajg`, `.luajgx` | Globales (en `scripts/`): corren en todos los menús y canciones |

- **Sintaxis**: `+=`, `++`, `!=`, `!`, `&&`, `||`, `continue`, `` `textos con {variables}` ``, `x -> x * 2`, valores por defecto, `a ? b : c`, `a ?? b`, `a?.b`, `for i in 0...4`, `new`, `import`... y los nombres pueden tener ñ y acentos.
- **Esperas** en cualquier función: `esperar(segundos)`, `esperarBeat(n)`, `hastaBeat(n)`, `esperarEvento('onSongStart')`, `cada(segundos, función)`, `despues(segundos, función)` y `task.wait` como en Luau.
- **Los campos del juego** se usan directo (`health`, `bf`, `camHUD`), igual que los objetos por su nombre, las clases (`FlxSprite`, `FlxColor`...) y todo lo que tienen los `.flux` y los `.hxs` (`makeSprite`, `make3DScene`...). Una variable del script que se llama como un campo del juego no lo cambia: para eso se usa `game.` (`game.health = 2`).
- **`require('utiles')`** carga `.luajx`, `.luaj`, `.lua`, `.luau`, `.luauc`, `.tss` y los demás lenguajes de SKEngine.
- **Los errores** salen en rojo en la pantalla, una vez cada uno, en español y con la línea: `la función 'setPropery' no existe (¿quisiste decir 'setProperty'?)`. Un bucle que no termina se corta a los 10 segundos en vez de colgar el juego.

En un `.luajxx` los modcharts se escriben sueltos, sin `onCreatePost`:

```lua
ease {8, 4, 'quadOut', 1, 'drunk'}                       -- en el beat 8, "drunk" llega a 1 en 4 beats
ease {16, 2, 'expoOut', 1, 'reverse', player = 1}        -- solo las flechas del jugador
func {40, () -> cameraFlash('game', 'FFFFFF', 0.5)}
reset {48, 4, 'quadOut'}                                 -- todo vuelve a la normalidad
for _, nota in chart().notes do ... end                  -- las notas de la canción, o de un .sm, .osu...
```

Todo el lenguaje está explicado en [el README de LuaJ](https://github.com/darnellpsych-funkin/luaj#readme). Desde Lua: `runLuaJ(código, ?función, ?argumentos)` y `runLuaJX`.

Ejemplos: [`cancion.luaj`](docs/flux-examples/cancion.luaj), [`clases.luajx`](docs/flux-examples/clases.luajx), [`modchart.luajxx`](docs/flux-examples/modchart.luajxx), [`scripts/reloj.luajg`](docs/flux-examples/scripts/reloj.luajg) y [`states/MainMenuState.luaj`](docs/flux-examples/states/MainMenuState.luaj).

### SScript (`.ss`)

[SScript](https://github.com/ThomasDarkson/SScript) 24 es un fork de HScript. Corre los scripts en su propia máquina virtual de C++ (SSVM), así que es rápido. Se escribe como un `.hx` de Psych:

- **Mismo preset que los `.hxs`**: `game`, `FlxG`, `Paths`, casi todo Flixel/OpenFL/Psych y las funciones (`makeText`, `tween`, `timer`, `playSound`, `getVar`/`setVar`, `debugPrint`, `switchState`...). Los campos del estado se usan directo (`boyfriend`, `camHUD`, `add(...)`).
- **Lenguaje**: `import`, funciones con tipos (`function f(x:Int):Int`), `?.`, `??`, `'${interpolación}'`, `switch`, `try/catch`, mapas (`['a' => 1]`) y `for (k => v in mapa)`.
- Si el script usa un nombre que todavía no existe cuando se carga (por ejemplo una variable que otro script pone después), SScript usa su intérprete en vez de la máquina virtual. Funciona igual, pero más lento.
- SKEngine corrige tres fallas del SScript original:
  - `null` y las variables que valen `null` daban error en el intérprete.
  - Una función sin argumentos no servía de callback (`onComplete: function() ...`).
  - Un error dentro de un tween o un timer cerraba el juego. Ahora sale como un error del script, y el juego sigue.
- También sirve para menús (`states/<Menú>.ss`) y como script global (`.ssg`).

Desde Lua: `runSScript(código, ?función, ?argumentos)` y `runFluxFunction('sscript', función, argumentos)`.

Ejemplo: [`ejemplo.ss`](docs/flux-examples/ejemplo.ss).

### FluxScript (`.flux`)

[FluxScript](https://github.com/darnellpsych-funkin/FluxScript) es nuestro addon de HScript: el mismo HScript de Psych (un `.hx` funciona igual) con cosas extra.

- **Clases sin `import`**: `new FlxBackdrop(...)`, `new HealthIcon('bf')`... Un `import` de algo que no existe avisa en amarillo y no corta el script.
- **Los campos del juego directo, también para cambiarlos**: `health = 2`, `songScore += 100`, `boyfriend.visible = false`. Para los que Psych ya da como variables (`curBeat`, `combo`, `misses`...) usa `game.` (`game.combo = 0`).
- **Textos con variables**: `'Beat $curBeat - vida ${health * 50}%'` (con comillas simples).
- **Varias funciones para el mismo evento**: `on('beatHit', función)` y `off('beatHit')`. También se llama la función `onBeatHit` del script si existe.
- **`shared`**: datos que comparten todos los `.flux` y duran toda la partida (`shared.canciones = 3`).
- **`wait(segundos, función)`, `every(segundos, función)`** (se repite hasta que la función devuelva `false`) y `color('#FF0066')`.
- **`task.wait(segundos)` como en Luau**: dentro de una función espera ahí mismo, sin timers (también dentro de `if`, `switch`, `while` y `for`). Y `task.spawn`, `task.delay`, `task.defer` y `task.cancel`. Las esperas se pausan con el juego; en los scripts globales siguen aunque cambie el menú o la canción.
- **`require('modules/algo')`**: carga otro `.flux` una sola vez y devuelve sus funciones (o lo que devuelva con `return`). También `importScript`, `loadstring`, `print`, `warn`, `typeof`, `tonumber`, `pcall`, `xpcall`, `error`, `assert`, `math` (`clamp`, `round`, `lerp`, `random`...), `os` y `tick()`.
- **La API de Lua de Psych completa**, con los mismos nombres y argumentos: `makeLuaSprite`, `setProperty`, `doTweenX`, `runTimer`, `playSound`, shaders (`setSpriteShader`, `setShaderFloat`...), datos guardados (`initSaveData`...), archivos, grupos, mando, `startVideo`, `startDialogue`, `addLuaScript`, `callOnScripts`... Donde va un tag también se puede pasar el objeto, y `onTweenCompleted`/`onTimerCompleted` llegan al script que los creó. Los tags son los mismos que usan los `.lua`.
- **Todo el preset de los `.hxs`** (`makeText`, `tween`, `timer`, `switchState`, `importScript`...), también en los módulos de `require`.
- **Las palancas y los gatillos del control**: `getStick()` (da `{x, y}`), `getStickStrength()`, `getStickAngle()` y `getTrigger('right')`, como en Lua y con la zona muerta de **SK Options > Control** (ver [Palancas del control](#palancas-del-control)).
- Arregla dos cosas del HScript de Psych: `i++` sobre una variable local no la cambiaba (un `while` con `i++` no terminaba nunca), y un error atrapado con `pcall` le rompía las variables a la función.
- También sirve para menús (`states/<Menú>.flux`) y como script global (`.fluxg`). `#if FLUXSCRIPT` y `#if FLUX_ENGINE` funcionan.

Desde Lua: `runFluxScript(código, ?función, ?argumentos)` y `runFluxFunction('fluxscript', función, argumentos)`.

La lista completa está en el [README de FluxScript](https://github.com/darnellpsych-funkin/FluxScript) (SKEngine trae la versión 1.3). Ejemplos: [`ejemplo.flux`](docs/flux-examples/ejemplo.flux), [`estilo-lua.flux`](docs/flux-examples/estilo-lua.flux), [`estilo-luau.flux`](docs/flux-examples/estilo-luau.flux) (con el módulo [`modules/cuenta.flux`](docs/flux-examples/modules/cuenta.flux)), [`palancas.flux`](docs/flux-examples/palancas.flux), [`states/MainMenuState.flux`](docs/flux-examples/states/MainMenuState.flux) y [`scripts/global/contador.flux`](docs/flux-examples/scripts/global/contador.flux).

### FluxScript X (`.fluxx` y `.fluxgx`)

FluxScript X es FluxScript expandido: todo lo de los `.flux` y además lo de RuleScript y SScript. Va en los mismos lugares que un `.flux` (canciones, escenarios, personajes, eventos, `states/`...), y `.fluxgx` es su versión global (en `mods/TuMod/scripts/`, o un `.fluxx` en `mods/TuMod/scripts/global/`).

- **Clases en el script**: `class Estrella extends FlxSprite { ... }`, con variables, `static`, propiedades `var vida(default, set)`, `super(...)`, `super.update(elapsed)`, `override`, `abstract class` y herencia entre clases del script. Con `FlxSprite`, `FlxText`, `FlxSpriteGroup`, `FlxGroup`, `FlxObject`, `FlxBasic` y `FlxSubState`, `new` da el objeto real (se puede `add`) y el juego llama al `update`, `draw`, `destroy`, `kill` y `revive` del script (y a `create` y `close` en un substate).
- **Clases de otros archivos**: `import enemigos.Jefe;` carga la clase de `enemigos/Jefe.fluxx`, y `require('enemigos/Jefe')` también.
- `valor is Tipo`, `cast(valor, Tipo)`, valores por defecto (`function f(a, b = 2)`), `...resto` y `f(...lista)`, `for (clave => valor in mapa)`, propiedades fuera de las clases, `import ... in`, `import Reflect.getProperty;` y el paquete completo sin `import` (`flixel.util.FlxColor.RED`).
- Los tipos se revisan como en SScript: `var n:Int = 1.5;` es un error.

Desde Lua: `runFluxScriptX(código, ?función, ?argumentos)` y `runFluxFunction('fluxscriptx', función, argumentos)`.

Ejemplos: [`clases.fluxx`](docs/flux-examples/clases.fluxx) (con la clase de [`modules/Marcador.fluxx`](docs/flux-examples/modules/Marcador.fluxx)) y el global [`scripts/tiempo.fluxgx`](docs/flux-examples/scripts/tiempo.fluxgx).

### TScript (`.tscript`)

[TScript](https://github.com/TGlas/tscript) es el lenguaje de Tobias Glasmachers para aprender a programar. SKEngine lo trae hecho de cero en Haxe (`source/flux/langs/tscript`), siguiendo su documentación:

- **Variables y funciones**: `var a = 1;`, `function f(a, b = 2) { ... }`, argumentos con nombre `f(1, b = 5)`, funciones anónimas con clausura `function [x] (y) { return x + y; }` (adentro, `this` es la función misma).
- **Clases**: `class Jefe : Enemigo { ... }`, con `public:`/`protected:`/`private:`, `static`, `constructor(x) : super(x) { ... }`, `super.metodo()` y `Clase(...)` para crear un objeto.
- **Namespaces**: `namespace N { ... }`, `use namespace N;`, `from N use a as b;`.
- **Control**: `if x then ... else ...`, `for var i in 0:10 do ...` (los Range `0:10` no incluyen el 10), `while ... do`, `do ... while ...;`, `try ... catch var e do ...` y `throw`.
- **Tipos**: Integer (de 32 bits), Real, String, Array, Dictionary `{a: 1}`, Range, Function, Type, y sus métodos (`size`, `push`, `split`, `keys`, `sort`...). `//` es la división entera y `^` la potencia. `and`/`or`/`not` sirven para Boolean y para los bits de un Integer.
- **La biblioteca**: `print`, `assert`, `error`, `deepcopy`, `time`, `math` (`math.sqrt`, `math.random`...), `save`/`load` (se guardan en el archivo de SKEngine) y `setEventHandler`.

Para el juego:
- **Objetos de Haxe**: se usan con `.` (`game.boyfriend.x = 100;`), y las clases de Haxe se llaman como funciones (`FlxSprite(10, 20)`). Los campos del estado también se usan directo (`health += 0.1;`).
- **Callbacks**: las funciones de siempre (`onCreate`, `onUpdate(elapsed)`, `goodNoteHit(note)`...). Si una función tiene menos parámetros de los que manda el juego, los de más se ignoran.
- **`setEventHandler`**: también sirve: `setEventHandler("beatHit", función)` es como `onBeatHit`, y `"timer"` corre en cada frame.
- **Al pasar valores a Haxe**: los diccionarios y las funciones se convierten solos, por ejemplo en `FlxTween.tween(sprite, {alpha: 0}, 1, {onComplete: function(t) { ... }})`.
- **Lo que no se puede en el juego**: `wait(ms)` lo trabaría, así que avisa y no espera. `prompt`/`confirm` no preguntan, y no están los gráficos de tortuga ni el canvas.

Desde Lua: `runTScript(código, ?función, ?argumentos)`. Ejemplo: [`ejemplo.tscript`](docs/flux-examples/ejemplo.tscript).

### TScript clásico (`.tss`)

El TScript de Kevery (2004-2005) es otro lenguaje con el mismo nombre, parecido a C. SKEngine lo trae hecho de cero en Haxe (`source/flux/langs/tsclassic`), siguiendo su compilador y sus demos (su batería de pruebas `test.tss` pasa entera):

- **Tipos**: `int`, `float`, `bool`, `char`, `string`, `array` y `object` (para los objetos del juego). `long` es `int` y `double` es `float`.
- **Funciones**: `int sumar(int a, int b = 1) { ... }`, parámetros por referencia `void f(string& s)`, declararlas antes (`int f(int x);`) y `::nombre` para usar la global aunque haya una local que se llame igual.
- **Control**: `if`/`else`, `while`, `do ... while`, `for (;;)`, `break`, `continue`, `return` y `goto` con etiquetas.
- **Como en C**: la división entera y `%`, `++`/`--`, `+=`..., `&&`/`||`, `#include "otro.tss"`, `#define`, `#undef` y comentarios `//` y `/* */`.
- **La biblioteca**: `DisplayString`, `IntToString`, `StringToInt`, `Random`, `Quit`, los métodos de string (`s.Append(...)`, `GetLength`, `Mid`, `Find`, `Replace`, `MakeUpper`...) y los arrays de int (`NewArray1D/2D/3D`, `Array1D_GetAt`, `Array1D_SetAt`...).
- Si el script tiene `void main()`, corre al cargarse.

Para el juego:
- **Objetos de Haxe**: en variables `object`, con `.` (`game.boyfriend.x = 100;`). Las clases de Haxe y las funciones del preset se llaman como funciones (`FlxText(20, 120, 0, "", 24)`, `tween(...)`, `debugPrint(...)`), y los campos del estado se usan directo (`add(texto);`).
- **Callbacks**: las funciones de siempre (`void onCreate()`, `void goodNoteHit(object note)`...). Los argumentos de más se ignoran.
- **`NewObject()`** (de SKEngine): como no hay diccionarios, da un objeto vacío para llenarlo (`o.alpha = 0;`) y pasárselo al juego, por ejemplo a `tween(sprite, o, 1)`.
- **Funciones del script como callbacks**: se pasan por su nombre (`timer(1, cadaSegundo, 0);`).
- **Strings**: como en el original, `\` no es un escape dentro de `"..."`. Los archivos viejos en GBK (chino) también se leen.
- **Lo que no se puede en el juego**: `GetChar()` no espera una tecla (avisa y devuelve -1).

Desde Lua: `runTScriptClassic(código, ?función, ?argumentos)`. Ejemplo: [`ejemplo.tss`](docs/flux-examples/ejemplo.tss).

### FScript (`.fss`)

[FScript](https://github.com/FScriptLang/FScript) de Magnus Opera es un lenguaje tipo F#/ML. SKEngine lo trae hecho de cero en Haxe (`source/flux/langs/fscript`), siguiendo su parser y su evaluador (corren sus ejemplos y pasan las pruebas de su repo):

- **El lenguaje**: `let`, `let rec ... and ...`, funciones con currying (`let suma a b = a + b`, `suma 1`), `fun x -> ...`, `if/elif/else`, `for x in lista do`, `match` con `when`, `|>`, strings interpolados `$"Hola {nombre}"`, `typeof`, `nameof` e `import "otro.fss" as Otro`. Los bloques van por sangría, como en F#.
- **Datos**: listas `[1; 2; 3]` (con `::`, `@`, `[1..10]` y `xs[0]`, que da un option), tuplas, records `{ Nombre = "bf"; Vida = 2 }` (y `{ r with Vida = 1 }`), maps `{ ["a"] = 1 }`, `Some`/`None` y uniones (`type Forma = | Punto | Circulo of int`). Los patrones del `match` sirven para todo eso.
- **La biblioteca**: `List`, `Option`, `Map`, `String`, `Int`, `Float`, `Bool`, `Ref`, `Console.writeLine`, `Json`, `Regex`, `Hash`, `Path`, `Glob`, `SemVer`, `Encoding`, `Task` y `Mailbox`.
- **Los tipos**: SKEngine no hace la inferencia de tipos de FScript, así que los errores de tipo salen al correr (con la línea).
- **Recursión**: las llamadas de cola no gastan pila (`let rec loop acc xs = ...` sirve para listas largas). Una recursión muy profunda que no es de cola da un error en vez de cerrar el juego.

Para el juego (como en F#):
- **Objetos de Haxe**: se usan con `.` (`game.boyfriend.x`) y se cambian con `<-` (`game.health <- 2.0`). Los campos del estado se usan directo (`health`, `add texto`).
- **Funciones y clases de Haxe**: se llaman con una tupla: `FlxSprite(100.0, 200.0)`, `game.boyfriend.playAnim("hey", true)`. Con un argumento también sirve `add texto`. Pegado al nombre, `f(x).campo` sigue con el resultado.
- **Callbacks**: `let onCreate () = ...`, `let onBeatHit beat = ...`, `let goodNoteHit note = ...`. Si el juego manda argumentos de más, se ignoran.
- **Al pasar valores a Haxe**: los records van como objetos (`tween(texto, { alpha = 0.0 }, 1.0)`), las listas y tuplas como Array, `None` como null y las funciones como funciones de Haxe (para los callbacks de `timer`, tweens, etc.).
- **Extras de SKEngine**: `let mutable x = 0` con `x <- x + 1`, `not`, `<>`, `-x`, `string`, `int`, `float` y parámetros con patrón (`fun (a, b) -> a + b`).
- **Ojo con los números**: los int son de 32 bits. Un float del juego puede llegar como int si no tiene decimales, así que para dividir usa un float (`game.health / 2.0`). Un número negativo como argumento va entre paréntesis: `f (-1)`.
- **Lo que no se puede en el juego**: `Task` y `Mailbox` corren en el momento (sin hilos), `Console.readLine` no espera, y no están `Fs`, `Xml` ni `Process`.

Desde Lua: `runFScript(código, ?función, ?argumentos)`. Ejemplo: [`ejemplo.fss`](docs/flux-examples/ejemplo.fss).

### EScript (`.escript`)

[EScript](https://github.com/EScript/EScript) de Claudius Jähn es un lenguaje donde todo es un objeto, hasta los números y los operadores. SKEngine lo trae hecho de cero en Haxe (`source/flux/langs/escript`), siguiendo EScript 0.7.2: el mismo parser, el compilador a instrucciones y la máquina, con su librería. Pasa las pruebas de su repo (`Testcases_Core`, `StdLib`, `MathLib` y `Runtime`) y corre su librería `Std` (módulos, `Set`, `PriorityQueue`, traits...):

- **El lenguaje**: `var`, `static`, funciones `fn(a, b = 2, Number c, rest...){ }`, `if/else`, `for`, `while`, `do-while`, `foreach(lista as var clave, var valor)` (los bucles tienen `else`), `switch/case`, `try/catch/throw`, `yield` (generadores), `@(once)`, `exit` y `thisFn`.
- **Objetos**: tipos propios con `new Type(Base)`, `_constructor`, `@(super(...))`, atributos de objeto `:=` y de tipo `::=`, `@(const)`, `@(private)`, `@(init)`, `@(override)`, `obj -> fn` (FnBinder), `_call` para objetos que se llaman como funciones y operadores propios (`Vector."+" ::= fn(otro){ ... }`).
- **Datos**: números, textos (con `R"(texto crudo)"`), `true`/`false`, `void`, `$identificadores`, Array `[1, 2, 3]`, Map `{"a": 1}`, `x...` para expandir arrays y `[a, var b] = [1, 2]`.
- **La biblioteca**: `out`, `outln`, `print_r`, `eval`, `load`, `loadOnce`, `toJSON`, `parseJSON`, `getDate`, `time`, `clock`, `chr`, `ord`, `Math`, `Rand`, `Runtime` (`setTreatWarningsAsError`, `exception`, `warn`...) y un `IO` de sólo lectura para la librería `Std`.
- **Sin closures, como en EScript**: las variables `var` de arriba del archivo no se ven dentro de las funciones. Lo que comparten las funciones va en `static` (que sí se ve adentro) o en `GLOBALS`.

Para el juego:
- **Callbacks**: `GLOBALS.onBeatHit := fn(beat){ ... };` o `var onBeatHit = fn(beat){ ... };` arriba del archivo.
- **Objetos de Haxe**: se usan con `.` y se cambian con `=` (`game.camGame.zoom += 0.03`), las clases se crean con `new` (`new FlxText(0, 0, 0, "hola", 24)`) y los campos del estado se usan directo (`add(texto)`).
- **Al pasar valores a Haxe**: los Map van como objetos (`tween(texto, {"alpha": 0}, 1)`) y las funciones como funciones de Haxe (para `timer`, los tweens, etc.).
- **Los nombres de EScript no se pisan**: el preset pone `Type`, `Math`... de Haxe, pero esos quedan en `Haxe.Type`, `Haxe.Math`, y `Type` y `Math` siguen siendo los de EScript.
- **Ojo con `+`**: es el operador del primero, así que `5 + " notas"` suma números (da 5). Para armar textos, el texto va primero: `"" + 5 + " notas"`.
- **Recursión**: las funciones de EScript que se llaman entre sí no usan la pila de Haxe (hasta 20000 llamadas activas). Una recursión infinita da un error en vez de cerrar el juego.
- **Lo que no se puede en el juego**: `system`, `exec` e `IO.saveTextFile` (avisan), y no está IOLib. Una diferencia con el original: un número ligado con `->` no se puede cambiar desde la función (`(i -> fn(){ this++; })()` no cambia `i`).

Desde Lua: `runEScript(código, ?función, ?argumentos)`. Ejemplo: [`ejemplo.escript`](docs/flux-examples/ejemplo.escript).

### MScript (`.mscript`)

[mscript](https://github.com/chrisrink10/mscript) de Chris Rink es un lenguaje parecido a Go, JavaScript y Python, con variables `@` que se guardan, como en M/MUMPS (de ahí la M). El original quedó a medias (su máquina virtual no podía llamar funciones), así que SKEngine lo trae hecho de cero en Haxe (`source/flux/langs/mscript`): sigue su lexer, su parser y sus reglas, lee todos los ejemplos de sus pruebas y completa lo que faltaba:

- **El lenguaje**: `var x := 1;` declara, `x := 2;` cambia, y también `x += 1;` (`-=`, `*=`, `/=`, `\=`, `%=`, `&=`...) y `a, b := b, a;`. Las sentencias terminan en `;`.
- **Funciones**: `func suma(a, b) { return a + b; }` y anónimas `func(x) { ... }`, con closures.
- **Control**: `if c { } else if d { } else { }`, `for var i := 1 : 10 { }` (incluye el 10; `for var i := 10 : 1 : -1` cuenta para atrás), `for var x in lista { }` (también objetos, textos y funciones que devuelven null al terminar), `for condición { }` (como un while), `break` y `continue`.
- **Expresiones**: `c ? a : b`, `select(c1: v1, c2: v2, porDefecto)`, `&&`, `||`, `!`, `**` (potencia), `\` (división entera), operadores de bits, `a?.b` y `a?[i]` (dan null si `a` es null).
- **Datos**: int, float, textos (`"..."` o `'...'`), `true`/`false`, `null`, listas `[1, 2, 3]` (`l[-1]` es el último) y objetos `{nombre: "bf", "con espacio": 1}`. `del x;`, `del lista[0];` y `del obj.clave;` borran.
- **`$funciones`**: `$print`, `$len`, `$type`, `$str`, `$int`, `$float`, `$push`, `$pop`, `$insert`, `$remove`, `$sort`, `$map`, `$filter`, `$reduce`, `$range`, `$keys`, `$values`, `$has`, `$join`, `$split`, `$replace`, `$upper`, `$lower`, `$trim`, `$abs`, `$floor`, `$round`, `$sqrt`, `$min`, `$max`, `$clamp`, `$lerp`, `$random`, `$json`, `$parseJson`, `$error`, `$copy`, `$call`... y `$pi`. Para las clases del juego que no pone el preset: `$class("flixel.FlxSprite")`.
- **`@globales`**: `@record := 100;` se guarda por mod y sigue ahí la próxima vez que se abre el juego (todos los `.mscript` del mod ven las mismas). Se escriben al terminar la canción o el menú, al cerrar el juego o con `$save()`.
- **`import`**: `import utils;` carga `utils.mscript` (al lado del archivo o en los mods) y sus variables y funciones quedan en `utils.algo`; `import lib.mat : m;` carga `lib/mat.mscript` como `m`.

Para el juego:
- **Callbacks**: `func onCreate() { }`, `func onBeatHit() { }`, `func goodNoteHit(note) { }`... Si el juego manda argumentos de más se ignoran, y los que faltan son null.
- **Objetos de Haxe**: `game.boyfriend.x := 100;`, `game.camGame.zoom += 0.03;`, `game.boyfriend.playAnim("hey", true);`. Los campos del estado se usan directo (`health`, `add(texto)`), y las clases se crean llamándolas: `FlxText(0, 0, 0, "hola", 24)`.
- **Al pasar valores a Haxe**: los objetos van como estructuras (`tween(texto, {alpha: 0}, 1)`) y las funciones como funciones de Haxe (para `timer`, los tweens, etc.). Un error adentro de un callback se avisa y no cierra el juego.

Lo que SKEngine cambia del original:
- **`/` siempre da float** (`7 / 2` es `3.5`, como en Python 3): los valores del juego como `zoom` llegan como enteros y `1 / 2` daría 0. Para dividir enteros está `\` (`7 \ 2` es `3`).
- **Los números**: los int son de 32 bits y una cuenta que no entra pasa a float. Los floats se muestran con `.0` (`6 / 2` es `3.0`).
- **Las claves de los objetos**: un nombre suelto es texto (`{x: 1}` es `{"x": 1}`); para usar el valor de una variable va entre paréntesis: `{(clave): 1}`.
- **Arreglos**: `&&` y `||` no evalúan el lado derecho si no hace falta, `continue` en un `for` con `:` suma el paso (en el original el for no terminaba) y hay comentarios `/* ... */` además de `//`.
- **Errores**: usar una variable que no existe da un error al ejecutar (con la línea), no al cargar, porque el juego agrega variables con `setOnScripts`. Una recursión muy profunda (unas 150 llamadas una adentro de otra) da un error en vez de cerrar el juego.

Desde Lua: `runMScript(código, ?función, ?argumentos)`. Ejemplo: [`ejemplo.mscript`](docs/flux-examples/ejemplo.mscript).

### GDScript (`.gd`)

[GDScript](https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/index.html) es el lenguaje de [Godot Engine](https://godotengine.org), parecido a Python. SKEngine lo trae hecho de cero en Haxe (`source/flux/langs/gdscript`) siguiendo Godot 4, y también entiende lo más usado de Godot 3 (`onready var`, `export var`, `setget`, `yield`). **No es Godot adentro del juego**: corre scripts para FNF, no juegos ni escenas del editor (`.tscn`).

```gdscript
extends Node

@onready var cartel := Label.new()

func _ready():
	cartel.text = "¡Hola!"
	cartel.position = Vector2(400, 200)
	add_child(cartel)
	await until_beat(16)
	create_tween().tween_property(cartel, "position:y", 500, 1.0)

func _on_beat_hit(beat):
	boyfriend.scale = Vector2(1.1, 1.1) if beat % 2 == 0 else Vector2.ONE
```

**El lenguaje**: `var x := 5`, `var x: int`, `const`, `enum`, `func f(a, b := 2) -> int`, `...resto`, `static`, `if`/`elif`/`else`, `for x in lista`, `while`, `match` (con listas, diccionarios, `var x` y `when`), `a if c else b`, `and`/`or`/`not`, `in`, `is`, `as`, `"%s: %d" % [a, b]`, lambdas `func(x): return x * 2`, propiedades con `set` y `get`, clases adentro del archivo (`class Bicho extends Sprite2D:`), `super`, `class_name`, `preload` y `load`, `assert` y las anotaciones (`@onready` funciona; `@export`, `@tool` y las del editor se leen y no hacen nada).

**Lo que corre solo**:

| Godot | Es lo mismo que |
|---|---|
| `_ready()` y los `@onready` | `onCreatePost`: ya está todo lo de la canción |
| `_enter_tree()` | `onCreate` |
| `_process(delta)` y `_physics_process(delta)` | `onUpdate(elapsed)` |
| `_input(event)` y `_unhandled_input(event)` | Una tecla o el mouse: `event.is_action_pressed("ui_accept")`, `event is InputEventKey`, `event.keycode == KEY_SPACE` |
| `_exit_tree()` | `onDestroy` |

Los demás eventos del juego van con su nombre (`func onBeatHit(beat)`) o al estilo de Godot (`func _on_beat_hit(beat)`, `func on_beat_hit(beat)`, `func _good_note_hit(nota)`), y pueden devolver `Function_Stop`. **También son señales**: `beat_hit.connect(...)`, `await song_start`.

**El juego**: todo lo del estado se usa directo (`boyfriend`, `camGame`, `health = 1`, `curBeat`, `score`...), con las funciones de Psych (`makeLuaSprite("fondo", ...)`, `doTweenX`, `triggerEvent`, `setVar`...) y las clases de Flixel (`FlxTween.tween(boyfriend, {"alpha": 0}, 1)`, `FlxSprite.new(10, 20)`). También con guion bajo: `boyfriend.play_anim("hey", true)`. `$boyfriend` o `$fondo` busca un objeto por su nombre.

**Esperar con `await`** (no traba el juego): `await wait(1.5)`, `await get_tree().create_timer(1.5).timeout`, `await until_beat(32)`, `await wait_beats(4)` (y `until_step`, `wait_steps`), `await beat_hit`, `await tween.finished`, un `FlxTween`, un `FlxTimer` o cualquier función que también espere. `wait`, `wait_beats`, `until_beat` y las de steps son de SKEngine.

**Nodos**, hechos con los objetos de Flixel:

| Nodo | Es |
|---|---|
| `Sprite2D`, `AnimatedSprite2D`, `TextureRect` | Un `FlxSprite`. `texture = load("res://images/fondo.png")` (o solo `"fondo"`); `position` es el centro, como en Godot, mientras `centered` sea `true`. Animados: `sprite_frames = load("res://images/x.xml")`, `add_animation("quieto", "prefijo del xml", 24, true)`, `play("quieto")`, `animation_finished`; o `hframes`, `vframes` y `frame` |
| `Label` | Un `FlxText`: `text`, `add_theme_font_size_override("font_size", 32)`, `label_settings`, `horizontal_alignment`, `visible_ratio`... |
| `ColorRect` | Un rectángulo: `color` y `size` |
| `Node2D`, `Control` | Un grupo: lo de adentro se mueve con él |
| `CanvasLayer` | Un grupo en el HUD (`layer = 1`) o arriba de todo (`layer = 2`) |
| `Timer` | `wait_time`, `one_shot`, `autostart`, `start()`, `stop()`, `timeout` |
| `AudioStreamPlayer` | Un `FlxSound`: `stream = load("res://sounds/x.ogg")`, `play()`, `volume_db`, `pitch_scale`, `finished` |

`add_child(nodo)` los pone en el juego, `queue_free()` los saca, y con `z_index` menor que 0 van atrás de los personajes. Lo de Godot también anda en los objetos del juego: `boyfriend.position`, `boyfriend.modulate`, `boyfriend.flip_h`, `boyfriend.add_child(cartel)`, `camGame.rotation_degrees`... Y están `create_tween()` (`tween_property`, `tween_callback`, `tween_interval`, `tween_method`, `parallel()`, `set_loops()`, `set_trans`, `set_ease`), los grupos, `Input`, `JSON`, `Time`, `RandomNumberGenerator`, `FileAccess` (solo para leer) y las funciones de `Vector2`, `Color`, `Rect2`, los textos, las listas y los diccionarios.

En un script global (`.gdg`) los nodos se borran al cambiar de menú, así que van en `func on_state_create_post(menu)`; los `Timer` siguen.

**Archivos**: `res://` es la carpeta del mod. `extends "res://scripts/base.gd"` y `preload("res://x.gd")` usan otro script, y un archivo con `class_name Enemigo` se puede usar por su nombre desde cualquier `.gd` del mod (se busca en `scripts/`, `clases/`, `classes/` y `nodes/`); esos archivos no corren solos.

Lo que cambia respecto de Godot:
- **La división**: `7 / 2` es `3` cuando se sabe que los dos son enteros (números escritos, `var x := 7`, `var x: int`, variables que solo guardan enteros, `lista.size()`, `curBeat`). Si no se sabe da decimales, porque los valores del juego como `zoom` llegan como enteros.
- **Los enteros** son de 32 bits, y una cuenta que no entra pasa a decimal. `print(5.0)` muestra `5`.
- **Los diccionarios** se pasan al juego como objetos (una copia) y los `Color` como números de color.
- Se puede sumar un texto con un número, y llamar una lambda sin `.call()`.
- No hay física, `Camera2D` (está `camGame`), `AnimationPlayer`, partículas, 3D de Godot ni `_draw()`. Si se usa uno de esos, el error dice qué hay en su lugar.

Desde Lua: `runGDScript(código, ?función, ?argumentos)`. Ejemplos: [`ejemplo.gd`](docs/flux-examples/ejemplo.gd), [`scripts/clases/estrella.gd`](docs/flux-examples/scripts/clases/estrella.gd) (una clase para otros scripts) y [`scripts/reloj.gdg`](docs/flux-examples/scripts/reloj.gdg) (global).

### ALE-HScript (`.ale`)

[ALE-HScript](https://github.com/ALE-Foundation/ALE-HScript) es el HScript que hizo AlejoGDOfficial para [ALE Psych](https://github.com/ALE-Psych-Crew/ALE-Psych).

```haxe
class Estrella extends FlxSprite
{
	var velocidad:Float;

	function new(x:Float, velocidad:Float = 120)
	{
		super(x, -30);
		this.velocidad = velocidad;
		makeGraphic(12, 12, FlxColor.YELLOW);
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		y += velocidad * elapsed;
	}
}

function onBeatHit()
	add(new Estrella(FlxG.random.float(0, 1280)));
```

- **Clases** del script, que pueden heredar de otra del script o de una del juego (la lista está más abajo), con `static`, propiedades `(get, set)` y `super`. También `enum` con argumentos, `typedef`, `using`, `'${interpolación}'`, `?.`, `??` y `switch` con patrones (`case Lluvia(cuantas) if (cuantas > 3):`).
- **`import`** encuentra las clases del juego y las de `mods/TuMod/scripts/classes/` (`import enemigos.Jefe;` es `scripts/classes/enemigos/Jefe.ale` o `.hx`), como en ALE Psych.
- **`public`**: `public var puntos = 0;` se ve desde los demás `.ale` de la canción.
- **Eventos**: los de Psych, y también con los nombres de ALE Psych (`postCreate`, `postUpdate`, `onSongEnd`, `onCountdownStart`...).

Desde Lua: `runALEHScript(código, ?función, ?argumentos)`. Ejemplo: [`ejemplo.ale`](docs/flux-examples/ejemplo.ale).

### hxScript (`.hxscript`)

[hxScript](https://github.com/MeguminBOT/hxscript) es el intérprete de Haxe de MeguminBOT, el que usan Infinite Engine y Super Plus Engine. De todos los HScript de SKEngine es el que más se parece a Haxe: `class`, `interface`, `enum`, `abstract` con `@:op`, `typedef`, propiedades, `static`, `final`, `switch` con patrones y condiciones, `using`, `import ... as`, comprensiones (`[for (i in 0...5) if (i % 2 == 0) i]`), `cast`, `is`, `?.`, `??`...

```haxe
enum Humor { Tranquilo; Enojado(cuanto:Int); }

class Bicho extends FlxSprite
{
	public var humor(default, set):Humor;
	function set_humor(nuevo:Humor):Humor
	{
		color = switch (nuevo) { case Enojado(n) if (n > 5): FlxColor.RED; case Enojado(_): FlxColor.ORANGE; default: FlxColor.WHITE; }
		return humor = nuevo;
	}
}
```

- **Clases de otros archivos**: `import figuras.Figura;` busca `mods/TuMod/scripts/classes/figuras/Figura.hxscript` (o `.hx`). Son las mismas para todos los `.hxscript`, con sus `static`.
- Los tipos se leen pero no se revisan, porque muchos del juego (`FlxColor`, `FlxPoint`...) no existen cuando el juego corre.
- Los nombres no pueden tener ñ ni acentos, como en Haxe.

Desde Lua: `runHxScript(código, ?función, ?argumentos)`. Ejemplos: [`ejemplo.hxscript`](docs/flux-examples/ejemplo.hxscript) y [`scripts/classes/figuras/Figura.hxscript`](docs/flux-examples/scripts/classes/figuras/Figura.hxscript).

### JavaScript (`.js`)

JavaScript de verdad, con [QuickJS-ng](https://github.com/quickjs-ng/quickjs): clases con campos privados, funciones flecha, `async`/`await`, generadores, `import`/`export`, `Map`, `Set`, `JSON`, expresiones regulares... La idea de tener JavaScript en un engine de FNF es de [MultiSlice](https://github.com/MultiSliceCrew). El puente con el juego es de SKEngine.

```js
class Globo extends FlxSprite {
	constructor(x) {
		super(x, 720);
		this.makeGraphic(40, 50, FlxColor.RED);
	}
	update(elapsed) {
		super.update(elapsed);
		this.y -= 100 * elapsed;
	}
}

async function onSongStart() {
	await waitBeat(8); // no detiene el juego
	const globo = new Globo(300);
	globo.cameras = [camHUD];
	add(globo);
	FlxTween.tween(globo, { alpha: 0 }, 2, { ease: FlxEase.quadIn, onComplete: () => globo.kill() });
}

on('beatHit', beat => { if (beat % 4 === 0) boyfriend.playAnim('hey', true); });
```

- **Los campos del juego** se leen y se cambian con su nombre: `health = 2`, `health += 0.1`, `boyfriend.alpha = 0.5`. Las funciones son las de Psych (`makeLuaSprite`, `doTweenX`, `setVar`...), y las clases de Flixel y de Psych se usan sin `import`.
- **Esperar**: `await wait(1.5)`, `await waitBeat(4)`, `await waitStep(2)`, `await waitFor('songStart')`. También `setTimeout` y `setInterval`, que avanzan con el juego (se detienen en la pausa).
- **`on('evento', función)`** pone varias funciones en el mismo evento (`'beatHit'` u `'onBeatHit'`), y `off` las saca.
- **Otros archivos**: `import Nave, { sumar } from 'lib/nave.js'` (o `require('lib/nave')`) busca al lado del script, en `scripts/` y en la carpeta del mod. También `.json`.
- `console.log`, `console.warn` y `console.error` salen en la consola y en la pantalla.
- Las listas del juego (`notes.members`...) tienen los métodos de JavaScript (`map`, `filter`, `find`, `[...lista]`), y los grupos y los `Map` se recorren con `for (const x of grupo)`.
- No hay `document`, `window` ni `fetch`: es JavaScript sin navegador.

Desde Lua: `runJavaScript(código, ?función, ?argumentos)`. Ejemplos: [`ejemplo.js`](docs/flux-examples/ejemplo.js) y [`scripts/lib/utiles.js`](docs/flux-examples/scripts/lib/utiles.js).

### Python (`.py`)

Python 3 con [pocketpy](https://github.com/pocketpy/pocketpy), un Python chico hecho en C. También es una idea de MultiSlice, con un puente propio de SKEngine.

```python
from flixel import FlxSprite

class Luz(FlxSprite):
    def __init__(self, x):
        super().__init__(x, 0)
        self.makeGraphic(80, 720, FlxColor.WHITE)

    def update(self, elapsed):
        super().update(elapsed)
        self.alpha *= 0.95

def onSongStart():
    yield waitBeat(8)          # no detiene el juego
    luz = Luz(300)
    luz.cameras = [camHUD]
    add(luz)
    FlxTween.tween(luz, {'x': 900}, 2, ease=FlxEase.quadInOut)

@on('beatHit')
def saludo(beat):
    if beat % 4 == 0:
        boyfriend.playAnim('hey', True)
```

- **Los campos del juego** se leen con su nombre (`health`, `boyfriend.alpha`). Para cambiar uno que está suelto, `game.health = 2`, o `global health` al principio de la función, como con cualquier variable de Python que es de afuera.
- **Esperar**: una función con `yield` corre sola y espera: `yield 1.5` (segundos), `yield waitBeat(4)`, `yield waitStep(2)`, `yield waitFor('songStart')` o `yield otra_funcion()`. Con `start(funcion())` se empieza una a mano, y también están `after(0.5, funcion)` y `every(1, funcion)` (con `.cancel()`).
- **`@on('evento')`** pone varias funciones en el mismo evento.
- **`import`**: `from flixel import FlxSprite` (no hace falta: ya están), los módulos de Python que trae pocketpy (`random`, `math`, `json`, `time`, `datetime`, `collections`, `dataclasses`, `enum`, `functools`, `heapq`...) y los archivos del mod (`from lib.utiles import colores` es `scripts/lib/utiles.py`).
- **Argumentos con nombre**: en una función del juego van juntos al final, como las opciones de un tween (`ease=...`, `onComplete=...`), y al crear un objeto cambian sus campos (`FlxSprite(10, 20, alpha=0.5)`).
- Las listas y los `Map` del juego funcionan como los de Python (`lista[-1]`, `append`, `len`, `in`, `mapa['x']`, `.items()`).
- **No tiene** `finally`, `nonlocal`, `async`, herencia de varias clases, clases adentro de funciones, `open`, `os` ni internet. `time.sleep` da un error, porque detendría todo el juego: es `yield 1`.

Desde Lua: `runPython(código, ?función, ?argumentos)`. Ejemplos: [`ejemplo.py`](docs/flux-examples/ejemplo.py) y [`scripts/lib/utiles.py`](docs/flux-examples/scripts/lib/utiles.py).

**En los cuatro**: las clases del juego que se pueden heredar son `FlxBasic`, `FlxObject`, `FlxSprite`, `FlxText`, `FlxCamera`, `FlxGroup`, `FlxSpriteGroup`, `FlxBackdrop`, `FlxState`, `FlxSubState`, `MusicBeatState`, `MusicBeatSubstate`, `Character`, `HealthIcon`, `BGSprite` y `Alphabet`. Los scripts de JavaScript y Python se cortan si tardan más de 10 segundos en un `while` sin fin, y los dos necesitan C11: con un Visual Studio más viejo que el 2019 16.8 el juego se compila igual, pero sin ellos.

### Visual Script (`.vscript`)

Scripts sin escribir código: se arman conectando nodos en un editor dentro del juego. Está basado en [VisualScriptEngine](https://github.com/kovacsv/VisualScriptEngine) de Viktor Kovacs (MIT): SKEngine no usa su código C++, sino que trae su motor de nodos, sus nodos y su editor hechos de cero en Haxe (`source/flux/visualscript`).

**El editor**: menú de editores (tecla 7) > **Visual Script Editor**. Mientras se edita, el gráfico corre con una canción de prueba a 120 BPM, así los visores y las acciones muestran lo que harían.
- **Agregar nodos**: clic derecho en un lugar vacío (los nodos están por categoría). Clic derecho en un nodo: borrar, duplicar, apagar/encender y cómo combinar listas.
- **Conectar**: arrastrar de un círculo de salida (a la derecha) a uno de entrada (a la izquierda), o al revés. Arrastrar una entrada conectada la desconecta (y se puede llevar la conexión a otra entrada).
- **Cambiar un valor**: doble clic en una entrada sin conectar, escribir y Enter (Esc cancela). Los booleanos cambian con el doble clic.
- **Mover**: arrastrar un nodo lo mueve; arrastrar en un lugar vacío selecciona con un rectángulo (con Shift se suma a la selección). La rueda hace zoom y el clic derecho o del medio arrastrando mueve la vista.
- **Teclas**: Supr borra, Ctrl+D duplica, Ctrl+A selecciona todo, Ctrl+Z / Ctrl+Y deshacen y rehacen, Ctrl+S guarda y Esc sale.
- **Arriba**: Nuevo, Abrir, Guardar, Centrar y la ruta del archivo (por defecto `mods/<tu mod>/scripts/visual.vscript`).

**Cómo funciona**: cada nodo calcula un valor con lo que le llega por sus entradas; una entrada sin conectar usa su propio valor. Un nodo se vuelve a calcular solo cuando cambia algo de lo que depende, y no se puede conectar algo que forme un ciclo. Si a un nodo de cuentas le llega una lista (Enteros incrementados, Lista...), hace la cuenta con cada valor: con la lista más larga (lo normal), la más corta o todas con todas (clic derecho en el nodo).

**Los nodos**:
- **Entradas**: Booleano, Entero, Número, Texto, Enteros incrementados, Números incrementados, Números distribuidos y Lista.
- **Matemática**: Suma, Resta, Multiplicación, División, Resto, Mínimo, Máximo, Valor absoluto, Piso, Techo, Redondear, Negativo, Raíz cuadrada, Seno y Coseno.
- **Lógica**: Comparar (`==`, `!=`, `<`, `>`, `<=`, `>=`), Si (elige un valor según una condición), Y, O, No, Cada N (verdadero cuando el valor es múltiplo de N: con un Beat, cada N beats) y Unir textos.
- **Ver**: Visor y Visor de varias líneas.
- **Juego** (naranja): Beat, Step, Sección, Tiempo (segundos), Vida, Combo, Puntaje, Notas pegadas y Notas falladas.
- **Acciones** (violeta): Golpe de zoom, Zoom de la cámara, Ángulo de la cámara, Transparencia del HUD, Animación, Mover personaje, Sumar vida, Texto en pantalla, Evento de Psych y Mostrar en debug.

Las acciones con **Disparador** (Golpe de zoom, Animación, Sumar vida y Evento de Psych) se hacen cuando lo que les llega cambia a algo que no es `false` ni null: con Beat → Cada N (4) → Golpe de zoom hay un golpe cada 4 beats. Las otras se hacen cuando cambia su valor (por ejemplo, Texto en pantalla con un Combo cambia el texto con cada nota). Mover personaje mueve desde donde estaba el personaje, y el personaje es `bf`, `dad` o `gf`. Golpe de zoom respeta la opción de zooms de cámara, como el evento Add Camera Zoom.

**El archivo**: el `.vscript` es un JSON (`{"flux": "visualscript", "version": 1, "nodes": [...], "connections": [...]}`) y se carga en los mismos lugares que los otros scripts (`scripts/`, `data/<canción>/`, `stages/`...). Con `.vscriptg` corre en todas las canciones. Los nodos del juego y las acciones son de las canciones: en un menú, un `.vscript` no hace nada. Si el archivo tiene un nodo que no existe, se avisa y se salta.

Lo que SKEngine cambia del original: todo está en Haxe (no hay código C++ de VisualScriptEngine), los gráficos se guardan en JSON en vez de su formato binario, los nombres están en español y agrega los nodos de lógica, del juego y las acciones. Ejemplo: [`ejemplo.vscript`](docs/flux-examples/ejemplo.vscript) (un golpe de zoom cada 4 beats, el combo en pantalla y BF dice "hey" cada 50 notas).

### ZS Script (`.zs`)

Los scripts de [ZS Engine](https://github.com/SuperHero2010/FNF-ZSEngine) (por SuperHero2010) funcionan como en ese engine: su transpilador convierte el `.zs` en Lua y SKEngine lo corre como un script de Lua de Psych. Tienen las mismas funciones y callbacks que los `.lua` y se cargan en los mismos lugares (`scripts/`, `data/<canción>/`, `stages/`, `characters/`, `custom_notetypes/` y `custom_events/`). `addLuaScript('scripts/x.zs')`, `isRunning`, `callScript` y `removeLuaScript` también los aceptan.

```
! ZS-LUA

onCreate:
	create sprite ‘bg’ path ‘stageback’ with position -600 and -200
	addLuaSprite<‘bg’, false>
	global <count> = 0

onBeatHit:
	global <count> = <count> + 1
	if curBeat % 4 == 0 then
		triggerEvent<‘Hey!’, ‘BF’, ‘0.6’>
```

Las reglas son las de ZS: comillas curvas (`‘ ’` o `“ ”`), los nombres propios entre `<>` (`<count>`), las funciones con `nombre<argumentos>`, bloques por sangría (sin `end`), `proceed` / `halt` en vez de `return Function_Continue` / `Function_Stop` y comentarios con `-/`. Si el script tiene un error, el mensaje del transpilador sale en la consola y en la pantalla. Para desactivarlos, comenta `FLUX_ZS` en `Project.xml`.

### Scripts de menús y scripts globales

Funcionan con todos los lenguajes de SKEngine:

- **Menús**: `mods/TuMod/states/<Menú>.hxs` (o `.luau`, `.luaj`, `.ss`...), por ejemplo `states/MainMenuState.hxs`, `states/FreeplayState.hxs`, `states/TitleState.hxs` o `states/OptionsState.hxs`. Corre mientras ese menú está abierto, y `game` es el menú. Funciones: `onCreate`, `onCreatePost`, `onUpdate(elapsed)`, `onUpdatePost(elapsed)`, `onBeatHit(beat)`, `onStepHit(step)`, `onDestroy`, `onFocusLost` y `onFocus`.
- **Menús nuevos**: `switchState('MiMenu')` abre `states/MiMenu.hxs` como un menú propio, aunque no exista en el código del engine.
- **Globales**: corren siempre, en todos los menús y canciones, y no se reinician al cambiar de menú (las variables se mantienen). Hay dos formas de hacerlos:
  - Con la extensión del lenguaje más una `g`, en `mods/TuMod/scripts/`: `.hxsg`, `.luaug`, `.luajg`, `.ssg`, `.fluxg`, `.tscriptg`, `.tssg`, `.fssg`, `.escriptg`, `.mscriptg`, `.gdg`, `.aleg`, `.hxscriptg`, `.jsg`, `.pyg`, `.vscriptg`, `.rhxg`, `.nxg`, `.nxsg` y `.hspg`. FluxScript X usa `.fluxgx`, LuaJ X usa `.luajgx` y Lua usa `.luag` (ver abajo).
  - Con cualquier script de SKEngine en `mods/TuMod/scripts/global/`.

  Funciones: `onCreate`, `onStateCreate(menú)`, `onStateCreatePost(menú)`, `onStateSwitch(menú)`, `onUpdate(elapsed)`, `onBeatHit`, `onStepHit`, `onFocusLost` y `onFocus`. En las canciones también reciben todos los callbacks de la canción (`goodNoteHit`, `noteMiss`, `onSongStart`, `onEvent`, `onPause`, `onUpdatePost`...), con los mismos argumentos que un script normal, y pueden devolver `Function_Stop`.

Se buscan en las mismas carpetas que usa Psych: el mod actual, los mods globales y `mods/`. Los `.hxs`, `.lua`, `.luau`... sueltos en `scripts/` siguen siendo scripts de canción, como siempre.

Ejemplos: [`ejemplo.hxs`](docs/flux-examples/ejemplo.hxs), [`states/MainMenuState.hxs`](docs/flux-examples/states/MainMenuState.hxs), [`states/MiMenu.hxs`](docs/flux-examples/states/MiMenu.hxs), [`scripts/global/reloj.hxs`](docs/flux-examples/scripts/global/reloj.hxs) y [`scripts/contador.hxsg`](docs/flux-examples/scripts/contador.hxsg).

### Lua global (`.luag`)

Es el mismo Lua de Psych, pero corre en todo el juego: en los menús y en las canciones, sin reiniciarse. Va en `mods/TuMod/scripts/`, por ejemplo `scripts/reloj.luag`.

- **Funciones**: las de Psych que sirven en cualquier menú, con los mismos nombres y argumentos:
  - `getProperty`/`setProperty` (también `FromClass` y `FromGroup`), `callMethod`, `callMethodFromClass`, `createInstance`, `addInstance`, `getObjectOrder`/`setObjectOrder`.
  - Sprites: `makeLuaSprite`, `makeAnimatedLuaSprite`, `makeGraphic`, `loadGraphic`, `addAnimationByPrefix`/`addAnimation`/`addAnimationByIndices`, `playAnim`, `addLuaSprite`/`removeLuaSprite`, `scaleObject`, `screenCenter`, `setObjectCamera`, `setBlendMode`...
  - Textos: `makeLuaText`, `addLuaText`, `removeLuaText`, `setTextString`, `setTextSize`, `setTextColor`, `setTextAlignment`, `getTextString`...
  - Tweens y timers: `doTweenX`/`Y`/`Angle`/`Alpha`/`Zoom`/`Color`, `startTween`, `cancelTween`, `runTimer`, `cancelTimer`.
  - Sonido y cámaras: `playMusic`, `playSound`, `stopSound`, `soundFadeIn`/`Out`, `cameraShake`/`Flash`/`Fade`, `precacheImage`/`Sound`/`Music`.
  - Otras: teclado y mouse (`keyboardJustPressed`, `keyJustPressed`, `mouseClicked`, `getMouseX`...), `setVar`/`getVar`, `debugPrint`, `getRandomInt`, `initSaveData`/`getDataFromSave`/`setDataFromSave`, `getModSetting`, `getTextFromFile`, `runHaxeCode` y `close`.
  - Nuevas: `switchState('FreeplayState')` (también menús hechos con script) y `resetState()`.
- **Variables**: `curState` (el menú actual, por ejemplo `'MainMenuState'`), `inSong` e `isGlobalScript`. En las canciones también `songName`, `curBeat`, `score`, `misses`... como en un `.lua` normal.
- **Callbacks**: los de los globales de arriba, más `onTweenCompleted`, `onTimerCompleted` y `onSoundFinished`.
- `game` es el menú actual, o la canción si estás jugando. En una canción, lo propio de la canción se hace con `getProperty`/`setProperty`/`callMethod`, por ejemplo `setProperty('health', 2)` o `callMethod('boyfriend.playAnim', {'hey', true})`.
- Los timers siguen andando al cambiar de menú, y también en la pausa. Los tweens, sonidos, sprites y textos son del menú: Flixel los borra al cambiar. Los saves de `initSaveData` se mantienen.
- Para los callbacks de `startTween` se usa el nombre de la función como texto, como en Psych (`onComplete = 'miFuncion'`). Una función de Lua ahí llega como `nil`.
- `close()` lo apaga hasta que reinicies el juego.

Ejemplo: [`scripts/reloj.luag`](docs/flux-examples/scripts/reloj.luag).

Experimental: para que las clases de un `.hxs` puedan heredar de clases de Flixel (`class MiSprite extends FlxSprite`), quita el comentario de `HXS_FLIXEL_CLASSES` en `Project.xml`. La compilación tarda más.

### Lua usa los otros lenguajes

| Función de Lua | Qué hace |
|---|---|
| `runRuleScript(código, ?función, ?argumentos)` | Ejecuta código RuleScript (las variables y funciones se mantienen entre llamadas) |
| `runNXScript(código, ?función, ?argumentos)` | Igual, con NXScript |
| `runHScriptPlus(código, ?función, ?argumentos)` | Igual, con hscript-plus |
| `runHScriptImproved(código, ?función, ?argumentos)` | Igual, con el HScript expandido (`.hxs`) |
| `runLuau(código, ?función, ?argumentos)` | Igual, con Luau (`.luau`) |
| `runLuaJ(código, ?función, ?argumentos)` y `runLuaJX` | Igual, con LuaJ (`.luaj` y `.luajx`) |
| `runSScript(código, ?función, ?argumentos)` | Igual, con SScript (`.ss`) |
| `runFluxScript(código, ?función, ?argumentos)` | Igual, con FluxScript (`.flux`) |
| `runFluxScriptX(código, ?función, ?argumentos)` | Igual, con FluxScript X (`.fluxx`) |
| `runTScript(código, ?función, ?argumentos)` | Igual, con TScript (`.tscript`) |
| `runTScriptClassic(código, ?función, ?argumentos)` | Igual, con TScript clásico (`.tss`) |
| `runFScript(código, ?función, ?argumentos)` | Igual, con FScript (`.fss`) |
| `runEScript(código, ?función, ?argumentos)` | Igual, con EScript (`.escript`) |
| `runMScript(código, ?función, ?argumentos)` | Igual, con MScript (`.mscript`) |
| `runGDScript(código, ?función, ?argumentos)` | Igual, con GDScript (`.gd`). El código pueden ser instrucciones sueltas |
| `runALEHScript(código, ?función, ?argumentos)` | Igual, con ALE-HScript (`.ale`) |
| `runHxScript(código, ?función, ?argumentos)` | Igual, con hxScript (`.hxscript`) |
| `runJavaScript(código, ?función, ?argumentos)` | Igual, con JavaScript (`.js`) |
| `runPython(código, ?función, ?argumentos)` | Igual, con Python (`.py`) |
| `runFluxFunction(lenguaje, función, ?argumentos)` | Llama una función creada antes con `run...` (`"rulescript"`, `"nxscript"`, `"hscriptplus"`, `"hxs"`, `"luau"`, `"luaj"`, `"luajx"`, `"sscript"`, `"fluxscript"`, `"fluxscriptx"`, `"tscript"`, `"tscriptclassic"`, `"fscript"`, `"escript"`, `"mscript"`, `"gdscript"`, `"ale"`, `"hxscript"`, `"js"` o `"py"`) |
| `addFluxScript(archivo)` / `removeFluxScript(archivo)` | Carga o quita un script `.rhx`, `.nx`, `.nxs`, `.hsp`, `.hxs`, `.luau`, `.ss`, `.flux`, `.fluxx`, `.tscript`, `.tss`, `.fss`, `.escript`, `.mscript`, `.gd`, `.ale`, `.hxscript`, `.js`, `.py` o `.vscript` (la extensión es opcional) |
| `isFluxScriptRunning(archivo)` / `getRunningFluxScripts()` | Saber qué scripts están corriendo |
| `callFluxScript(archivo, función, ?argumentos)` | Llama una función de un script de archivo |
| `getFluxScriptVar(archivo, variable)` / `setFluxScriptVar(archivo, variable, valor)` | Lee o cambia una variable de un script |
| `callOnFluxScripts(función, ?argumentos)` / `setOnFluxScripts(variable, valor)` | Llama una función o pone una variable en todos los scripts de SKEngine |

`callOnHScript` y `setOnHScript` de Psych también llegan a los scripts de SKEngine.

### Custom scripts (`custom_scripts/`)

La carpeta `custom_scripts/`, al lado de `mods/`, es de los jugadores: sus scripts corren en **todas las canciones** sin hacer un mod. Valen los de cualquier lenguaje de SKEngine y los de los tipos que inventa cada uno. En **Opciones > Custom Scripts** se prenden y se apagan, y el botón **Crear** arma uno nuevo con su `lenguaje.json`, un ejemplo que ya funciona y un `LEEME.txt` que explica todo lo que se puede escribir. Hay dos clases:

**Un add-on** junta de **1 a 3** lenguajes que SKEngine ya tiene en un solo archivo, con tu propia extensión. Empieza en el primero, y una línea con `@` y el nombre de otro cambia a ese (`@fin` vuelve al primero). Las funciones de una parte se pueden usar en las otras:

```js
// ejemplo.trio: HScript + LuaJ + Python
function onCreatePost() {
	saludar('BF'); // está en la parte de LuaJ
}

@luaj
function saludar(nombre)
	decir('Hola ' .. nombre)
end

@python
def onBeatHit():
    if curBeat % 16 == 0:
        curar(0.05)
```

**Un script desde cero** es un lenguaje tuyo, en español (también entiende las palabras en inglés). Da lo mismo escribir con tildes o sin ellas:

```
var racha = 0

cuando empieza
	decir "Hola {bf.curCharacter}, hoy toca {cancion}"
fin

cada 4 golpes
	rebote 0.03
fin

cuando nota
	racha += 1
	si racha % 50 es 0 y no botplay
		vida += 0.2
		mover camara 0 20 0.1
		esperar 0.2 segundos
		mover camara 0 0 0.1 "quadOut"
	fin
fin

cuando tecla "B"
	botplay = no botplay
fin
```

En los dos, el `lenguaje.json` cambia lo que quieras:

| En `lenguaje.json` | Qué es |
|---|---|
| `"extension": "bf"` | Con qué terminan los archivos (los que ya usa SKEngine no se pueden) |
| `"tipo": "add-on"` o `"nuevo"` | Las dos clases de arriba |
| `"lenguajes": ["hscript", "luaj", "python"]` | De un add-on: de 1 a 3, el primero es el principal |
| `"palabras": {"listo": "fin"}` | Cómo la escribes tú y cómo es de verdad. En un add-on pueden ser de un solo lenguaje: `"lua": {"fin": "end"}` |
| `"comandos": {"curar": {"codigo": "game.health += $1", "valores": [0.25]}}` | Un comando y su código en HScript. `$1`, `$2`... son los datos, y `valores` lo que valen si no se ponen |
| `"eventos": {"mitad": {"funcion": "onBeatHit", "si": "curBeat == 64"}}` | Un `cuando mitad` (solo en los nuevos) |
| `"variables": {"enemigo": "game.dad"}` | Un atajo (solo en los nuevos) |
| `"bloques": "espacios"` | Los bloques terminan con los espacios, como en Python, en vez de con `fin` (solo en los nuevos) |

Los comandos largos van en la misma carpeta, en `comandos.` y la extensión de un lenguaje (`comandos.flux` en uno nuevo): sus funciones se pueden usar en todos los scripts de ese tipo.

- Los errores dicen el archivo y la línea, también en un lenguaje desde cero (`línea 12: falta el "fin" de "si"`).
- Con una `g` al final de la extensión (`.bfg`) corre también en los menús, como los demás globales.
- Un mod puede llevar su tipo de script en `mods/TuMod/custom_scripts/<tipo>/`, y entonces sus scripts van en los lugares de siempre: `scripts/`, `data/<canción>/`, `stages/`...
- Los de un lenguaje desde cero se pasan a FluxScript (`source/flux/scripting/custom/FluxCustomCompiler.hx`), así que también tienen todas las funciones de Psych: `makeLuaSprite "caja" "imagen" 100 200`.

Ejemplos: [`custom_scripts/bf`](docs/flux-examples/custom_scripts/bf) (desde cero, con un `botplay.bf` que se prende con la tecla B) y [`custom_scripts/trio`](docs/flux-examples/custom_scripts/trio) (un add-on de HScript, LuaJ y Python).

## Mods de V-Slice (fases 1 y 2: canciones, personajes y escenarios)

Pon la carpeta del mod de V-Slice dentro de `mods/` (la que tiene `_polymod_meta.json`). SKEngine lee:

- **Ícono, nombre y descripción** en el menú de mods: si el mod no trae `pack.png` ni `pack.json` de Psych, usa `_polymod_icon.png` (de cualquier tamaño: se ajusta solo a 150x150, sin deformarse) y el `title` y la `description` de `_polymod_meta.json`. Si tiene `pack.png`, gana ese.
- **Semanas** (`data/levels/*.json`): salen en Story Mode y Freeplay, con el título y el color del level. En Story Mode se ven como en V-Slice: con su fondo (un color o un dibujo), sus props bailando, los nombres de las canciones de cada dificultad y los dibujos de las dificultades propias (`storymenu/difficulties/<dificultad>.png`). Solo se eligen las dificultades que están en todas las canciones de la semana; en Freeplay, cada canción muestra las suyas.
- **Créditos**: los `contributors` de `_polymod_meta.json` salen en el menú de créditos, con lo que hizo cada uno. Enter abre su página si la trae.
- **Canciones** (`data/songs/<canción>/<canción>-metadata.json` y `-chart.json`): todas las dificultades, cambios de BPM, cámara (`FocusCamera`) y tipos de nota comunes.
- **Variaciones**: Erect y Nightmare se suman como dificultades de la canción normal; los mixes que repiten dificultades (Pico Mix, BF Mix...) salen aparte en Freeplay con su nombre.
- **Variaciones de una canción del juego**: si el mod solo trae, por ejemplo, un Erect o un Pico Mix de 2hot, cada una sale en Freeplay con su nombre. Los escenarios Erect y los personajes del juego que Psych no tiene (`bf-dark`, `nene-christmas`...) se cambian por el más parecido.
- **Audio** con los nombres de V-Slice: `Inst.ogg`, `Inst-erect.ogg`, `Voices-bf.ogg`, `Voices-dad-erect.ogg`, `Voices-pico-pico.ogg`...
- **Eventos**: `PlayAnimation`, `ScrollSpeed` (también de un lado solo, con `strumline`, y con curvas), `ZoomCamera` (también con `easeDir`), `SetCameraBop`, `SetHealthIcon`, `SetTargetBopSpeed` y `Subtitles` (la letra abajo de la pantalla). Los demás llegan a `onEvent` de los scripts con el valor en JSON.
- **Cambios de personaje**: V-Slice no trae un evento para eso y cada mod usa el suyo, casi siempre el `ChangeCharacter` de NebulaStellaNova (`{"character": "dad", "newchar": "finn-sword"}`). SKEngine lo convierte al "Change Character" de Psych: los personajes se cargan al empezar y cambian en su lugar del escenario, con su ícono. También entiende nombres parecidos (`SetCharacter`, `SwitchCharacter`, `Change Character`...) con `character`/`char`/`target` y `newchar`/`id`/`to`.

### Personajes y escenarios de V-Slice (fase 2)

Si un personaje o un escenario no existe en Psych, SKEngine usa el de V-Slice:

- **Personajes** (`data/characters/<id>.json`): `sparrow`, `multisparrow`, `packer`, `animateatlas` y `multianimateatlas` (los atlas de Adobe Animate, también mezclados con sparrow). Las animaciones, sus offsets (que en V-Slice crecen con la escala), `flipX`, `scale`, `singTime`, `danceEvery`, el ícono, el color de la barra de vida y los offsets de cámara funcionan como en V-Slice.
- **Escenarios** (`data/stages/<id>.json`): los props (imagen, color sólido, `sparrow`, `packer` o `animateatlas`) con su posición, escala, scroll, alpha, ángulo, color, blend, `flipX`/`flipY` y animaciones. Los que tienen `danceEvery` bailan con la canción. Los personajes quedan parados en su lugar (el centro de abajo, como en V-Slice), con la escala, el scroll, el alpha y los offsets de cámara del escenario, y todo se ordena por `zIndex`. También el zoom (`cameraZoom`).
- Los props con nombre se pueden usar desde Lua y HScript (`getProperty('bg.alpha')`), y desde los módulos con `getNamedProp`. El `refresh()` de los módulos ordena el escenario por `zIndex` sin mover el HUD.
- **Game over**: si el jugador tiene `firstDeath`, `deathLoop` y `deathConfirm` (como en V-Slice), el game over usa al mismo personaje, en el mismo lugar y con el mismo tamaño. La cámara va a donde dice su `death` (`cameraOffsets`, `cameraZoom` y `preTransitionDelay`).
- **Festejos de GF y Nene**: si el personaje tiene animaciones `combo50`, `combo200`... las hace al llegar a ese combo, y las `drop70`... al perderlo.
- Los archivos que el mod guarda en `shared/` (por ejemplo `shared/images/characters/...`) se encuentran solos. Las imágenes del juego base que en V-Slice tienen otro nombre (A-Bot, los números del combo, el "ready, set, go"...) también.

Los atlas de Adobe Animate se dibujan con [flixel-animate](https://github.com/MaybeMaru/flixel-animate) de **MaybeMaru** (licencia MIT, incluido en `source/flux/vendor/flixelanimate`), el mismo que usa V-Slice.

### Skins de notas, diálogos y las carpetas de la 0.9

- **Skins de notas** (`data/notestyles/<id>.json`, el `noteStyle` de la canción): las notas, las largas, los receptores, los splashes, el "ready, set, go", las calificaciones y los números del combo. Lo que el estilo no dice sale de su `fallback`. Un tipo de nota puede usar otro estilo (`super('mi-nota', 'Mi nota', 'otro-estilo')`).
- **Mods que solo cambian las notas del juego** (`shared/images/notes.png`, `noteStrumline.png`...): funcionan en todas las canciones, también en las de Psych que no tengan su propia skin. Las Hurt Note se siguen viendo como siempre, para que no se confundan.
- **Diálogos** (`data/dialogue/conversations`, `boxes` y `speakers`): un script los empieza con `PlayState.instance.startConversation('id')`. Enter, espacio o un clic pasan la línea, y Esc salta todo. Las clases `extends Conversation`, `DialogueBox` y `Speaker` reciben `onDialogueStart`, `onDialogueLine`, `onDialogueCompleteLine`, `onDialogueSkip` y `onDialogueEnd`.
- **Las carpetas nuevas de V-Slice 0.9**: `gameplay/songs/`, `gameplay/characters/`, `gameplay/stages/`, `gameplay/notestyles/`, `gameplay/dialogue/`, `ui/story-mode/levels/` y `ui/shaders/`. También las rutas enteras (`Paths.image('gameplay/characters/mi-pj/mi-pj')`), las que van desde la carpeta de cada cosa (`"assetPath": "mi-pj"`), los parches en `_merge/gameplay/...` y los archivos del juego con su nombre nuevo.

### Scripts de canciones, escenarios y personajes (`.hxc`)

SKEngine también corre las clases que hacen `extends Song`, `extends Stage` y `extends SparrowCharacter` (o `MultiSparrowCharacter`, `PackerCharacter`, `AnimateAtlasCharacter`, `MultiAnimateAtlasCharacter` y `BaseCharacter`):

- Reciben los eventos en el orden de V-Slice: módulos, canción, eventos del chart, tipos de nota, escenario y personajes.
- **Canciones**: `onSongLoaded`, `onCountdownStart` (se puede cancelar para mostrar un video, y la canción empieza cuando el script pone `isInCountdown = true`), `onSongEnd`, `onSongRetry`...
- **Escenarios**: `buildStage`, `addCharacter`, `getNamedProp`, `getBoyfriend`, `refresh`...
- **Personajes**: `playAnimation`, `playSingAnimation`, `dance`, `onAnimationFinished`, `onAnimationFrame`, `onNoteHit`, `set_alpha`... con `super.algo()` para llamar al original. También los que usan Lua o Psych con `playAnim` pasan por el script.
- **Semanas** (`extends Level`): `getSongs`, `getTitle`, `getSongDisplayNames(dificultad)`, `getDifficulties`, `isUnlocked`, `isVisible`, `buildBackground`, `getBackgroundColor` y `buildProps`. Si una función falla, se avisa y la semana sigue como dice su JSON. Desde otros scripts, `LevelRegistry.instance.fetchEntry('mi-semana')`.
- Una clase puede heredar de otra de un `.hxc` (`class PicoDark extends PicoBase`) y usar sus propios `enum`. Las que heredan de una clase de los archivos del juego base que no viene en el mod (`extends PicoPlayerBaseCharacter`) cuentan como personajes.
- Los valores por defecto de las funciones (`volume:Float = 1`) y los argumentos que faltan funcionan como en Polymod.
- De los efectos de V-Slice: `DropShadowShader`, `TextureSwap`, `AdjustColorShader`, `HSVShader`, `WiggleEffectRuntime`, `GaussianBlurShader`, `ABotVis`, `RetroCameraFade`, `IntervalShake`, `FunkTrail` y `Sequence`. Y el `FlxAtlasSprite` de los V-Slice viejos.

### Mods que cambian el juego base (`_merge` y `_append`)

Muchos mods de V-Slice no traen canciones: cambian las del juego. SKEngine los usa así:

- **Un mod de V-Slice sin canciones propias funciona en todas las canciones** (un botplay, una skin...). Uno con canciones solo se usa en las suyas, como los de Psych.
- **`_merge/data/.../<archivo>.json`**: los cambios de JSON Patch (`add`, `replace`, `remove`, `move`, `copy`, `test`, también con rutas JSONPath) sobre el archivo del juego o de otro mod. **`_append/data/.../<archivo>.json`**: los campos que reemplaza o suma.
- Funciona también con las canciones y personajes de Psych: si el mod cambia a los personajes de una canción del juego (`playData/characters/player`), SKEngine los pone; y si solo cambia los dibujos de un personaje (`shared/images/characters/bf/...`), SKEngine arma el personaje con las animaciones de ese atlas.
- **`_merge/scripts/...hxc`**: `@:merge_combine`, `@:merge_insert(n)`, `@:merge_add` y `@:merge_override` cambian las clases de otro mod. Si la clase es del juego base (que no es de código abierto), corre sola con lo que trae el mod.

### Opciones de los mods de V-Slice

Lo que un módulo agrega al menú de opciones de V-Slice (`OptionsState`, `PreferencesMenu`: casillas, números, porcentajes, listas y páginas) sale en **Opciones > V-Slice Mods**.

Todavía no: los brillos de las notas largas (`holdNoteCover`), los scripts del Freeplay y de la selección de personaje, y las escenas nuevas de la 0.9 (`Cutscene`, `CutsceneQueue`). Para desactivar todo lo de V-Slice, comenta `FLUX_VSLICE` en `Project.xml` (el ícono y el nombre en el menú de mods se siguen viendo).

Probado con Reimaginated (Guilherme, Felix y Fan De FNF), Configurable Animations (Fan De FNF), el botplay de snezhok174 y Kai0903, Bambi Covers, los Girlfriend Mixes, VS AGOTI Old (con sus diálogos), EVIL B01-K1LL3R, 2hot Erect, el port de VS Herobrine (sus corazones, el chat, los modcharts, el esquive, las semanas y los créditos) y una plantilla de la 0.9.

El detector es de SKEngine. La idea de leer así los mods de V-Slice viene de [Vortex Engine](https://github.com/VeritonR/Vortex-Engine), de **VeritonR**: ¡gracias!

## Módulos de V-Slice (`.hxc`, fase 5)

SKEngine carga las clases de los `.hxc` que hacen `extends Module`, igual que el `ModuleHandler` de V-Slice, los tipos de nota (`extends NoteKind` o `ScriptedNoteKind`) y los eventos del chart con script (`extends SongEvent` o `ScriptedSongEvent`). Los menús propios (`extends MusicBeatSubState`) los crea otro script con `new MiMenu(...)` y los abre con `openSubState`, como en V-Slice. Busca en todos los mods activos al abrir el juego, y otra vez si cambias los mods activos. Esas clases funcionan en cualquier menú y en las canciones, y reciben los mismos eventos que en V-Slice:

- En todo el juego: `onCreate`, `onDestroy`, `onUpdate`, `onStateChangeBegin`/`End`, `onSubStateOpenEnd`/`CloseEnd` y `onFocusLost`/`Gained`.
- En las canciones: `onSongLoaded`, `onCountdownStart`/`Step`/`End`, `onSongStart`, `onSongEnd`, `onNoteIncoming`, `onNoteHit`, `onNoteMiss`, `onNoteGhostMiss`, `onSongEvent`, `onBeatHit`, `onStepHit`, `onPause`, `onResume` y `onGameOver`.

Un tipo de nota recibe los eventos de las notas de su tipo (`onNoteHit`, `onNoteMiss`, `onNoteIncoming`...) y los demás de la canción. Lo que pone en `super(...)` también funciona: con `noanim` el personaje no canta esas notas (por ejemplo, para que las cante otro desde el script), el sufijo va a la animación y `scoreable = false` hace que no den puntaje. Así funcionan las notas de Morty de Schwifty (Rick and Morty).

Un evento con script hace `super('IdDelEvento')` y cuando la canción llega a un evento con ese id, SKEngine llama a su `handleEvent(data)` (`data.getFloat('duration')`, `data.getString('target')`, `data.value`...). Mientras la canción tenga eventos de ese tipo, también recibe los eventos de la canción (`onSongLoaded`, `onPause`...), como en V-Slice. Si el evento es uno que SKEngine ya hace solo (`ZoomCamera`, `SetCameraBop`, `Subtitles`, `SetHealthIcon`, `SetTargetBopSpeed`, `PlayAnimation`), se usa el de SKEngine. Probado con los eventos de VS Nonsense (`BlackSquare`, `FlashCam`, `ShakeCam`, `SkillCheck`) y de Applecore (`ChangeStage`, `ChangeCharacters`, `ShowImageEvent` y el flash de cámara).

**Cambiar de escenario a mitad de canción** funciona como en V-Slice: `PlayState.instance.remove(currentStage)`, `PlayState.instance.currentStage = StageRegistry.instance.fetchEntry('otro')`, `currentStage.buildStage()`, `PlayState.instance.add(currentStage)` y `currentStage.addCharacter(personaje, CharacterType.BF)`. Los props del escenario viejo se van, los del nuevo quedan en el mismo lugar del juego ordenados por `zIndex` con los personajes, y la cámara toma el zoom (`resetCameraZoom()`) y los offsets del escenario nuevo. Por ahora entre escenarios de V-Slice (`data/stages/<id>.json`).

Con `event.cancel()` se frena lo que haría Psych: un golpe o un fallo no cuentan, una pausa o una muerte no pasan, y un evento no se ejecuta. Eso último solo vale para el efecto del evento: los demás scripts igual lo reciben.

Los nombres de V-Slice se traducen a Psych. Por ejemplo, `PlayState.instance` es el de Psych, y `state.playerStrumline` (`getNotesMayHit`, `hitNote`, `playStatic`...), `state.currentStage.getBoyfriend()`, `state.vocals.playerVolume`, `currentSong.validScore`, `currentSong.difficulties.get(variación).get(dificultad)` y `currentChart` (`stage`, `characters.player`, `songArtist`, `getStartingBPM()`...) funcionan. También funcionan en las notas `note.hasBeenHit`, `note.kind`, `note.noteData.getDirection()` y `note.noteData.getMustHitNote()`, y además `sprite.zIndex`, `Save.instance.modOptions`, `ModStore`, `Conductor.instance`, `Paths`, `FunkinSprite`, `Highscore.tallies`, `Scoring` y `Constants`. `Assets.getText(Paths.frag('x'))` (de `funkin.Assets` o de `openfl.utils.Assets`) lee los archivos del mod, como hace Polymod en V-Slice. Para personajes: `CharacterDataParser.fetchCharacter`/`listCharacterIds`/`parseCharacterData`, `new SparrowCharacter('id')` (y los otros tipos), `currentStage.addCharacter(personaje, CharacterType.OTHER)` (un personaje más que baila con la canción) o con `BF`/`DAD`/`GF` (reemplaza al de Psych), `currentStage.getCharacter(id)`, `getBoyfriendPosition()`, `remove`, `character.initHealthIcon`, `character.characterOrigin` y `PlayState.instance.songEvents`. También `FlxTweenUtil`, `FunkinMemory`, `PolymodErrorHandler.showAlert`, `import flixel.util.FlxColor` (`FlxColor.BLACK`, `FlxColor.fromRGB(...)`...), `animation.onFinish.add(...)` / `onFrameChange` de Flixel nuevo y los imports que V-Slice pone solos (`Paths`, `Assets`, `Preferences`, `Constants` y `FlxG`). En el menú de pausa, un módulo puede agregar opciones propias con `currentMenuEntries` y `clearAndAddMenuEntries()`, y `ReflectUtil.getClassNameOf()` da los nombres de V-Slice (`funkin.play.PauseSubState`, `funkin.play.PlayState`...). También funcionan `FlxKey.F1` y `FlxInputState` (`FlxG.keys.checkStatus(tecla, FlxInputState.JUST_PRESSED)`), `healthBar.createFilledBar(...)` (los colores por defecto de V-Slice quedan como los de los personajes), `PlayState.instance.exit()` y `HSVShader`: en un sprite es un shader de verdad, y en las notas y receptores de Psych cambia sus colores. Como en V-Slice, los receptores ya existen en `onSongLoaded` y en `onCountdownStart`. De las filas de flechas (`playerStrumline` y `opponentStrumline`) funcionan `x`, `y`, `width`, `height` (con las medidas de V-Slice), `isDownscroll`, `scrollSpeed` (una velocidad para cada lado), `cameras`, `fadeInArrows()`, `getByIndex()`, `getByDirection()`, `mayGhostTap()` y `killNote()`. De `PlayState.instance`, también `healthBarBG`, `scoreText`, `noteStyle`, `currentSongLengthMs`, `tweenScrollSpeed()` y `ghostNoteMiss()`. Y además `Preferences` (leer y cambiar), `Save.instance.options`, `Save.instance.hasBeatenSong()`/`hasBeatenLevel()` y `CreditsDataHandler.CREDITS_DATA`.

Probado con el botplay de snezhok174 y Kai0903: la opción "Enable Botplay" aparece en la pausa, el bot pega todas las notas (también los sustains), no pega las notas de daño y, como en V-Slice, la puntuación no se guarda si usaste el bot. Su esquive automático para los mods de QT se probó con un módulo de prueba.

También con Specter Client (V-Slice 0.8.7): "Specter Client" aparece en la pausa y abre su menú, y funcionan el bot (probado en los modos GOOD y MAXIMUM), el timeBar, los colores de las notas, los atajos de teclado (Binds), Health Drain y All Notes SICK.

Límites por ahora:
- Se usan los módulos, los tipos de nota, los eventos, las canciones, los escenarios y los personajes (y los de Dave Engine, ver abajo). Las demás clases (`extends Level`, `NoteStyle`, `Cutscene`...) se ignoran con un aviso en la consola.
- Lo que SKEngine todavía no tiene no rompe el módulo: el `.hxc` carga igual, la consola dice qué falta y esas partes no hacen nada.
- Los errores de un módulo salen en la consola y, si estás jugando, en pantalla, con el archivo y la línea. El mismo error se muestra 3 veces como máximo.

Necesita RuleScript (`RULESCRIPT_ALLOWED`). Para desactivar los módulos, comenta `FLUX_VSLICE_SCRIPTS` en `Project.xml`.

## Mods de LuaSlice (`.lua` y `.luag`)

[LuaSlice](https://github.com/Fla-man-Max/LuaSlice) es el fork de V-Slice con Lua de **Fla-man-Max**. SKEngine corre los scripts de Lua de sus mods con la API de LuaSlice: pon el mod (la carpeta con `_polymod_meta.json`) en `mods/` y actívalo. La API de Lua y sus ayudantes están adaptados del código de LuaSlice (licencia Apache 2.0); gracias a Fla-man-Max.

- **`.lua`**: cada script tiene sus propias variables (las globales se leen por detrás). **`.luag`**: comparten las variables globales.
- **En las canciones**: `global.lua(g)` (en el mod o en `scripts/`), `scripts/*.lua(g)`, `scripts/lua/`, `scripts/luag/`, `scripts/pause/`, los de la canción (`scripts/<canción>.lua(g)`, `scripts/song-<canción>.lua(g)`, `songs/<canción>/`, `data/songs/<canción>/`, `gameplay/songs/<canción>/`, `scripts/songs/<canción>/`), los del escenario (`scripts/stage-<id>`, `scripts/stages/<id>`, `stages/<id>`) y los de los personajes (`scripts/characters/<id>`). Se cargan de todos los mods de LuaSlice activos.
- **En los menús**: `scripts/menu` (menú principal), `scripts/freeplay` (`onFreeplayCreate`/`Update`/`Close`), `scripts/story` (`onStoryCreate`/`Update`/`Close`), `scripts/options` y `<Clase>.luag` (por ejemplo `MainMenuState.luag`, en el mod, en `scripts/` o en `scripts/states/`).
- **Funciones**: `onCreate`, `onUpdate(elapsed)`, `onBeatHit(beat)`, `onStepHit(step)`, `onSectionHit`, `onDestroy`, `onReload`, `onFocusGained`/`Lost` y los eventos de V-Slice como tablas (`onEvent(tipo, datos)`, `onNoteHit(event)`, `onNoteMiss`, `onNoteIncoming`, `onSongEvent`, `onCountdownStart`, `onSongStart`, `onPause`, `onGameOver`...). Se llaman primero las de los `.luag` y después por prioridad (`script.setPriority`). `cancelEvent()` cancela el evento como un módulo `.hxc`. Si una función falla, se avisa (con el traceback en la consola) y no se vuelve a llamar.
- **API**: `getProperty`/`setProperty` con los nombres de V-Slice (`boyfriend.x`, `camGame.zoom`, `playerStrumline`, `currentStage`...), `addSprite`, `makeSolidSprite`, `addText`, `tween`, `runTimer`, `playSound`, `playMusic`, cámaras (`cameraFlash`, `tweenCameraZoom`, `setCameraFollow`...), `setHealth`, `addScore`, `getTallies`, `setBotplay`, flechas (`setStrumlineAlpha`...), shaders (`createShader`, `applyShader`...), `jsonParse`, archivos, teclas, `require` y los ayudantes de Lua (`sprite.create`, `tween.to`, `timer.after`/`every`, `song.atBeat`, `event.on`, `task.run`/`task.wait`, `save.get`/`set`, `options.page`, `LuaSlice.api.list()`...). También las funciones de Psych que trae LuaSlice (`makeLuaSprite`, `makeGraphic`, `doTweenAlpha`, `makeLuaText`...).
- **Opciones**: las páginas de `scripts/options` (`options.page`, `addLuaCheckbox`, `addLuaNumber`, `addLuaEnum`) aparecen en el menú de opciones con su título; al cambiar algo se llama a `onLuaOptionChanged(página, clave, valor)`.
- **`.luap` y `.luapg`**: Lua de Psych (la API de siempre) en las carpetas de LuaSlice: `*.luapg` en el mod o en `scripts/` y `scripts/*.luap` (todas las canciones), `data/<canción>/`, `data/songs/<canción>/` y `songs/<canción>/` (esa canción), `stages/<id>.luap`, `characters/<id>.luap`, `custom_notetypes/<tipo>.luap` y `custom_events/<evento>.luap`.

En un mod de LuaSlice, Psych y los `.luag` de SKEngine no cargan sus `.lua`/`.luag`. Si tu mod tiene `_polymod_meta.json` pero sus `.lua` son de Psych, pon `"luaslice": false` en el `_polymod_meta.json`. Los menús propios de LuaSlice (`createLuaMenu`, el menú de pausa con Lua) y `changeStage` todavía no están: avisan una vez y devuelven `false`.

Necesita Lua (`LUA_ALLOWED`) y los módulos de V-Slice (`FLUX_VSLICE_SCRIPTS`). Para desactivarlo, comenta `FLUX_LUASLICE` en `Project.xml`.

## Modcharts (FunkinModchart)

SKEngine trae [FunkinModchart 1.2.5](https://github.com/TheoDevelops/FunkinModchart) (de TheoDevelops, licencia Apache 2.0, incluido en `source/flux/vendor/funkinmodchart`): efectos como los de NotITG en las flechas (`drunk`, `tipsy`, `reverse`, `rotate`, `beat`, `bounce`, `stealth`...), que cambian en el beat que quieras y con eases.

Usa el modchart en `onCreatePost` (o en `onCountdownStarted` si la canción empieza con un diálogo), porque necesita que las flechas ya existan. Ejemplo: [`docs/flux-examples/modchart.lua`](docs/flux-examples/modchart.lua).

| Función de Lua | Qué hace |
|---|---|
| `startModchart()` | Crea el modchart de la canción (las otras funciones también lo crean solas) |
| `addModifier(nombre, ?campo)` | Agrega un modificador: `'drunk'`, `'tipsy'`, `'reverse'`, `'transform'`... |
| `setPercent(nombre, valor, ?jugador, ?campo)` | Cambia el valor ahora (1 = 100%) |
| `getPercent(nombre, ?jugador, ?campo)` | Devuelve el valor |
| `setModifier(nombre, beat, valor, ?jugador, ?campo)` | Cambia el valor en ese beat |
| `easeModifier(nombre, beat, duración, valor, ?ease, ?jugador, ?campo)` | Lo lleva a ese valor con un ease (`'linear'`, `'quadOut'`, `'sineInOut'`...); la duración es en beats |
| `addEaseModifier(nombre, beat, duración, valor, ?ease, ?jugador, ?campo)` | Igual, pero suma al valor que tenga |
| `setAddModifier(nombre, beat, valor, ?jugador, ?campo)` | Suma al valor en ese beat |
| `modchartCallback(beat, 'función', ?campo)` | Llama una función de tu script en ese beat (recibe el beat) |
| `modchartRepeater(beat, duración, 'función', ?campo)` | Llama esa función en cada frame durante la duración |
| `aliasModifier(nombre, otroNombre, ?campo)` | Le pone otro nombre a un valor |
| `addPlayfield()` | Agrega otro grupo de flechas (devuelve su número). Los modificadores agregados antes no pasan al nuevo. Con `x, y, z` es el de Modcharting Tools (ver abajo) |
| `setModchartConfig(opción, valor)` | Cambia una opción de `modchart.Config` (por ejemplo `'RENDER_ARROW_PATHS'`) |

`jugador`: `0` es el oponente, `1` el jugador y `-1` (o nada) los dos. `campo`: el grupo de flechas, `-1` (o nada) es todos.

En los otros lenguajes (`.hx`, `.hxs`, `.ss`, `.rhx`, `.nx`...), `startModchart()` devuelve el `Manager` de FunkinModchart para usarlo directo, como en su [documentación](source/flux/vendor/funkinmodchart/DOC.md):

```haxe
function onCreatePost() {
	var modchart = startModchart();
	modchart.addModifier('drunk');
	modchart.ease('drunk', 8, 4, 1, FlxEase.quadOut); // beat 8, dura 4 beats, llega a 100%
}
```

Las opciones de `modchart.Config` (en los `.hxs` también como `ModchartConfig`) son globales: si cambias una, vuelve a ponerla como estaba en `onDestroy`. Para desactivar los modcharts, comenta `MODCHARTS_ALLOWED` en `Project.xml`.

### Modcharts de Modcharting Tools (SKModChart)

SKEngine también juega los modcharts hechos con [Modcharting Tools](https://github.com/TheZoroForce240/FNF-Modcharting-Tools) (el de los mods de Psych 0.6.3 y 0.7) gracias a [SKModChart](https://github.com/darnellpsych-funkin/FluxModChart), el add-on de modcharts de SKEngine (incluido en `source/flux/vendor/skmodchart`). Hace las mismas cuentas que Modcharting Tools y FunkinModchart dibuja las flechas y las notas con esas posiciones (las notas largas, curvas). No hay que cambiar nada del mod:

- **`modchart.json`** en `data/<canción>/` (o `modchart-<dificultad>.json`): se carga solo, con sus modificadores, eventos `set`/`ease` (y sus repeticiones), playfields y los modificadores propios de `customMods/*.hx`.
- **Lua**: `startMod`, `setMod`, `setSubMod`, `setModTargetLane`, `setModPlayfield`, `addPlayfield(x, y, z)`, `removePlayfield`, `set`, `ease`, `tweenModifier`, `tweenModifierSubValue`, `setModEaseFunc` y la función `onModifierComplete(tag)`. Extras de SKEngine: `getMod(nombre)`, `getSubMod(nombre, sub)` y `setModchartingToolsVersion(versión)`.
- **HScript y los otros lenguajes**: lo mismo, con `set` y `ease` llamados `setModValue` y `easeModValue` (como en Psych 0.7), las clases (`PlayfieldRenderer`, `Modifier`, `NotePositionData`...) y `game.playfieldRenderer.modifiers.get('nombre').noteMath = function(...)`.
- **Más de 240 modificadores**: los de Modcharting Tools y los de los forks de EdwhakKB y Glowsoony. Como algunos forks cambiaron las cuentas, `setModchartingToolsVersion('original')` (Modcharting Tools 1.0.1, Psych 0.6.3), `'edwhak'` (la de siempre, Psych 0.7) o `'glow'` (el de Glowsoony) elige cuáles usar; también `"mtVersion"` en el json.

```lua
function onCreatePost()
	startMod('reverse', 'ReverseModifier', '', -1)
	startMod('drunk', 'DrunkXModifier', 'player', -1)
	ease(16, 2, 'expoOut', [[
		1, reverse,
		1.5, drunk,
		4, drunk:speed
	]])
end
```

Ejemplo completo: [`docs/flux-examples/modcharting-tools/`](docs/flux-examples/modcharting-tools) (un `modchart.json`, un modificador propio y lo mismo en Lua). Todos los detalles en el [README de SKModChart](https://github.com/darnellpsych-funkin/FluxModChart). Para desactivarlo, comenta `SKMODCHART_ALLOWED` en `Project.xml`.

## 3D (FoxLite)

SKEngine trae [FoxLite 0.3.0](https://github.com/dwdvIl/foxlite) (el motor 3D para HaxeFlixel de dwdvIl, licencia MIT, incluido en `source/flux/vendor/foxlite`): modelos `.glb`, `.gltf` y `.obj`, animaciones, luces, sombras, cielo y niebla.

En Lua (y con los mismos nombres en los demás lenguajes, donde además devuelven el objeto):

```lua
function onCreate()
    make3DScene('escena')                                     -- la escena, con su cámara
    set3DSky('escena', 'cielo')                               -- images/cielo.png (panorámica), o un color: '87CEEB'
    make3DPlane('piso', 'escena', 30, 30, 'pasto', 8)         -- images/pasto.png, repetida 8 veces
    make3DModel('casa', 'escena', 'casa', 0, 0, -4, 1.5)      -- models/casa.glb en x, y, z, con su tamaño
    make3DModel('zorro', 'escena', 'zorro', -2, 0, 0)
    play3DAnimation('zorro', 'Run', true)
    make3DSprite('bf3d', 'escena', 'boyfriend', 2, 1.5, 0, 1) -- BF adentro de la escena, de 2 de alto
    add3DLight('sol', 'escena', 'sun', 'FFFFFF', 0.8, -50, 30, 0, true) -- con sombras
    set3DCamera('escena', 0, 2, 7, -8)                        -- x, y, z y los ángulos
    addLuaSprite('escena', false)                             -- atrás de los personajes
    setProperty('boyfriend.visible', false)                   -- el 2D: queda el de la escena
end

function onBeatHit()
    startTween('giro', 'casa', {angleY = curBeat * 90}, 0.3, {ease = 'quadOut'})
end
```

- **Medidas:** las del 3D, no píxeles: `y` es para arriba, y la cámara mira para el lado de las `z` negativas. Los ángulos van en grados.
- **Funciones:** `make3DScene(nombre, ancho, alto)`, `make3DModel(nombre, escena, archivo, x, y, z, tamaño)`, `make3DCube(nombre, escena, ancho, alto, largo, color o imagen, repetir)`, `make3DPlane(nombre, escena, ancho, largo, color o imagen, repetir, 'y')` (`'y'` es un piso; `'z'` y `'x'`, paredes), `make3DSprite(nombre, escena, sprite, alto, x, y, z, con luz)`, `make3DGroup(nombre, escena, x, y, z)`, `add3DLight(nombre, escena, tipo, color, fuerza, x, y, z, sombra)` (`sun`, `point`, `spot` o `area`; en `sun`, los tres números son sus ángulos), `set3DCamera(escena, x, y, z, ánguloX, ánguloY, ánguloZ, fov)`, `set3DCameraTarget(escena, x, y, z)`, `set3DPosition`, `set3DAngle`, `set3DScale`, `set3DColor`, `set3DTexture(objeto, imagen, repetir)`, `set3DAmbient(escena, color)`, `set3DFog(escena, color, desde, hasta)`, `set3DSky(escena, color o imagen)`, `play3DAnimation(objeto, animación, repetir, velocidad, al revés)`, `stop3DAnimation`, `get3DAnimations` y `remove3DObject`.
- Cada objeto queda como variable con su nombre: sirven `setProperty('casa.x', 3)`, `doTweenX`, `startTween`, `setProperty('casa.visible', false)`... La cámara de la escena es `escena.view` (`setProperty('escena.view.fov', 80)`), y la escena es un sprite (`alpha`, `cameras`, shaders).
- `add3DScene(escena, adelante)` agrega la escena al juego igual que `addLuaSprite`, y también sirve en los menús. Puede haber varias.
- Si anda lento, `make3DScene('escena', 640, 360)` dibuja con menos píxeles.
- Las imágenes pueden ser del mod o del juego (también las de la semana, como `phillyStreets/phillySkybox`), y los colores pintados en los vértices de un `.glb` (Vertex Paint en Blender) se ven: sirven para dejar la luz pintada en el modelo y que ande más rápido.
- También es para placas de video viejas (OpenGL 3.1 o 2.1). Si la placa no puede con un shader, el error sale en la pantalla.
- **Con las clases de FoxLite** (para todo lo demás): `import foxlite.FoxScene;`, `import foxlite.loaders.FoxGLTFLoader;`... en `.hx`, `.hxs`, `.rhx`, `.flux`, `.luau` y los `.hxc` de V-Slice. En `.ss` y `.nx`, las listas de opciones como `FoxBlendMode` van con `importClass('foxlite.material.FoxBlendMode')`.
- Los personajes con atlas de Adobe Animate todavía no se pueden poner adentro de la escena.

**Formas**: `make3DShape(nombre, escena, forma, ancho, alto, color o imagen, repetir, lados)`, con `'sphere'`, `'cylinder'`, `'cone'`, `'torus'` o `'capsule'`.

**Física**: gravedad, un piso, y cajas y pelotas que chocan y rebotan. Es propia de SKEngine y anda también en el celular.

```lua
add3DPhysics('escena', 9.8, 0)                    -- cuánto cae todo, y la altura del piso (false: sin piso)
make3DShape('pelota', 'escena', 'sphere', 1, 1, 'FF3030')
set3DPosition('pelota', 0, 5, 0)
add3DBody('pelota', 1, 0.7)                       -- cuánto pesa y cuánto rebota
add3DBody('pared', 0)                             -- con 0 queda fija: los demás chocan con ella
push3D('pelota', 2, 5, 0)                         -- un golpe; set3DVelocity cambia la velocidad

function on3DHit(a, b, fuerza)                    -- algo chocó ('floor' es el piso)
    if a == 'pelota' and is3DGrounded('pelota') then playSound('golpe') end
end
```

**Sin escena**: `tilt3D('giro', 'boyfriend', ánguloX, ánguloY, z)` gira en 3D, con perspectiva, a un personaje, un texto o cualquier sprite. Queda como variable: `startTween('t', 'giro', {angleY = 360}, 2, {})`. También tiene `shade` (cuánto se oscurece al girar), `distance` (con menos, la perspectiva se nota más), `pivotX` y `pivotY`. Lo más corto es `set3DAngle('boyfriend', 0, 40)`.

**Pisos, techos y paredes que se deforman con la cámara** ([parallaxLT](https://github.com/GO-Miles/parallaxLT)):

```lua
makeParallaxSprite('suelo', 'tablas', -200, 640)                          -- images/tablas.png
setParallax('suelo', 0, 0, 0.95, 0.95, 1.3, 1.1, 'horizontal')            -- el centro, y el scrollFactor de atrás y de adelante
addLuaSprite('suelo', false)
```

**En LuaJ**, todo eso se escribe con objetos:

```lua
local mundo = escena3D {fondo = '182848', camara = {0, 3, 9, mira = {0, 1, 0}}}
mundo:piso {ancho = 30, largo = 30, imagen = 'pasto', repetir = 8}
local pelota = mundo:pelota {0, 6, 0, color = '30FF60', masa = 1, rebote = 0.8}
pelota:empujar(0, 5, 0)
```

Está explicado en [el README de LuaJ](https://github.com/darnellpsych-funkin/luaj#3d). Ejemplo: [`mundo3d.luaj`](docs/flux-examples/mundo3d.luaj).

**El 3D de Codename Engine y T-Bar Engine** (Flx3D, con las clases de Away3D) anda encima de FoxLite, también en el celular: `import flx3d.Flx3DView;`, `import away3d.entities.Mesh;`... en `.hx`, `.hxs`, `.rhx`, `.flux`, `.luau` y `.luaj`.

- Están `Flx3DView` (con `addModel`), `FlxView3D`, `Flx3DCamera`, `Flx3DUtil`, `ObjectContainer3D`, `Mesh`, `Sprite3D`, `SkyBox`, las formas (`CubeGeometry`, `PlaneGeometry`, `SphereGeometry`, `CylinderGeometry`, `ConeGeometry`, `TorusGeometry`, `CapsuleGeometry`), `ColorMaterial`, `TextureMaterial`, `DirectionalLight`, `PointLight`, `StaticLightPicker`, `Camera3D`, `PerspectiveLens`, `OrthographicLens`, `Loader3D` y `Cast`, con los mismos nombres, medidas y valores.
- Los modelos pueden ser `.obj`, `.glb` y `.gltf` (los `.glb` tienen además `mesh.play('Animación')`). Los `.dae`, `.awd`, `.md2` y `.md5` hay que pasarlos antes con Blender.
- No están las sombras de Away3D, los efectos de los materiales (`addMethod`), los `Segment` ni los animadores. Si un script usa algo que falta, sale en la pantalla.
- Ejemplo: [`flx3d.hx`](docs/flux-examples/flx3d.hx).

Los cambios que SKEngine le hace a FoxLite están en `source/flux/vendor/foxlite/README.md`: si algo del 3D falla en SKEngine, el aviso es para SKEngine y no para FoxLite. Para desactivarlo, comenta `FEATURE_FOXLITE` en `Project.xml`.

## 3D con luces, reflejos y rayos (Flux3DRTXEngine)

[Flux3DRTXEngine](https://github.com/darnellpsych-funkin/Flux3DRTXEngine) es el motor 3D propio de SKEngine (de joaquinalonso, incluido en `source/flux/vendor/flux3drtx`): escenas con sombras, reflejos, niebla y resplandor, y un modo que calcula la luz con rayos en un shader común, sin una placa RTX. Los personajes del juego pueden hacer sombra y reflejarse en el piso.

```lua
function onCreatePost()
	if not makeRTXScene('escena') then return end      -- esta placa no puede: queda el escenario de siempre
	setRTXSky('escena', '05060F', '1A1030', '050508')
	makeRTXShape('piso', 'escena', 'floor', 40, 40, nil, '4A5264')
	setRTXMaterial('piso', {roughness = 0.1})
	setRTXMirror('escena', 0)                          -- el piso refleja
	addRTXLight('farol', 'escena', 'point', 'FF9040', 6, 2, 2, -1)
	followRTXCamera('escena', 700, 850)                -- copia la cámara del juego: el punto donde pisan los personajes
	reflectRTXSprite('reflejo', 'escena', 'boyfriend')
	addRTXScene('escena', false)                       -- atrás de los personajes
end
```

- **Ejemplo completo**, sin ninguna imagen: [`escenario-rtx.lua`](docs/flux-examples/escenario-rtx.lua). Todas las funciones están en [el README del motor](https://github.com/darnellpsych-funkin/Flux3DRTXEngine#en-un-script), y se llaman igual en los demás lenguajes, donde devuelven el objeto.
- **La calidad** la elige el jugador en Opciones > SK Options > Pantalla: Automática, Baja, Media, Alta, RTX o RTX Ultra. RTX necesita OpenGL 3.3 y una placa potente; si la placa no puede, la escena se ve sin los rayos.
- **Modelos**: `.glb`, `.gltf`, `.obj`, `.stl`, `.ply` y `.md2` en la carpeta `models/` del mod. **Imágenes**: las de siempre y también `.astc`, `.dds`, `.ktx`, `.ktx2`, `.pvr`, `.tga`, `.psd`, `.hdr`...
- **Con sus clases** (`import flux3drtx.flixel.RtxScene;`, `import flux3drtx.model.RtxMaterial;`...) en los HScript.
- FoxLite sigue estando: tiene física, `tilt3D` y las clases de Away3D. Las dos se pueden usar a la vez, cada una con sus escenas.

### Las notas en 3D

En **Opciones > SK Options > Pantalla > Notas en 3D** se eligen para todas las canciones: *Flechas 3D* o *Mis notas en 3D*, que recorta en 3D los dibujos de tu Note Skin (o la del mod). Funcionan con cualquier cantidad de teclas, para arriba y para abajo, y los modcharts de FunkinModchart, SKModChart y Modcharting Tools las mueven con profundidad de verdad.

Un mod también puede poner las suyas, y esas ganan:

```lua
function onCreatePost()
	makeRTXNotes('notas', {style = 'model', model = 'cristal', receptorModel = 'aro'}) -- models/cristal.glb y models/aro.glb
end
```

El ejemplo [`notas-3d.lua`](docs/flux-examples/notas-3d.lua) las combina con un modchart, y todas las opciones están en [el README del motor](https://github.com/darnellpsych-funkin/Flux3DRTXEngine#las-notas-en-3d). Mientras están, los `splashes` se cambian por chispas.

Para desactivar todo el motor, comenta `FLUX3DRTX_ALLOWED` en `Project.xml`.

## Charts de otros juegos (Moonchart)

Con [Moonchart 0.5.1](https://github.com/MaybeMaru/moonchart) (de MaybeMaru, licencia MIT, incluido en `source/flux/vendor/moonchart`), SKEngine juega charts de otros juegos sin convertirlos antes. Si una canción no tiene chart de Psych (ni de V-Slice), SKEngine busca en `data/<canción>/` y en `songs/<canción>/`:

| Formato | Archivos | Dificultades |
|---|---|---|
| osu!mania | `.osu` (solo de 4 teclas) | Una por archivo: la `Version` del `.osu` |
| Quaver | `.qua` (solo de 4 teclas) | Una por archivo: el `DifficultyName` |
| StepMania | `.sm` y `.ssc` (solo los charts `dance-single`) | Las del archivo: Beginner, Easy, Medium (o Normal), Hard, Challenge (o Expert) |
| Codename Engine | `charts/<dificultad>.json` y `meta.json` | Los nombres de los archivos de `charts/` |

Cómo agregar una canción:

1. Copia los archivos del chart a `mods/<tu mod>/data/<canción>/`. Para Codename, copia la carpeta de la canción completa a `mods/<tu mod>/songs/<canción>/`.
2. Agrega la canción a una semana (`weeks/*.json`) con esas dificultades en `"difficulties"`, por ejemplo `"Easy, Hard, Insane"`. Si el chart trae una sola dificultad, sirve para todas. Si falta una, Freeplay muestra cuáles trae el chart.
3. Audio: SKEngine usa el que pide el chart (`AudioFilename` de osu!, `AudioFile` de Quaver, `#MUSIC` de StepMania) o `Inst.ogg`, en `.ogg`, `.mp3`, `.wav`, `.flac` o `.mp4` (ver [Audio y videos](#audio-y-videos-de-los-mods)); si no está, prueba el mismo nombre en los otros formatos. En Codename se usan `song/Inst.ogg` y `song/Voices.ogg`.

- En osu!mania, Quaver y StepMania todas las notas son del jugador (esos juegos no tienen oponente). Los de Codename se leen aparte (ver [Mods de Codename Engine](#mods-de-codename-engine)).
- Las minas de StepMania y las `Hurt Note` son notas de daño. Los otros tipos de nota de Codename pasan con su nombre: se usa su script (`data/notes/<nombre>.hx`) o uno de `custom_notetypes/`.
- Para tenerlo como chart de Psych, abre la canción en el editor de charts (tecla 7) y guarda con Ctrl+S: se guarda al lado del original (`<canción>-<dificultad>.json`). Si estaba en `data/<canción>/`, la próxima vez SKEngine carga ese.
- SKEngine arregla dos cosas de Moonchart 0.5.1: el `AudioLeadIn` de osu! (adelantaba las notas) y los `.ssc` con varias dificultades (salían todas iguales).

Para desactivarlo, comenta `MOONCHART_ALLOWED` en `Project.xml`.

## Mods de Codename Engine

SKEngine carga mods hechos para [Codename Engine](https://github.com/CodenameCrew/CodenameEngine), **con sus scripts `.hx`**: copia la carpeta del mod a `mods/` tal cual.

| De Codename | En SKEngine |
|---|---|
| `songs/<canción>/charts/*.json`, `meta.json`, `events.json` | Charts, con todas sus `strumLines`: también las que tienen más personajes, otra cantidad de teclas o sus propias flechas |
| `songs/<canción>/song/` | `Inst`, `Voices`, las voces de cada `strumLine` y las de cada dificultad |
| `songs/<canción>/scripts/*.hx` (y `scripts/<dificultad>/`) | Scripts de la canción |
| `songs/*.hx` y `data/charts/*.hx` | Scripts que corren en todas las canciones |
| `data/stages/<nombre>.xml` y `.hx` | Escenarios y su script |
| `data/characters/<nombre>.xml` y `.hx` | Personajes y su script (también los hechos con Adobe Animate) |
| `data/events/<nombre>.hx` y `data/notes/<nombre>.hx` | Eventos y tipos de nota propios |
| `data/weeks/weeks/*.xml` (y el orden de `weeks.txt`) | Semanas en Story Mode y Freeplay; el ícono y el color salen del `meta.json` de cada canción |
| `images/game/notes/<nombre>.png`, `images/icons/<nombre>/icon.png` | Notas e íconos |

- **Personajes**: animaciones con `indices` (`"2..12,0,1"`), offsets, escala, `x`/`y`, `camx`/`camy`, `holdTime`, `flipX`, `icon`, `color`, `antialiasing`, `interval` y `gameOverChar`. Si un personaje se usa del otro lado (un oponente como jugador), se cambian izquierda y derecha como en Codename.
- **Escenarios**: `sprite`, `box`/`solid`, `boyfriend`/`girlfriend`/`dad`/`character` (con `camxoffset`, `camyoffset`, `scroll` y `alpha`), `high-memory`/`low-memory` (con "Low Quality"), `type="beat"` (baila en el beat, con `beatInterval` y `beatOffset`), `type="loop"`, `<property>`, `<use-extension>`, `zoom` y `startCamPosX`/`startCamPosY`. Cada sprite queda en las variables del juego con su nombre (`getProperty('bg')` en Lua).
- **Lo que el mod usa de fábrica**: si pide una imagen o un sonido que trae Codename y no está en el mod (`stages/limo/limoSunset`, `characters/bf`, `game/ready`, `pixel/gameOver`...), se usa el mismo de Psych. En una canción de Codename, el escenario y los personajes del mod reemplazan a los de Psych que se llaman igual.

### Scripts de Codename

Los corre hscript-improved, el lenguaje del propio Codename, con los nombres de su `PlayState`. Un script puede usar sin nada delante:

- **Personajes y flechas**: `dad`, `boyfriend`/`bf`, `gf`, `strumLines`, `playerStrums`, `cpuStrums` (con `members`, `notes`, `characters`, `onHit`, `onMiss`, `cpu`, `altAnim`...), `playAnim(nombre, forzar, 'LOCK')`, `playSingAnim`, `cameraOffset`, `getCameraPosition()`.
- **Juego**: `SONG.meta`, `curStep`, `curBeat`, `curMeasure` (y con `Float`), `health`, `maxHealth`, `songScore`, `misses`, `accuracy`, `combo`, `scrollSpeed`, `inst`, `vocals`, `canDie`, `gameOverSong`, `executeEvent(...)`, `add`/`insert`/`remove`.
- **Cámaras y pantalla**: `camGame`, `camHUD`, `camFollow`, `defaultCamZoom`, `defaultHudZoom`, `camZooming`, `camZoomingInterval`, `camZoomingStrength`, `curCameraTarget`, `healthBar`, `healthBarBG`, `iconP1`, `iconP2`, `scoreTxt`, `missesTxt`, `accuracyTxt`, y los sprites del escenario por su nombre.
- **Clases**: `FunkinSprite` (`addAnim`, `playAnim`, atlas de Animate), `FunkinText`, `CustomShader`, `Character`, `HealthIcon`, `Alphabet`, `Paths`, `Assets`, `Conductor`, `Options`, `CoolUtil`, `FlxBackdrop`, `FlxTween`, `FlxTimer`... `import funkin...` no hace falta, pero no molesta.
- **Entre scripts**: `public var` y `public function` las ven todos, `static var` no se borra al reiniciar la canción, e `importScript('data/scripts/algo')` carga otro.

Y estas funciones (las que llevan evento se cancelan con `event.cancel()`):

| Función | Cuándo |
|---|---|
| `create`, `postCreate`, `update(elapsed)`, `postUpdate(elapsed)`, `destroy` | Lo de siempre |
| `stepHit`, `beatHit`, `measureHit` | En cada paso, beat y compás (también los de la cuenta regresiva, que son negativos) |
| `onStartCountdown`, `onCountdown(event)`, `onPostCountdown`, `onSongStart`, `onSongEnd` | Empieza y termina la canción |
| `onPlayerHit`, `onDadHit`, `onNoteHit`, `onPostNoteHit`, `onPlayerMiss`, `onPostPlayerMiss` | Las notas: `event.character`, `direction`, `healthGain`, `score`, `animSuffix`, `preventAnim()`, `preventStrumGlow()`, `deleteNote`... |
| `onNoteCreation`, `onPostNoteCreation`, `onStrumCreation`, `onPreGenerateStrums`, `onPostGenerateStrums` | Para cambiar cómo se ven las notas y las flechas |
| `onEvent(event)` | Cada evento del chart: `event.event.name`, `params` |
| `onCameraMove(event)` | A dónde va la cámara (`event.position`, `event.strumLine`) |
| `onGamePause`, `onSubstateOpen`, `onSubstateClose`, `onGameOver(event)`, `onPostGameOver`, `onCharacterChange` | Pausa, game over y cambios de personaje |
| En el script de un personaje: `onPlayAnim`, `onPlaySingAnim`, `onDance`, `onTryDance`, `beatHit`... | Solo de él (`this` es el personaje) |

Todavía no van: los menús propios (`data/states/*.hx`), `data/global.hx`, la pausa y el game over con script (`PauseSubState.script`, `GameOverSubstate.script`), las cinemáticas con script o diálogo de Codename, los `ndlls`, y los personajes del menú del Story Mode en XML (se usan los de Psych con el mismo nombre, o BF y GF).

En una canción de Codename los eventos del chart los hace SKEngine como Codename. Si cambias los eventos en el editor de charts (tecla 7), mandan los del editor.

Para apagar solo los scripts, comenta `FLUX_CODENAME_SCRIPTS` en `Project.xml`; para apagar todo, `FLUX_CODENAME`. Los formatos, los nombres y cómo se comporta cada cosa son de Codename Engine, de CodenameCrew (licencia Apache 2.0).

## Mods de Dave Engine (VS Dave and Bambi Volume 1)

SKEngine carga mods hechos para [Dave Engine](https://github.com/T5mpler/VsDnB-Volume1) (Polymod): copia la carpeta del mod a `mods/` (lo que el mod tiene en `shared/` también se encuentra).

Los mods de fans usan los personajes y escenarios de VsDnB (`bf`, `gf`, `dave`...), así que también hace falta **VsDnB Volume 1 como mod**: copia lo que hay en `assets/preload/` del juego a `mods/VsDnB/`, `assets/shared/` a `mods/VsDnB/shared/` y `assets/songs/` a `mods/VsDnB/songs/`. Como Polymod, SKEngine busca los personajes, offsets, escenarios e imágenes de los scripts de Dave en todos los mods activos, así que el mod de fans encuentra el `bf` de VsDnB aunque estén en carpetas distintas. Para que también aparezcan los íconos de VsDnB en las canciones de otros mods, pon `"runsGlobally": true` en el `pack.json` de `mods/VsDnB/`. Probado con el mod de fans **3D Power** (WuffGaming).

- **Canciones**: `data/songs/<id>/<id>-metadata.json` y `<id>-chart.json`, con el audio en `songs/<id>/Inst.ogg` y `Voices.ogg`. Las notas de dirección 4-7 van del otro lado, como en Dave Engine, y los cambios de BPM (`timeChanges`) también pasan.
- **Variaciones**: cada `<id>-chart-<variación>.json` es una dificultad más (la normal es el chart por defecto).
- **Freeplay**: cada mod tiene su semana "<mod> (Dave Engine)" con sus canciones, y el ícono y el color del oponente.
- **Personajes**: `data/characters/<id>.json` + `scripts/characters/<id>.hxc` (`class X extends Character`) + los offsets de `data/offsets/<archivo>.txt` (el del oponente o el del jugador según para dónde mire). El script carga el sprite en `load()` y puede cambiar `update()`, `onCreate()`, `playDanceAnimation()`... Funcionan `skins` (la GF de cada jugador con `gfSkin` y el game over con `deathSkin`), `danceTypes = ['alternate']`, `altDanceSuffix` / `altSingSuffix`, `canDance` / `canSing`, `addCharAtlas`, las animaciones `-ease` y `-loop`, la escala, `globalOffset` y `cameraOffsets`. Si el personaje mira al revés (`nativelyPlayable`), LEFT y RIGHT se dan vuelta como en Dave.
- **Escenarios**: `data/stages/<id>.json` (zoom, y posición, scroll, zIndex y cámara de cada personaje) + `scripts/stages/<id>.hxc` (`class X extends Stage`) con sus `BGSprite` y `add()`. Los props y los personajes se ordenan por zIndex, y `PlayState.instance.gfOverride` cambia la GF. Los scripts reciben `onCreatePost`, `onUpdate`, `onBeatHit`, `onStepHit`, `onCountdownTick`, `onSongStart`, `onPlayerNoteHit`, `onOpponentNoteHit`, `onNoteMiss`, `onGhostNoteMiss`, `onPause`, `onResume`, `onGameOver`, `onCharacterAdd`...
- **Módulos** (`scripts/modules/`):
  - `class X extends SongModule` con `super('id', prioridad, 'cancion')` (o `'cancion', 'variacion'`) corre solo en esa canción. Se crea uno nuevo cada vez que empieza, antes del escenario y los personajes, como en Dave.
  - `class X extends Module` es global: recibe `onUpdate`, `onStateChange` y `onStateChangePost` en todos los menús, y los eventos de las canciones de Dave.
  - Los eventos van en el orden de Dave: los módulos globales, los de la canción (por prioridad), el escenario y los personajes. Cancelar `onSongEnd` o `onGameOver` hace que SKEngine no siga (el script se encarga).
- **Lo del PlayState de Dave** para los scripts:
  - Personajes: `game.switchDad` / `switchBF` / `switchGF` (con `reposition`), `Preloader.cacheCharacter` (los deja listos y ocultos, aunque se llame en `onCreate`), y `dadOverride` / `bfOverride`.
  - Juego: `ghostTapping` (forzarlo solo en esa canción) y `startCallback` / `endCallback`.
  - Cámara: `camGameZoom` / `camHUDZoom` (`timeSnap`, `zoomValue`, `canZoom`, `canWorldZoom`, `useSteps`), `crazyZooming`, `forceFocusOnChar`, `focusOnDadGlobal`, `ZoomCam` y `onCameraMove` / `onCameraMoveSection`.
  - Interfaz: `iconP1.char` / `iconP2.char`, `healthBar.updateColors(...)` y `healthBar.bar.createFilledBar(...)`, `timer` (la barra de tiempo de Psych), `dadStrums` / `playerStrums` (`strums`, `forEachStrum`, `forEachNote`) y `makeInvisibleNotes`. `scoreDisplay`, `missesDisplay` y `accuracyDisplay` son el texto del puntaje de Psych (allí va todo junto).
  - Utilidades: `SoundController`, `RuntimeShader`, `PlayStatePlaylist`, `Preferences`, `Cursor`, `SongModuleHandler` y `ModuleHandler`.
- **Textos** (`LanguageManager.getTextString('clave')`): las líneas `clave==texto` de `locale/<idioma>/textList.txt` de todos los mods activos, más los `_append/locale/...` (así un mod de fans agrega sus créditos). El idioma es el de las opciones de Psych (si el mod no lo tiene, uno del mismo idioma, como `es-US` para `es-ES`), y lo que falta sale del inglés.
- **VoidBGSprite**: el fondo que se ondula de las canciones 3D, con el shader `shaders/glitchEffect.frag` del mod o uno igual de SKEngine si el mod no lo trae. Con los shaders apagados en las opciones queda la imagen sola.
- **Game over**: el personaje de muerte del jugador y, con `GameOverSubstate.deathSuffix` / `musicSuffix`, el sonido (`sounds/death/fnf_loss_sfx-<sufijo>`) y la música (`music/gameOver/gameOver-<sufijo>`).
- **Íconos**: los de Dave (`images/iconGrid/<ícono>.png`) se usan si no hay uno de Psych con ese nombre.
- En las canciones de Dave sus personajes y escenarios van antes que los del juego base de Psych con el mismo nombre (`bf`, `gf`, `stage`, `school`...), porque se ubican distinto. Un personaje o escenario de Psych que esté en un mod sigue ganando.
- Todavía no:
  - Los diálogos: `beginStartDialogue` y `endSongDialogue` siguen directo.
  - Cambiar de escenario en la canción (`loadStage` / `removeStage`).
  - El Freeplay y el menú de historia de Dave: los módulos del Freeplay cargan pero no hacen nada.

Para desactivarlo, comenta `FLUX_DAVE` en `Project.xml` (o `FLUX_DAVE_SCRIPTS` para dejar solo las canciones).

## Mods de P-Slice

Los mods hechos para [P-Slice](https://github.com/Psych-Slice/P-Slice) (el Psych con cosas de V-Slice, de Mikolka9144) que usan su API:

- **Lua**: `versionPS` (la versión de P-Slice que imita SKEngine, `3.4.2`), `markAsPicoCapable(forzar)`, `changeTransStickers(set, pack)`, `getFreeplayCharacter()` y `setFreeplayCharacter(personaje, delMod)`.
- **Stickers al salir de la canción** (con la pausa o al terminarla): salen si el mod los pide con `changeTransStickers`, con `setPropertyFromClass('mikolka.vslice.StickerSubState', 'STICKER_SET', ...)` o con un `import mikolka.vslice.StickerSubState;` en HScript, o si el mod trae `images/transitionSwag/`. Si no, la transición es la de siempre. Los sets son como los de P-Slice: `images/transitionSwag/<set>/stickers.json` con las imágenes; SKEngine trae `stickers-set-1` y `stickers-set-2` y los sonidos de `sounds/stickersounds/`.
- **Eventos de chart**: `Vslice Scroll Speed`, `Set Camera Bopping`, `Target Camera` y `Zoom Camera`, también en el editor de charts. En Lua están `camZoomingFrequency` (el "bop" cada tantos beats; 0 = en cada sección, como Psych) y `defaultStageZoom`.
- **Nene con su ABot** (`markAsPicoCapable`): el ABot detrás de Nene (el pixelado en escenarios pixel), Nene saca el cuchillo cuando la vida baja de la mitad y la muerte usa los sonidos de Pico si existen. En los escenarios del juego base sale solo cuando la GF es Nene, como en P-Slice.
- `data/LoadingScreen.hx` (la pantalla de carga del mod) ya funcionaba igual que en P-Slice.
- **`metadata.json`** (`data/<canción>/metadata.json`):
  - `allowErectVariants`: Erect y Nightmare cargan la canción `<canción>-erect` (sus charts y su audio), en Freeplay, en Story Mode y al cambiar la dificultad en la pausa. La versión Erect no sale aparte en la lista.
  - Si la semana no dice qué dificultades hay, salen las que la canción tiene en su carpeta.
  - `altInstrumentalSongs`: con **TAB** en Freeplay se elige otro instrumental.
  - `songRating` sale al lado de la dificultad (`LV 14`), y `freeplayPrevStart` dice desde dónde suena con ESPACIO.
- **Escenarios y personajes que P-Slice trae y SKEngine no** (`limoRideErect`, `mainStageErect`, `schoolPico`, `pico-player`, `nene-dark`...): si el mod no los incluye, va el que más se parece en vez de un fondo negro.
- **Personajes de Adobe Animate con etiquetas**: la animación puede ser una etiqueta de la línea de tiempo y no solo un símbolo.
- **Scripts**: los `import` de P-Slice (`mikolka.funkin.FlxAtlasSprite`, `mikolka.compatibility.VsliceOptions`, `ModsHelper`, `NativeFileSystem`, `IntervalShake`, `VideoCutscene`, `UserErrorSubstate`, `mobile.backend.TouchUtil`...) van a los de SKEngine, `exitSong()` también usa los stickers, y `removeFromGroup(grupo, número, true)` funciona como antes.
- **Funciones de celular**: `touchJustPressed`, `touchPressedObject`... usan el mouse, y los botones de pantalla (`addTouchPad`, `touchPadPressed`, `extraHintPressed`, `vibrate`) existen pero no hacen nada, así el mod sigue con el teclado.

Falta el Freeplay de V-Slice con el DJ y lo que usa (`freeplayCharacter`, `registry/players`, estilos, álbumes y `registry/cards`): va con el nuevo Freeplay.

Al día con P-Slice 3.4.2. Portado de P-Slice (Mikolka9144, licencia Apache 2.0); cada archivo de `source/flux/pslice/` dice de dónde viene y qué cambió. Los stickers y el ABot son imágenes del juego base. Para desactivarlo, comenta `FLUX_PSLICE` en `Project.xml`.

## Mods de NightmareVision

Los mods de [NightmareVision](https://github.com/NMVTeam/NightmareVision) (un fork de Psych del NMV Team) se ponen en `mods/` como cualquier mod. Sus charts, personajes, escenarios y semanas tienen el formato de Psych, pero en otras carpetas, que cambiaron con las versiones. SKEngine las busca ahí cuando no encuentra el archivo donde lo pone Psych:

| Psych | NightmareVision |
|---|---|
| `data/<canción>/<canción>-hard.json` | `songs/<canción>/<canción>-hard.json` (2025), `songs/<canción>/data/hard.json` o `songs/<canción>/charts/hard.json` (2026) |
| `data/<canción>/events.json` | `songs/<canción>/events.json`, `.../charts/events.json` o `.../data/events.json` |
| scripts de la canción en `data/<canción>/` | `songs/<canción>/` y `songs/<canción>/scripts/` |
| `songs/<canción>/Inst.ogg` y `Voices-Opponent.ogg` | también en `songs/<canción>/audio/`; las voces del oponente se llaman `Voices-opp` |
| `characters/<x>.json` y `.hx` | `data/characters/` |
| `stages/<x>.json` y `.hx` | `data/stages/<x>/data.json` y `script.hx` (o `data/stages/<x>.json`) |
| `weeks/<x>.json` | `data/weeks/` (las dificultades pueden venir en una lista) |
| `custom_events/` y `custom_notetypes/` | `data/events/` y `data/notetypes/` |
| `pack.json` | `meta.json` (`name`, `description`, `global` e `iconFile`, una imagen de `images/`) |

Esto solo pasa en los mods que son de NightmareVision (tienen `data/stages/<x>/data.json`, `meta.json` con personajes o semanas en `data/`, o charts de Psych dentro de `songs/<canción>/`), así no se mezclan con los mods de V-Slice o Codename, que usan algunas de esas carpetas con otro formato.

**Scripts** (`.hx`): tienen lo que NightmareVision pone en los suyos sin `import` (`Conductor` con `stepCrotchet` y `crotchet`, `ClientPrefs.downScroll`, `BlendMode`, `FlxBackdrop`, `songName`...), y los `import` de sus clases (`funkin.states.PlayState`, `funkin.backend.Conductor`, `funkin.objects.Character`, los de la versión de 2025 como `funkin.data.Conductor` y los de antes como `meta.data.Conductor`) van a las de SKEngine. Además:

- Se llama `onLoad()` apenas carga el script, como en NightmareVision.
- Escenarios: lo que se agrega con `add()` o `stage.add()` mientras se arma la canción queda atrás de los personajes (allá el escenario se arma antes que ellos).
- Personajes: `parent` es el personaje del script.
- Eventos (`data/events/<evento>.hx`): `onTrigger(valor1, valor2)` cuando pasa el evento, y `onFirstPush`, `onPush` y `offsetStrumTime` (los milisegundos de adelanto) con cada evento de la canción.
- Tipos de nota (`data/notetypes/<tipo>.hx`): `hit(nota, campo)`, `spawnNote(nota)` y `postSpawnNote(nota)`, solo con las notas de su tipo.
- `goodNoteHit`, `opponentNoteHit` y `noteMiss` reciben `(nota, campo)` (0 es el jugador y 1 el oponente) y `onCountdownTick` recibe el número.

**Eventos de chart** (solo en las canciones de mods de NightmareVision): `Camera Zoom` (multiplica el zoom del escenario; valor 2: `segundos, ease`), `Set Cam Zoom`, `Set Cam Pos` (valor 1: `x, y`; valor 2: `bf`, `gf` o `dad`), `HUD Fade` y `Camera Fade`. Y los de los ports de V-Slice, como el de Weekend 1: `Set Camera Target` (valor 1: `personaje, x, y`, con 0 = bf, 1 = dad y 2 = gf; vacío vuelve a seguir a quien canta) y `Set Camera Zoom` (valor 1: el zoom; valor 2: `steps, ease`). Los demás de NightmareVision ya son de Psych.

No están las cosas que solo tiene NightmareVision: los modificadores de su modchart, el PlayField, las skins de notas (`Change Noteskin`), las velocidades de scroll por nota (`Mult SV` y `Constant SV`), los scripts de los menús (`scripts/states/`) y las clases de flixel-animate o `zIndex`. Los tipos de nota sin script (como los de Weekend 1) se juegan como notas normales. Probado con el port de Weekend 1 a NightmareVision.

Código: `source/flux/nightmarevision/`. Para desactivarlo, comenta `FLUX_NIGHTMAREVISION` en `Project.xml`.

## Multi-Keys (de 4 a 17 teclas, y hasta 1000)

Cualquier canción se puede jugar con más (o menos) teclas, como en Psych Online. En Freeplay abre **Gameplay Changers** (Ctrl) y en **Multi-Keys** elige con izquierda/derecha:

- `Chart`: las teclas que trae el chart (4 en las canciones normales).
- `4K` a `17K`: convierte la canción a esa cantidad de teclas.
- `18K` a `1000K` (18, 20, 21, 24, 25, 30, 32, 40, 50, 64, 75, 100, 128, 150, 200, 250, 256, 300, 400, 500, 512, 750 y 1000): como en los videos de 1000 teclas. No hay controles para tantas teclas, así que se juega con **botplay** (no guarda puntaje ni completa semanas).

La conversión respeta la dirección de cada flecha (una izquierda sigue siendo izquierda; abajo y arriba también usan el círculo del centro), mantiene los jacks y los acordes, no pone notas encima de una sostenida y reparte las notas por todas las teclas. Siempre sale igual para la misma canción. Si bajas de teclas (por ejemplo un chart de 9K a 4K), los acordes más grandes que las teclas pierden notas.

| Teclas | Flechas | Teclado |
|---|---|---|
| 5K | ← ↓ ● ↑ → | D F Espacio J K (y las flechas) |
| 6K | ← ↑ → ← ↓ → | S D F J K L |
| 7K | ← ↑ → ● ← ↓ → | S D F Espacio J K L |
| 8K | ← ↓ ↑ → ← ↓ ↑ → | A S D F H J K L |
| 9K | ← ↓ ↑ → ● ← ↓ ↑ → | A S D F Espacio H J K L |
| 10K | ← ↓ ↑ → ● ● ← ↓ ↑ → | A S D F V N J K L ; |
| 11K | ← ↓ ↑ → ← ● → ← ↓ ↑ → | A S D F R Espacio U J K L ; |
| 12K | ← ↓ ↑ → × 3 | A S D F E R U I J K L ; |
| 13K | ← ↓ ↑ → ← ↓ ● ↑ → ← ↓ ↑ → | A S D F E R Espacio U I J K L ; |
| 14K | ← ↓ ↑ → ← ↑ → ← ↓ → ← ↓ ↑ → | A S D F W E R U I O J K L ; |
| 15K | ← ↓ ↑ → ← ↑ → ● ← ↓ → ← ↓ ↑ → | A S D F W E R Espacio U I O J K L ; |
| 16K | ← ↓ ↑ → × 4 | A S D F Q W E R U I O P J K L ; |
| 17K | ← ↓ ↑ → ← ↓ ↑ → ● ← ↓ ↑ → ← ↓ ↑ → | A S D F Q W E R Espacio U I O P J K L ; |

- **Controles**: en Opciones > Controles, **Q/E** (con mando, los gatillos) cambia entre 4K, 5K... 17K. "Reset to Default Keys" en esas páginas solo reinicia las de esa cantidad de teclas. Con mando, de 5K a 9K ya vienen asignadas. En teclado en español, `;` puede ser la Ñ: si no responde, cámbiala ahí.
- Si una nota usa la R (la tecla de reinicio), en esa canción la R no te mata.
- **Colores**: izquierda, abajo, arriba y derecha usan tus colores de "Note Colors"; las teclas extra usan amarillo, violeta, rojo oscuro y azul oscuro, y el centro (●) es blanco.
- **Nota del centro**: es un círculo (`images/noteSkins/NOTE_circle` y `images/pixelUI/noteSkins/NOTE_circle`). Una skin de un mod puede traer el suyo como `<skin>-circle.png/.xml` (frames `white0000`, `white hold piece`, `white hold end`, `arrowCIRCLE`, `circle press` y `circle confirm`); si no tiene (o no se encuentra el png o el xml), el centro usa la flecha de arriba.
- **Charts de más teclas**: se juegan tal cual con `"keyCount": 7` en el JSON (carriles `0` a `keyCount - 1` del jugador y el resto del oponente) o con el `mania` de Psych Extra Keys (`mania + 1` teclas) o del mod de Shaggy (0 = 4K, 1 = 6K, 2 = 7K, 3 = 9K, 4 = 5K). Los charts viejos con `mustHitSection` también.
- **Scripts**: en Lua está la variable `keyCount`; en HScript, `FluxKeys.current` (con `import flux.keys.FluxKeys;`) y `FluxKeys.chartCount` (las teclas del chart). `defaultPlayerStrumX0`... existen para todas las teclas, y los colores extra se cambian en `flux.keys.FluxKeysData.extraColors`. Ejemplo: [`docs/flux-examples/multikeys.lua`](docs/flux-examples/multikeys.lua).
- **Más de 17 teclas**: los carriles repiten ← ↓ ↑ → (con el círculo ● en el medio si son impares), los colores van en arcoíris de izquierda a derecha (se cambian en `flux.keys.FluxKeysData.rainbowColors`) y cada lado ocupa el mismo ancho, así que con cientos de teclas las flechas miden menos de un píxel. Los charts con `"keyCount"` de hasta 1000 también se juegan tal cual.
- Los dos lados juegan con la misma cantidad de teclas. El editor de charts sigue siendo de 4K, y los charts de osu!mania y Quaver siguen siendo solo de 4 teclas.

## Mayúsculas en los nombres de los archivos

En Linux importan las mayúsculas de los nombres de archivo y en Windows no. Por eso un mod hecho en Windows con `data/Bopeebo/Bopeebo-Hard.json` o `songs/Bopeebo/inst.ogg` no cargaba en Linux: Psych busca `data/bopeebo/bopeebo-hard.json` y `songs/bopeebo/Inst.ogg`. Ahora, si un archivo no está tal cual, SKEngine lo busca sin importar las mayúsculas en el mod cargado, en los mods globales y en `mods/` (charts, audio, imágenes, personajes, scripts de las canciones, todo lo que busca Psych). Las carpetas de las canciones también se reconocen aunque tengan espacios o signos: `Cool Song!` sirve para `cool-song`. La idea es de MultiSlice; el código está en `source/flux/mods/FluxModFiles.hx`.

## Texturas .astc

Los mods hechos para celular (V-Slice y P-Slice) a veces traen sus imágenes como `.astc` (comprimidas para la placa de video del celular) en vez de `.png`. Ahora, si no está el `.png`, SKEngine busca el `.astc` con el mismo nombre (`BOYFRIEND.astc` para `BOYFRIEND.png`), y funciona igual que un `.png`: personajes, escenarios, atlas de Adobe Animate, `Paths.image`, `makeLuaSprite`, la pantalla de carga y los scripts de V-Slice. Si están los dos, se usa el `.png`.

- Sirven los `.astc` 2D de LDR (los normales), con cualquier tamaño de bloque, de 4x4 a 12x12. No sirven los ASTC HDR ni las texturas 3D: sale en la consola por qué no se pudo leer.
- **También ahorran memoria en la PC**: las placas de video de PC no leen ASTC, así que SKEngine los pasa a DXT mientras carga. En la memoria ocupan 4 veces menos que un `.png` (8 si no tienen transparencia). Lo hace en varios hilos: una imagen de 3540x3888 tarda unos 0,2 segundos con dos.
- Los scripts no les pueden leer los puntos (`getPixelColor`), como en un celular. Con `Paths.image(imagen, null, false)` el `.astc` se decodifica como un `.png`, con sus puntos. También se decodifica si la placa de video no lee DXT.
- Para compilar sin esto, comenta `FLUX_ASTC` en `Project.xml`. Código: `source/flux/graphics/`, `source/flux/vendor/texture2ddecoder/` y `stb_dxt/` (el paso a DXT) y `source/flux/vendor/astc/` (el decodificador de [basis_universal](https://github.com/BinomialLLC/basis_universal), que es el de dEQP del Android Open Source Project). La idea es de MultiSlice.

## Audio y videos de los mods

**Audio**: `Inst`, `Voices`, la música (`music/`) y los sonidos (`sounds/`) de un mod pueden ser `.ogg` (como siempre), `.mp3`, `.wav`, `.flac` o el audio de un `.mp4` o un `.m4a`, sin pasarlos a `.ogg`. Por ejemplo, `songs/onslaught/Inst.mp4` con un video bajado de YouTube suena como instrumental.

- Si están el `.ogg` y otro formato, gana el `.ogg`; un archivo de un mod (en el formato que sea) gana al de `assets/`.
- Sirve para todo lo que carga audio: Psych, Lua (`playSound`, `playMusic`, `precacheSound`...), HScript (`Paths.sound`, `Paths.inst`...), los mods de V-Slice, Codename y Dave, y los charts de Moonchart (los `.mp3` de osu! ya suenan).
- Los `.wav` pueden ser de 16, 24 o 32 bits (también float); los de más de 2 canales (5.1) se mezclan en estéreo. A los `.mp3` se les quita el silencio que agrega el encoder (si el archivo lo dice, como casi todos) y a los `.mp4` el bloque que VLC no entrega, así que las notas no se corren.
- Los `.mp3`, `.wav` y `.flac` se leen con [dr_libs](https://github.com/mackron/dr_libs) (David Reid, dominio público o MIT-0; incluido en `source/flux/vendor/drlibs`). Los `.mp4` y `.m4a` con VLC, el mismo de los videos: tardan un poco más en cargar (menos de un segundo por minuto de audio).
- En `assets/` los `.mp3` no se copian al compilar (son los de la versión web de Psych): ahí usa `.ogg`.

**Videos**: los `.mp4` de `videos/` (`startVideo` en Lua, las cinemáticas de V-Slice...) ahora funcionan siempre; Psych solo los activaba en sus builds oficiales. Usan [hxvlc](https://github.com/MAJigsaw77/hxvlc), que suma unos 115 MB al juego en Windows (la carpeta `plugins`). En las versiones de 32 bits no hay videos ni audio de `.mp4`.

Para desactivarlos, comenta `VIDEOS_ALLOWED` (videos y audio de `.mp4`) o `FLUX_AUDIO` (los formatos nuevos de audio) en `Project.xml`. Código: `source/flux/audio/`.

## Bajar mods de GameBanana

En el menú de mods está el botón **GAMEBANANA**. Si todavía no tienes mods, aparece debajo del aviso y Enter también lo abre. Es un navegador de los mods de Friday Night Funkin' de [GameBanana](https://gamebanana.com/games/8694) dentro del juego, adaptado de [MultiSlice](https://github.com/MultiSliceCrew/MultiSlice) (de BrenoCooler98 y StefanDeluxe93).

- **Pestañas** (Q y E): Explorar, Favoritos, Instalados, Actualizaciones y Descargas.
- **Explorar**: abre en las carpetas de mods de Psych. Arriba se busca (`/` o Ctrl+F), se cambia el orden (Tab: destacados, más nuevos, actualizados, más descargados, más likes, más vistos o de la A a la Z) y la categoría (T: Psych y sus subcategorías, V-Slice, Codename, otras carpetas de mods o todo FNF). Los mods +18 están ocultos (M los muestra). `[` y `]` cambian de página, y la rueda del mouse también.
- **La página del mod** (Enter o clic): las capturas (izquierda y derecha), la descripción (rueda o RePág/AvPág), los créditos y los archivos (Tab elige otro). Las acciones son Instalar, Agregar a favoritos (F), Abrir la página, Más de este autor y Ver el video.
- **Instalar**: el archivo se baja en segundo plano. La descarga sigue aunque salgas del navegador y se ve en la pestaña Descargas. Al terminar, se revisa con el tamaño y el MD5 que da GameBanana.
- **Dónde queda**: SKEngine busca dónde está el mod adentro del `.zip`, `.rar` o `.7z` (la carpeta con `pack.json`, la de un mod de V-Slice con `_polymod_meta.json`, la de un mod de Codename o los mods de una carpeta `mods/`) y lo pone en `mods/`, activado. Si el archivo trae varios mods, se instalan todos, y si adentro hay otro `.zip`, `.rar` o `.7z` en vez del mod, también se abre (hasta 3 veces).
- **Google Drive, MEGA, MediaFire...**: si la descripción tiene un enlace a otro sitio de descargas, avisa y suma una opción para abrirlo en el navegador. Si lo que se instaló no parece un mod completo, también lo dice.
- **Nombres repetidos**: si ya hay una carpeta con ese nombre, el mod nuevo va a `Nombre (2)`. Si es el mismo mod (instalar de nuevo o actualizar), reemplaza al anterior, recién cuando el nuevo ya está extraído; si algo falla a mitad de camino, `mods/` queda como estaba.
- **Actualizaciones**: SKEngine recuerda qué carpeta vino de qué mod. Si el mod sube un archivo nuevo, aparece en Actualizaciones y con la etiqueta ACTUALIZAR.
- **.rar y .7z**: se instalan igual que los `.zip`, con unrar y el decodificador de 7-Zip compilados dentro del juego (`source/flux/vendor/archives`). Sirven los `.rar` de RAR 4 y RAR 5, y los `.7z` con LZMA, LZMA2 o PPMd (lo normal de 7-Zip). No se pueden instalar los que tienen contraseña, los `.rar` divididos en partes ni los `.7z` con Deflate, BZip2 o Zstandard: para esos sale un aviso con el motivo y "Abrir la página". Para compilar sin unrar ni 7-Zip, comenta `FLUX_RAR_7Z` en `Project.xml` (quedan solo los `.zip`).
- **Seguridad**: solo se baja de gamebanana.com. Ningún archivo de adentro puede escribirse fuera de la carpeta de su mod, los enlaces simbólicos no se extraen, y un archivo que dice tener más de 8 GB adentro (o uno de más de 2 GB) se rechaza. En la versión web del juego no se pueden instalar mods.

## 2hot (BF Mix)

El cover de SKEngine de **2hot** (Weekend 1): BF contra Darnell en Philly Streets, con GF arriba de su parlante. La voz de BF es la de Pico una octava más aguda, con el mismo tiempo, así que el chart es el original. Está en Freeplay con Easy, Normal y Hard.

- Viene como mod en `example_mods/2hot-bf-mix` (en el juego, `mods/2hot-bf-mix`), así que se puede apagar en el menú de Mods. Necesita los archivos del juego base (el Weekend 1), que vienen en los builds oficiales (`-D officialBuild`).
- **Philly Streets con otros personajes**: si el jugador no tiene pistola (no tiene la animación `shoot`), se prepara con `pre-attack`, le pega a la lata con `attack` y, si falla la nota, la lata lo golpea con `hurt`, sin la muerte explotando de Pico. El ABot sale solo si la chica es Nene, y el cuchillo solo si la chica tiene `raiseKnife`. Un mix con la canción original en el nombre (como `2hot (BF Mix)`, carpeta `2hot-(bf-mix)`) usa la lluvia de la original.
- La GF del cover es la `gf` del juego (con su propia escala, así que sirve con cualquier hoja de GF). Sin ABot, Philly Streets baja a la chica 200 píxeles, como a Nene, para que su parlante quede en la calle.
- Ojo al editar mods de `example_mods`: al compilar, Lime procesa sus `.txt` y `.json` como plantillas, y un `::palabra::` se vuelve `null`. Por eso en el `data/credits.txt` del cover los íconos empiezan con `@` y cada descripción lleva una coma.

Créditos: 2hot es de **Kawai Sprite** (Friday Night Funkin', The Funkin' Crew) y el chart original de **Jenny Crowe, Spazkid y ninjamuffin99**. El cover (la versión de BF con la voz aguda) es de SKEngine.

## SK Options

**Opciones > SK Options** tiene las opciones propias de SKEngine, ordenadas en categorías y subcategorías: cada fila con `>` abre otra página, que puede tener más subcategorías adentro.

- **Splashes y holds**: el destello al pegar una nota muy bien y el brillo de las flechas mientras mantienes una nota larga se apagan por separado. El brillo de las notas largas también puede cambiar de transparencia y de estilo: un mod suma los suyos con `images/holdCovers/list.txt` y `images/holdCovers/holdCover-<estilo>.png` y `.xml`, con el formato de [P-Slice](https://github.com/Psych-Slice/P-Slice) (animaciones `holdCover` y `holdCoverEnd`), así que los estilos hechos para P-Slice sirven igual. El que trae SKEngine es un dibujo propio.
- **Ayudas para tocar**: *Fondo de los carriles* pone una franja negra detrás de las flechas para ver bien las notas en escenarios con muchos colores (se elige cuánto se ve, y si va solo en las tuyas o en todas; sigue a las flechas aunque un modchart las mueva). *Cuenta antes de tu turno* muestra, en los descansos de más de 4 segundos, cuántos segundos faltan para tu próxima nota.
- **Optimización**, para que SKEngine corra más rápido en computadoras y celulares lentos. Las opciones vienen de las de [JS Engine](https://github.com/JordanSantiagoYT/FNF-JS-Engine), con los mismos nombres de variable en `ClientPrefs.data`:
  - **Gráficos**: *Resolución de dibujo* (el juego se dibuja más chico, de 900p a 360p, y se agranda al tamaño de la ventana), *Calidad de los shaders* (baja la resolución solo de las cámaras con efectos y el HUD queda nítido; en *Automática* baja sola si la canción va lenta por los efectos y vuelve a subir cuando puede; en el celular viene así), *Personajes y escenario* (apagado, en las canciones solo se ve el HUD), *Mostrar calificaciones*, *Mostrar números de combo* y la luz de las flechas (*del oponente*, *tuyas* y *con botplay*). Si no se va a ver la calificación, el combo ni los números, ni siquiera se crean sus sprites.
  - **Notas**: *Máximo de notas en pantalla* (0 = sin límite; las que sobran aparecen cuando hay lugar) y *Menos lag con botplay* (con botplay no salen calificaciones, combo ni splashes; el puntaje se cuenta igual).
  - **Scripts**: *Sin onSpawnNote en los scripts* y *Sin eventos de notas en los scripts* (sin `goodNoteHit`, `opponentNoteHit` ni sus `Pre`). Muchos mods los usan: van apagadas.
  - **Memoria**: *Recolector de basura en canciones*. Apagado evita tirones pero usa más RAM; al salir de la canción se vuelve a prender.
- **Accesibilidad**: lo de abajo.
- **Ventana y escritorio**: qué pueden cambiar las canciones de la ventana y del escritorio (ver [Ventana y escritorio](#ventana-y-escritorio)).
- **Freeplay y menús**: *Juntar los mixes* (ver [Mixes en Freeplay](#mixes-en-freeplay)) y *Menús de los mods* (ver [Menús de los mods](#menús-de-los-mods)).
- **Archivos de los mods**: el modo seguro de los scripts (ver [Archivos de los mods](#archivos-de-los-mods-modo-seguro)).
- **Pantalla**: *Pantalla completa*. F11 ahora se escucha en el stage, así funciona aunque un estado apague el teclado de Flixel, y mantenerlo apretado no la prende y apaga varias veces. Si la ventana estaba maximizada, primero se restaura, porque en Windows la pantalla completa no tapaba toda la pantalla; al salir vuelve a maximizarse. También el **cursor del mouse**: cambia según lo que hay abajo (una mano en los botones, un puño al arrastrar, la barra de escribir en los textos, una lupa al acercar en los editores). Se puede agrandar o usar el del sistema, y un mod pone los suyos en `images/cursor/` (40 x 40: `normal`, `hand`, `grab`, `text`, `wait`, `blocked`, `zoomIn`, `zoomOut` y `move`). Desde un script: `FluxCursor.want('hand')` en cada cuadro (`flux.input.FluxCursor`).
- **Control**: las palancas del control (ver [Palancas del control](#palancas-del-control)).

Para los scripts, las nuevas están en `ClientPrefs.data`: `renderHeight` y `shaderHeight` (en píxeles; 0 = completa, y -1 en los shaders = automática), `laneAlpha`, `lanesOf` (`'mine'` o `'all'`) y `turnCountdown`. Código: `source/flux/graphics/FluxRenderQuality.hx`, `FluxShaderQuality.hx`, y `source/flux/notes/FluxLanes.hx` y `FluxTurnCountdown.hx`.

Para sumar una opción o una subcategoría: un `case` en `fill` de `source/flux/options/FluxOptionsMenu.hx` (`addCategory` para las filas con `>`) y, si guarda algo, su variable en `SaveVariables` (`backend/ClientPrefs.hx`). Una `Option` con `variable = null` no toca `ClientPrefs` y usa su propio `getValue`/`setValue`.

## Accesibilidad

En **Opciones > SK Options > Accesibilidad**:

- **Daltonismo**: `Protanopia`, `Deuteranopia` o `Tritanopia` corrigen los colores de todo el juego (menús y canciones) para que se distingan mejor, y **Intensidad del filtro** dice cuánto (de 10% a 100%). Es un filtro de color sobre la pantalla (`ColorMatrixFilter` en `FlxG.game`), así que no tapa los filtros que los escenarios y los mods ponen en las cámaras, y se ve en el momento al cambiarlo. Las correcciones dejan los grises igual y están ajustadas para que los colores de las flechas y de las barras de vida del juego base se distingan mejor con cada tipo (medido con la simulación de Machado et al., 2009). Un filtro no puede arreglar todos los colores a la vez: para las flechas está la opción de abajo.
- **Colores de flechas** (`Protanopia`, `Deuteranopia` o `Tritanopia`): cambia los colores de **Note Colors** por otros que se distinguen con cada tipo, parecidos a los de siempre. Van solos o junto con el filtro, y arriba se ven las cuatro notas mientras eliges. Con más de 4 teclas, la otra mano lleva los mismos colores con el dibujo de adentro en negro. Las notas de los mods que traen sus propios dibujos no cambian.
- **Temblor de la cámara** (de 0% a 100%): cuánto tiembla la pantalla en las canciones. Cuenta para todo lo que use `camera.shake`: el evento Screen Shake, los escenarios y los scripts de los mods en cualquier lenguaje.
- **Letras de los menús** (de 80% a 130%): el tamaño de las letras grandes de los menús y de las descripciones de las opciones. Se ve en el momento, y los nombres largos se achican para entrar en la pantalla.
- **Letra para dislexia**: los textos (el puntaje, las descripciones de las opciones, los créditos, los textos de los mods...) usan [OpenDyslexic](https://github.com/antijingoist/opendyslexic). Sirve para todo lo que pide su letra con `Paths.font`, también `setTextFont` en Lua. Las letras grandes de los menús (el alfabeto de FNF) son dibujos y no cambian. OpenDyslexic es más ancha y más alta que la VCR, así que algunos textos ocupan más lugar.
- **Tamaño del HUD** (de 100% a 150%): agranda la barra de vida, los íconos, el puntaje, la barra de tiempo y el texto de botplay. Todo crece desde el borde de la pantalla más cercano (abajo o arriba, también con downscroll) y desde el centro a lo ancho, así que nada se sale. Las flechas y las calificaciones quedan igual.

Para los scripts, las opciones están en `ClientPrefs.data` (`colorblindMode`, `colorblindIntensity`, `arrowPalette`, `cameraShake`, `menuTextScale`, `dyslexicFont` y `hudScale`) y `game.iconsScale` es el tamaño base de los íconos. Código: `source/flux/accessibility/`. Las ideas de los colores de flechas, el temblor y las letras de los menús vienen de [Cheetah Engine](https://github.com/Cheetahbrawl291/FNFCheetahEngine).

## Retraso del audio y del video

**Opciones > Adjust Delay and Combo** tiene tres páginas (se cambia con Enter): la posición del combo, el **retraso del audio** y el **retraso del video**. Son dos cosas distintas:

- **Audio** (`ClientPrefs.data.noteOffset`, el de Psych): lo que tarda en oírse la música, por ejemplo con audífonos Bluetooth. Las notas se tocan más tarde.
- **Video** (`ClientPrefs.data.videoOffset`): lo que tarda en verse la pantalla, por ejemplo en un televisor. Solo adelanta el dibujo de las notas; cuándo cuentan no cambia. También vale con los modcharts y las notas en 3D.

Suena un metrónomo y las notas caen con cada golpe, igual que en una canción, así que se pueden tocar para probar: salen los milisegundos de cada toque y el promedio de los últimos. Con **TAB** (RB en el control) se calibran los dos solos, con diez toques cada uno: primero con cada golpe que oyes, sin mirar, y después, sin sonido, cuando la nota llega a su lugar. Si los toques salen muy distintos entre sí, lo dice y deja los números como estaban.

La idea del retraso del video aparte y de calibrar con toques viene de [Cheetah Engine](https://github.com/Cheetahbrawl291/FNFCheetahEngine). El metrónomo está hecho para SKEngine. Código: `source/flux/options/FluxOffsetLane.hx` y `FluxOffsetMath.hx`.

## Archivos de los mods (modo seguro)

Los scripts de un mod son código: sin cuidado, pueden guardar, borrar o leer cualquier archivo de la computadora y abrir programas. En **Opciones > SK Options > Archivos de los mods** está el **modo seguro**, prendido de entrada:

- Un script solo puede **guardar y borrar** adentro de `mods/` (también en `custom_scripts/` y `saves/`), y **leer** lo que hay en la carpeta del juego.
- No puede **abrir programas** ni comandos de la consola, ni guardar programas (`.exe`, `.bat`, `.dll`...), ni siquiera en `mods/`. Abrir páginas web sí se puede.
- Si un mod lo intenta, no se hace, el script sigue, y sale un aviso naranja en la canción con el archivo.
- Las partidas guardadas (`initSaveData`, `FlxSave`) y las ventanas de guardar donde elige el jugador funcionan como siempre.

Vale para todos los lenguajes: las funciones (`saveFile`, `deleteFile`, `getTextFromFile`...), las clases `File`, `FileSystem`, `Sys` y `Process` en los scripts tipo Haxe, aunque se pidan con `Type.resolveClass`, y `io`, `os`, `package` y `ffi` en los `.lua`. Con `ffi` se siguen pudiendo hacer los efectos de la ventana; no se pueden declarar las funciones de Windows de archivos, de programas, del registro ni del fondo de pantalla. Un script no puede apagar el modo seguro.

Con el modo seguro apagado, cada tipo de archivo tiene su interruptor: datos, scripts, imágenes, audios y los demás.

No es una caja fuerte: evita los problemas comunes, pero igual conviene bajar mods solo de gente conocida. Para quien hace mods: `saveFile` y `deleteFile` devuelven `false` si no se pudo, así que se puede avisar al jugador. La idea y los interruptores vienen de [Cheetah Engine](https://github.com/Cheetahbrawl291/FNFCheetahEngine). Código: `source/flux/safety/`.

## Mixes en Freeplay

Las versiones Erect y los mixes de otros personajes ya no llenan la lista de Freeplay: se juntan con la canción de la que salieron.

- Una **Erect** ("Bopeebo Erect") aparece como una dificultad más de su canción ("Bopeebo"), después de las normales.
- Con **TAB** se elige **con quién juegas**: BF, Pico, GF o cualquier personaje que tenga mixes ("Lit Up (Girlfriend Mix)"). Con Pico elegido, la lista muestra las canciones que tienen su mix y las que ya son suyas. Abajo a la izquierda se ve con quién estás, y al volver de una canción quedas en el mismo lugar.
- Cada mix sigue siendo una canción normal, con su carpeta, su chart y sus puntajes: no hay que cambiar nada en los mods.
- Para ver la lista como antes: **SK Options > Freeplay y menús > Juntar los mixes**.

Se sabe por el nombre de la canción: `Erect`, `Erect Remix`, `(Pico Mix)`, `[GF Mix]`, `Erect (BF Mix)`, `(Bambi Mix, Fansong)`... Si el nombre no alcanza, está el **Mixes Editor** (Editores): para cada canción se elige si es normal o un mix, de qué canción es, si es Erect y con quién se juega. Lo guarda en `data/mixes.json` del mod elegido (o en `mods/data/mixes.json`):

```json
{
  "mixes": {
    "lit-up-remastered": {"of": "lit-up", "character": "gf"},
    "fresh-v2": {"of": "fresh", "erect": true},
    "old-erect": "normal"
  },
  "characters": {"mi-cancion": "pico"}
}
```

Las canciones van con el nombre de su carpeta. `"normal"` es para una canción que parece un mix y no lo es, y `characters` para una que es de otro personaje sin ser un mix. También se lee el `mixes.json` de Cheetah Engine, de donde viene la idea de juntar las Erect y los Pico Mix. Código: `source/flux/mixes/`.

## Menús de los mods

Un mod puede cambiar el menú principal y decorar los demás sin escribir código, con el **Menu Editor** (Editores, tecla 7):

- **Menú principal**: el fondo, el destello al elegir, qué opciones hay, su orden, dónde van y de qué tamaño. Cuando las opciones no están en una columna, las flechas van al botón más cercano de ese lado.
- **Botones propios**: abren una página, un menú (también uno hecho con un script) o una canción, por ejemplo una secreta que no está en Freeplay. Pueden ser un dibujo con animaciones, un dibujo quieto o letras.
- **Todos los menús** (principal, Story Mode, Freeplay, Options, Credits, Mods y Achievements): dibujos y textos, delante o detrás de las opciones, quietos, animados con su `.xml` o con movimiento (suben y bajan, giran, laten con la música, se deslizan...); los sonidos de moverse, elegir y volver; la música, y el color y la duración de la transición.

Todo se ve mientras se cambia: se arrastra con el mouse, la rueda cambia el tamaño, **Ctrl+Z** deshace y **P** abre el menú de verdad para probarlo sin guardar (al salir se vuelve al editor). Guarda en el mod elegido `data/mainmenu.json` y `data/menu_custom.json`, los mismos archivos que usa Cheetah Engine, así que un menú hecho allá también se ve acá.

Vale el menú del mod de arriba de la lista o, si no tiene, el de un mod global. Un jugador puede dejar los menús de siempre en **SK Options > Freeplay y menús > Menús de los mods**. Los scripts de menús (`states/MainMenuState.hxs`...) funcionan igual y corren después, así que pueden cambiar lo que puso el editor.

La idea viene del Main Menu Editor de [Cheetah Engine](https://github.com/Cheetahbrawl291/FNFCheetahEngine). El formato de los archivos está explicado en `source/flux/menus/FluxMenuData.hx`. Código: `source/flux/menus/`.

## Logros de los mods

Un mod suma sus logros con `data/achievements.json`, como en Psych 1.0. En SKEngine, además, un logro puede decir cómo se consigue, sin escribir un script:

```json
[
  {
    "save": "impecable",
    "name": "Impecable",
    "description": "Termina Bopeebo en Hard sin fallar.",
    "unlock": {"when": "song", "name": "Bopeebo", "difficulty": "Hard", "noMiss": true, "rating": 95}
  }
]
```

- `when`: `song` (al terminar una canción) o `week` (al terminar una semana en Story Mode; `name` es el nombre de su archivo).
- `name`, `difficulty`, `noMiss` y `rating` (la precisión mínima, en %) son opcionales: sin `name` vale cualquier canción.
- Si el logro tiene `maxScore`, cada vez suma 1 hasta llegar.
- Con botplay, en modo práctica o desde el editor de charts no cuenta.
- El evento de chart **Unlock Achievement** da un logro en un momento de la canción: en *Value 1* va su `save`.

El **Achievement Editor** (Editores) crea y cambia los logros del mod elegido, los ordena, muestra cómo sale el aviso y guarda el archivo. El dibujo va en `images/achievements/<save>.png` (150 x 150). La idea del editor y del evento viene de [Cheetah Engine](https://github.com/Cheetahbrawl291/FNFCheetahEngine). Código: `source/flux/achievements/`.

## Ventana y escritorio

Eventos de chart que cambian la ventana del juego y, si el jugador lo permite, su escritorio. Al salir de la canción, todo vuelve a como estaba; también si el juego se cierra por un error.

- **La ventana**: `Window Title`, `Window Shake`, `Center Window`, `Window Opacity`, `Window Dark Mode` (Windows 10 1809 o más nuevo), y en Windows 11 `Window Border Color`, `Window Title Color`, `Window Text Color` y `Window Corner`. Se apagan todos juntos en **SK Options > Ventana y escritorio**.
- **El escritorio de Windows**: `Hide Taskbar`, `Hide Desktop Icons`, `Move Desktop Icons`, `Change Wallpaper` y `Screen Capture` (una foto de la pantalla). Están **apagados** hasta que el jugador prenda el interruptor de cada uno, y un script no lo puede prender. El fondo de pantalla no queda guardado en Windows: aunque el juego se cierre de golpe, al volver a entrar está el de siempre.
- **Efectos**: `GDI Effect` con `ScreenTunnel`, `ScreenGlitches`, `ScreenBlink`, `ScreenShake`, `DrawIcons` o `SetTitleTextToWindows` en *Value 1*, y `on` u `off` en *Value 2* (`on:50`: cada 50 ms). Se dibujan adentro del juego, no sobre las otras ventanas. `ScreenBlink` no sale con las luces que titilan apagadas, y en la pausa se detienen.

Desde un script: `triggerEvent('Window Shake', '0.5', '20')`. Los nombres, los valores y los interruptores son los de [Cheetah Engine](https://github.com/Cheetahbrawl291/FNFCheetahEngine), así que sus charts funcionan acá. Código: `source/flux/window/`.

## Palancas del control

Flixel convertía cada eje de una palanca en una flecha por separado y con un umbral fijo: una palanca un poco torcida apretaba dos flechas, y una quieta cerca del borde se prendía y apagaba sola. Ahora SKEngine lee las dos palancas con una zona muerta redonda, ocho sectores y un margen (para soltar hay que volver más cerca del centro, y para cambiar de dirección hay que pasar 8° el borde), y aprieta los botones de las palancas que ven los menús y los controles. En **Opciones > SK Options > Control**:

- **Zona muerta de las palancas** (de 5% a 60%, 25% de entrada): cuánto hay que mover una palanca para que cuente. Súbela si el control está gastado y las flechas se aprietan solas.
- **Diagonales con las palancas**: en las canciones, una diagonal aprieta dos flechas a la vez. En los menús, la pausa y el game over nunca cuentan, para no moverse en dos direcciones a la vez.
- **Tocar notas con las palancas**: en las canciones de 4 teclas, las dos palancas también tocan las flechas, aunque no estén en los controles configurados.

Para los scripts de Lua (los mismos nombres que en MultiSlice; la palanca o el gatillo es el izquierdo salvo que se pase `false` o `'right'`, y el último parámetro opcional es el número del control):

```lua
local palanca = getStick()              -- {x, y}, de -1 a 1 sin la zona muerta (abajo y derecha positivos)
local derecha = getStick('right')
local fuerza = getStickStrength()       -- de 0 a 1
local angulo = getStickAngle()          -- en grados: 0 es la derecha y 90 arriba; -1 con la palanca en el centro
local gatillo = getTrigger('right')     -- de 0 a 1
```

En FluxScript (`.flux` y `.fluxx`) son las mismas funciones, pero `getStick()` da `{x, y}` (`palanca.x`). En HScript: `flux.input.FluxGamepadSticks.stick(true)` (`{x, y}`), `strength`, `angle` (NaN en el centro) y `trigger`. Las opciones están en `ClientPrefs.data` (`stickDeadZone`, `stickDiagonals` y `stickNotes`). Código: `source/flux/input/`, adaptado de [MultiSlice](https://github.com/MultiSliceCrew/MultiSlice).

## Compilar

Necesitas [Haxe 4.3](https://haxe.org/download) y [Git](https://git-scm.com). Si los acabas de instalar, reinicia la PC antes de seguir.

Si no quieres compilar: cada vez que cambia el código, GitHub compila SKEngine para Windows, Linux y Mac. Entra con tu cuenta a [Actions](https://github.com/darnellpsych-funkin/FNF-SKEngine/actions), abre el último **Build** que terminó bien y baja `windowsBuild` (abajo, en *Artifacts*).

En Windows:

1. Abre `setup\windows-msvc.bat` (solo la primera vez): instala las herramientas de C++ de Visual Studio 2022, que hacen falta para compilar (unos 5 GB). Si ya las tienes, no hace nada.
2. Abre `setup\windows.bat`. La primera vez crea la carpeta `.haxelib` con las librerías de SKEngine, separadas de las de otros engines, e instala todo (ver la lista de abajo). Al final revisa que esté Visual Studio y, si falta, te ofrece instalarlo.
3. Abre `art\buildScripts\build_x64.bat`.

Si no compila, abre `setup/read_this_if_you_cant_compile.html`: explica los errores más comunes y qué hacer.

En Linux y Mac:

1. En Linux instala g++ y las librerías de VLC para los videos (`sudo apt install build-essential libvlc-dev libvlccore-dev vlc-bin`). En Mac, las herramientas de Xcode (`xcode-select --install`).
2. Ejecuta `sh setup/unix.sh`: crea la misma carpeta `.haxelib` e instala lo mismo que en Windows.
3. Ejecuta `sh art/buildScripts/build_unix.sh` (o `build_unix-debug.sh`).

Con [hmm](https://github.com/andywhite37/hmm) también sirve `haxelib run hmm install`: `hmm.json` tiene la misma lista.

### Librerías

Los setups instalan estas librerías, con las mismas versiones que pide `Project.xml`:

| Librería | Versión | Para qué |
|---|---|---|
| hxcpp | 4.3.2 | Compilar a C++ |
| hxcpp-debug-server | la última | Solo para los scripts de debug |
| lime | 8.1.2 | Ventana, audio y archivos |
| openfl | 9.3.3 | Gráficos |
| flixel | 5.6.1 | El motor del juego |
| flixel-addons | 3.2.2 | FlxBackdrop, transiciones, shaders... |
| flixel-tools | 1.5.1 | Herramientas de Flixel |
| hscript-iris | 1.1.3 | HScript (`.hx`) y la base de FluxScript (`.flux`, `.fluxx`) |
| hscript | 2.6.0 | La base de RuleScript (no funciona con la 2.7 o más nueva) |
| rulescript | 0.2.0 | RuleScript (`.rhx`) y los módulos `.hxc` de V-Slice y Dave Engine |
| nxscript | 0.5.8 | NXScript (`.nx`, `.nxs`) |
| tjson | 1.4.0 | Leer los JSON de los charts |
| hxdiscord_rpc | 1.2.4 | El estado de Discord (opcional: sin ella el juego se compila igual) |
| hxvlc | 2.0.1 | Videos y el audio de los `.mp4` |
| flxanimate | git `768740a` | Los atlas de Adobe Animate |
| linc_luajit | git `1906c4a` | Lua (`.lua`, `.luag`, `.zs` y LuaSlice) |
| funkin.vis | git `22b1ce0` | El visualizador de audio del juego base (solo en los builds con `-D officialBuild`) |
| grig.audio | git `cbf91e2` | Lo usa funkin.vis |

Estas vienen incluidas en `source/flux/vendor/` y no hay que instalarlas: Flux3DRTXEngine 0.3.0 (joaquinalonso, EPL 2.0), FluxScript, SScript, Luau, ALE-HScript (AlejoGDOfficial, MIT), hxScript 2.1.0 (MeguminBOT, MIT), QuickJS-ng 0.18.0 (MIT), pocketpy 2.2.1 (blueloveTH, MIT), los tipos de Roblox de luau-roblox (Scythe Technology, MIT), dr_libs (dr_mp3, dr_flac y dr_wav de David Reid, dominio público o MIT-0), hscript-improved, hscript-plus, FunkinModchart, SKModChart, Moonchart, FoxLite (dwdvIl, MIT), el transpilador de ZS, unrar 7.13 (de Alexander Roshal, con su propia licencia) y el decodificador de `.7z` de 7-Zip 26.06 (de Igor Pavlov, dominio público), estos dos para instalar mods `.rar` y `.7z` desde GameBanana, el decodificador de ASTC de basis_universal (Binomial LLC, Apache 2.0), texture2ddecoder 1.0.6 (K0lb3, MIT) y stb_dxt 1.13 (Fabian Giesen y Sean Barrett, dominio público o MIT), estos tres para las texturas `.astc`. TScript, TScript clásico, FScript, EScript y MScript están hechos en Haxe dentro de SKEngine (`source/flux/langs/`), y Visual Script también (`source/flux/visualscript/`).

Antes de compilar, los scripts de `art/buildScripts` revisan las librerías y dicen cuál falta. Si falta alguna (por ejemplo "Library lime is not installed"), es que el setup no la pudo bajar o se cerró antes de tiempo: abre otra vez `setup\windows.bat` y espera a que diga **Listo** (las que ya están no se vuelven a bajar). Si en una línea sale `Error`, casi siempre es el internet; Lime es la más pesada. Para ver lo que hay, escribe `cmd` en la barra de direcciones de la carpeta de SKEngine y ejecuta `haxelib list`.

Si aparece "Could not load lime.ndll", se estaban usando las librerías de otro engine (por ejemplo el Lime de Git de V-Slice, que no trae `lime.ndll`): falta el paso 2. Si compilas a mano en tu carpeta de librerías de siempre, usa `haxelib set hscript 2.6.0` (RuleScript 0.2.0 no compila con hscript 2.7 o más nuevo).

Si compilas a mano con `haxelib run lime build windows` en vez de los `.bat`, escribe antes `set HAXELIB_PATH=%CD%\.haxelib` en la carpeta de SKEngine (en Linux y Mac, `export HAXELIB_PATH="$PWD/.haxelib"`). hxcpp 4.3.2 busca las librerías desde la carpeta de Haxe, donde no se ve `.haxelib`, y sin eso dice `Could not find haxelib "hxdiscord_rpc", does it need to be installed?` aunque esté instalada. Los scripts de `art/buildScripts` ya lo hacen.

Si no usas Discord, puedes compilar sin él: borra la línea `<define name="DISCORD_ALLOWED" />` de `Project.xml`.

Los scripts de debug (`build_x64-debug.bat` y `test_x64-debug.bat`) también necesitan `hxcpp-debug-server` (la instala el setup). Para jugar normal alcanza con `build_x64.bat`.

Las librerías quedan en la carpeta `.haxelib` dentro de SKEngine. Si bajas una versión nueva, copia esa carpeta a la carpeta nueva para no instalar todo otra vez.

Luau se compila junto con el juego desde `source/flux/vendor/luau` (necesita C++17; en Windows sirve el Visual Studio que instala `setup/windows-msvc.bat`). La máquina virtual de SScript también se compila con el juego (`source/flux/vendor/sscript/ssvm`, C++11), la de LuaJ (`source/flux/vendor/luaj`, C), QuickJS-ng y pocketpy (`source/flux/vendor/quickjs` y `pocketpy`, C11), unrar y 7-Zip (`source/flux/vendor/archives`) , el decodificador de ASTC (`source/flux/vendor/astc`) y el paso a DXT (`source/flux/vendor/texture2ddecoder` y `stb_dxt`). Por eso la primera compilación tarda un poco más.

Ejemplos: [`docs/flux-examples/`](docs/flux-examples). Para desactivar un lenguaje, comenta `NXSCRIPT_ALLOWED`, `RULESCRIPT_ALLOWED`, `HSCRIPT_PLUS_ALLOWED`, `HSCRIPT_IMPROVED_ALLOWED`, `LUAU_ALLOWED`, `LUAU_CLASSIC` (los `.luauc`), `LUAJ_ALLOWED`, `SSCRIPT_ALLOWED`, `TSCRIPT_ALLOWED` (los dos TScript), `FSCRIPT_ALLOWED`, `GDSCRIPT_ALLOWED`, `ALE_HSCRIPT_ALLOWED`, `HXSCRIPT_ALLOWED`, `JAVASCRIPT_ALLOWED` o `PYTHON_ALLOWED` en `Project.xml`. Para desactivar los `.luag`, comenta `LUA_GLOBAL_ALLOWED`.

Código: `source/flux/scripting/` (lenguajes y funciones de Lua), `source/flux/langs/` (los lenguajes hechos en Haxe para SKEngine: TScript, TScript clásico, FScript, EScript, MScript y GDScript), `source/flux/vm/` (el puente con las máquinas virtuales de JavaScript y Python), `source/flux/visualscript/` (Visual Script y su editor), `source/flux/gamebanana/` (el navegador de mods de GameBanana), `source/flux/vendor/archives/` (unrar y 7-Zip, para instalar `.rar` y `.7z`), `source/flux/graphics/`, `source/flux/vendor/astc/`, `texture2ddecoder/` y `stb_dxt/` (las texturas `.astc`), `source/flux/vendor/fluxscript/` (FluxScript, copia de su repo), `source/flux/vendor/luaj/` (LuaJ, copia de su repo), `source/flux/vslice/` (mods de V-Slice), `source/flux/vslice/modules/` (módulos `.hxc`), `source/flux/codename/` (mods de Codename), `source/flux/dave/` (mods de Dave Engine), `source/flux/modchart/` (modcharts), `source/flux/vendor/skmodchart/` (SKModChart, copia de su repo) y `source/flux/moonchart/` (charts de otros juegos).

---

![PsychionalEngineLogo](docs/img/PsychEngineLogoTweak.png)

Engine originally used on [Mind Games Mod](https://gamebanana.com/mods/301107), intended to be a fix for the vanilla version's many issues while keeping the casual play aspect of it. Also aiming to be an easier alternative to newbie coders.

## Installation:

Refer to [the Build Instructions](/docs/BUILDING.md)

## Customization:

If you wish to disable things like *Lua Scripts* or *Video Cutscenes*, you can refer to the `Project.xml` file.

Inside `Project.xml`, you will find several variables to customize Psych Engine to your liking.

To start you off, disabling *Video Cutscenes* should be simple, simply delete the line `"VIDEOS_ALLOWED"` or comment it out by wrapping the line in XML-like comments, like this: `<!-- YOUR_LINE_HERE -->`

Same goes for *Lua Scripts*, comment out or delete the line with `LUA_ALLOWED`, this and other customization options are all available within the `Project.xml` file.

## Softcoding (.lua/.hx)
For this you can head over to [the wiki](https://shadowmario.github.io/psychengine.lua)

There you can learn how to use the 212 PlayState funcions in your mod!

## Credits:
* Shadow Mario - Main Programmer and Head of Psych Engine.
* Riveren - Main Artist/Animator of Psych Engine.

### Special Thanks
* bbpanzu - Ex-Team Member (Programmer).
* crowplexus - HScript Iris, Input System v3, and Other PRs.
* Kamizeta - Creator of Pessy, Psych Engine's mascot.
* MaxNeton - Loading Screen Easter Egg Artist/Animator.
* Keoiki - Note Splash Animations and Latin Alphabet.
* SqirraRNG - Crash Handler and Base code for Chart Editor's Waveform.
* EliteMasterEric - Runtime Shaders support and Other PRs.
* MAJigsaw77 - .MP4 Video Loader Library (hxvlc).
* iFlicky - Composer of Psync, Tea Time and some sound effects.
* KadeDev - Fixed some issues on Chart Editor and Other PRs.
* superpowers04 - LUA JIT Fork.
* CheemsAndFriends - Creator of FlxAnimate.
* Ezhalt - Pessy's Easter Egg Jingle.
* MaliciousBunny - Video for the Final Update.
* Fla-man-Max - LuaSlice (SKEngine usa su API de Lua para los mods de LuaSlice).
* [The Funkin' Crew](https://github.com/FunkinCrew/Funkin) - V-Slice (Apache 2.0; la capa de los mods de V-Slice sigue su código, y algunos efectos y sombreadores salen de ahí: `source/flux/vslice/`).
* [MaybeMaru](https://github.com/MaybeMaru/flixel-animate) - flixel-animate (MIT; los atlas de Animate de los mods de V-Slice, en `source/flux/vendor/flixelanimate` con su licencia).
* [VeritonR](https://github.com/VeritonR/Vortex-Engine) - Vortex Engine (la idea de que un engine de Psych corra los scripts de canciones, escenarios y personajes de V-Slice; el código es de SKEngine).
* Roberto Ierusalimschy, Waldemar Celes y Luiz Henrique de Figueiredo (PUC-Rio) - [Lua](https://www.lua.org) (MIT; LuaJ es un fork de Lua 5.5, en `source/flux/vendor/luaj` con su licencia).
* Tobias Glasmachers - TScript (SKEngine trae un intérprete hecho en Haxe que sigue su documentación).
* Kevery - TScript clásico, el TScriptVM y TSCompiler (SKEngine trae un intérprete hecho en Haxe que sigue su compilador y sus demos).
* Magnus Opera (FScriptLang) - FScript (SKEngine trae un intérprete hecho en Haxe que sigue su parser, su evaluador y su documentación).
* Claudius Jähn (y Benjamin Eikel) - EScript (MIT; SKEngine trae su parser, compilador y máquina rehechos en Haxe, siguiendo EScript 0.7.2).
* Chris Rink - mscript (Apache 2.0; SKEngine trae su lexer y su parser rehechos en Haxe y completa lo que su máquina virtual no tenía; ver `source/flux/langs/mscript/LICENSE-mscript.txt`).
* Juan Linietsky, Ariel Manzur y los colaboradores de [Godot Engine](https://godotengine.org) - GDScript (MIT; SKEngine trae un intérprete propio, hecho en Haxe siguiendo su documentación, sin código de Godot. SKEngine no es parte de Godot).
* [AlejoGDOfficial](https://github.com/ALE-Foundation/ALE-HScript) - ALE-HScript y ALE Psych (MIT; en `source/flux/vendor/alehscript`). Parte de sus macros son de RuleScript, de Kriptel.
* [MeguminBOT](https://github.com/MeguminBOT/hxscript) - hxScript (MIT; en `source/flux/vendor/hxscript` con su licencia).
* Fabrice Bellard, Charlie Gordon, Ben Noordhuis y Saúl Ibarra Corretgé - [QuickJS-ng](https://github.com/quickjs-ng/quickjs) (MIT; en `source/flux/vendor/quickjs` con su licencia).
* [blueloveTH](https://github.com/pocketpy/pocketpy) y colaboradores - pocketpy (MIT; en `source/flux/vendor/pocketpy` con su licencia).
* Viktor Kovacs - VisualScriptEngine (MIT; Visual Script de SKEngine sigue su motor de nodos, sus nodos y su editor, rehechos en Haxe; ver `source/flux/visualscript/LICENSE-VisualScriptEngine.txt`).
* BrenoCooler98 y StefanDeluxe93 (MultiSliceCrew) - MultiSlice (Apache 2.0; el navegador de mods de GameBanana de SKEngine está adaptado de su navegador, su cliente de la API, su instalador y su lectura de `.rar` y `.7z`, la idea de buscar los archivos de los mods sin importar mayúsculas, la lectura de las palancas del control y sus funciones de Lua, y la lectura de las texturas `.astc` en la CPU; ver `source/flux/gamebanana/LICENSE-MultiSlice.txt`). También de ellos: la idea de los scripts en JavaScript y Python, y las copias de QuickJS-ng y pocketpy, que salen de su extension-javascript y su extension-python (MIT).
* Alexander Roshal - unrar (licencia de unRAR, ver `source/flux/vendor/archives/unrar/license.txt`; para instalar mods `.rar`).
* Igor Pavlov - 7-Zip (dominio público; su decodificador de `.7z`, para instalar mods `.7z`).
* Binomial LLC (Rich Geldreich) y el Android Open Source Project - el decodificador de ASTC de basis_universal, que es el de dEQP (Apache 2.0; ver `source/flux/vendor/astc/LICENSE` y `NOTICE`; para las texturas `.astc`).
* [K0lb3](https://github.com/K0lb3/texture2ddecoder) - texture2ddecoder (MIT; con código de [Ishotihadus](https://github.com/Ishotihadus/mikunyan), [Perfare](https://github.com/Perfare/AssetStudio) y [Maratyszcza](https://github.com/Maratyszcza/FP16)). [Fabian Giesen y Sean Barrett](https://github.com/nothings/stb) - stb_dxt (dominio público o MIT). Con los dos, los `.astc` pasan a DXT en la PC (en `source/flux/vendor/texture2ddecoder` y `stb_dxt`).
* TheZoroForce240, UncertainProd, EdwhakKB, Vortex2Oblivion y Glowsoony - Modcharting Tools y sus forks (Apache 2.0; SKModChart trae sus modificadores).
* [Mikolka9144](https://github.com/Psych-Slice/P-Slice) - P-Slice (Apache 2.0; SKEngine trae su API de Lua, los stickers, sus eventos y la Nene con ABot, en `source/flux/pslice/`).
* [NMV Team](https://github.com/NMVTeam/NightmareVision) - NightmareVision (Apache 2.0; SKEngine lee los mods de NightmareVision siguiendo sus carpetas, sus clases, sus callbacks de scripts y sus eventos, en `source/flux/nightmarevision/`; la idea de mostrarlos en las rutas de Psych es de MultiSlice).
* dwdvIl (con ayuda de Kuru-Bot) - FoxLite (MIT; el motor 3D, en `source/flux/vendor/foxlite` con su licencia).
* [It'z Miles](https://github.com/GO-Miles/parallaxLT) - parallaxLT (Apache 2.0; los pisos y paredes de `makeParallaxSprite`, en `source/flux/vendor/parallaxlt` con su licencia).
* [Blossomical](https://github.com/Blossomical/flixel-perspective) - flixel-perspective, y [TheZoroForce240](https://github.com/TheZoroForce240/FlxPerspective) - FlxPerspective (MIT; de ahí sale la idea de `tilt3D`).
* [ZSolarDev](https://github.com/ZSolarDev/FoxPhysX) - FoxPhysX (MIT; de ahí sale la idea de ponerle física a FoxLite).
* [lunarcleint](https://github.com/lunarcleint/3D-HaxeFlixel) y Ne_Eo - Flx3D (MIT), y los autores de [Away3D](https://github.com/openfl/away3d) (Apache 2.0). SKEngine tiene sus clases más usadas hechas de nuevo encima de FoxLite, con sus mismos nombres y medidas (`source/flux/foxlite/away/`).
* David Reid - dr_libs (dr_mp3, dr_flac y dr_wav, dominio público o MIT-0; el audio `.mp3`, `.flac` y `.wav` de los mods).
* [Cheetah e IamDanteDev](https://github.com/Cheetahbrawl291/FNFCheetahEngine) - Cheetah Engine (Apache 2.0; de ahí salen las ideas de los colores de flechas para daltónicos, del temblor de la cámara, del tamaño de las letras de los menús, del calibrador de retraso, del modo seguro de los archivos, de los mixes de Freeplay, del editor de menús, del editor de logros, de los eventos de la ventana, del cursor que cambia y de abrir un archivo adentro de otro al instalar mods, hechas de nuevo para SKEngine). Sus eventos de la ventana usan SL-Windows-API, de [Slushi](https://github.com/Slushi-Github); los de SKEngine no, pero siguen sus nombres.
* Abbie Gonzalez - OpenDyslexic (SIL Open Font License 1.1; la letra para dislexia, en `assets/fonts` con su licencia).
* [xUsoCarrusoX3](https://github.com/xUsoCarrusoX3/Uli-engine) - Uli Engine (Apache 2.0; de ahí salen las ideas de la resolución de dibujo, la calidad de los shaders, el fondo de los carriles y la cuenta antes de tu turno, hechas de nuevo para SKEngine).
* [JordanSantiago](https://github.com/JordanSantiagoYT/FNF-JS-Engine) - JS Engine (Apache 2.0; las opciones de SK Options > Optimización vienen de las suyas, hechas de nuevo para Psych 1.0).

***

# Features

## Attractive animated dialogue boxes:

![Animated Dialogue Boxes](docs/img/dialogue.gif)

## New Main Menu
* A brand new menu that makes your experience even better!
![Main Menu](docs/img/MainMenu.png)

## Mod Support
* Probably one of the main points of this engine, you can code in .lua files outside of the source code, making your own weeks without even messing with the source!
* Comes with a Mod Organizing/Disabling Menu.
![Mod Support](docs/img/ModsMenu.png)


## Atleast one change to every week:
### Week 1:
  * New Dad Left sing sprite
  * Unused stage lights are now used
  * Dad Battle has a spotlight effect for the breakdown
### Week 2:
  * Both BF and Skid & Pump does "Hey!" animations
  * Thunders does a quick light flash and zooms the camera in slightly
  * Added a quick transition/cutscene to Monster
### Week 3:
  * BF does "Hey!" during Philly Nice
  * Blammed has a cool new colors flash during that sick part of the song
### Week 4:
  * Better hair physics for Mom/Boyfriend (Maybe even slightly better than Week 7's :eyes:)
  * Henchmen die during all songs. Yeah :(
### Week 5:
  * Bottom Boppers and GF does "Hey!" animations during Cocoa and Eggnog
  * On Winter Horrorland, GF bops her head slower in some parts of the song.
### Week 6:
  * On Thorns, the HUD is hidden during the cutscene
  * Also there's the Background girls being spooky during the "Hey!" parts of the Instrumental

## Cool new Chart Editor changes and countless bug fixes
![Chart Editor](docs/img/chart.png)
* You can now chart "Event" notes, which are bookmarks that trigger specific actions that usually were hardcoded on the vanilla version of the game.
* Your song's BPM can now have decimal values
* You can manually adjust a Note's strum time if you're really going for milisecond precision
* You can change a note's type on the Editor, it comes with five example types:
  * Alt Animation: Forces an alt animation to play, useful for songs like Ugh/Stress
  * Hey: Forces a "Hey" animation instead of the base Sing animation, if Boyfriend hits this note, Girlfriend will do a "Hey!" too.
  * Hurt Notes: If Boyfriend hits this note, he plays a miss animation and loses some health.
  * GF Sing: Rather than the character hitting the note and singing, Girlfriend sings instead.
  * No Animation: Character just hits the note, no animation plays.

## Multiple editors to assist you in making your own Mod
![Master Editor Menu](docs/img/editors.png)
* Working both for Source code modding and Downloaded builds!

## Story mode menu rework:
![Story Mode Menu](docs/img/storymode.png)
* Added a different BG to every song (less Tutorial)
* All menu characters are now in individual spritesheets, makes modding it easier.

## Credits menu
![Credits Menu](docs/img/credits.png)
* You can add a head icon, name, description and a Redirect link for when the player presses Enter while the item is currently selected.

## Awards/Achievements
* The engine comes with 16 example achievements that you can mess with and learn how it works (Check Achievements.hx and search for "checkForAchievement" on PlayState.hx)
![Achievements](docs/img/Achievements.png)

## Options menu:
* You can change Note colors, Delay and Combo Offset, Controls and Preferences there.
 * On Preferences you can toggle Downscroll, Middlescroll, Anti-Aliasing, Framerate, Low Quality, Note Splashes, Flashing Lights, etc.
![Options](docs/img/Options.png)

## Other gameplay features:
* When the enemy hits a note, their strum note also glows.
* Lag doesn't impact the camera movement and player icon scaling anymore.
* Some stuff based on Week 7's changes has been put in (Background colors on Freeplay, Note splashes)
* You can reset your Score on Freeplay/Story Mode by pressing Reset button.
* You can listen to a song or adjust Scroll Speed/Damage taken/etc. on Freeplay by pressing Space.
* You can enable "Combo Stacking" in Gameplay Options. This causes the combo sprites to just be one sprite with an animation rather than sprites spawning each note hit.


#### Psych Engine by ShadowMario, Friday Night Funkin' by ninjamuffin99
