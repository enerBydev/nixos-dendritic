#!/usr/bin/env bash
# Valida la postura del edge público `enerbyservice`:
#   - firewall público sólo 80/443 TCP + 443 UDP (sin SSH 22);
#   - `tailscale0` trusted sin duplicados (SSH sólo por Tailscale);
#   - regresión de hardening SSH: sin password, root no, AllowUsers=enerby.
set -euo pipefail
cd "$(dirname "$0")/../.."

host="enerbyservice"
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

if ! edge_json="$(nix eval --json ".#nixosConfigurations.${host}.config" \
  --apply 'c: {
    tcp = c.networking.firewall.allowedTCPPorts;
    udp = c.networking.firewall.allowedUDPPorts;
    trusted = c.networking.firewall.trustedInterfaces;
    passwordAuthentication = c.services.openssh.settings.PasswordAuthentication;
    permitRootLogin = c.services.openssh.settings.PermitRootLogin;
    allowUsers = c.services.openssh.settings.AllowUsers;
  }' 2>/dev/null)"; then
  die "No se pudo evaluar el firewall y SSH de '${host}'."
fi

if jq -e '(.tcp | sort) == [80, 443]' <<<"$edge_json" >/dev/null; then
  echo "OK  ${host}: allowedTCPPorts = [80,443] (sin 22 público)"
else
  echo "ERROR ${host}: allowedTCPPorts debe ser exactamente [80,443]: $(jq -c '.tcp' <<<"$edge_json")" >&2
  failures=$((failures + 1))
fi

if jq -e '(.udp | sort) == [443]' <<<"$edge_json" >/dev/null; then
  echo "OK  ${host}: allowedUDPPorts = [443] (HTTP/3)"
else
  echo "ERROR ${host}: allowedUDPPorts debe ser exactamente [443]: $(jq -c '.udp' <<<"$edge_json")" >&2
  failures=$((failures + 1))
fi

if jq -e '
  (.trusted | index("tailscale0") != null) and
  ((.trusted | length) == (.trusted | unique | length))
' <<<"$edge_json" >/dev/null; then
  echo "OK  ${host}: trustedInterfaces contiene tailscale0 sin duplicados ($(jq -c '.trusted' <<<"$edge_json"))"
else
  echo "ERROR ${host}: trustedInterfaces debe contener tailscale0 sin duplicados: $(jq -c '.trusted' <<<"$edge_json")" >&2
  failures=$((failures + 1))
fi

if jq -e '.passwordAuthentication == false' <<<"$edge_json" >/dev/null; then
  echo "OK  ${host}: PasswordAuthentication = false"
else
  echo "ERROR ${host}: PasswordAuthentication debe ser false: $(jq -c '.passwordAuthentication' <<<"$edge_json")" >&2
  failures=$((failures + 1))
fi

if jq -e '.permitRootLogin == "no"' <<<"$edge_json" >/dev/null; then
  echo "OK  ${host}: PermitRootLogin = no"
else
  echo "ERROR ${host}: PermitRootLogin debe ser 'no': $(jq -c '.permitRootLogin' <<<"$edge_json")" >&2
  failures=$((failures + 1))
fi

if jq -e '.allowUsers == ["enerby"]' <<<"$edge_json" >/dev/null; then
  echo "OK  ${host}: AllowUsers = [enerby]"
else
  echo "ERROR ${host}: AllowUsers debe ser [\"enerby\"]: $(jq -c '.allowUsers' <<<"$edge_json")" >&2
  failures=$((failures + 1))
fi

echo
if ((failures > 0)); then
  echo "ERROR: edge público ${host} con exposición o hardening SSH incorrectos (${failures} problema(s))." >&2
  exit 1
fi

echo "OK edge público ${host}: sólo 80/443 TCP + 443 UDP, SSH sólo por Tailscale y hardening SSH activo"
