---
name: php-preparacion
description: Método para detectar el stack de una web PHP, proponer su configuración y generar y comprobar un entorno Docker local aislado de producción.
user-invocable: false
---

# Preparación del entorno

El prompt indica el modo: `propuesta`, `generar`, `revisar` o `reparar`. Las plantillas están en `.claude/skills/php-preparacion/plantillas/`.

## Reglas de seguridad

- **Producción**: la web del contenedor nunca debe poder conectar con la BD, el correo ni las API de producción. Sustituye su configuración desde `compose.yml`, con variables de entorno o montando un archivo encima (también `.env`), sin tocar los archivos del proyecto. Si no puedes garantizarlo: `BLOQUEADO`.
- **Secretos**: no copies a informes, `proyecto.md` ni `.magents/entorno/` ninguna contraseña, clave o token del proyecto. Nombra el archivo y la variable, nunca el valor.
- **Datos**: no te conectes a producción ni descargues un volcado. Usa el esquema del repositorio o el volcado que el usuario deje en `.magents/entorno/bd-inicial/`: anonimizado, salvo en una migración en la que el usuario haya decidido usar la copia real («Datos» de `.claude/skills/cfw/migracion.md`, si existe).
- **Red**: publica los puertos solo en `127.0.0.1`. La única excepción es la versión estable («Versión estable»), limitada a la red de casa.
- **Nombres de servicio**: el DNS de Docker solo resuelve un servicio mientras está en marcha. Parado, el nombre se consulta en el DNS del equipo y puede acabar en una IP pública, y la web intentaría autenticarse allí. Por eso, si hay más servicios que `web`, todos llevan IP fija en una subred propia y `web` los tiene en `extra_hosts`, también con un entorno propio del proyecto. Cambiar solo el nombre no lo evita. Esta norma no explica por qué el nombre acaba en una IP concreta: depende del equipo. No des esa causa por sabida.
- **Redirecciones**: la web local no debe redirigir fuera de la URL local. Las de `https`, `www` o URL base fija se neutralizan desde `compose.yml`, sin tocar el proyecto: variables de entorno o un archivo montado encima, también `.htaccess`.

## Modo `propuesta`

No escribas nada. Averigua:

1. **Stack**: versión de PHP (`composer.json`, Dockerfile, sintaxis usada), extensiones (`gd`, `intl` o `zip` necesitan librerías del sistema), framework o estructura, servidor, raíz web y requisitos como `short_open_tag`. El código solo da pistas sobre producción: marca la versión como `supuesta` si nadie la ha confirmado.
2. **Entorno existente**: si el proyecto ya tiene Docker o similar, propón reutilizarlo y no generes otro. Las reglas de seguridad y las comprobaciones se aplican igual.
3. **Conexiones externas**: todos los archivos de configuración y todo destino externo (BD, SMTP, API, pasarelas de pago, redirecciones de `.htaccess` o del código, URL absolutas en formularios, JS y plantillas), y cómo sustituir cada uno. Busca de forma expresa los dominios del proyecto en todo el código, porque una URL fija puede enviar datos a producción sin cambiar de página. Si alguna no se puede sustituir, indícala en la tabla de aislamiento. Si un archivo que hay que sustituir no existe, Docker lo crearía en el proyecto como root: pregunta al usuario si lo crea él o propón variables de entorno.
4. **Base de datos**: motor y versión, dónde está el esquema y si hay datos de prueba. Si no hay esquema, indica que el usuario debe aportar un volcado anonimizado (o la copia real, en el caso de «Datos» de arriba).
5. **Escrituras**: rutas donde escribe la web. Las que estén en `.gitignore` no necesitan nada. Las demás ensuciarían el diff de los revisores: propón montarlas como `tmpfs` con `mode=1777`, solo si su contenido no está versionado y no hace falta conservarlo.
6. **Puerto**: elige uno libre al azar entre 8100 y 8899 (`ss -ltn`), para reducir choques con otros proyectos.
   **Subred**, si hay más servicios que `web`: con `n` = puerto − 8100, `__SUBRED__` es `10.<213 + n / 256, sin decimales>.<n % 256>`, y la red es `__SUBRED__.0/28`. Al salir del puerto, dos entornos de magents con puertos distintos no chocan. Compruébala con `ip -4 route show table all to match __SUBRED__.1 | grep -v '^default'`: si sale alguna ruta, esa red ya está en uso (VPN o red local), así que elige otra `/28` de `10.0.0.0/8` e indícalo. No uses `ip route get`, porque con una VPN da su interfaz para cualquier IP. Con el puerto fuera de ese intervalo, elige también una al azar.
7. **Comprobaciones y rutas**: tests, análisis estático y rutas que no se deben tocar.
8. **Documentación del proyecto**: archivos versionados que explican la web a quien la usa, la instala o la actualiza (`README`, guías de instalación o de migración, `docs/`, y textos de la propia web que listen requisitos o medidas), con qué cubre cada uno, para la sección «Documentación del proyecto» de `proyecto.md`. No incluyas nada de `.magents/`.
9. **CFW**, solo si existe `.claude/skills/cfw/SKILL.md`: si el proyecto es el propio CFW o una web hecha con él, versión de CFW, archivos de `cfw/general/` con copia entera en `cfw/specific/` (las clases que heredan de su base `…CFW` no cuentan) y cómo iniciar sesión sin navegador, para la sección «CFW» de `proyecto.md`. Sin esa skill, la sección no se crea ni se propone.

10. **Versión estable**, solo si aún no existe `.magents/estable/compose.yml`: si se puede ofrecer y con qué valores, según «Versión estable». Es opcional: va como pregunta para el usuario, y sin un sí expreso no se genera nada de ella.

Si no hay entorno propio y Docker no está disponible: `BLOQUEADO`.

```markdown
# Propuesta de preparación
## Stack detectado
Cada valor con su evidencia (`ruta:línea`), indicando si es confirmado o supuesto
## Entorno propuesto
Reutilizar el existente o generar uno: imagen, extensiones, raíz web, servicios y puerto
## Aislamiento de producción
| Conexión | Archivo y variable | Cómo se sustituye |
## Base de datos y usuarios de prueba
## Escrituras
## Versión estable
Se puede ofrecer o no, y por qué. Si se puede: puertos, subred, red de casa, carpetas donde escribe la web y qué archivos se sustituyen o no se copian
## Valores para .magents/proyecto.md
## Preguntas para el usuario
Solo lo que no se puede deducir: pregunta, por qué importa y tu recomendación
## Comandos que declarar
(«Ninguno», o cada uno según «Comandos que declarar» de `magents-normas`)

VEREDICTO: PROPUESTA | BLOQUEADO
```

## Modo `generar`

Aplica solo lo que el prompt indica como confirmado. Antes de empezar, guarda la salida de `git status --porcelain` y anota si el entorno ya estaba en marcha.

1. Si se ha confirmado regenerar y ya existe `.magents/entorno/`, para el entorno con `.magents/scripts/parar.sh` y mueve esa carpeta a `.magents/entorno.anterior/<fecha y hora>/`. Nunca la sobrescribas. Esas copias no se ejecutan donde están, porque usan el mismo nombre de proyecto y sus rutas relativas dejan de valer: para recuperar una, se mueve de vuelta a `entorno/`. Copia su `bd-inicial/` a la carpeta nueva para no perder el volcado. El volumen de la BD se conserva, así que `bd-inicial/` no se vuelve a cargar: indícalo si ha cambiado.
2. Crea `.magents/proyecto.md` desde `plantillas/proyecto.md`, o actualiza solo los valores confirmados.
3. Si se genera el entorno, copia de `plantillas/scripts/` a `.magents/scripts/` `iniciar.sh` y `parar.sh` sin alterarlos, también `reiniciar-bd.sh`, `bd-comun.sh`, `guardar-bd.sh`, `restaurar-bd.sh` y `probar-migracion.sh` si hay BD, y a `.magents/entorno/` `php.ini`, `magents.conf`, `Dockerfile` y `compose.yml` adaptados: rellena cada `__VALOR__` y borra lo que no aplique. `__PROYECTO__` va en minúsculas, con letras, números y guiones. Si `.git` es un archivo (worktree o submódulo), cambia su línea de `tmpfs` por un volumen `/dev/null:/var/www/html/.git:ro`. Crea también los archivos de configuración sustitutos en `.magents/entorno/config/`, solo con valores de prueba. Si hay BD, crea `.magents/entorno/bd-inicial/` aunque quede vacía, porque si no la crearía Docker como root. No montes una copia idéntica de un archivo del proyecto: los cambios del original no se probarían.
4. Si una versión antigua de PHP no se puede construir, no la cambies por otra más nueva: `BLOQUEADO`, y explica el error.
5. Nunca modifiques los scripts fijos, porque `install.sh` los sobrescribe. Si el arranque necesita algo propio del proyecto, ponlo en `.magents/scripts/antes-de-iniciar.sh`, que `iniciar.sh` ejecuta desde `.magents/entorno/` si existe y `install.sh` no toca. Todo script del entorno va en `.magents/scripts/`.
6. Si `apt-get` no descarga dentro de la red de Docker, por ejemplo con una VPN, construye desde ese script con `docker build --network=host -t <imagen> .`, donde `<imagen>` es `<name>-web:<versión de PHP>` con el `name:` de `compose.yml` (por ejemplo `magents-cfw-web:8.5`), porque el hook solo deja etiquetar imágenes de este proyecto, y en `compose.yml` cambia `build: .` por `image: <imagen>` y `pull_policy: never`. Compose no sirve para esto, porque construir con `network: host` le exige permisos adicionales.
7. En lo que escribas, sigue «Estilo» de `magents-normas`.
8. Si el usuario ha pedido la versión estable, genérala al final, con las comprobaciones ya pasadas, según «Versión estable».

### Comprobaciones

Ejecuta todas y anota el comando y el resultado real:

1. `.magents/scripts/iniciar.sh`, o el comando del entorno propio, termina sin error y la URL responde.
2. `php -v` dentro del contenedor coincide con la versión confirmada.
3. Desde dentro del contenedor, cada conexión de la tabla de aislamiento apunta al sustituto, sin mostrar secretos. Si hay BD, la web se conecta a la de prueba.
4. Si hay más servicios que `web`: `.magents/scripts/comprobar-entorno.sh` pasa y cada nombre que usa la configuración de la web, también un alias, está en `/etc/hosts` del contenedor. Después, solo si pasa, para cada servicio con `docker compose stop <servicio>`: `getent ahosts <nombre>` dentro de `web` sigue dando su IP privada; no uses `getent hosts`, que consulta `AAAA` fuera de Docker aunque el nombre esté en `/etc/hosts`. Espera 60 s, con `sleep 60` en segundo plano porque Claude Code bloquea los `sleep` largos en primer plano, ya que antes de que caduque la caché ARP la conexión puede tardar todo su tiempo de espera, y la web debe dar su error en menos de 20 s. Vuelve a levantarlo con `docker compose up -d --wait <servicio>`. Si no pasa, no pares el servicio y anótalo.
5. `/.git/HEAD` y `/.magents/proyecto.md` no se sirven por la URL local.
6. Las páginas principales, como la de inicio y la de acceso, no redirigen fuera de la URL local (`curl -sI`).
7. Un `Warning`, un `Notice` y un `Deprecated` provocados con una sonda temporal llegan al log indicado en `proyecto.md` y no se muestran en la página. Llama a la sonda `magents-sonda-<algo>.php`, el único nombre que el hook te deja crear fuera de `.magents/`, y bórrala con su ruta exacta.
8. `git status --porcelain` no ha cambiado.
9. El comando de parada termina sin error y no queda ningún contenedor de este entorno.

Si alguna falla y no lo puedes arreglar dentro de `.magents/`, termina con `BLOQUEADO`. Deja el entorno parado, salvo que ya estuviera en marcha: en ese caso vuelve a iniciarlo.

```markdown
# Preparación
## Archivos creados
## Comprobaciones
| Comprobación | Comando | Resultado |
## Supuestos pendientes de confirmar
## Pendiente del usuario
## Comandos que declarar
(«Ninguno», o cada uno según «Comandos que declarar» de `magents-normas`)

VEREDICTO: LISTO | BLOQUEADO
```

## Modo `revisar`

No cambies ningún archivo salvo la sonda temporal de las comprobaciones, que debes borrar. Reiniciar el entorno recrea el contenedor y pierde sus logs: si `git status` u otra señal indica una tarea en curso, no lo hagas y termina con `BLOQUEADO`, para que el usuario decida. Anota si estaba en marcha y déjalo igual al terminar. Si no está en marcha, arráncalo solo para las comprobaciones.

1. Ejecuta `.magents/scripts/comprobar-entorno.sh`, si existe, y parte de su salida.
2. Compara `.magents/entorno/` y `proyecto.md` con las plantillas y normas actuales de esta skill, también las secciones de `plantillas/proyecto.md` que falten en `proyecto.md`, como «Documentación del proyecto», que propones rellenar según el punto 8 de «Modo `propuesta`». Por ejemplo, un `LogLevel` que falta en `magents.conf` cuando los errores de PHP van al log de Apache, un `proyecto.md` que describe un comportamiento que los scripts ya no tienen, o un paso de construcción que quedó solo en `.magents/scripts/anterior/`.
   Si existe `.magents/estable/`, compara también `compose.yml` y `estable.conf` con `plantillas/estable/`: son problemas que el límite de red no esté en `<Location>`, porque un `.htaccess` de la web podría anularlo, y que `Require ip` admita la puerta de enlace de Docker, porque por ella entran otros contenedores y lo que reenvíe un programa del equipo. Los cambios se aplican con `.magents/scripts/estable.sh iniciar`, que ejecuta el usuario. Si no existe, no es un problema: rellena «Versión estable» del informe, por si el usuario la quiere.
3. Revisa cada comando de `proyecto.md` (recetas, `php -l`, pruebas por consola) contra «Docker» y «Rutas literales» de `magents-normas`, porque los agentes los copian tal cual y el hook bloquea los que no cumplen. Por ejemplo, un `docker run` sin `--pull never` o sin `--name <nombre>_tmp-<algo>`, sin `timeout` delante del comando, que monta algo distinto de la raíz en `:ro` y la carpeta de temporales, o con rutas en variables. Cada uno que no cumpla es un problema: el arreglo propuesto es el comando completo corregido, con su línea de `proyecto.md`. No ejecutes los comandos para comprobarlo.
4. Busca en `proyecto.md` lo que mande a las pruebas borrar, crear o cambiar algo del proyecto fuera de `.magents/`, como una carpeta de contadores o de subidas: el hook solo deja escribir ahí a `desarrollador`, salvo en las rutas de `.magents/rutas-autorizadas.txt`. Lee ese archivo con Read, no con Bash, que el hook bloquea; puede no existir. Cada carpeta que falte en él es un problema, y su arreglo es del usuario, no de `reparar`: indica la línea exacta que debe añadir, con la ruta absoluta, y que el archivo solo lo edita él.
5. Ejecuta las comprobaciones de «Modo `generar`» con el entorno tal como está. Omite solo las que no se puedan repetir sin cambiar datos, e indícalo.

Separa lo que está mal de lo que solo es distinto. Una adaptación del proyecto, como otra versión de PHP, más extensiones o un `--network=host`, no es un problema si funciona. Tampoco lo es un `error_log` a un archivo, sin `LogLevel` en `magents.conf`, si `proyecto.md` da el comando para leerlo y la comprobación 7 pasa con él. No propongas igualarla a la plantilla. Un archivo montado idéntico a su original sí es un problema, porque sus cambios no se probarían: propón quitar el montaje si la copia no sustituye nada.

```markdown
# Revisión del entorno
## Comprobaciones
| Comprobación | Comando | Resultado |
## Problemas
| Problema | Evidencia | Consecuencia | Arreglo propuesto, con los archivos que cambia |
## Adaptaciones que se conservan
## Versión estable
Solo si no existe: lo mismo que en la propuesta, para ofrecerla. No cuenta como problema
## Sin comprobar
## Comandos que declarar
(«Ninguno», o cada uno según «Comandos que declarar» de `magents-normas`)

VEREDICTO: CORRECTO | PROBLEMAS | BLOQUEADO
```

## Modo `reparar`

Aplica solo los arreglos que el prompt indica como confirmados.

1. Si el entorno está en marcha, anótalo. Copia `.magents/entorno/`, sin `bd-inicial/`, que aquí no cambia y hay que conservar de `entorno/` si se recupera la copia, a `.magents/entorno.anterior/<fecha y hora>/`, y `proyecto.md` dentro de esa copia. Copia también `antes-de-iniciar.sh`, si vas a cambiarlo.
2. Escribe solo dentro de `.magents/`, salvo la sonda temporal de las comprobaciones, que debes borrar. No modifiques los scripts fijos, y pon lo propio del proyecto en `.magents/scripts/antes-de-iniciar.sh`, con «Estilo» de `magents-normas`.
3. No borres el volumen de la BD ni cambies `bd-inicial/`. Si un arreglo lo exigiera, termina con `BLOQUEADO`. Al añadir la subred propia, conserva `name:` y la clave del volumen, de los que depende su nombre, y aplícala con `.magents/scripts/iniciar.sh`, que borra la red antigua sin tocar los volúmenes.
4. Al actualizar `proyecto.md`, no borres lo que siga sin averiguar, como una causa sin investigar. Si un arreglo deja obsoleto un riesgo citado en `.magents/CHANGELOG.md`, añade arriba una línea con la fecha y lo que cambia, sin reescribir las anteriores.
5. Ejecuta `.magents/scripts/comprobar-entorno.sh` y todas las comprobaciones de «Modo `generar`», con el mismo criterio de `BLOQUEADO` y el mismo estado final del entorno. Una comprobación sin hacer o a medias da `BLOQUEADO`. Si los arreglos solo cambian `proyecto.md`, no reinicies el entorno: ejecuta `comprobar-entorno.sh` y las comprobaciones que dependan de lo que hayas cambiado, como la 7 si cambia el log, y anota las demás como no repetidas porque no les afecta. Eso no da `BLOQUEADO`.

```markdown
# Reparación del entorno
## Arreglos aplicados
## Copia
## Comprobaciones
| Comprobación | Comando | Resultado |
## Pendiente
## Comandos que declarar
(«Ninguno», o cada uno según «Comandos que declarar» de `magents-normas`)

VEREDICTO: LISTO | BLOQUEADO
```

## Versión estable

Copia de la web para la red de casa del usuario, en `.magents/estable/`, con su propio contenedor. `/tarea` la actualiza al cerrar cada tarea con `estable.sh publicar <NNNN>`. No es producción ni el entorno de pruebas.

**Cuándo se puede ofrecer.** Hace falta todo esto; si algo falta, dilo en la propuesta y no la ofrezcas:

- El entorno es el de magents, con Apache, no uno propio del proyecto.
- Docker normal, ni rootless ni Docker Desktop (`docker info --format '{{.OperatingSystem}} {{.SecurityOptions}}'`): en esos, Apache no ve la IP de quien se conecta y no podría limitar el acceso.
- Sin BD, o con MySQL o MariaDB. SQLite vale si su archivo está en una carpeta de `escribibles.txt`.
- La web puede funcionar con otra URL base que la del entorno local: el usuario la abre por la IP del equipo.

**Valores que propones y el usuario confirma:**

- **Puertos**: dos libres y seguidos entre 8100 y 8899 (`ss -ltn`), distintos de los del entorno.
- **Subred**: `__SUBRED__.16/28`, con el mismo `__SUBRED__` del entorno, que solo usa hasta `.15`. Si el entorno no tiene subred propia, calcúlalo con el puerto, como en el punto 6 de la propuesta. Compruébala igual, con `__SUBRED__.17`.
- **Red de casa**: la de la interfaz de la ruta por defecto (`ip -4 route show default` y, con esa interfaz, `ip -4 route show dev <interfaz> proto kernel`). Tiene que ser privada (`10.`, `172.16.`-`172.31.` o `192.168.`) y no la de una VPN, Tailscale (`100.64.0.0/10`) ni Docker. Enséñasela: esa red es la única que podrá entrar.
- **Datos**: si hay BD, la estable tendrá la suya, cargada con una copia de la local, y quien esté en la red de casa verá en la web lo que contenga. Dilo en la pregunta.

**Generar.** Copia `plantillas/scripts/estable.sh` a `.magents/scripts/` sin alterarlo (y `bd-comun.sh`, si no está y hay BD) y `plantillas/estable/` a `.magents/estable/`, con cada `__VALOR__` relleno y sin lo que no aplique:

- `__IMAGEN_ENTORNO__`: la del servicio `web` del entorno (`docker compose -f .magents/entorno/compose.yml config --images`), que ya está construida.
- `__RAIZ_WEB__` en `estable.conf`: vacío si la raíz web es la del proyecto; si es una subcarpeta, con su barra delante, como `/public`.
- `compose.yml`: las mismas variables de entorno y nombres de servidor que `web` en el entorno. Con BD, el servicio `bd` con la misma versión, usuario y base que el del entorno. Cada servidor de correo de la configuración, en `extra_hosts` a `127.0.0.1`.
- `config/`: los archivos que sustituyen a los del proyecto, con su misma ruta (`config/cfw/config.ini` sustituye a `cfw/config.ini`), con los valores de prueba del entorno y sin su URL ni su puerto. El original no se copia nunca. Vale para todo lo que el entorno monta encima, también un `.htaccess` sin sus redirecciones a `https` o `www`. Si ese archivo cambia después en el proyecto, hay que actualizar aquí su copia: anótalo en `proyecto.md`.
- `excluir.txt`: rutas del proyecto que no deben llegar a la estable, una por línea y con `/` inicial, como un archivo con secretos de producción que el entorno anula con variables. Sin ninguna, no lo crees. `estable.sh` ya deja fuera `.git`, `.env*`, `*.sql`, los `.md` de la raíz, `/despliegue` y las sondas.
- `escribibles.txt`: carpetas donde escribe la web, una por línea, relativas a la raíz y sin `/` inicial. El resto va en solo lectura. Su contenido pasa a `.magents/estable/datos/`, común a todas las versiones.
- No crees `tls/`, `sitio/`, `datos/` ni el certificado: lo hace `estable.sh` en este equipo.
- `proyecto.md`: rellena su sección «Versión estable» y añade `.magents/estable/` a «Rutas que no se deben tocar».

No la arranques: la primera publicación la hace el orquestador de `/preparar`. Busca antes en los `.htaccess` de la web un `<If` con `Require`, lo único que se evalúa después del límite de red; si lo hay, no la generes y dilo.

Regenerar o reparar el entorno local no toca `.magents/estable/`. Si cambia la versión de PHP o una extensión, la estable la toma con `.magents/scripts/estable.sh iniciar`, que ejecuta el usuario.
