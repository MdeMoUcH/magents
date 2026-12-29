# Modo encargo

Vale solo cuando sigues `/tarea` desde `/encargo`, para una de las tareas de `.magents/autopilot/plan.md`. Fuera de un encargo no se lee. Lo que aquí no se cambia sigue como en `SKILL.md` y `casos.md`.

El usuario no está delante: **no uses AskUserQuestion** en ningún paso, salvo la parada del inventario de una migración («Migración»). Donde `/tarea` o `casos.md` digan que preguntes, aplica lo de aquí. Si un caso no está, elige la opción que cambia menos, no borra nada y deja fuera lo dudoso; si ninguna deja seguir con seguridad, la tarea se atasca («Atasco»). Cada decisión que habría sido del usuario va al registro.

## Registro de decisiones

Añade una línea por decisión a `.magents/autopilot/decisiones.md`, escribiendo con `Bash`:

```
- <AAAA-MM-DD> | <id de la tarea> | <tipo> | <qué se decidió> | <motivo> | <informe de donde sale>
```

Tipos: `duda`, `consecuencia directa`, `fuera de alcance`, `borrado`, `método de prueba`, `cambio temporal`, `tarea menor`, `pendiente del usuario`, `sugerencia`, `documentación`, `riesgo`, `criterio`, `atasco`, `BD`. Anótalo también en el historial de `estado.md`.

## Preparación (paso 1)

- **Puntos 1 y 2**: el repositorio, la calibración pendiente y `proyecto.md` ya los comprobó `/encargo` al empezar. Si `comprobar-entorno.sh` sale con error, no lo revises: es un fallo general y el encargo para («Atasco», último punto).
- **Punto 4**: guarda `estado.md` como siempre y añádele, tras «Cambios previos», este apartado:
  ```markdown
  ## Encargo

  <T0n> de .magents/autopilot/plan.md; copia .magents/autopilot/base-<NNNN>/
  ```
  No preguntes por los cambios previos ni guardes `cambios-previos.diff`: en un encargo son, sobre todo, las tareas anteriores, y la copia ya los deja fuera. Ejecuta después `.magents/scripts/copia-base.sh guardar <NNNN>`, antes del triaje. Si sale con 4 al retomar, la copia ya estaba: sigue. Con otro error, la tarea se atasca.
- **Punto 5**: el aviso de la BD lo da `/encargo` una vez al empezar: no lo repitas en cada tarea. Si hay una copia pendiente porque `restaurar-bd.sh` falló al cerrar una tarea anterior del encargo (está en el registro, tipo `BD`), no restaures ni descartes nada y sigue: `reiniciar-bd.sh` no la sobrescribe, y tus datos siguen en ella. Una copia pendiente que no venga de este encargo la resolvió `/encargo` al empezar; si aun así aparece, atasco.

## Prompts

A cada fase, además de lo de la tabla de `SKILL.md`, pásale: «Tarea de un encargo: el cambio es `informes/cambios.diff` («En un encargo» de `magents-normas`); copia de antes de la tarea en `.magents/autopilot/base-<NNNN>/`.» Al triaje y al desarrollador, pásales también el enunciado del plan, que es el texto de la tarea.

Ejecuta `.magents/scripts/copia-base.sh cambios <NNNN>`:
- tras cada `IMPLEMENTADO`, junto a `guardar-iteracion.sh`, para que las revisiones lo tengan;
- antes de `documentador`, cuando ya no quede ningún cambio temporal ni sonda.

Si sale con error, la tarea se atasca: sin ese diff los revisores no saben qué ha cambiado.

## Consulta tras el triaje (paso 2)

No hay consulta. Cada apartado de `triaje.md` se resuelve así:

| Apartado | Qué se hace |
|---|---|
| «Dudas» | La recomendación del triaje; si no la da, la opción que cambia menos. Vuelve al triaje con las respuestas, indicando que son decisiones del encargo |
| «Incluido por consecuencia directa» | Entra todo |
| «Fuera de alcance» | No se incluye nada: `documentador` lo pasa a la deuda |
| «Pendiente del usuario» | Se anota en el registro; no se aplica |
| «Borrados» | Ninguno: vuelve al triaje para que rehaga el plan sin ellos; si no puede, `BLOQUEADO` |
| «Discrepancias con .magents/proyecto.md» | No se corrige nada: atasco |
| «Necesidades de prueba» con un método no aceptado (ni en `proyecto.md` ni en una skill de dominio), un cambio de datos o un cambio temporal | Se acepta solo para esta tarea, si se deshace al terminar (`reiniciar-bd.sh`, el valor anterior anotado, o «Cambios temporales» de `casos.md`). No se añade a «Métodos de prueba aceptados». Si no se puede deshacer, atasco |

**Tareas menores**: según «Tareas menores» de `proyecto.md`: con `sí`, se omite lo que proponga el triaje; con `no`, `preguntar` o nada, no se omite nada.

**Vueltas al triaje**: como mucho dos por tarea. Si a la tercera aún quedan dudas o borrados, atasco.

## Veredictos y fases

- **`DUDAS` del triaje**: como en la tabla. **`BLOQUEADO` de cualquier fase**: atasco, salvo un `BLOQUEADO` de `probador` solo por un método de prueba o un criterio `PARCIAL`: el método se acepta como en la tabla; un criterio `PARCIAL` no se excluye, y la tarea se atasca.
- **«Decisiones del usuario»** (un informe deja un riesgo o una decisión): la opción que cambia menos. Si el riesgo es de seguridad o de pérdida de datos y ninguna opción lo evita, atasco.
- **Comprobación de entorno con un método o un cambio nuevo** (paso 3): como en la tabla.
- **«Desacuerdo»** que se mantiene tras la siguiente revisión: vale el hallazgo del revisor, y se corrige.
- **«Salir de la raíz»**: nunca. Atasco.
- **Borrado rechazado** por Claude Code o el hook: no se reintenta. Si la tarea puede seguir sin él, anótalo; si no, atasco.
- **Límite de 5 iteraciones o ciclo sin avance**: atasco.

## Criterios que fallan en las pruebas

Un criterio en `FALLA` se corrige en el código. No lo rebajes, no le cambies el límite ni la medida y no le excluyas casos porque el defecto no se note, sea pequeño o cueste otra iteración. Si no se consigue dentro del límite de iteraciones, atasco.

Solo puedes cambiar la **medida**, nunca lo que el criterio pide, y con las tres condiciones:

1. El informe de `probador` explica por qué la medida está mal: qué cuenta que no es el defecto. Quedarse cerca del límite no es una medida mala.
2. Un control demuestra que la medida nueva detecta el defecto: con el defecto provocado en una sonda, o en una versión del código que lo tenga, tiene que fallar.
3. El código actual la pasa, medida en todos los casos que pedía el criterio.

Continúa a `probador` con SendMessage, o relánzalo, con la medida nueva y el control que tiene que hacer; guarda su informe en `pruebas-<n>-2.md`. Si además falla otro criterio, corrige antes ese y haz esto en las pruebas de la iteración siguiente. Sin control, o si el control no falla, vale la medida de antes y se corrige el código. La medida de un criterio se cambia una sola vez por tarea: si con la nueva también falla, se corrige.

Anota cada cambio en el registro (tipo `criterio`), con la medida de antes y su resultado, la nueva y el suyo, y el resultado del control, y añádelo al final de `triaje.md`, sin borrar el texto original.

Esto no afecta a lo que el triaje ajuste tras la comprobación de entorno, antes de programar, porque aún es el plan. Anótalo también como `criterio`, y di si rebaja lo que se pedía.

## Sugerencias (paso 5)

- «Del cambio»: se aplica, en una iteración por decisión del encargo (`Causa: sugerencia`), que no cuenta para el límite.
- Sugerencias y endurecimientos: no se aplican; van al registro. Si ya hay esa iteración, el desarrollador corrige también las sugerencias, como hace siempre que hay otra iteración.
- Preexistentes: a la deuda, como siempre.
- «Textos»: como en «Correcciones de textos» de `SKILL.md`. Por sí solos no gastan la iteración de sugerencias. Tras aplicarlos, repite `copia-base.sh cambios <NNNN>`, y lee ahí el cambio si no hay delta.

Como mucho **una** iteración de sugerencias por tarea. Lo «del cambio» que salga después, en esa iteración o en la documentación, va a la deuda y se anota en el registro. La documentación del proyecto pendiente del paso 7 entra en esa misma iteración si aún no se ha usado; si ya se usó, va a la deuda.

En el paso 7, «Encargos del triaje no hechos» y «Observaciones sin contrastar» van al registro: no se pregunta, y el usuario las verá en el resumen.

## Al terminar (paso 8)

- **BD**: restaura como siempre. Si `restaurar-bd.sh` falla, no reintentes ni toques nada: tus datos siguen en la copia. Anótalo en el registro (`BD`), con la copia y los `.sql` de `despliegue/` de esta tarea, que el usuario tendrá que aplicar tras restaurarla, y sigue: la copia queda pendiente y las tareas siguientes no la tocan (punto 5 de «Preparación»). Desde entonces, al cerrar cada tarea no restaures: añade al registro sus `.sql` de `despliegue/`, en orden.
- **Versión estable**, si existe `.magents/scripts/estable.sh`: publica como siempre, al cerrar cada tarea. Si falla, anótalo en el registro (tipo `riesgo`) y sigue con el encargo. Una tarea atascada no publica: la estable se queda en la última tarea terminada. Si no se pudo restaurar la BD del usuario, publica igual: la estable tiene la suya.
- **Cierre**: no se enseña al usuario. Guarda el resumen de cambios y el mensaje de commit recomendado en `informes/cierre.md`, que `/encargo` usará en su resumen. Ejecuta `.magents/scripts/copia-base.sh borrar <NNNN>`: `cambios.diff` ya tiene lo que hizo la tarea.

## Atasco

Una tarea se atasca cuando no puede seguir sin el usuario. Entonces:

1. Deshaz los cambios temporales que queden aplicados y borra las sondas, con su ruta exacta.
2. Si la tarea cambió `.magents/entorno/` o `.magents/scripts/` (`find .magents/entorno .magents/scripts -type f -newer .magents/tareas/<id>/informes/estado.md`), no deshagas nada: la copia no los incluye, y el entorno quedaría a medias. Para el encargo entero y di qué archivos son.
3. Si no, ejecuta `.magents/scripts/copia-base.sh deshacer <NNNN>`: guarda lo que llevaba hecho en `informes/atascada.diff` y devuelve el código a la copia. Si sale con error, para el encargo y enséñale la salida.
4. Si hay copia pendiente de la BD, ejecuta `.magents/scripts/restaurar-bd.sh` sin los `.sql` de `despliegue/`: la tarea no se aplica.
5. Pon en `estado.md` `Pendiente: atascada en el encargo: <motivo>; lo hecho está en informes/atascada.diff` y anota el atasco en el registro, con el informe que lo causó.
6. Vuelve a `/encargo` con el motivo. No lances `documentador`.

El encargo para entero, sin seguir con otras tareas, si falla la comprobación del entorno, si ocurre lo del punto 2 o el 3, o si `/encargo` lo decide por su regla de atascos seguidos.

## Migración

En el inventario de una migración, la parada de «Inventario de una migración» de `casos.md` sí se hace, con AskUserQuestion, aunque el encargo vaya sin parar: es la única pregunta de una tarea. Si no se puede preguntar (lanzado con `claude -p`), pon en `estado.md` `Pendiente: el usuario debe repasar el inventario y contestar sus dudas` y vuelve a `/encargo`, que termina ahí.

## Retomar

Con `continuar <NNNN>`, si `estado.md` tiene el apartado «Encargo», sigue en modo encargo. La copia de la tarea sigue en `.magents/autopilot/base-<NNNN>/`: no la vuelvas a guardar.
