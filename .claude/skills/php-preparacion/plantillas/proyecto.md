# Configuración del proyecto para los agentes

Sin contraseñas de producción aquí. Este archivo no se versiona, porque `.magents/` está en `.gitignore`.

## Entorno local de pruebas

- URL base: <!-- p. ej. http://127.0.0.1:8123 -->
- Cómo arrancarlo o reiniciarlo: <!-- p. ej. .magents/scripts/iniciar.sh -->
- Cómo pararlo: <!-- p. ej. .magents/scripts/parar.sh -->
- Logs de errores PHP: <!-- p. ej. docker compose -f .magents/entorno/compose.yml logs web -->
- Base de datos de prueba: <!-- cómo crearla; nunca la de producción -->
- Cómo restablecer la BD de prueba: <!-- p. ej. .magents/scripts/reiniciar-bd.sh, que guarda antes en .magents/bd-usuario/ una copia de lo que el usuario tenga en ella -->
- Usuarios de prueba: <!-- rol y cómo obtener el acceso -->
- Aislamiento de producción: <!-- qué configuración se sustituye y cómo se ha comprobado -->

## Versión estable

<!-- Solo si el usuario la quiere; si no, borra la sección.
- Dirección: la da .magents/scripts/estable.sh estado; puertos HTTP y HTTPS
- Qué es: copia de la web en .magents/estable/sitio/, con su propio contenedor, que arranca con Docker; si tiene BD propia
- Cuándo cambia: al cerrar cada tarea, con .magents/scripts/estable.sh publicar <NNNN>. Guarda las cinco últimas versiones
- A mano: estable.sh volver, parar e iniciar
- Acceso: solo la red de casa (cuál), también desde este equipo por su IP de casa y no por 127.0.0.1, en .magents/estable/estable.conf. El certificado HTTPS es propio: cada aparato lo acepta la primera vez
- Archivos sustituidos en .magents/estable/config/, que hay que actualizar si cambian en el proyecto
- Las pruebas de las tareas se hacen siempre en el entorno local, nunca aquí -->

## Stack

- Versión de PHP en producción: <!-- condiciona la sintaxis que se puede usar; indica si es confirmada o supuesta -->
- Servidor web: <!-- Apache con .htaccess, Nginx... -->
- Base de datos:
- Framework o estructura:
- Requisitos especiales: <!-- p. ej. short_open_tag=On -->

## CFW

<!-- Solo si la web usa el framework CFW o se está migrando a él; si no, borra la sección.
- Si este proyecto es el propio CFW o una web hecha con él
- Versión de CFW: la de cfw/general/VERSION, o el commit de CFW del que parte
- Copias enteras en specific de archivos de general (las que no heredan de su base …CFW), con el motivo de cada una
- Inicio de sesión sin navegador: cómo se hace en este entorno, porque la contraseña viaja cifrada
- Web de origen, si es una migración: qué hay en .magents/origen/ y si sus datos son reales -->

## Documentación del proyecto

<!-- Archivos versionados que explican la web a quien la usa, instala o actualiza, y qué cubre cada uno. P. ej.:
- README.md: qué es y cómo funciona
- INSTALACION.md: requisitos y puesta en marcha
- Textos de la web que listan requisitos o medidas: ruta del archivo
Las tareas que cambien lo que describen deben actualizarlos. -->

## Métodos de prueba aceptados

<!-- Métodos que el usuario acepta para todas las tareas, para no volver a preguntarlos -->

## Tareas menores

- Omitir las verificaciones que proponga el triaje: <!-- sí, no o preguntar; sin valor, se pregunta en cada tarea -->

## Comprobaciones automáticas

- Tests: <!-- p. ej. vendor/bin/phpunit, o "no hay" -->
- Análisis estático / estilo: <!-- p. ej. vendor/bin/phpstan, o "no hay" -->

## Rutas que no se deben tocar

<!-- p. ej. uploads/, vendor/ -->
