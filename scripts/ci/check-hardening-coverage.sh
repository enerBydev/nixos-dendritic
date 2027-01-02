#!/usr/bin/env bash
# Valida la cobertura de `hardening-common` y la política de firewall en los
# cinco hosts (R-06, issue #45):
#   - los 5 hosts tienen fail2ban, AppArmor (+ apparmor-profiles) y auditd;
#   - sysctl clave de hardening aplicados en los 5;
#   - endurecimiento SSH de `hardening-common` y `openssh` sin duplicados
#     (ports=[22], AllowUsers=[enerby], MaxAuthTries=3, LoginGraceTime=30,
#     ClientAliveInterval=300, ClientAliveCountMax=2, sólo llave y sin root);
#   - el firewall, mDNS/Avahi y Tailscale de cada host conservan la política
#     esperada (pc/dev mantienen sus puertos LAN; work/server/service no
#     regresan).
#
# Uso:
#   ./scripts/ci/check-hardening-coverage.sh [ruta-del-repo]
#
# Sin argumento usa `SERVER_CHECK_REPO` o la raíz del propio script. El
# argumento/ruta opcional permite ejecutarlo contra una copia temporal
# (p. ej. para pruebas negativas).
set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
repo="${1:-${SERVER_CHECK_REPO:-$script_dir/../..}}"
repo="$(cd "$repo" && pwd)"
cd "$repo"

failures=0
hosts=(enerbypc enerbydev enerbywork enerbyserver enerbyservice)

die() {
  echo "ERROR: $*" >&2
  exit 1
}

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "Falta '$1' en PATH; ejecuta este check dentro de 'nix develop'."
}

require_cmd nix
require_cmd jq

# La expresión Nix va en comillas simples a propósito; no contiene variables de
# bash (sólo interpolación Nix, y los valores se leen con jq).
# shellcheck disable=SC2016
if ! eval_json="$(HARDENING_COVERAGE_REPO="$repo" nix eval --impure --json --expr '
let
  src = builtins.getEnv "HARDENING_COVERAGE_REPO";
  flake = builtins.getFlake ("git+file://" + src);
  inputs = flake.inputs // { self = flake; };
  fp = inputs.flake-parts;
  tree = inputs.import-tree (src + "/modules");
  ev = fp.lib.evalFlakeModule {
    inherit inputs;
    self = flake;
    moduleLocation = src + "/flake.nix";
  } { imports = [ tree ]; };
  cfgs = ev.config.flake.nixosConfigurations;
in builtins.mapAttrs (_host: cfg:
  let
    c = cfg.config;
  in {
    fail2ban = c.services.fail2ban.enable;
    apparmor = c.security.apparmor.enable;
    auditd = c.security.auditd.enable;
    apparmorProfiles = builtins.any
      (p: (p.pname or p.name or "") == "apparmor-profiles")
      c.security.apparmor.packages;
    sysctl = {
      kptrRestrict = c.boot.kernel.sysctl."kernel.kptr_restrict" or null;
      dmesgRestrict = c.boot.kernel.sysctl."kernel.dmesg_restrict" or null;
      bpfDisabled = c.boot.kernel.sysctl."kernel.unprivileged_bpf_disabled" or null;
      ptraceScope = c.boot.kernel.sysctl."kernel.yama.ptrace_scope" or null;
      randomizeVaSpace = c.boot.kernel.sysctl."kernel.randomize_va_space" or null;
      protectedHardlinks = c.boot.kernel.sysctl."fs.protected_hardlinks" or null;
      protectedSymlinks = c.boot.kernel.sysctl."fs.protected_symlinks" or null;
      suidDumpable = c.boot.kernel.sysctl."fs.suid_dumpable" or null;
    };
    ssh = {
      enable = c.services.openssh.enable;
      ports = c.services.openssh.ports;
      allowUsers = c.services.openssh.settings.AllowUsers or null;
      passwordAuthentication = c.services.openssh.settings.PasswordAuthentication or null;
      permitRootLogin = c.services.openssh.settings.PermitRootLogin or null;
      kbdInteractiveAuthentication = c.services.openssh.settings.KbdInteractiveAuthentication or null;
      x11Forwarding = c.services.openssh.settings.X11Forwarding or null;
      maxAuthTries = c.services.openssh.settings.MaxAuthTries or null;
      loginGraceTime = c.services.openssh.settings.LoginGraceTime or null;
      clientAliveInterval = c.services.openssh.settings.ClientAliveInterval or null;
      clientAliveCountMax = c.services.openssh.settings.ClientAliveCountMax or null;
    };
    firewall = {
      tcp = c.networking.firewall.allowedTCPPorts;
      udp = c.networking.firewall.allowedUDPPorts;
      trusted = c.networking.firewall.trustedInterfaces;
      avahiEnable = c.services.avahi.enable;
      avahiOpenFirewall = c.services.avahi.openFirewall;
      tailscaleOpenFirewall = c.services.tailscale.openFirewall;
    };
  }) cfgs
' 2>/dev/null)"; then
  die "No se pudo evaluar el hardening y firewall de los hosts en '${repo}'."
fi

for host in "${hosts[@]}"; do
  if ! jq -e --arg host "$host" 'has($host)' <<<"$eval_json" >/dev/null; then
    echo "ERROR: el flake no declara el host esperado '${host}'." >&2
    failures=$((failures + 1))
    continue
  fi
  host_json="$(jq -c --arg host "$host" '.[$host]' <<<"$eval_json")"

  if jq -e '
    .fail2ban == true and
    .apparmor == true and
    .auditd == true and
    .apparmorProfiles == true
  ' <<<"$host_json" >/dev/null; then
    echo "OK  ${host}: fail2ban, AppArmor + apparmor-profiles y auditd habilitados"
  else
    echo "ERROR ${host}: hardening incompleto: fail2ban=$(jq -r '.fail2ban' <<<"$host_json") apparmor=$(jq -r '.apparmor' <<<"$host_json") apparmorProfiles=$(jq -r '.apparmorProfiles' <<<"$host_json") auditd=$(jq -r '.auditd' <<<"$host_json")" >&2
    failures=$((failures + 1))
  fi

  if jq -e '
    .sysctl == {
      kptrRestrict: 2,
      dmesgRestrict: 1,
      bpfDisabled: 1,
      ptraceScope: 1,
      randomizeVaSpace: 2,
      protectedHardlinks: 1,
      protectedSymlinks: 1,
      suidDumpable: 0
    }
  ' <<<"$host_json" >/dev/null; then
    echo "OK  ${host}: sysctl clave de hardening aplicados"
  else
    echo "ERROR ${host}: sysctl de hardening incompletos: $(jq -c '.sysctl' <<<"$host_json")" >&2
    failures=$((failures + 1))
  fi

  if jq -e '
    .ssh.enable == true and
    .ssh.ports == [22] and
    .ssh.allowUsers == ["enerby"] and
    .ssh.passwordAuthentication == false and
    .ssh.permitRootLogin == "no" and
    .ssh.kbdInteractiveAuthentication == false and
    .ssh.x11Forwarding == false and
    .ssh.maxAuthTries == 3 and
    .ssh.loginGraceTime == 30 and
    .ssh.clientAliveInterval == 300 and
    .ssh.clientAliveCountMax == 2
  ' <<<"$host_json" >/dev/null; then
    echo "OK  ${host}: SSH endurecido sin duplicados (ports=[22], AllowUsers=[enerby], MaxAuthTries=3, LoginGraceTime=30, ClientAlive 300/2, sólo llave y sin root)"
  else
    echo "ERROR ${host}: SSH con duplicados o ajustes de hardening ausentes: $(jq -c '.ssh' <<<"$host_json")" >&2
    failures=$((failures + 1))
  fi

  case "$host" in
    enerbypc)
      firewall_expr='
        (.firewall.tcp | sort) == [22] and
        (.firewall.udp | sort) == [5353] and
        (.firewall.trusted | sort) == ["lo"] and
        .firewall.avahiEnable == true and
        .firewall.avahiOpenFirewall == true
      '
      firewall_expected='TCP [22], UDP [5353], trusted ["lo"], Avahi/mDNS LAN activo'
      ;;
    enerbydev)
      firewall_expr='
        (.firewall.tcp | sort) == [22] and
        (.firewall.udp | sort) == [5353, 41641] and
        (.firewall.trusted | sort) == ["lo", "tailscale0"] and
        .firewall.avahiEnable == true and
        .firewall.avahiOpenFirewall == true and
        .firewall.tailscaleOpenFirewall == true
      '
      firewall_expected='TCP [22], UDP [5353,41641], trusted ["lo","tailscale0"], Avahi/mDNS LAN y Tailscale directo activos'
      ;;
    enerbywork)
      firewall_expr='
        (.firewall.tcp | sort) == [] and
        (.firewall.udp | sort) == [] and
        (.firewall.trusted | sort) == ["lo", "tailscale0"] and
        .firewall.avahiEnable == false and
        .firewall.avahiOpenFirewall == false and
        .firewall.tailscaleOpenFirewall == false
      '
      firewall_expected='sin TCP/UDP, trusted ["lo","tailscale0"], Avahi/mDNS desactivado y Tailscale cerrado'
      ;;
    enerbyserver)
      firewall_expr='
        (.firewall.tcp | sort) == [] and
        (.firewall.udp | sort) == [] and
        (.firewall.trusted | sort) == ["lo", "tailscale0"] and
        .firewall.avahiEnable == false and
        .firewall.tailscaleOpenFirewall == false
      '
      firewall_expected='sin TCP/UDP globales, trusted ["lo","tailscale0"], Avahi desactivado y Tailscale cerrado'
      ;;
    enerbyservice)
      firewall_expr='
        (.firewall.tcp | sort) == [80, 443] and
        (.firewall.udp | sort) == [443] and
        (.firewall.trusted | sort) == ["lo", "tailscale0"] and
        .firewall.avahiEnable == false and
        .firewall.tailscaleOpenFirewall == false
      '
      firewall_expected='TCP [80,443], UDP [443], trusted ["lo","tailscale0"], Avahi desactivado y Tailscale cerrado'
      ;;
    *)
      die "Host sin política de firewall esperada definida: '${host}'."
      ;;
  esac

  if jq -e "$firewall_expr" <<<"$host_json" >/dev/null; then
    echo "OK  ${host}: firewall/mDNS/Tailscale sin cambios (${firewall_expected})"
  else
    echo "ERROR ${host}: la política de firewall/mDNS/Tailscale cambió; se esperaba: ${firewall_expected}; actual=$(jq -c '.firewall' <<<"$host_json")" >&2
    failures=$((failures + 1))
  fi
done

echo
if ((failures > 0)); then
  echo "ERROR: cobertura de hardening común o política de firewall incorrecta (${failures} problema(s))." >&2
  exit 1
fi

echo "OK hardening común: los 5 hosts tienen fail2ban, AppArmor + apparmor-profiles, auditd, sysctl hardened y SSH endurecido; firewall/mDNS/Tailscale intactos"
