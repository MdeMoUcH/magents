#!/usr/bin/env bash
# Pruebas de copia-base.sh (la copia del código antes de cada tarea de /encargo), sobre repositorios git de prueba.
# Uso: ./copia-base.test.sh   (CONSERVAR=1 deja la carpeta temporal; SCRIPTS=<carpeta> prueba los scripts de otra carpeta)
# install.sh no lo deja en los proyectos.
set -uo pipefail

plantillas="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Temporales dentro del repositorio de magents, en .magents/ (no se versiona), como las demás baterías.
# Solo desde su sitio en el repositorio: copiada a otra carpeta, la ruta relativa saldría fuera.
raiz="$(cd "$plantillas/../../../../.." && pwd)"
if [ ! -f "$raiz/install.sh" ] || [ ! -f "$raiz/.claude/skills/php-preparacion/plantillas/scripts/copia-base.test.sh" ]; then
  echo "ERROR: ejecuta esta batería desde .claude/skills/php-preparacion/plantillas/scripts/ del repositorio de magents." >&2
  exit 1
fi
scripts="${SCRIPTS:-$plantillas}"
if [ ! -f "$scripts/copia-base.sh" ] || [ ! -f "$scripts/confirmar.sh" ]; then
  echo "ERROR: no están copia-base.sh y confirmar.sh en $scripts." >&2
  exit 1
fi
mkdir -p "$raiz/.magents"
tmp="$(mktemp -d "$raiz/.magents/prueba-copia-base-XXXXXX")"
# Sin carpeta temporal no se sigue: con $tmp vacío, las rutas irían a la raíz del sistema.
if [ -z "$tmp" ] || [ ! -d "$tmp" ]; then
  echo "ERROR: no se ha podido crear la carpeta temporal." >&2
  exit 1
fi
[ -n "${CONSERVAR:-}" ] || trap 'chmod -R u+rwX "$tmp" 2>/dev/null; rm -rf "$tmp"' EXIT
echo "tmp: $tmp"
export NO_COLOR=1
unset CLAUDECODE MAGENTS_CONFIRMADO
# Que git no suba más arriba de la carpeta temporal buscando un repositorio.
export GIT_CEILING_DIRECTORIES="$tmp"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=prueba GIT_AUTHOR_EMAIL=prueba@example.invalid GIT_COMMITTER_NAME=prueba GIT_COMMITTER_EMAIL=prueba@example.invalid

fallos=0
casos=0
mal() { fallos=$((fallos + 1)); echo "FALLA: $1"; }
comprobar() { casos=$((casos + 1)); eval "$2" || mal "$1"; }

n=0
# Crea un proyecto nuevo con su commit y la carpeta de la tarea 0001; deja en $p su ruta y en $s el script.
proyecto() {
  n=$((n + 1))
  p="$tmp/p$n"
  mkdir -p "$p/.magents/scripts" "$p/.magents/tareas/0001-prueba/informes" "$p/sub" "$p/ign" "$p/.claude"
  cp "$scripts/copia-base.sh" "$scripts/confirmar.sh" "$p/.magents/scripts/"
  s="$p/.magents/scripts/copia-base.sh"
  (
    cd "$p" || exit 1
    printf 'a\n' > a.php
    printf 'b\n' > sub/b.php
    printf 'con espacio\n' > 'sub/con espacio.php'
    printf 'acentos\n' > 'sub/canción ñ.php'
    printf '\000\001\002binario' > img.bin
    ln -s a.php enlace
    printf 'S=1\n' > .env
    printf 'S=2\n' > sub/.env.local
    printf 'clave\n' > certificado.pem
    printf 'clave\n' > privada.key
    printf 'i\n' > ign/i.txt
    printf 'ajuste\n' > .claude/settings.json
    printf 'ign/\n.magents/\n.env\n' > .gitignore
    git init -q
    git add -A
    git commit -qm inicial
    # Nuevo sin versionar: también cuenta.
    printf 'sin versionar\n' > nuevo-inicial.php
  )
}
ejecutar() { (cd "${DONDE:-$p}" && bash "$s" "$@") > "$tmp/salida" 2>&1; echo $? > "$tmp/codigo"; }
codigo() { [ "$(cat "$tmp/codigo")" = "$1" ]; }
salida_tiene() { grep -qF -- "$1" "$tmp/salida"; }
# Huella del proyecto (sin .git ni .magents): rutas, tipo, permisos, destino de los enlaces y contenido.
huella() {
  (cd "$p" && find . \( -path ./.git -o -path ./.magents \) -prune -o -print0 | sort -z |
    while IFS= read -r -d '' f; do
      if [ -L "$f" ]; then printf '%s L %s\n' "$f" "$(readlink "$f")"
      elif [ -d "$f" ]; then printf '%s D\n' "$f"
      else printf '%s F %s %s\n' "$f" "$(stat -c %a "$f")" "$(sha256sum < "$f" | cut -c1-16)"; fi
    done)
}
copia="base-0001"
informes() { echo "$p/.magents/tareas/0001-prueba/informes"; }

# --- Uso incorrecto
proyecto
for args in "" "guardar" "guardar 1" "guardar 00012" "guardar abcd" "copiar 0001" "guardar 0001 extra"; do
  # shellcheck disable=SC2086
  ejecutar $args
  comprobar "uso incorrecto «$args» sale con 1" 'codigo 1 && salida_tiene "Uso:"'
done
comprobar "con uso incorrecto no crea nada" '[ ! -e "$p/.magents/autopilot" ]'

# --- Sin repositorio git
mkdir -p "$tmp/sin-git/.magents/scripts"
cp "$scripts/copia-base.sh" "$scripts/confirmar.sh" "$tmp/sin-git/.magents/scripts/"
(cd "$tmp/sin-git" && bash .magents/scripts/copia-base.sh guardar 0001) > "$tmp/salida" 2>&1; echo $? > "$tmp/codigo"
comprobar "sin repositorio git sale con 1" 'codigo 1 && salida_tiene "no es un repositorio git"'

# --- Sin copia, todas las órdenes salvo guardar salen con 5
proyecto
for orden in cambios lista deshacer borrar; do
  ejecutar "$orden" 0001
  comprobar "$orden sin copia sale con 5" 'codigo 5 && salida_tiene "no existe la copia"'
done

# --- guardar
proyecto
objetos_antes="$(find "$p/.git/objects" -type f | wc -l)"
head_antes="$(git -C "$p" rev-parse HEAD)"
indice_antes="$(sha256sum < "$p/.git/index")"
ejecutar guardar 0001
c="$p/.magents/autopilot/$copia"
comprobar "guardar sale con 0" 'codigo 0 && salida_tiene "Copia de la tarea 0001 guardada"'
comprobar "copia los versionados" '[ -f "$c/a.php" ] && [ -f "$c/sub/b.php" ] && [ -f "$c/.gitignore" ]'
comprobar "copia nombres con espacios y acentos" '[ -f "$c/sub/con espacio.php" ] && [ -f "$c/sub/canción ñ.php" ]'
comprobar "copia lo nuevo sin versionar" '[ -f "$c/nuevo-inicial.php" ]'
comprobar "copia el binario igual" 'cmp -s "$c/img.bin" "$p/img.bin"'
comprobar "copia el enlace como enlace" '[ -L "$c/enlace" ] && [ "$(readlink "$c/enlace")" = a.php ]'
comprobar "no copia .env ni .env.*" '[ ! -e "$c/.env" ] && [ ! -e "$c/sub/.env.local" ]'
comprobar "no copia .pem ni .key" '[ ! -e "$c/certificado.pem" ] && [ ! -e "$c/privada.key" ]'
comprobar "no copia lo ignorado" '[ ! -e "$c/ign" ]'
comprobar "no copia .claude, .magents ni .git" '[ ! -e "$c/.claude" ] && [ ! -e "$c/.magents" ] && [ ! -e "$c/.git" ]'
comprobar "cuenta los archivos copiados" 'salida_tiene ": 8 archivos"'
comprobar "deja la lista de la copia" '[ "$(tr -cd "\0" < "$p/.magents/autopilot/$copia.lista" | wc -c)" = 8 ]'
comprobar "sin restos .parcial" '[ -z "$(find "$p/.magents/autopilot" -name "*.parcial")" ]'
comprobar "autopilot solo para el usuario (700)" '[ "$(stat -c %a "$p/.magents/autopilot")" = 700 ]'
comprobar "copia solo para el usuario (700)" '[ "$(stat -c %a "$c")" = 700 ]'
comprobar "guardar no crea objetos en git" '[ "$(find "$p/.git/objects" -type f | wc -l)" = "$objetos_antes" ]'
comprobar "guardar no mueve HEAD ni el índice" '[ "$(git -C "$p" rev-parse HEAD)" = "$head_antes" ] && [ "$(sha256sum < "$p/.git/index")" = "$indice_antes" ]'

printf 'cambiado\n' > "$p/a.php"
ejecutar guardar 0001
comprobar "guardar dos veces sale con 4" 'codigo 4 && salida_tiene "ya existe la copia"'
comprobar "la segunda vez no toca la copia" '[ "$(cat "$c/a.php")" = a ]'
printf 'a\n' > "$p/a.php"

# --- Sin cambios
ejecutar lista 0001
comprobar "lista sin cambios: vacía" 'codigo 0 && [ ! -s "$tmp/salida" ]'
ejecutar cambios 0001
comprobar "cambios sin cambios: diff vacío" 'codigo 0 && [ -f "$(informes)/cambios.diff" ] && [ ! -s "$(informes)/cambios.diff" ] && salida_tiene ": 0 archivos"'
ejecutar deshacer 0001
comprobar "deshacer sin cambios sale con 0 y atascada.diff vacío" 'codigo 0 && [ -f "$(informes)/atascada.diff" ] && [ ! -s "$(informes)/atascada.diff" ]'

# --- Con cambios de todo tipo
proyecto
ejecutar guardar 0001
c="$p/.magents/autopilot/$copia"
huella > "$tmp/huella-antes"
objetos_antes="$(find "$p/.git/objects" -type f | wc -l)"
indice_antes="$(sha256sum < "$p/.git/index")"
(
  cd "$p" || exit 1
  printf 'a2\n' > a.php
  rm sub/b.php
  printf 'nuevo\n' > nuevo.php
  mkdir -p nueva/carpeta && printf 'z\n' > nueva/carpeta/z.php
  chmod +x .gitignore
  printf 'espacio 2\n' > 'sub/con espacio.php'
  printf 'acentos 2\n' > 'sub/canción ñ.php'
  printf '\000\003binario2' > img.bin
  rm enlace && ln -s sub/b.php enlace
  # Lo que no cuenta: secretos, ignorado y .claude.
  printf 'S=cambiado\n' > .env
  printf 'nuevo secreto\n' > nuevo.key
  printf 'i2\n' > ign/i.txt
  printf 'otro\n' > .claude/settings.json
)
ejecutar lista 0001
sort "$tmp/salida" > "$tmp/lista"
printf '%s\n' .gitignore a.php enlace img.bin nueva/carpeta/z.php nuevo.php 'sub/b.php' 'sub/canción ñ.php' 'sub/con espacio.php' | sort > "$tmp/lista-esperada"
comprobar "lista da justo lo cambiado" 'codigo 0 && cmp -s "$tmp/lista" "$tmp/lista-esperada"'
comprobar "lista no incluye secretos, ignorado ni .claude" '! grep -qE "\.env|\.key|ign/|\.claude" "$tmp/lista"'

ejecutar cambios 0001
d="$(informes)/cambios.diff"
comprobar "cambios cuenta 9 archivos" 'codigo 0 && salida_tiene ": 9 archivos"'
comprobar "diff con rutas del proyecto, sin la copia" '! grep -q "autopilot" "$d" && grep -q "^diff --git a/a.php b/a.php$" "$d"'
comprobar "diff con el archivo nuevo" 'grep -q "^+++ b/nueva/carpeta/z.php$" "$d" && grep -q "^new file mode" "$d"'
comprobar "diff con el borrado" 'grep -q "^--- a/sub/b.php$" "$d" && grep -q "^deleted file mode" "$d"'
comprobar "diff con el cambio de permisos" 'grep -q "^new mode 100755$" "$d"'
comprobar "diff con nombres con espacios y acentos" 'grep -qF "a/sub/con espacio.php" "$d" && grep -qF "a/sub/canción ñ.php" "$d"'
comprobar "diff binario aplicable" 'grep -q "GIT binary patch" "$d"'
comprobar "diff con el enlace" 'grep -q "^+sub/b.php" "$d"'
comprobar "diff sin secretos, ignorado ni .claude" '! grep -qE "S=cambiado|nuevo secreto|^\+i2|^\+otro" "$d"'
comprobar "el diff se aplica al revés sobre el proyecto" '(cd "$p" && git apply --check -R "$d")'
# El diff también se aplica hacia delante sobre la copia de base: así se haría un commit por tarea.
rm -rf "$tmp/aplicar" && cp -a "$c" "$tmp/aplicar"
comprobar "el diff se aplica sobre la copia de base" '(cd "$tmp/aplicar" && git apply "$d") 2>/dev/null'
comprobar "aplicado, da el contenido nuevo" '[ "$(cat "$tmp/aplicar/a.php")" = a2 ] && [ ! -e "$tmp/aplicar/sub/b.php" ] && cmp -s "$tmp/aplicar/img.bin" "$p/img.bin" && [ "$(readlink "$tmp/aplicar/enlace")" = sub/b.php ]'

cp "$d" "$tmp/cambios-guardado"
ejecutar deshacer 0001
comprobar "deshacer sale con 0" 'codigo 0 && salida_tiene "Código devuelto"'
comprobar "atascada.diff igual a cambios.diff" 'cmp -s "$(informes)/atascada.diff" "$tmp/cambios-guardado"'
huella > "$tmp/huella-despues"
# Lo que no cuenta se queda como lo dejó la tarea: se quita de la comparación.
grep -vE '^\./(\.env|nuevo\.key|ign/i\.txt|\.claude/settings\.json) ' "$tmp/huella-antes" > "$tmp/ha"
grep -vE '^\./(\.env|nuevo\.key|ign/i\.txt|\.claude/settings\.json) ' "$tmp/huella-despues" > "$tmp/hd"
comprobar "deshacer deja el código como en la copia" 'cmp -s "$tmp/ha" "$tmp/hd"'
comprobar "deshacer borra las carpetas nuevas vacías" '[ ! -e "$p/nueva" ]'
comprobar "deshacer no toca los secretos" '[ "$(cat "$p/.env")" = S=cambiado ] && [ -f "$p/nuevo.key" ]'
comprobar "deshacer no toca lo ignorado ni .claude" '[ "$(cat "$p/ign/i.txt")" = i2 ] && [ "$(cat "$p/.claude/settings.json")" = otro ]'
comprobar "tras deshacer, lista vacía" '(cd "$p" && bash "$s" lista 0001) | { ! grep -q .; }'
comprobar "nada escribe en git" '[ "$(find "$p/.git/objects" -type f | wc -l)" = "$objetos_antes" ] && [ "$(sha256sum < "$p/.git/index")" = "$indice_antes" ] && [ "$(git -C "$p" rev-list --all | wc -l)" = 1 ] && [ -z "$(git -C "$p" stash list)" ]'
# git status va después: refresca el índice.
comprobar "tras deshacer, git solo ve lo de antes y lo que no cuenta" '[ "$(git -C "$p" status --porcelain | grep -vE "nuevo\.key|\.claude/" )" = "?? nuevo-inicial.php" ]'

# --- Archivo que pasa a ser carpeta y carpeta que pasa a ser archivo
proyecto
ejecutar guardar 0001
huella > "$tmp/huella-antes"
(
  cd "$p" || exit 1
  rm a.php && mkdir a.php && printf 'dentro\n' > a.php/x.php
  rm -r sub && printf 'ahora archivo\n' > sub
)
ejecutar lista 0001
comprobar "lista con el cambio de tipo" 'grep -qx "a.php" "$tmp/salida" && grep -qx "a.php/x.php" "$tmp/salida" && grep -qx "sub" "$tmp/salida" && grep -qx "sub/b.php" "$tmp/salida"'
ejecutar cambios 0001
comprobar "cambios con el cambio de tipo" 'codigo 0 && (cd "$p" && git apply --check -R "$(informes)/cambios.diff")'
ejecutar deshacer 0001
huella > "$tmp/huella-despues"
# sub/.env.local se borró con la carpeta: es un secreto, no está en la copia y no se devuelve.
comprobar "deshacer devuelve el archivo y la carpeta" 'codigo 0 && cmp -s <(grep -v "/\.env\.local " "$tmp/huella-antes") "$tmp/huella-despues"'
comprobar "no se inventa el secreto borrado" '[ ! -e "$p/sub/.env.local" ]'

# Carpeta con algo que no es de la tarea (ignorado): no se puede devolver el archivo, lo dice y sale con 1.
proyecto
ejecutar guardar 0001
(cd "$p" && rm sub/b.php && mkdir -p sub/b.php && printf 'g\n' > sub/b.php/.env)
ejecutar deshacer 0001
comprobar "carpeta con secretos: sale con 1 y lo dice" 'codigo 1 && salida_tiene "es ahora una carpeta" && salida_tiene "1 rutas sin devolver"'
comprobar "carpeta con secretos: no la toca" '[ -f "$p/sub/b.php/.env" ]'
comprobar "carpeta con secretos: deja atascada.diff" '[ -s "$(informes)/atascada.diff" ]'

# --- Fallo a media copia
proyecto
if [ "$(id -u)" != 0 ]; then
  chmod 000 "$p/sub/b.php"
  ejecutar guardar 0001
  comprobar "fallo a media copia: sale con error" '! codigo 0'
  comprobar "fallo a media copia: no deja copia" '[ ! -e "$p/.magents/autopilot/$copia" ] && [ ! -e "$p/.magents/autopilot/$copia.lista" ]'
  chmod 644 "$p/sub/b.php"
  ejecutar guardar 0001
  comprobar "tras el fallo se puede guardar" 'codigo 0 && [ -f "$p/.magents/autopilot/$copia/sub/b.php" ] && [ -z "$(find "$p/.magents/autopilot" -name "*.parcial")" ]'
else
  echo "AVISO: como root no se puede simular un archivo ilegible; se omiten 3 casos."
fi

# --- Carpeta de la tarea
proyecto
ejecutar guardar 0001
rm -r "$p/.magents/tareas/0001-prueba"
ejecutar cambios 0001
comprobar "cambios sin carpeta de la tarea sale con 1" 'codigo 1 && salida_tiene "no hay una sola carpeta"'
mkdir -p "$p/.magents/tareas/0001-a/informes" "$p/.magents/tareas/0001-b/informes"
ejecutar deshacer 0001
comprobar "deshacer con dos carpetas de la tarea sale con 1" 'codigo 1 && salida_tiene "no hay una sola carpeta"'
printf 'cambiado\n' > "$p/a.php"
comprobar "sin carpeta válida no deshace nada" '[ "$(cat "$p/a.php")" = cambiado ]'

# --- Desde otra carpeta, y borrar
proyecto
DONDE="$p/sub" ejecutar guardar 0001
comprobar "funciona lanzado desde una subcarpeta" 'codigo 0 && [ -f "$p/.magents/autopilot/$copia/a.php" ]'
printf 'x\n' > "$p/a.php"
DONDE="$tmp" ejecutar lista 0001
comprobar "funciona lanzado desde fuera del proyecto" 'codigo 0 && grep -qx a.php "$tmp/salida"'
ejecutar borrar 0001
comprobar "borrar quita la copia y su lista" 'codigo 0 && [ ! -e "$p/.magents/autopilot/$copia" ] && [ ! -e "$p/.magents/autopilot/$copia.lista" ]'
comprobar "borrar no toca el proyecto" '[ "$(cat "$p/a.php")" = x ]'
ejecutar guardar 0001
comprobar "tras borrar se puede guardar otra vez" 'codigo 0'
ejecutar guardar 0002
comprobar "copias de tareas distintas conviven" 'codigo 0 && [ -d "$p/.magents/autopilot/base-0001" ] && [ -d "$p/.magents/autopilot/base-0002" ]'

echo
if [ "$fallos" -eq 0 ]; then
  echo "$casos casos correctos."
else
  echo "$fallos de $casos casos fallan."
  exit 1
fi
