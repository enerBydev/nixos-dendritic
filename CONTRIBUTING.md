# Contribuir

Gracias por contribuir a `nixos-dendritic`. Este repositorio gestiona cinco hosts NixOS 26.11 con el patrón Dendritic y Home Manager embebido.

## Flujo de ramas

```text
feature/*, fix/*, docs/*, style/*, refactor/*, perf/*, test/*, build/*, ci/*, chore/*,
experiment/*, dependabot/* y sync/main-to-dev-* ──PR──▶ dev
dev ──PR──▶ qa/staging (QA temporal) ──PR──▶ main (estable)
hotfix/* ──PR──▶ main ──back-merge──▶ dev
release-please--branches--main* ──PR──▶ main
```

- `main`, `dev` y `qa/staging` están protegidas con rulesets de repositorio activos (`proteccion-main`, `proteccion-dev`, `proteccion-qa-staging`): sin force-push (`non_fast_forward`), PR obligatorio, checks strict `nix-validate` y `pr-policy` (GitHub Actions, `integration_id=15368`), conversaciones resueltas, `required_approving_review_count=0` y `bypass_actors=[]` (sin bypass para admin; todo cambio entra por PR). `main` y `dev` bloquean borrado (`deletion`); `qa/staging` no incluye `deletion` por ser temporal, para poder eliminarla tras promover a `main`; al recrearla se reejecuta `./scripts/github/configure-branch-protection.sh enerBydev/nixos-dendritic` (idempotente, verifica los rulesets activos antes de retirar la protección clásica antigua y verifica la configuración final). La protección clásica está retirada (404).
- La topología se valida en CI con `scripts/ci/check-branch-policy.sh` (`pr-policy.yml`): hacia `dev` se permiten `feature/*`, `fix/*`, `docs/*`, `style/*`, `refactor/*`, `perf/*`, `test/*`, `build/*`, `ci/*`, `chore/*`, `experiment/*`, `dependabot/*` y `sync/main-to-dev-*`; `qa/staging` solo recibe `dev`; `main` solo recibe `qa/staging`, `hotfix/*` o `release-please--branches--main*`.
- El método de merge está impuesto técnicamente por rama en los rulesets: **Squash merge** hacia `dev` (`allowed_merge_methods: ["squash"]`) y **merge commit** hacia `main` y `qa/staging` (`["merge"]`) para las promociones `qa/staging -> main`, `hotfix/* -> main` y back-merges.
- Repositorios de documentación: `docs/public` tiene CI propio `Docs CI` (job `docs-validate`; `scripts/check-docs.py` valida enlaces/anclas, CODEOWNERS y guard de UUIDs/rutas `/dev/dm-N`) y `main` protegida por el ruleset `proteccion-docs-main` (PR obligatorio, merge commit, `bypass_actors=[]` y check strict `docs-validate` con `integration_id=15368`; `protected=true`, clásica 404), aplicado y verificado con `./scripts/github/configure-docs-protection.sh enerBydev/nixos-dendritic-docs-public` (idempotente). `docs/internal` usa el mismo CI con `--private` (permite UUIDs reales); su branch protection está limitada por el plan gratuito (HTTP 403, `protected=false`) y se complementa con repo privado, CODEOWNERS, CI y revisión en el repo principal.
- Títulos de PR y commits siguen **Conventional Commits** (`feat(enerbydev): ...`, `fix(server): ...`, `docs: ...`).
- Releases: `release-please` en `main` crea el PR de release y el tag `vX.Y.Z`; después `Sync Main to Dev` propone el back-merge. El back-merge también se dispara automáticamente con cada `push` a `main` (por ejemplo, al mergear `hotfix/*`) y puede lanzarse a mano con `workflow_dispatch` (tag opcional; vacío sincroniza el `main` actual) usando `scripts/github/sync-main-to-dev.sh`. Si hay conflictos, el workflow falla sin empujar una rama vacía, publica un job summary y abre/comenta un issue con label `ci` con los archivos y pasos de resolución; la limpieza posterior borra ramas `sync/main-to-dev-*` ya fusionadas sin PR abierto.
- Dependencias y cadena de suministro: `dependabot.yml` actualiza semanalmente hacia `dev` las GitHub Actions y el submódulo `docs/public` (`docs/internal` se ignora por ser privado de una cuenta personal); `update-flake-lock.yml` propone semanalmente (o a mano) un PR a `dev` con `nix flake update` usando `RELEASE_PLEASE_TOKEN`. Todos los `uses:` de los workflows deben estar pineados a un SHA de 40 hex; los controles de seguridad y la allowlist de Actions se aplican/verifican con `./scripts/github/configure-supply-chain.sh enerBydev/nixos-dendritic` (idempotente). Si añades una acción nueva, pínala por SHA y añade su patrón `owner/repo@*` a `patterns_allowed` en ese script.
- Labels: si añades un label a una plantilla de issue (`.github/ISSUE_TEMPLATE/*.yml`) o a `.github/dependabot.yml`, añádelo también al array `labels=(...)` de `scripts/github/configure-branch-protection.sh` (que los crea/verifica en GitHub). `scripts/ci/check-github-labels.sh`, integrado en `scripts/ci/check.sh`, falla en CI si alguna referencia no está definida en el script.
- Configuración CI: `scripts/ci/check-ci-config.sh` (sección 17 de `scripts/ci/check.sh`) valida `.github/CODEOWNERS` (entrada raíz `* @enerBydev`, cobertura de `docs/` y `secrets/` o `.github/`, patrón + owner por línea), que `check.sh` decida gitleaks con `git rev-parse --is-inside-work-tree` (no `[[ -d .git ]]`) y conserve `gitleaks dir` fuera de git, que `yamllint` incluya `.github/dependabot.yml`, que `check.sh` invoque `check-release-config.sh`, que `release-please-config.json`/`.release-please-manifest.json` sean JSON válidos y que todos los `uses:` externos de los workflows estén pineados a SHA de 40 hex; admite ruta de repo opcional para pruebas negativas.

## Desarrollo local

```bash
nix develop
./scripts/ci/check.sh
```

`check.sh` funciona igual en un checkout normal y en un worktree (`wt`/`git worktree`, donde `.git` es un archivo): detecta el repositorio con `git rev-parse --is-inside-work-tree` y ejecuta `gitleaks git` sobre el historial; solo fuera de un repositorio git usa `gitleaks dir`.

Antes de abrir PR:

```bash
nix fmt -- --ci
nix flake check --no-build
for h in enerbypc enerbydev enerbywork enerbyserver enerbyservice; do
  nix eval --raw ".#nixosConfigurations.$h.config.system.build.toplevel.drvPath"
done
```

## Reglas de arquitectura Dendritic

1. Un archivo en `modules/` (salvo `/_`) es un módulo de flake-parts auto-importado; un archivo = una característica.
2. Aspectos NixOS en `modules/aspects/*.nix` (`flake.modules.nixos.<aspecto>`); aspectos Home Manager en `modules/aspects/home/*.nix` (`flake.modules.homeManager.<aspecto>`).
3. Hosts en `modules/hosts/<host>.nix`; componen aspectos por nombre y declaran `dendritic.hosts.<host>`.
4. No usar `specialArgs`; compartir con opciones propias (`dendritic.*`) o `let` bindings.
5. Importar un aspecto = habilitar la característica; no usar `mkEnableOption` en aspectos de infraestructura.
6. Hardware en `modules/_hardware/<host>.nix` (ignorado por `import-tree`); las plantillas públicas no llevan UUIDs reales.
7. Secretos: solo cifrados con `sops` en `secrets/<host>/`; claves privadas fuera del repo; nunca commitear `.dec.yaml`, claves age ni tokens.
8. GUI (`sublime4`, `obsidian`) solo en hosts con COSMIC; CLI/IA/zsh en los cinco hosts.

## Documentación

- `docs/public`: documentación pública de uso y configuración (submódulo público).
- `docs/internal`: runbooks, decisiones internas y auditorías (submódulo privado; el CI público inicializa solo `docs/public` por HTTPS y no requiere `docs/internal`).
- Ambos repositorios de documentación tienen CI propio `Docs CI` (`docs-validate`); `docs/public` está protegido por el ruleset `proteccion-docs-main` y `docs/internal` (privado, plan gratuito) documenta su limitación HTTP 403 y aplica controles alternativos (repo privado, CODEOWNERS, CI y revisión en el repo principal).
- `AGENTS.md`: guía operativa para agentes de IA; `nix-super-skill` vendoreada en `.opencode/`.

## Checklist de PR

Usa la plantilla `.github/PULL_REQUEST_TEMPLATE.md`. Los PR que añadan paquetes unfree deben justificarlo; los que toquen red/SSH/secretos requieren revisión especial.
