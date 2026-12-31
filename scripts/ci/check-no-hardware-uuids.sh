#!/usr/bin/env bash
# Guard de privacidad: falla si la documentación pública contiene UUIDs reales
# de hardware/LUKS o rutas locales de dispositivos de bloque (`/dev/dm-N`).
# Permite placeholders (p. ej. <uuid-swap>, …) y el UUID cero.
set -euo pipefail
cd "$(dirname "$0")/../.."

uuid_re='[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}'
zero_uuid='00000000-0000-0000-0000-000000000000'
dm_re='/dev/dm-[0-9]+'

files=()
if [[ -f README.md ]]; then
  files+=(README.md)
fi

if [[ -d docs/public ]]; then
  while IFS= read -r -d '' file; do
    files+=("$file")
  done < <(find docs/public \
    \( -path 'docs/public/.git' \
      -o -path 'docs/public/docs/internal' \
      -o -path 'docs/public/modules/_hardware' \
      -o -path 'docs/public/audits' \) -prune -o \
    -type f -print0)
fi

failures=()
for file in "${files[@]}"; do
  while IFS= read -r match; do
    stripped="${match//$zero_uuid/}"
    if [[ "$stripped" =~ $uuid_re ]]; then
      failures+=("$match")
    fi
  done < <(grep -InHE "$uuid_re" "$file" || true)
  while IFS= read -r match; do
    failures+=("$match")
  done < <(grep -InHE "$dm_re" "$file" || true)
done

if ((${#failures[@]} > 0)); then
  echo "ERROR: detalles de hardware local detectados en documentación pública (UUID real o /dev/dm-N):" >&2
  printf '  %s\n' "${failures[@]}" >&2
  echo "Usa placeholders genéricos como /dev/mapper/luks-<uuid-swap>; los datos reales viven en docs/internal o en el hardware local." >&2
  exit 1
fi

echo "OK sin UUIDs de hardware reales ni rutas locales /dev/dm-N en README.md y docs/public"
