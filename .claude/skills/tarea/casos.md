# Casos poco frecuentes de /tarea

Complementa a `SKILL.md`: sus reglas siguen valiendo aquí.

## Retomar una tarea

Con `continuar <NNNN>`, busca `.magents/tareas/<NNNN>-*/` y lee su `informes/estado.md` y sus informes. Si `estado.md` está en la raíz de la tarea y no en `informes/`, como en algunas tareas antiguas, muévelo a `informes/` antes de seguir. Conserva el id, el commit base y el contador de iteraciones. En una tarea empezada con una versión anterior de magents, el informe del triaje se llama `triage.md` (y `triage-1.md`, `triage-anexo.md`): no lo renombres; pasa esa ruta a los subagentes donde esta skill dice `triaje.md`, y guarda los informes nuevos del triaje con el nombre actual. Si hay una línea `Pendiente:`, o una confirmación o un cambio de entorno sin resolver en el historial, resuélvelo antes de lanzar nada. Ejecuta también `.magents/scripts/comprobar-entorno.sh`, si existe, y actúa como en el punto 2 de «Preparación». Después relanza la primera fase sin veredicto guardado. No repitas la preparación. Si los archivos han cambiado desde el último informe, avisa al usuario antes de seguir. Si no encuentras la carpeta o no hay `estado.md` en ninguno de los dos sitios, díselo y para.

## Salir de la raíz

Si tú o un subagente necesitáis salir de la raíz del proyecto, pide antes permiso al usuario con AskUserQuestion, indicando la ruta exacta y el motivo. Si lo concede, vale solo para esa ruta, ese fin y esta tarea: anótalo en `estado.md` y pásalo de forma explícita en el prompt del subagente. El hook de `magents-normas` lo seguirá bloqueando hasta que **el usuario** añada esa ruta a `.magents/rutas-autorizadas.txt`, una por línea, y la quite al terminar. Díselo: ningún agente puede editar ese archivo, que no existe hasta que el usuario lo crea. Si lo niega, sigue sin ello o informa de lo que no se ha podido hacer.

El mismo archivo sirve para una carpeta del propio proyecto, fuera de `.magents/`, que `proyecto.md` mande limpiar o preparar a las pruebas: el hook solo deja escribir ahí a `desarrollador`. Si un agente informa de que el hook le impidió un borrado que `proyecto.md` le pide, no lo hagas tú por tu cuenta: enseña al usuario la línea exacta que añadir a `.magents/rutas-autorizadas.txt`, con la ruta absoluta de la carpeta, que en este caso puede dejar de forma permanente, y pregúntale con AskUserQuestion si la añade y se continúa el mismo agente, si lo borra él o si te autoriza a borrarlo a ti esta vez.

Un archivo nuevo que solo sirva para probar no necesita nada de esto: se llama `magents-sonda-<algo>` o `magents_sonda_<algo>`, o va dentro de una carpeta `magents-sonda-<algo>/` (con el nombre y las subcarpetas que quiera), y `probador` lo crea y lo borra. Un cambio en un archivo real del proyecto para una prueba tampoco pasa por ese archivo: ver «Cambios temporales».

## Cambios temporales

Son los cambios en archivos reales del proyecto, o los archivos nuevos con un nombre real (como `css/sitio.css`), que el usuario acepta para las pruebas de una tarea («Cambio temporal» en «Necesidades de prueba» de `triaje.md`, o propuesto después y aceptado). Nunca fuera de la raíz del proyecto, en `.magents/` ni en un archivo con secretos reales. Los haces tú, no `probador`, y solo mientras corre `probador`:

1. **Antes de lanzarlo**, por cada cambio: si el archivo existe, cópialo con `cp -p` a `.magents/tareas/<id>/tmp/temporales/`, con su ruta relativa debajo; si no existe, apúntalo como nuevo. Aplica el cambio exacto aceptado, guarda también el resultado como `<ruta>.aplicado` en esa carpeta y anota en el historial «Temporales aplicados: <rutas>».
2. **En cuanto termine**, con cualquier veredicto, o si se corta: comprueba con `cmp` que cada archivo sigue igual que su `.aplicado`, y después devuelve cada archivo con `cp -p` desde la copia, o borra el nuevo con su ruta exacta. Comprueba con `cmp` contra la copia, o con `test ! -e`, que queda como estaba, y anota «Temporales deshechos». Borra entonces `tmp/temporales/`.
3. **Al retomar una tarea** cuyo historial tenga «Temporales aplicados» sin su «Temporales deshechos», deshazlos antes de nada.

Si no puedes deshacer uno, o el archivo ya no coincide con lo que aplicaste porque alguien lo cambió mientras tanto, no lo fuerces: enséñaselo al usuario, con la copia, y pregúntale. Díselo también en el resumen final si alguno quedó aplicado.

## Corrección de entorno

Si el triaje señala discrepancias con `proyecto.md`, enséñaselas al usuario en la consulta del paso 2, antes de la comprobación de entorno. Si hay que corregir la configuración o el entorno, lanza `preparador` en modo `generar` con lo que confirme y guarda su respuesta en `informes/preparacion-<n>.md`. Con `LISTO`, sigue con la comprobación de entorno, que ya no se puede omitir por no tener necesidades de prueba; si las pruebas se omiten por tarea menor, se omite igualmente. Con `BLOQUEADO`, aplica la regla de «Veredictos», con un máximo de tres bloqueos seguidos.

## Cambio de entorno que depende del código

A veces el entorno no se puede cambiar antes del desarrollo, porque el cambio solo funciona con el código nuevo: por ejemplo, un montaje de `compose.yml` sobre un archivo que la web aún no lee. El triaje debe decirlo en su plan, separado del resto, y el usuario lo acepta en la consulta del paso 2. Entonces:

1. La comprobación de entorno se hace antes del desarrollo, con el entorno sin cambiar.
2. `desarrollador` hace primero el código y después, en la misma iteración, el cambio de `.magents/entorno/`, de `antes-de-iniciar.sh` y de `proyecto.md`, sin tocar los scripts fijos. Puede que la web en marcha deje de responder hasta el reinicio: debe decirlo en su informe.
3. Tras el `IMPLEMENTADO`, reinicia tú el entorno con `.magents/scripts/iniciar.sh`, antes de las revisiones, para que no encuentren la web a medias. Ni `desarrollador` ni los revisores lo reinician; si `iniciar.sh` falla, vuelve a `desarrollador` con su salida. Las revisiones miran también esos archivos, que no están en el diff de git.
4. Antes de las pruebas, repite la comprobación de entorno, renombrando el informe anterior. Con `BLOQUEADO` por el cambio, vuelve a `desarrollador` como tras un rechazo.
5. Si una iteración posterior vuelve a cambiar el entorno, repite los puntos 3 y 4.

Anota en el historial cada reinicio y qué archivos quedan en el proyecto como parte del entorno, como un punto de montaje vacío.

## BD del usuario

El usuario usa la misma BD del entorno que los agentes y lo que crea en ella debe conservarse. `reiniciar-bd.sh` guarda una copia en `.magents/bd-usuario/` la primera vez que se restablece y la deja como pendiente; `restaurar-bd.sh` la devuelve a la BD. Esas copias pueden tener datos personales: el hook te bloquea leerlas, cambiarlas o borrarlas, y también `reiniciar-bd.sh --sin-copia`, que solo ejecuta el usuario. Para saber qué hay, `restaurar-bd.sh --estado`.

- **Copia pendiente al empezar una tarea nueva**: viene de una tarea que no terminó o de un reinicio a mano, y la BD actual es la de pruebas, quizá con cambios posteriores del usuario. Enséñale el nombre de la copia, que lleva su fecha, y pregúntale con AskUserQuestion: restaurarla ahora (`restaurar-bd.sh`; si aquella tarea cambió el esquema y sus cambios siguen en el código, con sus `.sql` de `despliegue/`), o descartarla y conservar la BD tal como está (`restaurar-bd.sh --descartar`, que no borra el archivo). Después sigue con el punto 5 de «Preparación».
- **Al retomar una tarea**: la copia pendiente es la de esta tarea, anotada en el historial. No la restaures ni vuelvas a copiar.
- **Código 3, falla una migración sobre los datos del usuario**: la BD tiene sus datos con el esquema anterior, y la web puede fallar con él. Enséñale el error. Si el fallo es del `.sql`, como una columna que ya existe o un valor por defecto que falta, es un defecto de la tarea: vuelve a `desarrollador` como tras un rechazo y, cuando las revisiones aprueben, repite con `restaurar-bd.sh --copia <copia> <migraciones>`. Si el fallo está en sus datos, como un duplicado que impide un índice único, decide él: los corrige y repites, o lo deja así.
- **Código 2, la copia no se carga**: la copia sigue intacta. Enséñale el error y la orden para repetirlo; no lo reintentes más de una vez.
- **Otro motor**: si la BD no es MySQL ni MariaDB, `reiniciar-bd.sh` avisa de que no guarda copia. Díselo al usuario al empezar.

## Fase interrumpida

Si un subagente se detiene sin veredicto, anótalo en el historial con lo que dejó a medias. Al relanzar esa fase, indícale qué se interrumpió y qué restos quedan. No cuenta como iteración.

## Pruebas interrumpidas o parciales

- **Tras un corte**: si puedes, continúa el mismo subagente con SendMessage e indícale que siga «Si se retoma» de `php-pruebas-firefox`.
- **Tras un `BLOQUEADO`**: continúalo igual, con la respuesta del usuario.
- **Si no puedes continuarlo**: relánzalo y pásale en el prompt la carpeta de evidencia más reciente de esa iteración que tenga `progreso.md`, para que reutilice lo que siga valiendo.
- **Criterio `PARCIAL`**: si termina con `BLOQUEADO` por un criterio `PARCIAL`, enseña al usuario qué queda fuera. Si acepta esa exclusión, anótalo en el historial y relanza `probador` solo para ese criterio, indicándole la exclusión aceptada.

## Desacuerdo

Si el desarrollador responde que un hallazgo es erróneo, no lo decides tú: la siguiente revisión lo reevalúa con ese argumento, y si se mantiene preguntas al usuario.

## Cambio de commit base

Si el usuario hace un commit antes de que empiece el desarrollo, cambia el commit base por el nuevo en su apartado de `estado.md`, anota el anterior en el historial y actualiza los cambios previos. Una vez empezado el desarrollo, el commit base ya no cambia.

## Inventario de una migración

Es la primera tarea de una migración a CFW («La tarea del inventario» de `.claude/skills/cfw/migracion.md`): solo escribe `.magents/migracion.md`. Sigue el flujo de siempre, con la seguridad y las pruebas omitidas por tarea menor si el triaje lo propone y el usuario lo acepta. Al pasar el documento a `revisor-codigo`, indícale que no está en el diff y que lo lea entero.

Cuando la revisión de código apruebe y antes de `documentador`, enseña al usuario el resumen del inventario (número de ids por tipo, las etapas y las dudas, con su id) y dile que lo repase en `.magents/migracion.md`, porque sale solo de leer el código. Pregúntale con AskUserQuestion si responde ahora a las dudas o tiene correcciones, o si lo deja para más adelante. Lo que conteste entra en una iteración por decisión del usuario, solo de documentación («Iteraciones por decisión del usuario» de `SKILL.md`), que `desarrollador` aplica con el id de cada punto. Las dudas que deje siguen abiertas en el documento.
