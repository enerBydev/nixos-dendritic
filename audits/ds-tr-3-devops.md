# Auditoría DevOps — CI/CD, ramas, versionado, GitHub y submódulos

## Metadatos

| Campo | Valor |
|---|---|
| Slug | `ds-tr-3-devops` |
| Ámbito | CI/CD, ramas, versionado, GitHub, plantillas, Dependabot y submódulos |
| Modelo auditor | `tokenrouter/deepseek/deepseek-v4.1-flash-1214-free` |
| Rama de auditoría | `docs/audit-ds-tr-3-devops` |
| Commit base | `f7b79ac` (`docs(validation): actualiza evidencia de nuevas características`) |
| Worktree | `/home/enerby/audit-worktrees/ds-tr-3-devops` |
| Repo principal | `/etc/nixos`; GitHub `enerBydev/nixos-dendritic` (público) |
| Fecha de auditoría | 2026-12-30 (UTC) |
| Evidencia `classify` | `audits/classify/ds-tr-3-devops-input.json` (12 preguntas) y `audits/classify/ds-tr-3-devops-output.json` |
| Modo | Solo lectura sobre código/configuración, GitHub y submódulos; sin push ni cambios remotos salvo el commit de este informe |

## Resumen ejecutivo

El repositorio tiene una base local de CI/CD razonablemente bien construida: los cinco
workflows existen, las acciones de terceros están fijadas por SHA completo y verificadas
contra sus tags upstream, los permisos de los workflows son mínimos, `actionlint`,
`yamllint`, `shellcheck`, `gitleaks` (git y dir) y `nix flake check --no-build` pasan en
el worktree, y los submódulos apuntan exactamente a `main` de sus repos remotos.

Sin embargo, el **estado operativo en GitHub no coincide con el diseño documentado**:

1. **`main`, `dev` y `qa/staging` NO están protegidas**: la API de branch protection
   devuelve `404` para las tres, `rulesets` está vacío y las tres ramas tienen
   `protected: false`. El script `scripts/github/configure-branch-protection.sh` no se ha
   aplicado (tampoco sus labels ni los ajustes de merge/wiki/projects).
2. **GitHub Actions nunca ha ejecutado ningún workflow**: la API reporta
   `total_count: 0` runs pese a que los cinco workflows figuran `active`. El CI remoto y
   `release-please` (que depende de `workflow_run` de CI exitoso en `main`) no están
   verificados en GitHub.
3. **No existe `RELEASE_PLEASE_TOKEN`** (secrets de Actions vacío) y los workflows caen
   silenciosamente a `GITHUB_TOKEN`, que por diseño de GitHub no dispara nuevos workflows;
   esto rompe los checks del PR de release y el back-merge automático tras `release: published`.
4. **El versionado está roto/incoherente**: `release-type: simple` exige `version.txt` y
   el repo no lo tiene; además el tag `v0.1.0` apunta a `f7b79ac` sin GitHub Release
   publicado y con cambios bajo `[Unreleased]` dentro del propio commit etiquetado.
5. **El manejo de conflictos de `sync-main-to-dev.yml` es defectuoso**: ante conflictos
   aborta el merge, reinicia la rama a `origin/dev`, la empuja idéntica a `dev` y luego
   intenta abrir un PR que no tiene commits nuevos.

Hallazgos adicionales relevantes: los labels referenciados por plantillas y Dependabot no
existen; Dependabot/security updates están deshabilitados y no cubre submódulos ni
`flake.lock`; `allowed_actions=all` y `sha_pinning_required=false`; el UUID LUKS real de
`enerbydev` está publicado en `README.md` y `docs/public/` pese a la regla 8 de `AGENTS.md`;
`scripts/ci/check.sh` cae a `gitleaks dir` (sin historial) en worktrees porque comprueba
`[[ -d .git ]]`; y diversa documentación sigue describiendo la publicación como pendiente.

La evaluación `classify` de 12 preguntas sitúa la madurez CI/CD en **1.03/4 (`Baja`,
probabilidad 0.93)** y confirma con alta probabilidad los hallazgos principales
(protección ausente 0.81; CI remoto sin ejecuciones 0.89; fallo rápido sin PAT 0.86;
`simple` sin `version.txt` 0.90; tag sin release 0.88; back-merge conflictivo 0.94;
rulesets y método de merge 0.93; UUID público 0.95; gitleaks en worktree 0.91).

## Metodología

- **Skill Nix**: se cargaron `.opencode/skills/nix-super-skill/SKILL.md` y
  `.opencode/skill/nix-super-skill/USAGE.md`. Las herramientas MCP `nix.*` no están
  expuestas en esta sesión de subagente; siguiendo el contrato de la skill ("MCP startup,
  timeouts and fallback"), se usó la CLI de Nix para operaciones concretas de lectura
  (`nix flake check --no-build`, `nix develop --command ...`) y se documenta aquí el
  fallback, sin inventar resultados.
- **Inventario**: `git ls-files` (102 archivos, incluyendo ocultos) y
  `git submodule status` con `docs/public` y `docs/internal` inicializados.
- **GitHub (solo lectura)**: `gh api` sobre repositorio, ramas, protección, rulesets,
  labels, secrets, permisos de Actions, security settings, workflows, runs, tags,
  releases y alertas; `gh label list`; `git ls-remote origin`.
- **Verificación de pins**: `gh api repos/<owner>/<repo>/git/ref/tags/<tag>` para
  `actions/checkout v7.0.1`, `DeterminateSystems/nix-installer-action v23` y
  `googleapis/release-please-action v5.0.3`.
- **Lint/validación local** (en `nix develop`):
  - `actionlint -no-color .github/workflows/*.yml` → rc 0.
  - `yamllint -c .yamllint.yml .github/workflows .github/ISSUE_TEMPLATE .sops.yaml` → rc 0;
    también `yamllint -c .yamllint.yml .github/dependabot.yml` → rc 0 (pero `check.sh` no lo incluye).
  - `shellcheck scripts/ci/*.sh scripts/github/*.sh scripts/use-local-hardware.sh` → rc 0.
  - `gitleaks git --no-banner --redact --exit-code 1 .` → 10 commits, `no leaks found`.
  - `gitleaks dir --no-banner --redact --exit-code 1 .` → `no leaks found`.
  - `bash -n` sobre los cinco scripts shell → OK.
  - `nix flake check --no-build` → `all checks passed!` con el warning esperado
    `unknown flake output 'modules'`.
  - Pruebas propias de `check-branch-policy.sh` y `check-conventional-title.sh` con
    matrices permitidas/rechazadas: coinciden con `docs/internal/validation/ci-policy-tests.txt`.
- **Limitación**: `nix develop --command ./scripts/ci/check.sh` se intentó ejecutar y
  quedó bloqueado más de 420 s (contención del caché SQLite de Nix por auditorías
  paralelas: `error (ignored): SQLite database ... is busy`), por lo que se abortó sin
  completar; no dejó cambios en el árbol (`git status --short` vacío). Sus pasos
  individuales sí se ejecutaron y pasaron. `treefmt --ci` aislado no aplica porque el
  devShell no incluye `treefmt.toml` (la config viene del flake); la evidencia interna
  previa registra `nix fmt -- --ci` con 0 cambios en `bd7352f`.
- **`classify`**: una llamada real a `tools.classify` vía `/tmp/opencode/bin/classify`
  con 12 preguntas (predicados, elecciones y un score) relevantes a este ámbito; entrada
  y salida crudas guardadas en `audits/classify/`.
- **Fuentes externas consultadas**:
  - GitHub REST rulesets (`allowed_merge_methods`):
    <https://docs.github.com/en/rest/repos/rules?apiVersion=2022-11-28>
  - GitHub REST branch protection (`required_approving_review_count` 0–6):
    <https://docs.github.com/en/rest/branches/branch-protection?apiVersion=2022-11-28>
  - Eventos disparados con `GITHUB_TOKEN`:
    <https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/trigger-a-workflow>
  - release-please release types (`simple` requiere `version.txt`):
    <https://github.com/googleapis/release-please/blob/main/docs/customizing.md>
    y `src/strategies/simple.ts` (`createIfMissing: false`).
  - release-please-action v5.0.3 inputs:
    <https://github.com/googleapis/release-please-action/blob/v5.0.3/action.yml>
  - Ecosistemas Dependabot (`gitsubmodule`):
    <https://docs.github.com/en/code-security/dependabot/ecosystems-supported-by-dependabot/supported-ecosystems-and-repositories>

## Matriz de cobertura explícita

| Archivo/objeto | Revisión | Notas de evidencia |
|---|---|---|
| `.github/workflows/ci.yml` | Completa | Trigger push/PR `dev`/`main`/`qa/staging`, permisos `contents: read`, concurrencia por PR/ref, checkout con `persist-credentials: false`, Nix + `check.sh` |
| `.github/workflows/pr-policy.yml` | Completa | Branch policy + título convencional; permisos lectura; sin historial necesario |
| `.github/workflows/release-please.yml` | Completa | `workflow_run` CI→`main`, action pineada v5.0.3, fallback token |
| `.github/workflows/sync-main-to-dev.yml` | Completa | Disparador `release: published`/manual, validación de tag, merge/PR back-merge |
| `.github/workflows/host-build.yml` | Completa | `workflow_dispatch` con `choice` de 5 hosts; build toplevel |
| `.github/dependabot.yml` | Completa | Solo `github-actions`, target `dev`, labels inexistentes |
| `.github/ISSUE_TEMPLATE/bug_report.yml` | Completa | Label `triage` inexistente; campos y validaciones |
| `.github/ISSUE_TEMPLATE/config.yml` | Completa | `blank_issues_enabled: false`, enlaces a Security Advisory y docs |
| `.github/ISSUE_TEMPLATE/feature_request.yml` | Completa | Label `enhancement` existente; criterios Dendritic |
| `.github/ISSUE_TEMPLATE/host_change.yml` | Completa | Label `host-change` inexistente; checks de puertos/secretos opcionales |
| `.github/PULL_REQUEST_TEMPLATE.md` | Completa | Checklist validación/seguridad/ramas |
| `.github/CODEOWNERS` | Completa | `* @enerBydev` + rutas `docs/*`, `.github/`, `secrets/`, `.sops.yaml` |
| `scripts/ci/check.sh` | Completa | Pasos 1–7; bug `[[ -d .git ]]`; yamllint omite dependabot/config JSON |
| `scripts/ci/check-branch-policy.sh` | Completa | Regex por base; permite `experiment/*` y `dependabot/*` |
| `scripts/ci/check-conventional-title.sh` | Completa | Regex Conventional Commits; probado con casos OK/FAIL |
| `scripts/github/configure-branch-protection.sh` | Completa | Labels + settings + protección main/dev; no ejecutado en GitHub |
| `scripts/use-local-hardware.sh` | Completa | `skip-worktree`; sin relación con CI remoto |
| `.yamllint.yml` | Completa | Reglas activas; coherente con los YAML actuales |
| `release-please-config.json` | Completa | `simple`, `include-v-in-tag`, changelog, manifest `.` |
| `.release-please-manifest.json` | Completa | `{".": "0.1.0"}` |
| `CHANGELOG.md` | Completa | `[Unreleased]` y `[0.1.0]`; formato manual distinto al de release-please |
| `CONTRIBUTING.md` | Completa | Flujo de ramas, merge methods, validación local; afirma protecciones que no existen |
| `SECURITY.md` | Completa | Advisories, sops, exposición de hosts |
| `AGENTS.md` | Completa | Reglas Dendritic, ramas, secretos, UUIDs/hardware |
| `.gitignore` | Completa | Ignora build, secretos locales, cachés, estado `.opencode` |
| `.gitmodules` | Completa | `docs/public` HTTPS, `docs/internal` SSH, ambos `branch = main` |
| `.sops.yaml` | Completa | Claves públicas age work/server/service; reglas por ruta |
| `secrets/server/example.yaml` | Completa (cabecera/estructura) | Cifrado SOPS válido; `gitleaks` sin fugas |
| `flake.nix` / `flake.lock` | Relativa a CI | 7 inputs lockeados; `nix flake check --no-build` OK |
| `modules/dev/devshell.nix` | Completa | Incluye git, gitleaks, actionlint, shellcheck, yamllint, sops, age, jq, yq, treefmt, just |
| `modules/dev/formatter.nix` | Completa | treefmt con nixfmt/deadnix/statix; excluye hardware |
| `modules/options.nix`, `modules/hosts.nix`, `modules/systems.nix` | Completas | Relevantes a evaluación CI; opciones Dendritic y `x86_64-linux` |
| `modules/hosts/*.nix` | Completas | Barrido transversal de hosts y firewall/aspectos |
| `modules/_hardware/*.nix` | Barrido + grep UUID | Plantillas genéricas sin UUID; docs públicas sí exponen UUID real |
| Resto de `modules/aspects/**`, `modules/_lib`, `modules/aspects/home/**` | Barrido con `git ls-files` + `rg` | Sin hallazgos específicos de CI/CD; se revisó terminología de secretos/placeholder/CI |
| `.opencode/skills/nix-super-skill/SKILL.md`, `.opencode/skill/nix-super-skill/USAGE.md` | Completas | Skill cargada y fallback CLI aplicado |
| `.editorconfig`, `LICENSE`, `README.md` | Completas | README con UUID real y secciones de publicación obsoletas |
| `docs/public/ci-cd.md`, `docs/public/validation.md` | Completas | Fuente principal de contrato CI; contradicciones y UUID |
| `docs/public/{README,architecture,hosts,operations,secrets,storage-hibernation,tools}.md` | Completas/búsqueda dirigida | `storage-hibernation.md` con UUID real; README con clon `--recurse-submodules` |
| `docs/public/.github/CODEOWNERS` | Completa | `* @enerBydev` |
| `docs/internal/README.md`, `docs/internal/.github/CODEOWNERS` | Completas | Repo privado; CODEOWNERS presente |
| `docs/internal/validation/{README.md,ci-policy-tests.txt,local-check.log,fresh-clone.txt}` | Completas/cabeceras | Evidencia en `bd7352f`/9 commits, no en `f7b79ac`/10 commits |
| `docs/internal/workflows/subagents.md` | Completa | Registro de workflows; dice 2 llamadas classify cuando hay 3 (A/B/C) |
| `docs/internal/research/audit-cicd.md`, `docs/internal/runbooks/pending-and-risks.md` | Completas | Contexto de auditoría previa; varios puntos siguen abiertos |
| Submódulos `docs/public`, `docs/internal` | `git submodule status` + `git ls-remote` + `git log` | Remotos y punteros sincronizados en `main`; sin protección en GitHub |
| GitHub remoto (`enerBydev/nixos-dendritic` y repos docs) | `gh api` (solo lectura) | Rama/protección/labels/secrets/actions/runs/security/releases |

## Matriz de workflows y ramas

### Workflows

| Workflow | Disparador | Job/check | Permisos | Acciones pineadas | Estado observado |
|---|---|---|---|---|---|
| `ci.yml` | push y PR a `dev`/`main`/`qa/staging`; `workflow_dispatch`; `types: [opened, synchronize, reopened]` | `nix-validate` (check requerido) | `contents: read` top-level | checkout `3d3c42e…` v7.0.1; nix-installer `3138316…` v23 (verificadas) | Activo, **0 runs**; concurrencia `ci-<evento>-<PR o ref>` correcta |
| `pr-policy.yml` | PR a `dev`/`main`/`qa/staging`; `types: [opened, synchronize, reopened, edited]` | `pr-policy` (check requerido) | `contents: read`, `pull-requests: read` | checkout `3d3c42e…` v7.0.1 (verificada) | Activo, **0 runs** |
| `release-please.yml` | `workflow_run` CI completed en `main` | `release-please` | `contents: write`, `pull-requests: write` | release-please `551209b…` v5.0.3 (verificada) | Activo, **0 runs**; sin `RELEASE_PLEASE_TOKEN`; cae a `GITHUB_TOKEN` |
| `sync-main-to-dev.yml` | `release: published` + `workflow_dispatch` | `backmerge` | `contents: write`, `pull-requests: write` | checkout `3d3c42e…` v7.0.1 (verificada) | Activo, **0 runs**; sin token PAT; conflicto roto |
| `host-build.yml` | `workflow_dispatch` con `choice` de host | `build-<host>` | `contents: read` | checkout `3d3c42e…`; nix-installer `3138316…` (verificadas) | Activo, **0 runs**; no documentado en docs/README |

### Ramas y protección real en GitHub

| Rama | SHA actual | `protected` | Branch protection API | Rulesets | Contrato documentado | Estado |
|---|---|---|---|---|---|---|
| `main` | `f7b79ac` | `false` | HTTP 404 “Branch not protected” | `[]` | PR desde `qa/staging`/`hotfix/*`/release-please, checks `nix-validate`+`pr-policy`, sin force-push/borrado, `enforce_admins` | **No cumple** |
| `dev` | `f7b79ac` | `false` | HTTP 404 “Branch not protected” | `[]` | PR desde `feature|fix|docs|ci|test|chore/*`, squash, checks, sin force-push/borrado | **No cumple** |
| `qa/staging` | `f7b79ac` | `false` | HTTP 404 “Branch not protected” | `[]` | Temporal, PR solo desde `dev`, se elimina tras promover a `main` | Existe sin promover/eliminar; sin protección (diseño lo permite temporalmente) |

### Ajustes reales del repo vs script

| Ajuste | Script (`configure-branch-protection.sh`) | GitHub real | Diferencia |
|---|---|---|---|
| `allow_squash_merge` | `true` | `true` | OK |
| `allow_merge_commit` | `true` | `true` | OK |
| `allow_rebase_merge` | `false` | `true` | **Drift** |
| `allow_update_branch` | `true` | `false` | **Drift** |
| `delete_branch_on_merge` | `false` | `false` | OK |
| `has_projects` | `false` | `true` | **Drift** |
| `has_wiki` | `false` | `true` | **Drift** |
| Labels (`triage`, `host-change`, `dependencies`, `ci`, `security`, `release`) | Creados por script | Ausentes (solo labels por defecto + `bug`/`enhancement`/`documentation`) | **Drift** |
| `RELEASE_PLEASE_TOKEN` | Documentado como obligatorio | Secrets de Actions vacío | **Ausente** |

### Submódulos

| Submódulo | URL `.gitmodules` | Rama | Puntero local | Remoto `main` | Sincronizado | Protección GitHub |
|---|---|---|---|---|---|---|
| `docs/public` | `https://github.com/enerBydev/nixos-dendritic-docs-public.git` | `main` | `e886f9c…` | `e886f9c…` | Sí | `main` unprotected (404); CODEOWNERS presente; sin workflows propios |
| `docs/internal` | `git@github.com:enerBydev/nixos-dendritic-docs-internal.git` | `main` | `af4527f…` | `af4527f…` | Sí | Privado; API de protección/rulesets 403 “Upgrade to GitHub Pro or make this repository public”; CODEOWNERS presente |

## Hallazgos

Escala de severidad: **Crítica** (bloquea operación/seguridad), **Alta** (rompe garantía
principal), **Media** (riesgo relevante o control ausente), **Baja** (calidad/documentación).
Cada hallazgo incluye evidencia, impacto, recomendación y resultado `classify` cuando aplica.

### F-01 — Crítica: protecciones de rama y rulesets no aplicados en GitHub

- **Evidencia**:
  - `gh api repos/enerBydev/nixos-dendritic/branches`:
    `{"name":"dev","protected":false}`, `{"name":"main","protected":false}`,
    `{"name":"qa/staging","protected":false}`.
  - `gh api repos/enerBydev/nixos-dendritic/branches/main/protection` (y `dev`/`qa/staging`)
    → `{"message":"Branch not protected", ... "status":"404"}`.
  - `gh api repos/enerBydev/nixos-dendritic/rulesets` → `[]`.
  - `gh api repos/enerBydev/nixos-dendritic` muestra `allow_rebase_merge=true`,
    `allow_update_branch=false`, `has_projects=true`, `has_wiki=true`, frente a
    `scripts/github/configure-branch-protection.sh:36-45` que configura lo contrario.
  - El script define protección en `scripts/github/configure-branch-protection.sh:50-76`
    con checks `["nix-validate","pr-policy"]`, `enforce_admins: true`, sin force-push ni
    borrado; `docs/public/ci-cd.md:16` y `CONTRIBUTING.md:13` lo presentan como estado real.
- **Impacto**: el contrato de ramas es solo documental; no hay PR obligatorio ni checks
  requeridos, se permite force-push/borrado y el repo conserva ajustes no deseados
  (rebase merge habilitado, wiki/projects activos). Cualquier push directo a `main`/`dev`
  pasa sin validación.
- **Recomendación**: ejecutar el script o migrar a rulesets; verificar con
  `gh api .../branches/main/protection` y `.../rulesets`; ajustar labels y settings en la
  misma operación; documentar el procedimiento de aplicación y verificación.
- **Classify**: `proteccion_ramas_ausente_bloqueante` = 0.81.

### F-02 — Alta: cero ejecuciones de GitHub Actions; CI remoto no verificado

- **Evidencia**:
  - `gh api repos/enerBydev/nixos-dendritic/actions/runs?per_page=20` →
    `{"runs":[],"total_count":0}`; `gh run list --repo enerBydev/nixos-dendritic --limit 15`
    sin salida.
  - `gh workflow list --repo enerBydev/nixos-dendritic` muestra los 5 workflows `active`
    (`CI`, `Host Build (manual)`, `PR Policy`, `Release Please`, `Sync Main to Dev`).
  - `docs/public/validation.md:10` y `README.md:93` afirman “Validación local = CI”, pero
    no hay evidencia de ejecución en GitHub; `release-please.yml:1-7` depende de
    `workflow_run` de CI exitoso en `main`, por lo que tampoco se ha ejecutado release-please.
  - `docs/internal/validation/local-check.log:45` registra 9 commits escaneados y
    `docs/internal/validation/fresh-clone.txt:1` apunta a `bd7352f`, mientras HEAD tiene
    10 commits (`f7b79ac`): la evidencia interna no corresponde al commit auditado.
- **Impacto**: no está probado que `nix develop --command ./scripts/ci/check.sh`, los
  permisos, la caché Nix ni `release-please` funcionen en Actions; si se activan las
  protecciones, los checks obligatorios bloquearán merges hasta que exista una ejecución
  real exitosa. El back-merge y el versionado nunca se han probado de extremo a extremo.
- **Recomendación**: tras aplicar protección, ejecutar `workflow_dispatch` de `ci.yml` y
  `host-build.yml` sobre `main` (o un push de prueba vía PR), verificar run/conclusiones y
  actualizar evidencia de validación al commit HEAD; no considerar el CI operativo hasta
  ver al menos una ejecución remota verde de `nix-validate` y `pr-policy`.
- **Classify**: `ci_remoto_sin_ejecuciones_riesgo` = 0.89.

### F-03 — Alta: `RELEASE_PLEASE_TOKEN` ausente y fallback silencioso a `GITHUB_TOKEN`

- **Evidencia**:
  - `gh api repos/enerBydev/nixos-dendritic/actions/secrets --jq '.secrets[].name'` → vacío.
  - `release-please.yml:29`: `token: ${{ secrets.RELEASE_PLEASE_TOKEN || secrets.GITHUB_TOKEN }}`.
  - `sync-main-to-dev.yml:28`: `GH_TOKEN: ${{ secrets.RELEASE_PLEASE_TOKEN || secrets.GITHUB_TOKEN }}`.
  - `docs/public/ci-cd.md:51` reconoce que `RELEASE_PLEASE_TOKEN` es obligatorio porque
    “los eventos generados con `GITHUB_TOKEN` no inician workflows”.
  - Documentación oficial de GitHub consultada: los eventos provocados por
    `GITHUB_TOKEN` no crean nuevos workflow runs (salvo `workflow_dispatch` y
    `repository_dispatch`): <https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/trigger-a-workflow>.
- **Impacto**: con el fallback, el PR de release-please no dispara `ci.yml`/`pr-policy.yml`
  (si las protecciones están activas, sus checks requeridos nunca se reportan y el PR no
  puede mergearse); el evento `release: published` no dispara `sync-main-to-dev.yml`, por
  lo que no hay back-merge automático. El workflow no avisa de la degradación.
- **Recomendación**: crear `RELEASE_PLEASE_TOKEN` (PAT fine-grained con `contents: write`
  y `pull-requests: write`) o usar un GitHub App token efímero; hacer que el workflow
  falle rápido con mensaje claro si el token no es un PAT/App token (o documentar
  explícitamente que se requiere) en lugar de usar `|| secrets.GITHUB_TOKEN` en silencio.
- **Classify**: `pat_obligatorio_fallar_rapido` = 0.86; elección
  `autenticacion_release_please`: `pat_release_please` 0.74 (`github_app_token` 0.23).

### F-04 — Alta: `release-type: simple` sin `version.txt`

- **Evidencia**:
  - `release-please-config.json:2`: `"release-type": "simple"`.
  - `git ls-files | rg -i 'version|changelog'` solo devuelve `CHANGELOG.md`; no existe
    `version.txt`.
  - Documentación oficial de release-please: `simple` = “A repository with a version.txt
    and a CHANGELOG.md”:
    <https://github.com/googleapis/release-please/blob/main/docs/customizing.md>.
  - Código de la estrategia `Simple` (`src/strategies/simple.ts`): añade un update sobre
    `versionFile` (`version.txt` por defecto) con `createIfMissing: false`.
- **Impacto**: la primera ejecución real de release-please no podrá actualizar
  `version.txt` (archivo inexistente) y el PR de release fallará o no cumplirá el contrato
  de la estrategia; el versionado automático no está listo aunque el manifiesto exista.
- **Recomendación**: crear `version.txt` con `0.1.0` (y versionarlo) o cambiar a una
  estrategia soportada para este repo (p. ej. `simple` con `version.txt` documentado);
  probar release-please en una rama/PR de ensayo antes de confiar en el flujo.
- **Classify**: `simple_sin_version_txt_defecto` = 0.90.

### F-05 — Media/Alta: tag `v0.1.0` sin GitHub Release y estado de versión incoherente

- **Evidencia**:
  - `git ls-remote origin` y `git rev-list -n1 v0.1.0` → `v0.1.0` apunta a `f7b79ac`,
    igual que `main`, `dev` y `qa/staging`.
  - `gh release list --repo enerBydev/nixos-dendritic` → vacío; `gh api .../releases` no
    muestra release publicado.
  - `.release-please-manifest.json:2` → `{".": "0.1.0"}`; `CHANGELOG.md:5-17` tiene
    `[Unreleased]` con las características nuevas dentro del mismo commit etiquetado
    `v0.1.0`; `CHANGELOG.md:18-28` es el bloque `[0.1.0]` sin esos cambios.
  - `release-please` busca commits posteriores al último tag/release; al no haber commits
    después de `f7b79ac`, no propondrá un PR que incorpore los cambios `[Unreleased]` a
    una release.
- **Impacto**: las notas de release y el evento `release: published` no reflejan los
  cambios ya etiquetados; el back-merge no se dispara; el estado tag/manifiesto/CHANGELOG
  es confuso para futuras releases.
- **Recomendación**: decidir si `v0.1.0` debe tener GitHub Release con notas que incluyan
  esos cambios o si el tag debe moverse/eliminarse (sin reescribir ramas protegidas);
  alinear `CHANGELOG.md` con el formato de release-please, crear el release real y
  verificar el disparo de `sync-main-to-dev`.
- **Classify**: `tag_sin_release_inconsistente` = 0.88.

### F-06 — Media: `sync-main-to-dev.yml` rompe el flujo ante conflictos y no cubre hotfix

- **Evidencia**:
  - `sync-main-to-dev.yml:66-73`: si `git merge --no-ff origin/main` falla, ejecuta
    `git merge --abort`, `git switch -C "$branch" origin/dev` y `git push -u origin "$branch"`.
    La rama queda apuntando al mismo commit que `origin/dev` (sin commits nuevos).
  - `sync-main-to-dev.yml:85-91`: luego intenta `gh pr create --base dev --head "$SYNC_BRANCH"`
    con un body que reconoce que “esta rama parte de dev sin el merge”. GitHub no puede
    abrir un PR con diff vacío entre `dev` y una rama idéntica a `dev` (error “No commits
    between dev and …”), o el PR no aporta el merge esperado.
  - `sync-main-to-dev.yml:3-11` solo se dispara por `release: published` o
    `workflow_dispatch`; un `hotfix/* -> main` que no genere release no tiene back-merge
    automático, aunque `AGENTS.md:28-29` y `CONTRIBUTING.md:10` lo presentan como parte del flujo.
- **Impacto**: ante conflictos reales el workflow falla de forma confusa y deja una rama
  `sync/main-to-dev-*` sin contenido; los hotfix pueden divergir `main` de `dev` hasta el
  siguiente release/manual.
- **Recomendación**: en caso de conflicto, fallar el job con anotación clara y abrir issue
  (o publicar job summary) en vez de empujar una rama vacía; si se quiere PR con conflictos,
  usar una rama con contenido real y base adecuada. Añadir un back-merge automático para
  `hotfix/*` (o documentar que requiere `workflow_dispatch`) y limpiar ramas `sync/*`
  tras merge.
- **Classify**: `backmerge_conflicto_roto` = 0.94.

### F-07 — Media: documentación incorrecta sobre método de merge; migrar a rulesets

- **Evidencia**:
  - `docs/public/ci-cd.md:16` afirma: “GitHub no permite restringir por API el método de
    merge por rama, así que la regla ‘squash a dev / merge commit a main’ se revisa en
    cada PR”.
  - La API oficial de repository rulesets (regla `pull_request`) soporta
    `allowed_merge_methods` (`merge`, `squash`, `rebase`):
    <https://docs.github.com/en/rest/repos/rules?apiVersion=2022-11-28>.
  - El repo real tiene `allow_rebase_merge=true`, `allow_squash_merge=true`,
    `allow_merge_commit=true` y `rulesets=[]`.
- **Impacto**: no hay control técnico que impida un squash accidental de `qa/staging` a
  `main` (colapsaría commits convencionales y afectaría el cálculo de release-please) ni
  un merge commit en `dev`; la documentación desincentiva una solución soportada.
- **Recomendación**: crear rulesets por rama: `main` con `allowed_merge_methods: ["merge"]`,
  `dev` con `["squash"]` (y bypass/bypass_actors adecuados para release-please/admin),
  checks requeridos y bloqueo de force-push/borrado; actualizar `docs/public/ci-cd.md:16`.
- **Classify**: `rulesets_metodo_merge_recomendado` = 0.93.

### F-08 — Media: Dependabot y cadena de suministro incompletos

- **Evidencia**:
  - `.github/dependabot.yml:1-14` solo declara `package-ecosystem: github-actions`;
    no hay `gitsubmodule` (ecosistema soportado por Dependabot:
    <https://docs.github.com/en/code-security/dependabot/ecosystems-supported-by-dependabot/supported-ecosystems-and-repositories>)
    ni actualización de `flake.lock`.
  - `gh api repos/enerBydev/nixos-dendritic`:
    `security_and_analysis.dependabot_security_updates.status = "disabled"`;
    `secret_scanning_non_provider_patterns.status = "disabled"`;
    `secret_scanning_validity_checks.status = "disabled"`; `vulnerability-alerts` responde
    HTTP 404 (alertas deshabilitadas).
  - `gh api repos/enerBydev/nixos-dendritic/actions/permissions`:
    `{"allowed_actions":"all","sha_pinning_required":false}`.
  - Labels `dependencies` y `ci` declarados en `dependabot.yml:8-10` no existen en el repo.
- **Impacto**: los punteros de submódulos y `flake.lock` pueden quedar obsoletos sin aviso;
  no hay alertas/actualizaciones de seguridad automáticas; cualquier acción no fijada por
  SHA podría añadirse si se modifica un workflow (las actuales sí están pineadas); las
  labels de Dependabot no se aplicarán.
- **Recomendación**: añadir `gitsubmodule` a Dependabot y un workflow/renovate para
  `flake.lock`; habilitar Dependabot alerts/security updates y `secret_scanning_non_provider_patterns`/validity checks;
  restringir `allowed_actions` y activar `sha_pinning_required=true`; crear labels
  `dependencies` y `ci` (o quitar referencias).
- **Classify**: elección `estrategia_actualizacion_dependencias` =
  `actions_y_gitsubmodule_mas_flake` 0.99.

### F-09 — Media: labels inexistentes referenciados por plantillas y Dependabot

- **Evidencia**: `gh label list --repo enerBydev/nixos-dendritic` solo muestra labels por
  defecto (`bug`, `documentation`, `enhancement`, etc.). Faltan `triage`
  (`.github/ISSUE_TEMPLATE/bug_report.yml:4`), `host-change`
  (`.github/ISSUE_TEMPLATE/host_change.yml:4`), `dependencies` y `ci`
  (`.github/dependabot.yml:8-10`), `security` y `release` (definidas en
  `scripts/github/configure-branch-protection.sh:24-32`).
- **Impacto**: las issue forms abren issues sin las labels esperadas y Dependabot no
  etiqueta sus PRs; el triaje y las automatizaciones por label no funcionan.
- **Recomendación**: ejecutar la sección de labels de `configure-branch-protection.sh` o
  crearlas con `gh label create`; verificar con `gh label list`.
- **Classify**: relacionado con F-01 (protección/gobierno no aplicado).

### F-10 — Media: UUID LUKS real en documentación pública pese a la política

- **Evidencia**:
  - `README.md:23`: `boot.resumeDevice = "/dev/mapper/luks-24b26d54-32b3-4c03-9cab-6333057d2ba1"`.
  - `docs/public/validation.md:15` y `docs/public/storage-hibernation.md:14,42,45` repiten
    el UUID real.
  - `AGENTS.md:41-44`: “No commitear UUIDs reales ni detalles de hardware local si el
    repo es público”. `docs/public/README.md:37` y `docs/public/storage-hibernation.md:13`
    afirman que las plantillas públicas no llevan UUIDs reales; `modules/_hardware/*`
    sí usan placeholders, pero la documentación pública expone el identificador real.
  - `gitleaks git`/`gitleaks dir` no detectan UUIDs (no es un secreto detectado por las
    reglas por defecto), por lo que el CI no protege esta política.
- **Impacto**: se publica un identificador de hardware/almacenamiento real de `enerbydev`
  en un repo público, incumpliendo la regla del proyecto y la expectativa de privacidad.
  El dato real ya está en el historial público (commits de docs), no solo en HEAD.
- **Recomendación**: sustituir el UUID por placeholder en README y docs públicas, mantener
  el dato real solo en `docs/internal/infrastructure/hardware/enerbydev-full.nix` (privado);
  valorar si procede reescribir historial público o al menos documentar la exposición;
  añadir una comprobación local/CI específica de UUIDs reales en docs públicas.
- **Classify**: `uuid_real_docs_publica_viola_politica` = 0.95.

### F-11 — Media: `check.sh` no escanea historial git en worktrees y omite YAML de Dependabot

- **Evidencia**:
  - `scripts/ci/check.sh:20-25` usa `if [[ -d .git ]]; then gitleaks git ... else gitleaks dir ...`.
  - En el worktree de auditoría `ls -ld .git` muestra un archivo regular de 49 bytes
    (worktrunk/`git worktree`), por lo que la condición es falsa y se ejecuta `gitleaks dir`
    (solo árbol de trabajo, sin historial). En Actions con checkout normal `.git` es
    directorio y sí se ejecuta `gitleaks git`.
  - `scripts/ci/check.sh:30`: `yamllint -c .yamllint.yml .github/workflows .github/ISSUE_TEMPLATE .sops.yaml`
    no incluye `.github/dependabot.yml`; probado aparte y hoy pasa, pero no está cubierto.
  - No hay validación de `release-please-config.json`/`.release-please-manifest.json` ni
    de los JSON/YAML de configuración de release en `check.sh`.
- **Impacto**: los agentes/desarrolladores que usan worktrees (worktrunk `wt` es parte del
  repo) obtienen una validación local más débil que el CI y pueden no detectar secretos
  en commits; cambios futuros en `dependabot.yml` no se validan en CI.
- **Recomendación**: reemplazar la comprobación por
  `git rev-parse --is-inside-work-tree >/dev/null 2>&1` y usar `gitleaks git` cuando sea
  repo git (con fallback a `dir` solo fuera de git); incluir `.github/dependabot.yml` y
  `.github/CODEOWNERS`/JSON de release en las comprobaciones; añadir test de esta
  condición en CI.
- **Classify**: `check_worktree_gitleaks_gap` = 0.91.

### F-12 — Baja/Media: documentación y evidencia desactualizadas o contradictorias

- **Evidencia**:
  - `README.md:109-120` y `docs/public/ci-cd.md:37-52` siguen describiendo “Publicación
    remota (pendiente de credenciales)” y “no hay gh, token ni llave SSH”, aunque los
    repositorios `enerBydev/nixos-dendritic`, `nixos-dendritic-docs-public` y
    `nixos-dendritic-docs-internal` ya existen y tienen ramas/tag en GitHub.
  - `docs/public/ci-cd.md:21-26` y `README.md:90` listan solo 4 workflows y omiten
    `host-build.yml`.
  - `README.md:101-107` y `docs/public/ci-cd.md:68-76` recomiendan
    `git clone --recurse-submodules` para un repo público cuyo submódulo `docs/internal`
    es privado por SSH; un clon público sin llave SSH fallará en ese submódulo. Conviene
    documentar `git clone` + `git submodule update --init docs/public` como opción por
    defecto.
  - `scripts/github/configure-branch-protection.sh:79` indica “ejecutar la sección de
    submodules de docs/public/README.md”, pero `docs/public/README.md` no tiene tal sección.
  - `docs/internal/workflows/subagents.md:39` habla de 2 llamadas classify (A/B) cuando
    `docs/internal/decisions/classify/` contiene A, B y C.
  - `docs/public/validation.md:15` y evidencia interna (`docs/internal/validation/README.md`
    y logs) no corresponden a HEAD: `fresh-clone.txt:1` cita `bd7352f` (9 commits), HEAD
    es `f7b79ac` (10 commits).
  - `scripts/ci/check-branch-policy.sh:15` permite `experiment/*` y `dependabot/*` hacia
    `dev`, pero `AGENTS.md:26-28` y `CONTRIBUTING.md:8` no los mencionan (sí
    `docs/public/ci-cd.md:6` menciona `experiment/*`); `ci-policy-tests.txt` no cubre esos
    casos. El mensaje de error de línea 33 omite varios tipos permitidos.
  - `.github/ISSUE_TEMPLATE/host_change.yml:35-38` deja `required: false` los checks de
    puertos y secretos, pese a que la seguridad es un criterio del proyecto.
- **Impacto**: documentación engañosa para colaboradores, evidencia de validación no
  reproducible en el commit actual, y controles de plantilla más débiles de lo que sugiere
  el flujo.
- **Recomendación**: actualizar README/docs públicas al estado real de GitHub y workflows;
  corregir instrucciones de submódulos; actualizar mensaje del script; regenerar evidencia
  de validación sobre `f7b79ac` o HEAD tras corregir; alinear AGENTS/CONTRIBUTING/tests con
  los patrones permitidos; hacer obligatorios los checks de puertos/secretos en
  `host_change.yml`.
- **Classify**: cubierto por `madurez_cicd` (1.03/4).

### F-13 — Baja: repositorios de documentación sin protección ni CI propio

- **Evidencia**:
  - `gh api repos/enerBydev/nixos-dendritic-docs-public/branches` → `main protected:false`;
    protection API 404; rulesets `[]`.
  - `gh api repos/enerBydev/nixos-dendritic-docs-internal/branches/main/protection` y
    `.../rulesets` → HTTP 403 “Upgrade to GitHub Pro or make this repository public”;
    `main protected:false`.
  - Ambos submódulos solo tienen `.github/CODEOWNERS`; no hay workflows de validación en
    sus repos (revisado con `find`/`git ls-files` locales y árbol de GitHub).
- **Impacto**: la documentación pública/interna puede modificarse/forzarse sin revisión
  ni validación, y el puntero del submódulo en el repo principal es el único control; la
  política `docs/public/ci-cd.md:17` pide protección en ambos repos.
- **Recomendación**: proteger `docs-public` (rama `main`) con rulesets/PR; para
  `docs-internal`, al ser privado en plan gratuito, documentar la limitación y aplicar
  controles alternativos (revisión local, branch protection si se cambia de plan o se
  hace público sin datos sensibles); añadir CI mínimo de markdown/yaml si aplica.
- **Classify**: no pregunta específica; relacionado con F-01.

### Positivos / controles correctos

- Acciones de terceros fijadas por SHA completo y **verificadas** contra tags upstream:
  `actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1` = v7.0.1;
  `DeterminateSystems/nix-installer-action@3138316df39ed29be04236d7ffc686fa525866aa` = v23;
  `googleapis/release-please-action@551209b7dd10cb61b2fbcdce28aa097d1e689759` = v5.0.3.
- `ci.yml`, `pr-policy.yml` y `host-build.yml` usan `permissions: contents: read` (y
  `pull-requests: read` en `pr-policy`), `persist-credentials: false` en checkouts;
  `release-please`/`sync` limitan write a `contents`/`pull-requests`.
- Concurrencia de `ci.yml` corregida: agrupa por evento + número de PR (o ref), no por SHA.
- `pr-policy.yml` pasa título por `env` (sin interpolación directa en shell), y los scripts
  de política tienen pruebas 10/10 coherentes con el comportamiento observado.
- `actionlint`, `yamllint`, `shellcheck`, `gitleaks git` (10 commits), `gitleaks dir` y
  `nix flake check --no-build` pasan en HEAD (`f7b79ac`).
- `.gitmodules` con submódulos en `main` y punteros sincronizados con los remotos;
  `docs/public` público y `docs/internal` privado; CODEOWNERS en ambos.
- `secret_scanning` y `secret_scanning_push_protection` están habilitados en el repo
  principal; no se encontraron secretos con gitleaks.
- Plantillas de issue/PR completas y en español, con `blank_issues_enabled: false` y
  enlace a Security Advisories.

## Recomendaciones priorizadas

### P0 — Antes de considerar operativo el flujo

1. Aplicar protección/rulesets a `main` y `dev` (checks `nix-validate` y `pr-policy`,
   PR obligatorio, sin force-push/borrado, `enforce_admins`), crear labels y alinear los
   ajustes de repo (`allow_rebase_merge=false`, `allow_update_branch=true`, wiki/projects
   según diseño). Verificar por API.
2. Configurar `RELEASE_PLEASE_TOKEN` (PAT o GitHub App token) y hacer que
   `release-please.yml`/`sync-main-to-dev.yml` fallen rápido si falta; no depender de
   `GITHUB_TOKEN` para disparar workflows.
3. Corregir el versionado: añadir `version.txt` (o estrategia adecuada), resolver la
   incoherencia `v0.1.0`/GitHub Release/`[Unreleased]` y probar release-please de extremo
   a extremo.
4. Ejecutar CI real en GitHub (`workflow_dispatch`/PR de prueba), comprobar `nix-validate`,
   `pr-policy`, `host-build` y `sync-main-to-dev`; actualizar evidencia de validación a HEAD.

### P1 — Endurecimiento y coherencia

5. Corregir el manejo de conflictos de `sync-main-to-dev.yml` y añadir back-merge de
   hotfix (o documentar su ausencia); limpiar ramas `sync/*` tras merge.
6. Migrar a rulesets para forzar `merge` en `main` y `squash` en `dev`; corregir
   `docs/public/ci-cd.md:16`.
7. Habilitar Dependabot alerts/security updates, ampliar a `gitsubmodule` y añadir
   actualización de `flake.lock`; restringir `allowed_actions` y activar
   `sha_pinning_required`; valorar `secret_scanning_non_provider_patterns`/validity checks.
8. Redactar el UUID LUKS real en README/docs públicas y revisar el historial público si
   se considera necesario; añadir check específico de UUIDs/datos de hardware.
9. Corregir `check.sh` para detectar worktrees con `git rev-parse` y usar `gitleaks git`;
   incluir `.github/dependabot.yml` y validación de configuración de release en CI.

### P2 — Calidad documental y de plantillas

10. Actualizar README/docs públicas (publicación ya hecha, `host-build.yml`, instrucciones
    de submódulos, enlace roto del script), `AGENTS.md`/`CONTRIBUTING.md`/tests de branch
    policy, `host_change.yml` (checks obligatorios) y `subagents.md` (3 llamadas classify).
11. Proteger repositorios de documentación o documentar la limitación de `docs-internal`
    privado en plan gratuito; añadir validación mínima si se dota de CI.

## Conclusión

La configuración **local** de CI/CD es sólida y reproducible (linters, gitleaks, flake
check y política de ramas pasan en el worktree), y las prácticas de seguridad de los
workflows (SHA pinning verificado, permisos mínimos, checkouts sin credenciales
persistentes) son correctas. El problema principal es de **aplicación y gobierno en
GitHub y de versionado**: las protecciones documentadas no existen en el remoto, Actions
nunca se ha ejecutado, falta el token que hace funcionar release-please/back-merge,
`release-type: simple` carece de `version.txt`, el tag `v0.1.0` no tiene release y el
back-merge ante conflictos está roto. Con las acciones P0/P1 este repositorio puede pasar
de una madurez CI/CD baja (1.03/4 según `classify`) a un flujo operativo y verificable;
hasta entonces no debe considerarse que el contrato de ramas y releases descrito en la
documentación esté garantizado por GitHub.

## Anexo — Resultado `classify` (12 preguntas)

Entrada: `audits/classify/ds-tr-3-devops-input.json`  
Salida: `audits/classify/ds-tr-3-devops-output.json`  
Invocación: `classify audits/classify/ds-tr-3-devops-input.json audits/classify/ds-tr-3-devops-output.json`  
Modelo: `tokenrouter/deepseek/deepseek-v4.1-flash-1214-free` (OpenCode 2.6.7 aislado, `tools.classify`).

| Pregunta | Tipo | Resultado |
|---|---|---|
| `proteccion_ramas_ausente_bloqueante` | predicate | `true` (0.81) |
| `ci_remoto_sin_ejecuciones_riesgo` | predicate | `true` (0.89) |
| `pat_obligatorio_fallar_rapido` | predicate | `true` (0.86) |
| `autenticacion_release_please` | choice | `pat_release_please` (0.74; conf. 0.65; `github_app_token` 0.23) |
| `simple_sin_version_txt_defecto` | predicate | `true` (0.90) |
| `tag_sin_release_inconsistente` | predicate | `true` (0.88) |
| `backmerge_conflicto_roto` | predicate | `true` (0.94) |
| `rulesets_metodo_merge_recomendado` | predicate | `true` (0.93) |
| `estrategia_actualizacion_dependencias` | choice | `actions_y_gitsubmodule_mas_flake` (0.99; conf. 0.99) |
| `uuid_real_docs_publica_viola_politica` | predicate | `true` (0.95) |
| `check_worktree_gitleaks_gap` | predicate | `true` (0.91) |
| `madurez_cicd` | score | 1.03/4 (`Baja`, 0.93; conf. 0.94) |
