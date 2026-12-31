#!/usr/bin/env bash
# Valida el acceso a los servicios internos de `enerbyserver`:
#   - Forgejo (3000), Grafana (3001), Prometheus (9090) y Loki (3100) no se
#     abren en la interfaz LAN (`dendritic.lanInterface`): quedan sólo por
#     `tailscale0` (trusted, cifrado con WireGuard) y loopback;
#   - la interfaz LAN conserva exactamente las reglas legítimas (SSH 22,
#     Harmonia 5000 y NAS/Samba/NFS TCP/UDP), sin puertos globales abiertos;
#   - `trustedInterfaces` contiene `tailscale0` sin duplicados;
#   - Forgejo, Grafana, Prometheus, Loki, Alloy y forgejo-runner están
#     habilitados y las URLs internas siguen siendo las esperadas.
#
# Uso:
#   ./scripts/ci/check-server-access.sh [ruta-del-repo]
#
# Sin argumento usa la raíz del propio script. El argumento opcional permite
# ejecutarlo contra una copia temporal (p. ej. para pruebas negativas).
set -euo pipefail

repo="${1:-$(cd "$(dirname "$0")/../.." && pwd)}"
repo="$(cd "$repo" && pwd)"
cd "$repo"

host="enerbyserver"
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

# La expresión Nix va en comillas simples a propósito; `${lan}` es
# interpolación Nix, no de bash.
# shellcheck disable=SC2016
if ! eval_json="$(SERVER_ACCESS_REPO="$repo" nix eval --impure --json --expr '
let
  src = builtins.getEnv "SERVER_ACCESS_REPO";
  flake = builtins.getFlake ("git+file://" + src);
  inputs = flake.inputs // { self = flake; };
  fp = inputs.flake-parts;
  tree = inputs.import-tree (src + "/modules");
  ev = fp.lib.evalFlakeModule {
    inherit inputs;
    self = flake;
    moduleLocation = src + "/flake.nix";
  } { imports = [ tree ]; };
  c = ev.config.flake.nixosConfigurations.enerbyserver.config;
  lan = ev.config.dendritic.lanInterface;
in {
  lanInterface = lan;
  lanTcp = c.networking.firewall.interfaces."${lan}".allowedTCPPorts;
  lanUdp = c.networking.firewall.interfaces."${lan}".allowedUDPPorts;
  globalTcp = c.networking.firewall.allowedTCPPorts;
  globalUdp = c.networking.firewall.allowedUDPPorts;
  trusted = c.networking.firewall.trustedInterfaces;
  forgejo = c.services.forgejo.enable;
  runner = c.services.forgejo-runner.instances.default.enable;
  grafana = c.services.grafana.enable;
  prometheus = c.services.prometheus.enable;
  loki = c.services.loki.enable;
  alloy = c.services.alloy.enable;
  forgejoRootUrl = c.services.forgejo.settings.server.ROOT_URL;
  grafanaRootUrl = c.services.grafana.settings.server.root_url;
  runnerUrl = c.services.forgejo-runner.instances.default.settings.server.connections.default.url;
}
' 2>/dev/null)"; then
  die "No se pudo evaluar el acceso y los servicios internos de '${host}'."
fi

lan_interface="$(jq -r '.lanInterface' <<<"$eval_json")"

# 1. Ningún panel/servicio interno abierto en TCP/UDP de la interfaz LAN.
if jq -e '
  ([.lanTcp, .lanUdp] | add | map(select(. == 3000 or . == 3001 or . == 9090 or . == 3100)) | length) == 0
' <<<"$eval_json" >/dev/null; then
  echo "OK  ${host}: 3000/3001/9090/3100 no se abren en la interfaz LAN ('${lan_interface}')"
else
  echo "ERROR ${host}: panel/servicio interno abierto en LAN ('${lan_interface}'): tcp=$(jq -c --arg lan "$lan_interface" '.lanTcp' <<<"$eval_json") udp=$(jq -c '.lanUdp' <<<"$eval_json")" >&2
  failures=$((failures + 1))
fi

# 2. La interfaz LAN conserva sólo las reglas legítimas (SSH, Harmonia y NAS).
if jq -e '
  (.lanTcp | sort) == [22, 111, 139, 445, 2049, 5000, 20048, 32765, 32769] and
  (.lanUdp | sort) == [111, 137, 138, 2049, 20048, 32765, 32769]
' <<<"$eval_json" >/dev/null; then
  echo "OK  ${host}: LAN ('${lan_interface}') sólo abre SSH(22), Harmonia(5000) y NAS (TCP/UDP esperados)"
else
  echo "ERROR ${host}: puertos LAN inesperados en '${lan_interface}': tcp=$(jq -c '.lanTcp' <<<"$eval_json") udp=$(jq -c '.lanUdp' <<<"$eval_json")" >&2
  failures=$((failures + 1))
fi

# 3. Sin puertos globales abiertos (cero exposición a internet/LAN fuera de interfaz).
if jq -e '.globalTcp == [] and .globalUdp == []' <<<"$eval_json" >/dev/null; then
  echo "OK  ${host}: allowedTCPPorts/allowedUDPPorts globales vacíos"
else
  echo "ERROR ${host}: hay puertos globales abiertos: tcp=$(jq -c '.globalTcp' <<<"$eval_json") udp=$(jq -c '.globalUdp' <<<"$eval_json")" >&2
  failures=$((failures + 1))
fi

# 4. tailscale0 trusted y sin duplicados.
if jq -e '
  (.trusted | index("tailscale0") != null) and
  ((.trusted | length) == (.trusted | unique | length))
' <<<"$eval_json" >/dev/null; then
  echo "OK  ${host}: trustedInterfaces contiene tailscale0 sin duplicados ($(jq -c '.trusted' <<<"$eval_json"))"
else
  echo "ERROR ${host}: trustedInterfaces debe contener tailscale0 sin duplicados: $(jq -c '.trusted' <<<"$eval_json")" >&2
  failures=$((failures + 1))
fi

# 5. Servicios internos habilitados.
if jq -e '
  .forgejo == true and .runner == true and .grafana == true and
  .prometheus == true and .loki == true and .alloy == true
' <<<"$eval_json" >/dev/null; then
  echo "OK  ${host}: Forgejo, forgejo-runner, Grafana, Prometheus, Loki y Alloy habilitados"
else
  echo "ERROR ${host}: servicios internos deshabilitados: forgejo=$(jq -r '.forgejo' <<<"$eval_json") runner=$(jq -r '.runner' <<<"$eval_json") grafana=$(jq -r '.grafana' <<<"$eval_json") prometheus=$(jq -r '.prometheus' <<<"$eval_json") loki=$(jq -r '.loki' <<<"$eval_json") alloy=$(jq -r '.alloy' <<<"$eval_json")" >&2
  failures=$((failures + 1))
fi

# 6. URLs internas coherentes: HTTP tailnet para UI y loopback para el runner.
if jq -e '
  .forgejoRootUrl == "http://enerbyserver:3000/" and
  .grafanaRootUrl == "http://enerbyserver:3001/" and
  .runnerUrl == "http://127.0.0.1:3000"
' <<<"$eval_json" >/dev/null; then
  echo "OK  ${host}: ROOT_URL/root_url HTTP internos y runner por 127.0.0.1"
else
  echo "ERROR ${host}: URLs internas inesperadas: forgejo=$(jq -c '.forgejoRootUrl' <<<"$eval_json") grafana=$(jq -c '.grafanaRootUrl' <<<"$eval_json") runner=$(jq -c '.runnerUrl' <<<"$eval_json")" >&2
  failures=$((failures + 1))
fi

echo
if ((failures > 0)); then
  echo "ERROR: acceso a servicios internos de ${host} incorrecto (${failures} problema(s))." >&2
  exit 1
fi

echo "OK acceso interno de ${host}: paneles sólo por Tailscale/loopback, LAN sólo SSH/Harmonia/NAS y URLs coherentes"
