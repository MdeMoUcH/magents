#!/usr/bin/env bash
# Pruebas de los scripts de la BD (guardar-bd.sh, reiniciar-bd.sh, restaurar-bd.sh y probar-migracion.sh)
# con docker y el cliente de la BD simulados: sin Docker ni BD de verdad.
# Uso: ./bd.test.sh   (CONSERVAR=1 deja la carpeta temporal; SCRIPTS=<carpeta> prueba los scripts de otra carpeta)
# install.sh no lo deja en los proyectos.
set -uo pipefail

plantillas="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Temporales dentro del repositorio de magents, en .magents/ (no se versiona), como la batería del hook.
# Solo desde su sitio en el repositorio: copiada a otra carpeta, la ruta relativa saldría fuera.
raiz="$(cd "$plantillas/../../../../.." && pwd)"
if [ ! -f "$raiz/install.sh" ] || [ ! -f "$raiz/.claude/skills/php-preparacion/plantillas/scripts/bd.test.sh" ]; then
  echo "ERROR: ejecuta esta batería desde .claude/skills/php-preparacion/plantillas/scripts/ del repositorio de magents." >&2
  exit 1
fi
mkdir -p "$raiz/.magents"
tmp="$(mktemp -d "$raiz/.magents/prueba-bd-XXXXXX")"
# Sin carpeta temporal no se sigue: con $tmp vacío, las rutas irían a la raíz del sistema.
if [ -z "$tmp" ] || [ ! -d "$tmp" ]; then
  echo "ERROR: no se ha podido crear la carpeta temporal." >&2
  exit 1
fi
[ -n "${CONSERVAR:-}" ] || trap 'rm -rf "$tmp"' EXIT
echo "tmp: $tmp"
export NO_COLOR=1
unset CLAUDECODE MAGENTS_CONFIRMADO

fallos=0
casos=0
mal() { fallos=$((fallos + 1)); echo "FALLA: $1"; }
comprobar() { casos=$((casos + 1)); eval "$2" || mal "$1"; }

# La BD simulada es el archivo $FALSO_DIR/bd-contenido: el volcado lo imprime, una carga lo sustituye y un .sql se le añade.
# Cliente simulado (mariadb y mariadb-dump). Anota en $FALSO_LOG lo que recibe; falla si la entrada tiene «FALLA_SQL».
mkdir -p "$tmp/cliente" "$tmp/bin"
cat > "$tmp/cliente/mariadb" <<'FIN'
#!/bin/sh
for a in "$@"; do
  if [ "$a" = "-e" ]; then
    # Consulta de las tablas que hay que borrar.
    printf 'DROP TABLE IF EXISTS `t_antigua`;\n'
    exit 0
  fi
done
entrada="$(cat)"
printf '== mariadb %s\n%s\n' "$*" "$entrada" >> "$FALSO_LOG"
case "$entrada" in *FALLA_SQL*) echo "ERROR 1064 (42000): simulado" >&2; exit 1 ;; esac
case "$entrada" in
  "SET FOREIGN_KEY_CHECKS=0;"*) : > "$FALSO_DIR/bd-contenido" ;;
  *) printf '%s\n' "$entrada" >> "$FALSO_DIR/bd-contenido" ;;
esac
exit 0
FIN
cat > "$tmp/cliente/mariadb-dump" <<'FIN'
#!/bin/sh
case "$*" in *--help*) echo "  --no-tablespaces"; exit 0 ;; esac
printf '== volcado %s\n' "$*" >> "$FALSO_LOG"
[ "${FALSO_VOLCADO:-bien}" = "falla" ] && { echo "error simulado" >&2; exit 2; }
cat "$FALSO_DIR/bd-contenido"
[ "${FALSO_VOLCADO:-bien}" = "cortado" ] && exit 0
echo "-- Dump completed on 2026-12-21"
FIN
# docker simulado: solo «compose [-f <archivo>] …» con config, ps, up, down y exec -T bd sh -c.
cat > "$tmp/bin/docker" <<'FIN'
#!/bin/bash
[ "$1" = "compose" ] || { echo "docker simulado: orden no prevista: $*" >&2; exit 99; }
shift
[ "$1" = "-f" ] && shift 2
printf '== docker %s\n' "$*" >> "$FALSO_LOG"
case "$1" in
  config) printf '%b' "${FALSO_SERVICIOS:-web\nbd\n}" ;;
  ps) [ -f "$FALSO_DIR/bd-en-marcha" ] && echo abc123; exit 0 ;;
  up) [ "${FALSO_ARRANCA:-si}" = "si" ] || exit 1; touch "$FALSO_DIR/bd-en-marcha" ;;
  down)
    rm -f "$FALSO_DIR/bd-en-marcha"
    [[ " $* " == *" -v "* ]] && : > "$FALSO_DIR/bd-contenido"
    exit 0
    ;;
  exec)
    [ "$2" = "-T" ] && [ "$3" = "bd" ] && [ "$4" = "sh" ] && [ "$5" = "-c" ] || exit 98
    ruta="/usr/bin:/bin"
    [ "${FALSO_MOTOR:-mariadb}" = "mariadb" ] && ruta="$FALSO_DIR/cliente:$ruta"
    exec env -i PATH="$ruta" FALSO_LOG="$FALSO_LOG" FALSO_DIR="$FALSO_DIR" FALSO_VOLCADO="${FALSO_VOLCADO:-bien}" \
      MARIADB_USER=pruebas MARIADB_DATABASE=pruebas MARIADB_PASSWORD=clave sh -c "$6"
    ;;
  *) exit 97 ;;
esac
FIN
chmod +x "$tmp/cliente/mariadb" "$tmp/cliente/mariadb-dump" "$tmp/bin/docker"
export PATH="$tmp/bin:$PATH" FALSO_DIR="$tmp"

usuario='INSERT INTO t_base VALUES (1); -- datos del usuario'
prueba='INSERT INTO t_base VALUES (2); -- datos de prueba'

# Un proyecto nuevo para cada caso, con los scripts instalados como en .magents/scripts/.
# iniciar.sh es un sustituto: carga los datos de prueba de bd-inicial/ y deja bd en marcha.
proyecto() {
  p="$tmp/p$casos"
  rm -rf "$p"
  mkdir -p "$p/.magents/scripts" "$p/.magents/entorno" "$p/.magents/tareas/0003-e1-esquema/despliegue"
  for s in probar-migracion.sh guardar-bd.sh restaurar-bd.sh reiniciar-bd.sh confirmar.sh bd-comun.sh; do
    cp "${SCRIPTS:-$plantillas}/$s" "$p/.magents/scripts/"
  done
  printf '#!/bin/sh\necho "== iniciar" >> "$FALSO_LOG"\nprintf "CREATE TABLE t_base (id int);\\n%s\\n" "%s" > "$FALSO_DIR/bd-contenido"\ntouch "$FALSO_DIR/bd-en-marcha"\n' "$prueba" > "$p/.magents/scripts/iniciar.sh"
  chmod +x "$p/.magents/scripts/iniciar.sh"
  printf 'services:\n  web:\n    image: x\n  bd:\n    image: mariadb:11.4\n' > "$p/.magents/entorno/compose.yml"
  tarea="$p/.magents/tareas/0003-e1-esquema"
  base="$tarea/tmp/bd-base.sql"
  copias="$p/.magents/bd-usuario"
  export FALSO_LOG="$p/log"
  : > "$FALSO_LOG"
  rm -f "$tmp/bd-en-marcha"
  printf 'CREATE TABLE t_base (id int);\n%s\n' "$usuario" > "$tmp/bd-contenido"
  unset FALSO_SERVICIOS FALSO_ARRANCA FALSO_MOTOR FALSO_VOLCADO
}
con_base() { mkdir -p "$tarea/tmp"; printf 'CREATE TABLE t_base (id int);\n-- Dump completed\n' > "$base"; }
# Uso: correr <script> [argumentos]. Sin terminal, como un agente o una tubería.
correr() { local s="$1"; shift; (cd "$p" && ".magents/scripts/$s" "$@" < /dev/null > "$p/salida" 2>&1); codigo=$?; }
migracion() { correr probar-migracion.sh "$@"; }
# Uso: en_terminal <respuesta> <script> [argumentos]. Con terminal: el script pregunta.
en_terminal() { local r="$1"; shift; (cd "$p" && printf '%s\n' "$r" | script -qec ".magents/scripts/$*" /dev/null > "$p/salida" 2>&1); codigo=$?; }
salida() { cat "$p/salida"; }
bd() { cat "$tmp/bd-contenido"; }
tiene_usuario() { bd | grep -q "datos del usuario"; }
tiene_prueba() { bd | grep -q "datos de prueba"; }
num_copias() { find "$copias" -maxdepth 1 -name '*.sql' 2>/dev/null | wc -l; }
una_copia() { find "$copias" -maxdepth 1 -name '*.sql' | head -1; }
# Uso: copia_fija <nombre> <contenido>. Una copia ya guardada, con nombre fijo.
copia_fija() { (umask 077 && mkdir -p "$copias" && printf '%s\n-- Dump completed\n' "$2" > "$copias/$1"); }
marcar_pendiente() { printf '%s\n' "$1" > "$copias/pendiente"; }

# guardar-bd.sh
proyecto; correr guardar-bd.sh 'mal/nombre'
comprobar "guardar: etiqueta con barra sale con 1" '[ "$codigo" = 1 ] && [ "$(num_copias)" = 0 ]'
proyecto; export FALSO_SERVICIOS='web\n'; correr guardar-bd.sh
comprobar "guardar: sin servicio bd sale con 1" '[ "$codigo" = 1 ] && salida | grep -q "no tiene servicio bd"'
proyecto; correr guardar-bd.sh
comprobar "guardar: sale con 0 y lo dice" '[ "$codigo" = 0 ] && salida | grep -q "Copia guardada: .magents/bd-usuario/"'
comprobar "guardar: la copia tiene los datos del usuario y está completa" 'grep -q "datos del usuario" "$(una_copia)" && grep -q "Dump completed" "$(una_copia)"'
comprobar "guardar: permisos solo del usuario" '[ "$(stat -c %a "$(una_copia)")" = 600 ] && [ "$(stat -c %a "$copias")" = 700 ]'
comprobar "guardar: no cambia la BD" 'tiene_usuario && ! grep -q "^== mariadb" "$FALSO_LOG" && ! grep -q "^== docker down" "$FALSO_LOG"'
comprobar "guardar: no deja el .parcial ni marca pendiente" '[ -z "$(find "$copias" -name "*.parcial")" ] && [ ! -e "$copias/pendiente" ]'
proyecto; correr guardar-bd.sh antes-de-e1
comprobar "guardar: el nombre lleva la etiqueta" '[ "$codigo" = 0 ] && ls "$copias" | grep -qE "^[0-9]{8}-[0-9]{6}-antes-de-e1\.sql$"'
proyecto; copia_fija 20260101-000000.sql "$usuario"; marcar_pendiente 20260101-000000.sql; correr guardar-bd.sh
comprobar "guardar: con una copia pendiente sale con 4 sin guardar" '[ "$codigo" = 4 ] && [ "$(num_copias)" = 1 ] && salida | grep -q "20260101-000000.sql"'
proyecto; export FALSO_ARRANCA=no; correr guardar-bd.sh
comprobar "guardar: bd que no arranca sale con 1" '[ "$codigo" = 1 ] && [ "$(num_copias)" = 0 ]'
proyecto; export FALSO_MOTOR=otro; correr guardar-bd.sh
comprobar "guardar: otro motor sale con 1" '[ "$codigo" = 1 ] && salida | grep -q "no es MySQL ni MariaDB" && [ "$(num_copias)" = 0 ]'
proyecto; export FALSO_VOLCADO=falla; correr guardar-bd.sh
comprobar "guardar: volcado que falla no deja nada" '[ "$codigo" = 1 ] && [ -z "$(ls -A "$copias" 2>/dev/null)" ]'
proyecto; export FALSO_VOLCADO=cortado; correr guardar-bd.sh
comprobar "guardar: volcado cortado no deja nada" '[ "$codigo" = 1 ] && [ -z "$(ls -A "$copias" 2>/dev/null)" ]'
proyecto; for n in 1 2 3 4 5 6; do copia_fija "2026010$n-000000.sql" "vieja $n"; done; correr guardar-bd.sh
comprobar "guardar: conserva solo las 5 más recientes" '[ "$(num_copias)" = 5 ] && [ ! -e "$copias/20260101-000000.sql" ] && [ ! -e "$copias/20260102-000000.sql" ] && [ -e "$copias/20260106-000000.sql" ]'

# reiniciar-bd.sh
proyecto; export FALSO_SERVICIOS='web\n'; correr reiniciar-bd.sh
comprobar "reiniciar: sin servicio bd sale con 1 sin tocar nada" '[ "$codigo" = 1 ] && tiene_usuario && ! grep -q "^== docker down" "$FALSO_LOG"'
proyecto; correr reiniciar-bd.sh
comprobar "reiniciar: sale con 0 y deja la BD de prueba" '[ "$codigo" = 0 ] && tiene_prueba && ! tiene_usuario'
comprobar "reiniciar: guarda antes los datos del usuario" '[ "$(num_copias)" = 1 ] && grep -q "datos del usuario" "$(una_copia)"'
comprobar "reiniciar: marca la copia como pendiente" '[ "$(cat "$copias/pendiente")" = "$(basename "$(una_copia)")" ] && [ "$(stat -c %a "$copias/pendiente")" = 600 ]'
comprobar "reiniciar: guarda antes de borrar el volumen" '[ "$(grep -n -m1 "^== volcado" "$FALSO_LOG" | cut -d: -f1)" -lt "$(grep -n -m1 "^== docker down -v" "$FALSO_LOG" | cut -d: -f1)" ]'
comprobar "reiniciar: borra el volumen y arranca el entorno" 'grep -q "^== docker down -v --remove-orphans" "$FALSO_LOG" && grep -q "^== iniciar" "$FALSO_LOG"'
pendiente_antes="$(cat "$copias/pendiente")"
echo "INSERT cambio de una prueba;" >> "$tmp/bd-contenido"; sleep 1; correr reiniciar-bd.sh
comprobar "reiniciar otra vez: no guarda la BD de prueba encima" '[ "$codigo" = 0 ] && [ "$(num_copias)" = 1 ] && [ "$(cat "$copias/pendiente")" = "$pendiente_antes" ]'
comprobar "reiniciar otra vez: deja la BD de prueba limpia" 'tiene_prueba && ! bd | grep -q "cambio de una prueba"'
proyecto; correr reiniciar-bd.sh --sin-copia
comprobar "reiniciar --sin-copia: ni copia ni pendiente" '[ "$codigo" = 0 ] && [ "$(num_copias)" = 0 ] && [ ! -e "$copias/pendiente" ] && tiene_prueba'
proyecto; export FALSO_VOLCADO=falla; correr reiniciar-bd.sh
comprobar "reiniciar: si no puede guardar, no borra nada" '[ "$codigo" = 1 ] && tiene_usuario && ! grep -q "^== docker down" "$FALSO_LOG" && [ ! -e "$copias/pendiente" ]'
proyecto; export FALSO_ARRANCA=no; correr reiniciar-bd.sh
comprobar "reiniciar: si bd no arranca, no borra nada" '[ "$codigo" = 1 ] && tiene_usuario && ! grep -q "^== docker down" "$FALSO_LOG"'
proyecto; export FALSO_MOTOR=otro; correr reiniciar-bd.sh
comprobar "reiniciar: otro motor avisa y reinicia sin copia" '[ "$codigo" = 0 ] && salida | grep -q "AVISO" && [ "$(num_copias)" = 0 ] && [ ! -e "$copias/pendiente" ]'

# restaurar-bd.sh
proyecto; correr restaurar-bd.sh --estado
comprobar "restaurar --estado sin copias" '[ "$codigo" = 0 ] && salida | grep -q "Sin copia pendiente" && salida | grep -q "No hay copias"'
proyecto; copia_fija 20260101-000000.sql "$usuario"; copia_fija 20260102-000000.sql "$usuario"; marcar_pendiente 20260101-000000.sql; correr restaurar-bd.sh --estado
comprobar "restaurar --estado con pendiente, sin tocar la BD" '[ "$codigo" = 0 ] && salida | grep -q "Pendiente: .*20260101-000000.sql" && salida | grep -A1 "más reciente" | grep -q 20260102 && ! grep -q "^== mariadb" "$FALSO_LOG"'
correr restaurar-bd.sh --descartar
comprobar "restaurar --descartar quita la marca y conserva la copia" '[ "$codigo" = 0 ] && [ ! -e "$copias/pendiente" ] && [ -e "$copias/20260101-000000.sql" ] && ! grep -q "^== mariadb" "$FALSO_LOG"'
proyecto; correr restaurar-bd.sh --descartar
comprobar "restaurar --descartar sin pendiente" '[ "$codigo" = 0 ] && salida | grep -q "No había"'
proyecto; correr restaurar-bd.sh
comprobar "restaurar: sin pendiente ni --copia sale con 1" '[ "$codigo" = 1 ] && salida | grep -q "no hay ninguna copia pendiente" && tiene_usuario'
proyecto; correr restaurar-bd.sh --copia
comprobar "restaurar: --copia sin archivo sale con 1" '[ "$codigo" = 1 ] && tiene_usuario'
proyecto; correr restaurar-bd.sh --rapido
comprobar "restaurar: opción desconocida sale con 1" '[ "$codigo" = 1 ] && salida | grep -q "opción desconocida"'
proyecto; correr restaurar-bd.sh --copia 20990101-000000.sql
comprobar "restaurar: copia que no existe sale con 1" '[ "$codigo" = 1 ] && salida | grep -q "no existe la copia"'
proyecto; mkdir -p "$p/.magents/otra"; printf '%s\n' "$prueba" > "$p/.magents/otra/x.sql"; correr restaurar-bd.sh --copia ../otra/x.sql
comprobar "restaurar: --copia solo busca en bd-usuario/" '[ "$codigo" = 1 ] && salida | grep -q "no existe la copia .magents/bd-usuario/x.sql" && tiene_usuario'
proyecto; copia_fija 20260101-000000.sql "$usuario"; marcar_pendiente 20260101-000000.sql; correr restaurar-bd.sh no-existe.sql
comprobar "restaurar: migración que no existe sale con 1 sin tocar la BD" '[ "$codigo" = 1 ] && [ -e "$copias/pendiente" ] && ! grep -q "^== mariadb" "$FALSO_LOG"'

# Ciclo completo: reiniciar, probar y restaurar devuelve los datos del usuario.
proyecto; correr reiniciar-bd.sh; echo "INSERT cambio de una prueba;" >> "$tmp/bd-contenido"; correr restaurar-bd.sh
comprobar "ciclo: restaurar sale con 0 y devuelve los datos del usuario" '[ "$codigo" = 0 ] && tiene_usuario && ! tiene_prueba && ! bd | grep -q "cambio de una prueba"'
comprobar "ciclo: quita la marca de pendiente y no guarda otra copia" '[ ! -e "$copias/pendiente" ] && [ "$(num_copias)" = 1 ] && ! ls "$copias" | grep -q antes-de-restaurar'
comprobar "ciclo: la copia se conserva" 'grep -q "datos del usuario" "$(una_copia)"'

proyecto; copia_fija 20260101-000000.sql "INSERT vieja;"; correr restaurar-bd.sh --copia 20260101-000000.sql
comprobar "restaurar --copia sin pendiente: guarda antes la BD actual" '[ "$codigo" = 0 ] && ls "$copias" | grep -q "antes-de-restaurar" && grep -q "datos del usuario" "$copias"/*antes-de-restaurar.sql'
comprobar "restaurar --copia sin pendiente: carga la copia indicada" 'bd | grep -q "INSERT vieja" && ! tiene_usuario'
proyecto; copia_fija 20260101-000000.sql "INSERT vieja;"; export FALSO_VOLCADO=falla; correr restaurar-bd.sh --copia 20260101-000000.sql
comprobar "restaurar --copia: si no puede guardar la actual, no carga nada" '[ "$codigo" = 1 ] && tiene_usuario && ! grep -q "^== mariadb" "$FALSO_LOG"'
proyecto; copia_fija 20260101-000000.sql "FALLA_SQL;"; marcar_pendiente 20260101-000000.sql; correr restaurar-bd.sh
comprobar "restaurar: copia que no carga sale con 2 y sigue pendiente" '[ "$codigo" = 2 ] && [ -e "$copias/pendiente" ] && [ -e "$copias/20260101-000000.sql" ]'
proyecto; copia_fija 20260101-000000.sql "$usuario"; marcar_pendiente 20260101-000000.sql
printf "SELECT 'uno';\n" > "$p/01.sql"; printf 'FALLA_SQL;\n' > "$p/02.sql"; printf "SELECT 'tres';\n" > "$p/03.sql"
correr restaurar-bd.sh "$p/01.sql" "$p/02.sql" "$p/03.sql"
comprobar "restaurar con migraciones: la que falla sale con 3" '[ "$codigo" = 3 ] && salida | grep -q "ha fallado .*02.sql"'
comprobar "restaurar con migraciones: datos restaurados y pendiente quitado" 'tiene_usuario && [ ! -e "$copias/pendiente" ]'
comprobar "restaurar con migraciones: aplica en orden y para en el fallo" 'grep -q uno "$FALSO_LOG" && ! grep -q tres "$FALSO_LOG"'
proyecto; copia_fija 20260101-000000.sql "$usuario"; marcar_pendiente 20260101-000000.sql
printf "SELECT 'dos';\n" > "$p/b.sql"; printf "SELECT 'uno';\n" > "$p/a.sql"; correr restaurar-bd.sh "$p/b.sql" "$p/a.sql"
comprobar "restaurar con migraciones: en el orden dado, después de la copia" '[ "$codigo" = 0 ] && [ "$(bd | grep -o "datos del usuario\|dos\|uno" | tr "\n" " ")" = "datos del usuario dos uno " ]'
proyecto; copia_fija 20260101-000000.sql "$usuario"; marcar_pendiente 20260101-000000.sql; export FALSO_ARRANCA=no; correr restaurar-bd.sh
comprobar "restaurar: bd que no arranca sale con 1 y sigue pendiente" '[ "$codigo" = 1 ] && [ -e "$copias/pendiente" ]'

# Confirmación: con terminal preguntan reiniciar y restaurar; guardar, que no cambia la BD, no.
if command -v script >/dev/null 2>&1; then
  proyecto; en_terminal no reiniciar-bd.sh
  comprobar "terminal: reiniciar sin «si» cancela sin tocar nada" 'salida | grep -q "Cancelado" && tiene_usuario && [ "$(num_copias)" = 0 ] && ! grep -q "^== docker" "$FALSO_LOG"'
  proyecto; en_terminal si reiniciar-bd.sh
  comprobar "terminal: reiniciar con «si» reinicia" 'tiene_prueba && [ "$(num_copias)" = 1 ]'
  en_terminal no restaurar-bd.sh
  comprobar "terminal: restaurar sin «si» cancela" 'salida | grep -q "Cancelado" && tiene_prueba && [ -e "$copias/pendiente" ]'
  en_terminal si restaurar-bd.sh
  comprobar "terminal: restaurar con «si» restaura" 'tiene_usuario && [ ! -e "$copias/pendiente" ]'
  proyecto; en_terminal no guardar-bd.sh
  comprobar "terminal: guardar no pregunta" '! salida | grep -q "Escribe si" && [ "$(num_copias)" = 1 ]'
fi

# probar-migracion.sh
# Argumentos.
proyecto; migracion
comprobar "sin número sale con 1" '[ "$codigo" = 1 ] && salida | grep -q "cuatro cifras"'
proyecto; migracion 3
comprobar "número de una cifra sale con 1" '[ "$codigo" = 1 ]'
proyecto; migracion --guardar 00a3
comprobar "--guardar con número mal sale con 1" '[ "$codigo" = 1 ] && [ ! -e "$base" ]'
proyecto; migracion 0004
comprobar "tarea que no existe sale con 1" '[ "$codigo" = 1 ] && salida | grep -q "única carpeta"'
proyecto; mkdir -p "$p/.magents/tareas/0003-otra"; migracion 0003
comprobar "dos carpetas con el mismo número salen con 1" '[ "$codigo" = 1 ] && salida | grep -q "única carpeta"'
proyecto; export FALSO_SERVICIOS='web\n'; migracion --guardar 0003
comprobar "sin servicio bd sale con 1" '[ "$codigo" = 1 ] && salida | grep -q "no tiene servicio bd" && [ ! -e "$base" ]'

# --guardar.
proyecto; migracion --guardar 0003
comprobar "--guardar sale con 0" '[ "$codigo" = 0 ]'
comprobar "--guardar deja el volcado completo" 'grep -q "Dump completed" "$base" && grep -q t_base "$base"'
comprobar "--guardar no deja el .parcial" '[ ! -e "$base.parcial" ]'
comprobar "--guardar con permisos solo del usuario" '[ "$(stat -c %a "$base")" = 600 ] && [ "$(stat -c %a "$tarea/tmp")" = 700 ]'
comprobar "--guardar arranca bd si está parada" 'grep -q "^== docker up -d --wait" "$FALSO_LOG"'
comprobar "--guardar vuelca con --no-tablespaces y utf8mb4" 'grep -q "^== volcado .*--no-tablespaces" "$FALSO_LOG" && grep -q "utf8mb4" "$FALSO_LOG"'
comprobar "--guardar no carga nada en la BD" '! grep -q "^== mariadb" "$FALSO_LOG"'
antes="$(wc -l < "$FALSO_LOG")"
migracion --guardar 0003
comprobar "--guardar por segunda vez sale con 4" '[ "$codigo" = 4 ] && salida | grep -q "solo se guarda una vez"'
comprobar "--guardar por segunda vez no toca la base" 'grep -q t_base "$base" && ! tail -n +"$((antes + 1))" "$FALSO_LOG" | grep -q "^== volcado"'
proyecto; touch "$tmp/bd-en-marcha"; migracion --guardar 0003
comprobar "--guardar con bd en marcha no la arranca" '[ "$codigo" = 0 ] && ! grep -q "^== docker up" "$FALSO_LOG"'
proyecto; export FALSO_VOLCADO=falla; migracion --guardar 0003
comprobar "volcado que falla sale con 1 sin dejar nada" '[ "$codigo" = 1 ] && [ ! -e "$base" ] && [ ! -e "$base.parcial" ]'
proyecto; export FALSO_VOLCADO=cortado; migracion --guardar 0003
comprobar "volcado sin «Dump completed» sale con 1 sin dejar nada" '[ "$codigo" = 1 ] && [ ! -e "$base" ] && [ ! -e "$base.parcial" ]'
proyecto; export FALSO_ARRANCA=no; migracion --guardar 0003
comprobar "bd que no arranca: --guardar sale con 1" '[ "$codigo" = 1 ] && salida | grep -q "no arranca" && [ ! -e "$base" ]'
proyecto; export FALSO_MOTOR=otro; migracion --guardar 0003
comprobar "bd que no es MySQL ni MariaDB: --guardar sale con 1" '[ "$codigo" = 1 ] && [ ! -e "$base" ]'

# Probar la migración.
proyecto; migracion 0003
comprobar "sin BD base sale con 1" '[ "$codigo" = 1 ] && salida | grep -q "no existe la BD base"'
proyecto; mkdir -p "$tarea/tmp"; : > "$base"; migracion 0003
comprobar "BD base vacía cuenta como que no existe" '[ "$codigo" = 1 ] && salida | grep -q "no existe la BD base"'
proyecto; con_base; migracion 0003
comprobar "sin .sql en despliegue/ sale con 1" '[ "$codigo" = 1 ] && salida | grep -q "ningún .sql"'
comprobar "sin .sql no toca la BD" '! grep -q "^== mariadb" "$FALSO_LOG"'
proyecto; con_base
echo "SELECT 'veinte';" > "$tarea/despliegue/20-cuentas.sql"
echo "SELECT 'diez';" > "$tarea/despliegue/10-esquema.sql"
echo "SELECT 'quince';" > "$tarea/despliegue/15-datos.sql"
echo "<?php // no es SQL" > "$tarea/despliegue/05-script.php"
mkdir -p "$tarea/despliegue/sub"; echo "SELECT 'sub';" > "$tarea/despliegue/sub/01-dentro.sql"
migracion 0003
comprobar "migración correcta sale con 0" '[ "$codigo" = 0 ] && salida | grep -q "Migración aplicada"'
comprobar "carga la base antes que las migraciones" '[ "$(grep -n -m1 "t_base" "$FALSO_LOG" | cut -d: -f1)" -lt "$(grep -n -m1 "diez" "$FALSO_LOG" | cut -d: -f1)" ]'
comprobar "borra antes las tablas que hubiera" 'grep -q "DROP TABLE IF EXISTS \`t_antigua\`" "$FALSO_LOG" && grep -q "FOREIGN_KEY_CHECKS=0" "$FALSO_LOG"'
comprobar "aplica los .sql en orden de nombre" '[ "$(grep -o "diez\|quince\|veinte" "$FALSO_LOG" | tr "\n" " ")" = "diez quince veinte " ]'
comprobar "no aplica lo que no es .sql" '! grep -q "no es SQL" "$FALSO_LOG"'
comprobar "no entra en subcarpetas de despliegue/" '! grep -q "sub" "$FALSO_LOG"'
comprobar "aplica con utf8mb4" '[ "$(grep -c "^== mariadb .*utf8mb4" "$FALSO_LOG")" = 4 ]'
comprobar "no borra la BD base" '[ -s "$base" ]'
comprobar "dice cada archivo aplicado" '[ "$(salida | grep -c "^Aplicado: despliegue/")" = 3 ]'

proyecto; con_base
echo "SELECT 'diez';" > "$tarea/despliegue/10-esquema.sql"
echo "SELECT 'veinte';" > "$tarea/despliegue/20-cuentas.sql"
mkdir -p "$tarea/tmp"; echo "SELECT 'copias';" > "$tarea/tmp/00-copias.sql"
migracion 0003 .magents/tareas/0003-e1-esquema/tmp/00-copias.sql .magents/tareas/0003-e1-esquema/despliegue/20-cuentas.sql
comprobar "con argumentos aplica solo esos y en ese orden" '[ "$codigo" = 0 ] && [ "$(grep -o "copias\|diez\|veinte" "$FALSO_LOG" | tr "\n" " ")" = "copias veinte " ]'
proyecto; con_base; echo "SELECT 1;" > "$tarea/despliegue/10-esquema.sql"
migracion 0003 .magents/tareas/0003-e1-esquema/despliegue/10-esquema.sql no-existe.sql
comprobar "argumento que no existe sale con 1 sin tocar la BD" '[ "$codigo" = 1 ] && salida | grep -q "no existe no-existe.sql" && ! grep -q "^== mariadb" "$FALSO_LOG"'

proyecto; con_base
echo "SELECT 'diez';" > "$tarea/despliegue/10-esquema.sql"
echo "FALLA_SQL;" > "$tarea/despliegue/15-datos.sql"
echo "SELECT 'veinte';" > "$tarea/despliegue/20-cuentas.sql"
migracion 0003
comprobar "migración que falla sale con 3" '[ "$codigo" = 3 ] && salida | grep -q "ha fallado despliegue/15-datos.sql"'
comprobar "tras el fallo no aplica las siguientes" 'grep -q diez "$FALSO_LOG" && ! grep -q veinte "$FALSO_LOG"'
comprobar "tras el fallo conserva la BD base" '[ -s "$base" ]'

proyecto; con_base; echo "FALLA_SQL;" >> "$base"; echo "SELECT 'diez';" > "$tarea/despliegue/10-esquema.sql"
migracion 0003
comprobar "BD base que no carga sale con 2" '[ "$codigo" = 2 ] && salida | grep -q "no se ha podido cargar" && ! grep -q diez "$FALSO_LOG"'
proyecto; con_base; echo "SELECT 1;" > "$tarea/despliegue/10-esquema.sql"; export FALSO_ARRANCA=no
migracion 0003
comprobar "bd que no arranca: la prueba sale con 1 sin tocar la BD" '[ "$codigo" = 1 ] && ! grep -q "^== mariadb" "$FALSO_LOG"'
proyecto; con_base; echo "SELECT 1;" > "$tarea/despliegue/10-esquema.sql"; export FALSO_MOTOR=otro
migracion 0003
comprobar "bd que no es MySQL ni MariaDB: la prueba sale con 1" '[ "$codigo" = 1 ] && salida | grep -q "no es MySQL ni MariaDB"'

# Confirmación de probar-migracion.sh: con terminal pregunta; los agentes (CLAUDECODE) no.
if command -v script >/dev/null 2>&1; then
  proyecto; con_base; echo "SELECT 'diez';" > "$tarea/despliegue/10-esquema.sql"
  (cd "$p" && printf 'no\n' | script -qec ".magents/scripts/probar-migracion.sh 0003" /dev/null > "$p/salida" 2>&1); codigo=$?
  comprobar "en una terminal, sin «si» cancela sin tocar la BD" 'salida | grep -q "Cancelado" && ! grep -q "^== mariadb" "$FALSO_LOG"'
  proyecto; con_base; echo "SELECT 'diez';" > "$tarea/despliegue/10-esquema.sql"
  (cd "$p" && printf 'si\n' | script -qec ".magents/scripts/probar-migracion.sh 0003" /dev/null > "$p/salida" 2>&1); codigo=$?
  comprobar "en una terminal, con «si» aplica" 'salida | grep -q "Migración aplicada" && grep -q diez "$FALSO_LOG"'
  proyecto; con_base; echo "SELECT 'diez';" > "$tarea/despliegue/10-esquema.sql"
  (cd "$p" && script -qec "CLAUDECODE=1 .magents/scripts/probar-migracion.sh 0003" /dev/null < /dev/null > "$p/salida" 2>&1); codigo=$?
  comprobar "un agente no tiene que confirmar" 'salida | grep -q "Migración aplicada" && ! salida | grep -q "Escribe si"'
fi

echo
if [ "$fallos" -gt 0 ]; then
  echo "$fallos fallos de $casos casos"
  exit 1
fi
echo "$casos casos correctos"
