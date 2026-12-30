# Auditoría `ds-tr-1-arch` — Arquitectura Dendritic y composición

## Metadatos

| Campo | Valor |
|---|---|
| Auditoría / slug | `ds-tr-1-arch` |
| Modelo | `tokenrouter/deepseek/deepseek-v4.1-flash-1214-free` |
| Rama | `docs/audit-ds-tr-1-arch` |
| Commit base | `f7b79aca2b0f0b433121d8dc69131948325ef800` (`f7b79ac`, rama `dev`) |
| Worktree auditado | `/home/enerby/audit-worktrees/ds-tr-1-arch` |
| Repositorio | `enerBydev/nixos-dendritic` (remoto `origin`) |
| Fecha | 2026-12-30 (UTC) |
| Alcance | Arquitectura Dendritic, composición, `flake.nix`/`flake.lock`, opciones, hosts, aspectos NixOS/HM, `_hardware`, `_lib`, `dev`, normativa y barrido transversal del repositorio y submódulos |
| Tipo de intervención | Solo lectura sobre código/configuración; únicamente se escribieron `audits/` de esta auditoría |

## Resumen ejecutivo

La base Dendritic del repositorio es **sólida en lo esencial**: `flake.nix` delega toda la composición en `import-tree ./modules` con `flake-parts`; los 63 archivos de `modules/` son módulos flake-parts (salvo `_hardware`/`_lib`, excluidos por el prefijo `_`); no se usa `specialArgs`; no hay `mkEnableOption` en aspectos; no existe ya el doble registro `flake.modules.nixos.host-*`; los 5 hosts evalúan `drvPath`; `nix flake check --no-build` y `nix fmt -- --ci` pasan; `deadnix` no reporta hallazgos; y todos los aspectos definidos están efectivamente importados por algún host o por otro aspecto.

Sin embargo, la auditoría detecta **un problema de cumplimiento/sensibilidad en documentación pública** (UUID real de hardware local de `enerbydev` publicado en `README.md` y `docs/public`, en contradicción con `AGENTS.md` regla 8), **duplicaciones y acoplamientos** que degradan la mantenibilidad y la escalabilidad multi-host (configuración sops duplicada entre `server-secrets.nix` y `secrets-sops.nix`; plantillas Btrfs de `_hardware` repetidas 4 veces; `hostPlatform` repetido en 5 plantillas; `docker + checkReversePath = "loose"` repetido en 3 aspectos; inventario de hosts hardcodeado en script/workflow/plantillas), y **documentación desactualizada** (`docs/public/architecture.md` aún dibuja `flake.modules.nixos.<host>`, `SECURITY.md` afirma que Tailscale está solo en `dev`, y las auditorías internas `audit-dendritic.md`/`audit-requisitos.md` describen hallazgos ya corregidos). El mecanismo `skip-worktree` para hardware local es funcionalmente posible pero frágil y sin salvaguardas en CI.

Las evaluaciones de `classify` (12 preguntas, `audits/classify/ds-tr-1-arch-*.json`) respaldan este diagnóstico: pureza Dendritic **3.03/4 (Alta)**, mantenibilidad **1.29/4 (Baja)**, escalabilidad multi-host **0.95/4 (Baja)**, riesgo de deriva documentación/configuración **3.50/4 (Alto-Muy alto)**; `uuid_publico_violacion` **0.95**, `skip_worktree_fragil` **0.91**, `docs_arquitectura_obsoleta` **0.96**, `refactor_sops = importar_secrets_sops` **0.99**, `fuente_inventario_hosts = derivar_de_flake` **0.99**, `duplicacion_docker_loose` **0.83**, `pureza_autoimport` **0.92**, `sin_special_args_ok` **0.71**.

No se encontraron hallazgos **Críticos**: no hay secretos en claro en los archivos rastreados, los 5 hosts evalúan y no se detectaron roturas funcionales de composición. Se recomienda corregir antes de nuevos hosts o publicación definitiva los puntos P0/P1 de la sección de recomendaciones.

## Metodología

### Skill y fallback

1. Se cargó `nix-super-skill` leyendo `.opencode/skills/nix-super-skill/SKILL.md` (40 líneas) y `.opencode/skill/nix-super-skill/USAGE.md` (86 líneas), conforme a `AGENTS.md` regla 1 y a la regla de la propia skill.
2. En esta sesión **no hay herramientas MCP `nix.*` expuestas** (el catálogo Code Mode solo ofrece `browser`, `opencode`, `rune` y `search`). Se aplicó el fallback documentado en `USAGE.md` §"MCP startup, timeouts and fallback": no inventar resultados y usar la CLI de Nix para la operación concreta. Se documenta aquí el fallback y se registran los comandos ejecutados.
3. Se siguió la regla de solo lectura: no se ejecutaron `nixos-rebuild`, `nix flake update/lock`, instalaciones ni builds pesados; no se modificaron archivos Nix, scripts, docs ni submódulos.

### Comandos de verificación ejecutados

| Comando | Resultado |
|---|---|
| `nix fmt -- --ci` | `traversed 100 files ... formatted 59 files (0 changed)`, exit 0 |
| `nix flake check --no-build --offline` | `all checks passed!`, warning esperado `unknown flake output 'modules'`, exit 0 |
| `nix eval --offline --raw .#nixosConfigurations.<host>.config.system.build.toplevel.drvPath` (uno por host) | Los 5 hosts devuelven `.drv` válido (ver tabla) |
| `nix eval --json .#nixosConfigurations --apply '...toplevel.drvPath...'` | Timeout a 420 s y 600 s en un único proceso con la red/entrada del flake compitiendo; se sustituyó por evaluación individual/paralela por host (misma expresión efectiva) y se documenta la limitación de tiempo, no de evaluación |
| `deadnix modules flake.nix` | Sin salida, exit 0 |
| `statix check modules` | 13 warnings `[repeated_keys]` (claves anidadas repetidas; estilo, no error de evaluación), exit 1 |
| `git ls-files` + `git -C docs/public ls-files` + `git -C docs/internal ls-files` | Inventario completo de 100 archivos raíz + 10 de `docs/public` + 23 de `docs/internal` (ver matriz) |
| `git ls-files -v \| grep '^S'` | Sin `skip-worktree` activo en este worktree (plantillas públicas activas) |
| `rg` sobre `modules/`, docs y `.gitignore` | Comprobaciones de `specialArgs`, `mkEnableOption`, registro duplicado, UUIDs, listas de hosts, Tailscale y referencias obsoletas |
| `curl -fsSL --max-time 20 https://raw.githubusercontent.com/mightyiam/dendritic/main/README.md` | Sin salida (no se obtuvo contenido); se contrastó con las URLs oficiales documentadas en el repo y la documentación vendoreada |

### Evaluación de los 5 hosts

Evaluación ejecutada con Nix 2.35.6 (`nix (Nix) 2.35.6`), nixpkgs `nixos-26.11` lock `c0e0185d28c3e3e945c9a937dc59cc1f7ea5c684`:

| Host | `drvPath` evaluado (worktree con plantillas públicas) |
|---|---|
| `enerbypc` | `/nix/store/f608zbh8c8f70ll4bki3dgrdb7bdvy7m-nixos-system-enerbypc-26.11.20261228.c0e0185.drv` |
| `enerbydev` | `/nix/store/bcx3c76a5y0xj4zjii0a3nchqs1shkwr-nixos-system-enerbydev-26.11.20261228.c0e0185.drv` |
| `enerbywork` | `/nix/store/096ci3kqdpay8nswnp66y2vlbsrx3prc-nixos-system-enerbywork-26.11.20261228.c0e0185.drv` |
| `enerbyserver` | `/nix/store/f1069q1jcb0msniy8dagv883irz9ffcj-nixos-system-enerbyserver-26.11.20261228.c0e0185.drv` |
| `enerbyservice` | `/nix/store/k70zv5bgz4gvl2qwwxjp05q3gllgl6vj-nixos-system-enerbyservice-26.11.20261228.c0e0185.drv` |

Nota: estos `drvPath` coinciden con la evidencia interna `docs/internal/validation/fresh-clone-features.txt` (líneas 9-13) para el clon público con plantillas; el hardware real de `enerbydev` está fuera de este worktree por diseño (`skip-worktree` no activo).

### `classify`

Se ejecutó la herramienta nativa obligatoria mediante `/tmp/opencode/bin/classify` (OpenCode 2.6.7 aislado, modelo orquestador `tokenrouter/deepseek/deepseek-v4.1-flash-1214-free`) con **12 preguntas** (6 predicate, 2 choice y 4 score). Evidencia cruda guardada en:

- `audits/classify/ds-tr-1-arch-input.json`
- `audits/classify/ds-tr-1-arch-output.json`

| Pregunta | Tipo | Resultado | Probabilidad / confianza |
|---|---|---|---|
| `pureza_autoimport` | predicate | `true` | 0.92 |
| `sin_special_args_ok` | predicate | `true` | 0.71 |
| `refactor_sops` | choice | `importar_secrets_sops` | 0.99 / conf 0.99 |
| `duplicacion_docker_loose` | predicate | `true` | 0.83 |
| `skip_worktree_fragil` | predicate | `true` | 0.91 |
| `fuente_inventario_hosts` | choice | `derivar_de_flake` | 0.99 / conf 0.99 |
| `uuid_publico_violacion` | predicate | `true` | 0.95 |
| `docs_arquitectura_obsoleta` | predicate | `true` | 0.96 |
| `pureza_dendritic` | score 0-4 | **3.03** (Alta) | conf 0.86 |
| `mantenibilidad` | score 0-4 | **1.29** (Baja) | conf 0.76 |
| `escalabilidad_multihost` | score 0-4 | **0.95** (Baja) | conf 0.88 |
| `riesgo_deriva_docs_config` | score 0-4 | **3.50** (Alto/Muy alto) | conf 0.59 |

### Fuentes de contraste

- Documentación oficial y normativa citadas por el propio repositorio: `https://github.com/mightyiam/dendritic` (especificación Dendritic, citada en `docs/public/architecture.md`), `https://flake.parts/`, `https://github.com/denful/import-tree`, `https://wiki.nixos.org/` (módulos NixOS, Flakes), `https://mynixos.com/` (opciones de módulos), `https://nix-community.github.io/home-manager/`, `https://github.com/numtide/treefmt-nix`, `https://github.com/Mic92/sops-nix`, `https://github.com/gmodena/nix-flatpak`, `https://github.com/Dokploy/dokploy/releases`.
- Documentación y validaciones internas del repo: `docs/internal/validation/README.md`, `docs/internal/research/audit-dendritic.md`, `docs/internal/research/audit-cicd.md`, `docs/internal/research/audit-requisitos.md`, `docs/internal/runbooks/pending-and-risks.md`.
- No se pudo descargar contenido adicional de la URL de `dendritic` por red en esta sesión; las afirmaciones sobre el patrón se contrastan con la especificación documentada en el propio repo y con la evaluación real de Nix.

## Matriz de cobertura de archivos revisados

Inventario obtenido con `git ls-files` (incluye archivos ocultos). Se revisaron los 100 archivos raíz rastreados, los 10 archivos del submódulo `docs/public` y los 26 archivos del submódulo `docs/internal` (los logs grandes de validación se revisaron en cabecera/estructura y tamaño; el resto, completo). Los submódulos están inicializados en sus commits `docs/public e886f9c742ba7a080db702b82c4a0cff7f713715` y `docs/internal af4527fdef26c169706efd19507a0e68fad08d18`.

### Raíz del repositorio (100 archivos)

- Raíz: `flake.nix`, `flake.lock`, `AGENTS.md`, `README.md`, `CONTRIBUTING.md`, `SECURITY.md`, `CHANGELOG.md`, `LICENSE`, `.gitignore`, `.gitmodules`, `.editorconfig`, `.sops.yaml`, `.yamllint.yml`, `release-please-config.json`, `.release-please-manifest.json`
- OpenCode/skill vendoreada: `.opencode/skills/nix-super-skill/SKILL.md`, `.opencode/skills/nix-super-skill/LICENSE.nix-super-skill`, `.opencode/skill/nix-super-skill/USAGE.md`, `.opencode/skill/nix-super-skill/skill.yaml`
- GitHub/CI: `.github/CODEOWNERS`, `.github/dependabot.yml`, `.github/PULL_REQUEST_TEMPLATE.md`, `.github/ISSUE_TEMPLATE/bug_report.yml`, `.github/ISSUE_TEMPLATE/config.yml`, `.github/ISSUE_TEMPLATE/feature_request.yml`, `.github/ISSUE_TEMPLATE/host_change.yml`, `.github/workflows/ci.yml`, `.github/workflows/host-build.yml`, `.github/workflows/pr-policy.yml`, `.github/workflows/release-please.yml`, `.github/workflows/sync-main-to-dev.yml`
- Núcleo Dendritic: `modules/options.nix`, `modules/systems.nix`, `modules/hosts.nix`
- Hosts: `modules/hosts/enerbypc.nix`, `modules/hosts/enerbydev.nix`, `modules/hosts/enerbywork.nix`, `modules/hosts/enerbyserver.nix`, `modules/hosts/enerbyservice.nix`
- Hardware: `modules/_hardware/enerbypc.nix`, `modules/_hardware/enerbydev.nix`, `modules/_hardware/enerbywork.nix`, `modules/_hardware/enerbyserver.nix`, `modules/_hardware/enerbyservice.nix`
- Librería/helpers: `modules/_lib/mk-ssh-welcome.nix`
- Desarrollo/formato: `modules/dev/devshell.nix`, `modules/dev/formatter.nix`
- Aspectos NixOS (36): `modules/aspects/audio-pipewire.nix`, `modules/aspects/base.nix`, `modules/aspects/desktop-cosmic.nix`, `modules/aspects/dev-architecture.nix`, `modules/aspects/dev-c.nix`, `modules/aspects/dev-databases.nix`, `modules/aspects/dev-dotnet.nix`, `modules/aspects/dev-infra.nix`, `modules/aspects/dev-infra-packages.nix`, `modules/aspects/dev-java.nix`, `modules/aspects/dev-node.nix`, `modules/aspects/dev-python.nix`, `modules/aspects/dev-rust.nix`, `modules/aspects/edge-dokploy.nix`, `modules/aspects/filesystem-btrfs.nix`, `modules/aspects/firefox.nix`, `modules/aspects/gaming-geforcenow.nix`, `modules/aspects/gaming-steam.nix`, `modules/aspects/hardening-common.nix`, `modules/aspects/hardening-edge.nix`, `modules/aspects/hardening-workstation.nix`, `modules/aspects/multimedia-obs.nix`, `modules/aspects/network-manager.nix`, `modules/aspects/openssh.nix`, `modules/aspects/power-hibernation.nix`, `modules/aspects/printing.nix`, `modules/aspects/secrets-sops.nix`, `modules/aspects/server-cache.nix`, `modules/aspects/server-ci.nix`, `modules/aspects/server-monitoring.nix`, `modules/aspects/server-nas.nix`, `modules/aspects/server-secrets.nix`, `modules/aspects/tailscale.nix`, `modules/aspects/thunderbird.nix`, `modules/aspects/user-enerby.nix`, `modules/aspects/work-browser.nix`
- Aspectos Home Manager (11): `modules/aspects/home/ai-agents.nix`, `modules/aspects/home/cli-core.nix`, `modules/aspects/home/dev-cli.nix`, `modules/aspects/home/dev-design-apps.nix`, `modules/aspects/home/gaming-apps.nix`, `modules/aspects/home/gaming-mangohud.nix`, `modules/aspects/home/gui-apps.nix`, `modules/aspects/home/multimedia-apps.nix`, `modules/aspects/home/user-base.nix`, `modules/aspects/home/work-apps.nix`, `modules/aspects/home/zsh.nix`
- Scripts: `scripts/ci/check.sh`, `scripts/ci/check-branch-policy.sh`, `scripts/ci/check-conventional-title.sh`, `scripts/github/configure-branch-protection.sh`, `scripts/use-local-hardware.sh`
- Secretos (solo cifrado, revisado sin descifrar): `secrets/server/example.yaml`

### Submódulo `docs/public` (10 archivos)

`docs/public/.github/CODEOWNERS`, `docs/public/README.md`, `docs/public/architecture.md`, `docs/public/ci-cd.md`, `docs/public/hosts.md`, `docs/public/operations.md`, `docs/public/secrets.md`, `docs/public/storage-hibernation.md`, `docs/public/tools.md`, `docs/public/validation.md`

### Submódulo `docs/internal` (26 archivos)

`docs/internal/.github/CODEOWNERS`, `docs/internal/README.md`, `docs/internal/decisions/classify/callA-input.json`, `docs/internal/decisions/classify/callA-output.json`, `docs/internal/decisions/classify/callB-input.json`, `docs/internal/decisions/classify/callB-output.json`, `docs/internal/decisions/classify/callC-input.json`, `docs/internal/decisions/classify/callC-output.json`, `docs/internal/infrastructure/hardware/enerbydev-full.nix`, `docs/internal/research/00-plan.md`, `docs/internal/research/01-enerbypc.md`, `docs/internal/research/audit-cicd.md`, `docs/internal/research/audit-dendritic.md`, `docs/internal/research/audit-requisitos.md`, `docs/internal/runbooks/pending-and-risks.md`, `docs/internal/runbooks/secrets-and-keys.md`, `docs/internal/validation/README.md`, `docs/internal/validation/build-enerbyserver.log`, `docs/internal/validation/build-enerbyservice.log`, `docs/internal/validation/build-enerbywork.log`, `docs/internal/validation/ci-policy-tests.txt`, `docs/internal/validation/dry-run-enerbydev.log`, `docs/internal/validation/fresh-clone-features.txt`, `docs/internal/validation/fresh-clone.txt`, `docs/internal/validation/local-check.log`, `docs/internal/workflows/subagents.md` (los cuatro `.log` de build/dry-run se revisaron en cabecera/estructura).

## Hallazgos priorizados

### ALTA-01 — UUID real de hardware local publicado en documentación pública

- **Severidad**: Alta (cumplimiento de política y filtración de detalle de hardware local).
- **Evidencia**:
  - `README.md:23`: `boot.resumeDevice = "/dev/mapper/luks-24b26d54-32b3-4c03-9cab-6333057d2ba1"`.
  - `docs/public/storage-hibernation.md:14`, `:42`, `:45`: mismo UUID real y tamaño de swap (8.4 GiB frente a 3.8 GiB de RAM).
  - `docs/public/validation.md:15`: mismo UUID real.
  - `AGENTS.md:41-44`: "No commitear UUIDs reales ni detalles de hardware local si el repo es público." `SECURITY.md:17`: "hardware-configuration real y UUIDs se mantienen fuera del repo público".
  - `rg -n '[0-9a-f]{8}-...' README.md ... docs/public modules secrets` confirma las cinco apariciones públicas (más el placeholder `00000000-...` de `server-ci.nix:37`).
- **Impacto**: los UUID de disco/LUKS son identificadores estables del hardware local; su publicación contradice explícitamente la normativa del repositorio y facilita correlación/ingeniería social. Aunque no son claves privadas, el repo los trata como datos sensibles y `gitleaks` no detecta UUIDs.
- **Recomendación**: sustituir en todos los archivos públicos por placeholders (`/dev/mapper/luks-<swap>`, `/dev/mapper/luks-<root>`, `<uuid>`) y mantener el valor real solo en `modules/_hardware/enerbydev.nix` local/`skip-worktree` y `docs/internal`. Añadir una comprobación en `scripts/ci/check.sh` (p. ej. `rg` de UUIDs en `README.md`/`docs/public`/`modules/_hardware` contra una lista de placeholders) y documentar la regla en `CONTRIBUTING.md`.
- **`classify`**: `uuid_publico_violacion` = **0.95** (true).

### ALTA-02 — `server-secrets.nix` duplica la configuración de `secrets-sops.nix` y no importa el aspecto

- **Severidad**: Alta (arquitectura: doble fuente de verdad, "importar = habilitar" no autocontenido).
- **Evidencia**:
  - `modules/aspects/secrets-sops.nix:4-10` importa `inputs.sops-nix.nixosModules.sops` y define `sops.age.keyFile`, `age.generateKey = false`, `validateSopsFiles = true`.
  - `modules/aspects/server-secrets.nix:4-10` vuelve a importar el mismo módulo y repite exactamente `age.keyFile`, `age.generateKey`, `validateSopsFiles`; solo añade `defaultSopsFile` y `sops.secrets.*`.
  - `modules/hosts/enerbyserver.nix:18` importa `server-secrets`; `modules/hosts/enerbywork.nix:22` y `enerbyservice.nix:14` importan `secrets-sops`. Hoy no coinciden, por lo que no hay conflicto visible, pero cualquier cambio en la configuración común de sops en `secrets-sops.nix` no se propaga al servidor.
- **Impacto**: deriva silenciosa entre hosts, duplicación de configuración de seguridad y confusión sobre qué aspecto es la fuente de verdad de sops. Rompe la expectativa Dendritic de que importar un aspecto aporte la característica completa sin copiar su configuración.
- **Recomendación**: hacer que `server-secrets.nix` importe `config.flake.modules.nixos.secrets-sops` (con `{ config, inputs, ... }` en el módulo flake-parts) y añada únicamente `sops.defaultSopsFile` y los secretos del servidor. Alternativa válida: extraer `sops-core` compartido. Validar con `nix eval` y `nix flake check --no-build`.
- **`classify`**: `refactor_sops` = `importar_secrets_sops` **0.99** (conf 0.99).

### MEDIA-01 — Plantillas de hardware Btrfs duplicadas 4 veces y `hostPlatform` descentralizado

- **Severidad**: Media (mantenibilidad, escalabilidad).
- **Evidencia**:
  - `modules/_hardware/enerbypc.nix`, `enerbydev.nix`, `enerbywork.nix` y `enerbyserver.nix` tienen prácticamente el mismo bloque (systemd-boot, `fileSystems."/"`, `"/home"`, `"/nix"`, `"/boot"`, `swapDevices`, `boot.resumeDevice`) con solo comentarios distintos; `diff` estimado: líneas 11-59 casi idénticas (4 archivos, ~45 líneas repetidas cada uno).
  - `nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux"` aparece en las 5 plantillas (`enerbydev.nix:18`, `enerbypc.nix:17`, `enerbywork.nix:17`, `enerbyserver.nix:17`, `enerbyservice.nix:7`), aunque `modules/systems.nix:7` ya declara `systems = [ "x86_64-linux" ]` a nivel flake-parts. `hosts.nix:10-12` construye `nixosSystem` sin pasar esa plataforma, por lo que cada host depende implícitamente de que su `_hardware` la defina.
- **Impacto**: un cambio de esquema de almacenamiento/hibernación (subvolúmenes, opciones de montaje, kernelParams) obliga a editar 4 archivos y puede dejar hosts divergentes; un host nuevo sin `hostPlatform` falla en evaluación de forma no obvia; la opción `systems` de flake-parts no gobierna realmente las configuraciones NixOS.
- **Recomendación**: extraer un helper en `modules/_lib/` (excluido por `_`) o un módulo común de hardware Btrfs parametrizado por dispositivo/overrides (p. ej. `mk-btrfs-hardware.nix`), dejando cada `_hardware/<host>.nix` con los datos reales/placeholder y el override de arranque. Centralizar `nixpkgs.hostPlatform` en `hosts.nix` o en una opción `dendritic.hostPlatform`/`systems` consumida por los hosts, manteniendo `lib.mkDefault` para permitir override local.
- **`classify`**: relacionado con `mantenibilidad` 1.29/4 y `escalabilidad_multihost` 0.95/4.

### MEDIA-02 — `scripts/use-local-hardware.sh` y `skip-worktree`: mecanismo frágil y sin salvaguardas

- **Severidad**: Media (riesgo de publicación de hardware real, fricción de actualización y provisión).
- **Evidencia**:
  - `scripts/use-local-hardware.sh:12,32-36` copia el archivo origen sobre `modules/_hardware/<host>.nix` y marca `git update-index --skip-worktree`; no verifica que el origen no contenga UUIDs/claves, no valida que conserve `boot.resumeDevice`/`swapDevices`, no hace merge con la plantilla y no impide `git add -f` ni comprueba el estado de `skip-worktree`.
  - `docs/public/operations.md:7-10` propone `sudo cp hardware-configuration.nix /etc/nixos/modules/_hardware/<host>.nix` (sin script ni skip-worktree), lo que deja el hardware real como cambio tracked listo para commitear; además `nixos-generate-config --show-hardware-config` no garantiza por sí solo `boot.resumeDevice` que exige `power-hibernation.nix:9-13`.
  - `scripts/use-local-hardware.sh:14-20` hardcodea la lista de 5 hosts; un host nuevo no puede usarlo sin editar el script.
  - `git ls-files -v` no muestra `skip-worktree` en este worktree (correcto para la plantilla pública), pero el estado es local y no portable; `docs/internal/research/audit-requisitos.md:24` ya documentó el riesgo de fuga si se copia el árbol.
- **Impacto**: riesgo de commitear UUIDs reales o perder el resume device; `git pull`/`checkout`/`reset` con `skip-worktree` puede fallar o sobrescribir el hardware local de forma confusa; la provisión de un host nuevo puede fallar el assertion de `power-hibernation`.
- **Recomendación**: endurecer el script: validar host contra el manifiesto derivado del flake; rechazar origen con UUIDs reales o exigir `--allow-real-hardware`; comprobar/avisar si falta `boot.resumeDevice` o si `skip-worktree` no quedó activo; documentar el riesgo de `git pull` y añadir un check de CI que detecte UUIDs en `_hardware`/docs públicas; unificar `operations.md` con el script.
- **`classify`**: `skip_worktree_fragil` = **0.91** (true).

### MEDIA-03 — Inventario de hosts duplicado y hardcodeado en script, workflow y plantillas

- **Severidad**: Media (escalabilidad multi-host).
- **Evidencia**:
  - `scripts/use-local-hardware.sh:14-20` (`case "$host" in enerbypc|enerbydev|enerbywork|enerbyserver|enerbyservice)`).
  - `.github/workflows/host-build.yml:10-15` (choice `options` con los 5 nombres).
  - `.github/ISSUE_TEMPLATE/host_change.yml:10-15`, `bug_report.yml:15-20`, `feature_request.yml:25-32` (listas de hosts).
  - `README.md`, `docs/public/*.md`, `AGENTS.md:3-4` también enumeran los 5 hosts.
  - `modules/hosts.nix:8-13` deriva `nixosConfigurations` automáticamente de `config.dendritic.hosts`, y `scripts/ci/check.sh:15-17` evalúa todos los hosts sin lista fija: existe una fuente automática, pero las listas auxiliares no la consumen.
- **Impacto**: añadir un sexto host requiere editar al menos 6 sitios no relacionados; olvidar uno produce una UX rota (script rechaza host, workflow no lo ofrece, plantilla/issue incorrecta) sin que el CI lo detecte.
- **Recomendación**: derivar la lista de hosts de `config.dendritic.hosts`/`flake.nixosConfigurations` en un script Nix o `nix eval` (p. ej. `nix eval --json .#nixosConfigurations --apply builtins.attrNames`) y usarla en `use-local-hardware.sh` y en el workflow (o validar coherencia en `scripts/ci/check.sh`). Documentar que `host-build.yml` y plantillas deben actualizarse si se mantienen listas estáticas.
- **`classify`**: `fuente_inventario_hosts` = `derivar_de_flake` **0.99** (conf 0.99).

### MEDIA-04 — `virtualisation.docker.enable` + `checkReversePath = "loose"` duplicados en tres aspectos

- **Severidad**: Media (duplicación y deriva de red/contenedores).
- **Evidencia**:
  - `modules/aspects/dev-infra.nix:7-9`: `virtualisation.docker.enable = true;` y `networking.firewall.checkReversePath = "loose";`.
  - `modules/aspects/server-ci.nix:3-4`: mismas dos líneas.
  - `modules/aspects/edge-dokploy.nix:11-12`: mismas dos líneas.
- **Impacto**: si se ajusta el comportamiento de Docker/firewall (p. ej. una opción distinta de `checkReversePath` o una política de daemon), hay que recordar tres archivos y puede quedar un host con configuración distinta; además mezcla "habilitar contenedores" con "endurecer/relajar red" en aspectos de dominio distinto.
- **Recomendación**: crear un aspecto reutilizable `container-docker.nix` (o `docker.nix`) que encapsule `virtualisation.docker.enable` y la política de firewall asociada, e importarlo desde `dev-infra`, `server-ci` y `edge-dokploy`. Si la política de firewall debe variar por host, separar el flag de red en un aspecto explícito.
- **`classify`**: `duplicacion_docker_loose` = **0.83** (true).

### MEDIA-05 — Documentación de arquitectura y seguridad desactualizada

- **Severidad**: Media (mantenibilidad y confianza; induce a error a agentes y mantenedores).
- **Evidencia**:
  - `docs/public/architecture.md:42`: el diagrama mermaid muestra `H --> N["flake.modules.nixos.<host>"]` y `N --> C`, pero ese registro de hosts por `flake.modules.nixos.<host>` **ya no existe** (se eliminó el doble registro; `rg 'flake\.modules\.nixos\.host-' modules` no devuelve nada, y `modules/hosts/*.nix` solo asignan `dendritic.hosts.${hostName}`).
  - `SECURITY.md:25`: "`enerbydev`/`enerbypc`: LAN doméstica; Tailscale solo en dev." Sin embargo `tailscale` se importa en `hosts/enerbydev.nix`, `hosts/enerbywork.nix`, `hosts/enerbyserver.nix` y `hosts/enerbyservice.nix` (4 hosts); la propia tabla de `docs/public/hosts.md:8-11` confirma Tailscale en dev/work/server/service.
  - `docs/internal/research/audit-dendritic.md:14-22` sigue describiendo como hallazgos activos los aspectos duplicados (`dev-databases` dentro de `dev-architecture`, `dev-infra-packages` dentro de `dev-infra`), el doble registro `host-*` y el dominio `energyserver`, todos ya corregidos en `f7b79ac`; `docs/internal/research/audit-requisitos.md:22-24` también menciona módulos `work-secrets`/`service-secrets` inexistentes y un `.gitignore` antiguo que solo cubría `/secrets/*.dec.yaml`, aunque el `.gitignore` actual ya cubre `secrets/**/*.dec.*` (líneas 12-15); esas auditorías reflejan un estado anterior y deben marcarse como históricas.
- **Impacto**: un mantenedor o agente puede implementar cambios sobre mecanismos inexistentes, duplicar trabajo ya resuelto o confiar en una postura de red incorrecta (`SECURITY.md`). Degrada la trazabilidad de la documentación pública/interna.
- **Recomendación**: actualizar `docs/public/architecture.md` (mermaid sin `flake.modules.nixos.<host>`, reflejando `dendritic.hosts` → `nixosConfigurations`); corregir `SECURITY.md:25` a "Tailscale en dev/work/server/service, sin Tailscale en enerbypc"; marcar `audit-dendritic.md`/`audit-requisitos.md`/`audit-cicd.md` como históricos o anotar el commit/estado de resolución; añadir una nota de estado a `docs/internal/validation/README.md` si aplica.
- **`classify`**: `docs_arquitectura_obsoleta` = **0.96** (true).

### MEDIA-06 — Dependencias implícitas entre aspectos y acoplamiento por closure

- **Severidad**: Media (composición y reutilización; "importar = habilitar" no es autocontenido).
- **Evidencia**:
  - `modules/aspects/dev-infra.nix:13-16` y `modules/aspects/network-manager.nix:8` escriben `users.users.${userName}.extraGroups = ...` asumiendo que otro aspecto (`user-enerby.nix:12-19`) define el usuario.
  - `modules/aspects/server-nas.nix:3,8-9,27` usa `config.dendritic.userName` para directorios y Samba, asumiendo el usuario `enerby`/UID 1000 en `anonuid=1000` (`server-nas.nix:47`), sin importar `user-enerby`.
  - `modules/aspects/hardening-common.nix:12-17` configura `services.openssh.settings` sin importar `openssh.nix`; hoy solo lo importan `hardening-edge` (usado por `enerbyservice`, que sí importa `openssh`) y `hardening-workstation` (usado por `enerbywork`, que sí importa `openssh`).
  - `modules/aspects/server-secrets.nix:14-42` declara rutas `/run/secrets/server/grafana-*` y `harmonia-cache-key`/`forgejo-runner-token` que consumen `server-monitoring.nix:53-54` y `server-cache.nix:6`, sin importarlos ni verificar sus dueños/consumidores.
  - Los aspectos capturan `config.dendritic` e `inputs` del nivel flake-parts por closure (`modules/aspects/openssh.nix:1-13`, `user-enerby.nix:1-18`, `gaming-geforcenow.nix:1-4`, `secrets-sops.nix:1-4`, `server-secrets.nix:1-4`), en lugar de recibir esos valores como argumentos del módulo NixOS/HM; `options.dendritic.*` son opciones flake-parts, no opciones NixOS, por lo que no son configurables por host desde el sistema de módulos NixOS.
- **Impacto**: importar un aspecto de forma aislada puede dejar configuración incompleta o sin efecto (p. ej. `hardening-common` sin OpenSSH, `server-secrets` sin servicios); reutilizar un aspecto en otro contexto exige conocer esas precondiciones no declaradas; el closure dificulta tests/evaluación aislada.
- **Recomendación**: documentar las precondiciones en el encabezado de cada aspecto y/o modelar las dependencias con `imports = [ config.flake.modules.nixos.<dependencia> ]` cuando corresponda (p. ej. `hardening-common` importando `openssh` si es una política SSH, o separar un `ssh-hardening`), añadir assertions/opciones para el usuario; para secretos, declarar en `server-secrets` su relación con monitoring/cache o unificar consumidores. Evaluar si las opciones compartidas deben quedar en `options.dendritic` (decisión ya validada por `classify sin_special_args_ok = 0.71`) y documentar explícitamente que son globales de flake-parts.
- **`classify`**: `sin_special_args_ok` = **0.71**; `pureza_dendritic` 3.03/4.

### BAJA-01 — Puertos de firewall y datos operativos acoplados a los hosts

- **Severidad**: Baja (deuda de composición; riesgo operativo si cambia un puerto).
- **Evidencia**: `modules/hosts/enerbypc.nix:27` y `modules/hosts/enerbydev.nix:34` añaden `networking.firewall.allowedTCPPorts = [ 22 ]` mientras `modules/aspects/openssh.nix:6` fija `openFirewall = false`; `modules/hosts/enerbyserver.nix:29-35` declara `lan0` y `allowedTCPPorts = [ ]` con SSH en `lan0`, y los aspectos `server-*` abren sus puertos en `lan0` (`server-nas.nix:60-77`, `server-ci.nix:63`, `server-cache.nix:19`, `server-monitoring.nix:32-35`); `server-nas.nix:41-49` deja la subred NFS `192.168.0.0/16` como placeholder y `hosts/enerbyserver.nix:34` el nombre lógico `lan0`.
- **Impacto**: el conocimiento del puerto SSH vive en el host (no en el aspecto) y debe repetirse; si se renombra la NIC del servidor o se cambia un puerto de un servicio hay que editar dos lugares. Es un acoplamiento aceptable en composición por host, pero conviene hacerlo explícito.
- **Recomendación**: considerar un aspecto `firewall-ssh-lan`/opción de política por host o documentar claramente en `openssh.nix` que el host debe abrir el 22; validar en provisión que `lan0` y la subred NFS correspondan a la NIC/red real (ya está en runbook interno `pending-and-risks.md:9`).
- **`classify`**: no se preguntó directamente; se relaciona con `mantenibilidad` 1.29/4.

### BAJA-02 — Agrupación de características y bootstrap imperativo en `edge-dokploy`

- **Severidad**: Baja/Info (pureza "un archivo = una característica" y modelo declarativo).
- **Evidencia**:
  - `modules/aspects/server-monitoring.nix` (153 líneas) define en un solo archivo Prometheus, node_exporter, Grafana, Loki y Alloy (5 servicios).
  - `modules/aspects/home/dev-cli.nix` agrupa `gh`, `worktrunk` y 16 paquetes CLI; `modules/aspects/edge-dokploy.nix` (85 líneas) combina Docker, `dokploy-bootstrap` y `dokploy-firewall-guard`.
  - `edge-dokploy.nix:5-9,44-52` descarga el instalador oficial con `pkgs.fetchurl` y lo ejecuta en tiempo de arranque con `bash` como root y red; el hash está pineado y el runbook lo documenta como híbrido (`docs/public/operations.md:88-103`), pero escapa del modelo declarativo NixOS.
- **Impacto**: si se necesita un subconjunto (p. ej. solo Loki o solo `gh`), no puede importarse de forma granular sin tocar el archivo; el bootstrap runtime introduce dependencia de red/script de terceros en boot (mitigado por hash y oneshot idempotente).
- **Recomendación**: valorar dividir `server-monitoring` en aspectos por servicio o dejar explícito que es un "stack" atómico; separar `dev-cli` en `gh`/`worktrunk`/`dev-tools` si se prevé reutilización; mantener `edge-dokploy` cohesionado pero documentar el riesgo de supply-chain y el requisito de red en arranque.
- **`classify`**: no hay pregunta específica; `pureza_dendritic` 3.03/4 y `pureza_autoimport` 0.92.

### BAJA-03 — `statix check` reporta 13 warnings `repeated_keys` y no está integrado como gate de CI

- **Severidad**: Baja (estilo; no afecta evaluación).
- **Evidencia**: `statix check modules` (binario de `/nix/store/h5021...-statix-0.6.0-unstable-2026-11-20/bin/statix`) termina con 13 `[repeated_keys] Warning: Avoid repeated keys in attribute sets`, p. ej. `modules/aspects/server-monitoring.nix:3/24/37`, `modules/aspects/desktop-cosmic.nix:3/4/6`, `modules/aspects/gaming-steam.nix:3/8/9`, y las plantillas `_hardware`; sin embargo `nix fmt -- --ci` (treefmt con `statix.enable = true`) pasa con 0 cambios, porque treefmt ejecuta el formateador/fixer y no falla por warnings de `statix check`. `scripts/ci/check.sh` no ejecuta `statix check` ni `deadnix` como gate (solo `nix fmt -- --ci`).
- **Impacto**: deuda de estilo no visible en CI; los `repeated_keys` en Nix son válidos y suelen ser falsos positivos de anidamiento (`services.prometheus = {...}; services.prometheus.exporters... = ...`), pero el ruido reduce la señal de `statix`.
- **Recomendación**: decidir explícitamente si se normaliza el estilo para eliminar los warnings o se silencia/ignora `repeated_keys` en configuración de statix; si se quiere calidad sostenida, añadir `statix check` con umbral/allowlist y `deadnix` al script de CI.
- **`classify`**: no preguntado; evidencia de comando.

### BAJA-04 — Duplicación latente de paquetes Home Manager y otros detalles menores

- **Severidad**: Baja/Info.
- **Evidencia**:
  - `modules/aspects/home/multimedia-apps.nix:9-12,18` repite `gimp`, `krita`, `inkscape`, `blender` de `home/dev-design-apps.nix:4-7` y `libreoffice` de `home/work-apps.nix:4`; no coexisten hoy en un mismo host (`enerbypc` usa multimedia, `enerbydev` design, `enerbywork` work-apps), pero si se combinan se duplican en `home.packages` (Nix deduplica el store, pero es ruido de composición).
  - `modules/dev/formatter.nix:13-16` excluye `modules/_hardware/*` del formateador; hoy las plantillas están formateadas, pero pueden quedar fuera de `nix fmt` en el futuro.
  - `flake.lock:60-74` incluye `nix-flatpak` sin `inputs.nixpkgs.follows = "nixpkgs"` (el lock actual no le asigna inputs, por lo que no hay duplicación efectiva de nixpkgs; es una inconsistencia menor de higiene respecto a los demás inputs, que sí siguen nixpkgs).
  - `flake.nix:34` provoca el warning conocido `unknown flake output 'modules'` en `nix flake check` (documentado en `README.md:138` y `docs/internal/validation/README.md:10`).
- **Impacto**: bajo; es deuda de limpieza y consistencia.
- **Recomendación**: extraer una lista común de apps de diseño si se combinan perfiles; documentar/justificar la exclusión de `_hardware` en formatter (por `skip-worktree`); revisar si `nix-flatpak` declara inputs y, si aplica, añadir `follows`; mantener el warning documentado.
- **`classify`**: no preguntado.

### Info — Aspectos verificados sin hallazgo

- **Auto-import y composición**: `flake.nix:34` usa `inputs.flake-parts.lib.mkFlake { inherit inputs; } (inputs.import-tree ./modules)`; `modules/systems.nix` importa `flake-parts.flakeModules.modules` y limita `systems`; `modules/options.nix` declara `dendritic.{userName,userDescription,sshAuthorizedKeys,hosts}`; `modules/hosts.nix` mapea `dendritic.hosts` a `flake.nixosConfigurations`.
- **Sin `specialArgs`**: `rg 'specialArgs|extraSpecialArgs'` no encuentra código Nix (solo documentación).
- **Sin `mkEnableOption`**: `rg 'mkEnableOption' modules` no encuentra nada; importar el aspecto en el host es la habilitación.
- **Sin doble registro**: no existe `flake.modules.nixos.host-*`; los 5 hosts solo registran `dendritic.hosts.<host>`.
- **Opciones usadas**: `dendritic.userName` se usa en hosts/aspectos/home; `userDescription` y `sshAuthorizedKeys` en `user-enerby.nix`; `hosts` en `hosts.nix`; no hay opciones muertas detectadas.
- **Aspectos usados**: los 36 aspectos NixOS y 11 de Home Manager están importados por algún host o por otro aspecto (`hardening-common` vía `hardening-edge`/`hardening-workstation`; `user-base`/`zsh`/`cli-core`/`ai-agents` vía `user-enerby`; `gui-apps`, `dev-design-apps`, `dev-cli`, `gaming-*`, `multimedia-apps`, `work-apps` vía hosts).
- **Nombres de aspectos**: todos los `flake.modules.nixos.<nombre>`/`homeManager.<nombre>` coinciden con el basename del archivo (verificado por extracción `rg`), aunque no existe check automático que lo garantice.
- **Evaluación/validación**: los 5 hosts evalúan; `nix flake check --no-build` pasa; `nix fmt -- --ci` pasa; `deadnix` sin hallazgos.
- **Secretos**: los archivos rastreados en `secrets/` están cifrados con sops (cabeceras `ENC[AES256_GCM,...]`); no se observaron claves privadas ni secretos en claro en el árbol rastreado; `.gitignore:12-15` cubre `secrets/**/*.dec.*`.
- **`docs/internal/decisions/classify/`**: los archivos `*-output.json` previos existen con tamaño 0 según `wc -l` (sin salto de línea final) pero contienen JSON válido; no son hallazgo.

## Matriz de riesgos

| Risk ID / riesgo | Probabilidad | Impacto | Exposición | Mitigación recomendada |
|---|---|---|---|---|
| Fuga de UUID/hardware real en repo público (`ALTA-01`) | Alta (evidencia actual, `classify` 0.95) | Medio-Alto (política, privacidad) | Alta | Sanitizar docs públicas y añadir check de UUIDs en CI (P0) |
| Deriva de configuración sops entre server y work/service (`ALTA-02`) | Media-Alta (duplicación actual; `classify` 0.99) | Medio (secretos/operación) | Alta | `server-secrets` importa `secrets-sops` (P0/P1) |
| Pérdida/fuga de hardware local por `skip-worktree` (`MEDIA-02`) | Media (`classify` 0.91) | Alto (hardware real, arranque) | Media | Validaciones en script + guía de `git pull` + check CI (P1) |
| Deriva al añadir/cambiar host (`MEDIA-01`, `MEDIA-03`) | Alta (`classify` escalabilidad 0.95) | Medio | Alta | Helper hardware común + manifiesto único de hosts (P1) |
| Inconsistencia Docker/firewall entre aspectos (`MEDIA-04`) | Media (`classify` 0.83) | Medio (red/contenedores) | Media | Aspecto `container-docker` (P1) |
| Documentación engañosa sobre arquitectura/Tailscale (`MEDIA-05`) | Alta (`classify` 0.96) | Medio | Alta | Actualizar docs y marcar auditorías históricas (P1) |
| Dependencias implícitas entre aspectos (`MEDIA-06`) | Media | Medio | Media | Declarar imports/assertions/documentar (P2) |
| Deriva de puertos/firewall/NIC del servidor (`BAJA-01`) | Media | Medio (servicios inaccesibles) | Media | Documentar/centralizar y validar en provisión (P2) |
| Bootstrap imperativo Dokploy/red en boot (`BAJA-02`) | Baja-Media | Medio (supply-chain/red) | Baja-Media | Mantener hash pinado, documentar y monitorizar release (P2) |
| Ruido `statix`/formato `_hardware` (`BAJA-03`, `BAJA-04`) | Alta (evidencia) | Bajo | Baja | Decidir política de lint y formateo (P3) |

## Recomendaciones priorizadas

1. **P0 — Sanitizar hardware real en la documentación pública**: eliminar el UUID real de `README.md:23`, `docs/public/storage-hibernation.md:14,42,45` y `docs/public/validation.md:15`; usar placeholders. Añadir a `scripts/ci/check.sh` una comprobación que falle si aparecen UUIDs en `README.md`, `docs/public`, `modules/_hardware` o `docs/internal` fuera de las excepciones documentadas.
2. **P0 — Eliminar la duplicación de sops**: refactorizar `modules/aspects/server-secrets.nix` para importar `config.flake.modules.nixos.secrets-sops` y conservar solo `defaultSopsFile`/secretos; validar los 5 hosts con `nix eval` y `nix flake check --no-build`.
3. **P1 — Centralizar el inventario de hosts y el hardware**: añadir un manifiesto/opción de hosts o derivar listas de `dendritic.hosts`; hacer que `scripts/use-local-hardware.sh`, `.github/workflows/host-build.yml` y plantillas lo consuman o validen coherencia en CI; extraer helper común para las 4 plantillas Btrfs y centralizar `hostPlatform`.
4. **P1 — Endurecer el flujo de hardware local**: validaciones de UUIDs, merge/aviso de `boot.resumeDevice`, manejo de `skip-worktree`, y unificar `docs/public/operations.md` con `scripts/use-local-hardware.sh`.
5. **P1 — Extraer `container-docker`** (o separar la política de red) para eliminar la triple duplicación `virtualisation.docker.enable`/`checkReversePath = "loose"`.
6. **P1 — Actualizar documentación**: corregir el diagrama de `docs/public/architecture.md`, la afirmación de Tailscale en `SECURITY.md`, y marcar/actualizar las auditorías internas obsoletas.
7. **P2 — Reducir acoplamientos implícitos**: documentar precondiciones de aspectos (usuario, openssh, secretos), considerar imports explícitos/assertions y evaluar la granularidad de `server-monitoring`, `dev-cli` y `edge-dokploy`.
8. **P2/P3 — Calidad y casa limpia**: decidir política de `statix`/`deadnix` en CI, revisar duplicación latente de paquetes HM y la exclusión de `_hardware` en formatter; mantener documentado el warning de `flake.modules`.
9. **Validación tras cambios**: ejecutar `nix fmt -- --ci`, `nix flake check --no-build`, y evaluación de los 5 hosts; para cambios de host, construir el afectado en ventana adecuada; no ejecutar `switch` sin intención explícita.

## Conclusión

El repositorio **cumple el núcleo del patrón Dendritic** (auto-import con `import-tree`, aspectos exportados en `flake.modules`, hosts compuestos por nombre, sin `specialArgs`, sin doble registro, sin `mkEnableOption`, opciones propias usadas) y su configuración evalúa y pasa los chequeos básicos en los cinco hosts. La puntuación de `classify` para pureza Dendritic es **3.03/4 (Alta)**, pero la **mantenibilidad (1.29/4)** y la **escalabilidad multi-host (0.95/4)** quedan penalizadas por duplicaciones concretas (sops, Docker/firewall, plantillas Btrfs, listas de hosts) y por documentación desactualizada. El hallazgo más urgente es la publicación del UUID real de hardware local en documentación pública, que contradice la política del propio repositorio y debe corregirse antes de cualquier nueva publicación o provisión. Corregidos los puntos P0/P1, la base Dendritic es adecuada para seguir creciendo en hosts y aspectos; las mejoras P2/P3 son de saneamiento y no bloquean el funcionamiento actual.

## Evidencia cruda de esta auditoría

- `audits/classify/ds-tr-1-arch-input.json`
- `audits/classify/ds-tr-1-arch-output.json`
- Salida de `nix flake check --no-build --offline`: `all checks passed!` (warning `unknown flake output 'modules'`).
- Salida de `nix fmt -- --ci`: `formatted 59 files (0 changed)`.
- `drvPath` de los 5 hosts listados en la sección de evaluación.
- Sin cambios en archivos Nix, scripts, documentación de submódulos ni secretos; solo se añadieron los archivos de auditoría bajo `audits/`.
