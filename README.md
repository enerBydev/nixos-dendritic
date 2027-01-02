# NixOS Dendritic — infraestructura multi-host

Configuración **NixOS 26.11** en patrón **Dendritic** (`flake-parts` + `import-tree` + Home Manager embebido) para cinco hosts y un usuario interactivo (`enerby`). Repositorio público: sin secretos en claro, sin claves privadas y con hardware real fuera de git.

> **Estado:** los 5 hosts evalúan (`drvPath`), `nix flake check --no-build` pasa, `nix fmt -- --ci` pasa, el CI local (`./scripts/ci/check.sh`) pasa y el CI remoto de GitHub Actions está verificado (2026-12-31 UTC: PR #124, push a `dev` `943d50e`, `workflow_dispatch` y `Host Build (manual)` sobre `enerbyservice`; ver [docs/public/validation.md](docs/public/validation.md#github-actions-remoto-2026-12-31-utc)). El repositorio está publicado en GitHub (`enerBydev/nixos-dendritic`) con `main`, `dev` y `qa/staging` protegidas por rulesets por rama y verificadas (protección clásica retirada; métodos de merge impuestos por ruleset y sin bypass admin; #33); los repositorios de documentación tienen CI propio `Docs CI` (`docs-validate`) y `docs-public` está protegido con el ruleset `proteccion-docs-main` (merge commit y check strict; `docs-internal` mantiene la limitación del plan gratuito HTTP 403 documentada; #39). La release `v0.1.0` ya tiene GitHub Release publicado (2027-01-01 UTC, tag `v0.1.0` → `f7b79ac`, notas consolidadas en `CHANGELOG.md`) y `sync-main-to-dev.yml` se disparó por `release: published` (run `53070192671`, `success`, sin PR porque `dev` ya contiene el tag; ver [docs/public/validation.md](docs/public/validation.md#remediación-issue-31--f-05--release-v010-y-changelog-2027-01-01-utc)). La ejecución end-to-end de `release-please` en futuras releases, el back-merge real/hotfix y la validación remota del workflow nuevo en `main` (`push` a `main`/release tras la promoción) siguen pendientes (issue #32 resuelto en `dev`, incluidas pruebas locales de no-op/hotfix/conflicto/limpieza y dos `workflow_dispatch` remotos success no-op; pendiente promoción `dev → main`; ver [docs/public/validation.md](docs/public/validation.md#remediación-issue-32--f-06--back-merge-maindev-y-hotfix-2027-01-01-utc)). Ver [Configuración remota](#configuración-remota).

## Hosts

| Host | Perfil | DE | Red | Aspectos diferenciales |
|---|---|---|---|---|
| `enerbypc` | PC personal: ocio, multimedia, navegador, gaming, compras; sin desarrollo pesado | COSMIC | LAN doméstica | Steam + extest + protontricks, GameMode, Gamescope, **GeForceNOW (Flatpak oficial vía `nix-flatpak`)**, OBS, Firefox, Thunderbird, apps multimedia/gaming (HM); `hardening-common` (fail2ban, AppArmor + `apparmor-profiles`, auditd, sysctl y límites SSH) con firewall LAN intacto; Btrfs + swap + hibernación |
| `enerbydev` | Dev Lab híbrido: I+D, diseño, programación, arquitectura e ingeniería IT | COSMIC | LAN / Tailscale | Rust, Node/pnpm/bun/Nuxt/TS/Vue, .NET 10/ASP.NET, Java/Maven/Gradle, Python/uv, C/C++, Docker + libvirt, DB/API, diseño y arquitectura; **git + `gh` + worktrunk (`wt`)** con integración Claude Code; `hardening-common` (fail2ban, AppArmor + `apparmor-profiles`, auditd, sysctl y límites SSH) con firewall LAN/Tailscale intacto; Btrfs + swap + hibernación |
| `enerbywork` | Workstation de producción/cliente: productividad IT/ofimática y apps GUI de escritorio (Sublime Text, Obsidian), sin toolchains de desarrollo, gaming ni multimedia pesado; hardened, secretos aislados | COSMIC | LAN / Tailscale estricta (SSH sólo Tailscale, firewall cerrado sin TCP/UDP, mDNS/Avahi desactivado) | Firefox ESR con políticas, Thunderbird, LibreOffice, KeePassXC, `hardening-workstation` → `hardening-common` (AppArmor + `apparmor-profiles`, auditd, fail2ban, sysctl y límites SSH), sops-nix work-only. **Sin toolchains**; Btrfs + swap + hibernación |
| `enerbyserver` | Servidor interno homelab: monitoreo, NAS, caché binaria, CI local; cero puertos a internet | Headless | LAN sólo SSH/NAS/Harmonia (`dendritic.lanInterface`, placeholder `lan0`) / Tailscale (paneles internos sólo Tailscale/loopback) | Prometheus + Grafana + Loki + Alloy, Samba + NFS, Harmonia, Forgejo + forgejo-runner, `hardening-common` (fail2ban, AppArmor + `apparmor-profiles`, auditd, sysctl y límites SSH), sops-nix; Btrfs + swap LUKS + hibernación opcional |
| `enerbyservice` | VPS / edge público: productos, APIs, sitios web; Dokploy + Traefik | Headless | IP pública: firewall 80/443 TCP + 443 UDP; SSH sólo por Tailscale | Docker + bootstrap Dokploy v0.31.13, guard raw para puerto 3000, `hardening-edge` → `hardening-common` (AppArmor + `apparmor-profiles`, auditd, fail2ban, sysctl y límites SSH), sops-nix; plantilla ext4 sin hibernación (VPS) |

**Política firewall/mDNS**: `enerbywork` no abre puertos TCP/UDP en LAN/WAN y desactiva Avahi/mDNS (`services.avahi.enable = false`, `openFirewall = false`), con SSH sólo por `tailscale0`. `enerbyservice` expone sólo 80/443 TCP + 443 UDP al público (Traefik/Dokploy) y administra SSH por `tailscale0`, sin 22 público. `enerbyserver` sólo abre en LAN SSH (22), Harmonia (5000) y NAS/Samba/NFS; Forgejo (3000), Grafana (3001), Prometheus (9090) y Loki (3100) quedan sólo por `tailscale0` (trusted, cifrado WireGuard) y loopback, con NFS restringido a `dendritic.lanSubnet`. `enerbypc` y `enerbydev` (perfil doméstico/dev) mantienen Avahi/mDNS de COSMIC con UDP/5353 abierto en LAN (`services.avahi.openFirewall = true`) para descubrimiento de dispositivos.

**Hardening común (5 hosts)**: los cinco hosts importan `hardening-common` (directamente `enerbypc`, `enerbydev` y `enerbyserver`; vía `hardening-workstation` en `enerbywork` y vía `hardening-edge` en `enerbyservice`): `fail2ban`, AppArmor + `apparmor-profiles`, `auditd`, sysctl endurecido (`kernel.kptr_restrict=2`, `kernel.dmesg_restrict=1`, `kernel.unprivileged_bpf_disabled=1`, `kernel.yama.ptrace_scope=1`, `kernel.randomize_va_space=2`, `fs.protected_hardlinks`/`symlinks=1`, etc.) y límites SSH (`MaxAuthTries=3`, `LoginGraceTime=30`, `ClientAliveInterval=300`, `ClientAliveCountMax=2`) sin duplicar puertos ni `AllowUsers`. El aspecto no añade reglas de firewall: `enerbypc` conserva TCP 22 + UDP 5353/trusted `lo`; `enerbydev` TCP 22 + UDP 5353/41641/trusted `tailscale0`+`lo`; work/server/service mantienen su política. `scripts/ci/check-hardening-coverage.sh` (sección 14 de `check.sh`) evalúa los 5 hosts y falla ante regresiones de hardening o de firewall.

**Usuario:** un solo `enerby` (UID 1000) en los cinco hosts; root y usuarios de servicio los gestiona NixOS. No se crean usuarios humanos por host: el aislamiento real es por máquina, secretos sops por host y firewall. Decisión `classify`: `unico_enerby` 1.00.

**Herramientas comunes a los 5 hosts** (Home Manager): zsh (autosuggestions, syntax-highlighting, historial 100k; `compinit` único en Home Manager con `enableCompletion = true` y `enableGlobalCompInit = false` en NixOS, conservando `fpath` y carapace), starship, zoxide, fzf, broot, atuin, yazi, carapace, direnv + nix-direnv, opencode, claude-code (`programs.claude-code.enable`), git. **GUI sólo en los 3 COSMIC**: `sublime4` y `obsidian` (unfree, vía `gui-apps`). `claude-code` es unfree → `allowUnfree = true` común. **Solo en `enerbydev`**: `gh` vía `programs.gh.enable` (GitHub con credential helper) y **worktrunk (`wt`)** vía `programs.worktrunk.enable` 0.83.0 con integración zsh y Claude Code (`claudeCodeIntegration.enable = true`: hooks de worktree, actividad, statusline y skill `/wt-switch-create`).

**Git**: `user-base.nix` declara `programs.git.settings` con `user.name = "Rene Mendoza"`, `user.email = "admin@enerby.dev"` e `init.defaultBranch = "main"` (se escribe en `~/.config/git/config`). El repo `/etc/nixos` conserva además su configuración local en `.git/config` (`user.name`, `user.email`, `commit.gpgsign=false`, remotos y submódulos), que tiene prioridad en ese repo.

**Almacenamiento/hibernación**: aspectos `filesystem-btrfs` (`services.btrfs.autoScrub` mensual) y `power-hibernation` (exige `boot.resumeDevice`); las plantillas de `enerbypc`, `enerbydev`, `enerbywork` y `enerbyserver` usan Btrfs + swap LUKS + `boot.resumeDevice` con placeholder `/dev/mapper/luks-<uuid-swap>`, y el hardware local de cada host define el mapper real (fuera de git). Ver [docs/public/storage-hibernation.md](docs/public/storage-hibernation.md).

**Bienvenida SSH dinámica:** cada host genera un paquete `ssh-welcome` con su perfil/rol/red; `zsh` lo ejecuta sólo si `$SSH_CONNECTION` está definido y con guard `SSH_WELCOME_SHOWN`. Ver [docs/public/tools.md](docs/public/tools.md).

## Arquitectura Dendritic

```text
flake.nix
  └─ flake-parts.lib.mkFlake { inherit inputs; } (import-tree ./modules)
       ├─ options.nix          dendritic.{userName,userDescription,sshAuthorizedKeys,lanInterface,hosts}
       ├─ systems.nix          flake-parts.flakeModules.modules + systems=[x86_64-linux]
       ├─ hosts.nix            dendritic.hosts -> flake.nixosConfigurations
       ├─ hosts/<host>.nix     composición del host, hardware, bienvenida SSH
       ├─ aspects/*.nix        flake.modules.nixos.<aspecto>
       ├─ aspects/home/*.nix   flake.modules.homeManager.<aspecto>
       ├─ _hardware/*.nix      hardware por host (ignorado por import-tree)
       ├─ _lib/                mk-ssh-welcome.nix
       └─ dev/                 formatter.nix, devshell.nix
```

- Cada archivo bajo `modules/` (salvo `/_`) es un módulo de flake-parts auto-importado; un archivo = una característica.
- Los hosts componen aspectos **por nombre** (`imports = with config.flake.modules.nixos; [ ... ];`).
- Sin `specialArgs`: valores compartidos vía `options.dendritic.*` y `let` bindings.
- Importar un aspecto = habilitar la característica; sin `mkEnableOption` en aspectos.
- `hardware.nix` real no se publica: plantillas genéricas en `modules/_hardware/` y script `scripts/use-local-hardware.sh` para usar hardware real localmente con `git update-index --skip-worktree`.
- Inputs del flake: `nixpkgs`, `flake-parts`, `import-tree`, `home-manager`, `treefmt-nix`, `sops-nix` y `nix-flatpak` (Flatpak declarativo para GeForceNOW en `enerbypc`).
- Secretos con `sops-nix` + `age` por host en `secrets/<host>/` (reglas previstas en `.sops.yaml`; actualmente solo existe `secrets/server/example.yaml` y `secrets/work/`/`secrets/service/` aún no tienen archivos); claves privadas fuera del repo (`/var/lib/sops-nix/key.txt`). Ver [docs/public/secrets.md](docs/public/secrets.md).

## Inicio rápido

```bash
git clone git@github.com:enerBydev/nixos-dendritic.git   # o HTTPS
cd nixos-dendritic
nix develop
./scripts/ci/check.sh
```

Evaluar/construir:

```bash
for h in enerbypc enerbydev enerbywork enerbyserver enerbyservice; do
  nix eval --raw ".#nixosConfigurations.$h.config.system.build.toplevel.drvPath"
  echo
done
sudo nixos-rebuild build --flake .#enerbydev
```

### Hardware local

Para **instalar un host nuevo desde ISO/minimal** el flujo completo (montar en `/mnt`, clonar en `/mnt/etc/nixos`, `nixos-generate-config --root /mnt`, fusionar e instalar el hardware con `scripts/use-local-hardware.sh`, `sudo nixos-install --flake /mnt/etc/nixos#<host>` y `sudo nixos-enter --root /mnt -c 'passwd enerby'`) está en [docs/public/operations.md](docs/public/operations.md#1-provisionar-un-host-nuevo-y-hardware-local). `nixos-rebuild switch --flake /etc/nixos#<host>` se usa solo para actualizar un host ya instalado, nunca desde el live para instalar en `/mnt`.

En un host ya instalado, para actualizar el hardware local:

```bash
sudo nixos-generate-config --show-hardware-config > /tmp/hardware.nix
# Revisar y fusionar boot/LUKS/swap/resumeDevice si aplica; luego:
./scripts/use-local-hardware.sh --allow-real-hardware enerbydev /tmp/hardware.nix
```

`use-local-hardware.sh` valida el host contra el flake, avisa si falta `boot.resumeDevice` y copia el archivo a `modules/_hardware/<host>.nix` marcándolo `skip-worktree` para que el commit público siga teniendo la plantilla. `--allow-real-hardware` confirma que el hardware con UUIDs reales no se commiteará (nunca uses `git add -f`); para el runbook completo de provisión, respaldo/restauración antes de `git pull` o `git merge` y vuelta a la plantilla pública, ver [docs/public/operations.md](docs/public/operations.md#1-provisionar-un-host-nuevo-y-hardware-local). En el repo actual, `enerbydev` ya usa localmente su hardware real (no está en el commit).

**Contraseña de `enerby`:** el repo no almacena contraseña ni hash; tras `nixos-install` y antes del primer arranque ejecuta `sudo nixos-enter --root /mnt -c 'passwd enerby'` (o `passwd enerby` como root en consola) y verifica que `/etc/shadow` tiene hash. Ver [Bootstrap de contraseña de enerby](docs/public/operations.md#bootstrap-de-contraseña-de-enerby).

## Ramas, CI/CD y versionado

```text
feature/*, fix/*, docs/*, style/*, refactor/*, perf/*, test/*, build/*, ci/*, chore/*,
experiment/*, dependabot/* y sync/main-to-dev-* ──PR──▶ dev
dev ──PR──▶ qa/staging (QA temporal) ──PR──▶ main (estable)
hotfix/* ──PR──▶ main ──back-merge──▶ dev
release-please--branches--main* ──PR──▶ main
```

- `main`, `dev` y `qa/staging` protegidas por rulesets de repositorio activos (`proteccion-main`, `proteccion-dev`, `proteccion-qa-staging`) y verificadas: PR obligatorio, checks strict `nix-validate`/`pr-policy` (GitHub Actions, `integration_id=15368`), conversaciones resueltas, 0 revisiones, sin force-push (`non_fast_forward`), `bypass_actors=[]` sin bypass admin y método de merge impuesto técnicamente (`main`/`qa/staging`: merge commit; `dev`: squash); `main`/`dev` sin borrado (`deletion`) y `qa/staging` temporal con borrado permitido (sin regla `deletion`) tras promover a `main`; al recrearla se reejecuta el script. La protección clásica antigua está retirada (404). `scripts/github/configure-branch-protection.sh` es idempotente, verifica los rulesets activos antes de retirar la clásica y verifica settings, labels, rulesets y las tres ramas. La topología de ramas se valida en CI con `scripts/ci/check-branch-policy.sh` (`pr-policy.yml`): hacia `dev` se permiten `feature|fix|docs|style|refactor|perf|test|build|ci|chore|experiment|dependabot/*` y `sync/main-to-dev-*`; `qa/staging` solo recibe `dev`; `main` solo recibe `qa/staging`, `hotfix/*` o `release-please--branches--main*`.
- Repositorios de documentación: `docs/public` tiene CI propio `Docs CI` (`.github/workflows/ci.yml`, job `docs-validate`, `scripts/check-docs.py`: enlaces/anclas, CODEOWNERS y guard de UUIDs/rutas `/dev/dm-N`) y la rama `main` protegida por el ruleset `proteccion-docs-main` (id `31026977`: PR obligatorio, merge commit, `deletion`/`non_fast_forward`, `bypass_actors=[]` y check strict `docs-validate` de GitHub Actions `15368`; `protected=true`, clásica 404), aplicado y verificado con `./scripts/github/configure-docs-protection.sh enerBydev/nixos-dendritic-docs-public` (idempotente; dos ejecuciones `rc=0`). `docs/internal` usa el mismo CI con `--private`; su branch protection está limitada por el plan gratuito de GitHub (HTTP 403 en rulesets/protección, `protected=false`) y se complementa con repo privado, CODEOWNERS, CI y revisión en el repo principal. Ver `docs/public/ci-cd.md`.
- Workflows: `ci.yml` (inicializa solo el submódulo público `docs/public` por HTTPS con `git submodule update --init --depth 1 docs/public`, mantiene `persist-credentials: false` y no clona `docs/internal`; después ejecuta Nix + treefmt + flake check + eval 5 hosts + check de configuración release-please + configuración CI/CODEOWNERS/pins SHA/JSON release + gitleaks git en worktrees vía `git rev-parse --is-inside-work-tree` + actionlint + yamllint + shellcheck + cobertura de hardening común/firewall (`scripts/ci/check-hardening-coverage.sh`, sección 14) + check del runbook de provisión + check del runbook de admin de Forgejo + check de zsh/compinit único (`scripts/ci/check-zsh-compinit.sh`, sección 27) + check de comandos `wt` documentados/smoke test de worktrunk 0.83.0 (`scripts/ci/check-wt-docs.sh`, sección 28; `worktrunk` y `zsh` incluidos en el devShell)), `pr-policy.yml` (topología + Conventional Commits), `host-build.yml` (build manual de un host), `release-please.yml`, `sync-main-to-dev.yml`, `update-flake-lock.yml` (semanal + manual: `nix flake update` y PR a `dev` con `RELEASE_PLEASE_TOKEN`, sin push directo a `dev`; lógica en `scripts/github/update-flake-lock.sh`). `dependabot.yml` actualiza semanalmente hacia `dev` las GitHub Actions y el submódulo `docs/public` (`gitsubmodule`; `docs/internal` se ignora por ser privado de una cuenta personal sin acceso de Dependabot). Cadena de suministro aplicada y verificada con `scripts/github/configure-supply-chain.sh` (idempotente): Dependabot alerts y security updates, secret scanning + push protection, Actions con `allowed_actions=selected` y `sha_pinning_required=true`, allowlist explícita (`actions/checkout@*`, `DeterminateSystems/nix-installer-action@*`, `googleapis/release-please-action@*`; `verified_allowed=false`) y todos los `uses:` pineados por SHA; `non_provider_patterns`/`validity_checks` quedan en `disabled` porque la API de GitHub acepta el PATCH pero no los aplica en este repo personal (documentado; requiere UI/entitlement). `sync-main-to-dev.yml` se dispara con `release: published`, `push` a `main` (back-merge de hotfix) y `workflow_dispatch` con `release_tag` opcional (vacío = `main` actual); delega en `scripts/github/sync-main-to-dev.sh`, no-op si el objetivo ya es ancestro de `dev`, abre PR de back-merge si no hay conflictos, y ante conflictos falla sin rama vacía con job summary e issue `ci`; limpia ramas `sync/*` fusionadas sin PR abierto. Probado localmente (45/45); el step `Checkout` usa `ref: ${{ github.event_name == 'workflow_dispatch' && github.ref || 'main' }}` para probar la rama despachada y mantener `main` en push/release; en remoto el dispatch `53078271675` (con `release_tag=v0.1.0`) y `53078394482` (sin tag) desde `issue/32/dev` terminaron success no-op (`dev ya contiene v0.1.0` / `dev ya contiene main@f7b79aca2b0f`), tras el antecedente fallido `53075450700` por checkout de `main` sin script; el trigger `release: published` de #31 (run `53070192671`) se verificó con el workflow antiguo por la ruta de ancestro. El CI remoto post-settings de #34 (run `53088718743` sobre `dev` `aed4782`) terminó success con la allowlist y SHA pinning activos.
- Versionado: `release-please` (`release-type: simple`, `version.txt` como fuente de versión, manifiesto `.release-please-manifest.json` en `0.1.0`, `CHANGELOG.md`, tags `vX.Y.Z`); `scripts/ci/check-release-config.sh` valida en CI la coherencia entre configuración, `version.txt`, manifiesto y `CHANGELOG.md`. `v0.1.0` está publicado como GitHub Release real sobre el tag existente `f7b79ac` (publicado manualmente con `gh release create --verify-tag` porque el tag ya existía; no lo creó `release-please`) con notas consolidadas que incluyen los cambios que antes estaban en `[Unreleased]`; la ejecución end-to-end de `release-please` en futuras releases sigue pendiente (promoción `dev → main`; #32 resuelto en `dev`).
- Issues/PRs: plantillas en `.github/ISSUE_TEMPLATE/` (bug, feature y host-change; `config.yml` enlaza el reporte privado de seguridad y la documentación pública), `PULL_REQUEST_TEMPLATE.md`, `CODEOWNERS`, `CONTRIBUTING.md`, `SECURITY.md`, labels vía `scripts/github/configure-branch-protection.sh` (los 9 labels de gobierno, incluidos `dependencies` y `ci`, existen y están verificados en el repo; #35); `scripts/ci/check-github-labels.sh` (sección 20 de `check.sh`) valida estáticamente que todo label referenciado por plantillas o `dependabot.yml` esté definido en ese script; `scripts/ci/check-ci-config.sh` (sección 19) valida CODEOWNERS, pins SHA-40 de `uses:`, JSON de release y la lógica de gitleaks/yamllint de `check.sh`; controles de cadena de suministro vía `scripts/github/configure-supply-chain.sh`.
- Validación: CI remoto verificado en GitHub Actions (runs y conclusiones en [docs/public/validation.md](docs/public/validation.md#github-actions-remoto-2026-12-31-utc)); `nix develop --command ./scripts/ci/check.sh` local replica los mismos pasos que el job `nix-validate`. Release `v0.1.0` y disparo de `sync-main-to-dev.yml` verificados el 2027-01-01 UTC (ver [docs/public/validation.md](docs/public/validation.md#remediación-issue-31--f-05--release-v010-y-changelog-2027-01-01-utc)). #37 (F-11) corrigió `check.sh` para usar `gitleaks git` en worktrees (`git rev-parse --is-inside-work-tree`), incluyó `.github/dependabot.yml` en `yamllint` y añadió `scripts/ci/check-ci-config.sh` (sección 19 actual); ver [docs/public/validation.md](docs/public/validation.md#remediación-issue-37--f-11--gitleaks-en-worktrees-y-configuración-ci-2027-01-01-utc). #38 (F-12) alineó documentación, política de ramas y plantilla host-change; ver [docs/public/validation.md](docs/public/validation.md#remediación-issue-38--f-12--documentación-política-de-ramas-y-plantilla-2027-01-01-utc). #44 (R-05) corrigió los comandos `wt` en la documentación pública (`wt config show` para estado y `wt config shell init zsh` para el código de integración), añadió `worktrunk` al devShell y el check `scripts/ci/check-wt-docs.sh` (sección 27 actual) con smoke tests reales en entorno temporal; ver [docs/public/validation.md](docs/public/validation.md#remediación-issue-44--r-05--comandos-wt-para-worktrunk-0830-2027-01-02-utc). #45 (R-06) aplica `hardening-common` también a `enerbypc` y `enerbydev` (los 5 hosts comparten fail2ban, AppArmor + `apparmor-profiles`, auditd, sysctl y límites SSH) sin cambiar su firewall, añade `scripts/ci/check-hardening-coverage.sh` (sección 14) y documenta la cobertura; ver [docs/public/validation.md](docs/public/validation.md#remediación-issue-45--r-06--cobertura-de-hardening-común-en-los-5-hosts-2027-01-02-utc). #46 (R-07) desactiva `programs.zsh.enableGlobalCompInit` en NixOS y mantiene el `compinit` único de Home Manager (`enableCompletion = true`, `fpath`/carapace intactos), añade `zsh` al devShell y el check `scripts/ci/check-zsh-compinit.sh` (sección 27; `check-wt-docs.sh` pasa a 28 y la política de PR a 29) con prueba zsh interactiva aislada (1 invocación; 2 al reactivar el global); ver [docs/public/validation.md](docs/public/validation.md#remediación-issue-46--r-07--compinit-único-en-zsh-2027-01-02-utc).

## Documentación (submódulos)

- **`docs/public`** — submódulo público (`enerBydev/nixos-dendritic-docs-public`): arquitectura, hosts, herramientas, secretos, CI/CD, operación y almacenamiento/hibernación. El CI público (`ci.yml`) inicializa **solo** este submódulo por HTTPS (`git submodule update --init --depth 1 docs/public`) para que los checks que leen la documentación pública (`scripts/ci/check-provision-docs.sh`, `scripts/ci/check-forgejo-runbook.sh`, `scripts/ci/check-wt-docs.sh`, `scripts/ci/check-no-hardware-uuids.sh`) se ejecuten realmente.
- **`docs/internal`** — submódulo privado (`enerBydev/nixos-dendritic-docs-internal`): decisiones `classify`, investigación, hardware real y runbooks internos. **El CI público no lo clona** (es privado y no es necesario para evaluar Nix).
- `AGENTS.md` — reglas para agentes; `nix-super-skill` (MIT) vendoreada en `.opencode/skills/nix-super-skill/` y `.opencode/skill/nix-super-skill/`.

Clonar con documentación (opción por defecto, sin `--recurse-submodules`):

```bash
git clone git@github.com:enerBydev/nixos-dendritic.git   # o HTTPS
cd nixos-dendritic
git submodule update --init docs/public                  # submódulo público
# Solo con acceso SSH/llave al repositorio privado:
git submodule update --init docs/internal
```

No uses `git clone --recurse-submodules` como opción por defecto: falla al intentar clonar `docs/internal` (submódulo privado por SSH, `git@github.com:enerBydev/nixos-dendritic-docs-internal.git`) si no tienes llave/acceso; resérvalo solo para entornos con acceso a ambos repositorios de documentación.

## Configuración remota

Los repositorios `enerBydev/nixos-dendritic` (público), `enerBydev/nixos-dendritic-docs-public` (público) y `enerBydev/nixos-dendritic-docs-internal` (privado) ya están creados en GitHub y configurados como `origin`/submódulos. Pasos de referencia para recrear o completar la configuración:

1. Crear en GitHub: `enerBydev/nixos-dendritic` (público), `enerBydev/nixos-dendritic-docs-public` (público), `enerBydev/nixos-dendritic-docs-internal` (privado).
2. En `/etc/nixos`:
   ```bash
   git remote add origin git@github.com:enerBydev/nixos-dendritic.git
   git push -u origin main dev qa/staging --tags
   ```
3. `gh auth login` y `./scripts/github/configure-branch-protection.sh enerBydev/nixos-dendritic` (idempotente; aplica y verifica settings, labels y rulesets de `main`, `dev` y `qa/staging`, y retira la protección clásica antigua; ya ejecutado en el repo principal; los labels referenciados por plantillas/Dependabot están verificados y su consistencia se comprueba en CI con `scripts/ci/check-github-labels.sh`, #35).
4. `./scripts/github/configure-supply-chain.sh enerBydev/nixos-dendritic` (idempotente; habilita y verifica Dependabot alerts/security updates, secret scanning/push protection, Actions restringidas a `selected` con `sha_pinning_required=true` y allowlist explícita de las acciones actuales pineadas por SHA; termina con exit 1 si hay mismatch, salvo la advertencia documentada de `non_provider_patterns`/`validity_checks` que la API de este repo personal acepta pero no aplica).
5. `./scripts/github/configure-docs-protection.sh enerBydev/nixos-dendritic-docs-public` (idempotente; aplica y verifica el ruleset `proteccion-docs-main` de `docs-public` con PR obligatorio, merge commit, `deletion`/`non_fast_forward`, `bypass_actors=[]` y check strict `docs-validate` app `15368`, y registra como WARN la limitación HTTP 403 de `docs-internal` sin cambiar su visibilidad).
6. Verificar Actions, Issues, Security Advisories y protección de `main`/`dev`/`qa/staging` (los scripts ya lo comprueban; comandos `gh api` en `docs/public/ci-cd.md`). El secret `RELEASE_PLEASE_TOKEN` está configurado en el repo principal (2026-12-31; sin valor en el repositorio) y `release-please.yml`/`sync-main-to-dev.yml`/`update-flake-lock.yml` fallan rápido si falta, sin fallback a `GITHUB_TOKEN`; se recomienda sustituirlo por un PAT fine-grained (`contents: write`, `pull-requests: write`, `issues: write` para los issues de conflicto de #32) o token de GitHub App y rotarlo. La protección de los repositorios de documentación quedó resuelta en #39: `docs-public` con ruleset `proteccion-docs-main` y CI `Docs CI` (`docs-validate`), y `docs-internal` con CI propio (`--private`) y limitación de plan gratuito documentada (HTTP 403 en rulesets/protección, `protected=false`, controles alternativos); el contrato de versionado (`version.txt` y su check CI) quedó resuelto en #30. En #31 se publicó el GitHub Release `v0.1.0` sobre el tag existente `f7b79ac`, se consolidó `CHANGELOG.md` y se verificó el disparo de `sync-main-to-dev.yml` por `release: published` (run `53070192671`, `success`, sin PR de back-merge porque `dev` ya contiene el tag). La ejecución end-to-end de `release-please` en futuras releases, el back-merge real/hotfix y la validación remota del workflow nuevo en `main` (`push` a `main`/release tras la promoción) siguen pendientes (issue #32 resuelto en `dev` con pruebas locales y dos dispatch remotos success no-op; pendiente promoción `dev → main`). La cadena de suministro (#34) quedó aplicada y verificada, salvo `secret_scanning_non_provider_patterns`/`validity_checks` que la API no aplica en este repo personal; el `workflow_dispatch` de CI posterior a los settings (run `53088718743`) terminó success.

## Decisiones clave (`classify`)

Llamadas reales a `tools.classify` (OpenCode 2.6.7, modelo `opencode/jev-1.13-free`); detalle crudo en `docs/internal/decisions/classify/`.

- Usuario único `enerby`: 1.00; COSMIC en 3 desktops y headless en server/service: 0.56 vs 0.41 GNOME (baja confianza, validado con módulos nativos COSMIC 1.12.0); CLI/IA/zsh en 5 hosts y GUI sólo en desktops: 0.81 vs 0.07 literal; host actual = `enerbydev` con hardware real: 0.97; placeholders públicos de hardware: 0.53 vs 0.45 interno (resuelto con skip-worktree); secretos `sops-nix` por host: 0.95; `zsh-welcome` script + hook zsh: 0.97; ramas `main`/`dev`/`qa/staging`: 1.00; submódulos con URLs GitHub + override local: 0.97; CI local Forgejo + forgejo-runner: 0.94; caché Harmonia: 1.00; NAS Samba + NFS: 0.59 vs Samba solo 0.32 (se implementaron ambos); Dokploy bootstrap systemd + Traefik de Dokploy: 1.00/0.98; hardening work estándar razonable: 0.99; enerbywork sin toolchains: 0.97; Docker+libvirt en dev: 0.46 vs Podman rootless 0.44 (se eligió Docker+libvirt por compatibilidad); `release-please`: 0.47 vs alternativas; repo `nixos-dendritic`: 0.84.

### Fuentes principales

`wiki.nixos.org` (COSMIC, Flake Parts, NixOS modules, Flakes, Home Manager, Disko, Agenix), `mynixos.com` (opciones de paquetes y flakes), `nixos.wiki` (wiki legada vía Wayback/indexado; `wiki.nixos.com` no resuelve en DNS), documentación oficial de flake-parts, import-tree, Home Manager, treefmt-nix, sops-nix, Dokploy, Grafana, Prometheus, Loki, Alloy, Forgejo, Harmonia, Samba, NFS y NixOS/nixpkgs 26.11 (`c0e0185d28c3e3e945c9a937dc59cc1f7ea5c684`). El detalle está en `docs/internal/research/` y `docs/public/`.

## Limitaciones conocidas

- El host actual ejecuta la generación anterior; **no se hizo switch** a la nueva configuración multi-host en esta sesión (se validó evaluación de los 5 hosts, flake check, CI local y CI remoto). El `switch` a `enerbydev` con COSMIC requiere ventana de mantenimiento.
- Las plantillas de hardware de 4 hosts son genéricas; requieren `nixos-generate-config` en cada máquina.
- En `secrets/server/example.yaml`, Grafana (`admin_password`, `secret_key`) y la clave de firma de Harmonia son valores aleatorios reales cifrados; solo `forgejo-runner-token` queda como placeholder hasta registrar el runner. `enerbywork` y `enerbyservice` tienen `sops-nix` configurado con clave propia pero aún sin secretos declarados. Desplegar las claves age privadas en `/var/lib/sops-nix/key.txt` y crear admin de Forgejo antes de producción.
- Dokploy es híbrido (bootstrap declarado + gestión imperativa de apps/Traefik); su panel 3000 queda restringido a Tailscale/loopback por regla raw y debe deshabilitarse tras configurar dominio.
- `nix flake check` emite `warning: unknown flake output 'modules'` (esperado por `flake-parts.flakeModules.modules`).
- Protección de los repositorios de documentación: `docs-public` tiene ruleset `proteccion-docs-main` (id `31026977`, PR obligatorio, merge commit, check strict `docs-validate`) y CI `Docs CI`; `docs-internal` es privado en plan gratuito, donde la API de rulesets/branch protection devuelve HTTP 403 (`main protected=false`), así que se apoya en repo privado, CODEOWNERS, CI propio (`--private`) y revisión en el repo principal (issue #39). El repo principal `enerBydev/nixos-dendritic` está aplicado y verificado con rulesets por rama (#33).
