#!/usr/bin/env bash
# Configura en GitHub (requiere `gh auth login` con permisos de admin) las
# etiquetas, opciones del repositorio y rulesets por rama de main/dev/qa/staging,
# y verifica al final que la API refleja lo configurado.
#
# Uso: ./scripts/github/configure-branch-protection.sh [owner/repo]
#
# - Idempotente: puede ejecutarse varias veces sin efectos problemáticos.
# - Crea/actualiza los rulesets de repositorio `proteccion-main`,
#   `proteccion-dev` y `proteccion-qa-staging` (target branch, enforcement
#   active, bypass_actors=[]) con:
#     * main: merge commit (`allowed_merge_methods=["merge"]`), deletion y
#       non_fast_forward bloqueados.
#     * dev: squash (`allowed_merge_methods=["squash"]`), deletion y
#       non_fast_forward bloqueados.
#     * qa/staging: merge commit (`allowed_merge_methods=["merge"]`),
#       non_fast_forward bloqueado y SIN regla `deletion` (se puede borrar tras
#       promover a main).
#   Los tres exigen PR, conversaciones resueltas, 0 revisiones aprobatorias y
#   checks strict `nix-validate` + `pr-policy` de GitHub Actions (app 15368).
# - Flujo seguro: primero aplica y verifica los rulesets activos; solo si la
#   verificación pasa retira la protección clásica antigua (DELETE
#   /branches/{branch}/protection) para no dejar ventana sin protección.
# - bypass_actors=[] no concede bypass a admin: los pushes directos a main, dev
#   y qa/staging quedan bloqueados (también para el propietario/admin); todo
#   cambio debe entrar por PR con los checks verdes.
# - qa/staging es temporal: al recrearla, vuelve a ejecutar este script.
# - Verifica settings del repo, labels, rulesets, ausencia de protección clásica
#   (404) y `protected` de las ramas; si algo no coincide, termina con código
#   distinto de 0.
set -euo pipefail

repo="${1:-enerBydev/nixos-dendritic}"
required_contexts="nix-validate,pr-policy"
actions_integration_id="15368"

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

verify_errors=0

report_error() {
  echo "ERROR: $*" >&2
  verify_errors=$((verify_errors + 1))
}

create_label() {
  local name="$1" color="$2" description="$3"
  gh label create "$name" --repo "$repo" --color "$color" --description "$description" --force >/dev/null
}

require_branch() {
  local branch="$1"
  local encoded_branch="${branch//\//%2F}"

  if ! gh api "repos/$repo/branches/$encoded_branch" >/dev/null 2>&1; then
    echo "ERROR: la rama '$branch' no existe en $repo; créala antes de aplicar los rulesets." >&2
    exit 1
  fi
}

find_ruleset_id() {
  local name="$1"
  local ids

  if ! ids="$(gh api "repos/$repo/rulesets?per_page=100" --jq ".[] | select(.name == \"$name\") | .id")"; then
    echo "ERROR: no se pudieron consultar los rulesets de $repo." >&2
    return 1
  fi
  if [[ -z "$ids" ]]; then
    return 0
  fi
  if [[ "$(wc -l <<<"$ids")" -gt 1 ]]; then
    echo "ERROR: hay varios rulesets con el nombre '$name' en $repo." >&2
    return 2
  fi
  printf '%s\n' "$ids"
}

ruleset_payload() {
  local name="$1" ref="$2" merge_method="$3" allow_deletion="$4"
  local deletion_rule=""

  if [[ "$allow_deletion" == "true" ]]; then
    deletion_rule='    {"type": "deletion"},'
  fi

  cat <<JSON
{
  "name": "$name",
  "target": "branch",
  "enforcement": "active",
  "bypass_actors": [],
  "conditions": {
    "ref_name": {
      "include": ["$ref"],
      "exclude": []
    }
  },
  "rules": [
${deletion_rule}
    {"type": "non_fast_forward"},
    {
      "type": "pull_request",
      "parameters": {
        "allowed_merge_methods": ["$merge_method"],
        "dismiss_stale_reviews_on_push": true,
        "require_code_owner_review": false,
        "require_last_push_approval": false,
        "required_approving_review_count": 0,
        "required_review_thread_resolution": true
      }
    },
    {
      "type": "required_status_checks",
      "parameters": {
        "strict_required_status_checks_policy": true,
        "do_not_enforce_on_create": false,
        "required_status_checks": [
          {"context": "nix-validate", "integration_id": ${actions_integration_id}},
          {"context": "pr-policy", "integration_id": ${actions_integration_id}}
        ]
      }
    }
  ]
}
JSON
}

apply_ruleset() {
  local name="$1" ref="$2" merge_method="$3" allow_deletion="$4"
  local id payload

  if ! id="$(find_ruleset_id "$name")"; then
    echo "ERROR: no se pudo resolver el ruleset '$name' en $repo." >&2
    exit 1
  fi
  payload="$(ruleset_payload "$name" "$ref" "$merge_method" "$allow_deletion")"

  if [[ -z "$id" ]]; then
    echo "== Creando ruleset $name ($ref, merge=$merge_method, deletion=$allow_deletion) =="
    gh api -X POST "repos/$repo/rulesets" --input - >/dev/null <<<"$payload"
  else
    echo "== Actualizando ruleset $name (id=$id; $ref, merge=$merge_method, deletion=$allow_deletion) =="
    gh api -X PUT "repos/$repo/rulesets/$id" --input - >/dev/null <<<"$payload"
  fi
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

verify_ruleset() {
  local name="$1" ref="$2" merge_method="$3" allow_deletion="$4"
  local id summary expected rules_types

  if ! id="$(find_ruleset_id "$name")"; then
    report_error "ruleset '$name': no se pudo consultar en $repo"
    return
  fi
  if [[ -z "$id" ]]; then
    report_error "ruleset '$name': no existe en $repo"
    return
  fi

  if ! summary="$(gh api "repos/$repo/rulesets/$id" --jq '
    [
      .name,
      .target,
      .enforcement,
      ((.bypass_actors // []) | length),
      ((.conditions.ref_name.include // []) | sort | join(",")),
      ((.conditions.ref_name.exclude // []) | sort | join(",")),
      ((.rules | map(.type) | sort | join(","))),
      ([.rules[] | select(.type == "pull_request") | .parameters | (.allowed_merge_methods // []) | sort | join(",")] | join(";")),
      ([.rules[] | select(.type == "pull_request") | .parameters | (.dismiss_stale_reviews_on_push // false)] | map(tostring) | join(";")),
      ([.rules[] | select(.type == "pull_request") | .parameters | (.require_code_owner_review // false)] | map(tostring) | join(";")),
      ([.rules[] | select(.type == "pull_request") | .parameters | (.require_last_push_approval // false)] | map(tostring) | join(";")),
      ([.rules[] | select(.type == "pull_request") | .parameters | (.required_approving_review_count // -1)] | map(tostring) | join(";")),
      ([.rules[] | select(.type == "pull_request") | .parameters | (.required_review_thread_resolution // false)] | map(tostring) | join(";")),
      ([.rules[] | select(.type == "required_status_checks") | .parameters | (.strict_required_status_checks_policy // false)] | map(tostring) | join(";")),
      ([.rules[] | select(.type == "required_status_checks") | .parameters | (.do_not_enforce_on_create // false)] | map(tostring) | join(";")),
      ([.rules[] | select(.type == "required_status_checks") | .parameters | (.required_status_checks // [] | map(.context) | sort | join(","))] | join(";")),
      ([.rules[] | select(.type == "required_status_checks") | .parameters | (.required_status_checks // [] | map((.integration_id // 0) | tostring) | sort | join(","))] | join(";"))
    ] | map(tostring) | join("|")
  ')"; then
    report_error "ruleset '$name' (id=$id): no se pudo consultar el detalle"
    return
  fi

  rules_types="deletion,non_fast_forward,pull_request,required_status_checks"
  if [[ "$allow_deletion" == "false" ]]; then
    rules_types="non_fast_forward,pull_request,required_status_checks"
  fi
  expected="$name|branch|active|0|$ref||$rules_types|$merge_method|true|false|false|0|true|true|false|$required_contexts|${actions_integration_id},${actions_integration_id}"
  if [[ "$summary" != "$expected" ]]; then
    report_error "ruleset '$name' (id=$id): configuración no coincide"
    echo "  obtenido: $summary" >&2
    echo "  esperado: $expected" >&2
    return
  fi

  echo "OK  ruleset $name (id=$id): active, target=branch, $ref, merge=$merge_method, deletion=$allow_deletion, bypass_actors=[], checks strict [$required_contexts] (GitHub Actions ${actions_integration_id})"
}

remove_classic_protection() {
  local branch="$1"
  local encoded_branch="${branch//\//%2F}"
  local response status delete_response

  echo "== Retirando protección clásica de $branch =="
  if response="$(gh api -i "repos/$repo/branches/$encoded_branch/protection" 2>&1)"; then
    if ! delete_response="$(gh api -X DELETE "repos/$repo/branches/$encoded_branch/protection" 2>&1)"; then
      report_error "rama $branch: no se pudo eliminar la protección clásica: $delete_response"
      return
    fi
    echo "OK  rama $branch: protección clásica eliminada"
  else
    status="$(printf '%s\n' "$response" | head -n 1 | awk '{print $2}')"
    if [[ "$status" == "404" ]]; then
      echo "OK  rama $branch: ya sin protección clásica (404)"
    else
      report_error "rama $branch: error al consultar la protección clásica para retirarla (status '$status')"
    fi
  fi
}

verify_no_classic_protection() {
  local branch="$1"
  local encoded_branch="${branch//\//%2F}"
  local response status

  if response="$(gh api -i "repos/$repo/branches/$encoded_branch/protection" 2>&1)"; then
    report_error "rama $branch: la protección clásica sigue activa (GET /protection no devuelve 404)"
    return
  fi
  status="$(printf '%s\n' "$response" | head -n 1 | awk '{print $2}')"
  if [[ "$status" != "404" ]]; then
    report_error "rama $branch: no se pudo verificar la ausencia de protección clásica (status '$status')"
    return
  fi
  echo "OK  rama $branch: sin protección clásica (404)"
}

verify_branch_protected() {
  local branch="$1"
  local encoded_branch="${branch//\//%2F}"
  local protected

  if ! protected="$(gh api "repos/$repo/branches/$encoded_branch" --jq '.protected')"; then
    report_error "rama $branch: no se pudo consultar en $repo"
    return
  fi
  if [[ "$protected" != "true" ]]; then
    report_error "rama $branch: protected=$protected (esperado true)"
    return
  fi
  echo "OK  rama $branch: protected=true"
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

echo "== Comprobando que existen main, dev y qa/staging =="
require_branch "main"
require_branch "dev"
require_branch "qa/staging"

echo "== Aplicando rulesets por rama =="
apply_ruleset "proteccion-main" "refs/heads/main" "merge" "true"
apply_ruleset "proteccion-dev" "refs/heads/dev" "squash" "true"
apply_ruleset "proteccion-qa-staging" "refs/heads/qa/staging" "merge" "false"

echo
echo "== Verificando rulesets activos antes de retirar la protección clásica =="
verify_ruleset "proteccion-main" "refs/heads/main" "merge" "true"
verify_ruleset "proteccion-dev" "refs/heads/dev" "squash" "true"
verify_ruleset "proteccion-qa-staging" "refs/heads/qa/staging" "merge" "false"
if (( verify_errors > 0 )); then
  echo "ERROR: los rulesets no se verificaron; se conserva la protección clásica existente para no dejar las ramas sin protección." >&2
  exit 1
fi

echo
echo "== Retirando la protección clásica antigua (los rulesets ya están activos) =="
remove_classic_protection "main"
remove_classic_protection "dev"
remove_classic_protection "qa/staging"

echo
echo "== Verificando configuración remota en $repo =="
verify_repo
verify_labels
verify_ruleset "proteccion-main" "refs/heads/main" "merge" "true"
verify_ruleset "proteccion-dev" "refs/heads/dev" "squash" "true"
verify_ruleset "proteccion-qa-staging" "refs/heads/qa/staging" "merge" "false"
verify_no_classic_protection "main"
verify_no_classic_protection "dev"
verify_no_classic_protection "qa/staging"
verify_branch_protected "main"
verify_branch_protected "dev"
verify_branch_protected "qa/staging"

echo
if (( verify_errors > 0 )); then
  echo "ERROR: verificación fallida con $verify_errors problema(s)." >&2
  exit 1
fi

echo "OK: rulesets aplicados y verificados en main, dev y qa/staging; protección clásica retirada."
echo "ADVERTENCIA: bypass_actors=[] y los rulesets activos bloquean pushes directos y merges fuera de PR (también para el admin); main/qa usan merge commit y dev usa squash."
echo "qa/staging es temporal: su ruleset no incluye la regla deletion, así que puede borrarse tras promover a main; al recrearla, reejecuta este script."
