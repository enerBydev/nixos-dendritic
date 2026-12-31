#!/usr/bin/env bash
# Valida que las plantillas Btrfs de los hosts conservan sus opciones de
# montaje en evaluación. NixOS añade `x-initrd.mount` con prioridad normal a
# `/` y `/nix` (necesarios para arrancar); si las plantillas usasen
# `lib.mkDefault` en `options`, esas opciones se perderían al fusionar listas.
#
# En el checkout local principal, `modules/_hardware/<host>.nix` puede tener
# hardware real marcado con `skip-worktree`; en ese caso se omite el host con
# un WARNING y se validan los demás. En CI (sin skip-worktree) se validan todos.
set -euo pipefail
cd "$(dirname "$0")/../.."

btrfs_hosts=(enerbypc enerbydev enerbywork enerbyserver)
failures=0
checked=0

die() {
  echo "ERROR: $*" >&2
  exit 1
}

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "Falta '$1' en PATH; ejecuta este check dentro de 'nix develop'."
}

require_cmd nix
require_cmd jq

has_skip_worktree() {
  local host="$1"
  local path="modules/_hardware/${host}.nix"
  local tags tag
  [[ -f "$path" ]] || return 1
  tags="$(git ls-files -v -- "$path" 2>/dev/null || true)"
  [[ -n "$tags" ]] || return 1
  read -r tag _ <<<"$tags"
  # `git ls-files -v`: S = skip-worktree (hardware local no rastreado).
  [[ "$tag" == "S" ]]
}

check_options() {
  local host="$1" json="$2" mount="$3"
  shift 3
  local opt missing=()
  for opt in "$@"; do
    if ! jq -e --arg mount "$mount" --arg opt "$opt" \
      '.[$mount].options | index($opt) != null' <<<"$json" >/dev/null; then
      missing+=("$opt")
    fi
  done
  if ((${#missing[@]} > 0)); then
    echo "ERROR $host: fileSystems.\"$mount\".options no contiene: ${missing[*]}" >&2
    echo "  opciones actuales: $(jq -c --arg mount "$mount" '.[$mount].options' <<<"$json")" >&2
    failures=$((failures + 1))
  fi
}

for host in "${btrfs_hosts[@]}"; do
  if has_skip_worktree "$host"; then
    echo "WARNING: se omite '$host': modules/_hardware/${host}.nix tiene skip-worktree (hardware real local); se validará en CI." >&2
    continue
  fi

  if ! options_json="$(nix eval --json ".#nixosConfigurations.${host}.config" \
    --apply 'c: {
      "/" = {
        fsType = c.fileSystems."/".fsType or null;
        options = c.fileSystems."/".options or [ ];
      };
      "/home" = {
        fsType = c.fileSystems."/home".fsType or null;
        options = c.fileSystems."/home".options or [ ];
      };
      "/nix" = {
        fsType = c.fileSystems."/nix".fsType or null;
        options = c.fileSystems."/nix".options or [ ];
      };
    }' 2>/dev/null)"; then
    echo "ERROR: no se pudo evaluar fileSystems de '$host'." >&2
    failures=$((failures + 1))
    continue
  fi

  checked=$((checked + 1))

  if ! jq -e '
    (.["/"].fsType == "btrfs") and
    (.["/home"].fsType == "btrfs") and
    (.["/nix"].fsType == "btrfs")
  ' <<<"$options_json" >/dev/null; then
    echo "ERROR $host: no tiene esperado el esquema Btrfs en /, /home y /nix:" >&2
    echo "  fsType actual: $(jq -c '{"/": .["/"].fsType, "/home": .["/home"].fsType, "/nix": .["/nix"].fsType}' <<<"$options_json")" >&2
    failures=$((failures + 1))
    continue
  fi

  before_failures=$failures
  check_options "$host" "$options_json" "/" \
    "subvol=@" "compress=zstd" "noatime" "x-initrd.mount"
  check_options "$host" "$options_json" "/nix" \
    "subvol=@nix" "compress=zstd" "noatime" "x-initrd.mount"
  check_options "$host" "$options_json" "/home" \
    "subvol=@home" "compress=zstd" "noatime"

  if ((failures == before_failures)); then
    echo "OK  $host: opciones Btrfs completas en /, /nix y /home"
  fi
done

echo
if ((checked == 0)); then
  echo "ERROR: no se validó ningún host Btrfs (¿todos omitidos por skip-worktree?)." >&2
  exit 1
fi
if ((failures > 0)); then
  echo "ERROR: plantillas Btrfs con opciones de montaje incompletas (${failures} problema(s))." >&2
  exit 1
fi

echo "OK plantillas Btrfs validadas (${checked}/${#btrfs_hosts[@]} hosts)"
