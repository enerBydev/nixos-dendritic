#!/usr/bin/env bash
# Valida que zsh ejecuta compinit una sola vez (R-07, issue #46):
#   - NixOS: programs.zsh.enable=true y enableGlobalCompInit=false; el
#     /etc/zshrc generado no contiene compinit;
#   - Home Manager: programs.zsh.enableCompletion=true y carapace con
#     integración zsh; su .zshrc ejecuta compinit exactamente una vez y
#     conserva el fpath de perfiles Nix y la integración de carapace;
#   - ambos textos generados pasan `zsh -n`.
#
# Uso: ./scripts/ci/check-zsh-compinit.sh [ruta-del-repo]
#
# Sin argumento usa la raíz del propio script. El argumento opcional permite
# ejecutarlo contra una copia temporal (p. ej. para pruebas negativas).
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_dir="${1:-$script_dir/../..}"
repo_dir="$(cd "$repo_dir" && pwd)"
cd "$repo_dir"

failures=0
hosts=(enerbypc enerbydev enerbywork enerbyserver enerbyservice)

die() {
  echo "ERROR: $*" >&2
  exit 1
}

fail() {
  echo "ERROR $*" >&2
  failures=$((failures + 1))
}

require_cmd() {
  command -v "$1" >/dev/null 2>&1 \
    || die "Falta '$1' en PATH; ejecuta este check dentro de 'nix develop'."
}

require_cmd nix
require_cmd jq
require_cmd zsh

tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/check-zsh-compinit.XXXXXX")"
cleanup() {
  rm -rf "$tmp_dir"
}
trap cleanup EXIT

# Una sola evaluación Nix para los cinco hosts: opciones y textos generados
# de /etc/zshrc (NixOS) y del .zshrc de Home Manager.
if ! eval_json="$(nix eval --json .#nixosConfigurations --apply '
  cfgs: builtins.mapAttrs (_host: cfg:
    let
      c = cfg.config;
      hm = c.home-manager.users.enerby;
    in {
      zshEnable = c.programs.zsh.enable;
      enableGlobalCompInit = c.programs.zsh.enableGlobalCompInit;
      nixosZshrc = c.environment.etc.zshrc.text;
      hmZshEnable = hm.programs.zsh.enable;
      hmEnableCompletion = hm.programs.zsh.enableCompletion;
      hmCarapaceEnable = hm.programs.carapace.enable;
      hmCarapaceZshIntegration = hm.programs.carapace.enableZshIntegration;
      hmZshrc = hm.home.file."./.zshrc".text;
      hmInitContent = hm.programs.zsh.initContent;
    }) cfgs
' 2>"$tmp_dir/eval.err")"; then
  err="$(tr '\n' ' ' <"$tmp_dir/eval.err" | cut -c1-400)"
  die "No se pudo evaluar los textos zsh de los 5 hosts en '${repo_dir}': ${err}"
fi

# Cuenta invocaciones reales de compinit (no el argumento de `autoload -U
# compinit` ni menciones en comentarios). Cuenta líneas/comandos como
# `compinit`, `autoload -U compinit && compinit` o `; compinit`.
count_compinit_invocations() {
  local file="$1"
  local count
  count="$(
    sed -E 's/(^|[[:space:]])#.*$/\1/' "$file" \
      | { grep -oE '(^|[;&|])[[:space:]]*compinit([[:space:]]|$)' || true; } \
      | wc -l | tr -d '[:space:]'
  )"
  printf '%s\n' "$count"
}

for host in "${hosts[@]}"; do
  if ! jq -e --arg host "$host" 'has($host)' <<<"$eval_json" >/dev/null; then
    fail "el flake no declara el host esperado '${host}'."
    continue
  fi
  host_json="$(jq -c --arg host "$host" '.[$host]' <<<"$eval_json")"

  if jq -e '
    .zshEnable == true and
    .enableGlobalCompInit == false and
    .hmZshEnable == true and
    .hmEnableCompletion == true and
    .hmCarapaceEnable == true and
    .hmCarapaceZshIntegration == true
  ' <<<"$host_json" >/dev/null; then
    echo "OK  ${host}: NixOS zsh=true enableGlobalCompInit=false; HM zsh=true enableCompletion=true carapace/zsh=true"
  else
    fail "${host}: configuración zsh incorrecta: $(jq -c '{zshEnable,enableGlobalCompInit,hmZshEnable,hmEnableCompletion,hmCarapaceEnable,hmCarapaceZshIntegration}' <<<"$host_json")"
  fi

  if jq -e '.hmZshrc == .hmInitContent' <<<"$host_json" >/dev/null; then
    echo "OK  ${host}: home.file.\"./.zshrc\".text coincide con programs.zsh.initContent"
  else
    fail "${host}: home.file.\"./.zshrc\".text no coincide con programs.zsh.initContent"
  fi

  nixos_file="$tmp_dir/${host}-nixos-zshrc"
  hm_file="$tmp_dir/${host}-hm-zshrc"
  jq -r --arg host "$host" '.[$host].nixosZshrc' <<<"$eval_json" >"$nixos_file"
  jq -r --arg host "$host" '.[$host].hmZshrc' <<<"$eval_json" >"$hm_file"

  nixos_compinit="$(count_compinit_invocations "$nixos_file")"
  if [[ "$nixos_compinit" == "0" ]] && ! grep -Fq 'compinit' "$nixos_file"; then
    echo "OK  ${host}: /etc/zshrc NixOS sin compinit (0 invocaciones)"
  else
    fail "${host}: /etc/zshrc NixOS debe tener 0 invocaciones de compinit y no contener 'compinit' (encontradas=${nixos_compinit})"
  fi

  hm_compinit="$(count_compinit_invocations "$hm_file")"
  if [[ "$hm_compinit" == "1" ]]; then
    echo "OK  ${host}: .zshrc HM ejecuta compinit exactamente 1 vez"
  else
    fail "${host}: .zshrc HM debe ejecutar compinit exactamente 1 vez (encontradas=${hm_compinit})"
  fi

  missing=()
  grep -Fq 'fpath+=' "$hm_file" || missing+=('fpath+=')
  grep -Fq 'carapace _carapace zsh' "$hm_file" || missing+=('carapace _carapace zsh')
  if ((${#missing[@]} == 0)); then
    echo "OK  ${host}: .zshrc HM conserva fpath de completions y carapace"
  else
    fail "${host}: .zshrc HM pierde referencias de completions/carapace: ${missing[*]}"
  fi

  if zsh -n "$nixos_file" 2>"$tmp_dir/${host}-nixos-n.err" \
    && zsh -n "$hm_file" 2>"$tmp_dir/${host}-hm-n.err"; then
    echo "OK  ${host}: zsh -n OK en /etc/zshrc NixOS y .zshrc HM"
  else
    syntax_err="$(cat "$tmp_dir/${host}-nixos-n.err" "$tmp_dir/${host}-hm-n.err" | tr '\n' ' ' | cut -c1-300)"
    fail "${host}: zsh -n falló en textos generados: ${syntax_err}"
  fi
done

echo
if ((failures > 0)); then
  echo "ERROR: doble compinit o completions zsh incorrectas (${failures} problema(s))." >&2
  exit 1
fi

echo "OK zsh compinit: los 5 hosts ejecutan compinit sólo en Home Manager (NixOS global desactivado), conservan completions/carapace y zsh -n pasa"
