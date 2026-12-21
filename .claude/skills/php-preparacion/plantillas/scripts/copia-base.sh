#!/usr/bin/env bash
# Copia del código antes de cada tarea de /encargo, que no hace commits: es la referencia de lo que ha hecho la tarea. Lo lanza /encargo.
# menu: confirmar: deshacer devuelve el código del proyecto al de la copia: se pierde lo que la tarea haya cambiado (queda en atascada.diff).
# Uso: copia-base.sh guardar <NNNN>    guarda la copia en .magents/autopilot/base-<NNNN>/ (una sola vez)
#      copia-base.sh cambios <NNNN>    escribe en informes/ de la tarea cambios.diff: lo cambiado desde la copia
#      copia-base.sh lista <NNNN>      escribe las rutas cambiadas desde la copia, una por línea
#      copia-base.sh deshacer <NNNN>   guarda informes/atascada.diff y devuelve el código al de la copia
#      copia-base.sh borrar <NNNN>     borra la copia
# Copia lo que git vería (versionado y nuevo no ignorado), sin .git, .magents, .claude ni lo que suele llevar secretos.
# Sale con 4 si la copia ya existe al guardar y con 5 si no existe en lo demás. No escribe nada en git.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/confirmar.sh"

orden="${1:-}"
numero="${2:-}"
if [[ ! "$orden" =~ ^(guardar|cambios|lista|deshacer|borrar)$ ]] || [[ ! "$numero" =~ ^[0-9]{4}$ ]] || [ "$#" -ne 2 ]; then
  magents_error "Uso: copia-base.sh guardar|cambios|lista|deshacer|borrar <NNNN>"
  exit 1
fi

raiz="$(dirname "$magents_carpeta")"
cd "$raiz"
if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  magents_error "ERROR: $raiz no es un repositorio git."
  exit 1
fi
autopilot="$magents_carpeta/autopilot"
copia="$autopilot/base-$numero"
lista_copia="$autopilot/base-$numero.lista"

# Rutas del proyecto que cuentan, separadas por NUL: las que existen, sin secretos.
listar() {
  local ruta
  while IFS= read -r -d '' ruta; do
    case "/$ruta" in
      */.env | */.env.* | *.pem | *.key) continue ;;
    esac
    if [ -f "$ruta" ] || [ -L "$ruta" ]; then
      printf '%s\0' "$ruta"
    fi
  done < <(git -c core.quotepath=off ls-files -z -c -o --exclude-standard -- . ':(exclude).magents' ':(exclude).claude' | sort -zu)
}

# Carpeta de la tarea, para cambios y deshacer.
carpeta_tarea() {
  local carpetas
  shopt -s nullglob
  carpetas=("$magents_carpeta"/tareas/"$numero"-*/)
  shopt -u nullglob
  if [ "${#carpetas[@]}" -ne 1 ] || [ ! -d "${carpetas[0]}informes" ]; then
    magents_error "ERROR: no hay una sola carpeta .magents/tareas/$numero-*/ con informes/."
    exit 1
  fi
  tarea="${carpetas[0]%/}"
}

# Archivo o enlace: una carpeta no cuenta, sus archivos van cada uno por su lado.
es_archivo() { [ -L "$1" ] || [ -f "$1" ]; }

# Un archivo es igual en la copia y en el proyecto si coinciden tipo, contenido y permisos.
iguales() {
  local a="$copia/$1" b="$1"
  if [ -L "$a" ] || [ -L "$b" ]; then
    [ -L "$a" ] && [ -L "$b" ] && [ "$(readlink -- "$a")" = "$(readlink -- "$b")" ]
    return
  fi
  [ -f "$a" ] && [ -f "$b" ] && cmp -s -- "$a" "$b" && [ "$(stat -c %a -- "$a")" = "$(stat -c %a -- "$b")" ]
}

# Rutas cambiadas desde la copia (nuevas, borradas o distintas), separadas por NUL.
cambiadas() {
  local ruta
  while IFS= read -r -d '' ruta; do
    if es_archivo "$copia/$ruta"; then
      if es_archivo "$ruta"; then
        iguales "$ruta" || printf '%s\0' "$ruta"
      else
        printf '%s\0' "$ruta"
      fi
    else
      printf '%s\0' "$ruta"
    fi
  done < <({ cat "$lista_copia"; listar; } | sort -zu)
}

# Diff de una ruta, como lo daría git, con las rutas relativas a la raíz. Binarios incluidos, para que se pueda aplicar con git apply.
diff_de() {
  local ruta="$1" a b prefijo
  a="/dev/null"
  b="/dev/null"
  if es_archivo "$copia/$ruta"; then a="${copia#"$raiz"/}/$ruta"; fi
  if es_archivo "$ruta"; then b="$ruta"; fi
  prefijo="${copia#"$raiz"/}/"
  # git diff --no-index sale con 1 cuando hay diferencias.
  git -c core.quotepath=off diff --no-index --binary --no-color --no-ext-diff -- "$a" "$b" | awk -v p="$prefijo" '
    /^(diff --git |--- |\+\+\+ )/ { while ((i = index($0, "/" p)) > 0) $0 = substr($0, 1, i) substr($0, i + length(p) + 1) }
    { print }' || [ "${PIPESTATUS[0]}" -eq 1 ]
}

escribir_diff() {
  local destino="$1" ruta n=0
  : > "$destino"
  while IFS= read -r -d '' ruta; do
    diff_de "$ruta" >> "$destino"
    n=$((n + 1))
  done < <(cambiadas)
  echo "$n"
}

if [ "$orden" = "guardar" ]; then
  if [ -e "$copia" ] || [ -e "$lista_copia" ]; then
    magents_error "ERROR: ya existe la copia de la tarea $numero: se guarda una sola vez, antes de empezarla."
    exit 4
  fi
  (umask 077 && mkdir -p "$autopilot")
  parcial="$copia.parcial"
  rm -rf "${parcial:?}" "$lista_copia.parcial"
  (umask 077 && mkdir -p "$parcial")
  n=0
  while IFS= read -r -d '' ruta; do
    mkdir -p "$parcial/$(dirname "$ruta")"
    cp -pP -- "$ruta" "$parcial/$ruta"
    printf '%s\0' "$ruta" >> "$lista_copia.parcial"
    n=$((n + 1))
  done < <(listar)
  touch "$lista_copia.parcial"
  mv "$parcial" "$copia"
  mv "$lista_copia.parcial" "$lista_copia"
  magents_ok "Copia de la tarea $numero guardada: $n archivos en .magents/autopilot/base-$numero/"
  exit 0
fi

if [ ! -d "$copia" ] || [ ! -f "$lista_copia" ]; then
  magents_error "ERROR: no existe la copia de la tarea $numero (.magents/autopilot/base-$numero/); se guarda con: copia-base.sh guardar $numero"
  exit 5
fi

case "$orden" in
  lista)
    cambiadas | tr '\0' '\n'
    ;;
  cambios)
    carpeta_tarea
    n="$(escribir_diff "$tarea/informes/cambios.diff")"
    echo "${tarea#"$raiz"/}/informes/cambios.diff: $n archivos cambiados desde la copia de la tarea $numero."
    ;;
  deshacer)
    carpeta_tarea
    magents_confirmar "${BASH_SOURCE[0]}"
    n="$(escribir_diff "$tarea/informes/atascada.diff")"
    mapfile -d '' rutas < <(cambiadas)
    # Primero se quita lo que la tarea creó, para que un archivo que pasó a ser carpeta (o al revés) se pueda devolver.
    for ruta in ${rutas[@]+"${rutas[@]}"}; do
      if ! es_archivo "$copia/$ruta"; then
        rm -f -- "$ruta"
        # Las carpetas que la tarea creó y quedan vacías.
        rmdir -p --ignore-fail-on-non-empty -- "$(dirname "$ruta")" 2>/dev/null || true
      fi
    done
    quedan=0
    for ruta in ${rutas[@]+"${rutas[@]}"}; do
      if es_archivo "$copia/$ruta"; then
        if [ -d "$ruta" ] && [ ! -L "$ruta" ]; then
          magents_error "ERROR: $ruta es ahora una carpeta con archivos que no son de la tarea (ignorados o secretos); no se toca."
          quedan=$((quedan + 1))
          continue
        fi
        mkdir -p "$(dirname "$ruta")"
        rm -f -- "$ruta"
        cp -pP -- "$copia/$ruta" "$ruta"
      fi
    done
    if [ "$quedan" -gt 0 ]; then
      magents_error "ERROR: $quedan rutas sin devolver; lo demás sí. Lo que había hecho la tarea está en ${tarea#"$raiz"/}/informes/atascada.diff"
      exit 1
    fi
    magents_ok "Código devuelto a la copia de la tarea $numero ($n archivos). Lo que había hecho está en ${tarea#"$raiz"/}/informes/atascada.diff"
    ;;
  borrar)
    rm -rf "${copia:?}" "$lista_copia"
    magents_ok "Copia de la tarea $numero borrada."
    ;;
esac
