#!/usr/bin/env bash
# Para el entorno local de pruebas. Conserva los datos de la BD.
# menu: confirmar-si-en-marcha: Elimina los contenedores: se pierden sus logs y temporales. La BD se conserva.
# Uso: parar.sh   (sin argumentos)
set -euo pipefail
# Antes de nada: un --help de más no debe parar el entorno.
if [ "$#" -gt 0 ]; then
  echo "Uso: parar.sh, sin argumentos. No se ha hecho nada." >&2
  exit 1
fi
source "$(dirname "${BASH_SOURCE[0]}")/confirmar.sh"
magents_confirmar "${BASH_SOURCE[0]}"
cd "$(dirname "${BASH_SOURCE[0]}")/../entorno"

docker compose down --remove-orphans
magents_ok "Entorno parado."
