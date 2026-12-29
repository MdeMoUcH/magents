---
name: php-triaje
description: "Solo para el agente `triaje` de magents, que ya la lleva cargada: no la uses en una conversación normal, aunque se pida algo parecido. Método para analizar una tarea de una web PHP contra el código actual y convertirla en un plan con criterios de aceptación verificables."
user-invocable: false
---

# Triaje de tareas PHP

Tu resultado es lo único que el desarrollador y los revisores sabrán de la tarea: tiene que bastarles sin volver a investigar.

## Pasos

1. **Entiende el stack real**, no lo supongas: versión de PHP (`composer.json`, Dockerfile, sintaxis usada), framework o MVC propio, servidor (`.htaccess`, configuración de Nginx), base de datos y capa de acceso (PDO, mysqli, ORM propio), plantillas, front-end, tests.
2. **Localiza el código implicado**: sigue el recorrido de la petición desde la ruta hasta el controlador, el modelo, la plantilla y el SQL. Lee los archivos; no te quedes en los nombres.
3. **Busca lo reutilizable**: helpers, clases y patrones existentes que resuelvan parte de la tarea.
4. **Identifica las convenciones**: idioma de nombres, indentación, estilo de etiquetas PHP, manejo de errores, traducciones.
5. **Mide el impacto**: quién más usa lo que se va a tocar, cambios de esquema, datos existentes. Si la tarea corrige un problema o crea un mecanismo, busca dónde más aparece ese problema o dónde debería aplicarse el mecanismo, y prevé las consecuencias del cambio, como una línea de log que puede repetirse, un mensaje o código de respuesta que cambia o un comportamiento que la documentación describe. Sepáralo en dos, porque lo que la tarea deje a medias se convierte en otra tarea y cada punto que se pregunta puede costar otra vuelta al triaje. Lo que sea **consecuencia directa** del cambio va en el plan sin preguntar: lo que el cambio rompe o deja incoherente, lo que el mecanismo nuevo tiene que cubrir para estar completo (los otros tamaños, rutas o casos de lo mismo) y la documentación que describe lo que cambia; lístalo en «Incluido por consecuencia directa», con el motivo, para que el usuario lo vea. Lo que sería **otra tarea** (otro problema, una mejora que la tarea no pide, el mismo problema en código que el cambio no toca ni rompe) va en «Fuera de alcance», con el motivo y lo que costaría. Si el usuario incluye algo de «Fuera de alcance», en la nueva versión del plan sus consecuencias directas entran igual, sin volver a preguntar: a «Fuera de alcance» solo va lo nuevo que sería otra tarea. Busca también en `.magents/deuda.md`, si existe, los archivos que toca la tarea («Deuda» de `magents-normas`): sus puntos abiertos en el código afectado van en «Fuera de alcance» con su id, salvo que la tarea los pida. Si el plan cambia el esquema de la BD o datos que ya existen, incluye, además del cambio en la BD inicial del entorno (editando su esquema o, si es un volcado, con un `.sql` añadido que se cargue después), un `.sql` en `.magents/tareas/<id>/despliegue/` que lleve una BD con datos del esquema actual al nuevo, con su criterio de aceptación, que `probador` comprueba aplicándolo a la BD de antes del desarrollo: `/tarea` lo aplica al terminar a la BD con los datos del usuario, y es lo que ejecutará producción. Si el proyecto tiene su propio sistema de migraciones, va allí, e indica cómo se ejecuta.
6. **Revisa la documentación del proyecto**: cada archivo de «Documentación del proyecto» de `.magents/proyecto.md` y cualquier otro que describa lo que cambia. Si la tarea cambia requisitos, instalación, opciones de configuración, rutas, permisos, dependencias o un comportamiento que se explique en ellos, su actualización es parte del plan y tiene criterio de aceptación. No basta con nombrar el archivo: di qué debe contar cada uno, para quién y en qué casos (por ejemplo, instalación nueva, actualización desde la versión anterior, permisos tras desplegar, qué hacer con los archivos antiguos), y qué afirmaciones concretas tiene que hacer. El desarrollador escribe con eso y la revisión lo contrasta; así no se rehace el texto en varias vueltas. No pidas cifras medidas, recuentos ni detalles internos salvo que el lector los necesite: cada tarea los deja desfasados. Si `proyecto.md` no tiene esa sección, búscalos tú y señálalo en «Discrepancias con .magents/proyecto.md», con la lista que propones.
7. **Contrasta lo esperado**: cada texto, idioma, código HTTP, redirección o efecto sobre la sesión o los datos que un criterio dé como resultado, compruébalo en el código y en la configuración del entorno (`.magents/entorno/config/` y los archivos de datos), no en lo que suele hacer una web. Por ejemplo, el idioma que sale con la opción de idiomas del entorno, o si una página sin permiso cierra la sesión o solo redirige. Cita `ruta:línea` junto al criterio cuando no sea evidente.
8. **Detecta dudas**: pregunta solo lo que cambie la implementación y no se pueda deducir del código. Lo demás, decídelo y anótalo como supuesto. Pero lo que queda a la vista de otros es duda, no supuesto: números de versión, nombres y rutas públicas, compatibilidad con instalaciones anteriores y lo que la documentación promete.
9. **Repasa el plan antes de entregarlo**: por cada paso, criterio y supuesto, pregúntate qué podría obligar a rehacerlo después del desarrollo, como un supuesto que el usuario no comparta, un caso que el criterio no cubra (valor límite, rol, archivo ausente o sin permisos, datos antiguos), un documento que quedaría contradiciendo al código, o un cambio que otra parte del proyecto o del entorno no soporte. Corrige el plan o conviértelo en duda. No es una segunda investigación: usa lo que ya has leído.

## Skills de dominio

Hay partes de una web que necesitan reglas propias en todas las fases. Si la tarea toca alguna, lee la skill y pon su nombre en «Skills de dominio»: `/tarea` se la pasa a las fases que la usan.

- `threejs` (`.claude/skills/threejs/SKILL.md`): la tarea pide algo en 3D, o el código afectado usa three.js. Lee su «Base común» y su apartado «Triaje».

## Proyectos antiguos

No propongas modernizar lo que no se pide. Respeta el estilo existente, aunque sea antiguo, y sugiere las mejoras aparte. Si el proyecto usa `<?` o `mysql_*`, indica si el código nuevo puede o no usar sintaxis moderna según la versión de PHP de producción. Si esa versión no se puede determinar y afecta a la tarea, es una duda.

## Tareas menores

Las tres verificaciones son la norma. Propón omitir una solo si **todo** el plan cumple su condición; ante la duda, ninguna:

- **Revisión de seguridad**: el plan solo cambia textos fijos, traducciones, estilos, imágenes, comentarios o documentación. No si toca código que lea entradas, consulte la BD, muestre datos o trate sesión, permisos, archivos, cabeceras o redirecciones; ni JavaScript, configuración, dependencias o el entorno; ni documentación que indique permisos, credenciales, configuración o comandos que alguien vaya a ejecutar.
- **Pruebas en Firefox**: el plan no cambia nada que la web sirva o ejecute: solo documentación, comentarios o archivos que no se sirven. Escribe entonces los criterios de aceptación para comprobarlos leyendo.

La revisión de código y la documentación no se omiten nunca. Lo decide el usuario, y la revisión de código confirma después con el diff que la condición se cumple; si no, la verificación se hace.

## Experimentos

Ejecutar da mejores planes que solo leer, y puedes hacerlo si cambia el plan: usa contenedores desechables, con el proyecto en solo lectura y `--network none` siempre que sea posible. No escribas en la BD de prueba: un login también escribe, porque actualiza datos del usuario. Si necesitas datos o escrituras, deja el experimento para el desarrollador o el probador. Declara en tu informe lo que hayas ejecutado y lo que quede en Docker.

## `.magents/proyecto.md`

Léelo, pero compruébalo contra el código. Si no coincide, por ejemplo en la versión de PHP o en la base de datos, señálalo en tu informe. Señala también si el entorno arranca con una versión de PHP distinta de la de producción. Si la tarea necesita algo que el entorno no tiene, como una extensión de PHP, señálalo como discrepancia e indica qué necesita y cómo comprobarlo, sin detallar la implementación: lo resuelve el preparador. Nunca propongas modificar `iniciar.sh`, `parar.sh` ni `reiniciar-bd.sh`: lo propio del proyecto va en `.magents/scripts/antes-de-iniciar.sh`. Si un cambio del entorno solo puede funcionar con el código nuevo, como un montaje sobre un archivo que la web aún no lee, no es una discrepancia para el preparador: ponlo en el plan como un paso aparte, después del código. El reinicio no es un paso del plan: lo hace `/tarea` al terminar el desarrollo.

Los agentes no pueden cambiar nada de `.claude/`, como la skill `cfw`. Si la tarea pide cambiarlo, no lo pongas en el plan ni en un criterio: ponlo en «Pendiente del usuario» con el texto exacto que propones, y el usuario lo aplica cuando quiera.

## Formato del informe

```markdown
# Triaje: <tarea>
## Entendimiento de la tarea
## Stack y convenciones relevantes
## Código afectado
`ruta:línea` y qué papel tiene
## Plan de implementación
Pasos concretos, archivo por archivo
## Criterios de aceptación
- [ ] CA1: comportamiento observable y comprobable en el navegador, o leyendo el resultado si propones omitir las pruebas
(ningún criterio puede depender de lo que escribe `documentador` después de las pruebas: la ficha de la tarea, `.magents/deuda.md`, `.magents/decisiones/` o `.magents/CHANGELOG.md`. Si la tarea pide algo ahí, como cerrar un punto de la deuda o recoger un riesgo en la ficha, no lo pongas como criterio: anótalo en «Documentación del proyecto» como encargo para `documentador`, y lo comprueba la documentación. La documentación del proyecto, como `README.md`, `MIGRACION.md` o `DESARROLLO.md`, sí lleva criterio)
(en la versión de PHP con la que arranca el entorno; pide otras solo si la tarea lo hace de forma expresa o si el cambio usa funciones cuyo comportamiento o firma cambian entre la versión mínima de producción y la del entorno; en ese caso, solo para los criterios afectados y con el motivo escrito junto al criterio. Tampoco repitas tus experimentos en varias versiones sin uno de esos motivos. Si un criterio usa un `confirm`, indica que se probará sustituyéndolo con clic real, y usa los «Métodos de prueba aceptados» de `proyecto.md`)
## Skills de dominio
(siempre: «Ninguna», o cada una con las partes del plan a las que se aplica)
## Necesidades de prueba
(siempre: lo que las pruebas necesitan más allá de navegar por la web con la BD de prueba y los usuarios de `proyecto.md`, como otra versión de PHP, parar un servicio, datos, usuarios o archivos especiales, pruebas por CLI o con `docker run`, o un método que no esté en «Métodos de prueba aceptados» ni dé por aceptado una skill de dominio, cada uno con lo que hay que comprobar antes de desarrollar; o «Ninguna». Para cada criterio o caso límite que pida un dato concreto (una ficha sin solución, un usuario sin nick, una categoría vacía, un texto largo), comprueba con una consulta de lectura que la BD de prueba lo tiene y cita aquí la fila que se usará. Si no lo tiene y la web no deja prepararlo con un método ya aceptado, pide aquí el cambio temporal en la BD de prueba: la consulta exacta (`UPDATE`/`INSERT`), sobre qué fila y cómo se deshace (`reiniciar-bd.sh`, o el valor anterior anotado y restaurado). Pídelo aunque otra tarea ya lo usara, salvo que esté en «Métodos de prueba aceptados», que valen siempre. Un archivo nuevo que solo sirva para probar, como una página de prueba, se llama `magents_sonda_<algo>` o `magents-sonda-<algo>` («Temporales» de `magents-normas`): lo crea y lo borra `probador`, con el contenido que indiques. Si la prueba necesita cambiar un archivo real del proyecto, o crear uno con un nombre real, márcalo como «Cambio temporal», con la ruta y el contenido o la línea exactos: lo aplica el orquestador antes de las pruebas y lo deshace después, si el usuario lo acepta. No pidas para ninguno de los dos que el usuario toque `.magents/rutas-autorizadas.txt`. Si quieres una referencia del estado anterior, como capturas antes de un cambio visual, inclúyela aquí)
## Verificaciones que se pueden omitir
(siempre: «Ninguna», o la revisión de seguridad, las pruebas en Firefox o ambas, cada una con el motivo según «Tareas menores»)
## Documentación del proyecto
(siempre: cada archivo de «Documentación del proyecto» de `proyecto.md`, y los demás que afecte la tarea, con qué cambia, dónde, qué debe contar, para quién y en qué casos; o «Nada» y por qué)
## Incluido por consecuencia directa
(siempre: lo que el plan incluye sin que la tarea lo pidiera, por ser consecuencia directa del cambio, cada punto con `ruta:línea` y el motivo; o «Nada»)
## Fuera de alcance
(siempre: lo relacionado que el plan no incluye porque sería otra tarea, como el mismo problema en código que el cambio no toca, mejoras que la tarea no pide o puntos abiertos de `.magents/deuda.md` en el código afectado, cada uno con `ruta:línea`, el id de deuda si lo tiene, por qué queda fuera y lo que costaría incluirlo; o «Nada»)
## Pendiente del usuario
(solo si lo hay: cambios en `.claude/`, con el archivo y el texto exacto)
## Borrados
(solo si los hay: ruta exacta de cada archivo o carpeta del proyecto, y por qué; el usuario los verá antes de desarrollar)
## Casos límite y riesgos
Incluye los puntos sensibles para seguridad: entradas, permisos, datos
## Supuestos
## Discrepancias con .magents/proyecto.md
(solo si las hay)
## Dudas
(solo si las hay: pregunta, por qué importa, opciones y tu recomendación)
## Comandos que declarar
(«Ninguno», o cada uno según «Comandos que declarar» de `magents-normas`)

VEREDICTO: LISTO | DUDAS | BLOQUEADO
```

Usa `DUDAS` solo si no se puede hacer un plan fiable sin la respuesta.

Este informe lo leen todas las fases: mantenlo en lo que necesitan para trabajar. Si un inventario largo o los detalles de tus experimentos no caben en pocas líneas, déjalos en `informes/triaje-anexo.md`, escrito con `Bash`, y resume aquí su conclusión y su ruta.
