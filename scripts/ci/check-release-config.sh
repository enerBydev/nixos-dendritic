#!/usr/bin/env bash
# Valida la configuración de release-please (`release-type: simple`):
# exige `version.txt` con una versión SemVer coherente con
# `.release-please-manifest.json` y un encabezado de esa versión en el
# CHANGELOG. Uso: ./scripts/ci/check-release-config.sh [ruta-repo]
#
# Lee los JSON con `nix eval` (sin depender de jq del host); funciona tanto
# dentro de `nix develop`/CI como desde un shell con Nix disponible.
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_dir="${1:-$script_dir/../..}"
cd "$repo_dir"

die() {
  echo "ERROR: $*" >&2
  exit 1
}

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "Falta '$1' en PATH; ejecuta este check dentro de 'nix develop'."
}

require_cmd nix

config_file="release-please-config.json"
manifest_file=".release-please-manifest.json"
version_file="version.txt"
changelog_file="CHANGELOG.md"

json_validate() {
  CHECK_FILE="$PWD/$1" nix eval --impure --json --expr \
    'builtins.fromJSON (builtins.readFile (builtins.getEnv "CHECK_FILE"))' >/dev/null 2>&1
}

json_eval() {
  local mode="$1"
  local file="$2"
  local expr="$3"
  CHECK_FILE="$PWD/$file" nix eval --impure "$mode" --expr \
    "let data = builtins.fromJSON (builtins.readFile (builtins.getEnv \"CHECK_FILE\")); in $expr" 2>/dev/null
}

json_string() {
  json_eval --raw "$1" "$2"
}

json_bool() {
  json_eval --json "$1" "$2"
}

for file in "$config_file" "$manifest_file" "$changelog_file"; do
  [[ -f "$file" ]] || die "Falta '$file'."
done

json_validate "$config_file" || die "'$config_file' no es JSON válido."
json_validate "$manifest_file" || die "'$manifest_file' no es JSON válido."

release_type="$(json_string "$config_file" \
  'if builtins.isString (data."release-type" or null) then data."release-type" else ""')" \
  || die "No se pudo leer 'release-type' de '$config_file'."
[[ -n "$release_type" ]] || die "'$config_file' no define 'release-type'."
[[ "$release_type" == "simple" ]] \
  || die "release-type esperado 'simple', encontrado '$release_type'."

packages_ok="$(json_bool "$config_file" \
  'builtins.isAttrs (data.packages or null) && builtins.isAttrs (data.packages."." or null)')" \
  || die "No se pudo leer 'packages' de '$config_file'."
[[ "$packages_ok" == "true" ]] \
  || die "'$config_file' debe definir packages[\".\"] como objeto."

# `changelog-path` es opcional en release-please (por defecto CHANGELOG.md);
# si existe debe apuntar al CHANGELOG raíz que valida este check.
configured_changelog="$(json_string "$config_file" \
  'let value = data.packages."."."changelog-path" or "CHANGELOG.md"; in if builtins.isString value then value else ""')" \
  || die "No se pudo leer 'packages[\".\"].changelog-path' de '$config_file'."
if [[ "$configured_changelog" != "$changelog_file" ]]; then
  die "packages[\".\"].changelog-path esperado '$changelog_file', encontrado '$configured_changelog'."
fi

semver_re='^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(-[0-9A-Za-z.-]+)?(\+[0-9A-Za-z.-]+)?$'

[[ -f "$version_file" ]] \
  || die "release-type 'simple' exige '$version_file' en la raíz (no existe)."
mapfile -t version_lines < "$version_file"
[[ ${#version_lines[@]} -eq 1 ]] \
  || die "'$version_file' debe contener una única línea con la versión."
version="${version_lines[0]}"
[[ "$version" =~ $semver_re ]] \
  || die "'$version_file' no contiene una versión SemVer válida: '$version'."

manifest_version="$(json_string "$manifest_file" \
  'if builtins.isString (data."." or null) then data."." else ""')" \
  || die "No se pudo leer la versión de '$manifest_file'."
[[ -n "$manifest_version" ]] \
  || die "'$manifest_file' no define la versión de packages[\".\"]."
[[ "$manifest_version" =~ $semver_re ]] \
  || die "'$manifest_file' no contiene una versión SemVer válida: '$manifest_version'."
[[ "$version" == "$manifest_version" ]] \
  || die "'$version_file' ($version) no coincide con '$manifest_file' ($manifest_version)."

# Acepta `## [X.Y.Z]`, `## [X.Y.Z] - fecha` o cualquier sufijo tras el cierre
# del corchete, sin exigir enlace de versión al final del CHANGELOG.
awk -v heading="## [${version}]" 'index($0, heading) == 1 { found = 1 } END { exit !found }' "$changelog_file" \
  || die "'$changelog_file' no contiene un encabezado '## [$version]' para la versión del manifiesto."

echo "OK release-please: release-type=simple, version.txt=$version, manifiesto=$manifest_version, changelog=$changelog_file"
