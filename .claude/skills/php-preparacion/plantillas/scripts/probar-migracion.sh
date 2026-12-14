#!/usr/bin/env bash
# Prueba la migración de esquema de una tarea: vuelve a la BD de antes del desarrollo y le aplica los .sql de su despliegue/.
# menu: confirmar: Sustituye todo el contenido actual de la BD por la BD base de la tarea con su migración.
# Uso: probar-migracion.sh --guardar <NNNN>
#      probar-migracion.sh <NNNN> [<migración.sql> ...]
# --guardar vuelca la BD actual en .magents/tareas/<id>/tmp/bd-base.sql; lo hace /tarea antes del desarrollo, una sola vez.
# Sin --guardar, carga esa copia y aplica en orden los .sql indicados o, si no se indica ninguno, todos los de despliegue/.
# Sale con 2 si la copia no se carga y con 3 si falla una migración; la copia no se borra.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/confirmar.sh"
source "$(dirname "${BASH_SOURCE[0]}")/bd-comun.sh"

guardar=0
if [ "${1:-}" = "--guardar" ]; then
  guardar=1
  shift
fi
numero="${1:-}"
if [[ ! "$numero" =~ ^[0-9]{4}$ ]]; then
  magents_error "ERROR: indica el número de la tarea, con cuatro cifras."
  exit 1
fi
shift

shopt -s nullglob
carpetas=("$magents_carpeta"/tareas/"$numero"-*/)
shopt -u nullglob
if [ "${#carpetas[@]}" -ne 1 ]; then
  magents_error "ERROR: no hay una única carpeta .magents/tareas/$numero-*."
  exit 1
fi
tarea="${carpetas[0]%/}"
base="$tarea/tmp/bd-base.sql"

if ! bd_hay_servicio; then
  magents_error "ERROR: este entorno no tiene servicio bd."
  exit 1
fi

if [ "$guardar" = "1" ]; then
  if [ -e "$base" ]; then
    magents_error "ERROR: ya existe .magents/${base#"$magents_carpeta"/}: la BD base de la tarea solo se guarda una vez, antes del desarrollo."
    exit 4
  fi
  if ! bd_arrancar || ! bd_admitida; then
    magents_error "ERROR: el servicio bd no arranca o no es MySQL ni MariaDB; no se ha guardado nada."
    exit 1
  fi
  (umask 077 && mkdir -p "$tarea/tmp")
  if ! (umask 077 && bd_volcar "$base"); then
    magents_error "ERROR: el volcado ha fallado; no se ha guardado nada."
    exit 1
  fi
  magents_ok "BD base guardada en .magents/${base#"$magents_carpeta"/}"
  exit 0
fi

if [ ! -s "$base" ]; then
  magents_error "ERROR: no existe la BD base de la tarea (.magents/${base#"$magents_carpeta"/}); /tarea la guarda antes del desarrollo con --guardar."
  exit 1
fi
migraciones=("$@")
if [ "${#migraciones[@]}" -eq 0 ]; then
  while IFS= read -r migracion; do
    migraciones+=("$migracion")
  done < <(find "$tarea/despliegue" -maxdepth 1 -type f -name '*.sql' 2>/dev/null | LC_ALL=C sort)
fi
if [ "${#migraciones[@]}" -eq 0 ]; then
  magents_error "ERROR: la tarea no tiene ningún .sql en despliegue/."
  exit 1
fi
for migracion in "${migraciones[@]}"; do
  if [ ! -f "$migracion" ]; then
    magents_error "ERROR: no existe $migracion; no se ha cambiado nada."
    exit 1
  fi
done

magents_confirmar "${BASH_SOURCE[0]}"

if ! bd_arrancar || ! bd_admitida; then
  magents_error "ERROR: el servicio bd no arranca o no es MySQL ni MariaDB; no se ha cambiado nada."
  exit 1
fi
if ! bd_cargar "$base"; then
  magents_error "ERROR: la BD base no se ha podido cargar; la BD puede haber quedado a medias."
  exit 2
fi
echo "BD base cargada: el esquema y los datos de antes del desarrollo."
for migracion in "${migraciones[@]}"; do
  if ! bd_aplicar "$migracion"; then
    magents_error "ERROR: ha fallado ${migracion#"$tarea"/} sobre la BD base. La BD queda a medias: repite este script tras corregirlo."
    exit 3
  fi
  magents_ok "Aplicado: ${migracion#"$tarea"/}"
done
magents_ok "Migración aplicada: la BD tiene los datos de antes del desarrollo con el esquema nuevo."
