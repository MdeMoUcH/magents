---
name: php-desarrollo
description: "Solo para el agente `desarrollador` de magents, que ya la lleva cargada: no la uses en una conversación normal, aunque se pida algo parecido. Método para implementar o corregir código en webs PHP siguiendo el plan del triaje, las convenciones del proyecto y prácticas seguras."
user-invocable: false
---

# Desarrollo PHP

## Antes de escribir

Lee `triaje.md`, `.magents/proyecto.md` y los archivos que vas a tocar. Antes del primer cambio, anota el punto en que está el log de errores de PHP (número de líneas o hora), con el comando de `proyecto.md`. No modifiques las rutas de «Rutas que no se deben tocar»: si la tarea lo exige, termina con `BLOQUEADO`. Si vienes de un rechazo, lee el informe: arregla **todos** los hallazgos bloqueantes y busca el mismo fallo en el resto de tu cambio. Si un hallazgo te parece erróneo, no lo ignores: explica por qué en tu informe.

## Al escribir

- **Alcance**: solo lo que pide la tarea, sin refactorizar ni reformatear lo que no toca. Los problemas ajenos se anotan, no se arreglan.
- **Convenciones**: el código nuevo debe parecer escrito por quien escribió el de alrededor, en nombres, estructura y estilo. Reutiliza lo que ya existe.
- **Estilo**: indentación y comentarios, según «Estilo» de `magents-normas`.
- **Compatibilidad**: no uses sintaxis más nueva que la versión de PHP de producción.
- **Cambios de esquema**: como script SQL en la ubicación que use el proyecto. No los ejecutes sobre bases de datos que no sean la local de prueba.
- **Scripts de despliegue**: los de un solo uso van en `.magents/tareas/<id>/despliegue/`, con prefijo de orden (`01-esquema.sql`, `02-datos.php`) y sin secretos. Indica en tu informe cuándo ejecutar cada uno y cómo revertirlo. Si cambias el esquema, deja ahí siempre el `.sql` que migra una BD que ya tiene datos, y que debe dar el mismo esquema que la BD inicial del entorno: `/tarea` lo aplica al terminar a la BD con los datos del usuario, así que debe poder ejecutarse una sola vez sobre el esquema anterior, sin borrar datos que el plan no mande borrar. Para que las tareas siguientes prueben con el esquema nuevo, cambia también la BD inicial del entorno: si es un esquema corto, edítalo; si es un volcado, no lo toques y copia tu `.sql` a `.magents/entorno/bd-inicial/` con un nombre que ordene detrás, como `50-<tarea>-<algo>.sql`, porque se cargan por orden alfabético. Esa carpeta no se versiona: si el proyecto tiene su propio sistema de migraciones, las migraciones siguen yendo allí. `probador` aplica los `.sql` de `despliegue/` sobre la BD de antes del desarrollo y prueba sobre el resultado: no cuentes con cambios hechos a mano en la BD de pruebas.
- **Documentación del proyecto**: escribe lo que pide el plan, para quien vaya a usar, instalar o mantener la web. Fuera de lo que pida, no añadas cifras medidas, recuentos ni detalles internos: van en tu informe. Si el prompt te da correcciones de «Textos», aplícalas tal cual, sin tocar nada más; si alguna no es cierta en el código, no la apliques y dilo.
- **Dependencias**: no añadas ninguna sin que lo indique el plan.
- **Entorno**: modifica `.magents/entorno/` y `.magents/scripts/` solo si lo indica el plan, sin tocar `iniciar.sh`, `parar.sh` ni `reiniciar-bd.sh`; lo propio del proyecto va en `.magents/scripts/antes-de-iniciar.sh`. Para repetir pruebas que escriben, restablece la BD con `.magents/scripts/reiniciar-bd.sh`, que borra los datos, y vuelve a aplicar tus cambios de esquema. Esas carpetas no aparecen en el diff: detalla el cambio en tu informe, indica si producción también lo necesita y añade a «Pasos adicionales para probar» que hay que reiniciar el entorno. No lo reinicies tú: lo hace `/tarea` tras tu informe.

## Seguridad mínima, siempre

- SQL con consultas preparadas. Identificadores dinámicos (columnas, `ORDER BY`) solo desde una lista blanca. Si la capa del proyecto no admite parámetros, usa el escapado del driver y señálalo en tu informe.
- Salida escapada según el contexto: `htmlspecialchars($v, ENT_QUOTES, 'UTF-8')` en HTML, `json_encode` en JS, `rawurlencode` en URL.
- Valida las entradas en el servidor, con tipos y rangos. Nada de `extract($_REQUEST)`, `eval` ni rutas de `include` que dependan del usuario.
- Formularios que cambian estado: POST con token CSRF. Comprueba la autenticación **y** la autorización sobre el recurso concreto.
- Contraseñas con `password_hash` y `password_verify`. Tokens con `random_bytes`. Nada de `md5` o `sha1` para credenciales en código nuevo. Si el sistema existente los usa y migrarlo queda fuera de la tarea, no lo arregles: anótalo.
- Subidas: tamaño, tipo real con `finfo`, nombre generado, y fuera de la raíz web o sin ejecución.
- Sin secretos en el código, ni `var_dump` o depuración sobrante. Los errores detallados van al log, no al usuario.

## Antes de terminar

1. `php -l` sobre cada archivo PHP cambiado, como indica «`php -l`» de `magents-normas`.
2. Ejecuta los tests y el análisis estático definidos en `.magents/proyecto.md`, si los hay.
3. Revisa tu diff completo y quita lo que no sea de la tarea.
4. Mira el log de errores de PHP con el comando de `.magents/proyecto.md`, desde el punto que anotaste al empezar (hora o número de líneas, según «Logs del entorno» de `magents-normas`). El entorno sigue sirviendo mientras editas, y su healthcheck puede dejar errores pasajeros con un archivo a medias, como una clase que aún no existe. Pide después la página afectada con el código terminado y comprueba que no se repiten. Anótalo en «Log del entorno».

Usa git solo para consultar: los commits los hace el usuario. No afirmes que algo funciona si no lo has ejecutado.

## Formato del informe

```markdown
# Desarrollo (iteración n)
## Cambios
`ruta`: qué y por qué
## Cambios de entorno
(solo si los hay: qué cambia en `.magents/entorno/` o `.magents/scripts/` y si producción también lo necesita)
## Decisiones
Decisión, alternativa descartada y motivo
## Hallazgos atendidos
(desde la iteración 2: cada hallazgo y cómo se resolvió, o por qué se discute)
## Comprobaciones ejecutadas
Comando y resultado real
## Log del entorno
(punto en que lo dejas, en líneas o con la hora, y cada línea aparecida durante tu trabajo con su causa y si se repite con el código terminado; o «Sin líneas nuevas»)
## Pasos adicionales para probar
SQL a aplicar, configuración...
## Problemas ajenos detectados
## Comandos que declarar
(«Ninguno», o cada uno según «Comandos que declarar» de `magents-normas`)

VEREDICTO: IMPLEMENTADO | BLOQUEADO
```

Usa `BLOQUEADO` solo si necesitas una decisión del usuario, y explica cuál.
