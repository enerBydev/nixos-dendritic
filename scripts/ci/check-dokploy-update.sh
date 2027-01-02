#!/usr/bin/env bash
# Valida la actualización verificada de Dokploy y el reintento del bootstrap en
# `enerbyservice` (R-08, issue #47):
#   - el instalador fijado por hash se expone en /etc/dokploy-install.sh y es
#     el mismo store path que ejecuta `dokploy-bootstrap`;
#   - el bootstrap conserva la guarda idempotente y añade
#     Restart=on-failure/RestartSec=10s con StartLimitIntervalSec=300 y
#     StartLimitBurst=10;
#   - se mantienen Type=oneshot, RemainAfterExit, el orden guard -> bootstrap y
#     las reglas raw del puerto 3000;
#   - la sección Dokploy de operations.md documenta la actualización con el
#     instalador verificado, el hash pineado, los reintentos y las comprobaciones
#     operativas, sin volver a `curl ... install.sh | sudo bash` ni
#     `bash -s update` desde la URL remota.
#
# Uso: ./scripts/ci/check-dokploy-update.sh [ruta-del-repo]
# No usa red; requiere bash/coreutils/awk/grep/nix/jq (disponibles en nix develop).
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo="${1:-$script_dir/../..}"
repo="$(cd "$repo" && pwd)"
cd "$repo"

host="enerbyservice"
ops="docs/public/operations.md"
failures=0

die() {
  echo "ERROR: $*" >&2
  exit 1
}

require_cmd() {
  command -v "$1" >/dev/null 2>&1 \
    || die "Falta '$1' en PATH; ejecuta este check dentro de 'nix develop'."
}

fail() {
  echo "ERROR $*" >&2
  failures=$((failures + 1))
}

require_cmd awk
require_cmd grep
require_cmd nix
require_cmd jq

[[ -f "$ops" ]] \
  || die "Falta '$ops': inicializa el submódulo público con 'git submodule update --init docs/public' (en CI lo hace el step 'Inicializar submódulo docs/public' de .github/workflows/ci.yml; docs/internal no es necesario)."

if ! eval_json="$(nix eval --json "path:${repo}#nixosConfigurations.${host}.config" --apply '
  c:
  let
    s = c.systemd.services;
    b = s."dokploy-bootstrap";
    g = s."dokploy-firewall-guard";
    e = c.environment.etc."dokploy-install.sh";
    opt = v: if v == null then "" else toString v;
  in {
    bootstrap = {
      type = opt (b.serviceConfig.Type or null);
      remainAfterExit = b.serviceConfig.RemainAfterExit or false;
      timeoutStartSec = opt (b.serviceConfig.TimeoutStartSec or null);
      restart = opt (b.serviceConfig.Restart or null);
      restartSec = opt (b.serviceConfig.RestartSec or null);
      startLimitIntervalSec = opt (b.unitConfig.StartLimitIntervalSec or null);
      startLimitBurst = opt (b.unitConfig.StartLimitBurst or null);
      requires = b.requires or [];
      after = b.after or [];
      wantedBy = b.wantedBy or [];
      script = b.script or "";
    };
    guard = {
      before = g.before or [];
      after = g.after or [];
      wantedBy = g.wantedBy or [];
      script = g.script or "";
    };
    installer = {
      source = opt (e.source or null);
      enable = e.enable or false;
      target = e.target or "";
    };
  }
' 2>/dev/null)"; then
  die "No se pudo evaluar el instalador y los servicios Dokploy de '${host}' en '${repo}'."
fi

# 1. Instalador pinneado: /etc/dokploy-install.sh apunta al fetchurl y el
#    bootstrap ejecuta exactamente ese store path.
etc_source="$(jq -r '.installer.source' <<<"$eval_json")"
if jq -e '
  .installer.enable == true and
  (.installer.target == "dokploy-install.sh" or .installer.target == "/etc/dokploy-install.sh") and
  (.installer.source | type == "string" and length > 0 and startswith("/nix/store/") and endswith("-install.sh"))
' <<<"$eval_json" >/dev/null; then
  echo "OK  ${host}: /etc/dokploy-install.sh apunta a ${etc_source} (enable=true)"
else
  fail "${host}: environment.etc.\"dokploy-install.sh\" debe estar habilitado, con target dokploy-install.sh (/etc/dokploy-install.sh) y source /nix/store/...-install.sh: $(jq -c '.installer' <<<"$eval_json")"
fi

boot_script="$(jq -r '.bootstrap.script' <<<"$eval_json")"
mapfile -t installer_refs < <(
  grep -oE '/nix/store/[A-Za-z0-9._+?=-]+-install\.sh' <<<"$boot_script" \
    | sort -u || true
)
if (( ${#installer_refs[@]} == 1 )) && [[ "${installer_refs[0]}" == "$etc_source" ]]; then
  echo "OK  ${host}: dokploy-bootstrap usa el mismo instalador que /etc/dokploy-install.sh (${etc_source})"
else
  fail "${host}: el instalador de dokploy-bootstrap (${installer_refs[*]:-ninguno}) no coincide con environment.etc.\"dokploy-install.sh\".source (${etc_source:-vacío})"
fi

if grep -Fq "bash ${etc_source}" <<<"$boot_script"; then
  echo "OK  ${host}: el script del bootstrap invoca bash con el instalador verificado"
else
  fail "${host}: el script del bootstrap no invoca 'bash ${etc_source}'"
fi

# Guarda idempotente antes de ejecutar el instalador: si el servicio Swarm
# `dokploy` existe, sale 0 sin reinstalar.
guard_line="$(grep -nF 'docker service inspect dokploy' <<<"$boot_script" | head -n1 | cut -d: -f1 || true)"
exit_line="$(grep -nE '^[[:space:]]*exit 0([[:space:]]|$)' <<<"$boot_script" | head -n1 | cut -d: -f1 || true)"
install_line="$(grep -nF "bash ${etc_source}" <<<"$boot_script" | head -n1 | cut -d: -f1 || true)"
if [[ -n "$guard_line" && -n "$exit_line" && -n "$install_line" ]] \
  && (( guard_line < exit_line && exit_line < install_line )); then
  echo "OK  ${host}: bootstrap idempotente (docker service inspect dokploy -> exit 0 antes de instalar)"
else
  fail "${host}: el bootstrap no conserva la guarda idempotente 'docker service inspect dokploy' con 'exit 0' antes del instalador"
fi

# Si el fetchurl está realizado en el store local, comprobar que es un archivo
# regular y que el script soporta el subcomando `update` (sin ejecutarlo).
if [[ -n "$etc_source" && -f "$etc_source" ]]; then
  if [[ ! -r "$etc_source" ]] || ! grep -Fq 'update_dokploy' "$etc_source" || ! grep -Fq '= "update"' "$etc_source"; then
    fail "${host}: el instalador ${etc_source} no parece soportar el subcomando 'update'"
  else
    echo "OK  ${host}: ${etc_source} existe en el store y soporta 'update'"
  fi
else
  echo "INFO ${host}: ${etc_source} no está realizado en el store local; se valida la ruta y el nombre install.sh (sin ejecutar update)"
fi

# 2. Reintento del bootstrap y límites de arranque.
if jq -e '
  .bootstrap.type == "oneshot" and
  .bootstrap.remainAfterExit == true and
  .bootstrap.restart == "on-failure" and
  .bootstrap.restartSec == "10s" and
  .bootstrap.startLimitIntervalSec == "300" and
  .bootstrap.startLimitBurst == "10"
' <<<"$eval_json" >/dev/null; then
  echo "OK  ${host}: dokploy-bootstrap Type=oneshot RemainAfterExit=true Restart=on-failure RestartSec=10s StartLimitIntervalSec=300 StartLimitBurst=10"
else
  fail "${host}: configuración de reintento del bootstrap incorrecta: $(jq -c '.bootstrap | {type,remainAfterExit,restart,restartSec,startLimitIntervalSec,startLimitBurst}' <<<"$eval_json")"
fi

# 3. Orden guard -> bootstrap, dependencias y reglas raw del puerto 3000.
if jq -e '
  (.bootstrap.requires | index("docker.service") != null) and
  (.bootstrap.requires | index("dokploy-firewall-guard.service") != null) and
  (.bootstrap.after | index("docker.service") != null) and
  (.bootstrap.after | index("network-online.target") != null) and
  (.bootstrap.after | index("dokploy-firewall-guard.service") != null) and
  (.bootstrap.wantedBy | index("multi-user.target") != null)
' <<<"$eval_json" >/dev/null; then
  echo "OK  ${host}: bootstrap requiere/espera docker, network-online y dokploy-firewall-guard; activo en multi-user.target"
else
  fail "${host}: Requires/After/WantedBy del bootstrap incompletos: $(jq -c '.bootstrap | {requires,after,wantedBy}' <<<"$eval_json")"
fi

if jq -e '
  (.guard.before | index("dokploy-bootstrap.service") != null) and
  (.guard.after | index("docker.service") != null) and
  (.guard.after | index("firewall.service") != null) and
  (.guard.wantedBy | index("multi-user.target") != null)
' <<<"$eval_json" >/dev/null; then
  echo "OK  ${host}: dokploy-firewall-guard va antes del bootstrap y espera docker/firewall"
else
  fail "${host}: orden del guard Dokploy incorrecto: $(jq -c '.guard | {before,after,wantedBy}' <<<"$eval_json")"
fi

guard_script="$(jq -r '.guard.script' <<<"$eval_json")"
for family in iptables ip6tables; do
  for action in C I; do
    rule="${family} -t raw -${action} PREROUTING -p tcp --dport 3000 ! -i tailscale0 ! -i lo -j DROP"
    if grep -Fq -- "$rule" <<<"$guard_script"; then
      echo "OK  ${host}: guard conserva regla raw (${family} -${action}) para 3000"
    else
      fail "${host}: falta en el script del guard: ${rule}"
    fi
  done
done

# 4. Documentación de la sección Dokploy en operations.md.
section="$(awk '
  /^##[[:space:]]+5\.[[:space:]].*Dokploy[[:space:]]*$/ { in_section = 1; next }
  in_section && /^##[[:space:]]/ { exit }
  in_section { print }
' "$ops")"
[[ -n "$section" ]] || die "No se encontró la sección '## 5. ... Dokploy' en '$ops'."

if grep -Fq 'sudo bash /etc/dokploy-install.sh update' <<<"$section"; then
  echo "OK  ${host}: operations.md documenta 'sudo bash /etc/dokploy-install.sh update'"
else
  fail "${host}: la sección Dokploy de '$ops' no contiene 'sudo bash /etc/dokploy-install.sh update'"
fi

if grep -Fq 'sha256-LhVwn32' <<<"$section" \
  && grep -Fq 'pkgs.fetchurl' <<<"$section" \
  && grep -Eiq 'hash' <<<"$section" \
  && grep -Eiq '(pinead|pinned|verificad)' <<<"$section"; then
  echo "OK  ${host}: operations.md explica el instalador pineado por hash con pkgs.fetchurl (sha256-LhVwn32...)"
else
  fail "${host}: la sección Dokploy de '$ops' no documenta el hash pineado (sha256-LhVwn32.../pkgs.fetchurl/pineado/verificado)"
fi

for token in \
  'Restart=on-failure' \
  'RestartSec=10s' \
  'StartLimitIntervalSec=300' \
  'StartLimitBurst=10' \
  'systemctl status dokploy-bootstrap' \
  'journalctl -u dokploy-bootstrap' \
  'ls -l /etc/dokploy-install.sh' \
  'environment.etc."dokploy-install.sh".source'; do
  if grep -Fq -- "$token" <<<"$section"; then
    echo "OK  ${host}: operations.md documenta '${token}'"
  else
    fail "${host}: la sección Dokploy de '$ops' no documenta '${token}'"
  fi
done

# Prohibiciones: no volver a ejecutar el instalador remoto sin verificar hash.
if grep -Eq 'curl.*install\.sh.*\|[[:space:]]*(sudo[[:space:]]+)?(bash|sh)' <<<"$section" \
  || grep -Eq 'curl.*Dokploy/dokploy.*\|[[:space:]]*(sudo[[:space:]]+)?(bash|sh)' <<<"$section"; then
  fail "${host}: la sección Dokploy de '$ops' canaliza curl a bash/sh sin verificación de hash"
fi
if grep -Fq 'bash -s update' <<<"$section"; then
  fail "${host}: la sección Dokploy de '$ops' contiene 'bash -s update' sobre el script remoto sin hash"
fi

echo
if (( failures > 0 )); then
  echo "ERROR: actualización/reintento de Dokploy incorrectos en ${host} (${failures} problema(s))." >&2
  exit 1
fi

echo "OK ${host}: instalador Dokploy pineado en /etc/dokploy-install.sh (${etc_source}), bootstrap con reintento y docs verificadas"
