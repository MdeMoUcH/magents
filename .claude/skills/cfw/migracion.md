# Actualizar CFW y migrar webs a CFW

Complementa a `SKILL.md`: sus reglas siguen valiendo aquí. Los pasos de git y despliegue están en `INSTALACION.md` («Crear un sitio», «Actualizar un sitio»), y lo que cambia en cada versión, en `MIGRACION.md`. Esta guía dice cómo llevarlo a tareas de magents y qué comprobar.

## Actualizar una web que ya comparte historia con CFW

Es una web creada como clon de CFW, con el remoto `cfw` («Crear un sitio» de `INSTALACION.md`). El usuario hace `git fetch cfw` y `git merge <etiqueta>`, y resuelve los conflictos; los agentes no escriben en git. La tarea empieza con el `merge` ya hecho y sin confirmar, o confirmado como commit base:

1. Lee en `MIGRACION.md` los apartados de todas las versiones posteriores a la de la web, hasta la nueva incluida, empezando por la más antigua. Cada punto que afecte a la web va al plan, con su criterio de aceptación; los que no le afecten, al informe con el motivo. Lo que se hace en cada servidor y no en el código (el «Orden» de 2.0.0: `config/config-servidor.ini`, preparar la BD, permisos de `config/` y `data/`) no lo hace ningún agente: va como pasos para el usuario en `despliegue/` de la tarea.
2. Repasa los archivos que adapta el sitio fuera de `specific` («Archivos que revisar a mano» de cada versión), aunque git no diera conflicto. Comprueba que lo de CFW quedó como en la etiqueta: `git diff <etiqueta> -- cfw/general cfw/includes.php cfw/index.php index.php db.sql css/cfw js/cfw img/cfw` no muestra nada, y la zona de CFW del `.htaccess` es la de la etiqueta.
3. Por cada copia entera de un archivo de `general` en `specific` (lista en «CFW» de `proyecto.md`; busca también las que no estén), propón rehacerla como subclase de su base `…CFW`, con solo sus diferencias, o eliminarla si CFW ya lo trae. Si se queda como copia, lleva a ella lo que haya cambiado en el original.
4. Comprueba las clases, páginas y funciones de la web contra los nombres reservados y las funciones globales nuevas de `MIGRACION.md`: una coincidencia da un error fatal.
5. Añade a `config/config.ini` las claves de «Claves nuevas de `config/config.ini`» de cada versión.
6. Los cambios de esquema van como `.sql` en `despliegue/` de la tarea: `/tarea` los aplica al terminar a la BD con los datos del usuario, y él los aplica también en producción. Los del sitio van además en `cfw/specific/sql/`, con el número siguiente; los de CFW no, porque ya están en su `db.sql`. Al pasar de 1.x a 2.0.0, las tablas y datos propios que la web tuviera en `db.sql` pasan a `cfw/specific/sql/` (`db.sql` en «Archivos que revisar a mano»), y no se vuelven a aplicar en las BD que ya los tienen.
7. Actualiza la versión en «CFW» de `proyecto.md`.

Los criterios de aceptación incluyen lo que la web ya hacía: ver «Inventario».

## Migrar una web a CFW

Vale igual para una web con un CFW anterior que para una sin framework: no se actualiza sobre su código. Se parte de un clon del CFW actual y se trae lo que la web hace. Es también lo que indica `INSTALACION.md` para un sitio 1.x que no comparte historia con CFW.

- **Punto de partida**: el proyecto es un clon de CFW en una etiqueta, con magents instalado, normalmente creado con `nueva-web-cfw.sh` de magents. La web de origen está copiada, solo para leerla, en `.magents/origen/`, y el volcado de su base de datos en `.magents/entorno/bd-inicial/`, de donde lo carga el entorno. `copiar-revision.sh` no copia ninguna de las dos carpetas. Si falta, pídela: no salgas de la carpeta a buscarla.
- **No cabe en una tarea.** La primera tarea es el inventario y el plan por etapas, sin tocar código. Cada etapa es después una `/tarea`.
- **Nada del origen se copia tal cual**: se reescribe como página, ORM, plantilla y textos de `specific`, con las reglas de `DESARROLLO.md`. Tampoco se arrastran sus mecanismos de sesión, acceso, contraseñas o subida de archivos: se usan los de CFW.

### Si el origen lleva un CFW anterior (1.x)

El origen no trae `cfw/general/VERSION` ni comparte historia con el CFW actual. El guion de comprobación es «2.0.0 (desde 1.x)» de `MIGRACION.md`: cada punto se mira en el origen, y lo que le afecte entra en el inventario con su id o es una duda. Lo que más suele romper:

- **Qué cambió en su núcleo.** Compara su `cfw/general/`, su `index.php` y su `.htaccess` con los del proyecto, fichero a fichero, y separa tres cosas: lo que es solo antigüedad (CFW lo cambió después), lo que la web modificó a propósito en el núcleo y lo que no se sabe. Lo segundo entra en el inventario; lo tercero es una duda. No hay copia del CFW original de aquella época: el núcleo va integrado en cada web y la historia de CFW no tiene esas versiones. Sepáralo con lo que cambió CFW según `MIGRACION.md` y con lo que el código delate, como un cambio que solo tiene sentido para esta web; lo que no se pueda distinguir es una duda. En la copia del origen, los valores `CAMBIADO-POR-MAGENTS` de los `.ini` son secretos que se quitaron al copiarla: no son un fallo de la web.
- **`.htaccess`.** Se parte del de 2.0.0 y debajo de `# Reglas del sitio` van solo las reglas propias del origen, las que no venían en el `.htaccess` de su CFW. Una restricción de acceso hecha con `RewriteRule` (por IP, mantenimiento, un `[F]` sobre `/admin`) ya no cubre `/admin/...`, `/login`, `/404/` ni `index.php`: pasa a `Require`, o quedan abiertas. Una regla que llevaba `/login` o `/admin/...` a otra página se rehace redefiniendo la página.
- **Estáticos y JS.** El CSS y el JS que el origen cambió en `css/style.css` o `js/main.js` pasan a `css/sitio.css` y `js/sitio.js`. Prototype, TableKit, `md5.js` y jQuery 1.7.1 desaparecen: el JS propio que los use se reescribe (las tablas, con `tabla.js`), y jQuery solo se carga en `/login`. `robots.txt` se crea desde `robots.txt.ejemplo`. Las URL con `/` absoluta en plantillas, CSS y JS se pasan a `urlbase` o a rutas relativas, aunque producción esté en la raíz.
- **Esquema propio.** Las tablas, columnas y datos que el origen añadió a su `db.sql` van a `cfw/specific/sql/`; `db.sql` se queda el de CFW.
- **Configuración.** `cfw/config.ini` desaparece: lo del sitio va a `config/config.ini` y lo de cada servidor a `config/config-servidor.ini` («Archivos que revisar a mano»). Revisa los valores contra la sintaxis que admite `comprobarIni`, que ignora entero un archivo que no reconoce, y `urlbase` sin barra final con plantillas que añaden `/`.
- **Páginas.**
  - Cada clase de página va declarada en su propio archivo de `pages/`, con el nombre del archivo: si no, da 404.
  - Las páginas con sesión llevan `implements PaginaUsuario`; las de administración heredan de `AdminHelper` o implementan `PaginaAdmin`.
  - El constructor llama a `parent::__construct()`.
  - Una página de `general` redefinida se rehace sobre su base (`mainCFW`, `usersCFW`…).
  - Los métodos públicos se pueden llamar por URL: lo que no deba serlo, `protected`.
- **Clases y ORM copiados.**
  - Un `Page` copiado de 1.x da un error fatal en las páginas de `AdminHelper` y en las `PaginaUsuario`.
  - Un `AppConf` copiado no lee `config/`.
  - Un `Form` copiado pinta `id=""`.
  - Cada copia se rehace como subclase de su base, con solo el cambio que la web necesitaba, o se elimina si CFW ya lo trae.
- **Nombres y funciones.** Clases, páginas y funciones del origen contra los nombres reservados y las funciones globales nuevas (`t`, `pass_valida`, `intentos_*`…), y las propiedades dinámicas, que PHP 8.2 marca como `Deprecated`.
- **Su `specific` no se copia entero.** Cada página, clase, ORM, plantilla y texto se revisa contra `MIGRACION.md` y `DESARROLLO.md`:
  - formularios sin `csrf`;
  - contraseñas enviadas en md5 o en claro;
  - datos pintados sin escapar según su contexto («Plantillas» de `DESARROLLO.md`);
  - `menu.php` de idiomas, que ya no se carga;
  - JS o CSS que busque campos de `Form` por id;
  - librerías que el núcleo cargaba desde `specific/utils/`.
- **Usuarios.** Las contraseñas en md5 valen tal cual y se convierten en el primer login. El esquema de `usuarios` cambia (`pass` a `varchar(255)`, columna `email_activo` con índice único, `activo` exigido para entrar): sigue los pasos de `db.sql` en «Archivos que revisar a mano», que incluyen comprobar antes los emails repetidos entre usuarios no borrados. Si el volcado trae el administrador `m@m.es` del `db.sql` antiguo, es una duda para el usuario.
- **PHP.** Las etiquetas `<?` pasan a `<?php` en todo lo que se traiga («Etiquetas `<?` de 1.x» de `MIGRACION.md`). El origen puede usar sintaxis o funciones que PHP 8.2 ya no admite. Lo que se traiga se pasa por `php -l` con la versión del proyecto, y los avisos de `Deprecated` del log cuentan.

### Inventario

Se guarda en `.magents/migracion.md`: lo escribe `desarrollador` en la tarea del inventario y después lo mantiene `documentador`. Recoge, leyendo el origen:

- Cada URL pública y de administración, con su método, sus parámetros, quién puede usarla y qué hace.
- Formularios, correos que envía, archivos que sube o genera, tareas programadas y destinos externos.
- Tablas y columnas, con las que guardan contraseñas, datos personales o rutas de archivos, y la codificación de los textos guardados: `Orm::filtro()` guarda con entidades HTML y el origen quizá no.
- Usuarios y permisos: cómo se guarda la contraseña y si CFW la puede aceptar (md5 sí, y la convierte en el primer login).
- En un origen 1.x, cada punto de «2.0.0 (desde 1.x)» de `MIGRACION.md` que le afecte.
- Lo que el origen tiene y CFW no, marcando lo que serviría a cualquier web: va «Para CFW».
- Lo que no se entiende o no se puede comprobar leyendo: son dudas para el usuario.
- La cobertura: cada archivo de `.magents/origen/` con los ids que lo cubren o el motivo por el que no tiene función propia (una librería de terceros, una copia de seguridad, un archivo que nada carga). Una carpeta entera con el mismo motivo va en una línea; el núcleo (`cfw/general/`), igual, salvo los archivos que la web cambió a propósito o que son una duda. Así se ve que no queda nada sin leer.

El inventario sale solo de leer: la web de origen no se arranca. Por eso el usuario lo repasa antes de planificar las etapas, y lo que añada o corrija entra con su id. Lo que solo se vería con la web en marcha, como un comportamiento que dependa de los datos o del servidor, se anota como duda.

Cada elemento lleva un id (`M001`…) y un estado: pendiente, migrado en la tarea `<NNNN>`, descartado por el usuario o sustituido por una función de CFW.

### La tarea del inventario

Es una `/tarea` que solo escribe `.magents/migracion.md`, con el inventario y el plan por etapas. En cada fase:

- **Triaje**: no hace el inventario. Mide el origen (carpetas, archivos de PHP, tablas, URL del `.htaccess`), decide la estructura del documento y escribe criterios que se comprueban leyendo: la cobertura de cada archivo del origen, cada tabla del volcado o del esquema, cada punto de «2.0.0 (desde 1.x)» mirado, ningún correo, nombre ni contraseña copiado, y el plan por etapas con los ids de cada una. Cada cifra que dé (archivos, páginas, tablas, filas, URL, archivos con `<?`) va con la orden que la obtiene, que se pueda copiar y ejecutar desde la raíz del proyecto; una cifra sin orden no se da. Propone omitir la revisión de seguridad y las pruebas («Tareas menores»: el documento no se sirve ni se ejecuta). La BD de pruebas se consulta solo para leer el esquema; el origen no se arranca.
- **Desarrollo**: lee el origen y escribe el documento. Repite las órdenes de las cifras del triaje; si alguna no coincide, usa la suya y lo dice en su informe. Las «medidas» del documento llevan también la orden de cada cifra. No cambia nada más del proyecto: ni código, ni `bd-inicial/`, ni `despliegue/`.
- **Revisión de código**: el diff de git no lo muestra, porque `.magents/` no se versiona: lee entero `.magents/migracion.md`, también en las revisiones incrementales, y contrástalo con `.magents/origen/` por muestreo y en lo que más rompe (accesos, contraseñas, subidas, correos, esquema propio). Repite las órdenes de las «medidas» del documento: es bloqueante una cifra que no dé lo que dice. También es bloqueante un archivo del origen sin cobertura, una URL, tabla o formulario que falte, un dato personal copiado o una afirmación que el código del origen contradiga.
- **Documentación**: la ficha de la tarea cuenta cuántos ids hay y cuántas dudas quedan; no reescribe el inventario.

Al terminar, el usuario repasa el inventario y contesta sus dudas. Lo que cambie entra en una iteración por decisión del usuario, solo de documentación, antes de cerrar la tarea («Inventario de una migración» de `casos.md` de `/tarea`). Las dudas que él deje para más adelante siguen en el documento.

### Plan por etapas

Orden habitual: esquema y datos; configuración; acceso y usuarios; páginas públicas, por bloques; administración; estáticos y aspecto; redirecciones de las URL antiguas; puesta en producción. Cada etapa lista los ids del inventario que cubre, y sus criterios de aceptación dicen qué se compara con el origen y cómo.

Una etapa termina cuando sus ids están migrados o descartados. No se da la migración por terminada con ids pendientes.

### Datos

Los cambios de esquema y la conversión de datos van:
- como archivos SQL o scripts repetibles en `despliegue/` de la tarea, probados contra una copia en el entorno local;
- los del sitio, también en `cfw/specific/sql/`, con su numeración;
- como archivo numerado en `.magents/entorno/bd-inicial/`, detrás del volcado, para que las tareas siguientes prueben con el esquema nuevo.

`probador` aplica esos `.sql` de `despliegue/` sobre la BD de antes del desarrollo, que es el volcado real, y prueba sobre el resultado (`probar-migracion.sh`): así se prueba lo que se ejecutará en producción con sus datos de verdad, no solo una BD cargada desde cero.

La copia es la real de producción, por decisión del usuario: no hace falta anonimizarla. Aun así, no copies correos, nombres ni contraseñas a los informes, a la ficha ni a `migracion.md`: cita la tabla, la columna y el id de la fila. Las capturas sí pueden mostrar datos de la copia: en una migración, el `documentador` no las borra por eso, solo si muestran contraseñas, claves u otros secretos.
