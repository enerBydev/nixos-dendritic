#!/usr/bin/env bash
# Valida el hardening y la exposición del servidor `enerbyserver`:
#   - `hardening-common` aplicado: fail2ban, AppArmor, auditd y sysctl clave;
#   - `dendritic.lanSubnet` parametriza el export NFS `/srv/nas` (clave única)
#     sin quedar `192.168.0.0/16` hardcodeado en `modules/`;
#   - runner de Forgejo Docker-only por defecto: `runtimes.host = false`, label
#     `host:host` ausente y label Docker presente (Docker sigue habilitado);
#   - SSH sin duplicados: `ports = [22]` y `AllowUsers = ["enerby"]`.
set -euo pipefail
cd "$(dirname "$0")/../.."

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
require_cmd grep

# 1. Sin subred NFS hardcodeada a toda la RFC1918 en módulos.
if hardcoded="$(grep -R -n -F '192.168.0.0/16' modules 2>/dev/null)"; then
  echo "ERROR: subred NFS '192.168.0.0/16' hardcodeada en modules/:" >&2
  echo "$hardcoded" >&2
  failures=$((failures + 1))
else
  echo "OK  modules/: sin '192.168.0.0/16' hardcodeado"
fi

# 2. Evaluación única: opciones de flake-parts + configuración NixOS de enerbyserver.
if ! eval_json="$(SERVER_CHECK_REPO="$PWD" nix eval --impure --json --expr '
let
  src = builtins.getEnv "SERVER_CHECK_REPO";
  flake = builtins.getFlake ("git+file://" + src);
  inputs = flake.inputs // { self = flake; };
  fp = inputs.flake-parts;
  tree = inputs.import-tree (src + "/modules");
  ev = fp.lib.evalFlakeModule {
    inherit inputs;
    self = flake;
    moduleLocation = src + "/flake.nix";
  } { imports = [ tree ]; };
  cfg = ev.config.flake.nixosConfigurations.enerbyserver;
  c = cfg.config;
in {
  lanSubnet = ev.config.dendritic.lanSubnet;
  fail2ban = c.services.fail2ban.enable;
  apparmor = c.security.apparmor.enable;
  auditd = c.security.auditd.enable;
  sysctl = {
    kptrRestrict = c.boot.kernel.sysctl."kernel.kptr_restrict";
    dmesgRestrict = c.boot.kernel.sysctl."kernel.dmesg_restrict";
    bpfDisabled = c.boot.kernel.sysctl."kernel.unprivileged_bpf_disabled";
    ptraceScope = c.boot.kernel.sysctl."kernel.yama.ptrace_scope";
  };
  sshPorts = c.services.openssh.ports;
  allowUsers = c.services.openssh.settings.AllowUsers;
  passwordAuthentication = c.services.openssh.settings.PasswordAuthentication;
  permitRootLogin = c.services.openssh.settings.PermitRootLogin;
  nfsExportKeys = builtins.concatMap (d: builtins.attrNames (d."/srv/nas" or { })) cfg.options.services.nfs.server.exports.definitions;
  nfsExports = c.services.nfs.server.exports;
  runnerEnable = c.services.forgejo-runner.instances.default.enable;
  runnerLabels = c.services.forgejo-runner.instances.default.settings.runner.labels;
  runnerHost = c.services.forgejo-runner.instances.default.runtimes.host;
  docker = c.virtualisation.docker.enable;
}
' 2>/dev/null)"; then
  die "No se pudo evaluar el hardening y la configuración de '${host}'."
fi

if jq -e '.fail2ban == true and .apparmor == true and .auditd == true' <<<"$eval_json" >/dev/null; then
  echo "OK  ${host}: fail2ban, AppArmor y auditd habilitados"
else
  echo "ERROR ${host}: hardening incompleto (fail2ban=$(jq -r '.fail2ban' <<<"$eval_json"), apparmor=$(jq -r '.apparmor' <<<"$eval_json"), auditd=$(jq -r '.auditd' <<<"$eval_json"))" >&2
  failures=$((failures + 1))
fi

if jq -e '.sysctl == {kptrRestrict: 2, dmesgRestrict: 1, bpfDisabled: 1, ptraceScope: 1}' <<<"$eval_json" >/dev/null; then
  echo "OK  ${host}: sysctl clave de hardening aplicados"
else
  echo "ERROR ${host}: sysctl de hardening incompletos: $(jq -c '.sysctl' <<<"$eval_json")" >&2
  failures=$((failures + 1))
fi

if jq -e '
  . as $r |
  (.lanSubnet | type == "string" and length > 0) and
  (.nfsExportKeys == [$r.lanSubnet]) and
  ($r.nfsExports | contains($r.lanSubnet + "(")) and
  ($r.nfsExports | contains("192.168.0.0/16") | not)
' <<<"$eval_json" >/dev/null; then
  echo "OK  ${host}: export NFS /srv/nas usa la clave única dendritic.lanSubnet ('$(jq -r '.lanSubnet' <<<"$eval_json")')"
else
  echo "ERROR ${host}: el export NFS /srv/nas no usa la clave única dendritic.lanSubnet: lanSubnet=$(jq -c '.lanSubnet' <<<"$eval_json") keys=$(jq -c '.nfsExportKeys' <<<"$eval_json") exports=$(jq -c '.nfsExports' <<<"$eval_json")" >&2
  failures=$((failures + 1))
fi

if jq -e '
  .runnerEnable == true and
  .docker == true and
  .runnerHost == false and
  (.runnerLabels | index("host:host") == null) and
  any(.runnerLabels[]; startswith("docker:"))
' <<<"$eval_json" >/dev/null; then
  echo "OK  ${host}: runner Docker-only por defecto (runtimes.host=false, sin label host:host)"
else
  echo "ERROR ${host}: runner con host runtime o configuración inesperada: labels=$(jq -c '.runnerLabels' <<<"$eval_json") runtimes.host=$(jq -r '.runnerHost' <<<"$eval_json") docker=$(jq -r '.docker' <<<"$eval_json")" >&2
  failures=$((failures + 1))
fi

if jq -e '
  .sshPorts == [22] and
  .allowUsers == ["enerby"] and
  .passwordAuthentication == false and
  .permitRootLogin == "no"
' <<<"$eval_json" >/dev/null; then
  echo "OK  ${host}: SSH sin duplicados (ports=[22], AllowUsers=[enerby], sólo llave, sin root)"
else
  echo "ERROR ${host}: SSH con duplicados o ajustes débiles: ports=$(jq -c '.sshPorts' <<<"$eval_json") allowUsers=$(jq -c '.allowUsers' <<<"$eval_json")" >&2
  failures=$((failures + 1))
fi

echo
if ((failures > 0)); then
  echo "ERROR: hardening o exposición del servidor ${host} incorrectos (${failures} problema(s))." >&2
  exit 1
fi

echo "OK hardening de ${host}: fail2ban/AppArmor/auditd/sysctl, NFS en dendritic.lanSubnet, runner Docker-only y SSH sin duplicados"
