#!/usr/bin/env bash
# Valida la interfaz LAN de `enerbyserver` (`dendritic.lanInterface`):
#   - no quedan referencias hardcodeadas a `interfaces.lan0` en `modules/`;
#   - la clave de `networking.firewall.interfaces` coincide con la opción
#     `dendritic.lanInterface` y los puertos viven sólo en esa interfaz;
#   - cambiar la opción (override a `enp1s0`) mueve las reglas a la nueva
#     interfaz manteniendo exactamente los mismos puertos y sin puertos globales;
#   - `tailscale0` y `lo` siguen siendo trusted.
#
# El placeholder `"lan0"` no hace fallar el check: es el valor por defecto
# documentado de la plantilla pública. Mientras siga activo se exige que el
# host emita el warning de provisión, y sólo se comprueba la coherencia entre
# la opción, el host y los aspectos `server-*`.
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
require_cmd grep

# 1. Sin referencias hardcodeadas a la interfaz lógica lan0 en módulos.
if hardcoded="$(grep -R -n -E 'interfaces\.lan0' modules 2>/dev/null)"; then
  echo "ERROR: referencias hardcodeadas a 'interfaces.lan0' en modules/:" >&2
  echo "$hardcoded" >&2
  failures=$((failures + 1))
else
  echo "OK  modules/: sin referencias hardcodeadas a interfaces.lan0"
fi

# 2. Evaluación única: opción dendritic.lanInterface + firewall de enerbyserver
#    con el valor por defecto y con override a enp1s0.
if ! eval_json="$(LAN_CHECK_REPO="$PWD" nix eval --impure --json --expr '
let
  src = builtins.getEnv "LAN_CHECK_REPO";
  flake = builtins.getFlake ("git+file://" + src);
  inputs = flake.inputs // { self = flake; };
  fp = inputs.flake-parts;
  tree = inputs.import-tree (src + "/modules");
  evalWith = extra:
    fp.lib.evalFlakeModule {
      inherit inputs;
      self = flake;
      moduleLocation = src + "/flake.nix";
    } { imports = [ tree extra ]; };
  firewallOf = ev:
    let
      c = ev.config.flake.nixosConfigurations.enerbyserver.config;
    in {
      lanInterface = ev.config.dendritic.lanInterface;
      interfaces = builtins.mapAttrs (_: v: {
        tcp = v.allowedTCPPorts;
        udp = v.allowedUDPPorts;
      }) c.networking.firewall.interfaces;
      tcp = c.networking.firewall.allowedTCPPorts;
      udp = c.networking.firewall.allowedUDPPorts;
      trusted = c.networking.firewall.trustedInterfaces;
      warnings = c.warnings;
    };
in {
  default = firewallOf (evalWith { });
  override = firewallOf (evalWith { dendritic.lanInterface = "enp1s0"; });
}
' 2>/dev/null)"; then
  die "No se pudo evaluar dendritic.lanInterface y el firewall de 'enerbyserver'."
fi

check_case() {
  local label="$1"
  local expected_lan="$2"
  local case_json lan

  case_json="$(jq -c --arg c "$label" '.[$c]' <<<"$eval_json")"
  lan="$(jq -r '.lanInterface' <<<"$case_json")"

  if [[ -n "$expected_lan" && "$lan" != "$expected_lan" ]]; then
    echo "ERROR ${label}: dendritic.lanInterface = '${lan}', se esperaba '${expected_lan}'" >&2
    failures=$((failures + 1))
  fi

  if jq -e --arg lan "$lan" '(.interfaces | keys) == [$lan]' <<<"$case_json" >/dev/null; then
    echo "OK  ${label}: firewall.interfaces usa la clave '${lan}' (coherente con dendritic.lanInterface)"
  else
    echo "ERROR ${label}: claves de firewall.interfaces no coinciden con dendritic.lanInterface '${lan}': $(jq -c '.interfaces | keys' <<<"$case_json")" >&2
    failures=$((failures + 1))
  fi

  if jq -e --arg lan "$lan" '
    (.interfaces[$lan].tcp | sort) ==
      [22, 111, 139, 445, 2049, 3000, 3001, 5000, 9090, 20048, 32765, 32769] and
    (.interfaces[$lan].udp | sort) ==
      [111, 137, 138, 2049, 20048, 32765, 32769]
  ' <<<"$case_json" >/dev/null; then
    echo "OK  ${label}: puertos TCP/UDP esperados sólo en '${lan}'"
  else
    echo "ERROR ${label}: puertos inesperados en '${lan}': $(jq -c --arg lan "$lan" '.interfaces[$lan]' <<<"$case_json")" >&2
    failures=$((failures + 1))
  fi

  if jq -e '.tcp == [] and .udp == []' <<<"$case_json" >/dev/null; then
    echo "OK  ${label}: allowedTCPPorts/allowedUDPPorts globales vacíos"
  else
    echo "ERROR ${label}: hay puertos globales abiertos: tcp=$(jq -c '.tcp' <<<"$case_json") udp=$(jq -c '.udp' <<<"$case_json")" >&2
    failures=$((failures + 1))
  fi

  if jq -e '.trusted | (index("tailscale0") != null) and (index("lo") != null)' <<<"$case_json" >/dev/null; then
    echo "OK  ${label}: trustedInterfaces incluye tailscale0 y lo ($(jq -c '.trusted' <<<"$case_json"))"
  else
    echo "ERROR ${label}: trustedInterfaces no incluye tailscale0/lo: $(jq -c '.trusted' <<<"$case_json")" >&2
    failures=$((failures + 1))
  fi

  if [[ "$lan" == "lan0" ]]; then
    if jq -e 'any(.warnings[]; contains("lan0"))' <<<"$case_json" >/dev/null; then
      echo "OK  ${label}: placeholder 'lan0' advertido en warnings (plantilla pública, no falla)"
    else
      echo "ERROR ${label}: falta el warning de provisión para el placeholder 'lan0'" >&2
      failures=$((failures + 1))
    fi
  elif jq -e 'all(.warnings[]; (contains("lan0") | not))' <<<"$case_json" >/dev/null; then
    echo "OK  ${label}: sin warning de placeholder al usar '${lan}'"
  else
    echo "ERROR ${label}: sigue emitiéndose el warning del placeholder con '${lan}': $(jq -c '.warnings' <<<"$case_json")" >&2
    failures=$((failures + 1))
  fi
}

check_case default ""
check_case override "enp1s0"

if jq -e '
  (.default.interfaces | to_entries | length) == 1 and
  (.override.interfaces | to_entries | length) == 1 and
  ((.default.interfaces | to_entries[0].value) ==
    (.override.interfaces | to_entries[0].value))
' <<<"$eval_json" >/dev/null; then
  echo "OK  override: cambiar dendritic.lanInterface mueve las reglas manteniendo los puertos"
else
  echo "ERROR: el override de dendritic.lanInterface alteró los puertos o dejó interfaces residuales" >&2
  failures=$((failures + 1))
fi

echo
if ((failures > 0)); then
  echo "ERROR: interfaz LAN del servidor incoherente (${failures} problema(s))." >&2
  exit 1
fi

echo "OK interfaz LAN del servidor: dendritic.lanInterface centraliza firewall.interfaces y el override conserva los puertos"
