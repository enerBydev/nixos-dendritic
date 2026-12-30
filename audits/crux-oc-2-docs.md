# Auditoría de documentación y veracidad de afirmaciones — `crux-oc-2-docs`

- **Modelo auditor:** `opencode/crux-alpha-free` (Crux-Alpha Free)
- **Slug:** `crux-oc-2-docs`
- **Rama de trabajo:** `docs/audit-crux-oc-2-docs`
- **Worktree:** `/home/enerby/audit-worktrees/crux-oc-2-docs` (gestionado con `wt`)
- **Commit base:** `f7b79aca2b0f0b433121d8dc69131948325ef800` (`dev`, `main` y `qa/staging` apuntan hoy a ese mismo commit)
- **Fecha de auditoría:** 2026-12-30 (UTC; hora local CST en la VM)
- **Alcance:** documentación pública, interna, plantillas GitHub, submódulos `docs/public` y `docs/internal`, y contraste de toda afirmación técnica/operativa contra `modules/**`, `scripts/**`, workflows, flake, secretos redactados, estado de GitHub y evidencias.
- **Modo:** solo lectura sobre código, configuración, docs, submódulos y GitHub (`gh api`/`gh` de lectura, `curl`, `git`, `rg`, `nix eval`, `nix flake check --no-build`, `nix fmt -- --ci`). No se modificó ningún archivo versionado ni la configuración de GitHub; el único contenido nuevo es este directorio `audits/`.

---

## 1. Resumen ejecutivo

La documentación del proyecto es **inusualmente densa, trazable y precisa en el detalle técnico**: la tabla de versiones de `docs/public/tools.md` coincide **exactamente** con el nixpkgs lockeado (16/16 versiones), los puertos y servicios documentados coinciden con los aspectos NixOS, el hash del instalador de Dokploy está pineado y verificado, los SHA de las acciones de GitHub coinciden con sus tags, las 27 URLs externas chequeadas responden `200`, el chequeo de formato reproduce `59 archivos, 0 cambios`, `nix flake check --no-build` pasa, la evaluación de los 5 hosts reproduce los `drvPath` de la evidencia y los JSON crudos de `classify` respaldan los scores publicados.

Sin embargo, la auditoría detecta **desfases importantes entre la documentación y el estado real de publicación/operación**, concentrados en la capa de GitHub y en la evidencia:

1. **La protección de ramas y labels de GitHub que la documentación afirma como configuradas no existen** (`main`/`dev` sin protección, labels por defecto, settings por defecto). El script reproducible existe pero **nunca se ejecutó**. Es la desviación de mayor impacto porque la doc presenta un control de integridad/seguridad activo que en realidad no lo está.
2. **La sección “Publicación remota (pendiente de credenciales)” quedó obsoleta:** los tres repositorios ya existen en GitHub (público/público/privado), `origin` está configurado y `gh` autenticado, y las ramas y submódulos están publicados. Sí quedan tareas *posteriores* pendientes (protección, `RELEASE_PLEASE_TOKEN`, Release, primera ejecución de Actions).
3. **Un UUID real de LUKS de la VM (`24b26d54-…`) está publicado en el README y en la documentación pública**, contradiciendo la regla 8 de `AGENTS.md` y `SECURITY.md`. No es una clave criptográfica, pero sí un identificador real de hardware que la propia política ordena mantener fuera del repo público, y ya quedó en el historial remoto.
4. **La evidencia de builds tiene dos conjuntos de hashes no reconciliados:** los hashes publicados en `docs/public/validation.md` son builds reales del estado actual (sus derivadores coinciden con los `drvPath` actuales), pero los logs crudos y el README de validación interno citan hashes distintos de derivaciones previas.
5. **Un comando documentado de `wt` es inválido en la versión fijada** (`wt config shell status` no existe en `wt 0.83.0`), y hay inconsistencias menores: escala de scores rotulada `0–3` cuando es `0–4`, enlace de CHANGELOG a una Release que aún no existe como objeto, clave `example` no documentada, e imprecisión sobre `secrets/service/`.

**Valoración global de documentación (classify):** `calidad_documentacion_global = 2.59/4` (entre “aceptable” y “buena”); **trazabilidad de fuentes = 3.46/4** (“alta”). La base técnica es muy buena; el principal debe es **sincronizar el relato de “publicación/protección/evidencia” con el estado real** y cerrar el desfase de evidencias.

La herramienta `classify` se ejecutó **2 llamadas con 12 preguntas** (6+6), con inputs/outputs reales en `audits/classify/crux-oc-2-docs-call{1,2}-{input,output}.json`.

---

## 2. Metodología

1. **Preparación:** `export PATH=/tmp/opencode/bin:$PATH`, verificación de `wt list` (worktree `+ docs/audit-crux-oc-2-docs`), `git rev-parse HEAD`, `.gitmodules` y `git submodule status`.
2. **Inventario:** `git ls-files` del repo principal (102 archivos) y de ambos submódulos (`docs/public`: 10 archivos —9 markdown + CODEOWNERS—; `docs/internal`: 26 archivos —10 markdown, 8 evidencias crudas de validación, 6 JSON de classify, hardware, CODEOWNERS—), más estado de trabajo.
3. **Lectura total:** docs raíz, los 9 markdown públicos, los 10 markdown internos, las 8 evidencias crudas de validación, los 6 JSON de classify, templates/CODEOWNERS, workflows, scripts, flake/lock, opciones, hosts, hardware y la totalidad de aspectos NixOS/HM (47 archivos en `modules/aspects/`: 36 top-level + 11 HM; se leyeron o contrastaron por grep junto a hosts/hardware/lib).
4. **Contraste dinámico de solo lectura:**
   - `nix eval` sobre `.#nixosConfigurations.<host>.pkgs` para versiones y sobre `.#nixosConfigurations` para los 5 `drvPath`.
   - `nix flake check --no-build` y `nix fmt -- --ci`.
   - `nix-store -q --deriver` y existencia en `/nix/store` para reconciliar hashes de evidencia.
   - `curl` de 27 URLs externas y del instalador de Dokploy (con `nix hash file`).
   - `gh api`/`gh` de lectura: repos, visibilidad, ramas, protección, labels, settings, releases, tags, Actions runs/secrets, CODEOWNERS y protección de docs repos.
   - Ejecución de ayuda/comandos no mutantes de `wt 0.83.0`, `age-keygen 1.4.0`, `sops 3.13.3` (desde el store) para validar sintaxis documentada.
   - Barrido de patrones de secreto sobre archivos trackeados.
5. **Nix Super Skill:** se cargó `.opencode/skills/nix-super-skill/SKILL.md` y `.opencode/skill/nix-super-skill/USAGE.md`. Las herramientas MCP `nix.*` no están expuestas en esta sesión; según el contrato de la skill se usó la **CLI de Nix de solo lectura** y se declara aquí el fallback. No se ejecutaron builds pesados, `nix flake update`, `nixos-rebuild` ni mutaciones.
6. **Classify:** 12 preguntas (choice/predicate/score) con el formato de los ejemplos de `docs/internal/decisions/classify/`; el wrapper invocó la herramienta nativa `tools.classify` (OpenCode 2.6.7 aislado) y se guardó el JSON crudo.

**Limitaciones:** no se descifró `secrets/server/example.yaml` (no se leen claves age privadas ni secretos); la correspondencia de la clave pública de Harmonia con la privada cifrada no se verificó criptográficamente; no se ejecutaron los servicios ni se hizo switch (la auditoría es documental y de configuración); la causa de que GitHub Actions tenga 0 ejecuciones no se puede determinar con API de solo lectura.

---

## 3. Matriz de cobertura explícita

### 3.1 Documentación raíz y de gobierno

| Archivo | Revisado | Contraste principal |
|---|---|---|
| `README.md` | Sí (íntegro, 138 líneas) | Hosts, versiones, UUID, publicación, classify, fuentes, limitaciones |
| `AGENTS.md` | Sí (53 líneas) | Reglas vs `.gitignore`, hardware, ramas, checks, skill |
| `CONTRIBUTING.md` | Sí (55 líneas) | Flujo, checklist, prefijos, reglas Dendritic |
| `SECURITY.md` | Sí (29 líneas) | Exposición de hosts, `.sops.yaml`, UUIDs, advisories |
| `CHANGELOG.md` | Sí (29 líneas) | Entradas 0.1.0/Unreleased y enlace de release |
| `LICENSE` | Sí | MIT, copyright 2026 Rene Mendoza |
| `.github/PULL_REQUEST_TEMPLATE.md` | Sí | Checklist vs scripts/checks reales |
| `.github/ISSUE_TEMPLATE/bug_report.yml` | Sí | Campos, aviso de UUIDs, labels |
| `.github/ISSUE_TEMPLATE/feature_request.yml` | Sí | Labels y criterios Dendritic |
| `.github/ISSUE_TEMPLATE/host_change.yml` | Sí | Opciones de seguridad (algunas `required:false`) |
| `.github/ISSUE_TEMPLATE/config.yml` | Sí | Enlace a advisory y docs-public |
| `.github/CODEOWNERS` | Sí | Comparado con CODEOWNERS remoto y de submódulos |

### 3.2 `docs/public` (submódulo `e886f9c`, remoto público verificado)

| Archivo | Revisado | Contraste |
|---|---|---|
| `docs/public/README.md` | Sí | Índice, inicio rápido, estado |
| `docs/public/architecture.md` | Sí | Capas, opciones, imports; una imprecisión de nombre (`flakeParts`) |
| `docs/public/hosts.md` | Sí | Composición de 5 hosts, paquetes, puertos, versiones, Dokploy, Harmonia |
| `docs/public/tools.md` | Sí | Tabla de 16 versiones, worktrunk/gh, GeForceNOW, SSH welcome, skill |
| `docs/public/secrets.md` | Sí | Claves age, rutas, bootstrap, tabla de claves, comando age/sops |
| `docs/public/ci-cd.md` | Sí | Workflows, checks, protección, versionado, submódulos, publicación |
| `docs/public/operations.md` | Sí | Provisión, red, Forgejo, Grafana, NAS, Harmonia, Dokploy, wt, hibernación |
| `docs/public/storage-hibernation.md` | Sí | Matriz Btrfs/swap, UUID real, initrd systemd, comando de verificación |
| `docs/public/validation.md` | Sí | Tabla de evidencia, hashes de build, tamaños dry-run |
| `docs/public/.github/CODEOWNERS` | Sí (vía API + árbol) | `* @enerBydev` |

### 3.3 `docs/internal` (submódulo `af4527f`, remoto privado verificado)

| Archivo | Revisado | Contraste |
|---|---|---|
| `README.md` | Sí | Modelo classify, contenido, advertencia de hardware |
| `research/00-plan.md` | Sí | Fases W1–W7; referencia a informes 02–07 no presentes |
| `research/01-enerbypc.md` | Sí (191 líneas) | Versiones/paquetes/fuentes; referencias históricas a `hosts/nixos.nix`/`aspects/hardware.nix` |
| `research/audit-dendritic.md` | Sí | 10 hallazgos; estado de corrección verificado |
| `research/audit-cicd.md` | Sí | 8 hallazgos; la mayoría corregidos en el código actual |
| `research/audit-requisitos.md` | Sí | Cobertura y riesgos; `.gitignore` y secretos ya corregidos |
| `runbooks/pending-and-risks.md` | Sí | Pendientes de hardware, secretos, git, publicación, riesgos |
| `runbooks/secrets-and-keys.md` | Sí | Ubicaciones, placeholder del token, estado de claves |
| `workflows/subagents.md` | Sí | Oleadas, conteo de preguntas classify, lista de correcciones |
| `validation/README.md` | Sí | Tabla de resultados, scores Call C, pendientes |
| `validation/local-check.log` | Sí (tail + sección gitleaks/eval) | `all checks passed`, 9 commits gitleaks, drvPath |
| `validation/ci-policy-tests.txt` | Sí (íntegro) | 10/10 topología + 6 títulos |
| `validation/fresh-clone.txt` | Sí | Clon limpio, HEAD `bd7352f`, eval, nota skip-worktree |
| `validation/fresh-clone-features.txt` | Sí | HEAD `7dd4393`, features JSON, drvPath actuales |
| `validation/dry-run-enerbydev.log` | Sí (head + tamaños) | 139 drv; 6.0/20.3 GiB |
| `validation/build-enerby{work,server,service}.log` | Sí (tail + grep de store paths) | Hashes de salida y derivadores |
| `decisions/classify/call{A,B,C}-{input,output}.json` | Sí (parseo completo) | 14/15/26 preguntas; scores y probabilidades |
| `infrastructure/hardware/enerbydev-full.nix` | Sí (grep + head) | UUIDs reales; coincide con hardware vivo |

### 3.4 Código/configuración contrastado (cobertura transversal)

- **Flake:** `flake.nix`, `flake.lock` (revs verificados), `modules/options.nix`, `modules/hosts.nix`, `modules/systems.nix`.
- **Hosts:** los 5 `modules/hosts/<host>.nix` y las 5 plantillas `modules/_hardware/<host>.nix`; hardware vivo `/etc/nixos/modules/_hardware/enerbydev.nix` (solo lectura) y estado skip-worktree.
- **Aspectos NixOS:** `base`, `user-enerby`, `network-manager`, `desktop-cosmic`, `audio-pipewire`, `firefox`, `thunderbird`, `printing`, `openssh`, `tailscale`, `power-hibernation`, `filesystem-btrfs`, `gaming-steam`, `gaming-geforcenow`, `multimedia-obs`, `work-browser`, `hardening-common/workstation/edge`, `secrets-sops`, `server-secrets`, `server-monitoring`, `server-nas`, `server-cache`, `server-ci`, `edge-dokploy`, y los 10 `dev-*`.
- **Aspectos HM:** `user-base`, `zsh`, `cli-core`, `ai-agents`, `dev-cli`, `gui-apps`, `work-apps`, `multimedia-apps`, `gaming-apps`, `gaming-mangohud`, `dev-design-apps`.
- **Scripts/CI:** `scripts/ci/check.sh`, `check-branch-policy.sh`, `check-conventional-title.sh`, `use-local-hardware.sh`, `scripts/github/configure-branch-protection.sh`; los 5 workflows + `dependabot.yml`; `release-please-config.json`, `.release-please-manifest.json`, `.sops.yaml`, `.gitignore`, `.yamllint.yml`, `secrets/server/example.yaml` (redactado).

---

## 4. Hallazgos detallados

> Escala: **Crítica / Alta / Media / Baja / Info**. No se encontraron secretos en claro ni claves privadas.

### F-01 — La protección de ramas, checks obligatorios y labels de GitHub están afirmados pero no existen

- **Severidad:** **Alta** (desviación documental y de control; en repo unipersonal el riesgo de abuso es menor, pero la doc afirma un control activo inexistente).
- **Evidencia documental:**
  - `README.md:89`: “`main` y `dev` protegidas: PR, checks `nix-validate`/`pr-policy`, conversaciones resueltas, sin force-push/borrado, sin rebase merge…”.
  - `docs/public/ci-cd.md:16`: describe en presente la protección (`strict`, `enforce_admins`, reviews 0, etc.) y remite al script.
  - `SECURITY.md:29`: “No se fuerza push ni se salta la protección de ramas”.
- **Evidencia real (GitHub API, solo lectura):**
  - `GET repos/enerBydev/nixos-dendritic/branches/main/protection` → `404 Branch not protected`; igual para `dev`. `qa/staging` tampoco está protegida.
  - Labels: solo las 9 por defecto de GitHub (`bug`, `documentation`, `enhancement`, `duplicate`, `good first issue`, `help wanted`, `invalid`, `question`, `wontfix`). Faltan `triage`, `host-change`, `dependencies`, `ci`, `security`, `release`; además `bug`/`documentation`/`enhancement` conservan descripciones/colores por defecto, no los del script (lo que indica que el script **nunca** corrió, porque usa `--force`).
  - Ajustes del repo: `allow_rebase_merge=true` (el script lo quiere `false`), `allow_update_branch=false` (lo quiere `true`), `has_projects=true` y `has_wiki=true` (el script los quiere `false`); `delete_branch_on_merge=false` (aquí sí coincide).
  - El script `scripts/github/configure-branch-protection.sh:36-45` (PATCH repo), `:47-77` (protege solo `main` y `dev`) y `:24-32` (labels) existe y es correcto, pero no se ha ejecutado.
- **Impacto:** se puede hacer push directo o forzado a `main`/`dev`; los checks no son obligatorios; la regla “`qa/staging` solo recibe PR desde `dev`” queda solo como workflow no obligatorio (y sin ejecuciones en GitHub, ver F-10). La documentación transmite una seguridad que no está aplicada.
- **Recomendación:**
  1. Ejecutar `./scripts/github/configure-branch-protection.sh enerBydev/nixos-dendritic` con la `gh auth` ya existente (acción del mantenedor; esta auditoría no modifica GitHub).
  2. O, mientras tanto, corregir la documentación a “protección **pendiente de aplicar** mediante script” para no afirmar un estado falso.
  3. Decidir y documentar la protección de `qa/staging` (hoy el script no la protege).
- **Classify:** `severidad_ramas_sin_proteccion` → `media` 0.51 vs `alta` 0.48 (confianza 0.35). El auditor eleva a **Alta** en el eje “veracidad de afirmación de control”.

### F-02 — La sección “Publicación remota (pendiente de credenciales)” está obsoleta

- **Severidad:** **Media**.
- **Evidencia documental:**
  - `README.md:5`: “La publicación en GitHub y la creación de los repositorios … requieren credenciales del propietario”.
  - `README.md:109-120`: sección “Publicación remota (pendiente de credenciales)”; `:111` “No hay `gh`, token ni llave SSH cargada … remoto bare de prueba (`/home/enerby/git/nixos-dendritic.git`)”; `:116` indica `git remote add origin git@github.com:…`.
  - `docs/public/ci-cd.md:37-52`: “Configuración remota (pendiente de credenciales)” con los mismos pasos.
  - `docs/internal/runbooks/pending-and-risks.md:26-30` y `docs/internal/validation/README.md:36,41` repiten “crear repos / configurar origin / `gh auth login`”.
- **Evidencia real:**
  - Repos creados el `2026-12-30T21:05Z`: `nixos-dendritic` (público), `nixos-dendritic-docs-public` (público), `nixos-dendritic-docs-internal` (privado), todos con `pushed_at` `21:06Z`.
  - `git remote -v` en el worktree: `origin https://github.com/enerBydev/nixos-dendritic.git` (además del remoto `local` bare). `gh auth status` autenticado como `enerBydev` con scopes `repo`, `workflow`, etc.
  - `git ls-remote origin`: `main`, `dev`, `qa/staging` en `f7b79ac` y tag `v0.1.0`.
  - Submódulos: `docs/public` en `e886f9c` y `docs/internal` en `af4527f`, exactamente los commits publicados en GitHub (verificado por API).
- **Matiz importante:** la publicación de repos **sí** ocurrió; lo que sigue pendiente es la configuración *posterior* (F-01, `RELEASE_PLEASE_TOKEN` —hoy no hay secretos en el repo—, creación de Release, y verificación de Actions). El paso `git remote add origin …` documentado fallaría porque `origin` ya existe.
- **Impacto:** onboarding confuso; instrucciones que fallan; el lector cree que el proyecto es solo local cuando ya es público.
- **Recomendación:** reescribir la sección como “Publicado en GitHub” con una tabla de estado real (repos, visibilidad, ramas, submódulos) y un checklist separado de “configuración posterior pendiente”. Actualizar también `pending-and-risks.md` y `validation/README.md`.
- **Classify:** `estado_publicacion_remota` → `obsoleta_y_contradictoria` 0.74 / `parcialmente_vigente` 0.26 / `vigente` 0.00 (confianza 0.61). El auditor recomienda el marco “publicado; configuración post-publicación pendiente”.

### F-03 — UUID real de LUKS de `enerbydev` publicado en README y docs públicas

- **Severidad:** **Media** (bajo impacto de seguridad directo, pero contradice política expresa y ya está en el historial público).
- **Evidencia:**
  - `README.md:23`: `boot.resumeDevice = "/dev/mapper/luks-24b26d54-32b3-4c03-9cab-6333057d2ba1"`.
  - `docs/public/storage-hibernation.md:14` (prosa), `:42` y `:45` (bloque Nix) y `docs/public/validation.md:15` (tabla): mismo UUID. 5 ocurrencias en archivos públicos.
  - El UUID es **real**: coincide con el hardware vivo `/etc/nixos/modules/_hardware/enerbydev.nix:35,42,59-60` (archivo marcado skip-worktree, `S` en `git ls-files -v`) y con la copia privada `docs/internal/infrastructure/hardware/enerbydev-full.nix:35,42,59-60`.
  - El UUID de LUKS **root** (prefijo `d783b5aa-…`, valor completo solo en el submódulo privado y en el hardware local) **no** se publicó en docs públicas; la fuga pública se limita al UUID de swap/resume. Por eso este informe redacta el UUID root.
- **Política contradicha:** `AGENTS.md:43-44` (“No commitear UUIDs reales ni detalles de hardware local si el repo es público”); `SECURITY.md:17` (“hardware-configuration real y UUIDs se mantienen fuera del repo público”); `CONTRIBUTING.md:43`; aviso del propio `bug_report.yml:9`.
- **Impacto:** un UUID LUKS no es la clave de volumen (sin la key no descifra), pero es un identificador estable de disco/topología de la VM real y un dato de hardware que la política clasifica como no público. Al estar ya en commits pusheados a GitHub, un nuevo commit que lo reemplace **no lo elimina del historial**.
- **Recomendación:**
  1. Sustituir en README y `docs/public` por un placeholder (`/dev/mapper/luks-<uuid-swap>`), dejando el valor exacto solo en `docs/internal` (privado).
  2. Asumir que el UUID quedó expuesto en el historial: valorar si basta con el reemplazo o si la política exige reescribir historial (coordinar con los demás worktrees/auditorías) y, en escenario de amenaza alto, rotar/recrear el LUKS de swap.
  3. Añadir un check (gitleaks/regex de `luks-[0-9a-f-]{36}`) al CI para evitar recurrencias.
- **Classify:** `clasificacion_uuid_publico` → `identificador_hardware_sensible` 1.00 (frente a `secreto_critico` 0.00 y `dato_no_sensible` 0.00).

### F-04 — Hashes de builds y tamaños de dry-run no reconciliados entre evidencia pública e interna

- **Severidad:** **Baja** (los builds son reales; el problema es de trazabilidad de la evidencia).
- **Evidencia:**
  - `docs/public/validation.md:16-18` cita salidas:
    - work `awgsbq549abr8m3rgkgd6a4dsvlpp9q5-…`
    - server `9pz6va20f58plyimcfyiq6150h9wa67d-…`
    - service `y7jp4l41gx2mzy8zq1p51xciyp6dhrda-…`
  - `docs/internal/validation/README.md:16-18` y los logs `build-enerby{work,server,service}.log` citan:
    - work `mff0g39mafv28q3gbmbx5nmyima1ngvq-…`
    - server `ip5im09cwdh4sc8vkrjjw4wyd6x421wj-…`
    - service `kvr3620hy7b8vaxpd2xw6zs6gxqldidh-…`
  - Verificación en el store (ambos conjuntos existen): `nix-store -q --deriver` muestra que los hashes **públicos** derivan de los `drvPath` actuales (`096ci3…`, `f1069q…`, `k70zv5…`, reproducidos por mí con `nix eval` en `f7b79ac`), mientras que los **internos** derivan de `.drv` previos (`5whwg3…`, `sy517m…`, `q57jwf…`), coherentes con el estado anterior al commit de features.
  - Los logs crudos commiteados corresponden, por tanto, a la ronda anterior y no a los hashes publicados; no hay log crudo de los builds actuales citados en la doc pública.
  - Segundo desfase numérico: `docs/public/validation.md:22` da para `enerbypc` dry-run `2.7 GiB / 10.9 GiB`, mientras que `docs/internal/validation/README.md:19` da `4.3 GiB / 16.9 GiB`; no existe log `dry-run-enerbypc.log` que lo respalde (sí existe `dry-run-enerbydev.log`, que confirma `6.0 GiB / 20.3 GiB` para dev).
- **Impacto:** un auditor que cruce la evidencia interna con la pública encuentra hashes y tamaños distintos; debilita la trazabilidad aunque el resultado de fondo (“build OK de work/server/service”) sea verdadero en el store.
- **Recomendación:** regenerar y adjuntar los logs de los builds actuales, o anotar en cada tabla el commit/`drvPath` al que corresponde cada hash; unificar los tamaños de dry-run o indicar que se tomaron en estados distintos.
- **Classify:** `naturaleza_hashes_build` → `inconsistencia_trazabilidad_menor` 1.00 (0.00 para “fabricada” y “correcto”).

### F-05 — Comando documentado `wt config shell status` inexistente en `wt 0.83.0`

- **Severidad:** **Baja**.
- **Evidencia:** `docs/public/operations.md:160` incluye `wt config shell status` en el “uso típico”. Con el `wt 0.83.0` del entorno (coincide con la versión documentada), `wt config shell status` devuelve `error: unrecognized subcommand 'status'`; los subcomandos reales de `wt config shell` son `init`, `install`, `uninstall`, `show-theme`.
- **Comandos vecinos verificados correctos:** `wt switch --create <rama>` (flag `-c/--create` + posicional) y `wt config plugins opencode install` (el subcomando existe).
- **Recomendación:** sustituir esa línea por un comando válido, p. ej. `wt config shell --help`, `wt config shell init zsh` o `wt config shell install`, según la intención (verificar estado de integración). No inventar un `status` equivalente sin verificar.
- **Classify:** predicado `comando_wt_status_invalido` → `true` 0.97.

### F-06 — Escala de los scores de Call C mal etiquetada (“0–3” cuando es 0–4)

- **Severidad:** **Baja**.
- **Evidencia:** `docs/internal/validation/README.md:31`: “Scores 0–3: … complejidad inicial 3.91”. El JSON crudo `decisions/classify/callC-input.json` define las 8 preguntas como tipo `score` con **5 niveles** (0=Nula … 4=Completa) y `callC-output.json` devuelve exactamente `3.05, 3.19, 3.16, 2.81, 2.69, 2.83, 1.89, 3.91`. El propio `3.91` supera 3, evidenciando el error de rótulo.
- **Impacto:** menor; los valores y la evidencia son correctos, solo la etiqueta de escala induce a error.
- **Recomendación:** cambiar “Scores 0–3” por “Scores 0–4 (5 niveles)”.
- **Classify:** `error_escala_scores` → `error_etiqueta_menor` 1.00.

### F-07 — El enlace de CHANGELOG apunta a una Release que aún no existe como objeto Release

- **Severidad:** **Baja**.
- **Evidencia:** `CHANGELOG.md:29` define `[0.1.0]: https://github.com/enerBydev/nixos-dendritic/releases/tag/v0.1.0`; `CHANGELOG.md:18` fecha `[0.1.0] - 2026-12-30`. El tag `v0.1.0` existe y apunta a `f7b79ac` (`git ls-remote` y API tags), pero `GET /releases` devuelve `[]` y `GET /releases/tags/v0.1.0` → `404 Not Found` (no hay Release ni notas). La URL web `/releases/tag/v0.1.0` responde `200` renderizando la vista del tag (no un objeto Release publicado).
- **Impacto:** el enlace no da un 404 duro, pero la promesa de “release con notas” no se cumple; release-please no ha ejecutado (F-10) y el tag fue insertado en el push inicial.
- **Recomendación:** crear la Release `v0.1.0` con las notas del CHANGELOG (o dejar que release-please la genere tras configurar el token y una ejecución verde de CI); alternativamente enlazar al tag `/tree/v0.1.0` hasta que exista la Release.
- **Classify:** `estado_enlace_changelog` → `pagina_tag_sin_release` 1.00.

### F-08 — Clave cifrada `example` no documentada en la tabla de secretos

- **Severidad:** **Info/Baja**.
- **Evidencia:** `secrets/server/example.yaml` contiene 5 claves planas: `example`, `grafana-admin`, `forgejo-runner-token`, `harmonia-cache-key`, `grafana-secret-key`. La tabla de `docs/public/secrets.md:46-48` documenta solo 4 (omite `example`). El valor está cifrado (no es fuga), y `server-secrets.nix` no declara ningún secreto `example`, por lo que es resto de plantilla no usado.
- **Recomendación:** documentar `example` como clave de demostración o eliminarla y re-cifrar con `sops`, dejando el archivo solo con las 4 claves operativas.
- **Classify:** predicado `clave_example_no_documentada` → `true` 0.93.

### F-09 — Imprecisión sobre `secrets/service/` (y asimetría con work)

- **Severidad:** **Baja (redacción)**.
- **Evidencia:** `docs/public/hosts.md:64` afirma para enerbyservice “**Secretos**: `secrets/service/` con clave age propia” en presente, pero no existe ningún archivo ni directorio `secrets/service/` (solo `secrets/server/example.yaml`); lo real es la regla de `.sops.yaml:15-18` y el módulo `secrets-sops.nix` sin secretos declarados. En contraste, `hosts.md:46` (work) y `secrets.md:50` sí lo expresan como “todavía sin secretos; se añadirán en `secrets/<host>/`”.
- **Recomendación:** unificar la redacción de `hosts.md:64` al futuro/condicional (“clave age en `.sops.yaml`; los secretos se añadirán en `secrets/service/`”).
- **Classify:** `imprecision_ruta_service` → `imprecision_de_redaccion` 0.93 (error crítico 0.07).

### F-10 — GitHub Actions con 0 ejecuciones y `RELEASE_PLEASE_TOKEN` ausente; la cadena CI→release→back-merge no se ha verificado en GitHub

- **Severidad:** **Media** (operativa; afecta a afirmaciones de CI/CD).
- **Evidencia:**
  - `GET repos/.../actions/runs` → `total_count: 0` (también `gh run list` vacío), pese a pushes a `main`, `dev` y `qa/staging`, que según `.github/workflows/ci.yml:3-15` disparan `ci.yml`. Actions está habilitado (`enabled:true`, `allowed_actions:all`) y los 5 workflows aparecen `active`.
  - `GET actions/secrets` → `[]`; no existe `RELEASE_PLEASE_TOKEN` (ci-cd.md:51 lo declara obligatorio para que el PR de release dispare CI y el evento `release:published` dispare el back-merge).
  - `release-please.yml:29` y `sync-main-to-dev.yml:28` usan `secrets.RELEASE_PLEASE_TOKEN || secrets.GITHUB_TOKEN`; con `GITHUB_TOKEN` los eventos del bot no disparan workflows (riesgo ya documentado en `audit-cicd.md:13` y parcialmente en `ci-cd.md:51`).
- **Impacto:** la CI verde demostrada es la **local** (`scripts/ci/check.sh`); el pipeline de GitHub, release-please y el back-merge automático no se han ejecutado ni verificado. La documentación los describe como proceso operativo.
- **Recomendación:** tras F-01 y el secret, disparar `ci.yml` por `workflow_dispatch` o un PR de prueba, confirmar el run en GitHub, y luego verificar release-please/back-merge. Investigar por qué el push inicial no generó runs (con API de solo lectura no es posible determinar la causa; revisar la pestaña Actions y el audit log).
- **Nota:** el workflow `host-build.yml` (manual) existe y está activo, coherente con la corrección documentada en `subagents.md:35`.

### F-11 — Research histórico: plan con informes 02–07 inexistentes y auditorías sin marca de “corregido”

- **Severidad:** **Info/Baja** (completitud/trazabilidad).
- **Evidencia:**
  - `docs/internal/research/00-plan.md:5-11` lista `02-enerbydev.md`, `03-enerbywork.md`, `04-enerbyserver.md`, `05-enerbyservice.md`, `06-cli-ia-bienvenida.md`, `07-repo-ci-docs.md`; en `research/` solo existen `00-plan.md`, `01-enerbypc.md` y los tres `audit-*.md`. `workflows/subagents.md:13-18` explica que W2–W7 se investigaron directamente (sin informe), pero el plan no se actualizó.
  - `audit-dendritic.md`, `audit-cicd.md` y `audit-requisitos.md` describen problemas (doble registro de hosts, typo `energyserver`, `.gitignore` de secretos, concurrencia de CI, etc.) que el código actual ya corrigió (ver Sección 5), pero los informes no llevan nota de resolución; el registro de correcciones está solo en `workflows/subagents.md:35`.
  - `01-enerbypc.md:13,129,172,179-181` referencia `modules/aspects/hardware.nix` y `modules/hosts/nixos.nix`, que ya no existen en el árbol actual (fueron refactorizados a la composición por host).
- **Impacto:** un lector de los informes de investigación puede buscar archivos inexistentes o dar por vigentes hallazgos ya resueltos.
- **Recomendación:** añadir un encabezado “Documento histórico de investigación; estado de implementación en `workflows/subagents.md` y en el código” y, en el plan, marcar W2–W7 como “investigado directamente, sin informe separado”.

### F-12 — Lista de prefijos de ramas inconsistente entre AGENTS/CONTRIBUTING, ci-cd y el script

- **Severidad:** **Info**.
- **Evidencia:** `AGENTS.md:27` y `CONTRIBUTING.md:8` listan `feature/fix/docs/ci/test/chore`; `docs/public/ci-cd.md:6` añade `experiment`; el script `scripts/ci/check-branch-policy.sh:15` acepta además `style`, `refactor`, `perf`, `build`, `dependabot` (y `sync/main-to-dev-*`).
- **Impacto:** menor; la fuente de verdad ejecutable es el script, pero la documentación de gobierno no lista todos los prefijos permitidos.
- **Recomendación:** generar la lista desde el script o sincronizar las tres fuentes; mencionar `dependabot/*` (lo usa `dependabot.yml`).

### F-13 — Imprecisión menor en `architecture.md` sobre el módulo de flake-parts

- **Severidad:** **Info**.
- **Evidencia:** `docs/public/architecture.md:21` escribe `flakeParts.flakeModules.modules`; la expresión real en `modules/systems.nix:4` es `inputs.flake-parts.flakeModules.modules` (no existe un binding `flakeParts`).
- **Recomendación:** ajustar el texto a la expresión real.

### F-14 — Ambigüedad “sops-nix work-only” en la tabla de hosts

- **Severidad:** **Info**.
- **Evidencia:** `README.md:13` remata la fila de enerbywork con “sops-nix work-only”, lo que puede leerse como “sops solo en work”; en realidad el módulo sops está en work (`secrets-sops`), service (`secrets-sops`) y server (`server-secrets` con sops propio). La intención parece “secretos de work aislados con su clave”.
- **Recomendación:** reformular como “sops-nix con clave age propia y aislada para work”.

### F-15 — Los JSON crudos de classify no incluyen metadatos de modelo/fecha

- **Severidad:** **Info (trazabilidad)**.
- **Evidencia:** `docs/internal/decisions/classify/call{A,B,C}-*.json` contienen solo `state`+`questions` y el mapa de salida; la atribución a “OpenCode 2.6.7 + `opencode/jev-1.13-free`” está únicamente en prosa (`README.md:124`, `docs/internal/README.md:7`, `workflows/subagents.md:40`). Los outputs no llevan sello de tiempo ni modelo.
- **Recomendación:** guardar un `metadata.json` por llamada (fecha UTC, modelo orquestador, versión de `classify`, hash SHA-256 del input y del output) sin alterar el JSON crudo.

### F-16 — Observaciones transversales no documentales (para auditorías de runtime/seguridad)

- **Permisos de secretos de Harmonia/runner:** `server-secrets.nix:29-42` define `server/forgejo-runner-token` y `server/harmonia-cache-key` con `owner=root, mode=0400`. Los servicios `forgejo-runner` y `harmonia` podrían ejecutarse con usuario no root y no poder leerlos; la auditoría interna `audit-dendritic.md:22` ya lo marcó. La documentación no afirma que los servicios estén probados en vivo (solo build/eval), por lo que no es contradicción documental, pero conviene verificarlo en el host.
- **Checks de seguridad opcionales en `host_change.yml:35-38`:** “no requiere abrir puertos” y “no afecta secretos” son `required: false`; solo el check de GUI es obligatorio. `audit-cicd.md:20` ya lo señaló; sigue igual.
- **`checkReversePath = "loose"`** en `server-ci.nix:4` y `edge-dokploy.nix:12` no se menciona en la documentación de red (es un ajuste para Docker/asimetría); documentarlo ayudaría.

---

## 5. Matriz de desviaciones docs-vs-código (afirmaciones verificadas)

| Afirmación documental | Fuente doc | Contraste con código/realidad | Veredicto |
|---|---|---|---|
| 5 hosts, usuario único `enerby` UID 1000 | README:3,17; hosts.md:3 | `options.nix:6`, `user-enerby.nix:12-19` | ✅ Correcto |
| NixOS 26.11, nixpkgs `c0e0185…` | README:130; validation:3 | `flake.lock:81` coincide | ✅ |
| Inputs: nixpkgs, flake-parts, import-tree, HM, treefmt, sops-nix, nix-flatpak | README:48; architecture:70 | `flake.nix:4-31` | ✅ |
| HM rev `aa0a6b1…` (research) | 01-enerbypc:3,167 | `flake.lock:34` | ✅ |
| nix-flatpak lockeado en `0265678` | validation.md:13 | `flake.lock:66` (`02656785…`) | ✅ |
| Composición de aspectos por host (tabla) | hosts.md:7-11 | `modules/hosts/*.nix` | ✅ Exacta |
| `enerbypc` sin Tailscale; dev/work/server/service con Tailscale | hosts.md; operations:24; SECURITY:25 | imports de cada host + `tailscale.nix` | ✅ |
| SSH solo llave, root no, `AllowUsers enerby`, `openFirewall=false` | operations:15; architecture:54 | `openssh.nix:5-14` | ✅ |
| Puerto 22 en PC/dev; solo lan0 en server; 22/80/443 en service; work solo tailscale | hosts.md; SECURITY | hosts y `hardening-*.nix` | ✅ |
| Grafana :3001, Prom :9090 15d, node 127.0.0.1:9100, Loki :3100 168h | hosts.md:51; operations:59-62 | `server-monitoring.nix:6,7,15,27,84,115` | ✅ |
| Grafana 13 con plugins prometheus/loki y `$__file{}` | hosts.md:51,61; secrets.md:48 | `server-monitoring.nix:40-55`; versión `grafana 13.3.4` | ✅ |
| Samba share `nas` `/srv/nas`, SMB2+, sin invitados | hosts.md:52; operations:66 | `server-nas.nix:12-32` | ✅ |
| NFS `192.168.0.0/16`, all_squash, anonuid 1000 | hosts.md:52; operations:70 | `server-nas.nix:42-49` (también `anongid=100`, no documentado) | ✅ (omisión menor) |
| Puertos NAS/servidor listados en operations:71 | operations.md:71 | unión de `allowedTCPPorts/UDPPorts` por aspecto + host | ✅ Coincidencia exacta |
| Harmonia :5000, GC semanal >30d, ensureFree 10G | hosts.md:53; operations:75-84 | `server-cache.nix:3-19` | ✅ |
| Clave pública Harmonia `enerbyserver-cache-1:1HDs…Y98Y=` | hosts.md:53; secrets.md:51; operations:76,81 | Idéntica en los 3 docs; privada cifrada (no verificable sin age) | ✅ consistente |
| Forgejo :3000 SQLite/LFS/dumps/registro off + runner labels `node:24-bookworm`/`host` | hosts.md:54; operations:52-55 | `server-ci.nix:6-63` (UUID placeholder `00000000-…` igual) | ✅ |
| Dokploy v0.31.13 + hash `sha256-LhVwn32…` | README:15; hosts.md:61; operations:88 | `edge-dokploy.nix:5-8`; hash verificado contra release real | ✅ |
| Postgres 16 y Traefik gestionados por Dokploy | operations:88 | `install.sh` del release fija `postgres:16`; Traefik en instalador | ✅ |
| Regla raw que limita 3000 a tailscale/lo (v4+v6) | README:137; hosts.md:62; operations:89-93 | `edge-dokploy.nix:59-83` | ✅ |
| Firewall edge TCP 22/80/443 + UDP 443 | hosts.md:62; SECURITY:22 | `hardening-edge.nix:8-14` | ✅ |
| Hardening work: default-deny, fail2ban/AppArmor/auditd/sysctl | hosts.md:45; SECURITY:24 | `hardening-workstation.nix` + `hardening-common.nix` | ✅ |
| GeForceNOW flatpak remoto/app/actualización semanal | README:11; tools.md:43-57; operations:121-134 | `gaming-geforcenow.nix:10-34`; URLs 200 | ✅ |
| Steam/extest/protontricks/gamemode/gamescope | hosts.md:17 | `gaming-steam.nix:3-12` | ✅ |
| Worktrunk 0.83.0 + zsh + Claude + skill `/wt-switch-create` | README:19; tools.md:35; operations:153 | `dev-cli.nix:8-18`; módulo HM; `wt --version` = 0.83.0 | ✅ |
| `configurationSkill` desactivada | tools.md:35 | Opción por defecto `false` en el módulo HM; el repo no la fija explícitamente | ✅ (implícita por defecto) |
| `gh` solo en dev, `git_protocol=ssh` | README:19; tools.md:34 | `dev-cli.nix:3-6`; sin `gh` en otros aspectos | ✅ |
| Identidad git `Rene Mendoza <admin@enerby.dev>`, defaultBranch main | README:21; tools.md:24; operations:138 | `user-base.nix:13-21` | ✅ |
| Tabla de versiones CLI/GUI (16 paquetes) | tools.md:14-24,34,63-64 | `nix eval` sobre nixpkgs lockeado | ✅ 16/16 exactas |
| Stack dev: Node24, Python3.14, .NET10, JDK21, etc. | hosts.md:27-36 | módulos `dev-*.nix` + versiones (`24.22.3`, `3.14.10`, `10.0.404`, `21.0.13`) | ✅ |
| Paquetes de diseño/datos `dbeaver-bin`, `bruno`, `drawio`, gimp… | hosts.md:34-35 | `dev-design-apps.nix:3-11` | ✅ |
| Herramientas multimedia/gaming/work | hosts.md:20,43 | `multimedia-apps.nix`, `gaming-apps.nix`, `work-apps.nix` | ✅ |
| SSH key pública por defecto `AAAAC3…yFO` | operations:15 | `options.nix:19` | ✅ Exacta |
| Claves age públicas work/server/service | secrets.md:16-18 | `.sops.yaml:2-4` | ✅ Exactas |
| `age-keygen -pq=false` genera X25519 clásica | secrets.md:26 | `age-keygen 1.4.0 --help` y ejecución de prueba en /tmp | ✅ Correcto (el default ahora es PQ) |
| Comando sops `--filename-override …` | secrets.md:33 | `sops 3.13.3 --help` | ✅ Flags válidas |
| Rutas de secretos `/run/secrets/server/*` | operations:60; secrets.md:41 | `server-secrets.nix:14-42` | ✅ |
| `boot.resumeDevice` en 4 plantillas + service ext4 sin swap | storage:7-15; hosts.md:65 | `_hardware/{pc,dev,work,server}.nix` y `enerbyservice.nix:9-18` | ✅ |
| `power-hibernation` falla si falta resumeDevice | storage:32 | `power-hibernation.nix:9-14` | ✅ |
| `autoScrub` mensual | storage:22-26; README:23 | `filesystem-btrfs.nix:5-8` | ✅ |
| UUID real de resume en docs públicas | README:23; storage:14,42,45; validation:15 | Hardware vivo + copia interna | ⚠️ Real, pero viola política (F-03) |
| `nix fmt -- --ci` = 59 archivos, 0 cambios | validation.md:8; validation/README:9 | Ejecución del auditor: `emitted 59 … (0 changed)` | ✅ Reproducido |
| `nix flake check --no-build` pasa (warning `modules`) | README:138; validation:7 | Ejecución del auditor: `all checks passed!` + warning | ✅ Reproducido |
| Eval 5 hosts con drvPath | validation.md:9; local-check.log | `nix eval` del auditor | ✅ Coincide (dev con plantilla en worktree) |
| 10/10 casos de política + títulos | validation.md:12 | `ci-policy-tests.txt` | ✅ |
| Builds work/server/service OK con hashes X | validation.md:16-18 | Store + deriver actual | ⚠️ Builds reales, pero logs internos con otros hashes (F-04) |
| CI GitHub: workflow `nix-validate`/`pr-policy` | README:89-90; ci-cd:23-26 | `ci.yml:25-26`, `pr-policy.yml:17-18` | ✅ Nombres correctos; ⚠️ 0 runs (F-10) |
| Acciones pineadas: checkout v7.0.1, installer v23, release-please v5.0.3 | ci-cd:23,25 | SHA de workflows vs tags GitHub | ✅ Coinciden |
| Protección main/dev con checks y enforce_admins | README:89; ci-cd:16 | API GitHub: 404 sin protección | ❌ No aplicada (F-01) |
| Labels del proyecto | README:92 | `gh label list`: solo labels default | ❌ Script no ejecutado (F-01) |
| Publicación GitHub pendiente de credenciales | README:5,109-120; ci-cd:37 | Repos/remoto/auth ya existen | ❌ Obsoleto (F-02) |
| `wt config shell status` | operations.md:160 | wt 0.83.0: subcomando inexistente | ❌ Comando inválido (F-05) |
| Scores Call C “0–3” | validation/README:31 | JSON score 0–4 con 3.91 | ⚠️ Rótulo erróneo (F-06) |
| Release v0.1.0 | CHANGELOG:18,29 | Tag existe; Release API 404 | ⚠️ Sin objeto Release (F-07) |
| `secrets/service/` existe | hosts.md:64 | No hay directorio; solo regla `.sops.yaml` | ⚠️ Redacción (F-09) |
| CI público no clona `docs/internal` | README:98; ci-cd:68 | `ci.yml` checkout sin submodules | ✅ |
| `.gitignore` cubre descifrados en subdirectorios | audit-requisitos:24 (pendiente) | `.gitignore:12-15` `secrets/**/*.dec.*` | ✅ Corregido |
| Sin secretos en claro | SECURITY:5; README:3 | Barrido de patrones sobre trackeados | ✅ Sin hallazgos |
| URLs de fuentes vivas | research/01; README:130 | 27 URLs chequeadas | ✅ 200 (incl. wiki.nixos.org y mynixos) |
| `wiki.nixos.com` no resuelve | README:130 | `getent`/curl del auditor | ✅ Confirmado |

---

## 6. Resultados de `classify` (evidencia propia de esta auditoría)

- **Llamadas:** 2 (`crux-oc-2-docs-call1`, `call2`), **12 preguntas** en total (6 choice/predicate/score por llamada), ejecutadas con el wrapper nativo `classify` (OpenCode 2.6.7 aislado).
- **Archivos:** `audits/classify/crux-oc-2-docs-call{1,2}-input.json` y `...-output.json`.

### Call 1 — Veracidad y desviaciones

| Pregunta | Tipo | Resultado |
|---|---|---|
| `estado_publicacion_remota` | choice | `obsoleta_y_contradictoria` 0.74 / `parcialmente_vigente` 0.26 / `vigente` 0.00 (conf. 0.61) |
| `severidad_ramas_sin_proteccion` | choice | `media` 0.51 / `alta` 0.48 / `baja` 0.01 (conf. 0.35) |
| `clasificacion_uuid_publico` | choice | `identificador_hardware_sensible` 1.00 |
| `comando_wt_status_invalido` | predicate | `true` 0.97 |
| `naturaleza_hashes_build` | choice | `inconsistencia_trazabilidad_menor` 1.00 |
| `precision_tabla_versiones` | score | **3.95 / 4** |

### Call 2 — Evidencia, secretos y calidad

| Pregunta | Tipo | Resultado |
|---|---|---|
| `error_escala_scores` | choice | `error_etiqueta_menor` 1.00 |
| `estado_enlace_changelog` | choice | `pagina_tag_sin_release` 1.00 |
| `clave_example_no_documentada` | predicate | `true` 0.93 |
| `imprecision_ruta_service` | choice | `imprecision_de_redaccion` 0.93 |
| `trazabilidad_fuentes` | score | **3.46 / 4** |
| `calidad_documentacion_global` | score | **2.59 / 4** |

Los valores son probabilidades del clasificador y se usan como apoyo; las decisiones y severidades finales de este informe las toma el auditor con la evidencia directa.

---

## 7. Recomendaciones priorizadas

### Inmediato (veracidad y control)
1. **Aplicar o corregir lo de la protección de ramas** (F-01): ejecutar `configure-branch-protection.sh` (ya hay `gh` auth) o reescribir la doc a “pendiente”. Incluir `qa/staging` y valorar la protección de `docs-public` (el privado no puede protegerse en plan free, F-10/nota).
2. **Actualizar la narrativa de publicación** (F-02) en README, ci-cd, pending-and-risks y validation al estado real (repos publicados; tareas posteriores pendientes).
3. **Retirar el UUID público** (F-03) de README y `docs/public` (placeholder), y decidir sobre el historial remoto; añadir un detector de UUID LUKS al CI.

### Corto plazo (evidencia y exactitud)
4. Reconciliar hashes/logs/tamaños de build (F-04), idealmente adjuntando logs actuales con commit y `drvPath`.
5. Corregir `wt config shell status` (F-05), la escala “0–4” (F-06), la redacción de `secrets/service/` (F-09) y la ambigüedad “sops work-only” (F-14).
6. Crear la Release `v0.1.0` o enlazar al tag (F-07); documentar/eliminar la clave `example` (F-08).
7. Verificar en GitHub la primera ejecución de CI y configurar `RELEASE_PLEASE_TOKEN` (F-10).

### Mantenibilidad
8. Anotar el estado histórico de los informes `research/audit-*.md` y del plan W1–W7 (F-11); sincronizar la lista de prefijos de ramas (F-12); corregir `flakeParts` en architecture (F-13).
9. Añadir metadatos de modelo/fecha a las llamadas classify (F-15).
10. Dar seguimiento a las notas transversales de runtime (permisos de secretos Harmonia/runner, checkboxes de host-change, `rp_filter`/`checkReversePath`).

---

## 8. Conclusión

El repositorio tiene una base documental **técnicamente muy sólida y verificable**: las afirmaciones sobre paquetes, versiones, puertos, servicios, claves públicas, hashes de instaladores, pins de acciones, formato, evaluación y política de ramas se contrastan mayoritariamente con éxito contra el código y el nixpkgs lockeado, y las fuentes externas están vivas. Los submódulos están limpios, sincronizados con GitHub en los commits documentados y no contienen secretos en claro.

La brecha principal no está en el detalle técnico sino en el **estado de publicación y operación reciente**: la documentación se redactó cuando el repositorio era local/bare y la protección de ramas era un diseño, y no se actualizó tras la publicación en GitHub. Eso produce la contradicción de mayor severidad (controles de rama/labels afirmados pero ausentes), una sección de publicación obsoleta y una fuga menor de UUID en docs públicas. Ajustar esos puntos y reconciliar la evidencia de builds dejaría a la documentación en un nivel de calidad excelente y plenamente trazable.

Esta auditoría no modificó código, configuración, submódulos ni GitHub; todo el material nuevo está en `audits/` (informe, JSON de classify y evidencias ligeras).

---

## Anexo A — Evidencia generada y comandos de reproducción

- `audits/classify/crux-oc-2-docs-call1-input.json`, `...-call1-output.json`
- `audits/classify/crux-oc-2-docs-call2-input.json`, `...-call2-output.json`
- `audits/evidencia/versiones-paquetes.json` — salida de `nix eval … pkgs` con las versiones contrastadas.
- `audits/evidencia/eval-5-hosts.txt` — `drvPath` de los 5 hosts a `f7b79ac`.
- `audits/evidencia/url-check.txt` — estado HTTP de las 27 URLs externas.

Comandos clave de reproducción (solo lectura, desde el worktree):

```bash
export PATH=/tmp/opencode/bin:$PATH
git rev-parse HEAD
nix fmt -- --ci
nix flake check --no-build
nix eval --json .#nixosConfigurations --apply 'c: builtins.mapAttrs (_: x: x.config.system.build.toplevel.drvPath) c'
gh api repos/enerBydev/nixos-dendritic/branches/main/protection
gh api repos/enerBydev/nixos-dendritic/actions/runs
gh api repos/enerBydev/nixos-dendritic/releases
curl -fsSL -o /tmp/i.sh https://github.com/Dokploy/dokploy/releases/download/v0.31.13/install.sh \
  && nix hash file /tmp/i.sh   # sha256-LhVwn32AmOdfMqUp+S3gQ1HwQisyNVYOXMejI6wUeq0=
wt config shell status        # error esperado en 0.83.0
```
