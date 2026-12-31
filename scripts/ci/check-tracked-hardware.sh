#!/usr/bin/env bash
# Guard de privacidad sobre el ÍNDICE git: falla si el contenido rastreado
# (stageado) de modules/_hardware/*.nix contiene UUIDs reales de hardware/LUKS.
# No inspecciona el working tree, de modo que el hardware real local marcado
# con skip-worktree no rompe el check; un `git add -f` staged sí falla.
set -euo pipefail
cd "$(dirname "$0")/../.."

uuid_re='[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}'
zero_uuid='00000000-0000-0000-0000-000000000000'

if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  echo "ERROR: check-tracked-hardware.sh requiere un repositorio git para leer el índice." >&2
  exit 1
fi

failures=()
checked=0

while IFS= read -r -d '' entry; do
  meta="${entry%%$'\t'*}"
  path="${entry#*$'\t'}"
  read -r _mode oid _stage <<<"$meta"
  checked=$((checked + 1))
  if ! blob="$(git cat-file blob "$oid")"; then
    echo "ERROR: no se pudo leer el blob $oid de $path en el índice git." >&2
    exit 1
  fi
  line_no=0
  while IFS= read -r line || [[ -n "$line" ]]; do
    line_no=$((line_no + 1))
    stripped="${line//$zero_uuid/}"
    if [[ "$stripped" =~ $uuid_re ]]; then
      failures+=("$path:$line_no")
    fi
  done <<<"$blob"
done < <(git ls-files -s -z -- ':(glob)modules/_hardware/*.nix')

if ((${#failures[@]} > 0)); then
  echo "ERROR: UUID real de hardware/LUKS en contenido rastreado del índice de modules/_hardware/:" >&2
  printf '  %s\n' "${failures[@]}" >&2
  echo "No hagas 'git add -f' del hardware local; restaura la plantilla pública en el índice y conserva el hardware real sólo en el working tree con skip-worktree." >&2
  exit 1
fi

echo "OK sin UUIDs de hardware reales en el índice git de modules/_hardware/*.nix (${checked} archivos rastreados)"
