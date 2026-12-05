# Tipos de Roblox para los `.luau` de Flux

Estos archivos vienen de luau-roblox (Scythe Technology, licencia MIT: ver `LICENSE`). Flux los mete dentro del juego al compilar
(`LuauBuild.robloxModules`) y los carga la primera vez que un script usa `Color3`, `Vector2`, `Enum`...

Cambios de Flux (cada archivo dice los suyos arriba):

- Los `require("./X")` pasan a `require("@roblox/X")`.
- Los valores (un Color3, un Vector2...) no se pueden cambiar (`table.freeze`), como en Roblox.
- `Helper`: `ValuesHash` ya no usa md5 (Flux no trae el polyfill de luau-roblox).
- `Color3`: la caché usa los valores exactos, `fromHSV` toma el tono de 0 a 1 como Roblox y se agregaron `Lerp`, `ToHSV` y `ToHex`.
- `Vector2`: `Magnitude`, `Unit`, `Lerp`, `Dot`, `Cross`, `Angle`, `Abs`, `Ceil`, `Floor`, `Sign`, `Max`, `Min`, `FuzzyEq`, el signo menos y `zero`/`one`/`xAxis`/`yAxis`.
- `Vector3`: `Magnitude`, `Unit`, `Lerp` y `FuzzyEq`.
- `UDim2`: los métodos se encuentran desde un UDim2 y se agregaron `fromScale`, `fromOffset` y `Lerp`.
- `CFrame`: se agregaron `CFrame.new(x, y, z)`, `X`/`Y`/`Z` y sumar o restar un `Vector3` (no tiene rotaciones).
- `Enums`: solo `EasingStyle` y `EasingDirection` (luau-roblox los arma con la base de datos de Roblox, que es muy grande).
- `DateTime`: sale del polyfill de luau-roblox y se completaron las partes que faltaban con `os.date` y `os.time`.
- `init`: nuevo; `require("@roblox")` devuelve todos los tipos juntos.

Los demás archivos (`BrickColor`, `ColorSequence`, `NumberRange`, `Ray`, `Rect`, `UDim`, `Enum`, `EnumItem`...)
solo cambian en eso.
