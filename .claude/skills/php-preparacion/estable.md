# Versión estable

La lee `preparador` cuando `SKILL.md` lo indica. Las normas de `SKILL.md` siguen valiendo aquí.

Copia de la web para la red de casa del usuario, en `.magents/estable/`, con su propio contenedor. `/tarea` la actualiza al cerrar cada tarea con `estable.sh publicar <NNNN>`. No es producción ni el entorno de pruebas.

**Cuándo se puede ofrecer.** Hace falta todo esto; si algo falta, dilo en la propuesta y no la ofrezcas:

- El entorno es el de magents, con Apache, no uno propio del proyecto.
- Docker normal, ni rootless ni Docker Desktop (`docker info --format '{{.OperatingSystem}} {{.SecurityOptions}}'`): en esos, Apache no ve la IP de quien se conecta y no podría limitar el acceso.
- Sin BD, o con MySQL o MariaDB. SQLite vale si su archivo está en una carpeta de `escribibles.txt`.
- La web puede funcionar con otra URL base que la del entorno local: el usuario la abre por la IP del equipo.

**Valores que propones y el usuario confirma:**

- **Puertos**: dos libres y seguidos entre 8100 y 8899 (`ss -ltn`), distintos de los del entorno.
- **Subred**: `__SUBRED__.16/28`, con el mismo `__SUBRED__` del entorno, que solo usa hasta `.15`. Si el entorno no tiene subred propia, calcúlalo con el puerto, como en el punto 6 de la propuesta. Compruébala igual, con `__SUBRED__.17`.
- **Red de casa**: la de la interfaz de la ruta por defecto (`ip -4 route show default` y, con esa interfaz, `ip -4 route show dev <interfaz> proto kernel`). Tiene que ser privada (`10.`, `172.16.`-`172.31.` o `192.168.`) y no la de una VPN, Tailscale (`100.64.0.0/10`) ni Docker. Enséñasela: esa red es la única que podrá entrar.
- **Datos**: si hay BD, la estable tendrá la suya, cargada con una copia de la local, y quien esté en la red de casa verá en la web lo que contenga. Dilo en la pregunta.

**Generar.** Copia `plantillas/scripts/estable.sh` a `.magents/scripts/` sin alterarlo (y `bd-comun.sh`, si no está y hay BD) y `plantillas/estable/` a `.magents/estable/`, con cada `__VALOR__` relleno y sin lo que no aplique:

- `__IMAGEN_ENTORNO__`: la del servicio `web` del entorno (`docker compose -f .magents/entorno/compose.yml config --images`), que ya está construida.
- `__RAIZ_WEB__` en `estable.conf`: vacío si la raíz web es la del proyecto; si es una subcarpeta, con su barra delante, como `/public`.
- `compose.yml`: las mismas variables de entorno y nombres de servidor que `web` en el entorno. Con BD, el servicio `bd` con la misma versión, usuario y base que el del entorno. Cada servidor de correo de la configuración, en `extra_hosts` a `127.0.0.1`.
- `config/`: los archivos que sustituyen a los del proyecto, con su misma ruta (`config/cfw/config.ini` sustituye a `cfw/config.ini`), con los valores de prueba del entorno y sin su URL ni su puerto. El original no se copia nunca. Vale para todo lo que el entorno monta encima, también un `.htaccess` sin sus redirecciones a `https` o `www`. Si ese archivo cambia después en el proyecto, hay que actualizar aquí su copia: anótalo en `proyecto.md`.
- `excluir.txt`: rutas del proyecto que no deben llegar a la estable, una por línea y con `/` inicial, como un archivo con secretos de producción que el entorno anula con variables. Sin ninguna, no lo crees. `estable.sh` ya deja fuera `.git`, `.env*`, `*.sql`, los `.md` de la raíz, `/despliegue` y las sondas.
- `escribibles.txt`: carpetas donde escribe la web, una por línea, relativas a la raíz y sin `/` inicial. El resto va en solo lectura. Su contenido pasa a `.magents/estable/datos/`, común a todas las versiones.
- No crees `tls/`, `sitio/`, `datos/` ni el certificado: lo hace `estable.sh` en este equipo.
- `proyecto.md`: rellena su sección «Versión estable» y añade `.magents/estable/` a «Rutas que no se deben tocar».

No la arranques: la primera publicación la hace el orquestador de `/preparar`. Busca antes en los `.htaccess` de la web un `<If` con `Require`, lo único que se evalúa después del límite de red; si lo hay, no la generes y dilo.

Regenerar o reparar el entorno local no toca `.magents/estable/`. Si cambia la versión de PHP o una extensión, la estable la toma con `.magents/scripts/estable.sh iniciar`, que ejecuta el usuario.
