# FoxLite (en los engines de Flux)

[FoxLite](https://github.com/dwdvIl/foxlite) es el motor 3D para HaxeFlixel de **dwdvIl**, con ayuda de Kuru-Bot (licencia MIT, en
`LICENSE`). Acá está la versión **0.3.0** (commit `46183555`): `src/foxlite` y `shaders/foxlite`. Los shaders van adentro del juego
(`flux.foxlite.FoxShaderFiles`): no se copian a `assets/`.

Los cambios están marcados con `Flux:` en el código, y son para nuestros engines: si algo del 3D falla acá, el aviso es para
Flux y no para FoxLite.

**Para que use los archivos de los mods**
- Lee con `flux.foxlite.FoxAssets` en vez de `lime.utils.Assets` (`FoxShader`, `FoxTexture`, `FoxLoaderUtil`, `FoxGLTFLoader`,
  `FoxMTLLoader`), y `FoxRenderer.initLibs` busca los modelos, imágenes y shaders en los mods.
- `FoxLog.onWarning`: los avisos se ven en la pantalla.
- Queda lista sola la primera vez que se usa (`FoxRenderer.getContext`): no hace falta llamar a `FoxRenderer.initLibs()`.
- Lo que es para FoxLite como mod de V-Slice (`#if (funkin && polymod)`) solo se usa con `foxlite_polymod`: acá está compilado.
- `toString` en `FoxBasic` y `FoxRenderPass`, para que un script `.hxc` pueda heredar de las clases de FoxLite.

**Modelos `.glb` y `.gltf`** (con `flux.foxlite.FluxGLTF`)
- Se leen también los que no son de Blender: objetos con `matrix` o sin nombre, mallas sin índices, normales o tangentes, datos
  intercalados, animaciones con curvas cúbicas, materiales `KHR_materials_pbrSpecularGlossiness`, `KHR_texture_transform`, texturas sin
  `sampler`, nombres de archivo con espacios.
- Las mallas con varios materiales se dibujan enteras, y cada material tiene sus propias opciones.
- Los colores pintados en los vértices (`COLOR_0`) se ven solos (había que cambiarle el shader al material), y `FoxMaterial.name` es el
  nombre del material en el archivo.
- Los modelos con huesos se ven donde se los pone (se les sumaba dos veces la posición), y dos copias del mismo archivo se animan por
  separado.

**Modelos `.obj`**
- Varios materiales por objeto, caras de más de cuatro lados, números negativos, vértices antes del primer objeto y caras sin
  normales. Las imágenes del `.mtl` se buscan al lado del modelo y en `images/`.

**Placas de video viejas** (OpenGL 3.1, como la Intel HD 2000)
- El shader de los materiales no compilaba y todo quedaba negro: `inverse()` se usa recién desde GLSL 1.50 (antes se calcula), las
  marcas de los `#include` son comentarios (eran un `#pragma` con `#` en el medio) y se pide `GL_ARB_shader_texture_lod`.
- `FoxShader.compileOlder`: si un shader no compila con la versión de GLSL de la placa, se prueba con la 1.20 y la 1.10. Si tampoco, el
  error sale en la pantalla (estaba solo en la consola).
- `FoxFramebuffer`: primero se le pone el color y después la profundidad, así no avisa `FRAMEBUFFER NOT COMPLETE` mientras se arma.
  `complete` dice si la placa lo aceptó.

**Dibujo**
- La niebla con `VERTEX_LIGHTING` y las sombras en OpenGL ES 2 (`shadow2DEXT`) no compilaban.
- `FoxShader.parkShadowSamplers`: los samplers de sombra que no se usan van a una unidad aparte (con la 0, WebGL y algunas placas no
  dibujan).
- `FoxTextureBuffer`: la textura de los huesos se podía quedar sin sus parámetros al cambiar de largo, y el modelo se deformaba.
- `FoxMaterial`: `uScattering`, `uEmissive` y `uSpecular` siempre se mandan (quedaban los del material anterior), y `copy` copia también
  las listas (cambiar el color de la copia cambiaba el del original).
- Funciona también con las versiones de Lime y OpenFL de Psych 1.0.4 (`flux.foxlite.FoxCompat`).
- Varias escenas a la vez: cada una sabe si tiene que armarse de nuevo (solo se veía la primera).
- `EulerOrder.XYZ`, el orden de giro de Away3D (para `flux.foxlite.away`).
- `FoxMesh.copy` se dibuja (no copiaba `lods`), las sombras con `castShadows = false` no mezclan las mallas, y los giros justos de 90
  grados no dan `NaN`.
