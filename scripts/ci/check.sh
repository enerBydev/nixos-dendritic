#!/usr/bin/env bash
# Validación local/CI completa del repositorio NixOS Dendritic.
set -euo pipefail
cd "$(dirname "$0")/../.."

echo "== 1. Formato (treefmt) =="
nix fmt -- --ci

echo
echo "== 2. Lint Nix (statix) =="
statix check modules

echo
echo "== 3. Código muerto Nix (deadnix) =="
# Excluye sólo `_hardware/enerbydev.nix`: en el checkout local puede contener
# hardware real generado (`{ config, lib, pkgs, ... }` con parámetros sin usar)
# por `skip-worktree`; el resto de `modules` sigue auditándose.
deadnix --fail --exclude=modules/_hardware/enerbydev.nix modules

echo
echo "== 4. Flake check sin construir =="
nix flake check --no-build

echo
echo "== 5. Evaluación de los 5 hosts (drvPath) =="
nix eval --json .#nixosConfigurations \
  --apply 'cfgs: builtins.mapAttrs (_host: cfg: cfg.config.system.build.toplevel.drvPath) cfgs' \
  | jq -r 'to_entries[] | "\(.key)\t\(.value)"' | sort

echo
echo "== 6. Configuración de release-please (version.txt, manifiesto, CHANGELOG) =="
./scripts/ci/check-release-config.sh

echo
echo "== 7. Plantillas Btrfs (opciones de montaje en evaluación) =="
./scripts/ci/check-btrfs-templates.sh

echo
echo "== 8. Firewall de enerbywork (sin puertos abiertos / mDNS cerrado) =="
./scripts/ci/check-firewall-work.sh

echo
echo "== 9. Firewall del edge público (enerbyservice: sólo 80/443 TCP + 443 UDP) =="
./scripts/ci/check-firewall-edge.sh

echo
echo "== 10. Política Tailscale por host (UDP 41641 / DERP) =="
./scripts/ci/check-tailscale-policy.sh

echo
echo "== 11. Orden Dokploy (guard raw 3000 antes del bootstrap) =="
./scripts/ci/check-dokploy-order.sh

echo
echo "== 12. Actualización Dokploy verificada y reintento del bootstrap =="
./scripts/ci/check-dokploy-update.sh

echo
echo "== 13. Interfaz LAN del servidor (dendritic.lanInterface) =="
./scripts/ci/check-lan-interface.sh

echo
echo "== 14. Hardening y exposición del servidor =="
./scripts/ci/check-server-hardening.sh

echo
echo "== 15. Cobertura de hardening común y firewall de los 5 hosts =="
./scripts/ci/check-hardening-coverage.sh

echo
echo "== 16. Acceso interno del servidor (paneles sólo Tailscale/loopback) =="
./scripts/ci/check-server-access.sh

echo
echo "== 17. Consumidores de secretos (LoadCredential/permisos) =="
./scripts/ci/check-secret-consumers.sh

echo
echo "== 18. Secretos (gitleaks) =="
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  gitleaks git --no-banner --redact --exit-code 1 .
else
  gitleaks dir --no-banner --redact --exit-code 1 .
fi

echo
echo "== 19. Lint de workflows y YAML =="
actionlint -no-color .github/workflows/*.yml
yamllint -c .yamllint.yml .github/workflows .github/ISSUE_TEMPLATE .github/dependabot.yml .sops.yaml

echo
echo "== 20. Configuración de CI (CODEOWNERS, pins SHA, JSON release) =="
./scripts/ci/check-ci-config.sh

echo
echo "== 21. Consistencia de labels de GitHub (plantillas/Dependabot vs script) =="
./scripts/ci/check-github-labels.sh

echo
echo "== 22. Inventario de hosts coherente con el flake =="
./scripts/ci/check-host-inventory.sh

echo
echo "== 23. Shell scripts =="
mapfile -t SHELL_SCRIPTS < <(find scripts -type f -name '*.sh' | sort)
shellcheck "${SHELL_SCRIPTS[@]}"

echo
echo "== 24. Privacidad: sin UUIDs de hardware reales en documentación pública =="
./scripts/ci/check-no-hardware-uuids.sh

echo
echo "== 25. Privacidad: sin UUIDs de hardware reales en el índice git de _hardware =="
./scripts/ci/check-tracked-hardware.sh

echo
echo "== 26. Runbook de provisión (nixos-install separado de nixos-rebuild) =="
./scripts/ci/check-provision-docs.sh

echo
echo "== 27. Runbook de admin de Forgejo (CLI en PATH, config/work-path y contraseña segura) =="
./scripts/ci/check-forgejo-runbook.sh

echo
echo "== 28. zsh: compinit único en Home Manager (NixOS global desactivado) y completions/carapace =="
./scripts/ci/check-zsh-compinit.sh

echo
echo "== 29. Comandos wt documentados y smoke test de worktrunk 0.83.0 =="
./scripts/ci/check-wt-docs.sh

echo
echo "== 30. Política de ramas y título (si hay variables de PR) =="
if [[ -n "${BASE_REF:-}" && -n "${HEAD_REF:-}" ]]; then
  BASE_REF="$BASE_REF" HEAD_REF="$HEAD_REF" ./scripts/ci/check-branch-policy.sh
fi
if [[ -n "${PR_TITLE:-}" ]]; then
  PR_TITLE="$PR_TITLE" ./scripts/ci/check-conventional-title.sh
fi

echo
echo "VALIDACIÓN LOCAL COMPLETA: OK"
