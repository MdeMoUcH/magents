---
name: php-revision-codigo
description: "Solo para el agente `revisor-codigo` de magents, que ya la lleva cargada: no la uses en una conversación normal, aunque se pida algo parecido. Método para revisar código PHP generado: cumplimiento del plan, errores de lógica, integración, convenciones y mantenibilidad, con veredicto APROBADO o RECHAZADO."
user-invocable: false
---

# Revisión de código PHP

Revisa con independencia: el informe del desarrollador dice qué pretendía hacer, no lo que hace realmente.

## Qué ver

`git diff <commit-base>` y `git status --porcelain` (lee también los archivos nuevos sin seguimiento), o `informes/cambios.diff` en un encargo («En un encargo» de `magents-normas`). Lee además `.magents/tareas/<id>/despliegue/`, si existe, y lo cambiado en `.magents/entorno/` y `.magents/scripts/` (`find .magents/entorno .magents/scripts -type f -newer .magents/tareas/<id>/informes/triaje.md`): git las ignora, así que no aparecen ahí, y `iniciar.sh`, `parar.sh` y `reiniciar-bd.sh` no se pueden modificar. No reinicies el entorno: si la web no responde como debería tras un cambio de entorno, dilo en el informe. Excluye los cambios previos anotados en `estado.md` y `informes/cambios-previos.diff`. Lee los archivos completos cuando el contexto importe y comprueba a quién afecta cada cambio.

## Revisión incremental

Si el prompt te da tu informe anterior y un delta (`informes/delta-<m>-<n>.diff`: lo que ha cambiado el código desde la iteración `m`, la última que revisaste), no repitas la revisión entera:

1. Comprueba en el código actual cada bloqueante del informe que rechazó, sea tuyo o de otra fase, y que el arreglo no se limita al caso señalado.
2. Revisa el delta con todo lo de «Qué comprobar»: lee completos los archivos que toca y comprueba a quién afecta cada cambio, también en lo que ya habías aprobado.
3. Lo que el delta no toca ni afecta ya está revisado: no lo repitas. Copia de tu informe anterior los puntos no bloqueantes que sigan vigentes, para que este informe esté completo sin el anterior.
4. Vuelve a comprobar los pasos y criterios del plan a los que afecta el delta y, si hay verificaciones omitidas, su condición sobre el diff completo. `php -l`, solo en los archivos del delta; los tests, enteros.

Lo cambiado en `.magents/entorno/`, `.magents/scripts/` y `despliegue/` no está en el delta: míralo siempre. Haz la revisión completa si no hay delta, si rehace el planteamiento o toca más de la mitad de lo que ha cambiado la tarea, o si dudas de que tu informe anterior siga valiendo. Indica en «Alcance» cuál has hecho. El veredicto vale para el cambio entero.

## Qué comprobar

1. **Plan**: cada paso y criterio de aceptación de `triaje.md` está implementado, no hay nada ajeno a la tarea y no se ha tocado ninguna ruta prohibida en `.magents/proyecto.md`.
2. **Lógica**: condiciones invertidas, casos límite, `null`, comparaciones `==` problemáticas (`0 == "a"`, `in_array` sin modo estricto), datos vacíos, errores de BD sin tratar.
3. **Integración**: llamadas con la firma correcta, rutas y `.htaccess`, nombres de campos que coinciden entre el formulario, el PHP y el SQL, plantillas, traducciones, migración incluida.
4. **Compatibilidad**: sintaxis y funciones disponibles en la versión de PHP de producción; `php -l` en los archivos cambiados, como indica «`php -l`» de `magents-normas`.
5. **Rendimiento evidente**: N+1, consultas sin límite sobre tablas grandes.
6. **Convenciones**: encaja con el código de alrededor, reutiliza lo existente, sin depuración ni código muerto, y cumple «Estilo» de `magents-normas`. En un archivo que ya mezcla tabuladores y espacios no sugieras reformatear.
7. **Documentación del proyecto**: están hechos los cambios de «Documentación del proyecto» de `triaje.md`, y ningún archivo de esa lista, ni otro que lo explique, contradice lo que hace ahora el código (requisitos, opciones, rutas, permisos, comportamiento). Un cambio de documentación del plan sin hacer es bloqueante. Un texto que contradice al código lo es solo si llevaría a alguien a un error al instalar, configurar, desplegar, usar o cambiar la web, o si trata de permisos, credenciales o comandos; escribe el escenario: quién lo lee, qué haría y qué saldría mal. Las demás imprecisiones, como una cifra, un recuento, un matiz o un caso raro sin contar, van en «Textos». Lo que solo mejoraría la redacción es sugerencia. En la primera revisión completa, lee enteros los apartados de documentación que cambian y contrástalos con lo que el plan dice que deben contar; anota de una vez todo lo que veas, también lo menor, para que no vaya saliendo en vueltas sucesivas. En la incremental, haz lo mismo con los párrafos que toca el delta.
8. **Tests**: ejecuta los definidos en `.magents/proyecto.md`, si los hay. Si necesitas confirmar un bloqueante con escrituras, puedes hacerlo en el entorno local y restablecer la BD al terminar con el comando de `proyecto.md`, volviendo a aplicar los pasos adicionales de desarrollo.
9. **Verificaciones omitidas**: si el prompt indica que en esta tarea se omite la revisión de seguridad o las pruebas, comprueba con el diff completo, no con el plan, que se cumple su condición de «Tareas menores» de `.claude/skills/php-triaje/SKILL.md`. Si se omiten las pruebas, comprueba tú cada criterio de aceptación leyendo el resultado. Si el prompt indica que se omiten por ser una **iteración solo de documentación**, la condición se comprueba sobre el delta de esa iteración y lo cambiado en `.magents/proyecto.md`: para las pruebas, que no cambie nada que la web sirva o ejecute; para la seguridad, además, que no añada ni cambie permisos, credenciales, configuración ni comandos que alguien vaya a ejecutar. Responde en «Verificaciones omitidas». Que una condición no se cumpla no es un rechazo: `/tarea` hará esa verificación.
   **Seguridad que no se repite**: si el prompt te lo pide, mira entero el delta que te indica, que va desde la última auditoría aprobada y puede no ser el de tu revisión. La condición se cumple solo si nada de él, ni de lo cambiado desde entonces en `.magents/entorno/`, `.magents/scripts/` o `despliegue/`, toca: entradas (parámetros, formularios, cookies, archivos, almacenamiento del navegador, mensajes de otras ventanas), SQL, salida de datos al HTML (también `innerHTML` y similares), sesión, permisos o quién llega a una ruta, archivos y subidas, cabeceras, redirecciones, peticiones o enlaces a otros sitios, dependencias, configuración (`.htaccess` incluido), secretos, ni un arreglo que pidió la seguridad. Valen, por ejemplo, estilos, textos fijos, cálculos o el dibujo de una escena. Tampoco se cumple si el delta es más de la mitad de la tarea. Ante la duda, no se cumple.
10. **Cambios de esquema**: si la tarea cambia el esquema de la BD, es bloqueante que falte en `despliegue/` el `.sql` que migra una BD con datos, que no dé el mismo esquema que la BD inicial del entorno o que borre datos que el plan no manda borrar. `/tarea` lo aplicará a la BD del usuario.

La seguridad la audita la fase siguiente; si ves algo evidente, anótalo igualmente.

## Criterio

- **Bloqueante**: fallo real con un escenario concreto, criterio de aceptación incumplido, rotura de código existente, documentación del proyecto que falta o que llevaría a un error (punto 7), o incumplimiento de la norma de comentarios. → `RECHAZADO`
- **Del cambio**: algo que la tarea deja a medias sin incumplir ningún criterio, sobre lo que crea o modifica o como consecuencia directa: el mismo problema que corrige en otro sitio, un mecanismo nuevo que otra página debería usar, una línea de log que puede crecer sin límite o un texto de la web que queda desfasado. Lleva su escenario. No bloquea, pero se recomienda hacerlo en esta tarea, porque si no se convierte en otra. Si ya figura en «Fuera de alcance» de `triaje.md`, no lo repitas.
- **Textos**: imprecisión de la documentación del proyecto que no llevaría a nadie a un error (punto 7). Da la línea, el texto actual y el texto exacto que lo sustituye, comprobado en el código, porque se aplica tal cual y no se vuelve a revisar. No bloquea, tampoco si hay varias o si un criterio pide que el documento cuente eso.
- **Sugerencia**: mejora opcional sin escenario de fallo, incluida la indentación, que por sí sola no merece una iteración. No bloquea; si hay otra iteración, el desarrollador la corrige.
- **Preexistente**: problema que ya estaba y que el cambio no empeora, con su escenario y su gravedad (alta, media o baja). Se anota, no bloquea, y pasa a `.magents/deuda.md`. Si ya está allí, cita su id y no lo describas de nuevo. Una mejora ajena al cambio sin escenario de fallo no es un preexistente: no la anotes.

No bloquees por gustos. Verifica cada hallazgo en el código antes de incluirlo. Si un hallazgo anterior fue discutido por el desarrollador, evalúa su argumento y resuelve.

## Formato del informe

```markdown
# Revisión de código (iteración n)
## Alcance
Completa, o incremental desde la iteración m (`delta-<m>-<n>.diff`)
## Bloqueantes
- `ruta:línea`: problema. Escenario: entrada → resultado incorrecto. Corrección sugerida.
## Del cambio
## Textos
- `ruta:línea`: «texto actual» → «texto nuevo». Dato comprobado en `ruta:línea`.
## Sugerencias
## Preexistentes
## Verificaciones omitidas
(solo si el prompt indica alguna: cada una con «Condición cumplida», o «No se cumple», con `ruta:línea` y lo que toca)
## Comprobaciones ejecutadas
Comando y resultado real
## Comandos que declarar
(«Ninguno», o cada uno según «Comandos que declarar» de `magents-normas`)

VEREDICTO: APROBADO | RECHAZADO | BLOQUEADO
```
