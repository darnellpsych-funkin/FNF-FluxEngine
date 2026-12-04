# Avisos de terceros

## FNF Modcharting Tools

El código de `src/modcharting/` está basado en **FNF Modcharting Tools** y sigue con la
licencia Apache 2.0 (texto completo en [LICENSE-Apache-2.0.txt](LICENSE-Apache-2.0.txt)):

- Modcharting Tools 1.0.1 — https://github.com/TheZoroForce240/FNF-Modcharting-Tools
  (TheZoroForce240, UncertainProd)
- Fork de EdwhakKB — https://github.com/EdwhakKB/FNF-Modcharting-Tools
  (TheZoroForce240, UncertainProd, EdwhakKB, Vortex2Oblivion, Glowsoony y colaboradores)
- Fork de Glowsoony — https://github.com/Glowsoony/FNF-Modcharting-Tools
  (TheZoroForce240, UncertainProd, EdwhakKB, Vortex2Oblivion, Glowsoony y colaboradores)

Modcharting Tools da crédito a NotITG (inspiración) y OpenITG (cuentas de algunos modificadores).

Cambios de FluxModChart (cada archivo dice los suyos al principio):

- `Modifier.hx`: los modificadores del fork de EdwhakKB, con `BeatX/Y/Z` del fork de Glowsoony, la clase
  base con lo que agregó ese fork (`update`, `doesUpdate`, `step`...), `TimeVector` sin lime y `ArrowPath`
  con las rutas de Psych.
- `ModifiersGlow.hx`: los modificadores que solo tiene el fork de Glowsoony, con el `Conductor` y el
  `PlayState` de Psych.
- `variants/original` y `variants/glow`: las clases que cambian entre versiones.
- `PlayfieldRenderer.hx`: ya no dibuja; calcula las posiciones para FunkinModchart.
- `ModchartFile.hx`, `ModchartFuncs.hx`, `ModTable.hx`, `ModchartEventManager.hx`, `ModchartUtil.hx`,
  `NoteMovement.hx`, `NotePositionData.hx`, `Playfield.hx`, `SimpleQuaternion.hx`: adaptados a Psych Engine
  0.7/1.0 y a FunkinModchart.
- `ModTween.hx`: nuevo (hace las mismas cuentas que los FlxTween que usaba Modcharting Tools).

## FunkinModchart

FluxModChart usa **FunkinModchart** (https://github.com/TheoDevelops/FunkinModchart, TheoDev, licencia
Apache 2.0) para dibujar. No viene en este repositorio.
