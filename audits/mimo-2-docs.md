# Auditoría de documentación, CI/CD, GitHub y coherencia — `mimo-2-docs`

## Metadatos

| Campo | Valor |
|---|---|
| Slug | `mimo-2-docs` |
| Modelo | `opencode/mimo-v2.6-flash-free` (subagente auditor) |
| Repo | `/etc/nixos` → GitHub `enerBydev/nixos-dendritic` (público) |
| Rama | `docs/audit-mimo-2-docs` |
| Commit base | `dev@f7b79ac` (`f7b79aca2b0f0b433121d8dc69131948325ef800`, 10 commits, HEAD == `main` == `dev` == `qa/staging`) |
| Fecha | 2026-12-30 (UTC) |
| Alcance | Sólo lectura sobre repo, submódulos y GitHub; escritura limitada a `audits/mimo-2-docs.md` y `audits/classify/mimo-2-docs-*.json` |
| `classify` | 8 preguntas ejecutadas con `tools.classify` real (OpenCode 2.6.7) → `audits/classify/mimo-2-docs-{input,output}.json` |

---

## Resumen ejecutivo

La documentación del repo es **amplia, en español, internamente coherente y muy fiel al código**: 20 versiones de paquetes verificadas con `nix eval` coinciden al 100 % con `docs/public/tools.md`, las listas de aspectos por host coinciden 5/5 con `modules/hosts/*.nix`, los puertos/retenciones de `enerbyserver` coinciden con `server-*.nix`, los submódulos están sincronizados con sus remotos, y `./scripts/ci/check.sh` **pasó completo en esta sesión** (formato, flake check, eval de 5 hosts, gitleaks, actionlint, yamllint, shellcheck).

El problema no es el código ni la mayoría de la doc: es que **la parte de GitHub descrita como operativa no existe en la práctica**:

1. **Ninguna rama está protegida** (ni `main`, `dev`, `qa/staging`, ni rulesets) pese a que README/CONTRIBUTING/ci-cd.md lo afirman como hecho (H-01).
2. **El CI de GitHub nunca se ha ejecutado** (0 runs, 0 PRs, 0 issues; las tres ramas apuntan al mismo commit), así que los checks `nix-validate`/`pr-policy`, release-please y el back-merge están sin probar en producción (H-02).
3. El **tag `v0.1.0` fue creado manualmente** sin Release ni ejecución de release-please, dejando el CHANGELOG desalineado ([Unreleased] con feats ya etiquetados) (H-03).
4. La **configuración real del repo y sus labels difieren de `configure-branch-protection.sh`**, probando que el script nunca se ejecutó (H-04), y las secciones de "publicación pendiente" están obsoletas (H-05).

`classify` (8 preguntas) respalda las prioridades: protección de ramas → **alta inmediata 0.78** (conf. 0.71); declarar pendiente en la doc → **0.93**; estrategia de release → **publicar release y reubicar [Unreleased] 0.79**; acción CI → **revisar Settings→Actions 0.88** (conf. 0.84, sugiere que Actions estaba desactivado al pushear); retirar UUID LUKS público → **0.87**; calidad de documentación → **1.38/4 (deficiente 0.67)**; coherencia docs-vs-código → **1.21/4 (baja 0.76)**. *Nota: los scores de `classify` son más duros que la evidencia de esta auditoría (ver Matriz docs-vs-código); se reportan tal cual.*

---

## Metodología

- **Skill Nix**: leída `.opencode/skills/nix-super-skill/SKILL.md` y `.opencode/skill/nix-super-skill/USAGE.md` (v0.8.1, MIT — verificado en `skill.yaml`). Las herramientas MCP `nix.*` **no están expuestas en esta sesión**, por lo que se usó la CLI de Nix para la operación concreta (fallback documentado por la propia skill): `nix eval`, `nix flake metadata`, `nix develop --command ./scripts/ci/check.sh`. No se ejecutaron builds de toplevel, `nixos-rebuild`, `nix flake update/lock`.
- **Barrido de archivos**: `git ls-files` (102 entradas, incluye ocultos `.github`, `.editorconfig`, `.sops.yaml`, `.yamllint.yml` y los dos submódulos inicializados); lectura completa de `README.md`, `AGENTS.md`, `CONTRIBUTING.md`, `SECURITY.md`, `CHANGELOG.md`, `LICENSE`, `docs/public/*.md` (8), `docs/internal/**/*.md` (11 + evidencia y `decisions/classify/`), `.github/**` (5 workflows, 3 issue forms + config, PR template, CODEOWNERS, dependabot), `scripts/**` (5), `release-please-config.json`, `.release-please-manifest.json`, `.gitignore`, `.gitmodules`.
- **GitHub (sólo lectura, `gh api`/`gh` CLI)**: repo, ramas, protección, rulesets, settings de merge/wiki/projects, Actions (permisos, workflows, runs), releases/tags, PRs, issues, labels, alertas de seguridad, repos de submódulos (HEADs y protección).
- **Contraste docs-vs-código**: `grep`/`sed` sobre `modules/**` (hosts, aspects clave, devshell, formatter), `flake.lock` (revs), y una ejecución de `nix eval --impure` contra el nixpkgs lockeado para 20 versiones de paquetes.
- **Enlaces**: verificación con `curl -s -o /dev/null -w '%{http_code}'` (follow) y `gh api`; DNS con `getent`.
- **Validación reproducible**: `nix develop --command ./scripts/ci/check.sh` en el worktree → `VALIDACIÓN LOCAL COMPLETA: OK`, `EXIT=0`.
- **`classify`**: input propio en `audits/classify/mimo-2-docs-input.json` (formato de `docs/internal/decisions/classify/`, tipos `choice`/`predicate`/`score`), ejecutado con el helper `classify` real; output en `audits/classify/mimo-2-docs-output.json`.
- **Limitaciones**: sin `nix.*` MCP (CLI documentada); `git ls-remote` al submódulo privado falla sin llave SSH en la sesión → HEAD verificado vía `gh api`; API de eventos del repo devolvió `[]`; no se modificó nada en GitHub ni se tocó código/docs/submódulos; la salida de `classify` muestra artefacto UTF-8 en etiquetas (`InÃºtil`), ajeno al repo.

---

## Matriz de cobertura

| Área | Archivos/objetos | Estado |
|---|---|---|
| Doc raíz | `README.md`, `AGENTS.md`, `CONTRIBUTING.md`, `SECURITY.md`, `CHANGELOG.md`, `LICENSE` | ✅ leídos y contrastados |
| Docs públicos | `docs/public/{README,architecture,ci-cd,hosts,operations,secrets,storage-hibernation,tools,validation}.md` + `CODEOWNERS` | ✅ leídos y contrastados |
| Docs internos | `docs/internal/{README,validation/README,workflows/subagents,research/*,runbooks/*}.md`, `decisions/classify/*`, `validation/*.log`, `infrastructure/hardware/` | ✅ leídos (01-enerbypc.md y dry-run.log muestreados por tamaño) |
| CI/CD GitHub | `.github/workflows/{ci,host-build,pr-policy,release-please,sync-main-to-dev}.yml`, `dependabot.yml` | ✅ leídos, lint implicito (actionlint OK en check.sh) |
| Plantillas | `.github/ISSUE_TEMPLATE/{bug_report,feature_request,host_change,config}.yml`, `PULL_REQUEST_TEMPLATE.md`, `CODEOWNERS` | ✅ |
| Scripts | `scripts/ci/{check,check-branch-policy,check-conventional-title}.sh`, `scripts/github/configure-branch-protection.sh`, `scripts/use-local-hardware.sh` | ✅ leídos + shellcheck OK |
| Versionado | `release-please-config.json`, `.release-please-manifest.json`, tag `v0.1.0`, CHANGELOG | ✅ |
| Git | `.gitignore`, `.gitmodules`, gitlinks de submódulos, remotos, modos de archivo (100755 ✓) | ✅ |
| Estado GitHub | settings, ramas, protección, rulesets, Actions, releases, labels, PRs/issues, alertas, 3 repos | ✅ |
| Código contrastado | `modules/hosts/*.nix`, aspects (monitoring/nas/cache/ci/secrets/geforcenow/dokploy/steam), `options.nix`, `devshell.nix`, `formatter.nix`, `flake.nix`/`flake.lock` | ✅ (aspects no listados: sólo contrastes con docs) |

---

## Hallazgos

### H-01 — 🔴 Alta: ninguna rama protegida, pero la documentación lo afirma como hecho

- **Evidencia**:
  - `gh api repos/enerBydev/nixos-dendritic/branches/main/protection` → `404 {"message":"Branch not protected"}`; idem `dev` y `qa%2Fstaging`; `gh api .../rulesets` → `[]`.
  - `README.md:89` — "`main` y `dev` protegidas: PR, checks `nix-validate`/`pr-policy`, conversaciones resueltas, sin force-push/borrado, sin rebase merge".
  - `CONTRIBUTING.md:13` — "`main` y `dev` son permanentes y protegidas…".
  - `docs/public/ci-cd.md:12,16` — "`main`: estable, protegida…", "`main` y `dev`: sin force-push… enforce_admins".
  - Contradicción interna: `README.md:109-120` y `docs/public/ci-cd.md:37-53` presentan la protección como **pendiente** de ejecutar con `configure-branch-protection.sh`.
- **Impacto**: el flujo documentado (PR obligatorio, checks, conversaciones resueltas, sin force-push/borrado) **no se aplica**; cualquier push directo a `main`/`dev` es válido, la topología puede saltarse sin evidencia y los PR de esta oleada de auditorías no exigirían `nix-validate`/`pr-policy`.
- **Recomendación**: ejecutar `./scripts/github/configure-branch-protection.sh enerBydev/nixos-dendritic` (requiere `gh` admin, ya autenticado en la sesión) **antes de abrir PRs**; hasta verificar con `gh api .../protection`, reescribir README:89, CONTRIBUTING:13 y ci-cd.md:12,16 como "configurada por script, **pendiente de verificación**" o mover el estado real a la sección de publicación.
- **`classify`**: `prioridad_proteccion_ramas` = **alta_inmediata 0.78** (conf. 0.71); `docs_deben_declarar_pendiente` = **0.93**; `proteccion_antes_de_merges` = **0.79**.

### H-02 — 🔴 Alta: el CI/CD de GitHub nunca se ha ejecutado

- **Evidencia**:
  - `gh api repos/.../actions/runs` → `total_count: 0` (5 workflows `state: active`); `gh run list` vacío; `gh pr list --state all` vacío; `gh issue list --state all` vacío.
  - `git ls-remote origin refs/heads/{main,dev,qa/staging}` → los tres en `f7b79ac` (flujo `feature→dev→qa/staging→main` jamás ejercitado).
  - `gh api repos/.../actions/permissions` → `{"enabled":true}` (Actions está habilitado **ahora**; 0 runs sugiere que estaba desactivado o el push no disparó triggers).
- **Impacto**: `nix-validate`, `pr-policy`, release-please y `sync-main-to-dev` están **sin ejecutar nunca en producción**; toda la garantía "validación = CI" (`README.md:90`, `ci-cd.md` §Workflows) existe sólo local; bugs de trigger (p. ej. `RELEASE_PLEASE_TOKEN` ausente → PR de release sin checks) siguen sin validar; no hay evidencia de que el runner público pase (`nix develop` + gitleaks + actionlint en ubuntu).
- **Recomendación**: revisar primero **Settings → Actions** (permisos/restricciones — coincide con `classify` 0.88) y lanzar `ci.yml` con `workflow_dispatch` ya declarado; confirmar `nix-validate` verde antes del primer PR; documentar el resultado en `docs/public/validation.md` separando "CI local" vs "CI GitHub".
- **`classify`**: `accion_para_ci_sin_ejecutar` = **revisar_settings_acciones 0.88** (conf. 0.84).

### H-03 — 🟠 Media: tag `v0.1.0` manual y CHANGELOG desalineado (release-please nunca corrió)

- **Evidencia**:
  - `git cat-file -t v0.1.0` → `commit` (tag **ligero**) apuntando a `f7b79ac` (HEAD de `main`), es decir, **incluye** los feats de `025f422` (GeForceNOW, worktrunk, Btrfs).
  - `gh api repos/.../releases` → `[]` y `gh api .../releases/tags/v0.1.0` → `404`; la URL `https://github.com/enerBydev/nixos-dendritic/releases/tag/v0.1.0` responde 200 pero renderiza la vista del tag (sin notas ni assets).
  - `CHANGELOG.md:5-13` tiene esos feats en `[Unreleased]`, mientras `[0.1.0] - 2026-12-30` (`CHANGELOG.md:15-27`) no los lista; `CHANGELOG.md:29` enlaza `releases/tag/v0.1.0`.
  - `.release-please-manifest.json` = `{"." : "0.1.0"}` ya coincide con el tag → release-please, en su primera ejecución real, verá commits **desde** `v0.1.0` y nunca emitirá los feats de `[Unreleased]`.
- **Impacto**: historia de versiones incoherente (tag ≠ notas de release ≠ CHANGELOG); la sección `[Unreleased]` queda huérfana; release-please arranca sin validar su flujo (0 runs, H-02) y con un tag previo no suyo.
- **Recomendación**: opción elegida por `classify` → **publicar el Release v0.1.0 con notas y reubicar los feats de `[Unreleased]` a `[0.1.0]`** (o, alternativa 0.21, eliminar el tag manual y dejar que release-please lo regenere); no dejar ambos estados mezclados.
- **`classify`**: `estrategia_release_v010` = **publicar_release_y_reubicar 0.79** (conf. 0.72).

### H-04 — 🟠 Media: settings del repo y labels ≠ `configure-branch-protection.sh` (el script nunca corrió)

- **Evidencia**:
  - `gh api repos/...` → `allow_rebase_merge:true` (script pone `false`), `allow_update_branch:false` (script `true`), `has_wiki:true` (script `false`), `has_projects:true` (script `false`) — `scripts/github/configure-branch-protection.sh:46-56`.
  - `gh api repos/.../labels` → sólo labels por defecto: faltan `triage`, `host-change`, `dependencies`, `ci`, `security`, `release` (las crea el script, líneas 23-31).
  - Referencias rotas: `.github/ISSUE_TEMPLATE/bug_report.yml:4` → `["bug","triage"]`; `host_change.yml:4` → `["host-change"]`; `.github/dependabot.yml` → labels `dependencies`, `ci`.
  - `README.md:92` afirma "labels vía `scripts/github/configure-branch-protection.sh`" como parte del estado del repo.
- **Impacto**: issues/PRs/dependabot llegarán sin las labels diseñadas; el script documentado como mecanismo único de configuración diverge del estado real → futuras ejecuciones cambiarán settings de golpe sin preaviso; refuerza H-01.
- **Recomendación**: ejecutar el script (junto con H-01) y verificar con `gh api`; o, si se decide no ejecutarlo aún, marcarlo como pendiente en README:92 igual que en H-01.

### H-05 — 🟠 Media: secciones de "publicación pendiente" desactualizadas

- **Evidencia**:
  - `README.md:109-111` — "Publicación remota (pendiente de credenciales)… No hay `gh`, token ni llave SSH cargada…"; `docs/public/ci-cd.md:37-53` ídem.
  - Realidad: `git remote -v` → `origin https://github.com/enerBydev/nixos-dendritic.git` autenticado (`gh api` funciona); `pushed_at: 2026-12-30T22:12:16Z`; los 3 repos existen (`docs-public` pública, `docs-internal` privada) y sus HEADs coinciden con los gitlinks; tag y 8 ramas publicadas.
  - `docs/internal/runbooks/pending-and-risks.md:24` — "No hay remoto `origin` de GitHub ni autenticación `gh`"; `pending-and-risks.md` §"Pendientes de publicación" ídem (obsoleto).
- **Impacto**: un lector/agente puede reintentar crear repos o re-ejecutar pasos ya hechos; la doc deja de describir el estado real (que sí tiene pendientes distintos: H-01, H-04, H-06).
- **Recomendación**: reescribir la sección como "estado de publicación": repos/ramas/tag publicados ✓, pendiente protección+labels+Actions+secret scanning+`RELEASE_PLEASE_TOKEN`; actualizar el runbook interno.

### H-06 — 🟠 Media: alertas de seguridad desactivadas y claim "gitleaks en CI" sin sustento

- **Evidencia**:
  - `gh api repos/.../vulnerability-alerts` → `404 "Vulnerability alerts are disabled"`; `secret-scanning-alerts` → `404`.
  - `docs/public/secrets.md:2` — "gitleaks corre en `./scripts/ci/check.sh` **y en CI**" (el CI de GitHub nunca corrió: H-02).
  - Parcialmente reconocido en `docs/internal/runbooks/pending-and-risks.md` §Pendientes ("Activar Secret scanning/push protection"), pero ni `SECURITY.md` ni `docs/public/secrets.md` reflejan que hoy sólo existe la barrera local.
- **Impacto**: el repo público depende sólo de gitleaks local (que pasó: `no leaks found` en esta sesión); sin alertas de vulnerabilidades ni secret scanning de GitHub, una fuga futura no sería detectada automáticamente; la doc sugiere una doble barrera inexistente.
- **Recomendación**: activar Dependabot alerts/vulnerability alerts y secret scanning (públicos en plan free) y añadir el estado real a `SECURITY.md` §Manejo de secretos; mientras tanto, precisar "gitleaks local (CI local); el CI de GitHub aún no ha ejecutado".

### H-07 — 🟠 Media: submódulos sin protección de rama (y una imposibilidad no documentada)

- **Evidencia**: `gh api repos/enerBydev/nixos-dendritic-docs-public/branches/main/protection` → `404`; para `docs-internal` → `403 "Upgrade to GitHub Pro or make this repository public to enable this feature."`. `docs/public/ci-cd.md:17` exige que "cada repo de documentación… **debe tener** su propio CODEOWNERS y protección de rama". CODEOWNERS sí existen en ambos (`docs/public/.github/CODEOWNERS`, `docs/internal/.github/CODEOWNERS` = `* @enerBydev`).
- **Impacto**: el contenido de las guías (incluida `ci-cd.md`, que vive fuera del repo principal) puede alterarse sin reglas; y el requisito documentado es **inalcanzable** para `docs-internal` en plan free (repo privado sin protección de ramas), algo que la doc no advierte.
- **Recomendación**: proteger `main` de `docs-public` y matizar en `ci-cd.md:17` la limitación del plan free para el submódulo privado (alternativas: reglas por contrato/revisiones manuales).

### H-08 — 🟠 Media: UUID real de LUKS publicado, contradiciendo la política de `SECURITY.md`

- **Evidencia**: `/dev/mapper/luks-24b26d54-32b3-4c03-9cab-6333057d2ba1` aparece en `README.md:23`, `docs/public/storage-hibernation.md:14,42,45`, `docs/public/validation.md:15` (repo público, y también en el submódulo interno `pending-and-risks.md:7`, donde sí está permitido). `SECURITY.md:17` — "`hardware-configuration` real y **UUIDs se mantienen fuera del repo público**"; `docs/public/README.md` y `operations.md` repiten "plantillas… sin UUIDs reales" (cierto para `modules/_hardware/`, falso para la doc).
- **Impacto**: incumple la política declarada y expone identificador de disco/LUKS local (bajo riesgo práctico: es una VM, sin credencial asociada, pero es información hardware que la propia doc interna clasifica como no publicable).
- **Recomendación**: sustituir en README/docs públicos por el placeholder `/dev/mapper/luks-<swap>` dejando el valor real sólo en `docs/internal` (que ya lo tiene); `classify` respalda el retiro.

### H-09 — 🟡 Baja: imprecisiones en el inventario de plantillas y workflows

- **Evidencia**: `README.md:92` — plantillas "(bug, feature, host-change, **seguridad**)" pero no hay issue form de seguridad: sólo 3 forms + contact link en `.github/ISSUE_TEMPLATE/config.yml:6-11`. `README.md:90` enumera 4 workflows y **omite `host-build.yml`**; la tabla de `docs/public/ci-cd.md:20-26` también lo omite (sí registrado en `docs/internal/workflows/subagents.md`).
- **Impacto**: un contribuyente no descubre el build manual de hosts ni el canal correcto de seguridad en el README (SECURITY.md sí lo cubre).
- **Recomendación**: corregir "seguridad" → "contact link de seguridad (Security Advisory)" y añadir `host-build.yml` a ambas listas.

### H-10 — 🟡 Baja: listas de ramas de README/CONTRIBUTING ≠ política real del script

- **Evidencia**: `scripts/ci/check-branch-policy.sh:13` permite hacia `dev`: `feature|fix|docs|style|refactor|perf|test|build|ci|chore|experiment|dependabot/…` **y** `sync/main-to-dev-…`; `README.md:84` y `CONTRIBUTING.md:7` sólo citan `feature/fix/docs/ci/test/chore`; `ci-cd.md:5` añade `experiment/*` pero no `style/refactor/perf/build/dependabot/sync`.
- **Impacto**: PRs legítimos (p. ej. `dependabot/*` que el propio `dependabot.yml` generará hacia `dev`) parecen fuera de política según el README; confusión en revisiones.
- **Recomendación**: unificar las tres listas con el patrón exacto del script (o filtrar el README a "los más comunes" marcando el patrón canónico en CONTRIBUTING).

### H-11 — 🟡 Baja: evidencia de validación inconsistente entre docs pública e interna

- **Evidencia**: mismos hosts con distintos store paths sin sello de corrida: `enerbywork` → `awgsbq549…` (`docs/public/validation.md:16`) vs `mff0g39m…` (`docs/internal/validation/README.md:10`); `enerbyserver` → `9pz6va20…` vs `ip5im09c…`; `enerbyservice` → `y7jp4l41…` vs `kvr3620h…`; dry-run de `enerbypc` → "2.7 GiB/10.9 GiB" (pública) vs "4.3 GiB/16.9 GiB" (interna); gitleaks "9 commits scanned" (`local-check.log`) frente a 10 commits actuales.
- **Impacto**: el lector no puede saber qué corrida corresponde a qué commit; la evidencia se lee como contradictoria (aunque son corridas distintas y todas válidas — `check.sh` volvió a pasar en esta sesión con eval idéntico al de `fresh-clone-features.txt`).
- **Recomendación**: añadir a ambas tablas commit (`git rev-parse HEAD`) y fecha por corrida; regenerar la evidencia tras cada release.

### H-12 — 🟡 Baja: claves de secretos documentadas con nombres distintos y una clave extra

- **Evidencia**: `secrets/server/example.yaml` contiene 5 claves (`example` en línea 1, `grafana-admin`, `forgejo-runner-token`, `harmonia-cache-key`, `grafana-secret-key`), mientras `docs/public/secrets.md` §"Secretos configurados actualmente" lista sólo 4 (omite `example`); `README.md:136` habla de "`admin_password`, `secret_key`" (nombres de opción de Grafana) en vez de las claves sops reales; `modules/aspects/server-secrets.nix:14-40` usa `grafana-admin`/`grafana-secret-key`.
- **Impacto**: confusión menor al declarar/rotar secretos; la clave `example` parece residual de una plantilla.
- **Recomendación**: documentar o eliminar la clave `example` y homogeneizar nombres en README con `secrets.md`/código.

### H-13 — 🟡 Baja: `yamllint` no cubre `.github/dependabot.yml`

- **Evidencia**: `scripts/ci/check.sh:47` linttea `.github/workflows .github/ISSUE_TEMPLATE .sops.yaml`; `.github/dependabot.yml` y `.yamllint.yml` quedan fuera (actionlint sólo mira workflows).
- **Impacto**: un error de sintaxis en dependabot no se detecta antes de que GitHub lo rechace en silencio.
- **Recomendación**: añadir `.github/dependabot.yml` a la lista de yamllint.

### H-14 — 🟡 Baja: artefactos obsoletos y ramas de auditoría huérfanas

- **Evidencia**: `docs/internal/research/audit-cicd.md` describe "4 workflows" y la concurrencia antigua de `ci.yml` (ya corregida a número de PR), sin marca de informe histórico; `git ls-remote --heads` muestra 5 ramas `docs/audit-*` (crux-oc-3-security, ds-oc-1-runtime, ds-tr-1/2/3-devops) sin PR ni merges (0 PRs en el repo), a las que se sumará esta.
- **Impacto**: lectores pueden tomar hallazgos ya corregidos como vigentes; acumulación de ramas sin proceso de cierre (el flujo documentado exige PR→dev).
- **Recomendación**: fechar/marcar como histórico el `audit-cicd.md` y definir el cierre de ramas de auditoría (PR o borrado tras reportar).

---

## Matriz docs-vs-código

### Verificaciones positivas (afirmación → resultado)

| Afirmación (doc) | Verificación | Resultado |
|---|---|---|
| `tools.md`: 20 versiones (starship 1.28.1 … worktrunk 0.83.0, gh 2.108.0, claude-code 2.1.331, sublime4 4215, obsidian 1.15.1, python 3.14, jdk 21, nodejs_24, dotnet 10) | `nix eval --impure` contra nixpkgs lockeado | ✅ **20/20 exactas** |
| `hosts.md` aspectos por host (5 filas + HM) | `modules/hosts/*.nix` | ✅ 5/5 + HM 3/3 |
| Puertos `enerbyserver` (TCP 22,3000,3001,5000,9090,139,445,111,2049,20048,32765,32769; UDP 137,138,111,2049,20048,32765,32769) | `server-{monitoring,nas,cache,ci}.nix` + `hosts/enerbyserver.nix` | ✅ idénticos |
| Prometheus 15d, node_exporter 127.0.0.1:9100, Grafana :3001 plugins prometheus+loki, Loki :3100/168h, Harmonia :5000, GC semanal >30d `ensureFree 10G` | `server-monitoring.nix`, `server-cache.nix` | ✅ |
| Modelo sops (3 claves públicas, `keyFile`, `generateKey=false`, `validateSopsFiles`, rutas `/run/secrets/server/*`, `$__file{}`) | `.sops.yaml`, `secrets-sops.nix`, `server-secrets.nix`, `server-monitoring.nix:53-54` | ✅ (claves públicas = doc) |
| GeForceNOW: remotos flathub+GeForceNOW, `com.nvidia.geforcenow`, update semanal, lock `0265678` | `gaming-geforcenow.nix`, `flake.lock` | ✅; URLs NVIDIA/Flathub → 200 |
| Dokploy v0.31.13 + `sha256-LhVwn32AmOdfMqUp+…` | `edge-dokploy.nix:7`; `install.sh` URL → 200 | ✅ |
| nixpkgs `c0e0185…`, Nix 2.35.6, "59 archivos procesados" | `flake.lock`; `nix --version`; `git ls-files '*.nix' \| grep -v _hardware \| wc -l` = 59 | ✅ |
| `gh` con credential helper (`github.com`/`gist.github.com`) | home-manager `modules/programs/gh.nix` (`gitCredentialHelper.enable` default **true**, hosts por defecto iguales) | ✅ |
| worktrunk + `claudeCodeIntegration` + skill `wt-switch-create` | HM `modules/programs/worktrunk.nix` + `dev-cli.nix` | ✅ |
| `age-keygen -pq=false` (secrets.md) | `age-keygen --help` en devShell | ✅ sintaxis válida |
| Clave SSH por defecto en repo (operations.md) | `modules/options.nix:19` | ✅ idéntica |
| Submódulos sincronizados | gitlinks `e886f9c`/`af4527f` vs `gh api .../commits/main` | ✅ coinciden; repos con visibilidad correcta (público/privado) |
| `check.sh` = validación local = CI | ejecución en esta sesión | ✅ `VALIDACIÓN LOCAL COMPLETA: OK` (exit 0) |
| Política de ramas 10/10 PASS | `ci-policy-tests.txt` + lectura de `check-branch-policy.sh` | ✅ coherente |
| Enlaces: keepachangelog, semver, mightyiam/dendritic, nix-super-skill, advisories, Dokploy, NVIDIA, Flathub | `curl` | ✅ 200 |
| "`wiki.nixos.com` no resuelve en DNS" (README) | `getent hosts` | ✅ no resuelve; `wiki.nixos.org` sí |
| Config local `.git/config` descrita en runbook | `git config --local --list` | ✅ (user.name/email, gpgsign=false, remotos) — salvo el "no hay origin" obsoleto (H-05) |

### Contradicciones (afirmación → realidad)

| Afirmación | Realidad | Hallazgo |
|---|---|---|
| "`main` y `dev` protegidas…" (README:89, CONTRIBUTING:13, ci-cd.md:12,16) | 404 `Branch not protected`, 0 rulesets | H-01 |
| Checks `nix-validate`/`pr-policy` como política vigente | 0 runs de Actions, 0 PRs | H-02 |
| "release-please… crea el PR de release y el tag" (CONTRIBUTING:20) | tag manual ligero, sin Release, 0 runs | H-03 |
| "labels vía configure-branch-protection.sh" (README:92) | labels inexistentes; settings ≠ script | H-04 |
| "Publicación remota (pendiente…)" (README:109, ci-cd.md:37) | todo publicado el 2026-12-30 | H-05 |
| "gitleaks corre … y en CI" (secrets.md:2) | alertas GitHub 404; CI nunca corrió | H-06 |
| "cada repo de documentación… protección de rama" (ci-cd.md:17) | docs-public 404; docs-internal 403 (plan free) | H-07 |
| "UUIDs fuera del repo público" (SECURITY:17) | UUID LUKS real en README/storage-hibernation/validation | H-08 |
| Plantillas "(bug, feature, host-change, seguridad)" (README:92) | 3 forms + contact link; sin form de seguridad | H-09 |
| Ramas citadas en README/CONTRIBUTING | patrón real más amplio (dependabot, sync…) | H-10 |

---

## Recomendaciones (priorizadas)

1. **Proteger ramas ahora** (H-01, H-04): ejecutar `./scripts/github/configure-branch-protection.sh`, verificar con `gh api .../protection` y `gh label list`; hasta entonces, corregir la redacción afirmativa en `README.md:89`, `CONTRIBUTING.md:13`, `docs/public/ci-cd.md:12,16` — `classify`: alta_inmediata 0.78, docs→pendiente 0.93, antes de merges 0.79.
2. **Activar y validar el CI en GitHub** (H-02, H-06): revisar Settings→Actions (0.88), lanzar `ci.yml` vía `workflow_dispatch`, activar vulnerability alerts/secret scanning, y registrar el resultado en `validation.md` separando CI local vs CI GitHub.
3. **Poner el versionado en orden** (H-03): publicar el Release `v0.1.0` con notas y mover `[Unreleased]` → `[0.1.0]` (0.79), dejando que release-please gestione a partir de ahí.
4. **Actualizar los estados de publicación** (H-05): README, `ci-cd.md` y runbook interno → "publicado con pendientes concretos".
5. **Retirar el UUID LUKS de los repos públicos** (H-08): 0.87.
6. **Ajustes menores** (H-09…H-14): inventario de workflows/plantillas, listas de ramas, sello de commit en evidencias, `example:` en secretos, yamllint sobre `dependabot.yml`, marca histórica en `audit-cicd.md` y cierre de ramas `docs/audit-*`.

---

## Conclusión

El trabajo de documentación y configuración es **sólido en contenido y en su vínculo con el código** (coherencia interna alta, versiones/puertos/aspectos/secretos verificados al detalle, CI local reproducible y en verde), pero **descubre un estado de GitHub que todavía no corresponde a lo documentado**: sin protección de ramas, sin una sola ejecución de Actions, sin releases ni labels, con settings por defecto y seguridad desactivada. Es decir, la garantía central de "docs = flujo real" se rompe en la capa remota, que es justo donde la documentación es más afirmativa.

Con `classify` (8 preguntas) se confirmó el orden de ataque: **protección de ramas (alta inmediata) → CI en GitHub (revisar settings) → reordenar versionado (release + `[Unreleased]`) → declarar pendientes reales en la doc → retirar el UUID público**. Ninguna corrección requiere tocar código Nix: son ajustes de documentación y de configuración de GitHub, acordes al alcance de solo-lectura de esta auditoría. No se realizaron cambios en GitHub ni en el repo; sólo se han escrito `audits/mimo-2-docs.md` y `audits/classify/mimo-2-docs-{input,output}.json`.
