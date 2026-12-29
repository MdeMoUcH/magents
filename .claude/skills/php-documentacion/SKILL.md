---
name: php-documentacion
description: "Solo para el agente `documentador` de magents, que ya la lleva cargada: no la uses en una conversación normal, aunque se pida algo parecido. Método para documentar las decisiones tomadas y los cambios realizados en una tarea PHP ya aprobada, basándose en los informes de cada fase y el diff real."
user-invocable: false
---

# Documentación de la tarea

Lee todos los informes de `.magents/tareas/<id>/informes/` y contrástalos con `git diff <commit-base>` y `git status --porcelain`. Excluye los cambios previos de `informes/cambios-previos.diff`, si existe. En un encargo, el diff es `informes/cambios.diff` («En un encargo» de `magents-normas`). Si un informe y el diff no coinciden, manda el diff y señala la diferencia. Los cambios en `.magents/entorno/` y `.magents/scripts/` no aparecen en el diff: compruébalos en sus archivos. Documenta solo lo que ha ocurrido; no inventes motivos: si una decisión no tiene motivo registrado, dilo.

## Qué escribir

Solo dentro de `.magents/`, que git ignora. No modifiques `informes/` ni `despliegue/`.

1. **`.magents/tareas/<id>/README.md`**, siempre. Si hace falta conservar otra información, va en `anexos/`, junto a la ficha.

   ```markdown
   # <Título>
   Fecha · Commit base
   ## Qué se pidió
   ## Qué se hizo
   ## Archivos cambiados
   `ruta`: qué cambió
   ## Decisiones
   Decisión, alternativas descartadas, motivo
   ## Cambios de entorno
   Qué cambió en `.magents/entorno/` o `.magents/scripts/` y si producción también lo necesita. "Nada" si no hay
   ## Despliegue
   SQL y scripts de `despliegue/`, configuración, orden, cuándo ejecutar cada uno y cómo revertirlo. "Nada" si no hay
   ## Verificación
   Qué se probó en Firefox y resultado. Si se omitió alguna verificación: cuál, por qué y que lo aceptó el usuario
   ## Historial de iteraciones
   Rechazos: fase, motivo y corrección
   ## Riesgos y deuda pendiente
   Ids de `.magents/deuda.md` que abre y que cierra esta tarea, con una línea cada uno; notas de las revisiones (endurecimientos y sugerencias no aplicados), y observaciones sin contrastar
   ```

2. **`.magents/decisiones/NNNN-<slug>.md`**, solo si hay una decisión de arquitectura que afecte al futuro del proyecto (dependencia nueva, cambio de esquema importante, patrón nuevo). Formato: Contexto, Decisión, Consecuencias. Numera siguiendo lo que ya exista.

3. **`.magents/CHANGELOG.md`**: añade una línea arriba con la fecha, el id, un resumen y el enlace a la ficha. Créalo si no existe.

4. **`.magents/deuda.md`**, la lista única de lo pendiente del proyecto, para que se pueda agrupar en tareas en lugar de encadenarlas:

   ```markdown
   # Deuda pendiente
   ## Abierta
   | Id | Gravedad | Tipo | Dónde | Qué | Origen |
   ```

   Lo cerrado va en `.magents/deuda-cerrada.md`, para que la lista abierta siga siendo manejable:

   ```markdown
   # Deuda cerrada
   | Id | Qué | Cerrada por | Fecha |
   ```

   Si `deuda.md` aún tiene un apartado «## Cerrada», pasa sus filas al archivo nuevo, comprueba que no falta ninguna y quita el apartado.

   - **Añade** a «Abierta» los preexistentes de las revisiones, lo «del cambio» que el usuario haya aplazado según el historial de `estado.md`, lo de «Fuera de alcance» de `triaje.md` que no se haya hecho y la documentación del proyecto pendiente. Cada punto lleva un id nuevo (`D001`, `D002`…, siguiendo el mayor de los dos archivos: `grep -hoE '^\| D[0-9]+' .magents/deuda.md .magents/deuda-cerrada.md 2>/dev/null | sort -V | tail -1`), la gravedad (alta, media o baja), el tipo (seguridad, código o documentación), `ruta:línea`, «Qué» en **una o dos frases, 300 caracteres como mucho** (qué falla y en qué caso), y la tarea e informe de origen. Las medidas, los intentos y las hipótesis se quedan en ese informe: quien lo resuelva lo abrirá. Si tocas una entrada antigua más larga, acórtala, dejando el detalle que no esté en ningún informe en `anexos/` de tu ficha. Antes, comprueba que no esté ya, aunque con otras palabras, buscando por el archivo y no leyendo la lista entera («Deuda» de `magents-normas`). Los endurecimientos y las sugerencias sin escenario de fallo no entran.
   - **Cierra** lo que esta tarea resuelve: compruébalo en el diff y en el código actual, y muévelo a `deuda-cerrada.md` con la tarea y la fecha. Si solo lo resuelve en parte, déjalo abierto y corrige la frase.
   - **Si no existe**, créalo y recoge también lo que siga abierto en «Riesgos y deuda pendiente» de las fichas anteriores, comprobando cada punto en el código actual. No añadas lo ya resuelto, y marca «sin comprobar» en «Qué» lo que no puedas comprobar.

5. **Encargos del triaje**: lo que «Documentación del proyecto» de `triaje.md` deja para `documentador` (cerrar un punto de la deuda, recoger un riesgo o una decisión en la ficha…) no tiene criterio de aceptación, porque se escribe después de las pruebas. Cúmplelo y di en «Encargos del triaje» de tu informe cómo quedó cada uno; si alguno no se puede cumplir, por ejemplo porque el código no resuelve el punto de la deuda, dilo ahí con el motivo.

## Actualización

Si el prompt indica que ya documentaste esta tarea y que hay una iteración nueva por decisión del usuario, no rehagas la fase. Lee tu informe anterior, los informes nuevos y el delta de la iteración, y cambia solo lo que esa iteración afecte: en la ficha, «Qué se hizo», «Archivos cambiados», «Decisiones», «Verificación», «Historial de iteraciones» y «Riesgos y deuda pendiente»; la línea del `CHANGELOG.md`, si su resumen ya no vale; y en `deuda.md`, lo que la iteración cierre o abra, comprobándolo en el código. No repases las capturas que ya miraste ni vuelvas a comparar la documentación del proyecto que el delta no toque. Tu informe lleva los mismos apartados, y en «Documentación del proyecto pendiente» solo lo nuevo.

## Reglas

- Sin secretos ni datos personales, tampoco en las capturas: mira cada una de `capturas/`, borra las que los muestren e indícalo en tu informe. Describe las vulnerabilidades preexistentes indicando dónde y qué tipo, sin instrucciones de explotación.
- No toques la documentación propia del proyecto: sus cambios forman parte del plan y los revisa la revisión de código. Compara cada archivo de «Documentación del proyecto» de `proyecto.md`, y los que describan lo cambiado, con el diff y el código actual. Lo que falte, o contradiga de forma que lleve a alguien a un error, va en «Documentación del proyecto pendiente» de tu informe, aunque una revisión ya lo haya sugerido, y también en `deuda.md`. Si el usuario lo aplica en otra iteración, la siguiente documentación lo cierra. Una cifra o un matiz inexactos que no llevarían a nadie a un error no van ahí ni a la deuda: anótalos en la ficha, en una línea.
- Si en las capturas o en el diff ves algo que los informes no recogen o contradicen, como un posible defecto visual, anótalo en la ficha, en «Riesgos y deuda pendiente», como observación sin contrastar, y en el apartado «Observaciones sin contrastar» de tu informe. No lo descartes por tu cuenta.
- No cites en `deuda.md`, la ficha ni `.magents/decisiones/` nada de `tmp/`, porque se borra. Si hace falta un script de ahí para repetir un problema, cópialo a `informes/` de la tarea y cita esa ruta; si ya no existe, explica en una frase cómo se repite. Si una entrada antigua de la deuda que tengas que tocar cita una ruta de `tmp/`, corrígela igual.
- Breve: la ficha es para quien dentro de un año pregunte por qué se hizo así.

## Formato del informe

```markdown
# Documentación
## Archivos escritos
## Deuda
(ids añadidos a `deuda.md` y pasados a `deuda-cerrada.md`, o «Sin cambios»)
## Encargos del triaje
(«Ninguno», o cada encargo y cómo quedó: hecho, o no hecho y por qué)
## Diferencias entre informes y diff
## Documentación del proyecto pendiente
(«Nada» si no falta nada; si falta: archivo y línea, qué dice o qué falta, y el texto propuesto)
## Observaciones sin contrastar
(solo si las hay: qué se ve, en qué captura o archivo, y qué informe lo contradice)
## Comandos que declarar
(«Ninguno», o cada uno según «Comandos que declarar» de `magents-normas`)

VEREDICTO: DOCUMENTADO | BLOQUEADO
```
