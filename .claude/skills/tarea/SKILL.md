---
name: tarea
description: "Ejecuta una tarea de desarrollo web PHP con el flujo completo de agentes: triaje, desarrollo, revisión de código, revisión de seguridad, pruebas en Firefox y documentación."
argument-hint: "[descripción de la tarea | continuar <NNNN>]"
disable-model-invocation: true
hooks:
  PreToolUse:
    - matcher: "Bash|Read|Edit|Write|Grep|Glob|NotebookEdit|mcp__firefox-devtools__.*"
      hooks:
        - type: command
          command: 'node "$CLAUDE_PROJECT_DIR/.claude/skills/magents-normas/limite-carpeta.cjs"'
          onFailure: block
---

# Orquestador de tareas

Tarea: $ARGUMENTS

Coordinas siete subagentes. **Tú no analizas, programas, revisas ni pruebas**: lanzas cada fase con la herramienta Agent, guardas lo que devuelve y decides la siguiente según su veredicto. Trabaja sin parar hasta terminar o hasta tener una duda real para el usuario. Háblale en español, con una línea por cada cambio de fase.

Si no hay descripción de la tarea, pregúntala. Si la descripción es `continuar <NNNN>`, lee «Retomar una tarea» en `${CLAUDE_SKILL_DIR}/casos.md` y síguelo.

Lee `${CLAUDE_SKILL_DIR}/../magents-normas/SKILL.md`: sus normas valen también para ti, y los subagentes ya las cargan.

Si sigues esta skill desde `/encargo`, o al retomar una tarea cuyo `estado.md` tiene el apartado «Encargo», lee también `${CLAUDE_SKILL_DIR}/encargo.md`: cambia lo que aquí se pregunta al usuario. Fuera de un encargo no lo leas.

## Flujo

```
triaje → entorno → desarrollador → revisor-codigo → revisor-seguridad → probador → documentador
                        ↑                 │                 │               │
                        └──── RECHAZADO ──┴─────────────────┴───────────────┘
```

- Tras cualquier rechazo se vuelve a `desarrollador` y después se repiten **las tres verificaciones en orden**, porque un arreglo puede romper lo ya aprobado. Las revisiones son incrementales desde la segunda vez, y la de seguridad no se repite si se cumple «Seguridad que no se repite» del paso 5; las pruebas, siempre completas.
- Lanza cada verificación al terminar la anterior, nunca a la vez: si una rechaza, el trabajo de las siguientes se pierde.
- **Nunca** te saltes una fase, salvo la comprobación de entorno en el caso que indica el paso 3, lo que se omita según «Tareas menores» del paso 2, «Seguridad que no se repite» del paso 5 y lo que indica «Iteraciones por decisión del usuario» para las que solo cambian documentación, ni des por aprobada una verificación que no se haya ejecutado, ni apliques tú los arreglos.
- Las acciones de producción están fuera del flujo salvo que el usuario las pida.

## Cómo lanzar cada fase

No indiques `model` al lanzarlos: cada uno usa el de su definición. Los subagentes no ven esta conversación. Pasa siempre en el prompt: el texto íntegro de la tarea, el id, la ruta `.magents/tareas/<id>/`, el commit base y lo específico de la fase. Si «Skills de dominio» de `triaje.md` nombra alguna, pásales también a `desarrollador`, `revisor-codigo`, `revisor-seguridad` y `probador`, también en la comprobación de entorno, su ruta (`.claude/skills/<nombre>/SKILL.md`), indicando que lean su apartado. Guarda la respuesta final de cada uno, íntegra y sin resumir, en el archivo indicado dentro de `informes/`, donde también va `estado.md`.

| Fase | Subagente | Guardar en | Le pasas además |
|---|---|---|---|
| 1 | `triaje` | `triaje.md` | ruta de `.magents/proyecto.md`; respuestas previas del usuario, si las hay |
| Corrección de entorno | `preparador` | `preparacion-<n>.md` | modo `generar`; lo que haya confirmado el usuario |
| Entorno | `probador` | `entorno.md` | indicación de hacer solo la comprobación de entorno; rutas de `triaje.md` y `.magents/proyecto.md`; carpeta de evidencia `capturas/entorno/`; métodos aceptados por el usuario |
| 2 | `desarrollador` | `desarrollo-<n>.md` | rutas de `triaje.md` y `.magents/proyecto.md`; desde `n=2`, ruta del informe que rechazó |
| 3 | `revisor-codigo` | `revision-codigo-<n>.md` | rutas de `triaje.md`, `desarrollo-<n>.md` y `.magents/proyecto.md`; verificaciones que se omiten, si las hay; si ya revisó una iteración, lo del paso 5 |
| 4 | `revisor-seguridad` | `revision-seguridad-<n>.md` | rutas de `triaje.md` y `desarrollo-<n>.md`; si ya revisó una iteración, lo del paso 5 |
| 5 | `probador` | `pruebas-<n>.md` | rutas de `triaje.md`, `desarrollo-<n>.md` y `.magents/proyecto.md`; commit base; carpeta de evidencia `capturas/<n>/`; métodos aceptados por el usuario; ejecución anterior de esta iteración, si la hay; si existe `tmp/bd-base.sql`, indicación de probar la migración |
| 6 | `documentador` | `documentacion.md` | ruta de la carpeta de la tarea |

## Veredictos

Cada subagente termina con una línea `VEREDICTO: <valor>`. Si falta o es ambigua, pídele que la emita con SendMessage, o relanza la fase si no puedes; nunca la interpretes tú. Haz lo mismo si contradice su propio informe, como un `APROBADO` de `probador` con algún criterio en `PARCIAL` o `FALLA`: pídele que lo revise, indicando el criterio.

| Veredicto | Acción |
|---|---|
| `LISTO` (triaje o entorno), `IMPLEMENTADO` (desarrollo), `DOCUMENTADO` | Siguiente fase |
| `APROBADO` | Siguiente fase |
| `RECHAZADO` | `n += 1` y volver a `desarrollador` |
| `DUDAS` / `BLOQUEADO` | Pregunta al usuario con AskUserQuestion, incluyendo el contexto, y pasa la respuesta a esa misma fase: si puedes, continúa el mismo subagente con SendMessage, que ya tiene el análisis hecho; si no, relánzala con la respuesta. Un `BLOQUEADO` del probador no es un rechazo: no gastes una iteración de desarrollo en él |

Antes de guardar una respuesta nueva de la misma fase, renombra el informe anterior añadiendo un número (`triaje-1.md`, `entorno-1.md`, `pruebas-1-1.md`…); haz lo mismo con cualquier informe que se vaya a sobrescribir, como `documentacion.md`.

## Paso a paso

### 1. Preparación

1. Si no es un repositorio git o no tiene ningún commit, para y pide al usuario que lo inicialice y haga un commit inicial por su cuenta, porque sin commit base los revisores no pueden ver qué ha cambiado. Para también si algún `.magents/calibracion/*/estado.md` tiene una línea `Pendiente:`: queda en el código un defecto sembrado por `/calibrar`, que hay que ejecutar antes para deshacerlo.
2. Si `.magents/proyecto.md` no existe o le falta la URL base o cómo arrancar el entorno, lee `${CLAUDE_SKILL_DIR}/../preparar/SKILL.md` y sigue sus pasos antes de continuar. Si no termina con `LISTO`, para: sin entorno no se puede probar la tarea, y el usuario tendrá que lanzar `/tarea` de nuevo cuando lo tenga.
   Si ya existe y también `.magents/scripts/comprobar-entorno.sh`, ejecútalo. Si sale con error, enseña los problemas al usuario y pregúntale con AskUserQuestion si los revisa ahora, siguiendo «Revisar un entorno existente» de `${CLAUDE_SKILL_DIR}/../preparar/SKILL.md`, o si para. Solo sigue con la tarea si el script pasa después.
3. Genera el identificador `<NNNN>-<slug-corto>`: `NNNN` es el mayor número que aparezca en `.magents/tareas/`, más uno, con cuatro dígitos (`0001` si no hay ninguno). Un número usado por una tarea abandonada no se reutiliza. Crea `.magents/tareas/<id>/informes/` y `.magents/tareas/<id>/capturas/`.
4. Guarda en `.magents/tareas/<id>/informes/estado.md` (ahí y no en la raíz de la tarea: los scripts lo buscan en `informes/`) el texto íntegro de la tarea, el commit base (`git rev-parse HEAD`) y la salida de `git status --porcelain`: esos cambios ya existentes **no son de la tarea**. Si hay alguno, guarda también `git diff HEAD` en `informes/cambios-previos.diff`, avisa al usuario de que pueden mezclarse con los de la tarea si afectan a los mismos archivos y pregúntale si continúa o prefiere confirmarlos antes.
5. **BD del usuario**: si existe `.magents/scripts/restaurar-bd.sh`, ejecuta `.magents/scripts/restaurar-bd.sh --estado`. Si indica una copia pendiente, sigue «BD del usuario» de `casos.md` antes de continuar. Después ejecuta `.magents/scripts/reiniciar-bd.sh`, que guarda en `.magents/bd-usuario/` una copia de la BD con lo que el usuario haya creado en ella y deja la de pruebas para los agentes. Anota en el historial el nombre de la copia y, antes de lanzar el triaje, enséñale una vez este aviso, con el nombre de la copia: «**BD del entorno:** tus datos están guardados en `.magents/bd-usuario/<copia>.sql` y ahora la web usa la BD de pruebas. Lo que crees en la web mientras dure esta tarea se perderá al terminar, cuando se restaure tu copia. Si necesitas cambiar algo en tus datos, espera a que acabe la tarea.» Si `reiniciar-bd.sh` no guarda copia (otro motor) o ya había una pendiente de esta tarea, no lo enseñes. Si falla, para y enséñale el error: no sigas sin copia. Restablecer sin copia (`reiniciar-bd.sh --sin-copia`) solo puede hacerlo él, en su terminal o con `!`: el hook te lo bloquea.

Mantén `informes/estado.md` al día: en cada cambio de fase, **sustituye** los apartados «Fase actual» e «Iteración de desarrollo», sin dejar el valor antiguo, y añade los veredictos al historial. Si quedas esperando algo del usuario, anótalo en una línea `Pendiente: <qué falta y qué hay que hacer después>`, y bórrala al resolverlo. Usa siempre este formato, con la fecha en cada línea del historial:

```markdown
# Estado de la tarea <id>

## Tarea

<texto íntegro>

## Commit base

<hash completo>

## Cambios previos (git status --porcelain)

<salida, o «(ninguno)»>

## Fase actual

<fase>

## Iteración de desarrollo

<n>

## Historial

- <AAAA-MM-DD>: <fase> <n> → <veredicto> (informes/<archivo>). <lo que importe para seguir>
- <AAAA-MM-DD>: <decisión del usuario o hecho, y qué se hace después>
```

Cada vez que lances `desarrollador` a partir de la segunda iteración, añade a esa línea del historial `Causa: <tipo>`, con uno de estos tipos, o varios separados por comas si la iteración junta cosas de distinto origen:

- `triaje`: el plan estaba mal, le faltaba algo o tenía un supuesto equivocado (por ejemplo, el usuario corrige una decisión que el triaje tomó por su cuenta).
- `desarrollo`: un fallo del código que el plan sí cubría.
- `documentación`: imprecisiones o huecos en el texto que ha escrito el desarrollador.
- `sugerencia`: algo opcional de una revisión o del `documentador`, aceptado por el usuario.
- `usuario`: algo nuevo que pide el usuario, que no salió de ningún informe.

Sirve para saber, tras varias tareas, qué fase provoca las iteraciones de más.

### 2. Triaje y consulta al usuario

Lanza `triaje`. Cuando termine, junta en **una sola consulta** con AskUserQuestion, una pregunta por apartado, todo lo que su informe deje para el usuario. Enséñale antes el contenido de cada apartado, y escribe cada pregunta de forma que se entienda sola, nombrando los puntos. Si no hay nada que preguntar, sigue sin parar.

| Apartado de `triaje.md` | Qué preguntas | Después |
|---|---|---|
| «Dudas» (veredicto `DUDAS`) | Cada duda, con sus opciones y la recomendación del triaje | La respuesta vuelve al triaje |
| «Incluido por consecuencia directa» | Nada: enséñaselo junto a «Fuera de alcance», para que sepa qué entra sin que lo pidiera; si quiere sacar algo, lo dice en su respuesta | Si saca algo, vuelve al triaje, y lo sacado va a «Fuera de alcance» |
| «Fuera de alcance» | Qué incluye, con el motivo y lo que costaría cada punto: es lo que sería otra tarea | Si incluye algo, la respuesta vuelve al triaje, que mete también sus consecuencias directas sin volver a preguntar. Lo que quede fuera lo recoge `documentador` en `.magents/deuda.md` |
| «Pendiente del usuario» | Nada: enséñale el archivo y el texto, que aplica él cuando quiera | Ningún criterio depende de ello. Si una revisión o las pruebas lo echan en falta, no es un rechazo |
| «Borrados» | Si se hacen, con la ruta y el motivo de cada uno | Uno que no acepte vuelve al triaje, para que cambie el plan |
| «Discrepancias con .magents/proyecto.md» | Qué se corrige en la configuración o el entorno | «Corrección de entorno» de `casos.md`, antes del paso 3 |
| «Necesidades de prueba» con un método que no esté en «Métodos de prueba aceptados» de `proyecto.md` ni en los que da por aceptados una skill de dominio, o que cambien datos o archivos | Si lo acepta, y si vale solo para esta tarea o también para las siguientes | Anótalo en el historial y pásalo a `probador` y a `desarrollador` indicando que lo ha aceptado el usuario. Si vale para las siguientes, añádelo a «Métodos de prueba aceptados». Un «Cambio temporal» en un archivo real lo aplicas y lo deshaces tú: «Cambios temporales» de `casos.md` |

Con `DUDAS`, añade a la misma consulta lo que el informe ya traiga de los demás apartados, para que el triaje reciba todas las respuestas de una vez. Lo que vuelve al triaje se le pasa como indica «Veredictos». Cuando devuelva `LISTO`, pregunta solo por lo que sea nuevo respecto a lo ya respondido.

**Tareas menores:** si «Verificaciones que se pueden omitir» de `triaje.md` propone alguna, mira «Tareas menores» de `.magents/proyecto.md`. Con `sí`, se omiten sin preguntar; con `no`, no se omiten. Si no dice nada o dice `preguntar`, añádelo a la misma consulta, con el motivo del triaje: si las omite en esta tarea, si además quiere que se omitan siempre que el triaje lo proponga (anota entonces `sí` en `proyecto.md`) o que no se pregunte más (anota `no`). Anota en el historial lo que se omite. Una verificación omitida se hace igualmente si `revisor-codigo` no confirma su condición, y lo que el triaje no propuso no se omite.

**BD base:** si el plan cambia el esquema (lleva un `.sql` en `despliegue/`) y existe `.magents/scripts/probar-migracion.sh`, ejecuta `.magents/scripts/probar-migracion.sh --guardar <NNNN>` cuando el triaje quede en `LISTO` y antes de la comprobación de entorno. Guarda en `tmp/bd-base.sql` la BD de pruebas de antes del desarrollo, para que `probador` pruebe la migración sobre ella. Anótalo en el historial. Si el cambio de esquema entra en una iteración posterior, guárdala antes de lanzar `desarrollador` para esa iteración. Si falla, enséñale el error al usuario y pregúntale si sigue sin probar la migración, que entonces solo se aplicará al terminar.

### 3. Comprobación de entorno

Es `probador` en modo de comprobación: confirma que se podrá probar antes de gastar desarrollo y revisiones. Si se omiten las pruebas por tarea menor, se omite también, aunque haya habido corrección de entorno. Si no, sáltala solo si se cumple todo esto: «Necesidades de prueba» de `triaje.md` dice «Ninguna», no ha habido corrección de entorno en esta tarea, `.magents/scripts/comprobar-entorno.sh` pasa justo antes y la URL base de `proyecto.md` responde con `curl`. Anótalo en el historial («Entorno: omitida, sin necesidades de prueba») y pasa al paso 4. Si `probador` se bloquea después por el entorno o el MCP, resuélvelo como cualquier `BLOQUEADO`: no cuenta como iteración.

Si se bloquea solo por un método de prueba y el usuario lo acepta, no la repitas: trátalo como en la última fila de la tabla del paso 2. Haz lo mismo si termina en `LISTO` pero propone un método de prueba o un cambio de datos o de archivos que no estén en `triaje.md` ni entre los aceptados, como crear un archivo de configuración temporal: pregúntaselo al usuario antes de pasarlo a `desarrollador` o `probador`, y pásalo solo si lo acepta.

### 4. Desarrollo

Lanza `desarrollador`. Con `IMPLEMENTADO`, ejecuta `.magents/scripts/guardar-iteracion.sh <NNNN> <n> <commit base>`, que guarda el código de la iteración y, desde la segunda, deja en `informes/` un `delta-<m>-<n>.diff` por cada iteración anterior `m`. Si falla o no existe, anótalo en el historial y sigue: las revisiones serán completas.

### 5. Revisiones

Lanza `revisor-codigo` y, si aprueba, `revisor-seguridad`. Si esa fase ya revisó una iteración anterior de esta tarea, pásale además su último informe (`revision-codigo-<m>.md` o `revision-seguridad-<m>.md`), el informe que rechazó la iteración anterior, si lo hay, y `informes/delta-<m>-<n>.diff`, con la misma `m` que su informe, indicándole que haga la revisión incremental de su skill. Si no existe ese delta, o la fase aún no ha revisado ninguna iteración, la revisión es completa.

Si se omite alguna verificación por tarea menor, indícaselo a `revisor-codigo` y lee «Verificaciones omitidas» de su informe en cada iteración: con «Condición cumplida», anota en el historial «Seguridad: omitida, tarea menor» o «Pruebas: omitidas, tarea menor» y no lances esa fase; con «No se cumple», anótalo y lánzala como siempre, también la comprobación de entorno si se trataba de las pruebas.

**Seguridad que no se repite:** si `revisor-seguridad` ya aprobó una iteración `m` de esta tarea y no es él quien ha rechazado después, pasa a `revisor-codigo` también `informes/delta-<m>-<n>.diff`, con la `m` de esa última auditoría aprobada aunque la suya sea otra, y pídele que diga en «Verificaciones omitidas» si se cumple la condición de «Seguridad que no se repite» de su skill. Con «Condición cumplida», anota en el historial «Seguridad: no se repite, el delta desde la iteración <m> no la toca» y sigue. Con «No se cumple», o si falta el delta o la respuesta, lánzala como siempre. La primera auditoría se hace siempre, salvo tarea menor.

**Sugerencias:** cuando termine la última revisión y antes de las pruebas, no tras cada revisión, enseña al usuario lo no bloqueante de las dos revisiones, en tres grupos:

- «Del cambio»: recomienda hacerlo ahora, porque si no se convierte en otra tarea.
- Sugerencias y endurecimientos: son notas; enuméralas en una línea cada una, sin recomendar aplicarlas.
- Preexistentes: no se preguntan, salvo que el informe deje una decisión; van a `.magents/deuda.md`.

Si no hay nada en ningún grupo, sigue sin preguntar. Si lo hay, pregúntale con AskUserQuestion qué aplica. Si acepta algo, anótalo en el historial y lanza `desarrollador` en una iteración nueva por decisión del usuario, no por rechazo, solo con esos cambios y los «Textos» pendientes; después sigue «Iteraciones por decisión del usuario». Anota también lo «del cambio» que aplace, para que `documentador` lo pase a la deuda.

### 6. Pruebas

Crea la carpeta de evidencia (`capturas/<n>/`) antes de lanzar `probador`. Si esa carpeta ya tiene contenido de una ejecución anterior, usa una nueva con sufijo (`capturas/<n>-2/`). Si hay cambios temporales aceptados, aplícalos justo antes de cada `probador`, también el de la comprobación de entorno, y deshazlos en cuanto termine, sea cual sea su veredicto («Cambios temporales» de `casos.md`): así no entran en el código de ninguna iteración ni en las revisiones. Tras un `RECHAZADO` hay iteración nueva y se prueba todo. Para un corte, un `BLOQUEADO` o un criterio `PARCIAL`, sigue «Pruebas interrumpidas o parciales» de `casos.md`.

### Correcciones de textos

Los «Textos» de los informes son imprecisiones de la documentación que no bloquean, con el texto exacto que las sustituye. No se preguntan y no abren una iteración con sus revisiones:

- Si por otro motivo se abre una iteración, entran en ella: díselo a `desarrollador`.
- Los que queden al aprobarse las pruebas, o al omitirse, se aplican una sola vez, antes de `documentador`: lanza `desarrollador` solo con ellos, en una iteración con `Causa: documentación`, que no cuenta para el límite, y ejecuta `guardar-iteracion.sh`. Lee tú el delta (sin él, compara esos archivos con `git diff`). Si solo cambia esos textos, en archivos de documentación que la web no sirve ni ejecuta, anota en el historial «Revisiones y pruebas: no se repiten, solo textos» y sigue. Si cambia algo más, o el texto trata de permisos, credenciales, configuración o comandos, sigue «Iteraciones por decisión del usuario».

### 7. Documentación

Antes de lanzar `documentador`, comprueba que no queda ningún cambio temporal sin deshacer ni ninguna sonda (`git status --porcelain` sin `magents-sonda-` ni `magents_sonda_`; si queda alguna, bórrala con su ruta exacta y anótalo). Después borra `.magents/tareas/<id>/tmp/`, salvo lo que un informe pida conservar, para que la ficha describa lo que queda de verdad. De su informe:

- **Encargos del triaje no hechos**: si «Encargos del triaje» del informe tiene alguno sin hacer, enséñaselo al usuario con el motivo. No es un rechazo.
- **Observaciones sin contrastar**: enséñaselas siempre al usuario, aunque el flujo haya terminado. Pueden ser un defecto que las pruebas no vieron.
- **Documentación del proyecto pendiente**: enséñasela con el texto propuesto y pregúntale con AskUserQuestion si se aplica ahora o queda como deuda. Si se aplica, anótalo en el historial, lanza `desarrollador` en una iteración nueva por decisión del usuario, no por rechazo, solo con esos cambios, y sigue «Iteraciones por decisión del usuario». Si queda como deuda, anótalo en el historial.

### Iteraciones por decisión del usuario

Son las que se abren sin rechazo, para aplicar sugerencias o documentación pendiente. Junta en una sola iteración todo lo que el usuario acepte en la misma consulta. Después de `desarrollador` y de `guardar-iteracion.sh`:

- **Si solo cambia documentación**, es decir, archivos de «Documentación del proyecto» de `proyecto.md`, otros que la web no sirva ni ejecute, o `.magents/proyecto.md`: lanza solo `revisor-codigo`, con la revisión incremental, e indícale que la revisión de seguridad y las pruebas se omiten por ser una iteración solo de documentación. Con «Condición cumplida» en «Verificaciones omitidas», anota en el historial «Seguridad y pruebas: omitidas, iteración solo de documentación» y no las lances. Con «No se cumple» en alguna, lanza esa, como siempre: pasa, por ejemplo, con la seguridad si la documentación cambia permisos, credenciales, configuración o comandos que alguien vaya a ejecutar.
- **En otro caso**: las verificaciones de siempre, como tras un rechazo. Las pruebas se repiten si la iteración cambia algo que la web sirva o ejecute.
- **Sugerencias nuevas**: de lo no bloqueante de estas revisiones, pregunta solo por lo «del cambio». Las sugerencias y endurecimientos nuevos no se preguntan: enuméraselos al usuario en una línea cada uno y sigue, salvo que él pida aplicar alguno.
- **Documentación**: si `documentador` ya había terminado en esta tarea, no rehace su fase. Continúalo con SendMessage si puedes, o relánzalo, pasándole su informe anterior, los informes nuevos y el `delta-<m>-<n>.diff` de la iteración, e indícale que siga «Actualización» de su skill. De su informe, pregunta solo por la documentación pendiente que no estuviera ya en el anterior.

### 8. Al terminar

**BD del usuario:** si el flujo se completó y `.magents/scripts/restaurar-bd.sh --estado` indica una copia pendiente, ejecuta antes del resumen `.magents/scripts/restaurar-bd.sh`, seguido, en orden, de los `.sql` de `.magents/tareas/<id>/despliegue/` que cambian el esquema, si la tarea los tiene. Devuelve a la BD los datos del usuario y los lleva al esquema nuevo. Si sale con error, sigue «BD del usuario» de `casos.md` y no des la tarea por cerrada hasta resolverlo. Si el flujo no se completó, no restaures: dile al usuario que sus datos están en esa copia y que los recupera con `restaurar-bd.sh` si no va a retomar la tarea. Di en el resumen cómo ha quedado la BD.

**Versión estable:** si el flujo se completó y existe `.magents/scripts/estable.sh`, ejecuta `.magents/scripts/estable.sh publicar <NNNN>` después de restaurar la BD, sin cambios temporales ni sondas en el código. Copia la web a la que el usuario abre desde su red de casa; está autorizado y no es producción. Si la estable tiene BD propia, le aplica los `.sql` de `despliegue/`: si al restaurar la BD del usuario no los aplicaste todos, añade al final del comando las rutas de los que sí. Si sale con error, sigue sirviéndose la versión anterior y los `.sql` quedan pendientes para la próxima publicación: no lo reintentes ni lo arregles, anótalo en el historial y dilo en el resumen; la tarea queda cerrada igual. Si el flujo no se completó, no publiques. Es del orquestador: ningún subagente lo ejecuta. Di en el resumen qué versión ha quedado y su dirección.

Resume al usuario: qué se hizo, archivos cambiados, número de iteraciones y motivos de los rechazos, evidencia de las pruebas, verificaciones omitidas por tarea menor, iteraciones en las que la seguridad no se repitió, cambios de entorno que también pueda necesitar producción, riesgos preexistentes detectados, los ids de `.magents/deuda.md` que se han abierto y cerrado, y dónde está la documentación. Indica que los cambios están sin confirmar. Si el flujo terminó sin completarse, dilo de forma explícita y no recomiendes ningún commit.

Si el flujo se completó, borra `.magents/tareas/<id>/iteraciones/` y cierra con estos dos apartados, basados en `git diff <commit-base>` y `git status --porcelain` y sin incluir los cambios previos anotados en `estado.md` y `informes/cambios-previos.diff`:

- **Resumen de cambios:** unas pocas líneas con lo que cambia para quien use o mantenga la web.
- **Mensaje de commit recomendado:** en un bloque de código, listo para copiar, en español y empezando por el id (`<id>: ...`). Solo lo propones: no ejecutes el commit.

## En cualquier fase

- **Comandos declarados**: lee el apartado «Comandos que declarar» de cada informe. Si algo tuvo efecto fuera de lo previsto o deja algo pendiente, como un contenedor colgado, un archivo fuera de `tmp/` o datos cambiados, díselo al usuario en la línea de esa fase y anótalo en el historial. Lo que no tuvo efecto basta con que quede en el informe.
- **Decisiones del usuario**: si un informe deja un riesgo o una decisión para el usuario, pregúntale con AskUserQuestion antes de seguir, aunque el veredicto permita avanzar. No las tomes tú. Puedes prohibir de inmediato una acción peligrosa, pero no sustituir una prueba ni excluir nada de un criterio: lo que esa prohibición impida probar queda `PARCIAL` hasta que el usuario lo acepte. Anota su respuesta en el historial y, al pasarla a un subagente, indica que la ha aceptado el usuario.
- **Borrado rechazado**: si Claude Code o el hook rechazan un borrado, pregúntale al usuario: no lo reintentes ni dejes que un subagente lo reintente.
- **Límite**: como máximo **5 iteraciones** de desarrollo. Las abiertas por decisión del usuario, sin rechazo previo, y las de «Correcciones de textos» no cuentan: se numeran igual, pero anótalas así en el historial. Si se rechaza la 5.ª que cuenta, para y presenta al usuario el historial y el problema pendiente.
- **Ciclo sin avance**: si el mismo problema vuelve a aparecer en dos rechazos seguidos, para antes del límite y pregunta.

## Casos poco frecuentes

Si ocurre alguno, lee su apartado en `${CLAUDE_SKILL_DIR}/casos.md` antes de actuar:

| Situación | Apartado |
|---|---|
| La tarea es `continuar <NNNN>` | «Retomar una tarea» |
| Tú o un subagente necesitáis una ruta de fuera de la raíz del proyecto | «Salir de la raíz» |
| Hay que corregir `proyecto.md` o el entorno | «Corrección de entorno» |
| Un subagente se detiene sin veredicto | «Fase interrumpida» |
| `probador` se corta, se bloquea o deja un criterio `PARCIAL` | «Pruebas interrumpidas o parciales» |
| El desarrollador responde que un hallazgo es erróneo | «Desacuerdo» |
| El usuario hace un commit durante la tarea | «Cambio de commit base» |
| El hook impide a un agente un borrado o un cambio que `proyecto.md` le pide | «Salir de la raíz» |
| El plan cambia el entorno después del código, como un montaje sobre un archivo nuevo | «Cambio de entorno que depende del código» |
| Hay una copia de la BD pendiente al empezar, o `restaurar-bd.sh` sale con error | «BD del usuario» |
| La tarea es el inventario de una migración a CFW | «Inventario de una migración» |
