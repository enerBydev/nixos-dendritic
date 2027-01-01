#!/usr/bin/env bash
# Configura en GitHub (requiere `gh auth login` con permisos de admin) la
# protección del repositorio de documentación pública mediante un ruleset
# activo sobre `refs/heads/main`, y verifica al final que la API refleja lo
# configurado.
#
# Uso: ./scripts/github/configure-docs-protection.sh [owner/repo-docs-public]
#
# - Ámbito por defecto: enerBydev/nixos-dendritic-docs-public, rama main.
# - Idempotente: crea el ruleset `proteccion-docs-main` si no existe o lo
#   actualiza por PUT si ya existe.
# - Reglas: deletion y non_fast_forward bloqueados, PR obligatorio con merge
#   commit (`allowed_merge_methods=["merge"]`), conversaciones resueltas, 0
#   revisiones aprobatorias y check strict `docs-validate` de GitHub Actions
#   (app 15368); bypass_actors=[] (sin bypass para admin).
# - Retira la protección clásica antigua si existiera para dejar solo el
#   ruleset, y verifica que la API devuelva 404 en /protection.
# - Comprueba también docs-internal: en el plan gratuito GitHub responde HTTP
#   403 a rulesets/branch protection de repositorios privados; se registra como
#   WARN sin fallar, porque la limitación es del plan y no del script.
# - Si alguna verificación no coincide, termina con código distinto de 0.
set -euo pipefail

repo="${1:-enerBydev/nixos-dendritic-docs-public}"
internal_repo="enerBydev/nixos-dendritic-docs-internal"
branch="main"
ref="refs/heads/${branch}"
ruleset_name="proteccion-docs-main"
check_context="docs-validate"
actions_integration_id="15368"
required_contexts="$check_context"

if ! command -v gh >/dev/null 2>&1; then
  echo "ERROR: falta gh CLI. Instálalo y ejecuta 'gh auth login'." >&2
  exit 1
fi

if ! command -v jq >/dev/null 2>&1; then
  echo "ERROR: falta jq." >&2
  exit 1
fi

if ! gh auth status >/dev/null 2>&1; then
  echo "ERROR: gh no está autenticado. Ejecuta 'gh auth login'." >&2
  exit 1
fi

verify_errors=0

report_error() {
  echo "ERROR: $*" >&2
  verify_errors=$((verify_errors + 1))
}

require_branch() {
  if ! gh api "repos/$repo/branches/$branch" >/dev/null 2>&1; then
    echo "ERROR: la rama '$branch' no existe en $repo." >&2
    exit 1
  fi
}

find_ruleset_id() {
  local ids

  if ! ids="$(gh api "repos/$repo/rulesets?per_page=100" --jq ".[] | select(.name == \"$ruleset_name\") | .id")"; then
    echo "ERROR: no se pudieron consultar los rulesets de $repo." >&2
    return 1
  fi
  if [[ -z "$ids" ]]; then
    return 0
  fi
  if [[ "$(wc -l <<<"$ids")" -gt 1 ]]; then
    echo "ERROR: hay varios rulesets con el nombre '$ruleset_name' en $repo." >&2
    return 2
  fi
  printf '%s\n' "$ids"
}

ruleset_payload() {
  cat <<JSON
{
  "name": "$ruleset_name",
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
    {"type": "deletion"},
    {"type": "non_fast_forward"},
    {
      "type": "pull_request",
      "parameters": {
        "allowed_merge_methods": ["merge"],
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
          {"context": "$check_context", "integration_id": $actions_integration_id}
        ]
      }
    }
  ]
}
JSON
}

apply_ruleset() {
  local id payload

  if ! id="$(find_ruleset_id)"; then
    echo "ERROR: no se pudo resolver el ruleset '$ruleset_name' en $repo." >&2
    exit 1
  fi
  payload="$(ruleset_payload)"

  if [[ -z "$id" ]]; then
    echo "== Creando ruleset $ruleset_name ($ref, merge=commit) =="
    gh api -X POST "repos/$repo/rulesets" --input - >/dev/null <<<"$payload"
  else
    echo "== Actualizando ruleset $ruleset_name (id=$id; $ref, merge=commit) =="
    gh api -X PUT "repos/$repo/rulesets/$id" --input - >/dev/null <<<"$payload"
  fi
}

verify_ruleset() {
  local id summary expected rules_types

  if ! id="$(find_ruleset_id)"; then
    report_error "ruleset '$ruleset_name': no se pudo consultar en $repo"
    return
  fi
  if [[ -z "$id" ]]; then
    report_error "ruleset '$ruleset_name': no existe en $repo"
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
    report_error "ruleset '$ruleset_name' (id=$id): no se pudo consultar el detalle"
    return
  fi

  rules_types="deletion,non_fast_forward,pull_request,required_status_checks"
  expected="$ruleset_name|branch|active|0|$ref||$rules_types|merge|true|false|false|0|true|true|false|$required_contexts|${actions_integration_id}"
  if [[ "$summary" != "$expected" ]]; then
    report_error "ruleset '$ruleset_name' (id=$id): configuración no coincide"
    echo "  obtenido: $summary" >&2
    echo "  esperado: $expected" >&2
    return
  fi

  echo "OK  ruleset $ruleset_name (id=$id): active, target=branch, $ref, merge=commit, bypass_actors=[], checks strict [$required_contexts] (GitHub Actions ${actions_integration_id})"
}

remove_classic_protection() {
  local response status delete_response

  echo "== Retirando protección clásica de $branch =="
  if response="$(gh api -i "repos/$repo/branches/$branch/protection" 2>&1)"; then
    if ! delete_response="$(gh api -X DELETE "repos/$repo/branches/$branch/protection" 2>&1)"; then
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
  local response status

  if response="$(gh api -i "repos/$repo/branches/$branch/protection" 2>&1)"; then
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
  local protected

  if ! protected="$(gh api "repos/$repo/branches/$branch" --jq '.protected')"; then
    report_error "rama $branch: no se pudo consultar en $repo"
    return
  fi
  if [[ "$protected" != "true" ]]; then
    report_error "rama $branch: protected=$protected (esperado true)"
    return
  fi
  echo "OK  rama $branch: protected=true"
}

check_internal_limitation() {
  local response status branch_response

  echo "== Comprobando protección de $internal_repo (informativo) =="
  if branch_response="$(gh api "repos/$internal_repo/branches/$branch" --jq '.protected' 2>&1)"; then
    echo "INFO $internal_repo rama $branch: protected=$branch_response"
  else
    echo "WARN no se pudo consultar la rama $branch de $internal_repo: $branch_response"
  fi

  if response="$(gh api "repos/$internal_repo/rulesets?per_page=100" 2>&1)"; then
    echo "INFO $internal_repo rulesets accesibles: $response"
  else
    if [[ "$response" == *"HTTP 403"* || "$response" == *'"status":"403"'* ]]; then
      echo "WARN $internal_repo es privado en plan gratuito: la API de rulesets devuelve HTTP 403 (limitación del plan)."
      echo "     Controles alternativos documentados: repo privado, CODEOWNERS, CI local/remoto de docs y revisión en el repo principal."
    else
      echo "WARN no se pudo consultar rulesets de $internal_repo: $response"
    fi
  fi

  if response="$(gh api "repos/$internal_repo/branches/$branch/protection" 2>&1)"; then
    echo "INFO $internal_repo branch protection accesible."
  else
    if [[ "$response" == *"HTTP 403"* || "$response" == *'"status":"403"'* ]]; then
      echo "WARN $internal_repo: branch protection clásica devuelve HTTP 403 (limitación del plan gratuito)."
    else
      echo "WARN no se pudo consultar la protección clásica de $internal_repo: $response"
    fi
  fi
}

echo "== Comprobando que existe la rama $branch en $repo =="
require_branch

echo "== Aplicando ruleset $ruleset_name en $repo =="
apply_ruleset

echo
echo "== Verificando ruleset activo antes de retirar la protección clásica =="
verify_ruleset
if (( verify_errors > 0 )); then
  echo "ERROR: el ruleset no se verificó; se conserva cualquier protección clásica existente." >&2
  exit 1
fi

echo
echo "== Retirando protección clásica antigua si existe (el ruleset ya está activo) =="
remove_classic_protection

echo
echo "== Verificando configuración remota en $repo =="
verify_ruleset
verify_no_classic_protection
verify_branch_protected
check_internal_limitation

echo
if (( verify_errors > 0 )); then
  echo "ERROR: verificación fallida con $verify_errors problema(s)." >&2
  exit 1
fi

echo "OK: ruleset $ruleset_name aplicado y verificado en $repo ($ref); check strict $check_context (app $actions_integration_id), merge commit y sin bypass."
echo "ADVERTENCIA: bypass_actors=[] bloquea pushes directos a main (también para el admin); los cambios entran por PR con docs-validate en verde."
