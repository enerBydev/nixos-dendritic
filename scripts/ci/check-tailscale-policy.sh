#!/usr/bin/env bash
# Valida la política de Tailscale/UDP 41641 por host:
#   - enerbydev: openFirewall=true y allowedUDPPorts incluye 41641 (+ 5353 mDNS)
#   - enerbywork/enerbyserver: openFirewall=false y sin UDP 41641
#   - enerbyservice: openFirewall=false y allowedUDPPorts=[443] (sin 41641)
#   - los 4: trustedInterfaces incluye tailscale0 y lo, sin duplicados
set -euo pipefail
cd "$(dirname "$0")/../.."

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

if ! policy_json="$(nix eval --json .#nixosConfigurations \
  --apply 'cfgs: builtins.mapAttrs (_h: c: {
    openFirewall = c.config.services.tailscale.openFirewall;
    port = c.config.services.tailscale.port;
    udp = c.config.networking.firewall.allowedUDPPorts;
    trusted = c.config.networking.firewall.trustedInterfaces;
  }) cfgs' 2>/dev/null)"; then
  die "No se pudo evaluar la política de Tailscale de los hosts."
fi

if jq -e '.enerbydev.openFirewall == true' <<<"$policy_json" >/dev/null; then
  echo "OK  enerbydev: services.tailscale.openFirewall = true"
else
  echo "ERROR enerbydev: services.tailscale.openFirewall debe ser true: $(jq -c '.enerbydev.openFirewall' <<<"$policy_json")" >&2
  failures=$((failures + 1))
fi

if jq -e '.enerbydev.udp | (index(41641) != null) and (index(5353) != null)' <<<"$policy_json" >/dev/null; then
  echo "OK  enerbydev: allowedUDPPorts incluye 41641 (Tailscale directo) y 5353 (mDNS)"
else
  echo "ERROR enerbydev: allowedUDPPorts debe incluir 41641 y 5353: $(jq -c '.enerbydev.udp' <<<"$policy_json")" >&2
  failures=$((failures + 1))
fi

for host in enerbywork enerbyserver enerbyservice; do
  if jq -e --arg host "$host" '.[$host].openFirewall == false' <<<"$policy_json" >/dev/null; then
    echo "OK  ${host}: services.tailscale.openFirewall = false"
  else
    echo "ERROR ${host}: services.tailscale.openFirewall debe ser false: $(jq -c --arg host "$host" '.[$host].openFirewall' <<<"$policy_json")" >&2
    failures=$((failures + 1))
  fi
done

for host in enerbywork enerbyserver; do
  if jq -e --arg host "$host" '(.[$host].udp | index(41641)) == null' <<<"$policy_json" >/dev/null; then
    echo "OK  ${host}: allowedUDPPorts sin 41641 ($(jq -c --arg host "$host" '.[$host].udp' <<<"$policy_json"))"
  else
    echo "ERROR ${host}: allowedUDPPorts no debe incluir 41641: $(jq -c --arg host "$host" '.[$host].udp' <<<"$policy_json")" >&2
    failures=$((failures + 1))
  fi
done

if jq -e '.enerbyservice.udp | sort == [443]' <<<"$policy_json" >/dev/null; then
  echo "OK  enerbyservice: allowedUDPPorts = [443] (sin 41641)"
else
  echo "ERROR enerbyservice: allowedUDPPorts debe ser exactamente [443]: $(jq -c '.enerbyservice.udp' <<<"$policy_json")" >&2
  failures=$((failures + 1))
fi

for host in enerbydev enerbywork enerbyserver enerbyservice; do
  if jq -e --arg host "$host" '
    .[$host].trusted |
    (index("tailscale0") != null) and
    (index("lo") != null) and
    (length == (unique | length))
  ' <<<"$policy_json" >/dev/null; then
    echo "OK  ${host}: trustedInterfaces incluye tailscale0 y lo sin duplicados ($(jq -c --arg host "$host" '.[$host].trusted' <<<"$policy_json"))"
  else
    echo "ERROR ${host}: trustedInterfaces debe incluir tailscale0 y lo sin duplicados: $(jq -c --arg host "$host" '.[$host].trusted' <<<"$policy_json")" >&2
    failures=$((failures + 1))
  fi
done

echo
if ((failures > 0)); then
  echo "ERROR: política de Tailscale/UDP 41641 incorrecta (${failures} problema(s))." >&2
  exit 1
fi

echo "OK política Tailscale: dev directo (UDP 41641), work/server/service cerrados (DERP/relay) y tailscale0 trusted en los 4"
