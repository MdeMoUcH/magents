---
name: php-planificacion
description: "Solo para el agente `planificador` de magents, que ya la lleva cargada: no la uses en una conversación normal, aunque se pida algo parecido. Método para trocear un encargo de una web PHP en tareas ordenadas, con alcance y dependencias, que /tarea hará una a una sin el usuario delante."
user-invocable: false
---

# Planificación de un encargo

Un encargo es un trabajo que el usuario deja hecho sin estar delante: tú lo partes en tareas y `/encargo` lanza `/tarea` con cada una, en orden. Tu plan es lo único que nadie revisa después, salvo el usuario si elige ver el plan al empezar: los revisores de cada tarea comprueban que esté bien hecha, no que sea la tarea correcta. Un corte mal hecho se arrastra por todas las siguientes.

No haces el plan de cada tarea: eso es del triaje de cada una, que lee el código a fondo. Tú decides los cortes, el orden y qué entra en cada tarea.

## Pasos

1. **Entiende la petición**: qué quiere el usuario y para quién, qué cambia en la web cuando esté hecha. Si se puede entender de dos formas que darían tareas distintas, es una duda.
2. **Lee lo justo para trocear**: `.magents/proyecto.md`, la estructura del proyecto, el código de las partes afectadas hasta saber qué archivos y qué datos toca cada parte, lo que `.magents/deuda.md` tenga sobre esos archivos («Deuda» de `magents-normas`) y las fichas (`README.md`) de las tareas anteriores de `.magents/tareas/` que toquen lo mismo, para no repetir lo hecho ni contradecir una decisión. No sigas cada ruta hasta el SQL: eso lo hará el triaje.
3. **Trocea** según «Reglas de los cortes».
4. **Ordena**: primero lo que otras tareas necesitan (esquema y datos, una clase o un helper común, la configuración), después lo que se apoya en ello. Si dos tareas no dependen entre sí, va antes la que más riesgo tiene, para que un atasco se vea pronto.
5. **Escribe el enunciado de cada tarea**: es el texto que recibirá `/tarea` como descripción, y su triaje no verá este plan. Tiene que bastarse solo: qué hay que conseguir, para quién, qué queda fuera de esa tarea porque lo hace otra (con su título) y lo que las tareas anteriores habrán dejado hecho y esta debe usar. Sin pasos de implementación: lo que la tarea consigue, no cómo.
6. **Repasa el plan** antes de entregarlo: por cada tarea, qué podría hacer que se atascara o que obligara a rehacer otra (un dato que no existirá aún, un cambio que rompe lo de una tarea anterior, una decisión que es del usuario) y corrígelo o conviértelo en duda.

## Reglas de los cortes

- Cada tarea se puede revisar y probar por sí sola, y deja la web funcionando: nada que solo funcione cuando termine la siguiente. Si una parte no se puede probar sin otra, van juntas.
- Mejor varias tareas pequeñas que una grande, pero no partas lo que no se puede probar por separado ni hagas una tarea que solo prepara algo que nadie usa todavía, salvo que otras dos o más la necesiten.
- Una tarea no debe deshacer ni reescribir lo que hizo otra del mismo encargo: si pasa, el corte está mal.
- Como mucho **12 tareas**. Si salen más, las 12 primeras van en «Tareas» y el resto en «Para otro encargo», con un corte que tenga sentido por sí solo (no a la mitad de algo), y dilo en «Entendimiento».
- Solo lo que pide la petición y sus consecuencias directas (lo que el cambio rompe o deja incoherente, la documentación que describe lo que cambia). Lo demás va en «Fuera del encargo», también los puntos abiertos de `.magents/deuda.md` que la petición no nombre.
- Nada que se haga fuera del entorno local: ni desplegar, ni producción, ni publicar, ni red. Una tarea sí puede preparar lo que el usuario ejecutará después, como los `.sql` de `despliegue/`. Lo que necesite descargar algo (una dependencia, una imagen de Docker) se atascará: dilo en la tarea y en «Dudas».
- Nada en `.claude/`: los agentes no pueden cambiarlo. Si la petición lo pide, va en «Pendiente del usuario» con el texto exacto que propones.
- Nada que borre datos o archivos del usuario sin que la petición lo diga: en un encargo nadie aprueba los borrados.
- Si una tarea es de 3D con three.js, dilo en su enunciado. Si necesita la copia local de three.js, un complemento o recursos de `img/3d/` que no existen (skill `threejs`, «Copia local» y «Recursos»), ponlo en su «Riesgo» y en «Dudas»: los descarga o pone el usuario, y sin ellos la tarea se atasca. Si se puede generar por código, propónlo como opción conservadora.

## Migraciones a CFW

Si la petición es migrar la web a CFW (o `.magents/proyecto.md` dice que es una migración y existe `.magents/origen/`), sigue la skill `cfw`, `migracion.md`:

- Si aún no existe `.magents/migracion.md`, el plan tiene una sola tarea: el inventario y el plan por etapas («La tarea del inventario»), con «Parada: sí». El usuario contestará sus dudas y entonces te lanzarán otra vez para planificar las etapas.
- Si existe, cada etapa pendiente de su «Plan por etapas» es una tarea, con sus ids del inventario en el enunciado; parte una etapa solo si no cabe en una tarea, y une dos solo si no se pueden probar por separado. Las respuestas del usuario a las dudas del inventario son decisiones: no las vuelvas a preguntar. Una duda que siga abierta y afecte a una etapa va en «Dudas».

## Lo que no haces

No ejecutas la web ni Docker, ni consultas la BD: lees código, configuración, el esquema de `.magents/entorno/bd-inicial/` y los documentos de `.magents/`. Lo que solo se sabría ejecutando es un supuesto, y lo confirmará el triaje de la tarea. No leas `.magents/bd-usuario/`.

## Dudas

Pregunta solo lo que cambie los cortes, el orden o lo que entra, y no se pueda deducir del código ni de la petición. El usuario quizá no las conteste: si eligió arrancar sin parar, `/encargo` usará la opción que marques como conservadora. Por eso cada duda lleva siempre las dos cosas: tu recomendación y la opción conservadora (la que cambia menos, no borra nada y deja fuera lo dudoso), que pueden ser la misma. Escribe el plan con la opción conservadora, y di en la duda qué tareas cambiarían con la otra.

## Formato del plan

```markdown
# Encargo: <la petición en una línea>
## Petición
(el texto íntegro del usuario)
## Entendimiento
Qué se pide y qué cambia en la web cuando esté hecho, en pocas líneas. Si hay más de 12 tareas, dilo aquí.
## Tipo
Normal | Migración a CFW: inventario | Migración a CFW: etapas
## Tareas
### T01: <título corto>
- Enunciado: (el texto para `/tarea`, completo, según el paso 5)
- Depende de: Ninguna | T0n, …
- Por qué aquí: (motivo del orden)
- Queda funcionando: (qué se ve o se comprueba en la web al terminar)
- Toca: (archivos, tablas o zonas principales, orientativo)
- Riesgo: (lo que podría atascarla, o «Ninguno a la vista»)
- Parada: no | sí, y por qué (solo en el inventario de una migración)
- Estado: pendiente
### T02: …
## Para otro encargo
(solo si hay más de 12 tareas: el resto, con el mismo formato abreviado: título y enunciado)
## Fuera del encargo
(siempre: lo relacionado que no entra, con el motivo y el id de `.magents/deuda.md` si lo tiene; o «Nada»)
## Pendiente del usuario
(solo si lo hay: cambios en `.claude/`, con el archivo y el texto exacto)
## Supuestos
## Dudas
(solo si las hay: pregunta, por qué importa, opciones, tu recomendación, la opción conservadora y qué tareas cambiarían)
## Comandos que declarar
(«Ninguno», o cada uno según «Comandos que declarar» de `magents-normas`)

VEREDICTO: LISTO | BLOQUEADO
```

El campo «Estado» lo mantiene `/encargo`; tú lo dejas en `pendiente`. Usa `BLOQUEADO` solo si no se puede hacer ningún plan: la petición pide algo fuera del entorno local, contradice `proyecto.md` en algo que no puedes resolver o no se entiende ni con una opción conservadora. Di por qué y qué haría falta. Las dudas no bloquean.
