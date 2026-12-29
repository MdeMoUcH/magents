# magents

Agentes de Claude Code para el desarrollo de webs en PHP. Cada tarea pasa por seis fases, cada una con su subagente y su skill:

```
triaje → entorno → desarrollador → revisor-codigo → revisor-seguridad → probador → documentador
                        ↑                 │                 │               │
                        └──── RECHAZADO ──┴─────────────────┴───────────────┘
```

`entorno` es `probador` comprobando, antes de desarrollar, que se va a poder probar: lo básico y las «Necesidades de prueba» que señale el triaje. Si no hay ninguna y el entorno responde, se omite. Antes de la primera tarea, `/preparar` genera el entorno local con el agente `preparador`.

| Fase | Subagente | Skill | Permisos |
|---|---|---|---|
| Preparación (`/preparar`): detecta el stack y genera el entorno | `preparador` | `php-preparacion` | Edición, solo en `.magents/` |
| Plan de un encargo (`/encargo`): lo trocea en tareas | `planificador` | `php-planificacion` | Sin herramientas de edición |
| Triaje: analiza la tarea contra el código actual | `triaje` | `php-triaje` | Sin herramientas de edición |
| Desarrollo | `desarrollador` | `php-desarrollo` | Edición |
| Revisión de código | `revisor-codigo` | `php-revision-codigo` | Sin herramientas de edición |
| Revisión de seguridad | `revisor-seguridad` | `php-revision-seguridad` | Sin herramientas de edición |
| Pruebas en Firefox | `probador` | `php-pruebas-firefox` | Sin edición + MCP de Firefox |
| Documentación | `documentador` | `php-documentacion` | Edición, solo en `.magents/` |

Salvo a `desarrollador`, el hook solo deja escribir a los agentes dentro de `.magents/`, también desde Bash, y en archivos de sonda llamados `magents-sonda-<algo>` o `magents_sonda_<algo>` (este, para que valga como clase PHP o página), o dentro de una carpeta de sonda con ese nombre, que borran al terminar. Todos los agentes usan el modelo de la sesión. Para fijar otro en uno, añade `model:` a su definición en `.claude/agents/`; una reinstalación la vuelve a quitar.

La skill `/tarea` coordina el flujo y `magents-normas` reúne las normas comunes de git, carpeta y Docker. Tras un rechazo vuelve a desarrollo y repite las tres verificaciones en orden: las pruebas, completas; las dos revisiones, solo sobre lo que ha cambiado desde la iteración que ya revisaron y lo que eso afecta, con el delta que deja `guardar-iteracion.sh` en `informes/`. La de seguridad, una vez aprobada, no se repite si la revisión de código confirma que lo cambiado desde entonces no toca entradas, permisos, datos, peticiones ni configuración. Para en dos casos: si hay una duda para ti, o si no converge (5 iteraciones o el mismo problema dos veces seguidas). Las iteraciones que abres tú para aplicar sugerencias de las revisiones no cuentan para ese límite.

Para que una tarea no deje deuda que obligue a lanzar otra, el triaje busca el mismo problema en otros sitios y las consecuencias del cambio, y lo incluye en el plan o te lo enseña antes de desarrollar como «Fuera de alcance». Todo lo que el triaje deja para ti, sean dudas, fuera de alcance, borrados, discrepancias con `proyecto.md` o métodos de prueba nuevos, llega en una sola consulta. Las revisiones separan lo no bloqueante en tres grupos:
- «Del cambio»: lo que la tarea deja a medias. `/tarea` recomienda hacerlo en la misma tarea.
- Notas: sugerencias y endurecimientos sin escenario de fallo. No se recomiendan ni pasan a la deuda.
- Preexistentes.

Una tarea que solo cambia textos, estilos, comentarios o documentación puede ahorrarse la revisión de seguridad, y una que no cambia nada que la web sirva o ejecute, también las pruebas en Firefox. Lo propone el triaje en «Verificaciones que se pueden omitir», lo decides tú (una vez por tarea, o para siempre en «Tareas menores» de `.magents/proyecto.md`, con `sí` o `no`) y la revisión de código lo confirma con el diff: si el cambio toca algo más, la verificación se hace. La revisión de código y la documentación no se omiten nunca.

Las iteraciones que abres tú sin que haya un rechazo, para aplicar sugerencias o documentación pendiente, cuestan menos que las demás. Si solo cambian documentación, las revisa solo la revisión de código, sin seguridad ni pruebas, salvo que el cambio toque permisos, credenciales, configuración o comandos. Tras ellas solo se te pregunta por lo «del cambio», no por sugerencias nuevas, y `documentador` actualiza lo que ya escribió en vez de rehacerlo.

Lo que quede pendiente, ya sean preexistentes, cosas aplazadas o documentación, lo recoge `documentador` en `.magents/deuda.md`, con un id, su gravedad y su origen, y lo pasa a `.magents/deuda-cerrada.md` cuando una tarea lo resuelve. Cada punto es una o dos frases: el detalle está en el informe de origen. Puedes pedir varios puntos en una sola tarea, por ejemplo `/tarea resuelve D003 y D007`.

Al terminar, los cambios quedan **sin confirmar** en el proyecto, con un resumen y un mensaje de commit recomendado. Los commits los haces tú: los agentes solo usan git para consultar y no hacen despliegues.

## Documentación del proyecto

Los archivos que explican la web, como el `README.md` o una guía de instalación, se listan en «Documentación del proyecto» de `.magents/proyecto.md`. El triaje incluye en el plan lo que cambia en ellos, la revisión de código rechaza si falta o si un documento llevaría a alguien a un error (las cifras y matices inexactos se corrigen sin rechazo ni nuevas revisiones), y `documentador`, que no los toca, te enseña al final lo que haya quedado pendiente para que decidas si se aplica en otra iteración o queda como deuda.

## Estilo del código

Se respeta la forma de programar de cada proyecto. La indentación es con tabuladores, salvo en archivos existentes indentados con espacios, que los conservan, y en formatos que no los admiten, como YAML. En archivos que ya mezclan ambos, lo nuevo sigue el estilo de las líneas de alrededor. Los comentarios son breves y nunca ocupan más que el código. La revisión de código rechaza lo que incumpla la norma de comentarios; la indentación, por sí sola, solo es una sugerencia.

## Requisitos

- [Claude Code](https://code.claude.com)
- Firefox
- Git, con un repositorio que tenga al menos un commit
- Node.js 20.19 o superior, para el MCP de Firefox y para el hook de límite de carpeta, que sin `node` bloquea todas las órdenes de los agentes
- Claude Code 2.1.295 o superior, para que un fallo del hook bloquee en vez de dejar pasar
- Docker con Compose, si el proyecto no tiene entorno propio; también sirve para `php -l` si no hay PHP en el equipo
- curl
- rsync, para `copiar-revision.sh` y la versión estable
- openssl, solo para el certificado de la versión estable

## Instalación

```bash
./install.sh /ruta/al/proyecto
```

Copia `.claude/agents` y `.claude/skills`, añade `.claude/` y `.magents/` al `.gitignore` y crea `.magents/.htaccess` con `Require all denied`, que solo protege en Apache. Volver a ejecutarlo actualiza esos agentes y skills, sin tocar los demás, y también los scripts fijos de `.magents/scripts/` si el proyecto ya tiene entorno, así que no los modifiques a mano: si encuentra cambios, o una versión instalada sin registro, guarda el script en `.magents/scripts/anterior/` y avisa. Si lo lanzas desde una terminal, pide confirmación antes de sustituir una instalación existente. Si venías de una versión con los scripts en `.magents/entorno/`, los mueve, guarda los antiguos en `.magents/scripts/anterior/` y corrige sus rutas en `proyecto.md`. Las demás plantillas no llegan a un entorno ya generado. Si hay una tarea sin terminar, una calibración pendiente o una copia de la BD sin restaurar, avisa antes de instalar, sin impedirlo. Al terminar ejecuta `comprobar-entorno.sh` y muestra lo que encuentre, sin impedir la instalación. Abre después Claude Code en el proyecto (o reinícialo) y acepta la confianza de la carpeta: sin ella no arranca el MCP de Firefox.

Si el proyecto usa el framework [CFW](https://github.com/MdeMoUcH/cfw) (existe `cfw/general/class/Page.php`), instala además la skill `cfw`, que todos los agentes leen al empezar su fase: el núcleo no se toca, lo propio va en `cfw/specific/`, las mejoras para el framework se anotan como deuda «Para CFW» y cada fase tiene sus comprobaciones. Incluye el método para actualizar CFW en una web y para migrar una web a CFW por etapas, con un inventario en `.magents/migracion.md` y la web de origen en `.magents/origen/`. `./install.sh --cfw <ruta>` la fuerza, para una web que se va a migrar, y `--sin-cfw` la evita.

Para empezar una web nueva sobre CFW, o el proyecto de una migración a CFW (de un CFW anterior o de PHP sin framework), usa `nueva-web-cfw.sh`:

```bash
# Web nueva
./nueva-web-cfw.sh /ruta/mi-web [--origin <url del repositorio de la web>] [--etiqueta 2.0.0]

# Migración
./nueva-web-cfw.sh /ruta/mi-web --origen /ruta/web-antigua [--volcado bd.sql.gz] [--excluir uploads]... [--origin <url>]
```

Clona CFW en la etiqueta (sin `--etiqueta`, la más alta), crea la rama `main`, deja CFW como remoto `cfw` con el `push` desactivado, añade `origin` si se lo das e instala magents con la skill `cfw`. En una web nueva crea `robots.txt` desde el ejemplo. En una migración, además:

- Copia la web antigua a `.magents/origen/`, sin su `.git` ni las carpetas de `--excluir` (por ejemplo, subidas muy grandes, que el inventario no necesita).
- Cambia en esa copia los valores de las claves de los `.ini` que parecen secretos (`pass`, `password`, `clave`, `secret`, `token`, `key`…) por `CAMBIADO-POR-MAGENTS`, y avisa de los PHP que parecen llevar contraseñas en el código, sin tocarlos (salvo los del núcleo, `cfw/general/`, que dan falsos avisos). El original no se toca. `--con-secretos` copia sin cambiar nada.
- Copia el volcado a `.magents/entorno/bd-inicial/10-volcado.sql[.gz|.xz]`.
- Dice si la web antigua lleva CFW 1.x, con su núcleo integrado, o es PHP sin framework.

No hace commit ni push: al final te dice qué revisar y la orden de `push`, y la de `push --force` por si `origin` ya tiene un commit (un README creado con el repositorio). Sus pruebas, sin red ni Docker: `./nueva-web-cfw.test.sh`.

Después, `/preparar`, una primera `/tarea` que pida el inventario y el plan de migración, y una `/tarea` por etapa. El inventario solo escribe `.magents/migracion.md`: la revisión de código lo contrasta con el origen, la seguridad y las pruebas se omiten, y antes de cerrar la tarea te pide que lo repases y contestes sus dudas. Para actualizar CFW más adelante: `git fetch cfw && git merge <etiqueta>` y una `/tarea` que aplique `MIGRACION.md`.

## Uso

```
/preparar
/tarea Añadir un formulario de contacto que guarde los mensajes en la base de datos
/tarea continuar 0007
/encargo Añadir a la administración un buscador de pedidos con filtros por fecha y estado
/encargo continuar
/calibrar
```

`/preparar` se ejecuta tras instalar, y `/tarea` lo lanza por su cuenta si falta. Vuelve a ejecutarlo tras reinstalar o si `comprobar-entorno.sh` avisa de algo. `/tarea continuar` retoma una tarea interrumpida; las pruebas en Firefox reutilizan lo ya aprobado si no ha cambiado el código.

### Experiencias 3D

La skill `threejs` se instala siempre y la activa el triaje cuando la tarea pide algo en 3D o toca código que usa three.js: lo dice en «Skills de dominio» de su informe, y `/tarea` se la pasa al desarrollo, a las dos revisiones y a las pruebas, que leen cada una su apartado. Cubre visores de modelos, escenas decorativas, configuradores, escenas con scroll y minijuegos.

- **three.js va en una copia local**, `js/vendor/three/<versión>/`, con un import map y una sola versión por proyecto. Los agentes no tienen red: si falta, el triaje te deja la orden para descargarla.
- **Modelos y texturas** en `img/3d/`, que pones tú o se generan por código, con el origen y la licencia de los de terceros en `img/3d/LICENCIAS.md`.
- **Cada escena es un módulo** con `crear()` y `destruir()`, con contenido alternativo sin WebGL. Las pruebas comprueban presupuestos de peso, triángulos y dibujados que fija el triaje, las fugas de memoria y el caso sin WebGL desde una página sonda, sin añadir código de pruebas a la web. La sonda y un cargador para ejecutar las escenas en Node vienen con la skill, en `herramientas/`. El rendimiento en un móvil real no se prueba: queda como riesgo.

### Encargos desatendidos

`/encargo <petición>` lleva un trabajo de principio a fin sin ti delante. El agente `planificador` lo trocea en tareas ordenadas, como mucho 12, cada una probable por sí sola, y el orquestador hace cada una con el flujo completo de `/tarea`, sin parar a preguntar. Solo habla contigo al empezar (si quieres revisar el plan antes o que arranque sin parar, y qué hacer con una copia de la BD pendiente), en el inventario de una migración a CFW, que para siempre para que contestes sus dudas, y al terminar. Se lanza en una sesión normal de Claude Code en modo auto; con `claude -p` no puede preguntar y arranca sin parada.

- **Sin commits**: antes de cada tarea guarda una copia del código en `.magents/autopilot/base-<NNNN>/` (`copia-base.sh`), y los revisores y las pruebas trabajan con `informes/cambios.diff`, lo cambiado desde esa copia. Al terminar todo queda sin confirmar, con un diff por tarea.
- **Lo que decidiría el usuario** se resuelve con reglas fijas y conservadoras (`tarea/encargo.md`): la recomendación del triaje en las dudas, nada de «Fuera de alcance» ni borrados, métodos de prueba solo para esa tarea, y solo lo «del cambio» de las sugerencias, en una iteración como mucho. Cada decisión queda en `.magents/autopilot/decisiones.md`.
- **Atascos**: una tarea que no puede seguir sin ti se deshace (lo hecho queda en `informes/atascada.diff`), se saltan las que dependen de ella y sigue con las demás. El encargo para con dos atascos seguidos o si falla el entorno.
- **Mientras trabaja no uses la web local**: cada tarea reinicia la BD de pruebas. Tus datos se guardan y se restauran en cada tarea, como con `/tarea`.
- **Al terminar**, `.magents/autopilot/resumen.md` cuenta qué se hizo en cada tarea, con capturas, lo que se decidió en tu lugar, la deuda nueva y lo que queda para ti, también cómo hacer un commit por tarea. `/encargo continuar` retoma uno interrumpido.

Mantiene los límites de siempre: nada en producción ni en `.claude/`, sin red, sin imágenes de Docker nuevas, y un bloqueo del hook o del clasificador no se rodea. Antes de un encargo grande conviene haber calibrado las pruebas con un defecto sutil.

### Calibrar las pruebas

`/calibrar [NNNN]` comprueba que un `APROBADO` de las pruebas significa algo. Sobre una tarea ya terminada, la última si no indicas otra, y con el código sin cambios pendientes, `desarrollador` siembra un defecto de una o dos líneas que incumple uno de sus criterios, `probador` la prueba sin saberlo y el defecto se deshace. Para que sea a ciegas, durante la prueba el archivo sembrado queda oculto a git (`git status` y `git diff` no lo enseñan) y la evidencia se guarda como una pasada más de la tarea de referencia. Eliges si es evidente o sutil, y el resultado queda en `.magents/calibracion/<fecha y hora>/resultado.md`: `DETECTADO`, `A MEDIAS`, `NO DETECTADO` o `SIN RESULTADO`. Al terminar comprueba con `git status` que el código queda como estaba; si se interrumpe, `/tarea` no arranca hasta que vuelvas a ejecutar `/calibrar`, que deshace lo pendiente. Conviene pasarla tras cambiar `php-pruebas-firefox` o de modelo.

### Entorno local

`/preparar` detecta el stack y te enseña una propuesta. Con tu confirmación crea `.magents/proyecto.md` y, si el proyecto no tiene ya su propio entorno, `.magents/entorno/` y `.magents/scripts/`:

```bash
.magents/scripts/menu.sh      # Lista los scripts, muestra el estado del entorno y de la versión estable, y permite lanzarlos
.magents/scripts/iniciar.sh   # Inicia o reinicia, espera a que responda y muestra la URL
.magents/scripts/parar.sh     # Para el entorno
.magents/scripts/reiniciar-bd.sh   # Si hay BD: guarda una copia, borra sus datos y la recarga desde bd-inicial/
.magents/scripts/restaurar-bd.sh   # Si hay BD: devuelve a la BD tus datos desde esa copia
.magents/scripts/guardar-bd.sh     # Si hay BD: guarda una copia a mano, sin cambiar nada
.magents/scripts/comprobar-entorno.sh   # Busca fallos de estructura y muestra el estado, sin arrancar ni cambiar nada
```

`guardar-iteracion.sh` y `probar-migracion.sh` son de uso interno de `/tarea`, `copia-base.sh`, de `/encargo`, y `ocultar-siembra.sh`, de `/calibrar`; no aparecen en el menú. Las pruebas de `guardar-bd.sh`, `reiniciar-bd.sh`, `restaurar-bd.sh` y `probar-migracion.sh`, con `docker` y el cliente de la BD simulados: `.claude/skills/php-preparacion/plantillas/scripts/bd.test.sh`; las de `copia-base.sh`, sobre repositorios de prueba: `copia-base.test.sh`, en la misma carpeta; y las de `copiar-revision.sh` y los argumentos de los scripts, `scripts.test.sh`, que también prueba el cargador de `threejs`.

Lo que puede perder algo pide confirmación, tanto desde `menu.sh` como lanzado a mano: `reiniciar-bd.sh`, `restaurar-bd.sh` y `copiar-revision.sh` siempre, e `iniciar.sh` y `parar.sh` si el entorno está en marcha, porque se pierden los logs y temporales de los contenedores. Sin terminal o dentro de Claude Code no pregunta, para que los agentes no se queden esperando; esto incluye los comandos `!` de Claude Code. Para no preguntar en un uso propio, define `MAGENTS_CONFIRMADO=1`. Un script añade esa confirmación con una línea `# menu: confirmar: <motivo>` o `# menu: confirmar-si-en-marcha: <motivo>` y cargando `confirmar.sh`, y su descripción sale de la línea 2. En una terminal, los scripts e `install.sh` muestran una cabecera, que se omite para agentes y tuberías. El color sigue la misma regla: morado para el logo, verde para lo correcto, rojo para los errores y amarillo para lo que requiere atención. `NO_COLOR=1` lo desactiva.

**Tus datos en la BD.** Tú y los agentes usáis la misma BD del entorno, y ellos la restablecen para probar. Para que no pierdas lo que hayas creado, como un usuario propio:

- Al empezar, `/tarea` ejecuta `reiniciar-bd.sh`, que guarda una copia completa en `.magents/bd-usuario/` y deja la BD de pruebas. Lo hace también si lo lanzas tú o un agente, pero solo la primera vez: mientras esa copia esté sin restaurar, los reinicios siguientes no copian nada.
- Al terminar, `/tarea` ejecuta `restaurar-bd.sh`, que devuelve tus datos a la BD. Si la tarea cambió el esquema, aplica después los `.sql` de su carpeta `despliegue/`, los mismos que ejecutará producción, para dejar tus datos con el esquema nuevo. Por eso una tarea que cambia el esquema debe dejar ahí la migración, y la revisión de código rechaza si falta.
- Antes, la migración ya se ha probado: si la tarea cambia el esquema, `/tarea` guarda la BD de pruebas antes del desarrollo, y `probador` le aplica esos `.sql` con `probar-migracion.sh` y prueba la web sobre el resultado. Un `.sql` que falla ahí es un rechazo, no un problema con tus datos al final.
- Si una migración falla sobre tus datos, te lo dice y no se pierde nada: la copia no se borra nunca. Se guardan las cinco últimas.
- Durante la tarea, la BD es la de pruebas: lo que crees en ese rato no se conserva. Si una tarea se queda a medias, `menu.sh` avisa de que hay una copia sin restaurar, y la recuperas con `restaurar-bd.sh`. Para volver a una copia anterior, `restaurar-bd.sh --copia <archivo>`; `--estado` las lista y `--descartar` da por buena la BD actual.
- Solo MySQL y MariaDB. Con otro motor, `reiniciar-bd.sh` avisa y no copia. Las copias pueden tener datos personales: no se versionan ni se incluyen en `copiar-revision.sh`, y el hook impide a los agentes leerlas, cambiarlas o borrarlas. Tampoco les deja `reiniciar-bd.sh --sin-copia`, que borra sin copiar: eso solo lo lanzas tú.

`iniciar.sh` y `parar.sh` conservan los datos de la BD, y el entorno escucha solo en `127.0.0.1` (la versión estable, si la pides, en la red de casa). Si hay más servicios que `web`, todos tienen IP fija en una subred `/28` propia, calculada a partir del puerto, y `web` los tiene en `extra_hosts`: así, con la BD parada, su nombre no se consulta fuera de Docker. Un entorno anterior sin esto no pasa `comprobar-entorno.sh`, y `/preparar` con «Revisar» lo corrige sin tocar el volumen de la BD. Antes de terminar, el preparador comprueba que arranca, que la web no apunta a producción ni redirige fuera de la URL local, y que `.git/` y `.magents/` no se sirven. Lo que un proyecto necesite antes de arrancar va en `.magents/scripts/antes-de-iniciar.sh`, que `iniciar.sh` ejecuta si existe y `install.sh` no toca. Si `compose.yml` usa `pull_policy: never` y falta ese script, `iniciar.sh` da error, porque nadie construiría la imagen.

Si ya hay entorno, `/preparar` te deja elegir:

- **Revisar** (recomendado): lo prueba, te enseña los problemas y sus arreglos, y aplica solo los que confirmes, dentro de `.magents/`, con copia previa y sin tocar el volumen de la BD. Conserva las adaptaciones del proyecto que funcionan. No se ejecuta si hay una tarea en curso, porque reiniciar pierde los logs del contenedor.
- **Regenerar**: crea uno nuevo y guarda el anterior en `.magents/entorno.anterior/<fecha y hora>/`. Esas copias se borran a mano y no se ejecutan donde están: para recuperar una, se mueve de vuelta a `entorno/`.
- **Conservar**: termina sin hacer nada.

`comprobar-entorno.sh` solo detecta fallos de estructura, muestra el estado sin que influya en el resultado, y lo ejecutan `install.sh` y `/tarea`. Los de funcionamiento los busca «Revisar». Los errores de PHP van a `docker compose logs web`, no a la página, gracias al `LogLevel info` de `magents.conf`. Si un entorno los envía a un archivo con `error_log`, `proyecto.md` indica cómo leerlo. Los agentes no borran ni vacían esos logs.

Te pedirá confirmar lo que el código no puede indicar, como la versión de PHP de producción. Si no hay esquema en el repositorio, deja un volcado **anonimizado** (o el real, si sus datos no son sensibles y así lo decides) en `.magents/entorno/bd-inicial/`, que se carga solo cuando el volumen de la BD está vacío. El probador se bloquea, en lugar de arriesgarse, si no puede confirmar que los datos son de prueba.

### Versión estable para la red de casa

Opcional. Es una copia de la web, con su propio contenedor, que abres desde cualquier aparato de tu casa mientras los agentes trabajan en el entorno local. `/preparar` la ofrece al generar el entorno o al revisarlo; si no la quieres, no se crea nada y todo funciona igual. `/tarea` y `/encargo` la actualizan al cerrar cada tarea terminada.

```bash
.magents/scripts/estable.sh                    # Estado, direcciones y versiones guardadas
.magents/scripts/estable.sh volver [--con-bd]  # Pasa a la versión anterior
.magents/scripts/estable.sh iniciar            # Reconstruye la imagen y arranca: tras cambiar su configuración o la versión de PHP
.magents/scripts/estable.sh parar
.magents/scripts/estable.sh publicar <NNNN>    # Lo ejecuta /tarea; 0000 es la primera, sin tarea
```

Desde `menu.sh`, `estable.sh` abre un submenú para ver el estado, iniciar, parar y volver a la versión anterior; las dos últimas piden confirmación. `volver --con-bd` y `publicar` solo se lanzan a mano.

- **Acceso**: solo desde la red de casa que confirmes, en `Require ip` de `.magents/estable/estable.conf`; lo demás recibe un 403, aunque un `.htaccess` de la web abra el acceso. En este equipo se abre también por su IP de casa, no por `127.0.0.1`. No abras sus puertos en el router. No funciona con Docker rootless ni Docker Desktop, que ocultan la IP de quien se conecta.
- **HTTPS**: `estable.sh` crea un certificado propio en `.magents/estable/tls/`, que cada aparato acepta la primera vez. Hace falta para cámara, sensores o realidad virtual. Dura 825 días; para renovarlo, borra esa carpeta y ejecuta `iniciar`.
- **Publicar** copia la web, revisa con `php -l` lo que cambia (sin `vendor/`), aplica la migración y comprueba que responde. Si algo falla, sigue la versión anterior. Se guardan las cinco últimas.
- **Base de datos** (MySQL o MariaDB): tiene la suya, sin puerto publicado, porque los agentes reinician la del entorno. La primera vez se carga con una copia de tu BD local, y después conserva sus propios datos. Al publicar guarda una copia en `.magents/estable/copias/` y aplica los `.sql` de `despliegue/`; los de una publicación fallida quedan pendientes para la siguiente. `volver` se para si la BD cambió entre las dos versiones; con `--con-bd` devuelve también la BD de entonces, y se pierde lo guardado después.
- **Configuración**, en `.magents/estable/`: `config/` sustituye archivos del proyecto (nunca se copia el original, que puede tener claves de producción), `excluir.txt` lista lo que no se copia y `escribibles.txt`, las carpetas donde escribe la web, que viven en `datos/`. Lo demás va en solo lectura.
- **Reinstalar** magents actualiza `estable.sh`, solo si el proyecto tiene versión estable, y no toca `.magents/estable/`. Regenerar el entorno tampoco.

Sus pruebas, con Docker simulado: `.claude/skills/php-preparacion/plantillas/scripts/estable.test.sh`.

### Copia para revisar

```bash
.magents/scripts/copiar-revision.sh [--sin-diff]
```

Copia el contenido de `.magents/` a `.magents/revision/<proyecto>/` de este repositorio, que git ignora, junto con `git log` y `git status`. Sirve para revisar desde aquí cómo han trabajado los agentes sin dar acceso a otras carpetas. Deja fuera la versión estable (`estable/`, con su clave privada), `entorno/config`, `entorno/bd-inicial`, las copias de entornos anteriores, los temporales, las copias del código de cada iteración y los enlaces simbólicos. No incluye el código, salvo los cambios que muestran los diffs y los `delta-*.diff` de los informes. Las capturas sí se copian, así que borra de la copia las que muestren datos reales. Cada ejecución deja la copia igual que el origen, así que también recupera lo borrado de ella. Lo ejecutas tú, nunca los agentes. Se instala siempre y necesita `rsync`.

Por defecto añade `diffs/<id>.diff` por tarea: de su commit base a la base de la tarea siguiente, o al estado actual si es la última, incluidos sus archivos nuevos aún sin seguimiento. En las tareas de un encargo, que no tienen commits entre ellas, es su `informes/cambios.diff`. Excluye `.env`, `.env.*`, `*.pem` y `*.key`, pero puede contener contraseñas en otros archivos versionados, como un `config.ini`, así que revísalos antes de avisar. Con `--sin-diff` no los genera y borra los de una copia anterior.

## Dónde queda cada cosa

| Ruta | Contenido | ¿En git? |
|---|---|---|
| `.magents/tareas/<id>/README.md` | Cambios y decisiones de la tarea | No |
| `.magents/tareas/<id>/informes/` | Estado e informes de cada fase e iteración, y `delta-<m>-<n>.diff` con lo que cambia el código entre dos iteraciones | No |
| `.magents/tareas/<id>/iteraciones/` | Copia de los archivos cambiados en cada iteración, para calcular los deltas. Se borra al terminar la tarea | No |
| `.magents/tareas/<id>/despliegue/` | Scripts y SQL de un solo uso, revisados en las dos revisiones | No |
| `.magents/tareas/<id>/capturas/` | Evidencia de las pruebas, con una carpeta por ejecución: `entorno/`, `<n>/` y, si se repite, `<n>-2/` | No |
| `.magents/tareas/<id>/anexos/` | Cualquier otra información | No |
| `.magents/decisiones/` | Decisiones de arquitectura | No |
| `.magents/CHANGELOG.md` | Historial de cambios | No |
| `.magents/deuda.md`, `.magents/deuda-cerrada.md` | Deuda del proyecto, pendiente y resuelta, con id, gravedad y origen | No |
| `.magents/proyecto.md` | Configuración del entorno | No |
| `.magents/entorno/` | Configuración de Docker local | No |
| `.magents/scripts/` | Scripts para iniciar, parar, comprobar y restablecer el entorno, y para copiar lo necesario para una revisión | No |
| `.magents/bd-usuario/` | Copias de la BD con tus datos, y cuál está sin restaurar | No |
| `.magents/estable/` | Versión estable, si la has pedido: configuración, versiones, certificado, datos y copias de su BD | No |
| `.magents/preparacion/` | Propuesta, informe, revisiones y reparaciones de `/preparar` | No |
| `.magents/calibracion/` | Defecto sembrado, informe de las pruebas y resultado de cada `/calibrar` | No |
| `.magents/autopilot/` | Estado, plan, registro de decisiones y resumen del encargo en curso o del último, y la copia del código de antes de cada tarea | No |
| `.magents/autopilot-anteriores/` | Encargos anteriores, movidos al empezar uno nuevo | No |

El `<id>` es un número correlativo por proyecto seguido del slug de la tarea, por ejemplo `0007-exportar-pedidos`.

## MCP de Firefox

`probador` define en su propia configuración el servidor oficial de Mozilla, [`@mozilla/firefox-devtools-mcp-moz`](https://firefox-source-docs.mozilla.org/ai-agent-tools/firefox-devtools-mcp.html), con la versión fijada. Solo se conecta durante las pruebas, con Firefox headless y un perfil temporal, y sin los módulos privilegiados. Quita `--headless` y sus valores en `.claude/agents/probador.md` si quieres ver el navegador.

La opción `--tools` es necesaria: el preset por defecto no incluye las herramientas de consola y red.

## Límite de carpeta

Los agentes solo trabajan dentro de la raíz del proyecto. Si necesitan algo de fuera, se bloquean y `/tarea` o `/preparar` te piden permiso indicando la ruta y el motivo; el permiso vale solo para esa ruta, ese fin y esa ejecución.

El hook no se entera de ese permiso: lo que le vale es `.magents/rutas-autorizadas.txt`. Es un archivo opcional que no crea ni la instalación ni `/preparar`, y que solo editas tú, porque el hook impide a los agentes tocarlo. Lleva una ruta absoluta por línea; las líneas vacías y las que empiezan por `#` no cuentan. Sirve para dos cosas:

- **Una ruta de fuera del proyecto** que hayas autorizado. Añádela mientras dure la tarea y quítala al terminar.
- **Una carpeta del propio proyecto, fuera de `.magents/`, que las pruebas deban limpiar o preparar**, como una carpeta de contadores o de subidas. Sin ella, el hook solo deja borrarla a `desarrollador`, y `probador` tendría que dejártela a ti. Esta puede quedarse de forma permanente. Vale para todos los agentes, no solo para `probador`.

Lo que las pruebas de una tarea necesiten dentro del proyecto no pasa por este archivo:

- **Archivos solo para probar**, como una página de prueba: se llaman `magents-sonda-<algo>` o `magents_sonda_<algo>`, y `probador` los crea y los borra.
- **Cambios temporales en archivos reales**, como una línea en el `.htaccess` o un `css/sitio.css` de prueba: el triaje los propone, tú los aceptas en su consulta, y `/tarea` los aplica justo antes de cada `probador` y los deshace al terminar, con una copia del original en `tmp/` de la tarea.

```
# .magents/rutas-autorizadas.txt
/ruta/del/proyecto/data/intentos
```

## Limitaciones

- El límite de carpeta lo refuerza un hook (`magents-normas/limite-carpeta.cjs`) en todos los agentes y en `/tarea`, `/encargo`, `/preparar` y `/calibrar`: bloquea órdenes y archivos fuera de la raíz, `sudo`, `ssh`, `scp`, los borrados globales de Docker y las órdenes que le lleguen a un intérprete por una tubería, y revisa las de un heredoc. Tampoco deja enviar archivos con `curl` o `wget` a una máquina que no sea la del entorno local, conectar un cliente de base de datos (`mysql`, `psql`…) a otro servidor, ni `kill` sobre un grupo o sobre todos los procesos. De lo que se ejecuta dentro de un contenedor (`docker compose exec`, `docker run`) revisa las órdenes que escriben en el proyecto montado, según los montajes de `.magents/entorno/compose.yml`: un `rm -rf /var/www/html/*` se bloquea igual que fuera. Necesita `node`. Deja git solo para consultar: `commit`, `add`, `push`, `reset`, `clean`, `checkout`, `stash` y los demás que escriben se bloquean, también en el resto de una sesión en la que hayas usado `/tarea`, así que los commits los haces tú en tu terminal o con `!`. En Docker, solo deja parar, matar, reiniciar o entrar con `exec`, por su nombre completo, en los contenedores del entorno (`magents-cfw-<servicio>-<n>`) y en los desechables de los agentes, y exige que cada `docker run` lleve un nombre de desechable (`magents-cfw_tmp-<algo>`) y `--pull never`, para que ninguna imagen se descargue sin un `docker pull` a la vista. Así un agente puede parar los suyos si se cuelgan, sin poder tocar los de otro proyecto: el `_` no puede aparecer en el nombre de otro proyecto de magents, así que `magents-cfw_tmp-x` nunca es de `magents-cfw-test`. Tampoco deja usar `docker compose -p` con otro proyecto, cambiar de daemon (`-H`, `--context`, `DOCKER_HOST`), etiquetar imágenes que no sean del proyecto, ni `push`, `login`, `swarm`, `stack` o conectar redes. Mira también lo que escribe, lee o ejecuta una expresión de `sed` (`w`, `r`, `e`), y bloquea las búsquedas y copias recursivas (`grep -r`, `find -exec`, `tar`, `zip`, `cp -r`, `rsync`, `rg --hidden`) y los comodines que alcanzarían las copias de tu BD en `.magents/bd-usuario/` o la clave, los datos y las copias de la versión estable, salvo que las excluyan. `estable.sh` solo lo puede cambiar el orquestador: a los subagentes les deja `estado`. Es una barrera ante errores: no ve lo que haga el código PHP o JS al ejecutarse ni los scripts de `.magents/scripts/`. Para autorizar una ruta, añádela tú a `.magents/rutas-autorizadas.txt`; las rutas del sistema nunca se modifican. Sus pruebas: `node .claude/skills/magents-normas/limite-carpeta.test.cjs`.
- El MCP de Firefox y `npx` escriben por su cuenta sus registros, perfiles y caché en la carpeta personal (`~/.firefox-devtools-mcp/`, `~/.npm/`).
- Los agentes sin edición conservan Bash. El hook les bloquea las escrituras fuera de `.magents/` que ve en la orden (redirecciones, `cp`, `mv`, `rm`, `sed -i`…), pero no lo que escriba un programa al ejecutarse, como un script de PHP (de `copia-base.sh` solo les deja usar `lista`, que no escribe), ni las órdenes dentro de un contenedor de un entorno propio del proyecto, cuyos montajes no conoce: eso sigue dependiendo de sus instrucciones.
- `.magents/.htaccess` no protege en Nginx. Excluye `.magents/` si despliegas por FTP o rsync: subirla publicaría informes con vulnerabilidades detalladas.
- El aislamiento de producción se basa en sustituir la configuración y comprobarla: si queda en el código un destino que el preparador no detecte, el contenedor podría alcanzarlo, porque tiene salida a la red.
- Usar Docker equivale en la práctica a tener permisos de root en el equipo, y limitar los agentes a sus comandos es una instrucción, no un bloqueo técnico.
- Si una sesión no se ejecuta en un modo que permita las acciones, Claude Code pedirá confirmación durante el flujo.
