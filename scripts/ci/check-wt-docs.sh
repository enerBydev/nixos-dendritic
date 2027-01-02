#!/usr/bin/env bash
# Valida que los comandos de worktrunk (`wt`) documentados en la documentación
# pública sean reales para worktrunk 0.83.0 y ejecuta smoke tests no
# destructivos con un HOME/XDG_CONFIG_HOME temporal (sin tocar la config real).
#
# Uso: ./scripts/ci/check-wt-docs.sh [ruta-repo]
# Requiere bash/coreutils/git y `wt` 0.83.0 en PATH (devShell del flake).
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_dir="${1:-$script_dir/../..}"
repo_dir="$(cd "$repo_dir" && pwd)"
cd "$repo_dir"

expected_version="0.83.0"
ops="docs/public/operations.md"
failures=0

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

require_cmd awk
require_cmd git
require_cmd grep
require_cmd mktemp
require_cmd sha256sum

[[ -f "$ops" ]] \
  || die "Falta '$ops': inicializa el submódulo público con 'git submodule update --init docs/public' (en CI lo hace el step 'Inicializar submódulo docs/public' de .github/workflows/ci.yml; docs/internal no es necesario)."

# 1. El binario real de worktrunk debe estar en PATH y ser 0.83.0.
if ! command -v wt >/dev/null 2>&1; then
  die "Falta 'wt' en PATH (worktrunk ${expected_version}); añade 'worktrunk' a modules/dev/devshell.nix y ejecuta este check dentro de 'nix develop'."
fi

if ! wt_version="$(wt --version 2>&1)"; then
  die "No se pudo ejecutar 'wt --version'."
fi
if [[ "$wt_version" != "wt ${expected_version}" ]]; then
  die "Versión de worktrunk inesperada: '$wt_version' (se requiere 'wt ${expected_version}')."
fi

# 2. Documentación pública: sin el subcomando inexistente `wt config shell status`
#    y con los comandos reales de estado e integración en operations.md.
mapfile -t public_docs < <(find docs/public -type f -name '*.md' -not -path 'docs/public/.git/*' | sort)
if [[ -f README.md ]]; then
  public_docs+=(README.md)
fi

for doc in "${public_docs[@]}"; do
  if grep -Fq 'wt config shell status' "$doc"; then
    fail "'$doc' documenta el subcomando inexistente 'wt config shell status' (worktrunk ${expected_version}); usa 'wt config show' para el estado."
  fi
done

grep -Fq 'wt config show' "$ops" \
  || fail "'$ops' no documenta 'wt config show' para consultar el estado (incluida SHELL INTEGRATION)."
grep -Fq 'wt config shell init zsh' "$ops" \
  || fail "'$ops' no documenta 'wt config shell init zsh' como código de integración de shell."

# 3. Smoke tests reales no destructivos en entorno temporal. Se conserva el
#    hash de la config real para comprobar que no se modifica.
original_home="${HOME:-}"
original_xdg="${XDG_CONFIG_HOME:-}"
real_paths=()
if [[ -n "$original_home" ]]; then
  real_paths+=("$original_home/.config/worktrunk/config.toml" "$original_home/.zshrc")
fi
if [[ -n "$original_xdg" ]]; then
  real_paths+=("$original_xdg/worktrunk/config.toml")
fi

snapshot_file() {
  local path="$1"
  if [[ -f "$path" ]]; then
    sha256sum "$path" | awk '{print $1}'
  else
    echo "absent"
  fi
}

before_hashes=()
for path in "${real_paths[@]}"; do
  before_hashes+=("$(snapshot_file "$path")")
done

tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/check-wt-docs.XXXXXX")"
cleanup() {
  rm -rf "$tmp_dir"
}
trap cleanup EXIT

mkdir -p "$tmp_dir/home" "$tmp_dir/xdg/worktrunk" "$tmp_dir/work"
export HOME="$tmp_dir/home"
export XDG_CONFIG_HOME="$tmp_dir/xdg"
printf 'skip-shell-integration-prompt = true\n' > "$tmp_dir/xdg/worktrunk/config.toml"
cd "$tmp_dir/work"

run_smoke() {
  local label="$1"
  shift
  local rc=0
  "$@" >"$tmp_dir/smoke.out" 2>&1 || rc=$?
  if (( rc != 0 )); then
    fail "smoke test '$label' falló (rc=$rc): $(tr '\n' ' ' < "$tmp_dir/smoke.out" | cut -c1-240)"
  fi
}

run_smoke "wt --help" wt --help
run_smoke "wt config --help" wt config --help
run_smoke "wt config show --help" wt config show --help
run_smoke "wt config shell --help" wt config shell --help
run_smoke "wt config shell init --help" wt config shell init --help

zsh_rc=0
wt config shell init zsh >"$tmp_dir/zsh-init.out" 2>"$tmp_dir/zsh-init.err" || zsh_rc=$?
if (( zsh_rc != 0 )); then
  fail "smoke test 'wt config shell init zsh' falló (rc=${zsh_rc}): $(tr '\n' ' ' < "$tmp_dir/zsh-init.err" | cut -c1-240)"
elif [[ ! -s "$tmp_dir/zsh-init.out" ]]; then
  fail "smoke test 'wt config shell init zsh' no generó código de integración."
fi

if grep -Fq 'wt config plugins opencode install' "$ops" docs/public/tools.md 2>/dev/null; then
  run_smoke "wt config plugins opencode install --help" wt config plugins opencode install --help
fi

show_rc=0
wt config show >"$tmp_dir/show.out" 2>&1 || show_rc=$?
if (( show_rc != 0 )); then
  fail "smoke test 'wt config show' falló (rc=${show_rc}): $(tr '\n' ' ' < "$tmp_dir/show.out" | cut -c1-240)"
else
  if ! grep -Fq 'SHELL INTEGRATION' "$tmp_dir/show.out"; then
    fail "'wt config show' no muestra la sección 'SHELL INTEGRATION'."
  fi
  if ! grep -Fq "$tmp_dir/xdg/worktrunk/config.toml" "$tmp_dir/show.out"; then
    fail "'wt config show' no usó la config temporal aislada ($tmp_dir/xdg/worktrunk/config.toml)."
  fi
fi

# Repo git temporal para `wt list` y `wt switch --create feature/mi-cambio`.
tmp_repo="$tmp_dir/repo"
mkdir -p "$tmp_repo"
git -C "$tmp_repo" init -q -b main
git -C "$tmp_repo" config user.name "CI Test"
git -C "$tmp_repo" config user.email "ci@example.invalid"
printf 'smoke\n' > "$tmp_repo/README.md"
git -C "$tmp_repo" add README.md
git -C "$tmp_repo" commit -q -m "smoke"
cd "$tmp_repo"

run_smoke "wt list" wt list
run_smoke "wt switch --create feature/mi-cambio" wt switch --create feature/mi-cambio --no-cd
if ! git -C "$tmp_repo" worktree list --porcelain | grep -Fq 'refs/heads/feature/mi-cambio'; then
  fail "smoke test 'wt switch --create feature/mi-cambio' no creó el worktree de la rama."
fi
run_smoke "wt config shell status (debe fallar)" bash -c '! wt config shell status >/dev/null 2>&1'

# 4. La config real no debe haberse modificado durante los smoke tests.
for i in "${!real_paths[@]}"; do
  after_hash="$(snapshot_file "${real_paths[$i]}")"
  if [[ "$after_hash" != "${before_hashes[$i]}" ]]; then
    fail "los smoke tests modificaron la configuración real '${real_paths[$i]}'."
  fi
done

if (( failures > 0 )); then
  echo "ERROR: comandos wt/documentación pública incorrectos (${failures} problema(s))." >&2
  exit 1
fi

echo "OK wt ${expected_version}: documentación pública sin comandos inexistentes; 'wt config show' y 'wt config shell init zsh' documentados; smoke tests reales en entorno temporal aislado OK (sin modificar la config real)"
