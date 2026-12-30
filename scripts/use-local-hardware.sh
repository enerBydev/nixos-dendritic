#!/usr/bin/env bash
# Instala hardware real generado por nixos-generate-config en un host sin
# publicarlo: copia el archivo a modules/_hardware/<host>.nix y lo marca
# skip-worktree para que git conserve la plantilla pública en el índice.
#
# Uso: ./scripts/use-local-hardware.sh <host> <archivo-hardware.nix>
set -euo pipefail

host="${1:?Uso: $0 <host> <archivo-hardware.nix>}"
src="${2:?Uso: $0 <host> <archivo-hardware.nix>}"
repo_root="$(cd "$(dirname "$0")/.." && pwd)"
dest="$repo_root/modules/_hardware/${host}.nix"

case "$host" in
  enerbypc|enerbydev|enerbywork|enerbyserver|enerbyservice) ;;
  *)
    echo "Host desconocido: $host" >&2
    exit 1
    ;;
esac

if [ ! -f "$src" ]; then
  echo "No existe el archivo de hardware: $src" >&2
  exit 1
fi

if [ ! -f "$dest" ]; then
  echo "No existe la plantilla esperada: $dest" >&2
  exit 1
fi

cp "$src" "$dest"
if git -C "$repo_root" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  git -C "$repo_root" update-index --skip-worktree "modules/_hardware/${host}.nix" 2>/dev/null || \
    echo "Aviso: no se pudo marcar skip-worktree (¿archivo aún no rastreado?)." >&2
fi

echo "Hardware local instalado en $dest"
echo "El índice git conserva la plantilla pública; no ejecutes 'git add -f' sobre este archivo."
