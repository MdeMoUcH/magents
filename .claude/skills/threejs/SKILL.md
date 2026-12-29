---
name: threejs
description: Reglas para tareas de una web PHP con experiencias 3D hechas con three.js, en cada fase de /tarea. La activa el triaje cuando la tarea toca 3D.
user-invocable: false
---

# Experiencias 3D con three.js

La lee cada fase solo si «Skills de dominio» de `triaje.md` dice `threejs`, y solo su apartado más «Base común», «Métodos de prueba aceptados» y «En Node». En lo que trata, manda sobre lo general de cada fase.

Lo que hunde una escena 3D en una web casi nunca se ve leyendo el código como siempre: memoria que no se libera, un modelo que pesa demasiado para un móvil, una página en blanco sin WebGL o una animación que gasta batería sin que nadie la vea. Esta skill existe para que cada fase lo mire.

## Copia local de three.js

- Va en `js/vendor/three/<versión>/`, con la versión de npm (por ejemplo, `0.170.0`): `build/`, `LICENSE` y solo los complementos de `examples/jsm/` que se usen, con su misma ruta relativa y los archivos que ellos importan. Un proyecto tiene **una sola versión**: todo se importa de esa carpeta, y actualizarla es una tarea aparte, porque la API cambia entre versiones.
- La versión instalada se lee en el código: `grep -o "REVISION = '[0-9]*'" js/vendor/three/*/build/three.core.js js/vendor/three/*/build/three.module.js 2>/dev/null`.
- Los agentes no la descargan: no tienen red. La descarga el usuario, con esta orden desde la raíz del proyecto, cambiando la versión y añadiendo al final cada complemento como `package/examples/jsm/<ruta>`:
  ```bash
  v=0.170.0
  curl -fLO "https://registry.npmjs.org/three/-/three-$v.tgz"
  mkdir -p "js/vendor/three/$v"
  tar -xzf "three-$v.tgz" -C "js/vendor/three/$v" --strip-components=1 package/build package/LICENSE package/examples/jsm/controls/OrbitControls.js
  rm "three-$v.tgz"
  ```
- Las dependencias de un complemento se ven en sus `import`: `grep -ho "from '[^']*'" js/vendor/three/<versión>/examples/jsm/<ruta>`. Las que empiezan por `three` van por el import map; las relativas (`../utils/…`) tienen que estar también en la copia.
- La página carga three.js con un import map, antes de cualquier `<script type="module">`:
  ```html
  <script type="importmap">
  { "imports": {
    "three": "./js/vendor/three/0.170.0/build/three.module.js",
    "three/addons/": "./js/vendor/three/0.170.0/examples/jsm/"
  } }
  </script>
  ```
  Cada dirección empieza por `./`, `../` o `/`: sin eso el navegador la descarta y `three` no se resuelve. Por lo demás, como construya el proyecto las de sus otros estáticos: en CFW, relativas, con `./` y sin `/` inicial (skill `cfw`), y comprobadas desde una página en subcarpeta, porque una ruta relativa se resuelve contra la URL de la página.
- Nada se carga de un CDN ni de otro origen.

## Recursos

- Modelos y texturas en `img/3d/`: los pone el usuario o se generan por código (geometrías de three.js, texturas pintadas en un `canvas`). Formato de modelo: glTF binario (`.glb`).
- Cada recurso de terceros tiene su línea en `img/3d/LICENCIAS.md`: archivo, origen (URL o autor), licencia y si exige atribución. Si la exige, la web la muestra. Un recurso sin línea es una duda del triaje.
- Compresión opcional (Draco para geometría, KTX2 para texturas): reduce mucho el peso, pero necesita sus decodificadores en la copia local (`examples/jsm/libs/draco/` o `libs/basis/`) y se hace fuera del flujo, con herramientas de Node y red. Si un modelo pasa del presupuesto, el triaje propone al usuario comprimirlo, con la orden exacta.

## Base común

- **Un módulo por escena**, con esta forma, para que se pueda probar y desmontar:
  ```js
  export function crear(contenedor, opciones = {}) {
  	// … monta la escena dentro de contenedor
  	return { renderer, destruir };   // renderer es null si se mostró el contenido alternativo
  }
  ```
  `destruir()` deja todo como antes: para el bucle (`renderer.setAnimationLoop(null)`), quita los listeners y observadores, llama a `dispose()` de cada geometría, material, textura, controles y destino de render que haya creado, y después a `renderer.dispose()`, y quita el `canvas` del contenedor. Nada global: ni variables en `window` ni listeners que sobrevivan.
- **Sin WebGL**: three.js actual necesita WebGL 2. Compruébalo antes de crear el renderer (`WebGL.isWebGL2Available()` de `three/addons/capabilities/WebGL.js`) y, si no está, muestra en el contenedor un contenido alternativo útil: una imagen fija, un texto o lo esencial de la experiencia. Nunca la página en blanco ni un error en la consola. Lo mismo si el renderer pierde el contexto (`webglcontextlost`).
- **Lo que importa no está solo en 3D**: el texto, los precios o los enlaces que la experiencia enseñe están también en HTML. El `canvas` lleva `role="img"` y `aria-label` si solo se mira; si se maneja, controles de teclado y una forma de hacerlo sin 3D.
- **Bucle**: `renderer.setAnimationLoop`, nunca `setInterval`. Para cuando la escena no se ve (`IntersectionObserver`, `visibilitychange`) y, si no hay animación, renderiza solo cuando algo cambia.
- **Movimiento**: con `prefers-reduced-motion: reduce`, sin animaciones automáticas ni cámara que se mueva sola.
- **Tamaño**: el renderer sigue al contenedor (`ResizeObserver`, no `resize` de la ventana) y usa `renderer.setPixelRatio(Math.min(devicePixelRatio, 2))`.
- **Color**: texturas de color con `texture.colorSpace = SRGBColorSpace`; las de datos (normales, rugosidad), sin cambiarlo.
- **Carga**: indicador de progreso si tarda (`LoadingManager`), y un error de carga muestra el contenido alternativo, no una escena vacía.
- **Presupuestos**: los fija el triaje para cada escena. Orientativos, si no hay motivo para otros:

  | | Decorativa | Resto |
  |---|---|---|
  | Peso de los recursos 3D (sin la librería) | 1 MB | 5 MB |
  | Triángulos en pantalla | 20 000 | 100 000 |
  | Dibujados por fotograma (`renderer.info.render.calls`) | 20 | 100 |
  | Lado mayor de una textura | 1024 px | 2048 px |

## Métodos de prueba aceptados

Sirven en cualquier tarea con esta skill, sin preguntar al usuario ni anotarlos como decisión de un encargo, y no dejan un criterio en `PARCIAL`. Di en «Sin probar» lo que no cubren, como un aparato real:

- La página sonda de `herramientas/sonda.html`, con sus opciones `sin-webgl` y `reducir`.
- Eventos de puntero, teclado, rueda y toque enviados con `evaluate_script` al `canvas` o a la ventana, y un mando o unas gafas simulados sustituyendo `navigator.getGamepads` o `navigator.xr` en la página, sin tocar el código de la web.
- Ejecutar en Node módulos de la escena con `herramientas/cargador.mjs` («En Node»).

Cualquier otro, como cambiar un archivo de la web, sigue pidiéndose en «Necesidades de prueba».

## En Node

Para comprobar cálculos, estados, recuentos o fugas sin abrir el navegador, con el `node` del equipo. No escribas otro cargador:

```bash
node --import ./.claude/skills/threejs/herramientas/cargador.mjs .magents/tareas/<id>/tmp/prueba.mjs
```

Se ejecuta desde la raíz del proyecto. `three` y `three/addons/` salen de la copia local y el DOM es mínimo, con un contenedor de 800 × 600. `WebGLRenderer` no dibuja: cuenta triángulos, llamadas, geometrías y texturas en `info`, sin descontar lo que queda fuera de cámara. Tu script importa el módulo de la escena y tiene `magents`: `fotograma(ms)` avanza la animación, `escuchas()` lista los listeners y observadores vivos y `animando()` dice cuántos bucles siguen. `SIN_WEBGL=1` delante simula un equipo sin WebGL, y `RAIZ_WEB=<carpeta>` usa el three.js y el código de otra copia, como la de antes de la tarea. Si a la escena le falta algo del DOM, añádelo en tu script, no en la skill.

No sustituye a Firefox: no hay imagen, ni sombreadores, ni rendimiento. Lo que se ve, los errores de WebGL y los presupuestos se comprueban en el navegador.

## Por tipo

- **Visor de un modelo**: cámara y controles (`OrbitControls`) con límites, para que no se pierda el modelo ni se entre en él; luces o entorno que lo dejen legible; carga progresiva con un póster mientras tanto.
- **Escena decorativa**: detrás del contenido, sin taparlo ni robarle los eventos (`pointer-events: none` si no se maneja); la más estricta en peso y batería, y la primera que se apaga con «reducir movimiento».
- **Interactiva o configurador**: la selección con `Raycaster` y coordenadas del puntero relativas al `canvas`; el estado (color, pieza elegida) fuera de la escena, en un objeto propio, para que la interfaz HTML y la escena lean lo mismo; cada opción también con teclado y en HTML.
- **Narrativa con scroll**: la escena lee la posición del scroll en el bucle, no en cada evento `scroll`; el contenido sigue siendo legible sin la escena, y con «reducir movimiento» se ve en su estado final.
- **Minijuego**: de diseño original, no una copia de un juego existente; bucle con el tiempo real entre fotogramas (`Clock`, o `Timer` si la versión lo trae), pausa al perder el foco o la visibilidad, y controles táctiles además de teclado.

## Triaje

- **Cuándo**: la tarea pide algo en 3D, o el código afectado importa three.js (`grep -rlE "from ['\"]three|three/addons|js/vendor/three" --include=*.js --include=*.php --include=*.html --include=*.tpl . | grep -v '^./js/vendor/'`). Pon entonces `threejs` en «Skills de dominio», con las partes del plan a las que se aplica.
- **Copia**: comprueba que existe y su versión, y que están los complementos que el plan usa con sus dependencias. Si falta algo, ponlo en «Pendiente del usuario» con la orden exacta de «Copia local de three.js», y di en «Necesidades de prueba» que sin ella no se puede probar. Si el proyecto ya usa otra versión, se usa esa.
- **Recursos**: cada archivo de `img/3d/` que use el plan existe (`ls -l`), con su peso, y con su línea en `img/3d/LICENCIAS.md` si es de terceros. Lo que falte va en «Pendiente del usuario»; un recurso sin licencia anotada, en «Dudas». Si se puede generar por código sin perder lo que la tarea pide, propónlo como supuesto.
- **Plan**: el tipo de experiencia, el módulo de cada escena con su ruta, los presupuestos y qué se muestra sin WebGL. Los criterios incluyen siempre: se ve en escritorio y en móvil; la consola sin errores ni avisos de WebGL; los presupuestos; sin WebGL sale el contenido alternativo; `destruir()` libera todo; y «reducir movimiento» si hay animación.
- **Necesidades de prueba**: la página sonda de «Pruebas» (`magents-sonda-3d.html`), con la página y el módulo que hay que pasarle. No pidas permiso para los métodos de «Métodos de prueba aceptados» de esta skill.

## Desarrollo

Sigue «Base común» y el apartado del tipo. Además:
- Importa solo de `three` y `three/addons/…`, nunca de una ruta a la copia: así la versión está en un solo sitio, el import map.
- Lo que crees, destrúyelo: anota en tu informe qué libera `destruir()` y qué no hace falta liberar.
- No metas código de pruebas en la web (contadores en `window`, parámetros de depuración): lo que necesiten las pruebas lo da `crear()` o lo hace la página sonda.
- Si un modelo o una textura no está, no lo sustituyas por otro de fuera: genera algo por código si el plan lo prevé, o dilo en tu informe.

## Revisión de código

Bloqueante, además de lo habitual:
- `destruir()` que no para el bucle, deja listeners u observadores, o no llama a `dispose()` de algo que la escena crea (geometrías, materiales, texturas, controles, destinos de render, el renderer).
- Sin comprobación de WebGL 2 o sin contenido alternativo; un error de carga que deja la escena vacía.
- Un recurso o una suma de recursos fuera del presupuesto del triaje (`ls -l img/3d/`), o una textura mayor que su lado máximo.
- Imports a rutas de la copia en lugar de `three`, dos versiones de three.js, o algo cargado de otro origen.
- Objetos, geometrías o materiales creados dentro del bucle en cada fotograma.
- Animación que no para cuando no se ve o que no respeta «reducir movimiento».
- Lo esencial solo dentro del `canvas`, o una experiencia que se maneja solo con el ratón.

## Revisión de seguridad

- Ningún recurso, script ni decodificador de otro origen.
- Nada de lo que muestra la escena o su interfaz (etiquetas HTML, `CSS2DRenderer`, textos de un modelo) entra con `innerHTML` sin escapar si viene de datos.
- Un modelo o una URL de recurso que venga del usuario (subida o parámetro): tipo y tamaño limitados en el servidor, ruta sin `..` y servida desde una carpeta sin ejecución de PHP; los cargadores de three.js leen formatos complejos, así que nunca una URL arbitraria.
- Si la web tiene una CSP, el import map en línea y los workers de los decodificadores tienen que caber en ella sin `unsafe-eval`.

## Pruebas

Lo de siempre, más esto. No midas fotogramas por segundo: dependen de la tarjeta gráfica del equipo, y reducir la ventana no simula un móvil; se comprueban los presupuestos.

1. **WebGL**: anota en `progreso.md` si hay WebGL 2 y qué tarjeta usa Firefox (`evaluate_script`: `const gl = document.createElement('canvas').getContext('webgl2'); return gl ? gl.getParameter(gl.RENDERER) : 'sin WebGL 2'`). Si pinta por software, dilo en el informe: lo visual vale, el rendimiento no.
2. **En la web**: captura en escritorio y en móvil (`set_viewport_size`); la escena se ve y no tapa el contenido; consola sin errores ni avisos de WebGL; en la red, el peso de cada recurso 3D frente al presupuesto. Las capturas de una escena animada no se repiten igual: se comparan mirándolas.
3. **Interacción**: con `evaluate_script`, eventos de puntero sobre el `canvas` (`pointerdown`, `pointermove`, `pointerup` con `clientX`/`clientY` dentro de él) o de teclado, y captura antes y después. Si los controles llaman a `setPointerCapture`, un evento simulado puede fallar: prueba en la página sonda, que lo anula, y dilo en el informe.
4. **En la página sonda**, que creas y borras tú («Temporales» de `magents-normas`). No la escribas: cópiala con `cp .claude/skills/threejs/herramientas/sonda.html magents-sonda-3d.html`, en la raíz servida por la web, y ábrela así, con rutas relativas a ella:
   `magents-sonda-3d.html?pagina=<página que carga la escena>&modulo=<ruta del módulo de la escena>`
   Usa el import map de esa página y anula `setPointerCapture`. Está lista cuando `sonda.lista` es `true`; si no carga, el motivo está en `sonda.error`. Deja a mano `sonda.contenedor` y lo que exporta el módulo (`sonda.crear`).
   - **Presupuestos**: `const e = sonda.crear(sonda.contenedor)`, espera un segundo y lee `e.renderer.info.render.triangles` y `.calls` (son del último fotograma) y `e.renderer.info.memory`.
   - **Fugas**: `e.destruir()` y comprueba que `e.renderer.info.memory.geometries` y `.textures` quedan a 0 y que no queda `canvas` en el contenedor. Repite crear y destruir tres veces: ni la memoria ni los avisos de la consola pueden crecer (un aviso de demasiados contextos WebGL es un fallo).
   - **Sin WebGL**: añadiendo `&sin-webgl` a la dirección, `crear()` devuelve `renderer: null`, el contenedor muestra el contenido alternativo y la consola no tiene errores.
5. **Reducir movimiento**, si hay animación: no se puede activar en el navegador desde el MCP. Comprueba en el código que se lee `prefers-reduced-motion` y, en la sonda, añadiendo `&reducir` a la dirección, que no hay animación automática.

Lo que no se puede probar aquí, como el rendimiento en un móvil real, va en «Riesgos» del informe.
