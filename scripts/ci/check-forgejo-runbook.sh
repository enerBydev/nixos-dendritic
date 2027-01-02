#!/usr/bin/env bash
# Valida que la CLI de Forgejo esté operable en `enerbyserver` y que el runbook
# de creación del admin en `docs/public/operations.md` use el binario del PATH,
# la config/work-path del servicio, flags reales (`--random-password`) y una
# captura/borrado seguros de la contraseña.
#
# Uso: ./scripts/ci/check-forgejo-runbook.sh [ruta-del-repo]
# No usa red; requiere bash/coreutils/awk/nix/jq (disponibles en nix develop).
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo="${1:-$script_dir/../..}"
repo="$(cd "$repo" && pwd)"
cd "$repo"

host="enerbyserver"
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

extract_opt() {
  local opt="$1"
  local line="$2"
  awk -v opt="$opt" '{
    for (i = 1; i <= NF; i++) {
      if ($i == opt && i < NF) {
        print $(i + 1)
        exit
      }
      if (index($i, opt "=") == 1) {
        print substr($i, length(opt) + 2)
        exit
      }
    }
  }' <<<"$line"
}

require_cmd awk
require_cmd grep
require_cmd nix
require_cmd jq

[[ -f "$ops" ]] \
  || die "Falta '$ops': inicializa el submódulo público con 'git submodule update --init docs/public' (en CI lo hace el step 'Inicializar submódulo docs/public' de .github/workflows/ci.yml; docs/internal no es necesario)."

if ! eval_json="$(FORGEJO_RUNBOOK_REPO="$repo" nix eval --impure --json --expr '
let
  src = builtins.getEnv "FORGEJO_RUNBOOK_REPO";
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
  pkg = c.services.forgejo.package;
in {
  enable = c.services.forgejo.enable;
  packageName = pkg.name;
  packageOut = pkg.outPath;
  inSystemPackages = builtins.any (p: (p.outPath or "") == pkg.outPath) c.environment.systemPackages;
  stateDir = c.services.forgejo.stateDir;
  customDir = c.services.forgejo.customDir;
  configPath = c.services.forgejo.customDir + "/conf/app.ini";
  user = c.services.forgejo.user;
  group = c.services.forgejo.group;
  serviceUser = c.systemd.services.forgejo.serviceConfig.User;
  serviceGroup = c.systemd.services.forgejo.serviceConfig.Group;
  serviceWorkingDirectory = c.systemd.services.forgejo.serviceConfig.WorkingDirectory;
}
' 2>/dev/null)"; then
  die "No se pudo evaluar los metadatos de Forgejo de '${host}'."
fi

# 1. Evaluación de enerbyserver: servicio habilitado, paquete del servicio en
#    environment.systemPackages (CLI en /run/current-system/sw/bin/forgejo) y
#    rutas/identidad del servicio esperadas.
if jq -e '
  .enable == true and
  .inSystemPackages == true and
  .stateDir == "/var/lib/forgejo" and
  .customDir == "/var/lib/forgejo/custom" and
  .configPath == "/var/lib/forgejo/custom/conf/app.ini" and
  .user == "forgejo" and
  .group == "forgejo" and
  .serviceUser == "forgejo" and
  .serviceGroup == "forgejo" and
  .serviceWorkingDirectory == "/var/lib/forgejo"
' <<<"$eval_json" >/dev/null; then
  echo "OK  ${host}: Forgejo habilitado, paquete $(jq -r '.packageName' <<<"$eval_json") en environment.systemPackages, stateDir/customDir/configPath/user/group coherentes"
else
  echo "ERROR ${host}: evaluación de Forgejo incorrecta: $(jq -c '{enable,inSystemPackages,packageName,stateDir,customDir,configPath,user,group,serviceUser,serviceGroup,serviceWorkingDirectory}' <<<"$eval_json")" >&2
  failures=$((failures + 1))
fi

# 2. Parseo robusto de la sección `### Forgejo` de operations.md.
section="$(awk '
  /^###[[:space:]]+Forgejo[[:space:]]*$/ { in_section = 1; next }
  in_section && /^#{1,3}[[:space:]]/ { exit }
  in_section { print }
' "$ops")"

[[ -n "$section" ]] || die "No se encontró la sección '### Forgejo' en '$ops'."

# 3. Prohibiciones globales en operations.md: flag inexistente de archivo de
#    contraseña y ruta antigua en /tmp compartido.
if grep -Fq -- '--random-password-file' "$ops"; then
  die "'$ops' contiene el flag inexistente '--random-password-file' (Forgejo 15 usa '--random-password')."
fi
if grep -Fq '/tmp/forgejo-admin-pass' "$ops"; then
  die "'$ops' usa /tmp/forgejo-admin-pass (directorio compartido); debe usar /root/forgejo-admin-pass con umask 077 y borrado seguro."
fi
if grep -Eq 'sudo[[:space:]]+-u[[:space:]]+forgejo[[:space:]]+forgejo[[:space:]]+admin[[:space:]]+user[[:space:]]+create' <<<"$section"; then
  die "La sección Forgejo contiene el comando antiguo 'sudo -u forgejo forgejo admin user create' sin --config/--work-path."
fi

# 4. Comando de creación del admin: ejecuta como forgejo el binario del PATH
#    con --config y --work-path que coinciden con la evaluación, flags reales
#    y verificación de la explicación del paquete en systemPackages.
expected_config="$(jq -r '.configPath' <<<"$eval_json")"
expected_work="$(jq -r '.stateDir' <<<"$eval_json")"

mapfile -t create_lines < <(sed -nE '/admin[[:space:]]+user[[:space:]]+create/p' <<<"$section")
if (( ${#create_lines[@]} == 0 )); then
  fail "${host}: la sección Forgejo de '$ops' no contiene el comando 'admin user create'."
fi

for line in "${create_lines[@]}"; do
  if ! grep -Eq 'sudo[[:space:]]+-u[[:space:]]+forgejo[[:space:]]+forgejo([[:space:]]|$)' <<<"$line"; then
    fail "${host}: el comando de creación no usa 'sudo -u forgejo forgejo' (binario del PATH): $line"
  fi
  if [[ "$line" == *"/nix/store/"* ]]; then
    fail "${host}: el comando de creación usa una ruta hardcodeada de /nix/store en lugar de 'forgejo' del PATH: $line"
  fi

  config_arg="$(extract_opt --config "$line")"
  if [[ -z "$config_arg" ]]; then
    fail "${host}: al comando de creación le falta '--config'."
  elif [[ "$config_arg" != "$expected_config" ]]; then
    fail "${host}: '--config' del runbook ('$config_arg') no coincide con la evaluación ('$expected_config')."
  fi

  work_arg="$(extract_opt --work-path "$line")"
  if [[ -z "$work_arg" ]]; then
    fail "${host}: al comando de creación le falta '--work-path'."
  elif [[ "$work_arg" != "$expected_work" ]]; then
    fail "${host}: '--work-path' del runbook ('$work_arg') no coincide con la evaluación ('$expected_work')."
  fi

  if ! grep -Eq 'sudo[[:space:]]+sh[[:space:]]+-c' <<<"$line"; then
    fail "${host}: el comando de creación no usa 'sudo sh -c' para crear el archivo root-only con umask."
  fi
  if ! grep -Fq 'set -C' <<<"$line"; then
    fail "${host}: el comando de creación no usa 'set -C' (noclobber) para no truncar un archivo existente."
  fi
  if ! grep -Fq 'umask 077' <<<"$line"; then
    fail "${host}: el comando de creación no aplica 'umask 077'."
  fi
  if ! grep -Eq '>[[:space:]]*/root/forgejo-admin-pass([^[:alnum:]._-]|$)' <<<"$line"; then
    fail "${host}: el comando de creación no redirige la contraseña a /root/forgejo-admin-pass."
  fi

  if ! grep -Eq '(^|[[:space:]])--random-password([[:space:]]|$)' <<<"$line"; then
    fail "${host}: el comando de creación no usa '--random-password' (flag real de Forgejo 15)."
  fi
  if ! grep -Eq '(^|[[:space:]])--admin([[:space:]]|$)' <<<"$line"; then
    fail "${host}: el comando de creación no incluye '--admin'."
  fi
  if ! grep -Eq '(^|[[:space:]])--username([[:space:]]|$)' <<<"$line"; then
    fail "${host}: el comando de creación no incluye '--username'."
  fi
  if ! grep -Eq '(^|[[:space:]])--email([[:space:]]|$)' <<<"$line"; then
    fail "${host}: el comando de creación no incluye '--email'."
  fi
done

# 5. Captura y borrado seguros de la contraseña (sin /tmp compartido).
if ! grep -Fq 'environment.systemPackages' <<<"$section"; then
  fail "${host}: la sección Forgejo no explica que 'forgejo' se añade a environment.systemPackages."
fi
if ! grep -Fq 'umask 077' <<<"$section"; then
  fail "${host}: la sección Forgejo no documenta 'umask 077' para crear el archivo de contraseña con permisos restrictivos."
fi
if ! grep -Fq '0600' <<<"$section"; then
  fail "${host}: la sección Forgejo no documenta permisos '0600' del archivo de contraseña."
fi
if ! grep -Eq '>[[:space:]]*/root/forgejo-admin-pass([^[:alnum:]._-]|$)' <<<"$section"; then
  fail "${host}: la sección Forgejo no redirige la contraseña a un archivo root-only en /root/forgejo-admin-pass."
fi
if ! grep -Eq '((sudo[[:space:]]+)?shred[[:space:]]+-u|(sudo[[:space:]]+)?rm[[:space:]]+-f)[[:space:]]+/root/forgejo-admin-pass([^[:alnum:]._-]|$)' <<<"$section"; then
  fail "${host}: la sección Forgejo no documenta el borrado seguro de /root/forgejo-admin-pass (shred -u o rm -f)."
fi

echo
if (( failures > 0 )); then
  echo "ERROR: runbook/CLI de Forgejo de ${host} incorrecto (${failures} problema(s))." >&2
  exit 1
fi

echo "OK runbook Forgejo: ${host} expone $(jq -r '.packageName' <<<"$eval_json") en environment.systemPackages; docs usan 'sudo -u forgejo forgejo --config ${expected_config} --work-path ${expected_work} admin user create --random-password' con captura root-only, umask 077 y borrado seguro"
