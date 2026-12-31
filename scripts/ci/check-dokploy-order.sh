#!/usr/bin/env bash
# Valida el orden y la protección del panel de Dokploy en `enerbyservice`:
#   - `dokploy-firewall-guard` arranca antes que `dokploy-bootstrap`;
#   - `dokploy-bootstrap` espera a `dokploy-firewall-guard`;
#   - el guard espera a docker/firewall y se activa en multi-user.target;
#   - el script del guard conserva las reglas raw del puerto 3000 para
#     iptables e ip6tables (idempotentes).
set -euo pipefail
cd "$(dirname "$0")/../.."

host="enerbyservice"
repo_root="${1:-$PWD}"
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
require_cmd grep

if ! services_json="$(nix eval --json "path:${repo_root}#nixosConfigurations.${host}.config.systemd.services" \
  --apply 's: {
    guardBefore = s."dokploy-firewall-guard".before;
    guardAfter = s."dokploy-firewall-guard".after;
    guardWantedBy = s."dokploy-firewall-guard".wantedBy;
    bootstrapAfter = s."dokploy-bootstrap".after;
    guardScript = s."dokploy-firewall-guard".script;
  }' 2>/dev/null)"; then
  die "No se pudo evaluar los servicios Dokploy de '${host}' en '${repo_root}'."
fi

if jq -e '.guardBefore | index("dokploy-bootstrap.service") != null' <<<"$services_json" >/dev/null; then
  echo "OK  ${host}: dokploy-firewall-guard va antes de dokploy-bootstrap.service"
else
  echo "ERROR ${host}: dokploy-firewall-guard.before debe incluir dokploy-bootstrap.service: $(jq -c '.guardBefore' <<<"$services_json")" >&2
  failures=$((failures + 1))
fi

if jq -e '.bootstrapAfter | index("dokploy-firewall-guard.service") != null' <<<"$services_json" >/dev/null; then
  echo "OK  ${host}: dokploy-bootstrap espera a dokploy-firewall-guard.service"
else
  echo "ERROR ${host}: dokploy-bootstrap.after debe incluir dokploy-firewall-guard.service: $(jq -c '.bootstrapAfter' <<<"$services_json")" >&2
  failures=$((failures + 1))
fi

if jq -e '
  (.guardAfter | index("docker.service") != null) and
  (.guardAfter | index("firewall.service") != null)
' <<<"$services_json" >/dev/null; then
  echo "OK  ${host}: dokploy-firewall-guard espera a docker.service y firewall.service"
else
  echo "ERROR ${host}: dokploy-firewall-guard.after debe incluir docker.service y firewall.service: $(jq -c '.guardAfter' <<<"$services_json")" >&2
  failures=$((failures + 1))
fi

if jq -e '.guardWantedBy | index("multi-user.target") != null' <<<"$services_json" >/dev/null; then
  echo "OK  ${host}: dokploy-firewall-guard está activo en multi-user.target"
else
  echo "ERROR ${host}: dokploy-firewall-guard.wantedBy debe incluir multi-user.target: $(jq -c '.guardWantedBy' <<<"$services_json")" >&2
  failures=$((failures + 1))
fi

guard_script="$(jq -r '.guardScript' <<<"$services_json")"
for family in iptables ip6tables; do
  for action in C I; do
    rule="${family} -t raw -${action} PREROUTING -p tcp --dport 3000 ! -i tailscale0 ! -i lo -j DROP"
    if grep -qF -- "$rule" <<<"$guard_script"; then
      echo "OK  ${host}: guard conserva regla raw (${family} -${action}) para 3000"
    else
      echo "ERROR ${host}: falta en el script del guard: ${rule}" >&2
      failures=$((failures + 1))
    fi
  done
done

echo
if ((failures > 0)); then
  echo "ERROR: orden o protección raw del panel Dokploy incorrectos en ${host} (${failures} problema(s))." >&2
  exit 1
fi

echo "OK ${host}: guard raw 3000 antes del bootstrap de Dokploy"
