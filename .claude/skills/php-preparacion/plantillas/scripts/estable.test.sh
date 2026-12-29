#!/usr/bin/env bash
# Pruebas de estable.sh (la versión estable para la red de casa) y de su instalación,
# con docker, curl, ip y el cliente de la BD simulados: sin Docker, red ni BD de verdad.
# Uso: ./estable.test.sh   (CONSERVAR=1 deja la carpeta temporal; SCRIPTS=<carpeta> prueba los scripts de otra carpeta)
# install.sh no lo deja en los proyectos.
set -uo pipefail

plantillas="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Temporales dentro del repositorio de magents, en .magents/ (no se versiona), como las demás baterías.
# Solo desde su sitio en el repositorio: copiada a otra carpeta, la ruta relativa saldría fuera.
raiz="$(cd "$plantillas/../../../../.." && pwd)"
if [ ! -f "$raiz/install.sh" ] || [ ! -f "$raiz/.claude/skills/php-preparacion/plantillas/scripts/estable.test.sh" ]; then
  echo "ERROR: ejecuta esta batería desde .claude/skills/php-preparacion/plantillas/scripts/ del repositorio de magents." >&2
  exit 1
fi
scripts="${SCRIPTS:-$plantillas}"
mkdir -p "$raiz/.magents"
tmp="$(mktemp -d "$raiz/.magents/prueba-estable-sh-XXXXXX")"
# Sin carpeta temporal no se sigue: con $tmp vacío, las rutas irían a la raíz del sistema.
if [ -z "$tmp" ] || [ ! -d "$tmp" ]; then
  echo "ERROR: no se ha podido crear la carpeta temporal." >&2
  exit 1
fi
[ -n "${CONSERVAR:-}" ] || trap 'rm -rf "$tmp"' EXIT
echo "tmp: $tmp"
export NO_COLOR=1
unset CLAUDECODE MAGENTS_CONFIRMADO
export GIT_CEILING_DIRECTORIES="$tmp"

fallos=0
casos=0
mal() { fallos=$((fallos + 1)); echo "FALLA: $1"; }
comprobar() { casos=$((casos + 1)); eval "$2" || mal "$1"; }

mkdir -p "$tmp/bin" "$tmp/cliente"
# Cada BD es un archivo, $FALSO_BD, con una línea «TABLA» por tabla.
cat > "$tmp/cliente/mariadb" <<'FIN'
#!/bin/sh
case "$*" in
  *"COUNT(*)"*) grep -c TABLA "$FALSO_BD"; exit 0 ;;
  *CONCAT*) echo 'DROP TABLE IF EXISTS `t`;'; exit 0 ;;
esac
entrada="$(cat)"
case "$entrada" in *FALLA_SQL*) echo "PARCIAL" >> "$FALSO_BD"; echo "ERROR 1064: simulado" >&2; exit 1 ;; esac
case "$entrada" in
  "SET FOREIGN_KEY_CHECKS=0;"*) : > "$FALSO_BD" ;;
  *) [ -z "$entrada" ] || printf '%s\n' "$entrada" | grep -v '^-- Dump' >> "$FALSO_BD" ;;
esac
exit 0
FIN
cat > "$tmp/cliente/mariadb-dump" <<'FIN'
#!/bin/sh
case "$*" in *--help*) exit 0 ;; esac
[ -e "$FALSO_DIR/volcado-falla" ] && exit 2
cat "$FALSO_BD"
echo "-- Dump completed"
FIN
cat > "$tmp/bin/docker" <<'FIN'
#!/bin/bash
echo "docker $*" >> "$FALSO_DIR/log"
if [ "$1" = inspect ]; then cat "$FALSO_DIR/situacion" 2>/dev/null || echo "running healthy"; exit 0; fi
if [ "$1" = info ]; then echo "${FALSO_INFO-Ubuntu 24.04 [name=apparmor]}"; exit 0; fi
[ "$1" = compose ] && [ "$2" = -f ] || exit 99
archivo="$3"
shift 3
case "$archivo" in */estable/compose.yml) cual=estable ;; *) cual=local ;; esac
case "$1" in
  ps) [ -f "$FALSO_DIR/$cual-en-marcha" ] && echo abc; exit 0 ;;
  up) [ ! -e "$FALSO_DIR/no-arranca" ] || exit 1; touch "$FALSO_DIR/$cual-en-marcha" ;;
  stop | down) rm -f "$FALSO_DIR/$cual-en-marcha" ;;
  exec)
    shift 2
    if [ "$1" = -w ]; then
      carpeta="$FALSO_PROYECTO/.magents/estable/sitio/${2#/srv/sitio/}"
      shift 2
      [ "$1" = web ] && [ ! -e "$FALSO_DIR/exec-falla" ] || exit 1
      cd "$carpeta" && PATH="$FALSO_DIR/web:$PATH" exec sh -c "$4"
    fi
    if [ "$1" = web ] && [ "$2" = curl ]; then exec "${@:2}"; fi
    [ "$1" = bd ] || exit 98
    exec env -i PATH="$FALSO_DIR/cliente:/usr/bin:/bin" FALSO_DIR="$FALSO_DIR" FALSO_BD="$FALSO_DIR/bd-$cual" \
      MARIADB_USER=pruebas MARIADB_DATABASE=pruebas MARIADB_PASSWORD=clave sh -c "$4"
    ;;
  *) exit 97 ;;
esac
FIN
mkdir -p "$tmp/web"
cat > "$tmp/web/php" <<'FIN'
#!/bin/sh
echo "$2" >> "$FALSO_DIR/revisados"
! grep -q MAL "$2"
FIN
cat > "$tmp/bin/curl" <<'FIN'
#!/bin/sh
[ -e "$FALSO_DIR/respuesta" ] && { cat "$FALSO_DIR/respuesta"; exit 0; }
# Responde según lo que sirve «actual».
d="$FALSO_PROYECTO/.magents/estable/sitio/actual"
if [ ! -f "$d/index.php" ]; then printf '404 '; elif grep -q ROTA "$d/index.php"; then printf '500 '; else printf '200 '; fi
FIN
cat > "$tmp/bin/ip" <<'FIN'
#!/bin/sh
echo "ip $*" >> "$FALSO_DIR/log"
echo "$5 dev eth0 src 192.168.50.7 uid 1000"
FIN
# Sin esperas: cada llamada a date +%Y%m%d-%H%M%S da un segundo más.
cat > "$tmp/bin/date" <<'FIN'
#!/bin/sh
n=$(($(cat "$FALSO_DIR/reloj" 2>/dev/null || echo 0) + 1))
echo "$n" > "$FALSO_DIR/reloj"
printf '20260101-%06d\n' "$n"
FIN
chmod +x "$tmp"/bin/* "$tmp"/cliente/* "$tmp"/web/*
export PATH="$tmp/bin:$PATH" FALSO_DIR="$tmp"

n=0
# Proyecto con versión estable, desde las plantillas. Uso: proyecto [bd]
proyecto() {
  n=$((n + 1))
  p="$tmp/p$n"
  e="$p/.magents/estable"
  export FALSO_PROYECTO="$p"
  rm -f "$tmp"/log "$tmp"/revisados "$tmp"/respuesta "$tmp"/no-arranca "$tmp"/exec-falla "$tmp"/volcado-falla "$tmp"/*-en-marcha "$tmp"/bd-*
  mkdir -p "$p/.magents/scripts" "$p/.magents/entorno" "$e" "$p/vendor" "$p/subidas" "$p/cfg" "$p/docs"
  cp "$scripts/estable.sh" "$scripts/confirmar.sh" "$scripts/bd-comun.sh" "$p/.magents/scripts/"
  cp "$plantillas/../estable/"* "$e/"
  sed -i 's/__PUERTO_HTTP__/8766/; s/__PUERTO_HTTPS__/8767/; s/__SUBRED__/10.1.2/; s/__PROYECTO__/prueba/; s#__RED_CASA__#192.168.50.0/24#; s/__RAIZ_WEB__//' "$e/compose.yml" "$e/estable.conf"
  if [ "${1:-}" = bd ]; then
    sed -i 's/^  # \(  *\)/  \1/; s/^  # bd:/  bd:/' "$e/compose.yml"
    printf 'services:\n  bd:\n' > "$p/.magents/entorno/compose.yml"
    echo 'TABLA local' > "$tmp/bd-local"
    : > "$tmp/bd-estable"
  fi
  echo '<?php echo 1;' > "$p/index.php"
  echo '<?php MAL' > "$p/vendor/v.php"
  echo 'clave-de-produccion' > "$p/cfg/config.ini"
  echo x > "$p/LEEME.md"; echo x > "$p/docs/guia.md"; echo x > "$p/db.sql"; echo x > "$p/.env"; echo x > "$p/magents-sonda-a.php"
  echo foto > "$p/subidas/a.jpg"
  s="$p/.magents/scripts/estable.sh"
}
ejecutar() { salida="$("$s" "$@" 2>&1)"; codigo=$?; }
en_uso() { basename "$(readlink "$e/sitio/actual")"; }
cuantas() { find "$e/sitio/versiones" -mindepth 1 -maxdepth 1 | wc -l; }
tarea() { mkdir -p "$p/.magents/tareas/$1-x/despliegue"; [ -z "${2:-}" ] || echo "$2" > "$p/.magents/tareas/$1-x/despliegue/${3:-01.sql}"; }

# --- Sin versión estable ---
proyecto
rm "$e/compose.yml"
ejecutar publicar 0001
comprobar "sin compose.yml, error" '[ $codigo -eq 1 ] && [[ "$salida" == *"no tiene versión estable"* ]]'

# --- Sin BD ---
proyecto
ejecutar
comprobar "estado sin versiones" '[ $codigo -eq 0 ] && [[ "$salida" == *"aún no se ha publicado"* ]]'
ejecutar resumen
comprobar "resumen sin versiones" '[ $codigo -eq 0 ] && [ "$salida" = "Estable: sin publicar" ]'
ejecutar volver
comprobar "volver sin versiones" '[ $codigo -eq 1 ]'
ejecutar publicar 7
comprobar "número mal" '[ $codigo -eq 1 ]'
ejecutar otra
comprobar "orden desconocida" '[ $codigo -eq 1 ] && [[ "$salida" == *uso:* ]]'
mkdir -p "$e/config/cfg"; echo prueba > "$e/config/cfg/config.ini"
printf '# escribe aquí\nsubidas/\n' > "$e/escribibles.txt"
echo '/docs/privado' > "$e/excluir.txt"; mkdir "$p/docs/privado"; echo x > "$p/docs/privado/a"
ejecutar publicar 0000
v1="$(en_uso)"; a="$e/sitio/actual"
comprobar "primera publicación" '[ $codigo -eq 0 ] && [[ "$v1" == *-0000 ]] && [ "$(cuantas)" = 1 ]'
comprobar "dirección de la red de casa y su puerto" '[[ "$salida" == *"http://192.168.50.7:8766"* ]] && grep -q "ip -4 route get 192.168.50.1" "$tmp/log"'
comprobar "no copia lo privado" '[ ! -e "$a/.magents" ] && [ ! -e "$a/.env" ] && [ ! -e "$a/db.sql" ] && [ ! -e "$a/LEEME.md" ] && [ ! -e "$a/magents-sonda-a.php" ] && [ ! -e "$a/docs/privado" ]'
comprobar "copia los .md de dentro" '[ -f "$a/docs/guia.md" ]'
comprobar "configuración sustituida" '[ "$(cat "$a/cfg/config.ini")" = prueba ] && [ "$(cat "$p/cfg/config.ini")" = clave-de-produccion ]'
comprobar "carpeta escribible enlazada, con lo que había" '[ "$(readlink "$a/subidas")" = /srv/datos/subidas ] && [ -f "$e/datos/subidas/a.jpg" ]'
comprobar "certificado propio y privado" 'openssl x509 -in "$e/tls/estable.crt" -noout -text | grep -q "IP Address:192.168.50.7" && [ "$(stat -c %a "$e/tls/estable.key" "$e/tls" | tr "\n" " ")" = "600 700 " ]'
comprobar "la puerta de enlace de Docker no puede entrar" '! grep -E "^[^#]*Require ip" "$e/estable.conf" | grep -q "10\.1\.2"'
comprobar "vendor no se revisa" '! grep -q vendor "$tmp/revisados" && grep -qx index.php "$tmp/revisados"'
huella="$(sha256sum "$e/tls/estable.key")"
echo nueva > "$e/datos/subidas/b.jpg"
rm "$tmp/revisados"; echo '<?php echo 2;' > "$p/otra.php"
ejecutar publicar 0001
v2="$(en_uso)"
comprobar "segunda publicación" '[ $codigo -eq 0 ] && [ "$(cuantas)" = 2 ] && [ -f "$a/otra.php" ]'
comprobar "solo revisa lo cambiado" '[ "$(cat "$tmp/revisados")" = otra.php ]'
comprobar "lo igual no ocupa dos veces" '[ "$a/index.php" -ef "$e/sitio/versiones/$v1/index.php" ]'
comprobar "conserva certificado y datos" '[ "$huella" = "$(sha256sum "$e/tls/estable.key")" ] && [ -f "$e/datos/subidas/b.jpg" ]'

echo '<?php MAL' > "$p/otra.php"
ejecutar publicar 0002
comprobar "PHP no válido: sigue la anterior y no queda rastro" '[ $codigo -eq 1 ] && [[ "$salida" == *otra.php* ]] && [ "$(en_uso)" = "$v2" ] && [ "$(cuantas)" = 2 ]'
echo '<?php echo 3;' > "$p/otra.php"
touch "$tmp/exec-falla"; ejecutar publicar 0002; rm "$tmp/exec-falla"
comprobar "revisión que no termina: no se publica" '[ $codigo -eq 1 ] && [ "$(en_uso)" = "$v2" ]'
touch "$tmp/no-arranca"; ejecutar publicar 0002; rm "$tmp/no-arranca"
comprobar "contenedor que no arranca: no se publica" '[ $codigo -eq 1 ] && [ "$(en_uso)" = "$v2" ] && [ "$(cuantas)" = 2 ]'
echo '<?php ROTA' > "$p/index.php"
ejecutar publicar 0002
comprobar "HTTP 500: sigue la anterior y no queda en la lista" '[ $codigo -eq 1 ] && [[ "$salida" == *"HTTP 500"* ]] && [ "$(en_uso)" = "$v2" ] && [ "$(cuantas)" = 2 ]'
echo '<?php echo 1;' > "$p/index.php"
printf '302 http://127.0.0.1:8766/acceso' > "$tmp/respuesta"; ejecutar publicar 0002
comprobar "portada que redirige al acceso: vale" '[ $codigo -eq 0 ]'
printf '302 https://www.ejemplo.invalid/' > "$tmp/respuesta"; ejecutar publicar 0003
comprobar "redirección a otra máquina: no vale" '[ $codigo -eq 1 ] && [[ "$salida" == *"redirige fuera"* ]]'
printf '302 http://127.0.0.1.ejemplo.invalid/' > "$tmp/respuesta"; ejecutar publicar 0003
comprobar "redirección a un nombre que empieza por 127.0.0.1: no vale" '[ $codigo -eq 1 ]'
printf '403 ' > "$tmp/respuesta"; ejecutar publicar 0003
comprobar "403: no vale" '[ $codigo -eq 1 ]'
rm "$tmp/respuesta"
ejecutar volver
comprobar "volver" '[ $codigo -eq 0 ] && [ "$(en_uso)" = "$v2" ]'
ejecutar volver; ejecutar volver
comprobar "volver más allá de la primera" '[ $codigo -eq 1 ] && [ "$(en_uso)" = "$v1" ]'
mkdir "$e/sitio/versiones/.cortada"
for i in 4 5 6 7 8 9; do ejecutar publicar "000$i"; done
comprobar "conserva cinco y limpia lo cortado" '[ "$(cuantas)" = 5 ] && [[ "$(en_uso)" == *-0009 ]] && [ ! -e "$e/sitio/versiones/.cortada" ]'
ejecutar estado
comprobar "estado" '[ $codigo -eq 0 ] && [[ "$salida" == *"https://192.168.50.7:8767"* ]] && [[ "$salida" == *"-0009 (en uso)"* ]]'
ejecutar resumen
comprobar "resumen en una línea" '[ $codigo -eq 0 ] && [ "$(wc -l <<<"$salida")" = 1 ] && [[ "$salida" == "Estable: en marcha (http://192.168.50.7:8766 · https://192.168.50.7:8767) · versión 0009 del 2026-01-01 "* ]]'
echo "running unhealthy" > "$tmp/situacion"; ejecutar resumen
comprobar "resumen: no responde" '[[ "$salida" == "Estable: no responde (http"* ]]'
echo "restarting unhealthy" > "$tmp/situacion"; ejecutar resumen
comprobar "resumen: no arranca" '[[ "$salida" == *"no arranca"* ]]'
echo "exited unhealthy" > "$tmp/situacion"; ejecutar resumen; rm "$tmp/situacion"
comprobar "resumen: contenedor parado" '[[ "$salida" == "Estable: parada · versión 0009"* ]]'
menu="$(cp "$scripts/menu.sh" "$p/.magents/scripts/"; echo 0 | TERM=xterm script -qec "$p/.magents/scripts/menu.sh" /dev/null 2>&1)"
comprobar "el menú enseña la estable" '[[ "$menu" == *"Entorno"* ]] && [[ "$menu" == *"Estable: en marcha (http://192.168.50.7:8766"* ]]'
# En el menú de este proyecto, estable.sh es la opción 1. Las pausas evitan que descartar_teclas se coma la entrada.
rm -f "$tmp/log"; chmod -x "$p/.magents/scripts/bd-comun.sh"
pulsar() { menu="$( (for t in "$@"; do sleep 0.6; printf '%b' "$t"; done; sleep 0.6) | TERM=xterm script -qec "$p/.magents/scripts/menu.sh" /dev/null 2>&1)"; }
antes="$(en_uso)"
# Las que no cambian nada, a la vez.
(pulsar 1 0 0; echo "$menu" > "$tmp/m1") &
(pulsar 1 1 x 0; echo "$menu" > "$tmp/m2") &
(pulsar 1 9 0 0; echo "$menu" > "$tmp/m3") &
(pulsar 1 3 'no\n' x 0; echo "$menu" > "$tmp/m4") &
(pulsar 1 4 'no\n' x 0; echo "$menu" > "$tmp/m5") &
wait
comprobar "submenú: atrás no hace nada" 'grep -q "0) Atrás" "$tmp/m1" && ! grep -q "ha terminado" "$tmp/m1"'
comprobar "submenú: estado" 'grep -q "(en uso)" "$tmp/m2" && grep -q "estable.sh ha terminado bien" "$tmp/m2"'
comprobar "submenú: opción no válida" 'grep -q "Opción no válida" "$tmp/m3"'
comprobar "submenú: parar sin confirmar no para" 'grep -q Cancelado "$tmp/m4" && ! grep -q "compose.yml down" "$tmp/log"'
comprobar "submenú: volver sin confirmar no cambia" 'grep -q Cancelado "$tmp/m5" && [ "$(en_uso)" = "$antes" ]'
pulsar 1 4 'si\n' x 0
comprobar "submenú: volver" '[ "$(en_uso)" != "$antes" ] && [[ "$menu" == *"estable.sh ha terminado bien"* ]]'
pulsar 1 2 x 0
comprobar "submenú: iniciar" 'grep -q "compose.yml up -d --build" "$tmp/log" && [[ "$menu" == *"estable.sh ha terminado bien"* ]]'
pulsar 1 3 'si\n' x 0
comprobar "submenú: parar" 'grep -q "compose.yml down" "$tmp/log"'
ejecutar publicar 0009
ejecutar parar
comprobar "parar" '[ $codigo -eq 0 ] && tail -1 "$tmp/log" | grep -q "compose.yml down$"'
ejecutar resumen
comprobar "resumen: parada" '[[ "$salida" == "Estable: parada · "* ]] && [[ "$salida" != *http* ]]'
echo ../fuera > "$e/escribibles.txt"; ejecutar publicar 0010
comprobar "ruta escribible que sale del proyecto" '[ $codigo -eq 1 ] && [ ! -e "$e/fuera" ] && [[ "$(en_uso)" == *-0009 ]]'

proyecto
echo '<?php ROTA' > "$p/index.php"
ejecutar publicar 0000
comprobar "falla la primera: no queda ningún enlace" '[ $codigo -eq 1 ] && [ ! -L "$e/sitio/actual" ] && [ "$(cuantas)" = 0 ]'
export FALSO_INFO="Ubuntu [name=rootless]"; ejecutar publicar 0000
comprobar "Docker rootless: se niega" '[ $codigo -eq 1 ] && [[ "$salida" == *rootless* ]]'
export FALSO_INFO="Docker Desktop [name=seccomp]"; ejecutar iniciar
comprobar "Docker Desktop: se niega" '[ $codigo -eq 1 ]'
unset FALSO_INFO

# --- Con BD ---
proyecto bd
comprobar "la plantilla con BD descomentada tiene el servicio" 'grep -q "^  bd:" "$e/compose.yml"'
tarea 0001 "TABLA uno"
mkdir -p "$p/.magents/bd-usuario"; echo x.sql > "$p/.magents/bd-usuario/pendiente"
ejecutar publicar 0001
comprobar "no carga la BD local si es la de pruebas" '[ $codigo -eq 1 ] && [ ! -s "$tmp/bd-estable" ] && [ ! -L "$e/sitio/actual" ]'
rm "$p/.magents/bd-usuario/pendiente"
ejecutar publicar 0001
v1="$(en_uso)"
comprobar "primera: carga la local y no repite sus .sql" '[ $codigo -eq 0 ] && [ "$(cat "$tmp/bd-estable")" = "TABLA local" ] && [ ! -e "$e/pendientes.txt" ] && grep -q "tareas/0001-x/despliegue/01.sql" "$e/aplicados.txt"'
comprobar "la BD local queda parada, como estaba" '[ ! -e "$tmp/local-en-marcha" ]'
comprobar "no deja el volcado inicial" '[ ! -e "$e/copias/inicial.sql" ]'
echo 'TABLA del-usuario' >> "$tmp/bd-estable"
tarea 0002 "TABLA dos-b" 02.sql; tarea 0002 "TABLA dos-a" 01.sql
antes="$(cat "$tmp/bd-estable")"
ejecutar publicar 0002
v2="$(en_uso)"
comprobar "aplica los .sql en orden sobre sus propios datos" '[ $codigo -eq 0 ] && [ "$(tail -2 "$tmp/bd-estable" | tr "\n" " ")" = "TABLA dos-a TABLA dos-b " ] && grep -q del-usuario "$tmp/bd-estable"'
comprobar "guarda la copia de antes, privada" 'diff <(echo "$antes") <(grep -v "^--" "$e/copias/$v2.sql") && [ "$(stat -c %a "$e/copias/$v2.sql")" = 600 ]'
ejecutar publicar 0002
comprobar "repetir una tarea no repite sus .sql" '[ $codigo -eq 0 ] && [ "$(grep -c dos-a "$tmp/bd-estable")" = 1 ]'
v2b="$(en_uso)"; antes="$(cat "$tmp/bd-estable")"
tarea 0003 "FALLA_SQL"
ejecutar publicar 0003
comprobar ".sql que falla: BD y versión como estaban, y queda pendiente" '[ $codigo -eq 1 ] && [ "$(cat "$tmp/bd-estable")" = "$antes" ] && [ "$(en_uso)" = "$v2b" ] && grep -q 0003-x "$e/pendientes.txt"'
ejecutar estado
comprobar "estado avisa de lo pendiente" '[[ "$salida" == *"sin aplicar"* ]]'
tarea 0003 "TABLA tres"; tarea 0004 "TABLA cuatro"
echo '<?php ROTA' > "$p/index.php"; ejecutar publicar 0004; echo '<?php echo 1;' > "$p/index.php"
comprobar "versión que no responde: deshace también la BD" '[ $codigo -eq 1 ] && [ "$(cat "$tmp/bd-estable")" = "$antes" ]'
touch "$tmp/volcado-falla"; ejecutar publicar 0004; rm "$tmp/volcado-falla"
comprobar "sin copia no se toca la BD" '[ $codigo -eq 1 ] && [ "$(cat "$tmp/bd-estable")" = "$antes" ]'
ejecutar publicar 0004
v4="$(en_uso)"
comprobar "la siguiente aplica también lo pendiente" '[ $codigo -eq 0 ] && [ "$(tail -2 "$tmp/bd-estable" | tr "\n" " ")" = "TABLA tres TABLA cuatro " ] && [ ! -e "$e/pendientes.txt" ]'
ejecutar volver
comprobar "volver se para si cambió la BD" '[ $codigo -eq 1 ] && [[ "$salida" == *"--con-bd"* ]] && [ "$(en_uso)" = "$v4" ]'
ejecutar volver --con-bd
comprobar "volver --con-bd" '[ $codigo -eq 0 ] && [ "$(en_uso)" = "$v2b" ] && [ "$(cat "$tmp/bd-estable")" = "$antes" ] && grep -q cuatro "$e"/copias/antes-de-volver-*.sql'
comprobar "lo deshecho vuelve a estar pendiente" '[ "$(wc -l < "$e/pendientes.txt")" = 2 ] && ! grep -q 0004-x "$e/aplicados.txt"'
ejecutar volver
comprobar "volver sin --con-bd si la BD no cambió" '[ $codigo -eq 0 ] && [ "$(en_uso)" = "$v2" ]'
tarea 0005
ejecutar publicar 0005
comprobar "tras volver, publicar los aplica otra vez" '[ $codigo -eq 0 ] && [ "$(grep -c "tres\|cuatro" "$tmp/bd-estable")" = 2 ]'
tarea 0006 "TABLA seis-a" a.sql; tarea 0006 "TABLA seis-b" b.sql
ejecutar publicar 0006 "$p/.magents/tareas/0006-x/despliegue/b.sql"
comprobar "solo los .sql indicados" '[ $codigo -eq 0 ] && grep -q seis-b "$tmp/bd-estable" && ! grep -q seis-a "$tmp/bd-estable"'
ejecutar publicar 0007 "$p/db.sql"
comprobar ".sql de fuera de las tareas: no" '[ $codigo -eq 1 ]'

# --- Instalación ---
instalar() { salida="$(bash "$raiz/install.sh" "$1" 2>&1 </dev/null)"; codigo=$?; }
q="$tmp/sin"; mkdir "$q"
instalar "$q"
comprobar "sin versión estable no se instala nada de ella" '[ $codigo -eq 0 ] && [ ! -e "$q/.magents/scripts/estable.sh" ] && [ ! -e "$q/.magents/estable" ] && [ ! -e "$q/.claude/skills/php-preparacion/plantillas/scripts/estable.test.sh" ]'
echo '# cambio propio' >> "$s"
antes="$(cd "$e" && find . -type f -exec sha256sum {} + | sort; find "$e" -type l -printf '%p %l\n' | sort)"
instalar "$p"
despues="$(cd "$e" && find . -type f -exec sha256sum {} + | sort; find "$e" -type l -printf '%p %l\n' | sort)"
comprobar "reinstalar no toca .magents/estable/" '[ $codigo -eq 0 ] && [ -n "$antes" ] && [ "$antes" = "$despues" ]'
comprobar "reinstalar actualiza estable.sh y guarda el anterior" 'cmp -s "$s" "$plantillas/estable.sh" && grep -q "cambio propio" "$p/.magents/scripts/anterior/estable.sh" && grep -q " estable.sh$" "$p/.magents/scripts/.instalados"'
instalar "$p"
comprobar "reinstalar otra vez no avisa" '[[ "$salida" != *"estable.sh tenía cambios"* ]]'
mkdir -p "$tmp/m/.claude"; echo "$tmp/m" > "$p/.magents/scripts/.ruta-magents"
salida="$("$p/.magents/scripts/copiar-revision.sh" --sin-diff 2>&1)"
comprobar "copiar-revision.sh no se lleva la versión estable" '[ -d "$tmp/m/.magents/revision" ] && [ -n "$(cd "$tmp/m" && find . -name estable.sh)" ] && [ -z "$(cd "$tmp/m" && find . -name estable -o -name estable.key)" ]'

echo
if [ "$fallos" -gt 0 ]; then echo "$fallos de $casos casos fallan."; exit 1; fi
echo "$casos casos correctos."
