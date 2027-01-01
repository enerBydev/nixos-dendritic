#!/usr/bin/env bash
# Actualiza flake.lock con `nix flake update` y, solo si cambia, crea una rama
# desde dev, hace commit conventional, empuja la rama y abre un PR hacia dev.
# No hace push directo a dev. Requiere GH_TOKEN/RELEASE_PLEASE_TOKEN y gh.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="${REPO_DIR:-$(cd "${SCRIPT_DIR}/../.." && pwd)}"

GITHUB_REPOSITORY="${GITHUB_REPOSITORY:-}"
GH_TOKEN="${GH_TOKEN:-${RELEASE_PLEASE_TOKEN:-}}"
export GH_TOKEN

GIT_USER_NAME="github-actions[bot]"
GIT_USER_EMAIL="41898282+github-actions[bot]@users.noreply.github.com"
COMMIT_MESSAGE="chore: actualiza flake.lock"

log() {
  printf '%s\n' "$*"
}

die() {
  printf '::error::%s\n' "$*" >&2
  exit 1
}

if [[ -z "${GITHUB_REPOSITORY}" ]]; then
  die "Falta GITHUB_REPOSITORY (por ejemplo enerBydev/nixos-dendritic)"
fi
if ! command -v gh >/dev/null 2>&1; then
  die "Falta gh CLI para abrir el PR de actualización de flake.lock"
fi
if [[ -z "${GH_TOKEN}" ]]; then
  die "Falta GH_TOKEN/RELEASE_PLEASE_TOKEN para abrir el PR de actualización de flake.lock"
fi

cd "${REPO_DIR}"
git config user.name "${GIT_USER_NAME}"
git config user.email "${GIT_USER_EMAIL}"

nix flake update

if git diff --quiet -- flake.lock; then
  log "flake.lock sin cambios; no se crea rama ni PR."
  exit 0
fi

timestamp="$(date -u +%Y%m%d%H%M%S)"
branch="chore/update-flake-lock-${timestamp}"

log "flake.lock actualizado; creando rama ${branch} desde el checkout de dev."
git switch -c "${branch}"
git add flake.lock
git commit -m "${COMMIT_MESSAGE}"

log "Empujando rama ${branch} a origin."
git push origin "${branch}"

body="$(cat <<EOF
Actualización automática de \`flake.lock\` generada con \`nix flake update\`.

- Rama: \`${branch}\`
- Base: \`dev\`
- Workflow: \`update-flake-lock.yml\`

Revisar el diff de \`flake.lock\` y los checks \`nix-validate\` y \`pr-policy\` antes de mergear con squash.
EOF
)"

if ! pr_url="$(gh pr create --repo "${GITHUB_REPOSITORY}" --base dev --head "${branch}" \
  --title "${COMMIT_MESSAGE}" --body "${body}")"; then
  die "No se pudo abrir el PR de actualización de flake.lock para ${branch}"
fi

log "PR creado: ${pr_url}"
