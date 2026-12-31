#!/usr/bin/env bash
# Valida la postura de firewall del perfil hardened de `enerbywork`:
#   - sin puertos TCP/UDP abiertos a LAN/WAN
#   - Avahi/mDNS desactivado y sin abrir UDP/5353
#   - `tailscale0` presente en trustedInterfaces (SSH sólo por Tailscale)
set -euo pipefail
cd "$(dirname "$0")/../.."

host="enerbywork"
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

if ! firewall_json="$(nix eval --json ".#nixosConfigurations.${host}.config" \
  --apply 'c: {
    tcp = c.networking.firewall.allowedTCPPorts;
    udp = c.networking.firewall.allowedUDPPorts;
    trusted = c.networking.firewall.trustedInterfaces;
    avahiEnable = c.services.avahi.enable;
    avahiOpenFirewall = c.services.avahi.openFirewall;
  }' 2>/dev/null)"; then
  die "No se pudo evaluar el firewall de '${host}'."
fi

if jq -e '.tcp == []' <<<"$firewall_json" >/dev/null; then
  echo "OK  ${host}: allowedTCPPorts vacío"
else
  echo "ERROR ${host}: allowedTCPPorts debería estar vacío: $(jq -c '.tcp' <<<"$firewall_json")" >&2
  failures=$((failures + 1))
fi

if jq -e '.udp == []' <<<"$firewall_json" >/dev/null; then
  echo "OK  ${host}: allowedUDPPorts vacío"
else
  echo "ERROR ${host}: allowedUDPPorts debería estar vacío (mDNS/Avahi): $(jq -c '.udp' <<<"$firewall_json")" >&2
  failures=$((failures + 1))
fi

if jq -e '.avahiOpenFirewall == false' <<<"$firewall_json" >/dev/null; then
  echo "OK  ${host}: services.avahi.openFirewall = false"
else
  echo "ERROR ${host}: services.avahi.openFirewall debería ser false: $(jq -c '.avahiOpenFirewall' <<<"$firewall_json")" >&2
  failures=$((failures + 1))
fi

if jq -e '.avahiEnable == false' <<<"$firewall_json" >/dev/null; then
  echo "OK  ${host}: services.avahi.enable = false (mDNS desactivado)"
else
  echo "ERROR ${host}: services.avahi.enable debería ser false: $(jq -c '.avahiEnable' <<<"$firewall_json")" >&2
  failures=$((failures + 1))
fi

if jq -e '.trusted | index("tailscale0") != null' <<<"$firewall_json" >/dev/null; then
  echo "OK  ${host}: trustedInterfaces contiene tailscale0 ($(jq -c '.trusted' <<<"$firewall_json"))"
else
  echo "ERROR ${host}: trustedInterfaces no contiene tailscale0: $(jq -c '.trusted' <<<"$firewall_json")" >&2
  failures=$((failures + 1))
fi

echo
if ((failures > 0)); then
  echo "ERROR: firewall de ${host} con puertos abiertos o postura mDNS incorrecta (${failures} problema(s))." >&2
  exit 1
fi

echo "OK firewall de ${host}: sin puertos TCP/UDP, Avahi/mDNS desactivado y tailscale0 trusted"
