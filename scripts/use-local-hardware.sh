#!/usr/bin/env bash
# Instala hardware real generado por nixos-generate-config en un host sin
# publicarlo: valida el host contra el flake, comprueba el origen, copia el
# archivo a modules/_hardware/<host>.nix y lo marca skip-worktree para que git
# conserve la plantilla pública en el índice.
#
# Uso: ./scripts/use-local-hardware.sh [--allow-real-hardware] <host> <archivo-hardware.nix>
set -euo pipefail

usage() {
  cat <<'EOF'
Uso: use-local-hardware.sh [--allow-real-hardware] <host> <archivo-hardware.nix>

  <host>                  Nombre del host en nixosConfigurations del flake.
  <archivo-hardware.nix>  Hardware generado por nixos-generate-config.
  --allow-real-hardware   Confirma que el origen contiene UUIDs reales y que
                          este hardware local NO se va a commitear.
EOF
}

die() {
  echo "ERROR: $*" >&2
  exit 1
}

allow_real_hardware=0
while (($# > 0)); do
  case "$1" in
    --allow-real-hardware)
      allow_real_hardware=1
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    --)
      shift
      break
      ;;
    -*)
      usage >&2
      die "Opción desconocida: $1"
      ;;
    *)
      break
      ;;
  esac
done

if (($# != 2)); then
  usage >&2
  echo "ERROR: se esperaban <host> y <archivo-hardware.nix>." >&2
  exit 2
fi

host="$1"
src="$2"
repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
rel_dest="modules/_hardware/${host}.nix"
dest="$repo_root/$rel_dest"

if [[ ! "$host" =~ ^[A-Za-z0-9][A-Za-z0-9_-]*$ ]]; then
  die "Nombre de host inválido: $host"
fi

# Validación del host contra el flake (lista de hosts sin hardcodear y sin
# evaluar la configuración hardware local de cada host).
if ! hosts_json="$(cd "$repo_root" && nix eval --json .#nixosConfigurations --apply 'builtins.attrNames' 2>/dev/null)"; then
  die "No se pudo evaluar la lista de hosts del flake (nixosConfigurations)"
fi
if [[ "$hosts_json" != *"\"${host}\""* ]]; then
  die "Host desconocido en el flake (nixosConfigurations): $host"
fi

if [[ ! -f "$src" || ! -r "$src" ]]; then
  die "No existe o no se puede leer el archivo de hardware: $src"
fi

if ! grep -Eq '(^|[^[:alnum:]_])(fileSystems|boot)([^[:alnum:]_]|$)' "$src"; then
  die "El archivo origen no parece una configuración de hardware NixOS (se esperaba 'fileSystems' o 'boot'): $src"
fi

uuid_re='[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}'
zero_uuid='00000000-0000-0000-0000-000000000000'

mapfile -t real_uuids < <(
  grep -Eio "$uuid_re" "$src" 2>/dev/null \
    | tr '[:upper:]' '[:lower:]' \
    | grep -Fvx "$zero_uuid" \
    | sort -u || true
)

if ((${#real_uuids[@]} > 0)); then
  if ((allow_real_hardware == 0)); then
    die "El origen contiene ${#real_uuids[@]} UUID(s) reales de hardware/LUKS. Este script instala hardware real y local en $rel_dest; si confirmas que NO se commiteará, repite con --allow-real-hardware."
  fi
  echo "AVISO: instalando hardware con ${#real_uuids[@]} UUID(s) reales (confirmado con --allow-real-hardware); no hagas commit de $rel_dest." >&2
fi

content="$(<"$src")"
swap_nonempty_re='swapDevices[[:space:]]*=[[:space:]]*\[[[:space:]]*[^][:space:]]'
btrfs_re='fsType[[:space:]]*=[[:space:]]*"btrfs"'
resume_re='boot\.resumeDevice[[:space:]]*=[[:space:]]*"[^"]+"'

has_swap=0
has_btrfs=0
has_resume=0
if [[ "$content" =~ $swap_nonempty_re ]]; then
  has_swap=1
fi
if [[ "$content" =~ $btrfs_re ]]; then
  has_btrfs=1
fi
if [[ "$content" =~ $resume_re ]]; then
  has_resume=1
fi

if (((has_swap == 1 || has_btrfs == 1) && has_resume == 0)); then
  echo "WARNING: el origen define swapDevices no vacío o fsType btrfs pero no boot.resumeDevice; la hibernación (power-hibernation) lo requiere." >&2
  echo "WARNING: añade boot.resumeDevice (p. ej. \"/dev/mapper/luks-<swap>\") y, para swapfile Btrfs, boot.kernelParams = [ \"resume_offset=<n>\" ] (n = btrfs inspect-internal map-swapfile -r /swap/swapfile)." >&2
fi
if [[ "$content" == *"/swap/swapfile"* ]] && [[ ! "$content" =~ resume_offset= ]]; then
  echo "WARNING: swapfile Btrfs detectado sin resume_offset en boot.kernelParams; la hibernación requiere resume_offset." >&2
fi

if ! git -C "$repo_root" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  die "El repositorio no es un árbol de trabajo git: $repo_root"
fi
if ! git -C "$repo_root" ls-files --error-unmatch -- "$rel_dest" >/dev/null 2>&1; then
  die "No existe el archivo rastreado esperado: $rel_dest"
fi
if [[ ! -f "$dest" ]]; then
  die "No existe el archivo esperado: $dest"
fi

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT
backup="$tmp_dir/contenido-previo.nix"
cp -- "$dest" "$backup"

cp -- "$src" "$dest"

if ! git -C "$repo_root" update-index --skip-worktree -- "$rel_dest"; then
  cp -- "$backup" "$dest"
  die "No se pudo activar skip-worktree en $rel_dest; se restauró el contenido previo."
fi

status_line="$(git -C "$repo_root" ls-files -v -- "$rel_dest")"
if [[ "${status_line:0:1}" != "S" ]]; then
  cp -- "$backup" "$dest"
  git -C "$repo_root" update-index --no-skip-worktree -- "$rel_dest" >/dev/null 2>&1 || true
  die "skip-worktree no quedó activo en $rel_dest (git ls-files -v: '${status_line}'); se restauró el contenido previo."
fi

echo "Hardware local instalado en $dest"
echo "Índice git: $rel_dest marcado como skip-worktree (plantilla pública conservada)."
echo "NO ejecutes 'git add -f' sobre $rel_dest: publicaría hardware/UUIDs reales."
echo "Antes de 'git pull', 'git merge', 'git checkout' o 'git reset' que toquen modules/_hardware, haz respaldo del hardware local y restáuralo después con este script."
