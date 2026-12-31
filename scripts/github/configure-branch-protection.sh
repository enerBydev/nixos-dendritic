#!/usr/bin/env bash
# Configura en GitHub (requiere `gh auth login` con permisos de admin) las
# protecciones de main/dev/qa/staging, etiquetas y opciones del repositorio,
# y verifica al final que la API refleja lo configurado.
#
# Uso: ./scripts/github/configure-branch-protection.sh [owner/repo]
#
# - Idempotente: puede ejecutarse varias veces sin efectos problemáticos.
# - Verifica settings del repo, labels y protección de las tres ramas; si algo
#   no coincide con lo configurado, termina con código distinto de 0.
# - ADVERTENCIA: enforce_admins=true bloquea pushes directos a main, dev y
#   qa/staging (también para el propietario/admin); todo cambio debe entrar por
#   PR con los checks `nix-validate` y `pr-policy` verdes.
# - qa/staging es temporal: se protege igual que main/dev pero con
#   allow_deletions=true para poder eliminarla tras promover a main; al
#   recrearla, vuelve a ejecutar este script.
set -euo pipefail

repo="${1:-enerBydev/nixos-dendritic}"
required_contexts="nix-validate,pr-policy"

if ! command -v gh >/dev/null 2>&1; then
  echo "ERROR: falta gh CLI. Instálalo y ejecuta 'gh auth login'." >&2
  exit 1
fi

if ! gh auth status >/dev/null 2>&1; then
  echo "ERROR: gh no está autenticado. Ejecuta 'gh auth login'." >&2
  exit 1
fi

labels=(
  "bug|d73a4a|Fallo reproducible"
  "triage|fbca04|Pendiente de clasificación"
  "enhancement|a2eeef|Nueva característica o mejora"
  "host-change|5319e7|Cambio de configuración de un host"
  "dependencies|0366d6|Actualización de dependencias/acciones"
  "ci|1d76db|Integración continua"
  "documentation|0075ca|Documentación"
  "security|b60205|Seguridad (usar Security Advisory si es vulnerabilidad)"
  "release|0e8a16|Release / versionado"
)

create_label() {
  local name="$1" color="$2" description="$3"
  gh label create "$name" --repo "$repo" --color "$color" --description "$description" --force >/dev/null
}

protect_branch() {
  local branch="$1"
  local allow_deletions="$2"
  local encoded_branch="${branch//\//%2F}"

  if ! gh api "repos/$repo/branches/$encoded_branch" >/dev/null 2>&1; then
    echo "ERROR: la rama '$branch' no existe en $repo; créala antes de protegerla." >&2
    exit 1
  fi

  echo "== Protegiendo rama $branch (allow_deletions=$allow_deletions) =="
  gh api -X PUT "repos/$repo/branches/$encoded_branch/protection" --input - >/dev/null <<JSON
{
  "required_status_checks": {
    "strict": true,
    "contexts": ["nix-validate", "pr-policy"]
  },
  "enforce_admins": true,
  "required_pull_request_reviews": {
    "dismiss_stale_reviews": true,
    "require_code_owner_reviews": false,
    "require_last_push_approval": false,
    "required_approving_review_count": 0
  },
  "restrictions": null,
  "required_linear_history": false,
  "allow_force_pushes": false,
  "allow_deletions": ${allow_deletions},
  "block_creations": false,
  "lock_branch": false,
  "allow_fork_syncing": false,
  "required_conversation_resolution": true
}
JSON
}

verify_errors=0

report_error() {
  echo "ERROR: $*" >&2
  verify_errors=$((verify_errors + 1))
}

verify_repo() {
  local mismatches
  if ! mismatches="$(gh api "repos/$repo" --jq '
    [
      (if .allow_squash_merge == true then empty else "allow_squash_merge=\(.allow_squash_merge) (esperado true)" end),
      (if .allow_merge_commit == true then empty else "allow_merge_commit=\(.allow_merge_commit) (esperado true)" end),
      (if .allow_rebase_merge == false then empty else "allow_rebase_merge=\(.allow_rebase_merge) (esperado false)" end),
      (if .allow_update_branch == true then empty else "allow_update_branch=\(.allow_update_branch) (esperado true)" end),
      (if .delete_branch_on_merge == false then empty else "delete_branch_on_merge=\(.delete_branch_on_merge) (esperado false)" end),
      (if .has_issues == true then empty else "has_issues=\(.has_issues) (esperado true)" end),
      (if .has_projects == false then empty else "has_projects=\(.has_projects) (esperado false)" end),
      (if .has_wiki == false then empty else "has_wiki=\(.has_wiki) (esperado false)" end)
    ] | join("; ")' )"; then
    report_error "no se pudo consultar repos/$repo"
    return
  fi
  if [[ -n "$mismatches" ]]; then
    report_error "settings del repo incorrectos: $mismatches"
  else
    echo "OK  settings del repo: squash/merge=true, rebase=false, update_branch=true, delete_on_merge=false, issues=true, projects/wiki=false"
  fi
}

verify_labels() {
  local spec name color description expected actual
  for spec in "${labels[@]}"; do
    IFS='|' read -r name color description <<<"$spec"
    expected="$name|$color|$description"
    if ! actual="$(gh api "repos/$repo/labels/$name" --jq '"\(.name)|\(.color)|\(.description)"')"; then
      report_error "label '$name' no existe o no se pudo consultar en $repo"
    elif [[ "$actual" != "$expected" ]]; then
      report_error "label '$name' no coincide: obtenido '$actual', esperado '$expected'"
    else
      echo "OK  label $name"
    fi
  done
}

verify_branch() {
  local branch="$1"
  local expected_deletions="$2"
  local encoded_branch="${branch//\//%2F}"
  local protected summary expected

  if ! protected="$(gh api "repos/$repo/branches/$encoded_branch" --jq '.protected')"; then
    report_error "rama $branch: no se pudo consultar en $repo"
    return
  fi
  if [[ "$protected" != "true" ]]; then
    report_error "rama $branch: protected=$protected (esperado true)"
    return
  fi

  if ! summary="$(gh api "repos/$repo/branches/$encoded_branch/protection" --jq '
    [
      (.enforce_admins.enabled // false),
      (.required_status_checks.strict // false),
      ((.required_status_checks.contexts // []) | sort | join(",")),
      (.required_pull_request_reviews == null),
      (.required_pull_request_reviews.dismiss_stale_reviews // false),
      (.required_pull_request_reviews.require_code_owner_reviews // false),
      (.required_pull_request_reviews.require_last_push_approval // false),
      (.required_pull_request_reviews.required_approving_review_count // -1),
      (.allow_force_pushes.enabled // false),
      (.allow_deletions.enabled // false),
      (.required_conversation_resolution.enabled // false),
      (.required_linear_history.enabled // false),
      (.block_creations.enabled // false),
      (.lock_branch.enabled // false),
      (.allow_fork_syncing.enabled // false),
      (.restrictions == null)
    ] | map(tostring) | join("|")
  ')"; then
    report_error "rama $branch: no se pudo consultar la protección"
    return
  fi

  expected="true|true|$required_contexts|false|true|false|false|0|false|$expected_deletions|true|false|false|false|false|true"
  if [[ "$summary" != "$expected" ]]; then
    report_error "rama $branch: protección no coincide"
    echo "  obtenido: $summary" >&2
    echo "  esperado: $expected" >&2
    return
  fi

  echo "OK  rama $branch: protegida (PR reviews=0, checks strict [$required_contexts], enforce_admins=true, force-push=false, allow_deletions=$expected_deletions, conversaciones resueltas)"
}

echo "== Creando/actualizando labels en $repo =="
for spec in "${labels[@]}"; do
  IFS='|' read -r name color description <<<"$spec"
  create_label "$name" "$color" "$description"
done

echo "== Configurando opciones de merge y repositorio =="
# delete_branch_on_merge=false evita borrar dev al mergear dev -> qa/staging.
gh api -X PATCH "repos/$repo" --input - >/dev/null <<'JSON'
{
  "allow_squash_merge": true,
  "allow_merge_commit": true,
  "allow_rebase_merge": false,
  "allow_update_branch": true,
  "delete_branch_on_merge": false,
  "has_issues": true,
  "has_projects": false,
  "has_wiki": false
}
JSON

protect_branch "main" "false"
protect_branch "dev" "false"
protect_branch "qa/staging" "true"

echo
echo "== Verificando configuración remota en $repo =="
verify_repo
verify_labels
verify_branch "main" "false"
verify_branch "dev" "false"
verify_branch "qa/staging" "true"

echo
if (( verify_errors > 0 )); then
  echo "ERROR: verificación fallida con $verify_errors problema(s)." >&2
  exit 1
fi

echo "OK: protecciones aplicadas y verificadas en main, dev y qa/staging."
echo "ADVERTENCIA: enforce_admins=true bloquea pushes directos (incluido el admin); usa PR con checks verdes."
echo "qa/staging es temporal: allow_deletions=true permite borrarla tras promover a main; al recrearla, reejecuta este script."
