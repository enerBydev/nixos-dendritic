#!/usr/bin/env bash
# Configura en GitHub (requiere `gh auth login` con permisos de admin) los
# controles de cadena de suministro del repositorio y verifica al final que
# la API refleja lo configurado:
#   - Dependabot alerts (vulnerability alerts) y security updates.
#   - Secret scanning, push protection, non-provider patterns y validity checks.
#   - GitHub Actions restringido a acciones seleccionadas y SHA pinning.
#   - Allowlist explícita de las acciones usadas por los workflows actuales.
#   - Comprobación de que todos los `uses:` de .github/workflows están pineados
#     a un SHA de 40 hex y permitidos por la allowlist.
#
# Uso: ./scripts/github/configure-supply-chain.sh [owner/repo]
#
# - Idempotente: puede ejecutarse varias veces sin efectos problemáticos.
# - Verifica settings finales con `gh api` y termina con código distinto de 0
#   si algo no coincide.
set -euo pipefail

repo="${1:-enerBydev/nixos-dendritic}"
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "${script_dir}/../.." && pwd)"
workflows_dir="${repo_root}/.github/workflows"

github_owned_allowed="true"
verified_allowed="false"
patterns_allowed=(
  "actions/checkout@*"
  "DeterminateSystems/nix-installer-action@*"
  "googleapis/release-please-action@*"
)

if ! command -v gh >/dev/null 2>&1; then
  echo "ERROR: falta gh CLI. Instálalo y ejecuta 'gh auth login'." >&2
  exit 1
fi

if ! gh auth status >/dev/null 2>&1; then
  echo "ERROR: gh no está autenticado. Ejecuta 'gh auth login'." >&2
  exit 1
fi

verify_errors=0
verify_warnings=0

report_error() {
  echo "ERROR: $*" >&2
  verify_errors=$((verify_errors + 1))
}

report_warning() {
  echo "WARN: $*" >&2
  verify_warnings=$((verify_warnings + 1))
}

api_status() {
  local method="$1"
  local endpoint="$2"
  local response status

  if response="$(gh api -i -X "${method}" "${endpoint}" 2>&1)"; then
    status="$(printf '%s\n' "$response" | head -n 1 | awk '{print $2}')"
  else
    status="$(printf '%s\n' "$response" | head -n 1 | awk '{print $2}')"
  fi
  printf '%s\n' "${status:-unknown}"
}

enable_vulnerability_alerts() {
  echo "== Habilitando vulnerability alerts (Dependabot alerts) =="
  gh api -X PUT "repos/${repo}/vulnerability-alerts" >/dev/null
}

verify_vulnerability_alerts() {
  local status
  status="$(api_status GET "repos/${repo}/vulnerability-alerts")"
  if [[ "${status}" == "204" || "${status}" == "200" ]]; then
    echo "OK  vulnerability alerts habilitadas (GET /vulnerability-alerts -> HTTP ${status})"
  else
    report_error "vulnerability alerts no verificadas (GET /vulnerability-alerts -> HTTP ${status}; esperado 204/200)"
  fi
}

enable_dependabot_security_updates() {
  echo "== Habilitando Dependabot security updates =="
  gh api -X PUT "repos/${repo}/automated-security-fixes" >/dev/null
}

verify_dependabot_security_updates() {
  local repo_status endpoint_status

  if ! repo_status="$(gh api "repos/${repo}" --jq '.security_and_analysis.dependabot_security_updates.status // "missing"')"; then
    report_error "no se pudo consultar repos/${repo} para verificar Dependabot security updates"
    return
  fi
  if ! endpoint_status="$(gh api "repos/${repo}/automated-security-fixes" --jq '.enabled // false')"; then
    report_error "no se pudo consultar automated-security-fixes en ${repo}"
    return
  fi
  if [[ "${repo_status}" != "enabled" || "${endpoint_status}" != "true" ]]; then
    report_error "Dependabot security updates incorrecto: security_and_analysis=${repo_status} (esperado enabled), automated-security-fixes.enabled=${endpoint_status} (esperado true)"
  else
    echo "OK  Dependabot security updates: security_and_analysis=enabled, automated-security-fixes.enabled=true"
  fi
}

enable_secret_scanning() {
  local current
  echo "== Consultando security_and_analysis actual y habilitando secret scanning =="
  if current="$(gh api "repos/${repo}" --jq '.security_and_analysis // {}')"; then
    echo "-- estado previo: ${current}"
  fi
  # Solo se envía security_and_analysis para no pisar otros campos del repo.
  gh api -X PATCH "repos/${repo}" --input - >/dev/null <<'JSON'
{
  "security_and_analysis": {
    "secret_scanning": {
      "status": "enabled"
    },
    "secret_scanning_push_protection": {
      "status": "enabled"
    },
    "secret_scanning_non_provider_patterns": {
      "status": "enabled"
    },
    "secret_scanning_validity_checks": {
      "status": "enabled"
    }
  }
}
JSON
}

verify_secret_scanning() {
  local summary expected base_status push_status non_provider_status validity_status
  expected="enabled|enabled"
  if ! summary="$(gh api "repos/${repo}" --jq '
    [
      (.security_and_analysis.secret_scanning.status // "missing"),
      (.security_and_analysis.secret_scanning_push_protection.status // "missing"),
      (.security_and_analysis.secret_scanning_non_provider_patterns.status // "missing"),
      (.security_and_analysis.secret_scanning_validity_checks.status // "missing")
    ] | join("|")')"; then
    report_error "no se pudo consultar security_and_analysis en repos/${repo}"
    return
  fi
  IFS='|' read -r base_status push_status non_provider_status validity_status <<<"${summary}"
  if [[ "${base_status}|${push_status}" != "${expected}" ]]; then
    report_error "secret scanning incorrecto: secret_scanning=${base_status}, push_protection=${push_status} (esperado enabled|enabled)"
  else
    echo "OK  secret scanning: secret_scanning y push_protection enabled"
  fi
  # En repos personales sin entitlement de Secret Protection, GitHub acepta el
  # PATCH de estos dos campos con HTTP 200 pero no los aplica (verificado con
  # gh api: se quedan en disabled). Se documenta la desviación y no se oculta.
  if [[ "${non_provider_status}" == "enabled" ]]; then
    echo "OK  secret scanning: non_provider_patterns enabled"
  else
    report_warning "non_provider_patterns=${non_provider_status}: aceptado el PATCH pero GitHub no aplica el cambio en este repo (limitación de cuenta/repo; configurar en Settings → Code security si está disponible)"
  fi
  if [[ "${validity_status}" == "enabled" ]]; then
    echo "OK  secret scanning: validity_checks enabled"
  else
    report_warning "validity_checks=${validity_status}: aceptado el PATCH pero GitHub no aplica el cambio en este repo (limitación de cuenta/repo; configurar en Settings → Code security si está disponible)"
  fi
}

enable_actions_restrictions() {
  echo "== Restringiendo GitHub Actions a acciones seleccionadas con SHA pinning =="
  gh api -X PUT "repos/${repo}/actions/permissions" --input - >/dev/null <<'JSON'
{
  "enabled": true,
  "allowed_actions": "selected",
  "sha_pinning_required": true
}
JSON

  local joined pattern json_patterns=""
  for pattern in "${patterns_allowed[@]}"; do
    if [[ -n "${json_patterns}" ]]; then
      json_patterns+=","
    fi
    json_patterns+="\"${pattern}\""
  done

  gh api -X PUT "repos/${repo}/actions/permissions/selected-actions" --input - >/dev/null <<JSON
{
  "github_owned_allowed": ${github_owned_allowed},
  "verified_allowed": ${verified_allowed},
  "patterns_allowed": [${json_patterns}]
}
JSON
  joined="$(IFS=','; printf '%s' "${patterns_allowed[*]}")"
  echo "-- allowlist configurada: github_owned_allowed=${github_owned_allowed}, verified_allowed=${verified_allowed}, patterns_allowed=${joined}"
}

verify_actions_permissions() {
  local summary expected
  expected="true|selected|true"
  if ! summary="$(gh api "repos/${repo}/actions/permissions" --jq '[.enabled, .allowed_actions, .sha_pinning_required] | map(tostring) | join("|")')"; then
    report_error "no se pudieron consultar los permisos de Actions en repos/${repo}"
    return
  fi
  if [[ "${summary}" != "${expected}" ]]; then
    report_error "permisos de Actions incorrectos: obtenido '${summary}', esperado '${expected}' (enabled|allowed_actions|sha_pinning_required)"
  else
    echo "OK  Actions: enabled=true, allowed_actions=selected, sha_pinning_required=true"
  fi
}

verify_selected_actions() {
  local summary expected sorted_patterns
  sorted_patterns="$(printf '%s\n' "${patterns_allowed[@]}" | LC_ALL=C sort | paste -sd, -)"
  expected="${github_owned_allowed}|${verified_allowed}|${sorted_patterns}"
  if ! summary="$(gh api "repos/${repo}/actions/permissions/selected-actions" --jq '[.github_owned_allowed, .verified_allowed, ((.patterns_allowed // []) | sort | join(","))] | map(tostring) | join("|")')"; then
    report_error "no se pudo consultar la allowlist de Actions en repos/${repo}"
    return
  fi
  if [[ "${summary}" != "${expected}" ]]; then
    report_error "allowlist de Actions incorrecta: obtenido '${summary}', esperado '${expected}'"
  else
    echo "OK  selected-actions: github_owned_allowed=${github_owned_allowed}, verified_allowed=${verified_allowed}, patterns_allowed=[${sorted_patterns}]"
  fi
}

workflow_action_allowed() {
  local action_repo="$1"
  local pattern

  for pattern in "${patterns_allowed[@]}"; do
    if [[ "${pattern}" == "${action_repo}@*" ]]; then
      return 0
    fi
  done
  if [[ "${github_owned_allowed}" == "true" && "${action_repo}" == actions/* ]]; then
    return 0
  fi
  return 1
}

verify_workflow_pins() {
  local uses_list use action_repo ref pinned_count=0
  if [[ ! -d "${workflows_dir}" ]]; then
    report_error "no existe el directorio de workflows: ${workflows_dir}"
    return
  fi
  mapfile -t uses_list < <(grep -hE '^[[:space:]]*uses:[[:space:]]*' "${workflows_dir}"/*.yml | sed -E 's/^[[:space:]]*uses:[[:space:]]*//')
  if (( ${#uses_list[@]} == 0 )); then
    report_error "no se encontraron líneas 'uses:' en ${workflows_dir}"
    return
  fi
  for use in "${uses_list[@]}"; do
    if [[ "${use}" =~ ^([^@[:space:]]+)@([0-9a-f]{40})([[:space:]]*#.*)?$ ]]; then
      action_repo="${BASH_REMATCH[1]}"
      ref="${BASH_REMATCH[2]}"
      pinned_count=$((pinned_count + 1))
      if ! workflow_action_allowed "${action_repo}"; then
        report_error "acción no permitida por la allowlist: ${action_repo}@${ref}"
      fi
    else
      report_error "uses no pineado a SHA de 40 hex: ${use}"
    fi
  done
  echo "OK  workflows: ${pinned_count} uses pineados a SHA de 40 hex y permitidos por la allowlist"
}

echo "== Configurando cadena de suministro en ${repo} =="
enable_vulnerability_alerts
enable_dependabot_security_updates
enable_secret_scanning
enable_actions_restrictions

echo
echo "== Verificando configuración final en ${repo} =="
verify_vulnerability_alerts
verify_dependabot_security_updates
verify_secret_scanning
verify_actions_permissions
verify_selected_actions
verify_workflow_pins

echo
if (( verify_errors > 0 )); then
  echo "ERROR: verificación fallida con ${verify_errors} problema(s)." >&2
  exit 1
fi

if (( verify_warnings > 0 )); then
  echo "OK con ${verify_warnings} advertencia(s): el resto de controles quedó aplicado y verificado en ${repo}."
else
  echo "OK: cadena de suministro aplicada y verificada en ${repo}."
fi
echo "Recuerda: si se añade una acción nueva a un workflow, debe pinearse por SHA y añadirse a patterns_allowed en este script."
