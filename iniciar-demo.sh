#!/usr/bin/env bash
set -euo pipefail

puerto=${1-8094}
if (( $# > 1 )) || [[ ! $puerto =~ ^[0-9]+$ ]]; then
  printf 'Uso: iniciar-demo.sh [puerto decimal entre 1 y 65535]\n' >&2
  exit 2
fi
# Quitar ceros evita interpretar octal y limita el tamaño antes de comparar.
puerto=${puerto#"${puerto%%[!0]*}"}
if [[ -z $puerto || ${#puerto} -gt 5 ]] || (( puerto < 1 || puerto > 65535 )); then
  printf 'Uso: iniciar-demo.sh [puerto decimal entre 1 y 65535]\n' >&2
  exit 2
fi
if ! command -v swipl >/dev/null 2>&1; then
  printf 'Error: se necesita swipl en PATH.\n' >&2
  exit 1
fi
if ! command -v sync >/dev/null 2>&1 || ! sync --version 2>/dev/null | { IFS= read -r linea; [[ $linea == *'GNU coreutils'* ]]; }; then
  printf 'Error: se necesita GNU sync en PATH.\n' >&2
  exit 1
fi
raiz=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
directorio=$(mktemp -d)
base="$directorio/red-profesor.db"
swipl -q -s "$raiz/scripts/poblar_red.pl" -- --salida "$base"
exec swipl -q -s "$raiz/scripts/iniciar_demo.pl" -- "$puerto" "$base"
