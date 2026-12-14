#!/usr/bin/env bash
# Crea una web nueva sobre CFW, o el proyecto de una migración a CFW, con magents instalado.
# Uso: ./nueva-web-cfw.sh <carpeta> [--etiqueta X.Y.Z] [--origin <url>] [--repo <url o ruta de CFW>]
#        [--origen <web antigua> [--volcado <bd.sql|.sql.gz|.sql.xz>] [--excluir <ruta relativa>]... [--con-secretos]]
# No hace commit ni push: los deja para ti.
set -euo pipefail

magents="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$magents/.claude/skills/php-preparacion/plantillas/scripts/confirmar.sh"

repo="git@github.com:MdeMoUcH/cfw.git"
etiqueta=""
url_origin=""
origen=""
volcado=""
excluir=()
quitar_secretos=1
destino=""

secreto_marca="CAMBIADO-POR-MAGENTS"

uso() {
  magents_error "Uso: $0 <carpeta> [--etiqueta X.Y.Z] [--origin <url>] [--repo <url o ruta de CFW>] [--origen <web antigua> [--volcado <bd.sql|.sql.gz|.sql.xz>] [--excluir <ruta relativa>]... [--con-secretos]]"
  exit 1
}

falta_valor() {
  [ "$#" -ge 2 ] && [ -n "$2" ] || { magents_error "ERROR: $1 necesita un valor."; uso; }
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --etiqueta) falta_valor "$@"; etiqueta="$2"; shift 2 ;;
    --origin) falta_valor "$@"; url_origin="$2"; shift 2 ;;
    --repo) falta_valor "$@"; repo="$2"; shift 2 ;;
    --origen) falta_valor "$@"; origen="$2"; shift 2 ;;
    --volcado) falta_valor "$@"; volcado="$2"; shift 2 ;;
    --excluir) falta_valor "$@"; excluir+=("$2"); shift 2 ;;
    --con-secretos) quitar_secretos=0; shift ;;
    -h|--help) uso ;;
    -*) magents_error "ERROR: opción desconocida: $1"; uso ;;
    *)
      [ -z "$destino" ] || { magents_error "ERROR: solo se admite una carpeta destino."; uso; }
      destino="$1"; shift ;;
  esac
done

[ -n "$destino" ] || uso

# Comprobaciones antes de tocar nada.
if [ -e "$destino" ] && { [ ! -d "$destino" ] || [ -n "$(ls -A "$destino")" ]; }; then
  magents_error "ERROR: $destino ya existe y no es una carpeta vacía."
  exit 1
fi
if [ -n "$etiqueta" ] && ! [[ "$etiqueta" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  magents_error "ERROR: la etiqueta debe tener tres números, como 2.0.0."
  exit 1
fi
if [ -n "$origen" ]; then
  [ -d "$origen" ] || { magents_error "ERROR: no existe la carpeta de la web antigua: $origen"; exit 1; }
  origen="$(cd "$origen" && pwd)"
else
  if [ -n "$volcado" ] || [ "${#excluir[@]}" -gt 0 ] || [ "$quitar_secretos" = 0 ]; then
    magents_error "ERROR: --volcado, --excluir y --con-secretos solo valen con --origen."
    exit 1
  fi
fi
if [ -n "$volcado" ]; then
  [ -f "$volcado" ] || { magents_error "ERROR: no existe el volcado: $volcado"; exit 1; }
  case "$volcado" in
    *.sql) ext_volcado="sql" ;;
    *.sql.gz) ext_volcado="sql.gz" ;;
    *.sql.xz) ext_volcado="sql.xz" ;;
    *) magents_error "ERROR: el volcado debe ser .sql, .sql.gz o .sql.xz, que es lo que carga MySQL al arrancar."; exit 1 ;;
  esac
  volcado="$(cd "$(dirname "$volcado")" && pwd)/$(basename "$volcado")"
fi
for ruta in "${excluir[@]}"; do
  if [[ "$ruta" == /* ]] || [[ "/$ruta/" == */../* ]]; then
    magents_error "ERROR: --excluir lleva una ruta relativa a la web antigua, sin «..»: $ruta"
    exit 1
  fi
done
command -v git >/dev/null 2>&1 || { magents_error "ERROR: hace falta git."; exit 1; }
if [ -n "$origen" ]; then
  command -v rsync >/dev/null 2>&1 || { magents_error "ERROR: hace falta rsync para copiar la web antigua."; exit 1; }
fi

magents_cabecera

# Sin etiqueta, la versión más alta publicada.
if [ -z "$etiqueta" ]; then
  etiqueta="$(git ls-remote --tags --refs "$repo" 2>/dev/null | sed -nE 's#.*refs/tags/([0-9]+\.[0-9]+\.[0-9]+)$#\1#p' | sort -V | tail -1)"
  if [ -z "$etiqueta" ]; then
    magents_error "ERROR: no se encuentra ninguna etiqueta de versión en $repo."
    exit 1
  fi
fi

echo "Clonando CFW $etiqueta en $destino..."
# Historia completa: hace falta para encontrar el CFW de una web antigua.
if ! git clone --quiet --branch "$etiqueta" "$repo" "$destino" 2>/dev/null; then
  magents_error "ERROR: no se ha podido clonar $repo en la etiqueta $etiqueta."
  exit 1
fi
destino="$(cd "$destino" && pwd)"
version="$(cat "$destino/cfw/general/VERSION" 2>/dev/null || true)"
if [ "$version" != "$etiqueta" ]; then
  magents_error "ERROR: cfw/general/VERSION dice «${version:-nada}» y la etiqueta es $etiqueta. Revisa la etiqueta; $destino se queda como está."
  exit 1
fi

# El clon queda en la etiqueta, sin rama: los commits de la web irían a ninguna.
git -C "$destino" switch --quiet -c main
git -C "$destino" remote rename origin cfw
# Ningún cambio de la web debe acabar en CFW por un push equivocado.
git -C "$destino" remote set-url --push cfw no-push
if [ -n "$url_origin" ]; then
  git -C "$destino" remote add origin "$url_origin"
fi

# MAGENTS_CABECERA_MOSTRADA evita repetir el banner en install.sh.
"$magents/install.sh" --cfw "$destino"

# El ejemplo bloquea a todos los rastreadores. En una migración, robots.txt sale del inventario.
if [ -z "$origen" ] && [ -f "$destino/robots.txt.ejemplo" ] && [ ! -e "$destino/robots.txt" ]; then
  cp "$destino/robots.txt.ejemplo" "$destino/robots.txt"
fi

resumen_origen=""
if [ -n "$origen" ]; then
  echo
  echo "Copiando la web antigua a .magents/origen/..."
  opciones_rsync=(-a --exclude=/.git)
  for ruta in "${excluir[@]}"; do
    opciones_rsync+=("--exclude=/${ruta%/}")
  done
  mkdir -p "$destino/.magents/origen"
  rsync "${opciones_rsync[@]}" "$origen/" "$destino/.magents/origen/"
  copia="$destino/.magents/origen"
  resumen_origen="copiada en .magents/origen/ ($(du -sh "$copia" | cut -f1))"

  # Sustituye en los .ini de la copia los valores de claves que parecen secretos. El original no se toca.
  if [ "$quitar_secretos" = 1 ]; then
    cambiados=0
    while IFS= read -r -d '' ini; do
      n="$(awk '
        BEGIN { n = 0 }
        /^[[:space:]]*[;#\[]/ { next }
        {
          i = index($0, "=")
          if (i == 0) next
          clave = tolower(substr($0, 1, i - 1))
          gsub(/[[:space:]]/, "", clave)
          if (clave ~ /(^|[._-])(pass|passwd|password|pwd|clave|secret|secreto|token|apikey|api_key|key)([._-]|$)/) n++
        }
        END { print n }' "$ini")"
      if [ "$n" -gt 0 ]; then
        awk -v marca="$secreto_marca" '
          /^[[:space:]]*[;#\[]/ { print; next }
          {
            i = index($0, "=")
            if (i == 0) { print; next }
            clave = tolower(substr($0, 1, i - 1))
            gsub(/[[:space:]]/, "", clave)
            if (clave ~ /(^|[._-])(pass|passwd|password|pwd|clave|secret|secreto|token|apikey|api_key|key)([._-]|$)/) {
              print substr($0, 1, i) " \"" marca "\""
            } else {
              print
            }
          }' "$ini" > "$ini.magents-tmp"
        cat "$ini.magents-tmp" > "$ini"
        rm -f "$ini.magents-tmp"
        cambiados=$((cambiados + n))
      fi
    done < <(find "$copia" -type f -name '*.ini' -print0)
    if [ "$cambiados" -gt 0 ]; then
      resumen_origen="$resumen_origen; $cambiados valor(es) de secretos de los .ini cambiados por $secreto_marca"
    fi
    # Lo que no se puede cambiar con seguridad solo se avisa. El núcleo de CFW (cfw/general/) se salta: sus coincidencias son nombres de campos.
    sospechosos="$(grep -rlIiE "(pass(word)?|passwd|pwd|secret|api_?key|token|smtp)[\"']?[[:space:]]*(=>|=)[[:space:]]*[\"'][^\"']+[\"']" --include='*.php' --include='*.inc' "$copia" 2>/dev/null | sed "s#^$copia/##" | grep -v '^cfw/general/' | head -20 || true)"
    if [ -n "$sospechosos" ]; then
      magents_aviso "AVISO: estos PHP de la copia pueden llevar contraseñas o claves escritas en el código; no se han tocado. Revísalos si no quieres que los lean los agentes:"
      sed 's/^/  /' <<<"$sospechosos" >&2
    fi
  fi

  if [ -n "$volcado" ]; then
    mkdir -p "$destino/.magents/entorno/bd-inicial"
    cp "$volcado" "$destino/.magents/entorno/bd-inicial/10-volcado.$ext_volcado"
    resumen_volcado="copiado en .magents/entorno/bd-inicial/10-volcado.$ext_volcado"
  fi

  if [ -f "$copia/cfw/general/class/Page.php" ]; then
    resumen_cfw="lleva CFW 1.x, con su núcleo integrado en la web"
  else
    resumen_cfw="no lleva CFW (no hay cfw/general/class/Page.php): es una migración desde PHP sin framework"
  fi
fi

echo
magents_pintar "1;32" "Web creada en $destino"
echo
echo "- CFW $etiqueta, rama main. Remoto cfw solo para traer cambios (push desactivado)."
if [ -n "$url_origin" ]; then
  echo "- Remoto origin: $url_origin"
else
  echo "- Sin remoto origin: añádelo con git remote add origin <url>."
fi
if [ -n "$origen" ]; then
  echo "- Web antigua: $resumen_origen."
  echo "- Su CFW: $resumen_cfw."
  if [ -n "$volcado" ]; then
    echo "- Volcado: $resumen_volcado."
  else
    echo "- Sin volcado: déjalo en .magents/entorno/bd-inicial/ antes de /preparar."
  fi
fi
echo
echo "Siguientes pasos:"
paso=1
if [ -n "$(git -C "$destino" status --porcelain)" ]; then
  echo "  $paso. Revisa y confirma los cambios sin commit (git -C \"$destino\" status): $(git -C "$destino" status --porcelain | sed 's/^...//' | paste -sd ' ')$([ -f "$destino/robots.txt" ] && echo '; robots.txt bloquea a todos los rastreadores')."
  paso=$((paso + 1))
fi
if [ -n "$url_origin" ]; then
  echo "  $paso. Sube la rama: git -C \"$destino\" push -u origin main (el repositorio de origin debe estar vacío)."
  echo "     Si lo rechaza porque origin ya tiene un commit (un README o una licencia creados con el repositorio) y no quieres conservarlo:"
  echo "     git -C \"$destino\" push -u --force origin main (borra de origin lo que hubiera)."
  paso=$((paso + 1))
fi
echo "  $paso. Abre Claude Code en $destino y ejecuta /preparar."
paso=$((paso + 1))
if [ -n "$origen" ]; then
  echo "  $paso. /tarea inventario y plan por etapas para migrar la web de .magents/origen/ a CFW $etiqueta"
else
  echo "  $paso. /tarea <lo primero que quieras de la web>"
fi
