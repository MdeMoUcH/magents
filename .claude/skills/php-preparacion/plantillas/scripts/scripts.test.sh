#!/usr/bin/env bash
# Pruebas de copiar-revision.sh y de los argumentos desconocidos de los demás scripts, con docker simulado.
# Uso: ./scripts.test.sh   (CONSERVAR=1 deja la carpeta temporal)
# install.sh no lo deja en los proyectos.
set -uo pipefail

plantillas="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
raiz="$(cd "$plantillas/../../../../.." && pwd)"
# Copiada a otra carpeta, la ruta relativa saldría fuera del repositorio.
if [ ! -f "$raiz/install.sh" ] || [ ! -f "$raiz/.claude/skills/php-preparacion/plantillas/scripts/scripts.test.sh" ]; then
  echo "ERROR: ejecuta esta batería desde .claude/skills/php-preparacion/plantillas/scripts/ del repositorio de magents." >&2
  exit 1
fi
mkdir -p "$raiz/.magents"
tmp="$(mktemp -d "$raiz/.magents/prueba-scripts-XXXXXX")"
if [ -z "$tmp" ] || [ ! -d "$tmp" ]; then
  echo "ERROR: no se ha podido crear la carpeta temporal." >&2
  exit 1
fi
[ -n "${CONSERVAR:-}" ] || trap 'rm -rf "$tmp"' EXIT
export NO_COLOR=1 GIT_CEILING_DIRECTORIES="$tmp" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=prueba GIT_AUTHOR_EMAIL=prueba@example.invalid GIT_COMMITTER_NAME=prueba GIT_COMMITTER_EMAIL=prueba@example.invalid
unset CLAUDECODE MAGENTS_CONFIRMADO

fallos=0
casos=0
comprobar() { casos=$((casos + 1)); eval "$2" || { fallos=$((fallos + 1)); echo "FALLA: $1"; }; }

# docker simulado: anota cada llamada y no hace nada.
mkdir -p "$tmp/bin"
printf '#!/bin/sh\necho "$*" >> "%s/docker.log"\n' "$tmp" > "$tmp/bin/docker"
chmod +x "$tmp/bin/docker"
export PATH="$tmp/bin:$PATH"

p="$tmp/web"
s="$p/.magents/scripts"
mkdir -p "$s" "$p/.magents/entorno" "$p/.magents/estable" "$tmp/magents/.claude"
for nombre in confirmar iniciar parar bd-comun reiniciar-bd guardar-bd estable copiar-revision; do
  cp "$plantillas/$nombre.sh" "$s/"
done
echo "$tmp/magents" > "$s/.ruta-magents"
printf 'services:\n  web:\n    ports:\n      - "127.0.0.1:8999:80"\n' > "$p/.magents/entorno/compose.yml"
cp "$p/.magents/entorno/compose.yml" "$p/.magents/estable/compose.yml"

# Uso: rechaza <script> <argumentos>. Sale con error y no llama a docker.
rechaza() {
  rm -f "$tmp/docker.log"
  bash "$s/$1" "${@:2}" < /dev/null > "$tmp/salida" 2>&1
  codigo=$?
  comprobar "$*: sale con error" '[ "$codigo" -ne 0 ]'
  comprobar "$*: no llama a docker" '[ ! -e "$tmp/docker.log" ]'
}
rechaza iniciar.sh --help
rechaza iniciar.sh x
rechaza parar.sh --help
rechaza reiniciar-bd.sh --help
rechaza reiniciar-bd.sh --sin-copia x
rechaza guardar-bd.sh --help
rechaza estable.sh parar --help
rechaza estable.sh iniciar --help
rechaza copiar-revision.sh --help
rm -f "$tmp/docker.log"
bash "$s/parar.sh" < /dev/null > /dev/null 2>&1
comprobar "parar.sh sin argumentos sigue parando" 'grep -q "compose down" "$tmp/docker.log"'

# Dos tareas normales (0001, 0005), un encargo sin commits entre medias (0002 a 0004) y una sin base ni diff (0006).
tarea() {
  mkdir -p "$p/.magents/tareas/$1/informes"
  printf '## Commit base\n\n%s\n' "$2" > "$p/.magents/tareas/$1/informes/estado.md"
}
g() { git -C "$p" "$@" > /dev/null 2>&1; }
g init -b main
printf '.magents/\n' > "$p/.gitignore"
echo uno > "$p/a.php"
g add -A; g commit -m 1
base1="$(git -C "$p" rev-parse HEAD)"
echo dos > "$p/a.php"
g commit -am 2
base2="$(git -C "$p" rev-parse HEAD)"
echo tres > "$p/a.php"
g commit -am 3
base3="$(git -C "$p" rev-parse HEAD)"
echo nuevo > "$p/nuevo.php"
tarea 0001-normal "$base1"
tarea 0002-encargo "$base2"; echo 'cambio de 0002' > "$p/.magents/tareas/0002-encargo/informes/cambios.diff"
tarea 0003-encargo '(sin repositorio)'; echo 'cambio de 0003' > "$p/.magents/tareas/0003-encargo/informes/cambios.diff"
tarea 0004-encargo "$base2"; : > "$p/.magents/tareas/0004-encargo/informes/cambios.diff"
tarea 0005-ultima "$base3"
tarea 0006-sin-base '(ninguna)'
bash "$s/copiar-revision.sh" < /dev/null > "$tmp/salida" 2>&1
codigo=$?
d="$tmp/magents/.magents/revision/web/diffs"
comprobar "copiar-revision termina bien" '[ "$codigo" -eq 0 ]'
comprobar "la normal va de su base a la siguiente" 'grep -q "^+dos" "$d/0001-normal.diff" && ! grep -q "^+tres" "$d/0001-normal.diff"'
comprobar "la del encargo usa cambios.diff" 'grep -qx "cambio de 0002" "$d/0002-encargo.diff"'
comprobar "también sin commit base" 'grep -qx "cambio de 0003" "$d/0003-encargo.diff"'
comprobar "avisa si cambios.diff está vacío" 'grep -q "diff vacío en 0004-encargo" "$tmp/salida"'
comprobar "la última incluye lo nuevo sin seguimiento" 'grep -q "nuevo.php" "$d/0005-ultima.diff"'
comprobar "sin base ni cambios.diff, avisa y no genera" 'grep -q "sin commit base válido en 0006" "$tmp/salida" && [ ! -e "$d/0006-sin-base.diff" ]'
bash "$s/copiar-revision.sh" --sin-diff < /dev/null > /dev/null 2>&1
comprobar "--sin-diff borra los anteriores" '[ ! -e "$d" ]'

# --- Cargador de threejs, con un three.js de mentira.
t="$tmp/tres"
v="$t/js/vendor/three/0.1.0"
mkdir -p "$v/build" "$v/examples/jsm" "$t/sub"
cat > "$v/build/three.module.js" <<'FIN'
export const REVISION = '1';
export class WebGLRenderer { constructor() { throw new Error('el de verdad'); } }
FIN
echo "import { REVISION } from 'three'; export const extra = 'extra' + REVISION;" > "$v/examples/jsm/e.js"
cat > "$t/js/escena.js" <<'FIN'
import { WebGLRenderer } from 'three';
import { extra } from 'three/addons/e.js';
export function crear(c, fuga) {
	if (!document.createElement('canvas').getContext('webgl2')) return { renderer: null };
	const renderer = new WebGLRenderer(), f = () => {};
	const g = Object.assign(new EventTarget(), { attributes: { position: { count: 6 } } });
	const malla = { isMesh: true, geometry: g, material: {}, layers: { test: () => true } };
	const escena = { updateMatrixWorld() {}, traverseVisible: h => h(malla) };
	window.addEventListener('resize', f);
	renderer.setAnimationLoop(() => renderer.render(escena));
	return { renderer, extra, destruir() { if (!fuga) { window.removeEventListener('resize', f); g.dispatchEvent(new Event('dispose')); } renderer.dispose(); } };
}
FIN
cat > "$t/p.mjs" <<'FIN'
const { crear } = await import('./js/escena.js');
for (const fuga of [false, true]) {
	const e = crear(document.body, fuga);
	if (!e.renderer) { console.log('sin webgl'); break; }
	magents.fotograma();
	const antes = [e.extra, e.renderer.info.render.triangles, e.renderer.info.memory.geometries, magents.escuchas().length, magents.animando()];
	e.destruir();
	console.log(...antes, '|', e.renderer.info.memory.geometries, magents.escuchas().length, magents.animando());
}
FIN
cargador="$raiz/.claude/skills/threejs/herramientas/cargador.mjs"
cargar() { salida="$(cd "$1" && node --import "$cargador" "$t/p.mjs" 2>&1)"; codigo=$?; }
cargar "$t"
comprobar "cargador: escena limpia y con fuga" '[ "$salida" = "extra1 2 1 1 1 | 0 0 0
extra1 2 1 1 1 | 1 1 0" ]'
salida="$(cd "$t" && SIN_WEBGL=1 node --import "$cargador" p.mjs 2>&1)"
comprobar "cargador: sin WebGL" '[ "$salida" = "sin webgl" ]'
cargar "$t/sub"
comprobar "cargador: avisa si no hay copia de three.js" '[ "$codigo" -eq 1 ] && [[ "$salida" == *"una sola copia"* ]]'

# --- Lo que las skills citan de .claude/skills/ existe en un proyecto instalado.
q="$tmp/instalado"
mkdir "$q"
bash "$raiz/install.sh" "$q" < /dev/null > /dev/null 2>&1
while IFS= read -r ruta; do
  comprobar "existe en un proyecto: $ruta" '[ -e "$q/$ruta" ]'
done < <(grep -rhoE '\.claude/skills/[a-z-]+/[A-Za-z0-9_./-]*[a-z]' "$q/.claude/skills" --include='*.md' | grep -v '/cfw/' | sort -u)

echo
if [ "$fallos" -eq 0 ]; then
  echo "$casos casos correctos."
else
  echo "$fallos de $casos casos fallan."
  exit 1
fi
