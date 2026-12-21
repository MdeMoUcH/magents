#!/usr/bin/env bash
# Pruebas de nueva-web-cfw.sh con un repositorio de CFW falso: sin red y sin Docker.
# Uso: ./nueva-web-cfw.test.sh
set -uo pipefail

magents="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
script="$magents/nueva-web-cfw.sh"
# Temporales en .magents/ del repositorio de magents (no se versiona), nunca fuera de él.
# Solo desde su sitio: copiada a otra carpeta, $magents dejaría de ser el repositorio.
if [ ! -f "$magents/install.sh" ] || [ ! -f "$magents/.claude/skills/magents-normas/limite-carpeta.cjs" ]; then
  echo "ERROR: ejecuta esta batería desde la raíz del repositorio de magents." >&2
  exit 1
fi
mkdir -p "$magents/.magents"
tmp="$(mktemp -d "$magents/.magents/prueba-nueva-web-XXXXXX")"
[ -n "${CONSERVAR:-}" ] || trap 'rm -rf "$tmp"' EXIT; echo "tmp: $tmp"
# Las webs de prueba quedan dentro del repositorio de magents: que git no lo tome por suyo.
export GIT_CEILING_DIRECTORIES="$tmp"

# Sin depender de la configuración de git del equipo ni de Docker.
export GIT_AUTHOR_NAME=prueba GIT_AUTHOR_EMAIL=prueba@example.invalid
export GIT_COMMITTER_NAME=prueba GIT_COMMITTER_EMAIL=prueba@example.invalid
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export NO_COLOR=1
mkdir -p "$tmp/bin"
printf '#!/bin/sh\nexit 1\n' > "$tmp/bin/docker"
chmod +x "$tmp/bin/docker"
export PATH="$tmp/bin:$PATH"

fallos=0
casos=0
ok() { casos=$((casos + 1)); }
mal() { casos=$((casos + 1)); fallos=$((fallos + 1)); echo "FALLA: $1"; }
comprobar() { if eval "$2"; then ok; else mal "$1"; fi; }

# Núcleo de 1.x: 200 líneas numeradas en Page.php.
nucleo_1x() {
  mkdir -p "$1/cfw/general/class"
  seq 1 200 | sed 's/^/linea /' > "$1/cfw/general/class/Page.php"
  echo '<?php // index 1.x' > "$1/index.php"
}

# CFW falso: c1 (1.x), c2 (cambia 20 líneas), 2.0.0 y 2.0.1.
cfw="$tmp/cfw"
mkdir -p "$cfw"
git -C "$cfw" init -q -b master
nucleo_1x "$cfw"
git -C "$cfw" add -A && git -C "$cfw" commit -q -m "CFW 1.x antiguo"
sed -i '1,20s/^linea/cambiada/' "$cfw/cfw/general/class/Page.php"
git -C "$cfw" add -A && git -C "$cfw" commit -q -m "CFW 1.x posterior"
sed -i '21,200s/^linea/nueva/' "$cfw/cfw/general/class/Page.php"
echo 2.0.0 > "$cfw/cfw/general/VERSION"
printf 'User-agent: *\nDisallow: /\n' > "$cfw/robots.txt.ejemplo"
git -C "$cfw" add -A && git -C "$cfw" commit -q -m "2.0.0" && git -C "$cfw" tag 2.0.0
echo 2.0.1 > "$cfw/cfw/general/VERSION"
git -C "$cfw" add -A && git -C "$cfw" commit -q -m "2.0.1" && git -C "$cfw" tag 2.0.1
# Etiqueta que no coincide con VERSION.
git -C "$cfw" tag 9.9.9

# Web antigua 1.x: el núcleo de c1 con una línea cambiada, secretos y subidas.
antigua="$tmp/antigua"
nucleo_1x "$antigua"
sed -i '5s/.*/cambio propio de la web/' "$antigua/cfw/general/class/Page.php"
cat > "$antigua/cfw/config.ini" <<'INI'
; configuración
[db]
db.host = localhost
db.pass = "secreto-real"
keywords = "uno, dos"
smtp_password = otra
api.key = abc
INI
mkdir -p "$antigua/cfw/specific/utils" "$antigua/uploads/fotos" "$antigua/.git"
echo '<?php $smtp_pass = "clave-smtp";' > "$antigua/cfw/specific/utils/functions.php"
mkdir -p "$antigua/cfw/general/orm"
echo '<?php $campos = array("pass" => "varchar");' > "$antigua/cfw/general/orm/Usuarios.php"
echo foto > "$antigua/uploads/fotos/a.jpg"
echo git > "$antigua/.git/HEAD"
printf 'CREATE TABLE t (id int);\n' | gzip > "$tmp/bd.sql.gz"

ejecutar() { "$script" "$@" > "$tmp/salida.txt" 2>&1; }

# 1. Web nueva, sin etiqueta: la más alta con VERSION correcta.
web="$tmp/web"
ejecutar "$web" --repo "$cfw" --etiqueta 2.0.1
estado=$?
comprobar "web nueva termina bien" '[ $estado -eq 0 ] && [ -f "$web/cfw/general/VERSION" ]'
comprobar "rama main" '[ "$(git -C "$web" branch --show-current)" = main ]'
comprobar "remoto cfw para traer" '[ "$(git -C "$web" remote get-url cfw)" = "$cfw" ]'
comprobar "push a cfw desactivado" '[ "$(git -C "$web" remote get-url --push cfw)" = no-push ]'
comprobar "sin origin si no se da" '! git -C "$web" remote get-url origin >/dev/null 2>&1'
comprobar "robots.txt desde el ejemplo" 'cmp -s "$web/robots.txt" "$web/robots.txt.ejemplo"'
comprobar "skill cfw instalada" '[ -f "$web/.claude/skills/cfw/SKILL.md" ]'
comprobar ".gitignore con .magents/" 'grep -qxF .magents/ "$web/.gitignore"'
comprobar "sin origen en web nueva" '[ ! -e "$web/.magents/origen" ]'
comprobar "nada confirmado por el script" '[ "$(git -C "$web" rev-list --count HEAD)" = 4 ]'
comprobar "pide confirmar .gitignore y robots.txt" 'grep "Revisa y confirma" "$tmp/salida.txt" | grep -q ".gitignore.*robots.txt"'

# 2. Sin etiqueta, toma la versión más alta (9.9.9 tiene VERSION 2.0.1: debe fallar y avisar).
ejecutar "$tmp/web-alta" --repo "$cfw"
estado=$?
comprobar "sin etiqueta toma la más alta y comprueba VERSION" '[ $estado -ne 0 ] && grep -q "VERSION dice «2.0.1» y la etiqueta es 9.9.9" "$tmp/salida.txt"'
git -C "$cfw" tag -d 9.9.9 >/dev/null
ejecutar "$tmp/web-ultima" --repo "$cfw" --origin https://example.invalid/web.git
comprobar "sin etiqueta: 2.0.1" '[ "$(cat "$tmp/web-ultima/cfw/general/VERSION" 2>/dev/null)" = 2.0.1 ]'
comprobar "origin añadido" '[ "$(git -C "$tmp/web-ultima" remote get-url origin)" = https://example.invalid/web.git ]'
comprobar "orden de push en el resumen" 'grep -q "push -u origin main" "$tmp/salida.txt"'
comprobar "aviso de push forzado en el resumen" 'grep -q "push -u --force origin main" "$tmp/salida.txt"'

# 2b. CFW que ya ignora .claude/ y .magents/: no hay nada que confirmar.
printf '.claude/\n.magents/\n' > "$cfw/.gitignore"
echo 2.0.2 > "$cfw/cfw/general/VERSION"
git -C "$cfw" add -A && git -C "$cfw" commit -q -m "2.0.2" && git -C "$cfw" tag 2.0.2
mkdir -p "$tmp/vacia" && echo '<?php' > "$tmp/vacia/index.php"
ejecutar "$tmp/web-limpia" --repo "$cfw" --etiqueta 2.0.2 --origen "$tmp/vacia"
comprobar "sin cambios, no pide confirmar" '[ -z "$(git -C "$tmp/web-limpia" status --porcelain)" ] && ! grep -q "Revisa y confirma" "$tmp/salida.txt"'

# 3. Migración desde 1.x.
mig="$tmp/mig"
ejecutar "$mig" --repo "$cfw" --etiqueta 2.0.0 --origen "$antigua" --volcado "$tmp/bd.sql.gz" --excluir uploads
estado=$?
comprobar "migración termina bien" '[ $estado -eq 0 ]'
copia="$mig/.magents/origen"
comprobar "origen copiado" '[ -f "$copia/cfw/general/class/Page.php" ]'
comprobar "sin .git en la copia" '[ ! -e "$copia/.git" ]'
comprobar "carpeta excluida" '[ ! -e "$copia/uploads" ]'
comprobar "db.pass cambiado" 'grep -qxF "db.pass = \"CAMBIADO-POR-MAGENTS\"" "$copia/cfw/config.ini"'
comprobar "smtp_password cambiado" 'grep -qxF "smtp_password = \"CAMBIADO-POR-MAGENTS\"" "$copia/cfw/config.ini"'
comprobar "api.key cambiado" 'grep -qxF "api.key = \"CAMBIADO-POR-MAGENTS\"" "$copia/cfw/config.ini"'
comprobar "keywords intacto" 'grep -qxF "keywords = \"uno, dos\"" "$copia/cfw/config.ini"'
comprobar "comentario y sección intactos" 'grep -qxF "; configuración" "$copia/cfw/config.ini" && grep -qxF "[db]" "$copia/cfw/config.ini"'
comprobar "original sin tocar" 'grep -q "secreto-real" "$antigua/cfw/config.ini"'
comprobar "aviso de PHP con contraseña" 'grep -q "cfw/specific/utils/functions.php" "$tmp/salida.txt"'
comprobar "volcado en bd-inicial" 'cmp -s "$mig/.magents/entorno/bd-inicial/10-volcado.sql.gz" "$tmp/bd.sql.gz"'
comprobar "dice que lleva CFW 1.x" 'grep -q "lleva CFW 1.x, con su núcleo integrado" "$tmp/salida.txt"'
comprobar "no busca el CFW antiguo" '[ ! -e "$mig/.magents/origen-cfw" ] && ! grep -q "historia de CFW" "$tmp/salida.txt"'
comprobar "sin aviso por el núcleo de CFW" '! grep -q "cfw/general/orm/Usuarios.php" "$tmp/salida.txt"'
comprobar "sin robots.txt en migración" '[ ! -e "$mig/robots.txt" ]'
comprobar "paso del inventario" 'grep -q "/tarea inventario" "$tmp/salida.txt"'

# 4. --con-secretos no cambia nada.
ejecutar "$tmp/mig-sec" --repo "$cfw" --etiqueta 2.0.0 --origen "$antigua" --con-secretos
comprobar "con secretos, sin cambiar" 'grep -q "secreto-real" "$tmp/mig-sec/.magents/origen/cfw/config.ini"'

# 5. Web sin framework.
plana="$tmp/plana"
mkdir -p "$plana" && echo '<?php echo 1;' > "$plana/index.php"
ejecutar "$tmp/mig-plana" --repo "$cfw" --etiqueta 2.0.0 --origen "$plana"
comprobar "sin framework: lo dice" 'grep -q "PHP sin framework" "$tmp/salida.txt"'

# 6. Errores antes de tocar nada.
mkdir -p "$tmp/llena" && touch "$tmp/llena/x"
ejecutar "$tmp/llena" --repo "$cfw" --etiqueta 2.0.0
estado=$?
comprobar "destino con contenido" '[ $estado -ne 0 ] && grep -q "ya existe" "$tmp/salida.txt" && [ "$(ls "$tmp/llena")" = x ]'
ejecutar "$tmp/e1" --repo "$cfw" --etiqueta 2.0
comprobar "etiqueta mal formada" 'grep -q "tres números" "$tmp/salida.txt" && [ ! -e "$tmp/e1" ]'
ejecutar "$tmp/e2" --repo "$cfw" --etiqueta 3.0.0
comprobar "etiqueta inexistente" 'grep -q "no se ha podido clonar" "$tmp/salida.txt"'
echo x > "$tmp/bd.txt"
ejecutar "$tmp/e3" --repo "$cfw" --etiqueta 2.0.0 --origen "$antigua" --volcado "$tmp/bd.txt"
comprobar "volcado con otra extensión" 'grep -q "debe ser .sql" "$tmp/salida.txt" && [ ! -e "$tmp/e3" ]'
ejecutar "$tmp/e4" --repo "$cfw" --etiqueta 2.0.0 --volcado "$tmp/bd.sql.gz"
comprobar "volcado sin origen" 'grep -q "solo valen con --origen" "$tmp/salida.txt" && [ ! -e "$tmp/e4" ]'
ejecutar "$tmp/e5" --repo "$cfw" --etiqueta 2.0.0 --origen "$antigua" --excluir ../x
comprobar "excluir con .." 'grep -q "sin «..»" "$tmp/salida.txt" && [ ! -e "$tmp/e5" ]'
ejecutar "$tmp/e6" --repo "$cfw" --origen "$tmp/no-existe"
comprobar "origen inexistente" 'grep -q "no existe la carpeta" "$tmp/salida.txt"'
ejecutar "$tmp/e7" --opcion-rara
comprobar "opción desconocida" 'grep -q "opción desconocida" "$tmp/salida.txt"'

echo "$casos casos, $fallos fallos"
[ "$fallos" -eq 0 ]
