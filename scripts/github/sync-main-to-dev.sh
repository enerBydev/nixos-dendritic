#!/usr/bin/env bash
# Propone o crea el back-merge de main hacia dev tras un release o un push a main
# (por ejemplo, un hotfix). No empuja ramas vacías: si hay conflictos, falla,
# publica un job summary y registra/comenta un issue de seguimiento.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="${REPO_DIR:-$(cd "${SCRIPT_DIR}/../.." && pwd)}"

RELEASE_TAG="${RELEASE_TAG:-}"
MAIN_SHA="${MAIN_SHA:-}"
GH_TOKEN="${GH_TOKEN:-${RELEASE_PLEASE_TOKEN:-}}"
export GH_TOKEN
GITHUB_REPOSITORY="${GITHUB_REPOSITORY:-}"
GITHUB_STEP_SUMMARY="${GITHUB_STEP_SUMMARY:-}"

ISSUE_TITLE_PREFIX="[sync] Conflicto al integrar main en dev"
GIT_USER_NAME="github-actions[bot]"
GIT_USER_EMAIL="41898282+github-actions[bot]@users.noreply.github.com"

log() {
  printf '%s\n' "$*"
}

warn() {
  printf '::warning::%s\n' "$*" >&2
}

die() {
  printf '::error::%s\n' "$*" >&2
  exit 1
}

gh_available() {
  [[ -n "${GH_TOKEN}" ]] && command -v gh >/dev/null 2>&1
}

GH_REPO_ARGS=()
if [[ -n "${GITHUB_REPOSITORY}" ]]; then
  GH_REPO_ARGS=(--repo "${GITHUB_REPOSITORY}")
fi

configure_git_identity() {
  git -C "${REPO_DIR}" config user.name "${GIT_USER_NAME}"
  git -C "${REPO_DIR}" config user.email "${GIT_USER_EMAIL}"
}

find_open_pr() {
  local branch="$1"
  gh pr list "${GH_REPO_ARGS[@]}" --base dev --head "${branch}" --state open \
    --json url --jq '.[0].url // empty'
}

create_or_get_pr() {
  local branch="$1"
  local target_ref="$2"
  local target_sha="$3"
  local origin_desc="$4"
  local existing url body

  if ! gh_available; then
    die "gh o GH_TOKEN no disponible; no se puede abrir el PR de back-merge de ${branch}"
  fi

  existing="$(find_open_pr "${branch}")"
  if [[ -n "${existing}" ]]; then
    log "PR existente: ${existing}"
    return 0
  fi

  body="$(cat <<EOF
Back-merge automático de main a dev (${origin_desc}).

- Ref objetivo: \`${target_ref}\`
- Commit objetivo: \`${target_sha}\`
- Rama: \`${branch}\`

Revisar conflictos y checks antes de mergear con **merge commit**; \`nix-validate\` y \`pr-policy\` deben estar verdes.
EOF
)"
  if ! url="$(gh pr create "${GH_REPO_ARGS[@]}" --base dev --head "${branch}" \
    --title "chore: sync main into dev after ${target_ref}" --body "${body}")"; then
    die "No se pudo abrir el PR de back-merge para ${branch}"
  fi
  log "PR creado: ${url}"
}

cleanup_sync_branches() {
  local output sha ref branch pr_url
  if ! output="$(git -C "${REPO_DIR}" ls-remote --heads origin 'refs/heads/sync/main-to-dev-*' 2>/dev/null)"; then
    warn "No se pudieron listar ramas sync remotas para su limpieza"
    return 0
  fi
  [[ -z "${output}" ]] && return 0

  while IFS=$'\t ' read -r sha ref; do
    [[ -z "${sha:-}" || -z "${ref:-}" ]] && continue
    branch="${ref#refs/heads/}"
    if ! gh_available; then
      warn "gh o GH_TOKEN no disponible; no se limpia la rama ${branch}"
      continue
    fi
    if ! pr_url="$(gh pr list "${GH_REPO_ARGS[@]}" --head "${branch}" --state open \
      --json url --jq '.[0].url // empty' 2>/dev/null)"; then
      warn "No se pudo comprobar PR abierto de ${branch}; se conserva"
      continue
    fi
    if [[ -n "${pr_url}" ]]; then
      log "Conservando ${branch} (PR abierto: ${pr_url})"
      continue
    fi
    if ! git -C "${REPO_DIR}" cat-file -e "${sha}^{commit}" 2>/dev/null; then
      if ! git -C "${REPO_DIR}" fetch --quiet origin "refs/heads/${branch}:refs/remotes/origin/${branch}" 2>/dev/null; then
        warn "No se pudo obtener ${branch}; se conserva"
        continue
      fi
    fi
    if git -C "${REPO_DIR}" merge-base --is-ancestor "${sha}" refs/remotes/origin/dev 2>/dev/null; then
      log "Borrando rama sync obsoleta ${branch} (${sha:0:12})"
      if ! git -C "${REPO_DIR}" push origin --delete "${branch}" >/dev/null 2>&1; then
        warn "No se pudo borrar la rama remota ${branch}"
      fi
    else
      log "Conservando ${branch} (no fusionada en dev)"
    fi
  done <<< "${output}"
}

handle_conflict() {
  local branch="$1"
  local target_ref="$2"
  local target_sha="$3"
  local conflict_files="$4"
  local files_md="- (git no listó archivos)"
  local summary_body issue_body issue_list issue_num issue_url existing_line

  if [[ -n "${conflict_files}" ]]; then
    files_md=""
    while IFS= read -r file; do
      [[ -z "${file}" ]] && continue
      files_md+="- \`${file}\`"$'\n'
    done <<< "${conflict_files}"
    files_md="${files_md%$'\n'}"
  fi

  summary_body="$(cat <<EOF
## Conflicto al integrar main en dev

- Ref objetivo: \`${target_ref}\`
- Commit objetivo: \`${target_sha}\`
- Rama de sincronización (sin push en este intento): \`${branch}\`
- Archivos en conflicto:
${files_md}

El merge automático se abortó. **No** se ha creado ni empujado una rama vacía y **no** se ha abierto ningún PR.

### Resolución manual

\`\`\`bash
git fetch origin
git switch -c ${branch} origin/dev
git merge --no-ff -m "chore: merge main into dev after ${target_ref}" ${target_sha}
# Resolver los conflictos listados, añadir los archivos y confirmar:
git add <archivos-resueltos>
git commit --no-edit
git push -u origin ${branch}
gh pr create --base dev --head ${branch} \\
  --title "chore: sync main into dev after ${target_ref}" \\
  --body "Back-merge manual de main a dev tras ${target_ref}"
\`\`\`

Después de mergear el PR en \`dev\`, la limpieza borrará la rama \`sync/*\` si no tiene un PR abierto.
EOF
)"

  if [[ -n "${GITHUB_STEP_SUMMARY}" ]]; then
    if ! printf '%s\n' "${summary_body}" >> "${GITHUB_STEP_SUMMARY}"; then
      warn "No se pudo escribir en GITHUB_STEP_SUMMARY"
    fi
  fi

  printf '::error::Conflicto al integrar main en dev (%s); merge abortado sin empujar rama vacía ni PR. Archivos: %s\n' \
    "${target_ref}" "$(printf '%s' "${conflict_files}" | tr '\n' ' ')" >&2

  issue_body="$(cat <<EOF
El workflow \`Sync Main to Dev\` no pudo integrar \`main\` en \`dev\` automáticamente.

- Ref objetivo: \`${target_ref}\`
- Commit objetivo: \`${target_sha}\`
- Rama prevista: \`${branch}\` (sin push en remoto)
- Archivos en conflicto:
${files_md}

El merge se abortó sin empujar ninguna rama vacía ni abrir PR.

### Pasos de resolución

1. Actualizar referencias y crear la rama desde \`origin/dev\`:
   \`\`\`bash
   git fetch origin --tags
   git switch -c ${branch} origin/dev
   \`\`\`
2. Integrar el objetivo y resolver conflictos:
   \`\`\`bash
   git merge --no-ff -m "chore: merge main into dev after ${target_ref}" ${target_sha}
   # resolver archivos, git add <archivos>, git commit --no-edit
   \`\`\`
3. Empujar la rama y abrir el PR a \`dev\` (merge commit):
   \`\`\`bash
   git push -u origin ${branch}
   gh pr create --base dev --head ${branch} \\
     --title "chore: sync main into dev after ${target_ref}" \\
     --body "Back-merge manual de main a dev tras ${target_ref}"
   \`\`\`
4. Verificar checks \`nix-validate\` y \`pr-policy\` y mergear con merge commit.
EOF
)"

  if ! gh_available; then
    warn "gh o GH_TOKEN no disponible; no se crea ni comenta el issue de conflicto"
    return 0
  fi

  if ! issue_list="$(gh issue list "${GH_REPO_ARGS[@]}" --state open --label ci --limit 100 \
    --json number,title,url \
    --jq ".[] | select(.title | startswith(\"${ISSUE_TITLE_PREFIX}\")) | \"\\(.number) \\(.url)\"" 2>/dev/null)"; then
    warn "No se pudieron consultar issues abiertos de sincronización; se omite el issue"
    return 0
  fi
  existing_line="${issue_list%%$'\n'*}"
  if [[ -n "${existing_line}" ]]; then
    issue_num="${existing_line%% *}"
    issue_url="${existing_line#* }"
    if gh issue comment "${issue_num}" "${GH_REPO_ARGS[@]}" --body "${issue_body}" >/dev/null 2>&1; then
      log "Issue existente actualizado: ${issue_url}"
    else
      warn "No se pudo comentar el issue existente ${issue_url}"
    fi
  else
    if issue_url="$(gh issue create "${GH_REPO_ARGS[@]}" --label ci \
      --title "${ISSUE_TITLE_PREFIX} (${target_ref})" --body "${issue_body}" 2>/dev/null)"; then
      log "Issue creado: ${issue_url}"
    else
      warn "No se pudo crear el issue de conflicto"
    fi
  fi
}

abort_conflicted_merge() {
  local branch="$1"
  git -C "${REPO_DIR}" merge --abort >/dev/null 2>&1 || true
  git -C "${REPO_DIR}" switch --detach refs/remotes/origin/dev >/dev/null 2>&1 || true
  git -C "${REPO_DIR}" branch -D "${branch}" >/dev/null 2>&1 || true
}

if ! git -C "${REPO_DIR}" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  die "REPO_DIR (${REPO_DIR}) no es un repositorio git"
fi

if ! git -C "${REPO_DIR}" fetch --tags origin \
  "+refs/heads/dev:refs/remotes/origin/dev" \
  "+refs/heads/main:refs/remotes/origin/main" >/dev/null 2>&1; then
  die "No se pudo obtener origin/dev, origin/main y los tags"
fi

target_ref=""
target_sha=""
origin_desc=""
short_sha=""

if [[ -n "${RELEASE_TAG}" ]]; then
  if [[ ! "${RELEASE_TAG}" =~ ^v[0-9]+\.[0-9]+\.[0-9]+(\+[0-9A-Za-z.-]+)?$ ]]; then
    die "Tag inválido: ${RELEASE_TAG}"
  fi
  if ! target_sha="$(git -C "${REPO_DIR}" rev-parse --verify "${RELEASE_TAG}^{commit}" 2>/dev/null)"; then
    die "El tag ${RELEASE_TAG} no existe o no apunta a un commit"
  fi
  if ! git -C "${REPO_DIR}" merge-base --is-ancestor "${target_sha}" refs/remotes/origin/main; then
    die "El tag ${RELEASE_TAG} (${target_sha}) no pertenece a origin/main"
  fi
  target_ref="${RELEASE_TAG}"
  origin_desc="release ${RELEASE_TAG}"
else
  if [[ -n "${MAIN_SHA}" ]]; then
    if ! git -C "${REPO_DIR}" cat-file -e "${MAIN_SHA}^{commit}" 2>/dev/null; then
      die "MAIN_SHA ${MAIN_SHA} no existe en el repositorio"
    fi
    target_sha="$(git -C "${REPO_DIR}" rev-parse --verify "${MAIN_SHA}^{commit}")"
    if ! git -C "${REPO_DIR}" merge-base --is-ancestor "${target_sha}" refs/remotes/origin/main; then
      die "MAIN_SHA ${MAIN_SHA} no pertenece a origin/main"
    fi
  else
    target_sha="$(git -C "${REPO_DIR}" rev-parse --verify 'refs/remotes/origin/main^{commit}')"
  fi
  short_sha="$(git -C "${REPO_DIR}" rev-parse --short=12 "${target_sha}")"
  target_ref="main@${short_sha}"
  origin_desc="push/hotfix en main (${short_sha})"
fi

if [[ -n "${RELEASE_TAG}" ]]; then
  branch="sync/main-to-dev-${RELEASE_TAG//./-}"
else
  branch="sync/main-to-dev-${short_sha}"
fi

if git -C "${REPO_DIR}" merge-base --is-ancestor "${target_sha}" refs/remotes/origin/dev; then
  log "dev ya contiene ${target_ref}; no se necesita back-merge"
  cleanup_sync_branches
  exit 0
fi

cleanup_sync_branches

remote_branch_line="$(git -C "${REPO_DIR}" ls-remote --heads origin "refs/heads/${branch}")"
if [[ -n "${remote_branch_line}" ]]; then
  if ! gh_available; then
    die "La rama remota ${branch} existe y no hay gh/GH_TOKEN para comprobar si tiene PR abierto"
  fi
  existing_pr="$(find_open_pr "${branch}")"
  if [[ -n "${existing_pr}" ]]; then
    log "PR existente: ${existing_pr}"
    exit 0
  fi

  if ! git -C "${REPO_DIR}" fetch --quiet origin "refs/heads/${branch}:refs/remotes/origin/${branch}"; then
    die "La rama remota ${branch} existe sin PR abierto y no se pudo obtener"
  fi
  branch_tip="$(git -C "${REPO_DIR}" rev-parse --verify "refs/remotes/origin/${branch}^{commit}")"
  if ! git -C "${REPO_DIR}" merge-base --is-ancestor refs/remotes/origin/dev "${branch_tip}"; then
    die "La rama remota ${branch} existe sin PR abierto y no es descendiente de origin/dev; revísala manualmente"
  fi
  if [[ "$(git -C "${REPO_DIR}" rev-list --count "refs/remotes/origin/dev..${branch_tip}")" -eq 0 ]]; then
    die "La rama remota ${branch} no tiene commits nuevos sobre origin/dev; revísala manualmente"
  fi
  log "Reutilizando rama remota ${branch} sin PR abierto"
  git -C "${REPO_DIR}" switch -C "${branch}" "refs/remotes/origin/${branch}"
  configure_git_identity
  if ! git -C "${REPO_DIR}" merge-base --is-ancestor "${target_sha}" HEAD; then
    if ! git -C "${REPO_DIR}" merge --no-ff --no-edit \
      -m "chore: merge main into dev after ${target_ref}" "${target_sha}"; then
      conflict_files="$(git -C "${REPO_DIR}" diff --name-only --diff-filter=U || true)"
      abort_conflicted_merge "${branch}"
      handle_conflict "${branch}" "${target_ref}" "${target_sha}" "${conflict_files}"
      exit 1
    fi
  fi
else
  git -C "${REPO_DIR}" switch -C "${branch}" refs/remotes/origin/dev
  configure_git_identity
  if ! git -C "${REPO_DIR}" merge --no-ff --no-edit \
    -m "chore: merge main into dev after ${target_ref}" "${target_sha}"; then
    conflict_files="$(git -C "${REPO_DIR}" diff --name-only --diff-filter=U || true)"
    abort_conflicted_merge "${branch}"
    handle_conflict "${branch}" "${target_ref}" "${target_sha}" "${conflict_files}"
    exit 1
  fi
fi

if [[ "$(git -C "${REPO_DIR}" rev-list --count refs/remotes/origin/dev..HEAD)" -le 0 ]]; then
  die "El merge de ${target_ref} no produjo commits nuevos sobre origin/dev; no se crea PR"
fi

if ! git -C "${REPO_DIR}" push -u origin "${branch}" >/dev/null 2>&1; then
  die "No se pudo empujar la rama ${branch} al remoto"
fi

create_or_get_pr "${branch}" "${target_ref}" "${target_sha}" "${origin_desc}"
cleanup_sync_branches
exit 0
