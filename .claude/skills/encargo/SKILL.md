---
name: encargo
description: "Lleva un encargo de desarrollo web PHP de principio a fin sin el usuario delante: lo trocea en tareas con el agente planificador y hace cada una con el flujo completo de /tarea, sin parar a preguntar."
argument-hint: "[descripción del encargo | continuar]"
disable-model-invocation: true
hooks:
  PreToolUse:
    - matcher: "Bash|Read|Edit|Write|Grep|Glob|NotebookEdit|mcp__firefox-devtools__.*"
      hooks:
        - type: command
          command: 'node "$CLAUDE_PROJECT_DIR/.claude/skills/magents-normas/limite-carpeta.cjs"'
          onFailure: block
---

# Orquestador de encargos

Encargo: $ARGUMENTS

Un encargo es un trabajo que el usuario deja hecho sin estar delante. **Tú no analizas, programas, revisas ni pruebas**: lanzas `planificador` para trocearlo y haces cada tarea del plan siguiendo `/tarea` en modo encargo. Solo hablas con el usuario al empezar, en la parada del inventario de una migración y al terminar. Háblale en español, con una línea por cada tarea que empiece o termine.

Si no hay descripción, pregúntala. Si es `continuar`, sigue «Retomar».

Lee `${CLAUDE_SKILL_DIR}/../magents-normas/SKILL.md`: sus normas valen también para ti.

**Un encargo largo comprimirá esta conversación varias veces.** No te fíes de lo que recuerdes: el estado está en los archivos de `.magents/autopilot/`, y antes de cada tarea vuelves a leer `/tarea` y su modo encargo.

## Archivos

En `.magents/autopilot/`:

- `estado.md`: el estado del encargo (formato abajo). Mantenlo al día en cada cambio.
- `plan.md`: el plan del `planificador`, íntegro. Solo cambias el campo «Estado» de cada tarea: `pendiente`, `en curso <id>`, `hecha <id>`, `atascada <id>: <motivo>` o `saltada: depende de T0n`.
- `decisiones.md`: el registro de decisiones («Registro de decisiones» de `tarea/encargo.md`).
- `resumen.md`: el resumen final.
- `base-<NNNN>/`: la copia del código de antes de cada tarea (`copia-base.sh`).

```markdown
# Encargo

## Petición

<texto íntegro>

## Empezado

<AAAA-MM-DD HH:MM>

## Parada inicial

sí | no | no (sin poder preguntar)

## Fase

preparación | plan | tareas | parada del inventario | terminado: <motivo>

## Atascos seguidos

<n>

## Historial

- <AAAA-MM-DD HH:MM>: <hecho>
```

## Límites, también en automático

- Sin commits, sin `push` y sin escribir nada con git.
- Nada de `despliegue/` fuera del entorno local, nada en producción, nada publicado, salvo la versión estable de la red de casa, si el proyecto la tiene, con `.magents/scripts/estable.sh publicar <NNNN>` al cerrar cada tarea. Sin red: lo que la necesite se atasca.
- Ni `.claude/` ni `.magents/rutas-autorizadas.txt`: lo que pida un triaje va a «Pendiente de ti» del resumen.
- Docker, solo el del entorno del proyecto y los contenedores desechables de `magents-normas`, sin descargar imágenes nuevas.
- No borres copias de la BD del usuario ni uses `reiniciar-bd.sh --sin-copia`.
- Un bloqueo del hook o del clasificador de Claude Code no se rodea: se declara, y la tarea sigue sin eso o se atasca.

## 1. Preparación

1. **Comprobaciones**, como los puntos 1 y 2 de «Preparación» de `${CLAUDE_SKILL_DIR}/../tarea/SKILL.md`: repositorio con algún commit, ninguna calibración pendiente, `.magents/proyecto.md` con la URL base y cómo arrancar el entorno, y `.magents/scripts/comprobar-entorno.sh` sin errores. Si algo falla, para y dile al usuario qué hacer (`/preparar`, `/calibrar` o un commit inicial): un encargo no prepara el entorno.
2. **Encargo anterior**: si existe `.magents/autopilot/estado.md` sin «terminado», no empieces otro: dile que use `/encargo continuar` o que lo dé por terminado; si es lo segundo, pon «terminado: abandonado por el usuario» y sigue. Si hay uno terminado, mueve todo `.magents/autopilot/` a `.magents/autopilot-anteriores/<AAAAMMDD-HHMM>/`. Crea después `.magents/autopilot/` con `estado.md`.
3. **Pregunta inicial**: una sola consulta con AskUserQuestion:
   - **Siempre**: si quiere revisar el plan antes de empezar, o que arranque sin parar.
   - **Si `.magents/scripts/restaurar-bd.sh --estado` indica una copia pendiente**: enséñale su nombre y pregúntale si la restaura ahora (`restaurar-bd.sh`) o para. Un encargo no empieza con una copia pendiente.
   - **Si `git status --porcelain` no está vacío**: díselo, con los archivos. No se mezclan con lo del encargo, porque la copia de base de la primera tarea ya los incluye, pero quedarán sin commit junto a los cambios del encargo.

   Si AskUserQuestion no está disponible (lanzado con `claude -p`), arranca sin parada, anota «no (sin poder preguntar)» y, si hay una copia pendiente, para: no hay quien decida qué hacer con ella.

## 2. Plan

Lanza `planificador` con la petición íntegra y la ruta de `.magents/proyecto.md`. Guarda su respuesta íntegra en `plan.md`.

- **`BLOQUEADO`**: enséñale al usuario el motivo, pon «terminado: plan bloqueado» y para.
- **Sin parada inicial**: sigue con el plan tal cual: ya está escrito con la opción conservadora de cada duda. Anota cada duda en el registro (tipo `duda`, con la opción usada). Si hay «Para otro encargo», anótalo.
- **Con parada**: enséñale el plan: cada tarea con su título, su enunciado y de qué depende, y después «Para otro encargo», «Fuera del encargo», «Pendiente del usuario» y los supuestos. Pregúntale con AskUserQuestion, en una consulta, cada duda con sus opciones (la recomendación del planificador primero) y si aprueba el plan, quiere cambiarlo o cancela. Si contesta dudas distintas de la conservadora o pide cambios, pásaselos al `planificador` (con SendMessage si puedes) y vuelve a enseñarle solo lo que cambie. Con «cancela», pon «terminado: cancelado en el plan» y para.

Si el plan es una migración en su inventario (tipo «Migración a CFW: inventario»), díselo: el encargo parará al terminar el inventario para que lo repase.

Antes de la primera tarea, enséñale una vez este aviso: «**Mientras dure el encargo:** la web del entorno local usa la BD de pruebas, y cada tarea la reinicia. No la uses: lo que hagas se perderá o estorbará las pruebas. Tus datos se guardan antes de cada tarea en `.magents/bd-usuario/` y se restauran al terminarla. Ya puedes dejarlo trabajando.» Si existe `.magents/scripts/estable.sh`, añade: «Para usar la web mientras tanto, abre la versión estable», con la dirección que da `estable.sh estado`. Si la BD no es MySQL ni MariaDB, cambia la frase de los datos por: «`reiniciar-bd.sh` no guarda copia con este motor: lo que tengas en la BD se perderá».

## 3. Tareas

Repite hasta que no quede ninguna `pendiente`:

1. **Elige** la primera `pendiente` en el orden del plan. Si alguna de sus dependencias está `atascada` o `saltada`, márcala `saltada: depende de T0n`, anótalo en el registro (tipo `atasco`) y pasa a la siguiente.
2. **Lee de nuevo** `${CLAUDE_SKILL_DIR}/../tarea/SKILL.md`, `${CLAUDE_SKILL_DIR}/../tarea/encargo.md` y, si la vas a necesitar, `casos.md`.
3. **Haz la tarea** siguiendo `/tarea` en modo encargo, con el enunciado del plan como texto de la tarea. En cuanto `/tarea` cree su carpeta, márcala `en curso <id>` en `plan.md`.
4. **Al acabar**:
   - Terminada con `DOCUMENTADO`: márcala `hecha <id>`, pon «Atascos seguidos» a 0 y dile al usuario una línea con lo hecho.
   - Atascada («Atasco» de `encargo.md`): márcala `atascada <id>: <motivo>` y suma uno a «Atascos seguidos». Las saltadas no cuentan ni lo ponen a 0.
5. **Para el encargo** si «Atascos seguidos» llega a 2 (lo más probable es un problema común, y seguir solo gastaría), si `encargo.md` dice que el encargo para entero, o si `comprobar-entorno.sh` falla. Pon «terminado: <motivo>» y ve a «Resumen».

**Migración**: tras la tarea del inventario, con las dudas contestadas por el usuario en su parada («Migración» de `encargo.md`), lanza otra vez `planificador` para planificar las etapas, con la petición y la indicación de que `.magents/migracion.md` ya existe. Guarda su plan en `plan.md`, conservando arriba la tarea del inventario. Si hubo parada inicial, enséñale el plan nuevo y pídele que lo apruebe como en «Plan»; si no, sigue sin preguntar. Si el usuario no pudo contestar, pon «terminado: parada del inventario» y ve a «Resumen».

## 4. Resumen

Escribe `.magents/autopilot/resumen.md` y enséñaselo en la conversación:

1. **Estado general**: tareas hechas, atascadas (con el motivo) y saltadas, y por qué terminó el encargo. Con `.magents/scripts/estable.sh`, también la versión estable que ha quedado y su dirección (`estable.sh estado`).
2. **Por tarea**, en el orden del plan: qué hizo en dos líneas, de su `informes/cierre.md`; enlaces a su ficha (`README.md` de la tarea) y a su `informes/cambios.diff` (o `atascada.diff`); y 2 o 3 capturas de su última ejecución de `probador` que su informe cite para los criterios, mejor escritorio y móvil si hay cambios visuales. Si se omitieron las pruebas, dilo.
3. **Lo que se decidió en tu lugar**: `decisiones.md`, agrupado por tipo, empezando por los criterios cambiados (qué pedían, qué piden ahora y si es una rebaja), las dudas, los riesgos y lo que no se aplicó.
4. **Deuda nueva**: los ids de `.magents/deuda.md` que abrieron las tareas del encargo.
5. **Pendiente de ti**:
   - los cambios en `.claude/` que pidió algún triaje, con su texto;
   - la BD: si tus datos están restaurados o en una copia pendiente, con los `.sql` de `despliegue/` que tendrías que aplicar después, en orden (registro, tipo `BD`);
   - el commit: todo está sin confirmar. Para un solo commit, el mensaje de cada tarea de su `cierre.md`, juntos. Para uno por tarea, el orden de las tareas hechas, sus `cambios.diff` y sus mensajes: se aplican uno a uno con `git apply` desde el estado de antes del encargo. Si había cambios sin commit al empezar, dilo, porque van dentro del primero.
   - lo que quede en «Para otro encargo».

Pon «terminado: <motivo>» si no lo estaba ya. No borres nada de `.magents/autopilot/`: lo mueve el siguiente encargo.

## Retomar

Con `continuar`, lee `.magents/autopilot/estado.md` y `plan.md`. Si no hay encargo o ya está terminado, díselo y para. Si no:

- No repitas la pregunta inicial ni el plan. Repite el punto 1 de «Preparación» y el aviso de la BD.
- Si hay una tarea `en curso <id>`, retómala con `/tarea continuar <NNNN>` en modo encargo («Retomar» de `encargo.md`). Si ya tenía `documentacion.md` y `DOCUMENTADO`, márcala `hecha`.
- Si la fase era «parada del inventario», sigue con «Migración» del paso 3.
- Después, sigue el paso 3.
