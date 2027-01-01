#!/usr/bin/env bash
# Valida la configuración de CI/CD: CODEOWNERS, decisión de gitleaks en
# worktrees (`git rev-parse --is-inside-work-tree` en check.sh), lint YAML de
# `.github/dependabot.yml`, JSON de release-please y pins por SHA de las
# acciones en `.github/workflows`.
#
# Uso: ./scripts/ci/check-ci-config.sh [ruta-repo]
# No usa red; requiere bash/coreutils/awk y `nix` para validar los JSON.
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

check_sh="scripts/ci/check.sh"
codeowners_file=".github/CODEOWNERS"
dependabot_file=".github/dependabot.yml"
release_config="release-please-config.json"
release_manifest=".release-please-manifest.json"
workflows_dir=".github/workflows"

for file in "$check_sh" "$codeowners_file" "$dependabot_file" "$release_config" "$release_manifest"; do
  [[ -f "$file" ]] || die "Falta '$file'."
done
[[ -d "$workflows_dir" ]] || die "Falta el directorio '$workflows_dir'."

# 1. CODEOWNERS: existe, no vacío, owner raíz y cobertura de docs/ y
#    secrets/ o .github/, con patrón + owner en cada línea de entrada.
mapfile -t codeowners_entries < <(
  awk '
    {
      line = $0
      sub(/\r$/, "", line)
      sub(/[[:space:]]+#.*$/, "", line)
      sub(/^[[:space:]]+/, "", line)
      sub(/[[:space:]]+$/, "", line)
      if (line == "" || line ~ /^#/) next
      print NR "\t" line
    }
  ' "$codeowners_file"
)

((${#codeowners_entries[@]} > 0)) || die "'$codeowners_file' no contiene entradas."

codeowners_errors=()
has_root_owner=0
has_docs=0
has_secrets_or_github=0

for row in "${codeowners_entries[@]}"; do
  lineno="${row%%$'\t'*}"
  entry="${row#*$'\t'}"
  read -r -a fields <<< "$entry"
  if ((${#fields[@]} < 2)); then
    codeowners_errors+=("línea $lineno sin owner: $entry")
    continue
  fi
  pattern="${fields[0]}"
  owners="${fields[*]:1}"
  if [[ ! "$owners" =~ @ ]]; then
    codeowners_errors+=("línea $lineno sin owner válido (@usuario, @org/equipo o email): $entry")
    continue
  fi
  if [[ "$entry" =~ ^\*[[:space:]]+@enerBydev([[:space:]]|$) ]]; then
    has_root_owner=1
  fi
  if [[ "$pattern" == *docs/* ]]; then
    has_docs=1
  fi
  if [[ "$pattern" == *secrets/* || "$pattern" == *.github/* ]]; then
    has_secrets_or_github=1
  fi
done

if ((${#codeowners_errors[@]} > 0)); then
  echo "ERROR: formato inválido en '$codeowners_file':" >&2
  printf '  %s\n' "${codeowners_errors[@]}" >&2
  exit 1
fi
((has_root_owner)) || die "'$codeowners_file' no contiene la entrada raíz '* @enerBydev'."
((has_docs)) || die "'$codeowners_file' no contiene entradas para 'docs/'."
((has_secrets_or_github)) \
  || die "'$codeowners_file' no contiene entradas para 'secrets/' ni '.github/'."

# 2. check.sh: decide gitleaks con `git rev-parse --is-inside-work-tree`
#    (worktrees incluidos), mantiene fallback `gitleaks dir` fuera de git y
#    no usa `[[ -d .git ]]` para decidir.
sh_code="$(grep -vE '^[[:space:]]*#' "$check_sh" || true)"
if grep -Eq '\[\[[[:space:]]+-d[[:space:]]+\.git([[:space:]]|\]\]|$)' <<< "$sh_code"; then
  die "'$check_sh' usa [[ -d .git ]] para decidir gitleaks; debe usar 'git rev-parse --is-inside-work-tree'."
fi
if ! awk '
  /^[[:space:]]*#/ { next }
  /git rev-parse --is-inside-work-tree/ && !rev_line { rev_line = NR }
  /gitleaks[[:space:]]+git/ && !git_line { git_line = NR }
  END { exit !(rev_line && git_line && rev_line < git_line) }
' "$check_sh"; then
  die "'$check_sh' no usa 'git rev-parse --is-inside-work-tree' antes de 'gitleaks git'."
fi
grep -Eq 'gitleaks[[:space:]]+dir' <<< "$sh_code" \
  || die "'$check_sh' no conserva el fallback 'gitleaks dir' fuera de un repositorio git."

# 3. check.sh: yamllint debe incluir .github/dependabot.yml y debe invocar
#    scripts/ci/check-release-config.sh.
grep -Eq '^[[:space:]]*yamllint[[:space:]].*\.github/dependabot\.yml' <<< "$sh_code" \
  || die "'$check_sh' no invoca yamllint con '.github/dependabot.yml'."
grep -Eq 'check-release-config\.sh' <<< "$sh_code" \
  || die "'$check_sh' no invoca 'scripts/ci/check-release-config.sh'."

# 4. JSON de release-please válidos (la coherencia de versiones/CHANGELOG la
#    valida check-release-config.sh en la sección correspondiente de check.sh).
json_validate() {
  local file="$1"
  CHECK_FILE="$PWD/$file" nix eval --impure --json --expr \
    'builtins.fromJSON (builtins.readFile (builtins.getEnv "CHECK_FILE"))' >/dev/null 2>&1
}

json_validate "$release_config" || die "'$release_config' no es JSON válido."
json_validate "$release_manifest" || die "'$release_manifest' no es JSON válido."

# 5. Todos los `uses:` externos de los workflows deben estar pineados a un
#    SHA de 40 hex (se permiten referencias locales `./...`).
mapfile -t workflow_files < <(
  find "$workflows_dir" -maxdepth 1 -type f \( -name '*.yml' -o -name '*.yaml' \) | sort
)
((${#workflow_files[@]} > 0)) \
  || die "No hay workflows YAML en '$workflows_dir'."

mapfile -t use_rows < <(
  awk '
    /^[[:space:]]*#/ { next }
    {
      line = $0
      sub(/^[[:space:]]+/, "", line)
      sub(/^-[[:space:]]+/, "", line)
      if (line !~ /^uses:/) next
      sub(/^uses:[[:space:]]*/, "", line)
      sub(/[[:space:]]+#.*$/, "", line)
      sub(/[[:space:]]+$/, "", line)
      sub(/^"/, "", line)
      sub(/"$/, "", line)
      sub(/^\047/, "", line)
      sub(/\047$/, "", line)
      printf "%s:%d\t%s\n", FILENAME, FNR, line
    }
  ' "${workflow_files[@]}"
)

((${#use_rows[@]} > 0)) \
  || die "No se encontraron referencias 'uses:' en '$workflows_dir'."

pin_errors=()
pinned_count=0
local_count=0
for row in "${use_rows[@]}"; do
  origin="${row%%$'\t'*}"
  ref="${row#*$'\t'}"
  if [[ -z "$ref" ]]; then
    pin_errors+=("$origin: 'uses:' vacío")
  elif [[ "$ref" == ./* ]]; then
    local_count=$((local_count + 1))
  elif [[ "$ref" =~ ^[^@]+@[0-9a-fA-F]{40}$ ]]; then
    pinned_count=$((pinned_count + 1))
  else
    pin_errors+=("$origin: '$ref' no está pineado a un SHA de 40 hex")
  fi
done

if ((${#pin_errors[@]} > 0)); then
  echo "ERROR: acciones de workflows sin pin por SHA de 40 hex:" >&2
  printf '  %s\n' "${pin_errors[@]}" >&2
  echo "Pinea cada acción a un commit SHA de 40 hex (p. ej. actions/checkout@<sha>)." >&2
  exit 1
fi

echo "OK configuración CI: CODEOWNERS (${#codeowners_entries[@]} entradas), check.sh con gitleaks git (rev-parse), yamllint con dependabot.yml, check-release-config.sh, JSON release válidos y ${pinned_count} uses pineados a SHA-40 (${local_count} locales)"
