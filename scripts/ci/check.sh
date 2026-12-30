#!/usr/bin/env bash
# Validación local/CI completa del repositorio NixOS Dendritic.
set -euo pipefail
cd "$(dirname "$0")/../.."

HOSTS=(enerbypc enerbydev enerbywork enerbyserver enerbyservice)

echo "== 1. Formato (treefmt) =="
nix fmt -- --ci

echo
echo "== 2. Flake check sin construir =="
nix flake check --no-build

echo
echo "== 3. Evaluación de los 5 hosts (drvPath) =="
for host in "${HOSTS[@]}"; do
  drv="$(nix eval --raw ".#nixosConfigurations.${host}.config.system.build.toplevel.drvPath")"
  printf '%-15s %s\n' "$host" "$drv"
done

echo
echo "== 4. Secretos (gitleaks) =="
if [[ -d .git ]]; then
  gitleaks git --no-banner --redact --exit-code 1 .
else
  gitleaks dir --no-banner --redact --exit-code 1 .
fi

echo
echo "== 5. Lint de workflows y YAML =="
actionlint -no-color .github/workflows/*.yml
yamllint -c .yamllint.yml .github/workflows .github/ISSUE_TEMPLATE .sops.yaml

echo
echo "== 6. Shell scripts =="
shellcheck scripts/ci/*.sh scripts/github/*.sh

echo
echo "== 7. Política de ramas y título (si hay variables de PR) =="
if [[ -n "${BASE_REF:-}" && -n "${HEAD_REF:-}" ]]; then
  BASE_REF="$BASE_REF" HEAD_REF="$HEAD_REF" ./scripts/ci/check-branch-policy.sh
fi
if [[ -n "${PR_TITLE:-}" ]]; then
  PR_TITLE="$PR_TITLE" ./scripts/ci/check-conventional-title.sh
fi

echo
echo "VALIDACIÓN LOCAL COMPLETA: OK"
