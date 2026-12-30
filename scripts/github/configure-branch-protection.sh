#!/usr/bin/env bash
# Configura en GitHub (requiere `gh auth login` con permisos de admin) las
# protecciones de main/dev, etiquetas y opciones de merge del repositorio.
# Uso: ./scripts/github/configure-branch-protection.sh [owner/repo]
set -euo pipefail

repo="${1:-enerBydev/nixos-dendritic}"

if ! command -v gh >/dev/null 2>&1; then
  echo "ERROR: falta gh CLI. Instálalo y ejecuta 'gh auth login'." >&2
  exit 1
fi

if ! gh auth status >/dev/null 2>&1; then
  echo "ERROR: gh no está autenticado. Ejecuta 'gh auth login'." >&2
  exit 1
fi

echo "== Creando/actualizando labels en $repo =="
create_label() {
  local name="$1" color="$2" description="$3"
  gh label create "$name" --repo "$repo" --color "$color" --description "$description" --force >/dev/null
}
create_label "bug" "d73a4a" "Fallo reproducible"
create_label "triage" "fbca04" "Pendiente de clasificación"
create_label "enhancement" "a2eeef" "Nueva característica o mejora"
create_label "host-change" "5319e7" "Cambio de configuración de un host"
create_label "dependencies" "0366d6" "Actualización de dependencias/acciones"
create_label "ci" "1d76db" "Integración continua"
create_label "documentation" "0075ca" "Documentación"
create_label "security" "b60205" "Seguridad (usar Security Advisory si es vulnerabilidad)"
create_label "release" "0e8a16" "Release / versionado"

echo "== Configurando opciones de merge y repositorio =="
# delete_branch_on_merge=false evita borrar dev al mergear dev -> qa/staging.
gh api -X PATCH "repos/$repo" \
  -F allow_squash_merge=true \
  -F allow_merge_commit=true \
  -F allow_rebase_merge=false \
  -F allow_update_branch=true \
  -F delete_branch_on_merge=false \
  -F has_issues=true \
  -F has_projects=false \
  -F has_wiki=false \
  >/dev/null

protect_branch() {
  local branch="$1"
  echo "== Protegiendo rama $branch =="
  gh api -X PUT "repos/$repo/branches/$branch/protection" --input - >/dev/null <<'JSON'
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
  "allow_deletions": false,
  "block_creations": false,
  "lock_branch": false,
  "allow_fork_syncing": false,
  "required_conversation_resolution": true
}
JSON
}

protect_branch "main"
protect_branch "dev"

echo "OK: protecciones aplicadas. qa/staging queda temporal y sujeta a PR Policy (dev -> qa/staging -> main)."
echo "Recuerda crear los repositorios de documentación y ejecutar la sección de submodules de docs/public/README.md."
