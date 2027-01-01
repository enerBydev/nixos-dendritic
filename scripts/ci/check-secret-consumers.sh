#!/usr/bin/env bash
# shellcheck disable=SC2016
# Valida que los secretos sops declarados en `enerbyserver` sean legibles por
# sus consumidores reales o entregados por systemd mediante LoadCredential:
#   - Harmonia (DynamicUser, User=Group=harmonia): systemd (root) abre el
#     secreto root:root 0400 y lo expone como credencial `sign-key-0`; el
#     módulo NixOS de harmonia fija `SIGN_KEY_PATHS=%d/sign-key-0`. El usuario
#     dinámico `harmonia` NO lee `/run/secrets/...` directamente.
#   - forgejo-runner (DynamicUser): igual vía LoadCredential
#     `server__connections__default__token_url`; el secreto es root:root 0400.
#   - Grafana (User=grafana, grupo primario grafana): lee directamente los
#     archivos con `$__file{/run/secrets/server/grafana-*}`; por eso sus
#     secretos son owner/group grafana 0400.
#   - Coherencia general: cada secreto declarado en sops y consumido por un
#     servicio o se lee directamente (owner/group coinciden con User/grupo
#     efectivo del servicio y el owner tiene bit de lectura) o está en su
#     LoadCredential; también falla si hay secretos declarados sin consumidor
#     mapeado.
#
# Uso:
#   ./scripts/ci/check-secret-consumers.sh [ruta-del-repo]
#
# Sin argumento usa la raíz del propio script o `SERVER_CHECK_REPO`. El
# argumento/ruta permite ejecutarlo contra una copia temporal para pruebas
# negativas. Sólo evalúa metadatos (rutas, owner/group/mode, unidades); nunca
# lee ni imprime valores de secretos.
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo="${1:-${SERVER_CHECK_REPO:-$script_dir/../..}}"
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

if ! eval_json="$(SECRET_CONSUMERS_REPO="$repo" nix eval --impure --json --expr '
let
  src = builtins.getEnv "SECRET_CONSUMERS_REPO";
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

  secret = name:
    let s = c.sops.secrets.${name}; in {
      path = s.path;
      owner = s.owner;
      group = s.group;
      mode = s.mode;
    };

  service = name:
    let
      s = c.systemd.services.${name};
      user = s.serviceConfig.User or null;
      group = s.serviceConfig.Group or null;
      primaryGroup =
        if user != null && builtins.hasAttr user c.users.users
        then c.users.users.${user}.group or null
        else null;
      loadCredential = s.serviceConfig.LoadCredential or [ ];
    in {
      inherit user group loadCredential;
      effectiveGroup = if group != null then group else primaryGroup;
      dynamicUser = s.serviceConfig.DynamicUser or false;
      environment = s.environment or { };
    };
in {
  secrets = {
    "server/harmonia-cache-key" = secret "server/harmonia-cache-key";
    "server/forgejo-runner-token" = secret "server/forgejo-runner-token";
    "server/grafana-admin" = secret "server/grafana-admin";
    "server/grafana-secret-key" = secret "server/grafana-secret-key";
  };
  declaredSecrets = builtins.attrNames c.sops.secrets;
  services = {
    harmonia = service "harmonia";
    runner = service "forgejo-runner-default";
    grafana = service "grafana";
  };
  harmoniaSignKeyPaths = c.services.harmonia.cache.signKeyPaths;
  runnerTokenUrl = c.services.forgejo-runner.instances.default.secrets.server.connections.default.token_url;
  grafanaSettings = {
    adminPassword = c.services.grafana.settings.security.admin_password;
    secretKey = c.services.grafana.settings.security.secret_key;
  };
}
' 2>/dev/null)"; then
  die "No se pudo evaluar los secretos y unidades de '${host}'."
fi

# 1. Harmonia: identidad del servicio y metadatos del secreto root-only.
if jq -e '
  . as $r |
  $r.services.harmonia.user == "harmonia" and
  $r.services.harmonia.group == "harmonia" and
  $r.services.harmonia.dynamicUser == true and
  $r.secrets["server/harmonia-cache-key"].owner == "root" and
  $r.secrets["server/harmonia-cache-key"].group == "root" and
  $r.secrets["server/harmonia-cache-key"].mode == "0400"
' <<<"$eval_json" >/dev/null; then
  echo "OK  ${host}: harmonia DynamicUser/User=Group=harmonia y secreto root:root 0400 (systemd lo entrega vía LoadCredential)"
else
  echo "ERROR ${host}: harmonia debe ser DynamicUser/User=Group=harmonia y su secreto root:root 0400: user=$(jq -r '.services.harmonia.user' <<<"$eval_json") group=$(jq -r '.services.harmonia.group' <<<"$eval_json") dynamicUser=$(jq -r '.services.harmonia.dynamicUser' <<<"$eval_json") secreto=$(jq -c '.secrets["server/harmonia-cache-key"]' <<<"$eval_json")" >&2
  failures=$((failures + 1))
fi

# 2. Harmonia: LoadCredential sign-key-0, signKeyPaths y SIGN_KEY_PATHS.
if jq -e '
  . as $r |
  def creds:
    (.loadCredential // [])
    | (if type == "array" then .[] else . end)
    | split(":")
    | {id: .[0], path: (.[1:] | join(":"))};
  ([ $r.services.harmonia | creds | select(.id == "sign-key-0") ]) as $c |
  ($c | length) == 1 and
  ($c[0].path == $r.secrets["server/harmonia-cache-key"].path) and
  (($r.services.harmonia.environment.SIGN_KEY_PATHS // "") | split(" ") | map(select(length > 0)) | index("%d/sign-key-0")) != null and
  (($r.harmoniaSignKeyPaths // []) | index($r.secrets["server/harmonia-cache-key"].path)) != null
' <<<"$eval_json" >/dev/null; then
  echo "OK  ${host}: harmonia LoadCredential sign-key-0 y SIGN_KEY_PATHS=%d/sign-key-0 cubren '$(jq -r '.secrets["server/harmonia-cache-key"].path' <<<"$eval_json")'"
else
  echo "ERROR ${host}: LoadCredential/SIGN_KEY_PATHS de harmonia no cubren el secreto: loadCredential=$(jq -c '.services.harmonia.loadCredential' <<<"$eval_json") signKeyPaths=$(jq -c '.harmoniaSignKeyPaths' <<<"$eval_json") SIGN_KEY_PATHS=$(jq -r '.services.harmonia.environment.SIGN_KEY_PATHS // ""' <<<"$eval_json") secreto=$(jq -c '.secrets["server/harmonia-cache-key"]' <<<"$eval_json")" >&2
  failures=$((failures + 1))
fi

# 3. forgejo-runner: DynamicUser y secreto root-only.
if jq -e '
  . as $r |
  $r.services.runner.dynamicUser == true and
  $r.secrets["server/forgejo-runner-token"].owner == "root" and
  $r.secrets["server/forgejo-runner-token"].group == "root" and
  $r.secrets["server/forgejo-runner-token"].mode == "0400"
' <<<"$eval_json" >/dev/null; then
  echo "OK  ${host}: forgejo-runner DynamicUser=true y secreto root:root 0400 (systemd lo entrega vía LoadCredential)"
else
  echo "ERROR ${host}: forgejo-runner debe ser DynamicUser=true con secreto root:root 0400: dynamicUser=$(jq -r '.services.runner.dynamicUser' <<<"$eval_json") secreto=$(jq -c '.secrets["server/forgejo-runner-token"]' <<<"$eval_json")" >&2
  failures=$((failures + 1))
fi

# 4. forgejo-runner: config token_url y LoadCredential apuntan al secreto.
if jq -e '
  . as $r |
  def creds:
    (.loadCredential // [])
    | (if type == "array" then .[] else . end)
    | split(":")
    | {id: .[0], path: (.[1:] | join(":"))};
  ([ $r.services.runner | creds | select(.id == "server__connections__default__token_url") ]) as $c |
  ($c | length) == 1 and
  ($c[0].path == $r.secrets["server/forgejo-runner-token"].path) and
  ($r.runnerTokenUrl == $r.secrets["server/forgejo-runner-token"].path)
' <<<"$eval_json" >/dev/null; then
  echo "OK  ${host}: forgejo-runner token_url coincide con LoadCredential server__connections__default__token_url y con el secreto"
else
  echo "ERROR ${host}: forgejo-runner no cablea token_url/LoadCredential con el secreto: token_url=$(jq -r '.runnerTokenUrl' <<<"$eval_json") loadCredential=$(jq -c '.services.runner.loadCredential' <<<"$eval_json") secreto=$(jq -c '.secrets["server/forgejo-runner-token"]' <<<"$eval_json")" >&2
  failures=$((failures + 1))
fi

# 5. Grafana: secretos owner/group grafana 0400.
if jq -e '
  . as $r |
  $r.secrets["server/grafana-admin"].owner == "grafana" and
  $r.secrets["server/grafana-admin"].group == "grafana" and
  $r.secrets["server/grafana-admin"].mode == "0400" and
  $r.secrets["server/grafana-secret-key"].owner == "grafana" and
  $r.secrets["server/grafana-secret-key"].group == "grafana" and
  $r.secrets["server/grafana-secret-key"].mode == "0400"
' <<<"$eval_json" >/dev/null; then
  echo "OK  ${host}: secretos grafana-admin/grafana-secret-key owner=group=grafana mode=0400"
else
  echo "ERROR ${host}: secretos de Grafana deben ser owner=group=grafana mode=0400: admin=$(jq -c '.secrets["server/grafana-admin"]' <<<"$eval_json") secretKey=$(jq -c '.secrets["server/grafana-secret-key"]' <<<"$eval_json")" >&2
  failures=$((failures + 1))
fi

# 6. Grafana: servicio User=grafana y grupo efectivo grafana.
if jq -e '
  . as $r |
  $r.services.grafana.user == "grafana" and
  $r.services.grafana.effectiveGroup == "grafana"
' <<<"$eval_json" >/dev/null; then
  echo "OK  ${host}: grafana User=grafana y grupo efectivo grafana"
else
  echo "ERROR ${host}: grafana debe ejecutarse como User=grafana con grupo efectivo grafana: user=$(jq -r '.services.grafana.user // ""' <<<"$eval_json") effectiveGroup=$(jq -r '.services.grafana.effectiveGroup // ""' <<<"$eval_json")" >&2
  failures=$((failures + 1))
fi

# 7. Grafana: settings $__file{...} referencian los paths de los secretos.
if jq -e '
  . as $r |
  $r.grafanaSettings.adminPassword == ("$__file{" + $r.secrets["server/grafana-admin"].path + "}") and
  $r.grafanaSettings.secretKey == ("$__file{" + $r.secrets["server/grafana-secret-key"].path + "}")
' <<<"$eval_json" >/dev/null; then
  echo "OK  ${host}: settings de Grafana referencian con \$__file{} los paths de grafana-admin y grafana-secret-key"
else
  echo "ERROR ${host}: settings de Grafana no referencian con \$__file{} los paths de sus secretos: adminPassword=$(jq -r '.grafanaSettings.adminPassword // ""' <<<"$eval_json") secretKey=$(jq -r '.grafanaSettings.secretKey // ""' <<<"$eval_json") secretos=$(jq -c '{admin: .secrets["server/grafana-admin"].path, secretKey: .secrets["server/grafana-secret-key"].path}' <<<"$eval_json")" >&2
  failures=$((failures + 1))
fi

# 8. Coherencia general: cada secreto declarado/consumido se lee directamente
#    (owner/group coinciden con User/grupo efectivo y owner puede leer) o está
#    en el LoadCredential del servicio.
general_summary="$(jq -c '
  . as $r |
  def mode_owner_readable:
    (. // "") as $m |
    ($m | test("^(0?[0-7]{3})$")) and
    (((if ($m | startswith("0")) then $m[1:] else $m end))[0:1] | test("^[4567]$"));
  def cred_paths:
    (.loadCredential // [])
    | (if type == "array" then .[] else . end)
    | split(":")
    | (.[1:] | join(":"));
  def directly_readable($svc; $sec):
    ($svc.user != null) and
    ($sec.owner == $svc.user) and
    ($svc.effectiveGroup != null) and
    ($sec.group == $svc.effectiveGroup) and
    ($sec.mode | mode_owner_readable);
  def covered($cons; $sec; $svc):
    if $cons.mode == "credential" then
      ([ $svc | cred_paths ] | index($sec.path)) != null
    elif $cons.mode == "file" then
      directly_readable($svc; $sec)
    else
      false
    end;
  [
    { secret: "server/harmonia-cache-key", service: "harmonia", mode: "credential" },
    { secret: "server/forgejo-runner-token", service: "runner", mode: "credential" },
    { secret: "server/grafana-admin", service: "grafana", mode: "file" },
    { secret: "server/grafana-secret-key", service: "grafana", mode: "file" }
  ] as $consumers |
  ($r.declaredSecrets | map(select(. as $n | ($consumers | map(.secret) | index($n)) == null))) as $uncovered |
  ([
    $consumers[] |
    . as $cons |
    ($r.secrets[$cons.secret]) as $sec |
    ($r.services[$cons.service]) as $svc |
    if ($sec == null or $svc == null) then
      $cons.secret
    elif (covered($cons; $sec; $svc) | not) then
      $cons.secret
    else
      empty
    end
  ] | unique) as $bad |
  { uncovered: $uncovered, bad: $bad }
' <<<"$eval_json")"

if jq -e '.uncovered == [] and .bad == []' <<<"$general_summary" >/dev/null; then
  echo "OK  ${host}: coherencia general de consumidores de secretos (lectura directa o LoadCredential) y todos los secretos declarados cubiertos"
else
  echo "ERROR ${host}: coherencia de consumidores de secretos incumplida: ${general_summary} (uncovered=secretos declarados sin consumidor mapeado; bad=consumidores sin lectura directa ni LoadCredential)" >&2
  failures=$((failures + 1))
fi

echo
if ((failures > 0)); then
  echo "ERROR: consumidores de secretos de ${host} incorrectos (${failures} problema(s))." >&2
  exit 1
fi

echo "OK consumidores de secretos de ${host}: harmonia y forgejo-runner vía LoadCredential root-only, Grafana vía archivos grafana:grafana y coherencia general verificada"
