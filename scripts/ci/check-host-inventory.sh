#!/usr/bin/env bash
# Valida que el inventario funcional de hosts (workflow de build y plantillas
# de Issues) coincida con los nixosConfigurations definidos en el flake.
set -euo pipefail
cd "$(dirname "$0")/../.."

failures=0

die() {
  echo "ERROR: $*" >&2
  exit 1
}

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "Falta '$1' en PATH; ejecuta este check dentro de 'nix develop'."
}

require_cmd nix
require_cmd jq
require_cmd yq

if ! hosts_json="$(nix eval --json .#nixosConfigurations --apply 'builtins.attrNames' 2>/dev/null)"; then
  die "No se pudo evaluar nixosConfigurations del flake."
fi

mapfile -t expected < <(jq -r '.[]' <<<"$hosts_json" | LC_ALL=C sort -u)
if ((${#expected[@]} == 0)); then
  die "El flake no declara ningún host en nixosConfigurations."
fi

echo "Hosts canónicos del flake (${#expected[@]}): ${expected[*]}"
echo

sorted_unique() {
  if (($# == 0)); then
    return 0
  fi
  printf '%s\n' "$@" | LC_ALL=C sort -u
}

read_options() {
  local file="$1" expr="$2" raw
  [[ -f "$file" ]] || die "No existe el archivo esperado: $file"
  if ! raw="$(yq -r "$expr" "$file")"; then
    die "No se pudieron extraer las opciones de $file."
  fi
  printf '%s\n' "$raw" | sed '/^[[:space:]]*$/d' | LC_ALL=C sort -u
}

show_diff() {
  local -a missing=() extra=()
  mapfile -t missing < <(comm -23 <(sorted_unique "${expected[@]}") <(sorted_unique "${actual[@]}"))
  mapfile -t extra < <(comm -13 <(sorted_unique "${expected[@]}") <(sorted_unique "${actual[@]}"))
  if ((${#missing[@]} > 0)); then
    echo "  Faltan respecto al flake: ${missing[*]}" >&2
  fi
  if ((${#extra[@]} > 0)); then
    echo "  Sobran (no están en el flake): ${extra[*]}" >&2
  fi
}

check_exact() {
  local file="$1" expr="$2"
  local -a actual=()
  mapfile -t actual < <(read_options "$file" "$expr")

  if ((${#actual[@]} == 0)); then
    echo "ERROR $file: no se encontraron opciones de host" >&2
    failures=$((failures + 1))
    return
  fi

  if [[ "$(sorted_unique "${actual[@]}")" == "$(sorted_unique "${expected[@]}")" ]]; then
    echo "OK  $file: ${#actual[@]} opciones coinciden exactamente con el flake"
  else
    echo "ERROR $file: las opciones de host no coinciden con el flake" >&2
    show_diff
    failures=$((failures + 1))
  fi
}

check_superset() {
  local file="$1" expr="$2"
  local -a actual=() missing=() extra=()
  mapfile -t actual < <(read_options "$file" "$expr")

  if ((${#actual[@]} == 0)); then
    echo "ERROR $file: no se encontraron opciones de host" >&2
    failures=$((failures + 1))
    return
  fi

  mapfile -t missing < <(comm -23 <(sorted_unique "${expected[@]}") <(sorted_unique "${actual[@]}"))
  mapfile -t extra < <(comm -13 <(sorted_unique "${expected[@]}") <(sorted_unique "${actual[@]}"))

  if ((${#missing[@]} > 0)); then
    echo "ERROR $file: faltan hosts del flake en las opciones" >&2
    echo "  Faltan respecto al flake: ${missing[*]}" >&2
    failures=$((failures + 1))
  else
    if ((${#extra[@]} > 0)); then
      echo "OK  $file: todos los hosts del flake presentes (${#extra[@]} opción(es) extra permitida(s): ${extra[*]})"
    else
      echo "OK  $file: todos los hosts del flake presentes"
    fi
  fi
}

check_exact \
  ".github/workflows/host-build.yml" \
  '.on.workflow_dispatch.inputs.host.options[]'

check_exact \
  ".github/ISSUE_TEMPLATE/bug_report.yml" \
  '.body[] | select(.type == "dropdown" and .id == "host") | .attributes.options[]'

check_exact \
  ".github/ISSUE_TEMPLATE/host_change.yml" \
  '.body[] | select(.type == "dropdown" and .id == "host") | .attributes.options[]'

check_superset \
  ".github/ISSUE_TEMPLATE/feature_request.yml" \
  '.body[] | select(.type == "dropdown" and .id == "hosts") | .attributes.options[]'

hardware_script="scripts/use-local-hardware.sh"
if [[ ! -f "$hardware_script" ]]; then
  echo "ERROR $hardware_script: archivo no encontrado" >&2
  failures=$((failures + 1))
else
  host_alt="${expected[0]}"
  for host in "${expected[@]:1}"; do
    host_alt+="|$host"
  done
  hw_code="$(mktemp)"
  trap 'rm -f "$hw_code"' EXIT
  sed -E \
    -e 's/(^|[[:space:]])#.*/\1/' \
    -e 's/"([^"\\]|\\.)*"//g' \
    -e "s/'[^']*'//g" \
    "$hardware_script" >"$hw_code"
  hw_word='[^[:alnum:]_./-]'
  if grep -Eq "(^|${hw_word})(${host_alt})(${hw_word}|\$)" "$hw_code"; then
    echo "ERROR $hardware_script: lista de hosts hardcodeada en código (case/array); debe validar contra el flake" >&2
    failures=$((failures + 1))
  elif ! grep -q 'nixosConfigurations' "$hardware_script" || ! grep -q 'nix eval' "$hardware_script"; then
    echo "ERROR $hardware_script: no parece validar el host contra nixosConfigurations del flake" >&2
    failures=$((failures + 1))
  else
    echo "OK  $hardware_script: valida el host contra el flake sin lista hardcodeada"
  fi
  rm -f "$hw_code"
  trap - EXIT
fi

echo
if ((failures > 0)); then
  echo "ERROR: inventario de hosts desincronizado respecto al flake (${failures} problema(s))." >&2
  echo "Actualiza el workflow, las plantillas de Issues o scripts/use-local-hardware.sh para coincidir con nixosConfigurations." >&2
  exit 1
fi

echo "OK inventario de hosts coherente con nixosConfigurations del flake (${#expected[@]} hosts)"
