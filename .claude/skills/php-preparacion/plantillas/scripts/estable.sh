#!/usr/bin/env bash
# Versión estable para la red de casa: publicar, volver, estado, iniciar o parar. Sin argumentos, estado.
# Uso: estable.sh publicar <NNNN> [<migración.sql> ...]   (0000: primera publicación, sin tarea)
#      estable.sh volver [--con-bd] | estado | resumen | iniciar | parar   (resumen: una línea, para menu.sh)
# Con BD, publicar aplica los .sql indicados o, si no se indica ninguno, los de despliegue/ de la tarea.
# Todo lo propio del proyecto está en .magents/estable/, que ni install.sh ni /preparar borran:
#   config/            archivos que sustituyen a los del proyecto, con sus mismas rutas
#   excluir.txt        rutas que no se copian (patrones de rsync)
#   escribibles.txt    carpetas donde escribe la web; viven en datos/, comunes a todas las versiones
set -euo pipefail
export LC_ALL=C
source "$(dirname "${BASH_SOURCE[0]}")/confirmar.sh"
magents_cabecera

raiz="$(dirname "$magents_carpeta")"
estable="$magents_carpeta/estable"
sitio="$estable/sitio"
copias="$estable/copias"
conservar=5
compose_entorno="$magents_compose"

if [ ! -f "$estable/compose.yml" ]; then
  magents_error "ERROR: este proyecto no tiene versión estable. La ofrece /preparar en Claude Code."
  exit 1
fi

con_bd() { grep -q '^  bd:' "$estable/compose.yml"; }

if con_bd; then
  source "$(dirname "${BASH_SOURCE[0]}")/bd-comun.sh"
  # Desde aquí, las funciones de bd-comun.sh actúan sobre la BD de la estable.
  magents_compose="$estable/compose.yml"
fi

MAGENTS_UID="$(id -u)"
MAGENTS_GID="$(id -g)"
export MAGENTS_UID MAGENTS_GID

compose() { docker compose -f "$estable/compose.yml" "$@"; }

# Puerto del equipo publicado para el del contenedor (80 o 443), o nada.
puerto() { sed -nE "s/^[[:space:]]*-[[:space:]]*[\"']?([0-9.]+:)?([0-9]+):$1[\"']?([[:space:]].*)?\$/\2/p" "$estable/compose.yml" | head -1; }

puerto_http="$(puerto 80)"
puerto_https="$(puerto 443)"
if [ -z "$puerto_http" ]; then
  magents_error "ERROR: .magents/estable/compose.yml no publica el puerto 80 de web."
  exit 1
fi

actual() { basename "$(readlink "$sitio/actual" 2>/dev/null || true)"; }

# De más antigua a más nueva: el nombre empieza por la fecha.
versiones() {
  [ -d "$sitio/versiones" ] || return 0
  find "$sitio/versiones" -mindepth 1 -maxdepth 1 -type d ! -name '.*' -printf '%f\n' | sort
}

# mv -T sustituye el enlace de una vez: nunca hay un momento sin versión.
activar() {
  ln -sfn "versiones/$1" "$sitio/actual.nuevo"
  mv -T "$sitio/actual.nuevo" "$sitio/actual"
}

# Vuelve a la versión anterior o, si no había ninguna, quita el enlace.
reactivar() {
  if [ -n "$1" ]; then activar "$1"; else rm -f "$sitio/actual"; fi
}

# Pregunta desde dentro del contenedor: desde este equipo solo se entra por la IP de casa, que puede faltar.
# Deja en $motivo por qué no vale la respuesta. Una portada puede redirigir al acceso, pero no a otra máquina.
motivo=""
responde() {
  local respuesta codigo destino
  respuesta="$(compose exec -T web curl -s -o /dev/null -w '%{http_code} %{redirect_url}' --max-time 20 http://127.0.0.1/ 2>/dev/null </dev/null || true)"
  codigo="${respuesta%% *}"
  destino="${respuesta#* }"
  case "$destino" in
    "" | http://127.0.0.1 | http://127.0.0.1[:/]* | https://127.0.0.1[:/]* | http://localhost[:/]* | https://localhost[:/]*) ;;
    *) motivo="redirige fuera de la versión estable: $destino"; return 1 ;;
  esac
  case "$codigo" in
    2?? | 3?? | 401) return 0 ;;
    000 | "") motivo="no responde" ;;
    *) motivo="responde HTTP $codigo" ;;
  esac
  return 1
}

ip_casa() {
  local red base
  red="$(grep -E '^[[:space:]]*Require ip' "$estable/estable.conf" 2>/dev/null | grep -oE '[0-9]+(\.[0-9]+){3}/[0-9]+' | head -1 || true)"
  [ -n "$red" ] || return 0
  base="${red%/*}"
  ip -4 route get "${base%.*}.$((${base##*.} + 1))" 2>/dev/null | sed -nE 's/.* src ([0-9.]+).*/\1/p' | head -1 || true
}

# Con «https», la dirección segura.
direccion() {
  local ip
  ip="$(ip_casa)"
  if [ "${1:-}" = https ]; then echo "https://${ip:-<IP de este equipo>}:$puerto_https"; else echo "http://${ip:-<IP de este equipo>}:$puerto_http"; fi
}

# Sin la IP real de quien se conecta, el límite de estable.conf dejaría pasar a cualquiera.
comprobar_docker() {
  local datos
  datos="$(docker info --format '{{.OperatingSystem}} {{.SecurityOptions}}' 2>/dev/null || true)"
  case "$datos" in
    "")
      magents_error "ERROR: Docker no responde."
      exit 1
      ;;
    *rootless* | *"Docker Desktop"*)
      magents_error "ERROR: con Docker rootless o Docker Desktop, la web no ve la IP de quien se conecta y no se podría limitar a la red de casa."
      exit 1
      ;;
  esac
}

# Docker crearía como root las carpetas que falten.
preparar_carpetas() {
  local ip nombres="IP:127.0.0.1,DNS:localhost"
  mkdir -p "$sitio/versiones" "$estable/datos"
  if ! grep -qE '^[[:space:]]*-[[:space:]]+\./tls:' "$estable/compose.yml" || [ -e "$estable/tls/estable.key" ]; then
    return 0
  fi
  if ! command -v openssl >/dev/null 2>&1; then
    magents_error "ERROR: hace falta openssl para crear el certificado."
    exit 1
  fi
  ip="$(ip_casa)"
  [ -z "$ip" ] || nombres="IP:$ip,$nombres"
  if ! (
    umask 077
    mkdir -p "$estable/tls"
    openssl req -x509 -newkey rsa:2048 -nodes -sha256 -days 825 -subj "/CN=Version estable" \
      -addext "subjectAltName=$nombres" -keyout "$estable/tls/estable.key.parcial" -out "$estable/tls/estable.crt" 2>/dev/null &&
      mv "$estable/tls/estable.key.parcial" "$estable/tls/estable.key"
  ); then
    magents_error "ERROR: no se ha podido crear el certificado."
    exit 1
  fi
  echo "Certificado HTTPS creado en .magents/estable/tls/."
}

# Líneas útiles de una lista de rutas: relativas al proyecto, sin comentarios ni barras al final.
leer_rutas() {
  [ -f "$1" ] || return 0
  sed -E 's/\r$//; s/^[[:space:]]+//; s/[[:space:]]+$//; s#/+$##; /^(#|$)/d' "$1"
}

copiar() {
  local nueva="$1" anterior="$2" parcial="$sitio/versiones/.$1" ruta
  local opciones=() escribibles=()
  while IFS= read -r ruta; do
    case "/$ruta/" in
      //* | */../* | */./*)
        magents_error "ERROR: ruta no válida en escribibles.txt: $ruta"
        return 1
        ;;
    esac
    escribibles+=("$ruta")
    opciones+=("--exclude=/$ruta")
  done < <(leer_rutas "$estable/escribibles.txt")
  # El original de lo que se sustituye puede tener contraseñas de producción: no se copia en ningún momento.
  if [ -d "$estable/config" ]; then
    while IFS= read -r ruta; do
      opciones+=("--exclude=/$ruta")
    done < <(cd "$estable/config" && find . -type f -printf '%P\n')
  fi
  [ ! -f "$estable/excluir.txt" ] || opciones+=("--exclude-from=$estable/excluir.txt")
  # Lo que no cambia se enlaza con la versión anterior: no ocupa dos veces.
  [ -z "$anterior" ] || opciones+=("--link-dest=$sitio/versiones/$anterior")

  # Se copia con un nombre oculto y se renombra al acabar: una copia cortada no cuenta como versión.
  rsync -a --exclude='/.magents' --exclude='/.claude' --exclude='.git' --exclude='.gitignore' --exclude='.env*' \
    --exclude='/despliegue' --exclude='/*.md' --exclude='*.sql' --exclude='magents-sonda-*' --exclude='magents_sonda_*' \
    ${opciones[@]+"${opciones[@]}"} "$raiz/" "$parcial/" || return 1
  if [ -d "$estable/config" ]; then
    rsync -a "$estable/config/" "$parcial/" || return 1
  fi
  for ruta in ${escribibles[@]+"${escribibles[@]}"}; do
    if [ ! -e "$estable/datos/$ruta" ]; then
      mkdir -p "$estable/datos/$ruta" || return 1
      # La primera vez parte de lo que hay en el proyecto, como un .htaccess.
      [ ! -d "$raiz/$ruta" ] || rsync -a "$raiz/$ruta/" "$estable/datos/$ruta/" || return 1
    fi
    mkdir -p "$(dirname "$parcial/$ruta")" && ln -s "/srv/datos/$ruta" "$parcial/$ruta" || return 1
  done
  mv -T "$parcial" "$sitio/versiones/$nueva"
}

# php -l de lo que cambia respecto a la versión anterior. vendor/ no: puede traer código para otras versiones de PHP.
revisar_php() {
  local nueva="$1" anterior="$2" ruta mal
  mal="$(
    cd "$sitio/versiones/$nueva"
    find . -name vendor -prune -o -type f -name '*.php' -printf '%P\n' | while IFS= read -r ruta; do
      [ -n "$anterior" ] && cmp -s "$ruta" "../$anterior/$ruta" || printf '%s\n' "$ruta"
    done | compose exec -T -w "/srv/sitio/versiones/$nueva" web sh -c '
      while IFS= read -r f; do php -l "$f" >/dev/null 2>&1 </dev/null || echo "$f"; done
      echo fin'
  )" || return 1
  # Sin la marca del final, la revisión no ha llegado a terminar.
  [ "$(tail -1 <<<"$mal")" = fin ] || return 1
  mal="$(sed '$d' <<<"$mal")"
  [ -z "$mal" ] || { echo "PHP no válido: ${mal//$'\n'/, }" >&2; return 1; }
}

# --- Base de datos ---
# pendientes.txt: .sql de tareas publicadas aún sin aplicar. aplicados.txt: «<versión> <sha256> <ruta>».

apuntar_pendientes() {
  local tarea="$1" ruta sql=()
  shift
  if [ "$#" -gt 0 ]; then
    sql=("$@")
  elif [ "$tarea" != 0000 ]; then
    mapfile -t sql < <(find "$magents_carpeta/tareas" -maxdepth 3 -type f -path "$magents_carpeta/tareas/$tarea-*/despliegue/*" -name '*.sql' 2>/dev/null | sort)
  fi
  for ruta in ${sql[@]+"${sql[@]}"}; do
    if [ ! -f "$ruta" ]; then
      magents_error "ERROR: no existe $ruta; no se publica nada."
      exit 1
    fi
    ruta="$(realpath "$ruta")"
    case "$ruta" in
      "$(realpath "$magents_carpeta")"/tareas/*) ruta="tareas/${ruta#*/.magents/tareas/}" ;;
      *) magents_error "ERROR: $ruta no está en .magents/tareas/; no se publica nada."; exit 1 ;;
    esac
    if grep -qF " $ruta" "$estable/aplicados.txt" 2>/dev/null; then
      if ! grep -qF " $(sha256sum "$magents_carpeta/$ruta" | cut -d' ' -f1) $ruta" "$estable/aplicados.txt"; then
        magents_aviso "AVISO: $ruta ha cambiado después de aplicarse en la versión estable; no se repite."
      fi
    elif ! grep -qxF "$ruta" "$estable/pendientes.txt" 2>/dev/null; then
      echo "$ruta" >> "$estable/pendientes.txt"
    fi
  done
}

dar_por_aplicados() {
  local ruta
  while IFS= read -r ruta; do
    echo "$1 $(sha256sum "$magents_carpeta/$ruta" | cut -d' ' -f1) $ruta" >> "$estable/aplicados.txt"
  done < <(leer_rutas "$estable/pendientes.txt")
  rm -f "$estable/pendientes.txt"
}

numero_tablas() {
  bd_ejecutar '"$cliente" -u"$u" -N -B -e "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema = DATABASE()" "$d"' </dev/null
}

# La primera vez, la BD de la estable parte de la local, que ya tiene el esquema de las tareas terminadas.
cargar_bd_local() (
  local_parada=1
  inicial="$copias/inicial.sql"
  if [ -f "$bd_pendiente" ]; then
    echo "la BD local es la de pruebas: recupera antes tus datos con restaurar-bd.sh" >&2
    exit 1
  fi
  umask 077
  mkdir -p "$copias"
  trap 'rm -f "$inicial"' EXIT
  magents_compose="$compose_entorno"
  [ -z "$(bd_compose ps --status running -q bd 2>/dev/null)" ] || local_parada=0
  bien=1
  bd_arrancar && bd_admitida && bd_volcar "$inicial" || bien=0
  [ "$local_parada" = 0 ] || bd_compose stop bd >&2 || true
  [ "$bien" = 1 ] || exit 1
  magents_compose="$estable/compose.yml"
  # Con tablas a medias, la próxima publicación la tomaría por cargada.
  bd_cargar "$inicial" || { bd_cargar /dev/null || true; exit 1; }
)

# Se ha aplicado o intentado algún .sql: si la publicación falla, hay que volver a la copia.
bd_tocada=0

migrar_bd() {
  local nueva="$1" tablas ruta
  if ! bd_admitida; then
    echo "la BD de la estable no es MySQL ni MariaDB" >&2
    return 1
  fi
  tablas="$(numero_tablas)" || return 1
  if [ "$tablas" = 0 ]; then
    cargar_bd_local || return 1
    dar_por_aplicados "$nueva"
    echo "BD de la versión estable cargada con una copia de la local."
    return 0
  fi
  (umask 077 && mkdir -p "$copias" && bd_volcar "$copias/$nueva.sql") || return 1
  while IFS= read -r ruta <&3; do
    if [ ! -f "$magents_carpeta/$ruta" ]; then
      echo "falta .magents/$ruta, pendiente de aplicar (.magents/estable/pendientes.txt)" >&2
      return 1
    fi
    bd_tocada=1
    if ! bd_aplicar "$magents_carpeta/$ruta"; then
      echo "ha fallado .magents/$ruta" >&2
      return 1
    fi
    echo "Aplicado: .magents/$ruta"
  done 3< <(leer_rutas "$estable/pendientes.txt")
}

# --- Órdenes ---

# Uso: descartar <nueva> <anterior> <mensaje>. Todo queda como antes de publicar.
descartar() {
  local nueva="$1" anterior="$2" mensaje="$3"
  if [ "$(actual)" = "$nueva" ]; then
    reactivar "$anterior"
  fi
  rm -rf -- "${sitio:?}/versiones/${nueva:?}" "${sitio:?}/versiones/.${nueva:?}"
  if [ "$bd_tocada" = 1 ]; then
    if bd_cargar "$copias/$nueva.sql"; then
      rm -f "$copias/$nueva.sql"
    else
      magents_error "ERROR: tampoco se ha podido restaurar la BD de la versión estable. Su copia sigue en .magents/estable/copias/$nueva.sql."
    fi
  else
    rm -f "$copias/$nueva.sql"
  fi
  magents_error "ERROR: $mensaje. No se publica; sigue ${anterior:-ninguna versión}."
  exit 1
}

publicar() {
  local tarea="${1:-}" nueva anterior sobrante lista
  [[ "$tarea" =~ ^[0-9]{4}$ ]] || { magents_error "ERROR: uso: estable.sh publicar <NNNN>"; exit 1; }
  shift
  comprobar_docker
  preparar_carpetas
  # Restos de una copia cortada.
  find "$sitio/versiones" -mindepth 1 -maxdepth 1 -type d -name '.*' -exec rm -rf -- {} +
  nueva="$(date +%Y%m%d-%H%M%S)-$tarea"
  anterior="$(actual)"
  if con_bd; then apuntar_pendientes "$tarea" "$@"; fi

  copiar "$nueva" "$anterior" || descartar "$nueva" "$anterior" "no se ha podido copiar la web"
  compose up -d --wait --wait-timeout 900 || descartar "$nueva" "$anterior" "la versión estable no arranca"
  revisar_php "$nueva" "$anterior" || descartar "$nueva" "$anterior" "la revisión de PHP ha fallado"
  if con_bd; then
    migrar_bd "$nueva" || descartar "$nueva" "$anterior" "la BD no se ha podido preparar"
  fi

  activar "$nueva"
  responde || descartar "$nueva" "$anterior" "la versión $nueva $motivo"
  if con_bd; then dar_por_aplicados "$nueva"; fi

  mapfile -t lista < <(versiones | head -n "-$conservar")
  for sobrante in ${lista[@]+"${lista[@]}"}; do
    [ "$sobrante" = "$nueva" ] || rm -rf -- "${sitio:?}/versiones/${sobrante:?}" "${copias:?}/${sobrante:?}.sql"
  done
  magents_ok "Versión estable: $nueva en $(direccion)"
}

volver() {
  local restaurar=0 en_uso previa migrada="" salvada
  case "${1:-}" in
    "") ;;
    --con-bd) restaurar=1 ;;
    *) magents_error "ERROR: uso: estable.sh volver [--con-bd]"; exit 1 ;;
  esac
  en_uso="$(actual)"
  previa="$(versiones | awk -v a="$en_uso" '$0 < a' | tail -1)"
  [ -n "$previa" ] || { magents_error "ERROR: no hay ninguna versión anterior a ${en_uso:-la actual}."; exit 1; }
  # Primera versión posterior a la previa que cambió la BD: su copia es la de antes de ese cambio.
  if con_bd && [ -f "$estable/aplicados.txt" ]; then
    migrada="$(awk -v p="$previa" '$1 > p { print $1 }' "$estable/aplicados.txt" | sort | head -1)"
  fi
  if [ -n "$migrada" ] && [ "$restaurar" = 0 ]; then
    magents_error "ERROR: la BD cambió después de $previa, que puede no funcionar con ella. «estable.sh volver --con-bd» devuelve también la BD de entonces: se pierde lo guardado en la estable desde $migrada."
    exit 1
  fi
  if [ -n "$migrada" ]; then
    if [ ! -s "$copias/$migrada.sql" ]; then
      magents_error "ERROR: falta la copia .magents/estable/copias/$migrada.sql; no se cambia nada."
      exit 1
    fi
    salvada="$copias/antes-de-volver-$(date +%Y%m%d-%H%M%S).sql"
    if ! bd_arrancar || ! (umask 077 && bd_volcar "$salvada"); then
      magents_error "ERROR: no se ha podido guardar la BD actual; no se cambia nada."
      exit 1
    fi
    if ! bd_cargar "$copias/$migrada.sql"; then
      bd_cargar "$salvada" || magents_error "ERROR: la BD ha quedado a medias; su copia está en .magents/${salvada#"$magents_carpeta"/}."
      magents_error "ERROR: no se ha podido cargar la BD de $previa. Sigue $en_uso."
      exit 1
    fi
  fi
  activar "$previa"
  if ! responde; then
    activar "$en_uso"
    if [ -n "$migrada" ] && ! bd_cargar "$salvada"; then
      magents_error "ERROR: la BD ha quedado a medias; su copia está en .magents/${salvada#"$magents_carpeta"/}."
    fi
    magents_error "ERROR: $previa $motivo. Sigue $en_uso."
    exit 1
  fi
  if [ -n "$migrada" ]; then
    # La próxima publicación los tendrá que aplicar otra vez.
    { awk -v p="$previa" '$1 > p { print $3 }' "$estable/aplicados.txt"; leer_rutas "$estable/pendientes.txt"; } > "$estable/pendientes.nuevo"
    awk -v p="$previa" '$1 <= p' "$estable/aplicados.txt" > "$estable/aplicados.nuevo"
    mv "$estable/pendientes.nuevo" "$estable/pendientes.txt"
    mv "$estable/aplicados.nuevo" "$estable/aplicados.txt"
    echo "BD devuelta a antes de $migrada. La que había está en .magents/${salvada#"$magents_carpeta"/}."
  fi
  magents_ok "Versión estable: $previa (antes, $en_uso) en $(direccion)"
}

estado() {
  local v en_uso
  en_uso="$(actual)"
  if [ -z "$en_uso" ]; then
    magents_aviso "AVISO: aún no se ha publicado ninguna versión."
  elif responde; then
    magents_ok "Estable en marcha: $(direccion)${puerto_https:+ y, con certificado propio, $(direccion https)}"
  else
    magents_aviso "AVISO: la versión estable $motivo."
  fi
  while IFS= read -r v; do
    if [ "$v" = "$en_uso" ]; then echo "* $v (en uso)"; else echo "  $v"; fi
  done < <(versiones)
  if [ -s "$estable/pendientes.txt" ]; then
    magents_aviso "AVISO: hay .sql sin aplicar en su BD (.magents/estable/pendientes.txt); los aplica la próxima publicación."
  fi
}

# Una línea para menu.sh. Usa el healthcheck en vez de responde(), que podría tardar segundos en cada repintado.
resumen() {
  local v ids situacion="" web=1
  magents_etiqueta "Estable"
  v="$(actual)"
  if ! command -v docker >/dev/null 2>&1; then
    magents_pintar 33 "desconocido, sin docker"
    web=0
  elif ! ids="$(compose ps -aq web 2>/dev/null)"; then
    magents_pintar 33 "desconocido, Docker no responde"
    web=0
  elif [ -z "$v" ]; then
    magents_pintar 33 "sin publicar"
    web=0
  else
    [ -z "$ids" ] || situacion="$(docker inspect -f '{{.State.Status}} {{if .State.Health}}{{.State.Health.Status}}{{end}}' "${ids%%$'\n'*}" 2>/dev/null || true)"
    case "$situacion" in
      "running unhealthy") magents_pintar 31 "no responde" ;;
      "running starting") magents_pintar 33 "arrancando" ;;
      running*) magents_pintar 32 "en marcha" ;;
      restarting*) magents_pintar 31 "no arranca, se reinicia sin parar" ;;
      *) magents_pintar 33 "parada"; web=0 ;;
    esac
  fi
  if [ "$web" = 1 ]; then
    printf ' '
    magents_pintar 36 "($(direccion)${puerto_https:+ · $(direccion https)})"
  fi
  # El nombre es AAAAMMDD-HHMMSS-NNNN.
  if [[ "$v" =~ ^([0-9]{4})([0-9]{2})([0-9]{2})-([0-9]{2})([0-9]{2})[0-9]{2}-([0-9]{4})$ ]]; then
    printf ' · '
    magents_pintar "$magents_gris" "versión ${BASH_REMATCH[6]} del ${BASH_REMATCH[1]}-${BASH_REMATCH[2]}-${BASH_REMATCH[3]} ${BASH_REMATCH[4]}:${BASH_REMATCH[5]}"
  fi
  echo
}

orden="${1:-estado}"
[ "$#" -eq 0 ] || shift
# Un --help de más no debe parar ni reiniciar nada.
if [[ "$orden" =~ ^(estado|resumen|iniciar|parar)$ ]] && [ "$#" -gt 0 ]; then
  magents_error "ERROR: «estable.sh $orden» no lleva argumentos. No se ha hecho nada."
  exit 1
fi

# Un solo cambio a la vez. Consultar no espera.
if [ "$orden" != estado ] && [ "$orden" != resumen ]; then
  exec 9>"$estable/.bloqueo"
  flock 9
fi

case "$orden" in
  publicar) publicar "$@" ;;
  volver) volver "$@" ;;
  estado) estado ;;
  resumen) resumen ;;
  iniciar)
    comprobar_docker
    preparar_carpetas
    compose up -d --build --wait --wait-timeout 900
    estado
    ;;
  parar)
    compose down
    magents_ok "Versión estable parada. Sus versiones y su BD se conservan."
    ;;
  *)
    magents_error "ERROR: uso: estable.sh publicar <NNNN> | volver [--con-bd] | estado | resumen | iniciar | parar"
    exit 1
    ;;
esac
