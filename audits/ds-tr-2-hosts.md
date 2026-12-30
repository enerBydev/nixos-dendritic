# Auditoría profunda — hosts, perfiles, aspectos y Home Manager

## Metadatos

| Campo | Valor |
|---|---|
| Slug | `ds-tr-2-hosts` |
| Modelo | `tokenrouter/deepseek/deepseek-v4.1-flash-1214-free` |
| Rama | `docs/audit-ds-tr-2-hosts` |
| Commit base | `f7b79ac` (`f7b79aca2b0f0b433121d8dc69131948325ef800`) |
| Worktree | `/home/enerby/audit-worktrees/ds-tr-2-hosts` |
| Fecha | 2026-12-30 (UTC) |
| Alcance | Repositorio completo, foco en `modules/hosts/*`, `modules/aspects/*`, `modules/aspects/home/*`, `modules/_hardware/*`, `modules/_lib/mk-ssh-welcome.nix`, `modules/options.nix`, docs públicas/internas, CI y scripts |
| Restricciones | Solo lectura sobre Nix/scripts/docs/submódulos; sin `nixos-rebuild`, sin `nix flake update`, sin builds pesados; solo se escribieron artefactos en `audits/` |

---

## 1. Resumen ejecutivo

La arquitectura Dendritic está bien encaminada: los cinco hosts evalúan completos (`drvPath`), `nix flake check --no-build` pasa y `nix fmt -- --ci` pasa. La cobertura de perfiles es alta en lo esencial: usuario único `enerby` (UID 1000, zsh), SSH solo por llave en los cinco hosts, CLI/IA/zsh/git comunes en los cinco, `sublime4`/`obsidian` solo en los tres hosts COSMIC, `opencode` + `claude-code` en todos, bienvenida SSH dinámica (`ssh-welcome`) presente en los cinco y `gh`/`worktrunk` solo en `enerbydev` conforme a la decisión documentada.

Sin embargo, la auditoría encontró **seis problemas que deben corregirse antes de provisionar hosts nuevos**:

1. **Bug de opciones de montaje Btrfs en los 4 templates**: `fileSystems."/".options` y `fileSystems."/nix".options` se definen con `lib.mkDefault`, pero NixOS añade `x-initrd.mount` con prioridad normal (`filesystems.nix:238`). El eval resultante **pierde `subvol=@`, `subvol=@nix`, `compress=zstd` y `noatime`** en `/` y `/nix`; solo conserva `["x-initrd.mount"]`. `/home` sí conserva sus opciones porque no está en `pathsNeededForBoot`. Afecta a `enerbypc`, `enerbydev`, `enerbywork` y `enerbyserver` (evidencia en §4 y F-01).
2. **Fuga de hardware real en documentación pública**: `README.md:23`, `docs/public/storage-hibernation.md:8,14,42,45,48,50` y `docs/public/validation.md:15` publican el UUID real del mapper LUKS de la VM `enerbydev`, además de tamaños de RAM/swap y `/boot/crypto_keyfile.bin`. Esto contradice directamente `AGENTS.md:41-44` (no commitear UUIDs reales ni detalles de hardware local en repo público). Se cita redactado en este informe (F-02).
3. **`enerbywork` no tiene el firewall cerrado que documenta**: COSMIC activa Avahi y `services.avahi.openFirewall` vale `true` por defecto; el eval da `allowedUDPPorts = [ 5353 ]` y `services.avahi.enable = true` en `enerbywork` (también en `enerbypc` y `enerbydev`). Contradice `docs/public/hosts.md:45`, `docs/public/operations.md:25` y `README.md:13` (“sin puertos abiertos”) (F-03).
4. **Sin bootstrap de contraseña para hosts nuevos**: `user-enerby.nix:12-19` no define `hashedPassword` ni `initialPassword`; el eval confirma `hashedPassword = null`, `initialPassword = null`, `mutableUsers = true` y `security.sudo.wheelNeedsPassword = true`. El runbook de provisión (`docs/public/operations.md:3-15`) no indica cómo fijar la contraseña. En un host recién instalado, SSH por llave funciona, pero `sudo` y el login gráfico COSMIC pueden quedar bloqueados hasta entrar por consola/root y ejecutar `passwd` (F-04).
5. **`enerbyserver` depende de la interfaz `lan0` inexistente**: el host usa `networking.useDHCP = true` y `networking.firewall.interfaces.lan0.*`, pero no define ninguna interfaz `lan0`; los aspectos de NAS/monitoreo/caché/CI abren puertos solo en `lan0`. En una NIC real (`enp*`/`eth0`) los servicios quedan inaccesibles por LAN salvo por Tailscale, y el runbook solo lo deja como ajuste manual (F-05).
6. **`enerbyservice` expone SSH en el puerto 22 público**: `hardening-edge.nix:8-12` abre `22/80/443` a internet aunque el requisito habla de “firewall estricto solo 80/443 + SSH por llave/VPN”; el eval confirma `tcp = [22,80,443]`, y además `trustedInterfaces` queda duplicado (`["tailscale0","tailscale0","lo"]`) por suma de `tailscale.nix:7` y `hardening-edge.nix:14` (F-06).

Hallazgos adicionales relevantes: plantillas de hardware sin `boot.initrd.luks.devices` y provisión que puede perder `boot.resumeDevice` (F-07); `enerbyserver` sin `hardening-common` pese a Docker/runner host/NAS (F-08); posible carrera del guard raw de Dokploy 3000 frente al bootstrap (F-09); `enerbypc` sin drivers GPU específicos para Steam/GeForceNOW (F-10); `tailscale.nix` cierra UDP 41641 (F-11); desfases documentales menores (F-12 a F-14).

El `classify` de esta auditoría (12 preguntas en 2 llamadas, guardadas en `audits/classify/`) respalda cerrar mDNS en `enerbywork` (1.00), cerrar 22 a Tailscale en `enerbyservice` (1.00), parametrizar `lanInterface` (0.87), importar `hardening-common` en servidor (0.89), sanitizar las docs públicas (0.71) y quitar `lib.mkDefault` de `options` (0.85). También puntúa la cobertura de perfiles en **2.29/4** y la coherencia docs-código en **1.17/4**.

---

## 2. Metodología y herramientas

### 2.1 Nix Super Skill y fallback CLI

- Se cargaron `.opencode/skills/nix-super-skill/SKILL.md` y `.opencode/skill/nix-super-skill/USAGE.md` (versión vendoreada 0.8.1, MIT).
- En esta sesión **no están expuestas las herramientas MCP `nix.*`** en el catálogo de Code Mode. Siguiendo el contrato de `USAGE.md` (“MCP startup, timeouts and fallback”), se usó la CLI de Nix únicamente para las operaciones concretas de evaluación/chequeo, sin inventar resultados.
- No se ejecutaron operaciones mutantes (`nixos-rebuild`, `nix flake update`, builds completos, instalaciones). `nix fmt -- --ci` es comprobación sin escritura; `nix flake check --no-build` solo evalúa.

### 2.2 Comandos ejecutados y resultados

```bash
# Evaluación de los 5 hosts (todos OK)
nix eval --raw .#nixosConfigurations.enerbypc.config.system.build.toplevel.drvPath
# /nix/store/f608zbh8c8f70ll4bki3dgrdb7bdvy7m-nixos-system-enerbypc-26.11.20261228.c0e0185.drv
nix eval --raw .#nixosConfigurations.enerbydev.config.system.build.toplevel.drvPath
# /nix/store/bcx3c76a5y0xj4zjii0a3nchqs1shkwr-nixos-system-enerbydev-26.11.20261228.c0e0185.drv
nix eval --raw .#nixosConfigurations.enerbywork.config.system.build.toplevel.drvPath
# /nix/store/096ci3kqdpay8nswnp66y2vlbsrx3prc-nixos-system-enerbywork-26.11.20261228.c0e0185.drv
nix eval --raw .#nixosConfigurations.enerbyserver.config.system.build.toplevel.drvPath
# /nix/store/f1069q1jcb0msniy8dagv883irz9ffcj-nixos-system-enerbyserver-26.11.20261228.c0e0185.drv
nix eval --raw .#nixosConfigurations.enerbyservice.config.system.build.toplevel.drvPath
# /nix/store/k70zv5bgz4gvl2qwwxjp05q3gllgl6vj-nixos-system-enerbyservice-26.11.20261228.c0e0185.drv

nix flake check --no-build
# ... all checks passed! (warning esperado: unknown flake output 'modules')

nix fmt -- --ci
# traversed 100 files; emitted 59 files for processing; formatted 59 files (0 changed)
```

Evaluaciones específicas con `nix eval --json` sobre `config` de cada host para verificar firewall, SSH, HM, sops, almacenamiento, servicios y `fileSystems` (resultados integrados en §4 y hallazgos). Se verificó la fuente local de nixpkgs fijada (`c0e0185d28c3e3e945c9a937dc59cc1f7ea5c684`) para:

- `nixos/modules/tasks/filesystems.nix:231-242` (añade `x-initrd.mount` a `options` con `mkIf (utils.fsNeededForBoot config)`).
- `nixos/modules/services/networking/avahi-daemon.nix` (`openFirewall` por defecto `true`; añade UDP 5353).
- `nixos/modules/services/networking/tailscale.nix` (`openFirewall` por defecto `false`; `allowedUDPPorts` usa `cfg.port` 41641).
- `nixos/modules/services/networking/harmonia.nix:231-290` y `nixos/modules/services/continuous-integration/forgejo-runner.nix:141-200` (verifican `LoadCredential` para secretos root 0400 en servicios con `DynamicUser=true`).
- `nixos/modules/installer/tools/nixos-generate-config.pl:541-560` (genera entradas `boot.initrd.luks.devices` para filesystems montados sobre LUKS; no genera `boot.resumeDevice`).
- `nixos/modules/system/boot/stage-1.nix:219-230` y `nixos/lib/utils.nix:87-98` (`/nix` ya está en `pathsNeededForBoot`).

### 2.3 Fuentes externas consultadas

Se comprobó HTTP 200 con `curl -L -s -o /tmp/... -w '%{http_code}'` (no se modificó el repo):

- <https://mynixos.com/nixpkgs/option/services.avahi.openFirewall> — 200; default `true`, abre UDP 5353.
- <https://mynixos.com/nixpkgs/option/services.tailscale.openFirewall> — 200; default `false`.
- <https://mynixos.com/nixpkgs/option/networking.firewall.trustedInterfaces> — 200.
- <https://wiki.nixos.org/wiki/Tailscale> — 200; recomienda permitir el puerto UDP de Tailscale en firewall para conexiones directas.
- <https://wiki.nixos.org/wiki/COSMIC> — 200.
- <https://mynixos.com/nixpkgs/option/services.harmonia.cache.signKeyPaths> — 200.

### 2.4 Barrido de archivos

- `git ls-files`: 102 entradas del repo principal (incluidos ocultos, 2 gitlinks de submódulos), más 38 archivos reales en `docs/public` (10 archivos + `.github/CODEOWNERS`) y `docs/internal` (28 archivos incluyendo decisiones, research, runbooks, validation y workflows).
- `git -C docs/public status --short` y `git -C docs/internal status --short`: limpios; no se modificaron submódulos.
- Se revisaron todos los módulos Nix, documentación pública/interna relevante, workflows, plantillas de issues/PR, scripts y archivos raíz. Los logs crudos de `docs/internal/validation/` y el hardware privado `docs/internal/infrastructure/hardware/enerbydev-full.nix` se inspeccionaron solo para verificar referencias, sin copiar UUIDs reales a este informe.
- No se detectaron claves privadas ni tokens en claro en el árbol (la búsqueda de marcadores `AGE-SECRET-KEY` solo aparece como texto explicativo en `docs/public/secrets.md`; los archivos `.age` privados no están en el repo).

### 2.5 Herramienta `classify`

Se ejecutaron **12 preguntas** en dos llamadas (6 + 6), con `classify <input.json> <output.json>`:

- `audits/classify/ds-tr-2-hosts-callA-input.json` → `ds-tr-2-hosts-callA-output.json` (6 preguntas: choice/predicate).
- `audits/classify/ds-tr-2-hosts-callB-input.json` → `ds-tr-2-hosts-callB-output.json` (6 preguntas: choice/predicate/score).

Resultados resumidos en §6.

---

## 3. Matriz de cobertura de archivos revisados

| Área / archivo(s) | Revisión | Resultado clave |
|---|---|---|
| `flake.nix`, `flake.lock`, `modules/systems.nix`, `modules/options.nix`, `modules/hosts.nix` | Completa con `nl -ba` | Dendritic correcto: import-tree, sin `specialArgs`, `dendritic.hosts` deferredModule; inputs lockeados (`nixpkgs c0e0185`, HM `aa0a6b1`, sops-nix, nix-flatpak, import-tree, treefmt-nix). |
| `modules/hosts/enerbypc.nix` | Completa | COSMIC, LAN sin Tailscale, gaming/Steam/GeForceNOW/OBS, firewall TCP 22, HM gui/gaming/multimedia; eval OK. |
| `modules/hosts/enerbydev.nix` | Completa | COSMIC, Tailscale, toolchains, Docker/libvirt, HM gui/design/dev-cli; eval OK; `gh`/`worktrunk` presentes. |
| `modules/hosts/enerbywork.nix` | Completa | COSMIC, Tailscale, firewall TCP vacío, hardening, sops sin secretos; eval UDP 5353 inesperado; eval OK. |
| `modules/hosts/enerbyserver.nix` | Completa | Headless, Tailscale, `lan0` lógica, servicios server-*; eval OK; `lan0` no definida; sin hardening-common. |
| `modules/hosts/enerbyservice.nix` | Completa | Headless, Tailscale, edge-dokploy/hardening-edge/secrets-sops; eval OK; TCP 22/80/443 y trusted duplicado. |
| `modules/aspects/user-enerby.nix` | Completa | Usuario UID 1000 zsh wheel, HM user-base/zsh/cli-core/ai-agents; sin password inicial (F-04). |
| `modules/aspects/openssh.nix` | Completa | PasswordAuth=false, KbdInteractive=false, PermitRootLogin=no, X11=false, AllowUsers=enerby, openFirewall=false. |
| `modules/aspects/tailscale.nix` | Completa | Tailscale enable, openFirewall=false (F-11), trustedInterfaces tailscale0. |
| `modules/aspects/network-manager.nix` | Completa | NM + grupo networkmanager; dependencia implícita de `user-enerby`. |
| `modules/aspects/desktop-cosmic.nix` | Completa | COSMIC + greeter + xkb latam; no desactiva Avahi/openFirewall (F-03). |
| `modules/aspects/home/user-base.nix` | Completa | HM username/homeDirectory/stateVersion; git identidad y defaultBranch. |
| `modules/aspects/home/zsh.nix` | Completa | zsh + autosuggestions/syntax/history + hook `ssh-welcome` con guards; eval en 5. |
| `modules/aspects/home/cli-core.nix` | Completa | starship, zoxide, fzf (historyWidget vacío), broot, atuin, yazi, carapace, direnv+nix-direnv, zsh integration. |
| `modules/aspects/home/ai-agents.nix` | Completa | claude-code HM + opencode paquete; `allowUnfree` base necesario. |
| `modules/aspects/home/dev-cli.nix` | Completa | gh (credential helper vía HM), worktrunk 0.83.0 + zsh + Claude Code hooks, extras CLI; solo enerbydev. |
| `modules/aspects/home/gui-apps.nix`, `work-apps.nix`, `dev-design-apps.nix`, `gaming-apps.nix`, `gaming-mangohud.nix`, `multimedia-apps.nix` | Completa | GUI solo 3 COSMIC; work con LibreOffice/KeePassXC/Sublime/Obsidian (F-13); dev design y pc multimedia/gaming separados. |
| `modules/aspects/home/dev-cli.nix`, `ai-agents.nix`, `user-base.nix` | Completa | Verificados en eval de `enerbydev` y del marco común en los 5. |
| `modules/aspects/base.nix` | Completa | Tuerca Nix/unfree global/locale/timezone default/stateVersion; `allowUnfree=true` por claude-code (documentado). |
| `modules/aspects/filesystem-btrfs.nix` | Completa | `services.btrfs.autoScrub` mensual; eval true en 4 hosts; `btrfs-progs` presente. |
| `modules/aspects/power-hibernation.nix` | Completa | Aserción `boot.resumeDevice != ""`; eval resume en 4, service vacío sin importar aspecto; F-07. |
| `modules/aspects/audio-pipewire.nix`, `firefox.nix`, `thunderbird.nix`, `printing.nix`, `work-browser.nix`, `multimedia-obs.nix`, `gaming-steam.nix`, `gaming-geforcenow.nix` | Completa | Solo hosts previstos; eval de flatpak/remotos/app GeForceNOW/Steam/OBS correctos. |
| `modules/aspects/dev-*.nix` (rust, node, dotnet, java, python, c, infra, infra-packages, databases, architecture) | Completa | Todos importados en `enerbydev`; grupos docker/libvirtd evaluados; sin toolchains en work. |
| `modules/aspects/hardening-common.nix`, `hardening-workstation.nix`, `hardening-edge.nix` | Completa | fail2ban/AppArmor/auditd/sysctl/SSH settings; work y service los importan; server no (F-08); trusted duplicado en edge (F-06). |
| `modules/aspects/secrets-sops.nix`, `server-secrets.nix` | Completa | sops-nix + age keyFile fuera del repo; server con 4 secretos y `LoadCredential` correcto; work/service sin secretos aún; validado eval. |
| `modules/aspects/server-monitoring.nix`, `server-nas.nix`, `server-cache.nix`, `server-ci.nix` | Completa | Prometheus/Grafana/Loki/Alloy, Samba/NFS, Harmonia, Forgejo+runner evaluados; puertos en `lan0`; NFS 192.168.0.0/16 (F-08); HTTP interno (F-14). |
| `modules/aspects/edge-dokploy.nix` | Completa | Bootstrap oneshot con installer hash pineado, guard raw 3000; orden guard/bootstrap sin `before` (F-09). |
| `modules/_hardware/*.nix` (5) | Completa | Placeholders sin UUIDs; bug `mkDefault` options en 4 Btrfs (F-01); sin `boot.initrd.luks.devices` (F-07); GPU no definida (F-10); service ext4/GRUB placeholder. |
| `modules/_lib/mk-ssh-welcome.nix` | Completa | Paquete `ssh-welcome`, guard SSH_CONNECTION, sin fugas, runtimeInputs coreutils/procps; presente en `environment.systemPackages` de los 5 (eval true). |
| `modules/dev/devshell.nix`, `modules/dev/formatter.nix` | Completa | DevShell con gitleaks/actionlint/shellcheck/etc; treefmt nixfmt/deadnix/statix excluye `_hardware`. |
| `scripts/ci/check-branch-policy.sh`, `check-conventional-title.sh`, `check.sh`; `scripts/github/configure-branch-protection.sh`; `scripts/use-local-hardware.sh` | Completa | Política y checks razonables; `check.sh` ejecuta 7 pasos; `use-local-hardware.sh` copia y marca skip-worktree; no ejecutamos check.sh completo (gitleaks/actionlint/yamllint/shellcheck no instalados fuera del devShell). |
| `.github/workflows/*.yml`, `.github/ISSUE_TEMPLATE/*.yml`, `PULL_REQUEST_TEMPLATE.md`, `CODEOWNERS`, `dependabot.yml` | Completa | CI/PR policy/release-please/sync/host-build; acciones fijadas por SHA; plantillas PR/issues; notas históricas de `docs/internal` desactualizadas (F-12). |
| `README.md`, `AGENTS.md`, `CONTRIBUTING.md`, `SECURITY.md`, `CHANGELOG.md` | Completa | Coherentes en general; README publica UUID real (F-02) y dice firewall cerrado en work (F-03); reglas AGENTS 8-9 contradicidas por la fuga y por mDNS. |
| `docs/public/*.md` (10) | Completa con `nl -ba` | Arquitectura, hosts, tools, secrets, ci-cd, operations, storage-hibernation, validation, README; hallazgos F-02/F-03/F-12/F-14; `tools.md` coincide con eval de gh/worktrunk/CLI. |
| `docs/internal/decisions/classify/*`, `research/*`, `runbooks/*`, `validation/README.md`, `validation/*.txt|log` (muestreo), `workflows/subagents.md`, `infrastructure/hardware/enerbydev-full.nix` | Completa / muestreo de logs | Decisiones históricas; runbook pendientes reconoce `lan0`, UUID local, claves age; documentos de auditoría anteriores contienen hallazgos ya corregidos (F-12). No se copiaron datos sensibles. |
| `.sops.yaml`, `secrets/server/example.yaml`, `.gitignore`, `.gitmodules`, `.editorconfig`, `.yamllint.yml`, `release-please*.json`, `LICENSE` | Completa | `.sops.yaml` solo claves públicas y reglas por host; `example.yaml` cifrado (valores no descifrados); `.gitignore` cubre `.dec.*`, `.age`, `id_ed25519`; submódulos públicos/internos correctos. |
| `.opencode/skills/nix-super-skill/*`, `.opencode/skill/nix-super-skill/*` | Completa | Skill vendoreada 0.8.1; cargada y aplicada con fallback CLI. |

---

## 4. Matriz por host (estado evaluado)

Valores obtenidos con `nix eval --json .#nixosConfigurations.<host>.config --apply ...` sobre el commit base (sin builds).

| Host | Perfil | DE/headless | Tailscale | Firewall (TCP / UDP / trusted) | Home Manager (además del común) | Almacenamiento (eval) | Sops / hardening | drvPath |
|---|---|---|---|---|---|---|---|---|
| `enerbypc` | Personal/gaming | COSMIC | No | TCP `[22]`; UDP `[5353]` (Avahi); trusted `[lo]` | `gui-apps`, `gaming-mangohud`, `gaming-apps`, `multimedia-apps` | Btrfs + swap LUKS + resume; **options `/` y `/nix` solo `x-initrd.mount`**; `luks=[]` | Sin sops; sin hardening-common | `f608zbh...` OK |
| `enerbydev` | I+D / híbrido | COSMIC | Sí | TCP `[22]`; UDP `[5353]`; trusted `[tailscale0, lo]` | `gui-apps`, `dev-design-apps`, `dev-cli`; `gh`+`worktrunk` | Btrfs + swap LUKS + resume; **options `/` y `/nix` solo `x-initrd.mount`**; `luks=[]` | Sin sops; sin hardening-common; grupos `docker`, `libvirtd`, `networkmanager`, `wheel` | `bcx3c76...` OK |
| `enerbywork` | Producción/cliente | COSMIC | Sí | TCP `[]`; UDP `[5353]`; trusted `[tailscale0, lo]` | `gui-apps`, `work-apps` | Btrfs + swap LUKS + resume; **options `/` y `/nix` solo `x-initrd.mount`**; `luks=[]` | sops configurado sin secretos; fail2ban/AppArmor/auditd/sysctl activos | `096ci3k...` OK |
| `enerbyserver` | Homelab headless | Headless | Sí | TCP global `[]`, `interfaces.lan0` = 22+3000/3001/5000/9090/139/445/111/2049/20048/32765/32769; UDP lan0 = 111/137/138/2049/20048/32765/32769; trusted `[tailscale0, lo]` | Ninguno extra (común) | Btrfs + swap LUKS + resume; **options `/` y `/nix` solo `x-initrd.mount`**; `luks=[]` | `server-secrets` con 4 secretos (LoadCredential verificado); fail2ban/AppArmor/auditd **false** | `f1069q1...` OK |
| `enerbyservice` | VPS edge headless | Headless | Sí | TCP `[22,80,443]`; UDP `[443]`; trusted `[tailscale0, tailscale0, lo]` | Ninguno extra (común) | ext4 `/dev/vda1`, sin swap/resume; `luks=[]` | `secrets-sops` con age keyFile, sin secretos; fail2ban/AppArmor/auditd activos | `k70zv5b...` OK |

**Marco común verificado en los 5 hosts (eval):** `enerby` UID 1000, zsh; `starship`, `zoxide`, `fzf`, `broot`, `atuin`, `yazi`, `carapace`, `direnv+nix-direnv`, `opencode`, `claude-code`, `git`, `user-base`, `zsh`, `cli-core`, `ai-agents`; `ssh-welcome` en `environment.systemPackages`; OpenSSH `PasswordAuthentication=false`, `PermitRootLogin=no`, `AllowUsers=[enerby]`, `X11Forwarding=false`. `enerbypc`, `enerbydev` y `enerbywork` tienen `services.desktopManager.cosmic.enable = true`; `enerbyserver` y `enerbyservice` `false`. `gui` (Sublime/Obsidian) solo en los 3 COSMIC (eval `true` en pc/dev/work, `false` en server/service). `gh`/`worktrunk` solo en `enerbydev` (eval `true`; `false` en work; ausentes del marco común en server/service). `tailscale` solo en dev/work/server/service (`enerbypc` no, según documento de perfil).

---

## 5. Hallazgos detallados

### F-01 — ALTA — Las opciones Btrfs de los templates se pierden en evaluación

- **Evidencia**:
  - `modules/_hardware/enerbypc.nix:22-30` y `40-48`; `modules/_hardware/enerbydev.nix:23-31` y `41-49`; `modules/_hardware/enerbywork.nix:22-30` y `40-48`; `modules/_hardware/enerbyserver.nix:22-30` y `40-48`: `options = lib.mkDefault [ "subvol=@" "compress=zstd" "noatime" ]` (y equivalentes para `/nix` con `subvol=@nix`).
  - nixpkgs fijado `nixos/modules/tasks/filesystems.nix:231-242`: añade `[ "x-initrd.mount" ]` a `options` con prioridad normal para filesystems en `pathsNeededForBoot` (`/` y `/nix`, ver `nixos/lib/utils.nix:87-98`).
  - Eval de los 4 hosts Btrfs:
    ```json
    "/":   {"options":["x-initrd.mount"]},
    "/nix": {"options":["x-initrd.mount"]},
    "/home":{"options":["subvol=@home","compress=zstd","noatime"]}
    ```
    (repetido idéntico en `enerbypc`, `enerbydev`, `enerbywork`, `enerbyserver`).
  - `docs/public/storage-hibernation.md:7-10` documenta Btrfs con subvolúmenes `@`, `@home`, `@nix`.
- **Impacto**: al evaluar/provisionar con las plantillas públicas (o cualquier host que conserve `lib.mkDefault` en `options`), `/` y `/nix` se montan sin `subvol=@`/`subvol=@nix` y sin `compress=zstd`/`noatime`. Si el disco real tiene el layout previsto de subvolúmenes, el sistema puede arrancar sobre el subvolumen top-level equivocado o no encontrar `/nix/store`; además se pierde compresión/noatime. En la VM real `enerbydev` el hardware local no usa `mkDefault` en `options` (verificado en `docs/internal/infrastructure/hardware/enerbydev-full.nix:25,31`), por lo que el problema es específico de los templates públicos y de hosts sin reemplazo, pero afecta a 3 hosts no provisionados y al template de dev.
- **Recomendación**: definir `options` con prioridad normal (sin `lib.mkDefault`) en los cuatro templates, o usar `lib.mkBefore`/`lib.mkAfter` si se quiere mantener semántica de default; añadir una comprobación en `scripts/ci/check.sh` o `nix eval` que verifique que `fileSystems."/nix".options` contiene `subvol=@nix` y `x-initrd.mount`. El `classify` eligió `quitar_mkdefault_options` 0.85.
- **Classify**: `prioridad_correccion_templates = quitar_mkdefault_options` (0.85, conf. 0.80).

### F-02 — ALTA — UUID real de hardware y detalles de la VM publicados en repo/documentación pública

- **Evidencia**:
  - `README.md:23`: publica `boot.resumeDevice = "/dev/mapper/luks-<uuid-real-de-la-VM>"`.
  - `docs/public/storage-hibernation.md:8` (8.4 GiB swap), `:14` (UUID completo y 3.8 GiB RAM), `:42` y `:45` (ejemplo con el UUID real), `:48` (`/boot/crypto_keyfile.bin`), `:50` (swap/RAM reales).
  - `docs/public/validation.md:15`: UUID real y detalles de swap.
  - `AGENTS.md:41-44`: “No commitear UUIDs reales ni detalles de hardware local si el repo es público.”
  - `docs/internal/infrastructure/hardware/enerbydev-full.nix` (privado) contiene los datos reales; el repo público debía usar placeholders (`/dev/mapper/luks-<uuid>`) como hacen los templates.
- **Impacto**: expone identificadores de hardware/almacenamiento y detalles de la máquina real en un repositorio y submódulo público, incumpliendo la regla del proyecto y facilitando fingerprinting/ingeniería social; un UUID no es una clave privada, pero sí es información de hardware local que se decidió explícitamente mantener fuera de lo público. El `classify` también consideró sanitizar (0.71) o sanitizar y rotar/renombrar (0.29).
- **Recomendación**: sustituir en `README.md`, `docs/public/storage-hibernation.md` y `docs/public/validation.md` el UUID, tamaños y rutas locales por placeholders (`/dev/mapper/luks-<uuid>`, “swap >= RAM”, etc.); conservar la guía genérica en público y los datos reales solo en `docs/internal`/hardware local. Evaluar si se desea renombrar/rotar el mapper LUKS de la VM como medida adicional. Verificar con `rg -n 'luks-[0-9a-f]{8}-' README.md docs/public` en CI (o regla gitleaks/check).
- **Classify**: `fuga_uuid_publico = sanitizar_docs_publicas` (0.71, conf. 0.61; segunda opción `sanitizar_y_rotar` 0.29).

### F-03 — MEDIA — `enerbywork` (y desktops COSMIC) tienen UDP/5353 abierto por Avahi aunque docs digan “firewall cerrado/sin puertos abiertos”

- **Evidencia**:
  - `modules/aspects/desktop-cosmic.nix:2-9` habilita COSMIC; el módulo de COSMIC/NixOS activa `services.avahi.enable = true` (eval de los 3 desktops: `avahi.enable = true`, `avahi.openFirewall = true`).
  - NixOS `nixos/modules/services/networking/avahi-daemon.nix` añade `networking.firewall.allowedUDPPorts = lib.mkIf cfg.openFirewall [ 5353 ]`; MyNixOS documenta default `true` (http://mynixos.com/nixpkgs/option/services.avahi.openFirewall, HTTP 200).
  - Eval: `enerbywork` → `fw.tcp = []`, `fw.udp = [5353]`, `trusted = ["tailscale0","lo"]`; `enerbypc` y `enerbydev` también `udp = [5353]`.
  - `modules/hosts/enerbywork.nix:27-28` comenta “Firewall cerrado: sin puertos abiertos a LAN/WAN”; `modules/aspects/hardening-workstation.nix:6-12` solo declara `allowedUDPPorts = []` (Avahi se suma después).
  - Docs contradicen: `docs/public/hosts.md:45` (“firewall default-deny y sin puertos abiertos”), `docs/public/operations.md:25` (“sin puertos abiertos”), `README.md:13` (“firewall cerrado”).
- **Impacto**: en el perfil de producción/hardening, mDNS anuncia servicios/nombre del host en la LAN y contradice la postura de firewall documentada; dificulta auditorías y puede filtrar metadatos. En `enerbypc`/`enerbydev` es una exposición adicional no documentada (menos crítica por perfil doméstico/dev).
- **Recomendación**: fijar explícitamente `services.avahi.openFirewall = false` en `enerbywork` (o en `hardening-workstation`/`desktop-cosmic` con override del host) y actualizar docs; decidir si en pc/dev se mantiene mDNS documentándolo. El `classify` dio `cerrar_mdns_work` 1.00 y `mdns_contradice_firewall_cerrado` 0.87.
- **Classify**: `firewall_work_mdns = cerrar_mdns_work` (1.00, conf. 1.00); `mdns_contradice_firewall_cerrado` (predicado 0.87).

### F-04 — MEDIA — Hosts nuevos sin bootstrap de contraseña para `enerby` (sudo/login COSMIC bloqueados)

- **Evidencia**:
  - `modules/aspects/user-enerby.nix:12-19`: usuario `isNormalUser = true`, `uid = 1000`, `shell = pkgs.zsh`, `extraGroups = [ "wheel" ]`, `openssh.authorizedKeys.keys`, sin `hashedPassword`, `initialPassword` ni `hashedPasswordFile`.
  - Eval de `enerbywork`/`enerbypc`: `hashedPassword = null`, `initialPassword = null`, `mutableUsers = true`, `security.sudo.enable = true`, `security.sudo.wheelNeedsPassword = true`.
  - `docs/public/operations.md:3-15` describe provisión (`nixos-generate-config`, copiar, `nixos-rebuild switch`) sin paso de contraseña; `docs/public/README.md` y `README.md` tampoco lo documentan. No hay `initialPassword`/`hashedPasswordFile` en el repo.
- **Impacto**: en un host recién instalado, `enerby` existe con clave SSH pública y puede entrar por SSH por llave, pero `sudo` pide contraseña (`wheelNeedsPassword=true`) y el greeter COSMIC no puede autenticar al usuario si la contraseña está bloqueada/ausente; el usuario queda sin ruta documentada de administración local hasta acceder como root/consola (o `nixos-enter` durante la instalación) y ejecutar `passwd enerby`. Es un riesgo operativo real para los 4 hosts nuevos con plantilla; en la VM actual probablemente el usuario ya tiene contraseña de la instalación previa, pero no es reproducible desde el repo.
- **Recomendación**: documentar en `docs/public/operations.md` el paso de bootstrap (`sudo passwd enerby` desde consola/root o `nixos-enter --root /mnt -c 'passwd enerby'` antes del primer arranque), y/o soportar una contraseña inicial/hash gestionado por sops (`hashedPasswordFile`/`initialHashedPassword`) sin poner secretos en el repo. Mantener `wheelNeedsPassword=true`. El `classify` dio 0.91 al predicado de bloqueo.
- **Classify**: `password_bootstrap_es_bloqueante` (predicado 0.91).

### F-05 — MEDIA — `enerbyserver`: reglas de firewall sobre una interfaz `lan0` que no existe

- **Evidencia**:
  - `modules/hosts/enerbyserver.nix:23` `networking.useDHCP = true;`; `:26-35` define `networking.firewall.interfaces.lan0.allowedTCPPorts = [ 22 ]` y comenta “ajustar al nombre real de la NIC”。
  - Aspectos que también abren solo en `lan0`: `modules/aspects/server-monitoring.nix:31-35` (3001/9090), `server-nas.nix:59-77` (139/445/111/2049/20048/32765/32769 TCP y 137/138/111/2049/20048/32765/32769 UDP), `server-cache.nix:18-19` (5000), `server-ci.nix:62-63` (3000).
  - `rg -n "lan0|networking.interfaces" modules` no muestra ninguna definición de interfaz `lan0` (solo reglas de firewall y comentarios); `networking.useDHCP = true` no renombra la NIC a `lan0`.
  - Eval: `fw.ifaces = { lan0 = { allowedTCPPorts = [22 111 139 445 2049 3000 3001 5000 9090 20048 32765 32769]; allowedUDPPorts = [...]; }; }`; `fw.tcp = []`, `fw.udp = []`, trusted `tailscale0`/`lo`.
  - Docs reconocen el pendiente (`docs/public/operations.md:26`, `docs/public/hosts.md:55`, `docs/internal/runbooks/pending-and-risks.md:9`).
- **Impacto**: en el servidor real, los servicios LAN (Grafana/Prometheus/Forgejo/Harmonia/Samba/NFS/SSH LAN) no serán accesibles por la NIC física hasta editar el host; el único acceso remoto efectivo es Tailscale. Si alguien “arregla” añadiendo puertos a `allowedTCPPorts` globales, se expondrían en todas las interfaces. Es una trampa operativa de provisión y una inconsistencia docs-código.
- **Recomendación**: introducir una opción `dendritic.lanInterface` (o un módulo local de hardware) usada por el host y los aspectos, con placeholder documentado para reemplazar al provisionar; validar que la interfaz existe/configurarla explícitamente; actualizar el runbook. El `classify` eligió `opcion_lan_interface` 0.87 (frente a 0.13 mover a hardware).
- **Classify**: `server_lan0 = opcion_lan_interface` (0.87, conf. 0.83).

### F-06 — MEDIA — `enerbyservice`: SSH 22 público frente a requisito “SSH por llave/VPN” y `trustedInterfaces` duplicado

- **Evidencia**:
  - `modules/aspects/hardening-edge.nix:6-15`: `allowedTCPPorts = [ 22 80 443 ]`, `allowedUDPPorts = [ 443 ]`, `trustedInterfaces = [ "tailscale0" ]`.
  - `modules/aspects/tailscale.nix:7`: `trustedInterfaces = [ "tailscale0" ]` (duplicado al fusionar).
  - `modules/hosts/enerbyservice.nix:8-16`: importa `openssh`, `tailscale`, `edge-dokploy`, `hardening-edge`, `secrets-sops`, `user-enerby`.
  - Eval: `fw.tcp = [22,80,443]`, `fw.udp = [443]`, `fw.trusted = ["tailscale0","tailscale0","lo"]`; `openssh.settings.AllowUsers = ["enerby"]`, `PasswordAuthentication=false`, `PermitRootLogin="no"`.
  - Docs: `docs/public/hosts.md:62`, `docs/public/operations.md:27`, `SECURITY.md:22` declaran 22/80/443 público; el perfil/requisito auditado menciona “firewall estricto solo 80/443 + SSH por llave/VPN”.
- **Impacto**: puerto SSH 22 expuesto a internet (mitigado por solo llave, `AllowUsers`, fail2ban y hardening sysctl, pero sigue ampliando superficie y contradice una lectura estricta del requisito); la duplicación de `tailscale0` es inocua funcionalmente pero ensucia la configuración y dificulta auditorías.
- **Recomendación**: decidir explícitamente: si se cumple “SSH por VPN”, quitar `22` de `allowedTCPPorts` y administrar por `tailscale0` (ya trusted) o túnel/bastión; si se mantiene público, documentar la excepción y valorar puerto alterno/restringir origen. Eliminar la duplicación de `trustedInterfaces` (dejar solo en `tailscale.nix` o en `hardening-edge.nix`, no en ambos). El `classify` dio `cerrar_22_a_tailscale` 1.00.
- **Classify**: `service_ssh_publico = cerrar_22_a_tailscale` (1.00, conf. 1.00).

### F-07 — MEDIA — Plantillas de hardware sin `boot.initrd.luks.devices` y provisión que puede romper `boot.resumeDevice`

- **Evidencia**:
  - Los 4 templates Btrfs (`modules/_hardware/enerbypc.nix`, `enerbydev.nix`, `enerbywork.nix`, `enerbyserver.nix`): definen `fileSystems.*.device = "/dev/mapper/luks-root"`, `swapDevices = [ "/dev/mapper/luks-swap" ]`, `boot.resumeDevice = "/dev/mapper/luks-swap"`, pero **no** definen `boot.initrd.luks.devices`; eval de los 4: `boot.initrd.luks.devices = {}` y `boot.kernelParams = ["resume=/dev/mapper/luks-swap"]`.
  - `modules/aspects/power-hibernation.nix:9-14`: la aserción solo comprueba `boot.resumeDevice != ""`, por lo que pasa con placeholders.
  - `docs/public/operations.md:5-14`: paso 2 copia `nixos-generate-config --show-hardware-config` sobre el template y luego dice conservar `boot.resumeDevice`; `nixos-generate-config.pl:541-560` sí genera `boot.initrd.luks.devices` para filesystems sobre LUKS, pero el script no emite `boot.resumeDevice` (solo `swapDevices` desde `/proc/swaps`), por lo que copiar sin fusionar deja `boot.resumeDevice = ""` y falla la aserción de `power-hibernation` en los 4 hosts.
  - `docs/public/storage-hibernation.md:13` reconoce que los templates son placeholders y se reemplazan; `docs/public/operations.md:9` no explicita la fusión de `resumeDevice`/swap LUKS en el comando de copia (solo la nota posterior línea 14).
- **Impacto**: los templates públicos no son arrancables tal cual (esperable por ser placeholders), pero el procedimiento de provisión tal como está escrito puede perder `boot.resumeDevice` y romper la evaluación; además no advierte que `nixos-generate-config` no detecta el swap LUKS para `resumeDevice`. Riesgo de fallo de arranque/hibernación al provisionar.
- **Recomendación**: actualizar el runbook para fusionar explícitamente `boot.initrd.luks.devices`, `swapDevices`, `boot.resumeDevice` y mappers reales; añadir un comentario/placeholder de `boot.initrd.luks.devices` en los templates; opcionalmente hacer que `power-hibernation` advierta si `boot.resumeDevice` contiene `luks-swap` placeholder o si `boot.initrd.luks.devices` está vacío, sin bloquear eval de plantillas si se quiere mantener CI.
- **Classify**: relacionado con `prioridad_correccion_templates`; sin pregunta específica.

### F-08 — MEDIA — `enerbyserver` sin `hardening-common` y NAS demasiado abierto en subred

- **Evidencia**:
  - `modules/hosts/enerbyserver.nix:8-20`: importa `base`, `filesystem-btrfs`, `power-hibernation`, `tailscale`, `openssh`, `server-*`, `user-enerby`; no importa `hardening-common`/`hardening-workstation`.
  - Eval `enerbyserver`: `fail2ban = false`, `apparmor = false`, `auditd = false`; `docker = true`, `forgejo-runner.instances.default.enable = true` (runner con runtime `host:host` y Docker, documentado como root-equivalente en `docs/public/operations.md:55`).
  - `modules/aspects/server-nas.nix:40-50`: exporta NFS `/srv/nas` a `192.168.0.0/16` con `rw,sync,no_subtree_check,all_squash,anonuid=1000,anongid=100`; comentario “Ajustar a la subred LAN real” y `docs/public/operations.md:70`.
  - `modules/aspects/server-ci.nix:11-16`: Forgejo `ROOT_URL = "http://enerbyserver:3000/"` sin TLS; `server-monitoring.nix:46-49,83-84` Grafana/Prometheus/Loki escuchan `0.0.0.0` (protegidos por firewall lan0/tailscale, no por autenticación de red).
- **Impacto**: servidor homelab con SSH/NAS/CI que ejecuta cargas Docker/host y almacena datos no tiene fail2ban/AppArmor/auditd/sysctl hardened, a diferencia de work/service; el runner `host:host` con acceso a Docker es una superficie de escalada si se aceptan jobs no revisados; NFS a toda la RFC1918 amplía exposición si la LAN no es de confianza; Forgejo HTTP interno puede exponer credenciales en LAN no cifrada.
- **Recomendación**: importar `hardening-common` en `enerbyserver` (classify `importar_hardening_common` 0.89); restringir el export NFS a la subred real y documentar/parametrizar; aislar el runner host (usuario/VM dedicada o deshabilitar `host:host` si no es imprescindible); considerar TLS/reverse proxy interno o acceso exclusivo por Tailscale para Forgejo/Grafana; revisar `networking.firewall.checkReversePath`/Docker (ya `loose` por `server-ci`).
- **Classify**: `hardening_server = importar_hardening_common` (0.89, conf. 0.85).

### F-09 — MEDIA/BAJA — Dokploy: posible carrera entre el bootstrap y el guard raw del puerto 3000

- **Evidencia**:
  - `modules/aspects/edge-dokploy.nix:14-43`: `dokploy-bootstrap` `after = [ "docker.service" "network-online.target" ]`, sin relación con `dokploy-firewall-guard`.
  - `modules/aspects/edge-dokploy.nix:59-83`: `dokploy-firewall-guard` `after = [ "docker.service" "firewall.service" ]`, sin `before = [ "dokploy-bootstrap.service" ]`.
  - Eval: `dokployBootstrapAfter = ["docker.service","network-online.target"]`; `guardAfter = ["docker.service","firewall.service"]`; `guardBefore = []`.
  - El comentario del módulo (`:55-58`) reconoce que Docker puede saltarse el firewall y que la regla raw restringe 3000; el instalador crea el servicio Swarm/panel con `mode=host`.
- **Impacto**: en el primer arranque, ambos servicios oneshot pueden iniciar en paralelo tras Docker; el instalador puede publicar el puerto 3000 antes de que el guard inserte las reglas raw, dejando una ventana breve de exposición pública del panel. Si el firewall se recarga o el guard no se re-ejecuta, la regla raw podría quedar desincronizada (aunque `RemainAfterExit` mantiene el servicio).
- **Recomendación**: ordenar `dokploy-firewall-guard` antes de `dokploy-bootstrap` (`before = [ "dokploy-bootstrap.service" ];` y/o `wants`/`requires` según corresponda), y considerar reaplicar la regla tras recarga de firewall; verificar con `iptables -t raw -S PREROUTING` en provisión.
- **Classify**: sin pregunta específica.

### F-10 — BAJA/MEDIA — `enerbypc`: sin drivers GPU/VA-API definidos para gaming y GeForceNOW

- **Evidencia**:
  - `modules/_hardware/enerbypc.nix:16-58`: no define `services.xserver.videoDrivers` ni `hardware.graphics.extraPackages`.
  - Eval `enerbypc`: `services.xserver.videoDrivers = ["modesetting","fbdev"]`, `hardware.graphics.enable = true`, `enable32Bit = true`, `steam = true`, `flatpak = true`, `obs = true`.
  - `docs/internal/research/01-enerbypc.md:118` reconoce que NVIDIA requiere `services.xserver.videoDrivers = [ "nvidia" ]` y que VA-API depende de GPU; `docs/public/operations.md:134` indica que GeForceNOW requiere aceleración gráfica.
- **Impacto**: con GPU NVIDIA, el template solo usaría modesetting/fbdev (sin aceleración propietaria), afectando Steam/GeForceNOW y rendimiento multimedia; con AMD/Intel Mesa debería funcionar con modesetting, pero VA-API/paquetes extra pueden requerir configuración. Es un riesgo de perfil hasta que se conozca el hardware real.
- **Recomendación**: documentar en el runbook de provisión de `enerbypc` la configuración de driver según GPU (NVIDIA/AMD/Intel) y VA-API, o añadir un placeholder comentado en `_hardware/enerbypc.nix`; probar `nvidia-smi`/`vainfo` o equivalente tras provisionar.

### F-11 — BAJA — `tailscale.nix` mantiene `openFirewall = false` (UDP 41641)

- **Evidencia**: `modules/aspects/tailscale.nix:3-6` fija `services.tailscale.openFirewall = false`; nixpkgs `nixos/modules/services/networking/tailscale.nix:20-22,55-59` usa `cfg.port` default 41641 y solo abre UDP si `openFirewall = true`; MyNixOS confirma default `false`; `https://wiki.nixos.org/wiki/Tailscale` recomienda permitir el puerto UDP de Tailscale en firewall para conexiones directas; `docs/public/operations.md:19-22` no menciona DERP/relay.
- **Impacto**: puede impedir conexiones directas entrantes o forzar relay DERP en redes con NAT restrictivo, aumentando latencia/ancho de banda; Tailscale sigue funcionando por relé en muchos casos. No es crítico para seguridad (menos superficie), pero afecta el perfil VPN de dev/work/server/service.
- **Recomendación**: considerar `openFirewall = true` (abre solo UDP 41641 de Tailscale, no puertos de servicios) o documentar explícitamente que se asume DERP/relay; validar `tailscale netcheck`/`tailscale status` tras provisionar.

### F-12 — BAJA — Desfases documentales: `secrets/service/`, auditorías internas históricas y “firewall cerrado”

- **Evidencia**:
  - `docs/public/hosts.md:64` afirma “`Secretos`: `secrets/service/` con clave age propia”; en el repo solo existe `secrets/server/example.yaml` (`find secrets` → `secrets`, `secrets/server/example.yaml`); `docs/internal/runbooks/secrets-and-keys.md:17-18` dice que `secrets/work` y `secrets/service` se eliminaron y que work/service no tienen archivos todavía. `enerbyservice` solo importa `secrets-sops` (`modules/hosts/enerbyservice.nix:14`) sin `defaultSopsFile` ni secretos.
  - `docs/internal/research/audit-requisitos.md:22` y `audit-dendritic.md:14-22` listan hallazgos ya corregidos en el código actual (aspectos separados, sin doble registro, `server-secrets` importa sops-nix, owners definidos, puertos por aspecto, `hosts/enerbyserver.nix` ya no enumera todos los puertos); `docs/internal/research/audit-cicd.md:12-17` también contiene hallazgos de versiones anteriores (p. ej. concurrencia `head.sha` ya corregida en `.github/workflows/ci.yml:21`).
  - `docs/public/hosts.md:45`, `operations.md:25`, `README.md:13` repiten “sin puertos abiertos” pese a F-03.
  - `docs/public/operations.md:9` copia hardware sin fusionar `resumeDevice` (F-07).
- **Impacto**: documentación que induce a error en provisión/auditorías y resta confianza en la matriz de cobertura; el `classify` puntuó coherencia docs-código en **1.17/4**.
- **Recomendación**: actualizar `docs/public/hosts.md:64` para indicar que `secrets/service/` es una ruta prevista y aún vacía (o crear el archivo cifrado cuando proceda); marcar los informes de `docs/internal/research/audit-*.md` como históricos/fecha o actualizarlos; corregir las afirmaciones de firewall tras F-03; unificar runbook de hardware con F-07.

### F-13 — BAJA — Tensión “enerbywork ligero” vs apps GUI de escritorio

- **Evidencia**: `modules/hosts/enerbywork.nix:30-33` importa `gui-apps` y `work-apps`; `modules/aspects/home/gui-apps.nix:2-6` instala `sublime4` y `obsidian`; `modules/aspects/home/work-apps.nix:2-6` instala `libreoffice` y `keepassxc`; eval `enerbywork` lista `libreoffice`, `keepassxc`, `sublimetext4`, `obsidian` entre paquetes HM. `docs/public/hosts.md:41-47` lo describe como “ligera”; la decisión `classify` histórica Call A `cli_todos_gui_desktops` incluyó work entre los 3 desktops COSMIC; en esta auditoría el predicado `work_ligero_vs_gui` obtuvo probabilidad 0.27 (la IA no lo considera plenamente aceptable).
- **Impacto**: cierre/actualizaciones mayores y más superficie de ataque en una workstation de producción, aunque las apps son de productividad/edición; no rompe requisitos funcionales y está documentado como decisión de GUI en desktops. Es un riesgo de perfil, no un error de composición.
- **Recomendación**: confirmar con el propietario si `enerbywork` debe conservar Sublime/Obsidian o quedar solo con LibreOffice/KeePassXC/Firefox ESR/Thunderbird; si se mantiene, ajustar la descripción “ligera” y documentar el coste de cierre.

### F-14 — BAJA — Forgejo/Grafana/Loki/Prometheus internos sin TLS y NFS a toda la RFC1918

- **Evidencia**: `modules/aspects/server-ci.nix:12-16` `ROOT_URL = "http://enerbyserver:3000/"`; `modules/aspects/server-monitoring.nix:46-49,83-84` escuchan `0.0.0.0` en HTTP para Grafana/Prometheus/Loki; `modules/aspects/server-nas.nix:40-50` exporta a `192.168.0.0/16`.
- **Impacto**: en LAN no confiable, credenciales de Forgejo y tokens de API pueden viajar sin cifrar; Grafana/Prometheus/Loki no tienen autenticación propia y dependen de firewall/tailnet; NFS amplio amplía superficie. Mitigado parcialmente por `tailscale0` (cifrado) y segmentación LAN, y el backend está documentado como homelab.
- **Recomendación**: preferir acceso por Tailscale o añadir proxy/TLS interno para Forgejo/Grafana; reducir el export NFS a la subred real; documentar el modelo de confianza de la LAN.

---

## 6. Resultados de `classify` (12 preguntas)

Modelo de la sesión: `tokenrouter/deepseek/deepseek-v4.1-flash-1214-free`. Evidencia cruda en `audits/classify/ds-tr-2-hosts-callA-{input,output}.json` y `...callB-{input,output}.json`.

| # | Pregunta | Tipo | Resultado | Confianza / prob. | Hallazgo relacionado |
|---|---|---|---|---|---|
| 1 | `firewall_work_mdns` | choice | `cerrar_mdns_work` | 1.00 / 1.00 | F-03 |
| 2 | `service_ssh_publico` | choice | `cerrar_22_a_tailscale` | 1.00 / 1.00 | F-06 |
| 3 | `server_lan0` | choice | `opcion_lan_interface` (0.87) vs `firewall_interfaces_en_hardware` (0.13) | conf. 0.83 | F-05 |
| 4 | `hardening_server` | choice | `importar_hardening_common` | 0.89 / conf. 0.85 | F-08 |
| 5 | `mdns_contradice_firewall_cerrado` | predicate | 0.87 | — | F-03 |
| 6 | `password_bootstrap_es_bloqueante` | predicate | 0.91 | — | F-04 |
| 7 | `prioridad_correccion_templates` | choice | `quitar_mkdefault_options` (0.85) vs `usar_mkbefore` (0.12) | conf. 0.80 | F-01 |
| 8 | `fuga_uuid_publico` | choice | `sanitizar_docs_publicas` (0.71) vs `sanitizar_y_rotar` (0.29) | conf. 0.61 | F-02 |
| 9 | `gh_worktrunk_alcance` | choice | `mantener_solo_dev` (0.93) | conf. 0.91 | Decisión documentada; no hallazgo |
| 10 | `loadcredential_sops_ok` | predicate | 0.85 (correcto usar root 0400 + LoadCredential) | — | Verificado; sin bug |
| 11 | `cobertura_perfiles` | score | 2.29 / 4 (2: 44%, 3: 37%) | conf. 0.49 | Cobertura global |
| 12 | `coherencia_docs_codigo` | score | 1.17 / 4 (1: 78%) | conf. 0.81 | F-12 |

---

## 7. Recomendaciones priorizadas

### P1 — Antes de publicar/provisionar hosts nuevos

1. **Corregir F-01**: quitar `lib.mkDefault` de `fileSystems."/".options` y `"/nix".options` en los 4 templates Btrfs (o usar `mkBefore`); añadir check de evaluación que exija `subvol=@`/`subvol=@nix` + `x-initrd.mount`. Verificar con:
   ```bash
   for h in enerbypc enerbydev enerbywork enerbyserver; do
     nix eval --json ".#nixosConfigurations.$h.config.fileSystems" \
       --apply 'fs: builtins.mapAttrs (_: v: v.options) fs'
   done
   ```
2. **Corregir F-02**: sanitizar UUID real, tamaños de RAM/swap y ruta de keyfile en `README.md`, `docs/public/storage-hibernation.md` y `docs/public/validation.md`; usar placeholders; valorar rotación/renombrado del mapper LUKS de la VM. Añadir comprobación en CI que detecte UUIDs LUKS en docs públicas.
3. **Corregir F-03**: fijar `services.avahi.openFirewall = false` en `enerbywork` (y decidir pc/dev), actualizar docs y ejecutar eval para confirmar `allowedUDPPorts = []`.
4. **Corregir F-04**: documentar/bootstrap de contraseña (`passwd enerby` desde consola/root/live) y/o integrar `hashedPasswordFile`/`initialHashedPassword` con sops; mantener `wheelNeedsPassword=true`.
5. **Corregir F-05**: parametrizar la interfaz LAN (`dendritic.lanInterface` o módulo local de hardware) y eliminar la dependencia de un `lan0` inexistente; añadir validación/documentación de provisión.
6. **Corregir F-06**: cerrar 22 público en `enerbyservice` y dejar SSH por `tailscale0`/VPN (o documentar explícitamente la excepción); eliminar la duplicación de `trustedInterfaces`.

### P2 — Antes de operar servidores/hardware real

7. **F-07**: actualizar runbook de hardware para fusionar `boot.initrd.luks.devices`, swap LUKS y `boot.resumeDevice`; añadir placeholders/comentarios y verificación de placeholders.
8. **F-08**: importar `hardening-common` en `enerbyserver`, restringir NFS a la LAN real y revisar el aislamiento del runner `host:host`/Docker.
9. **F-09**: ordenar `dokploy-firewall-guard` antes de `dokploy-bootstrap` y verificar las reglas raw tras recarga.
10. **F-10**: documentar/configurar drivers GPU y VA-API en `enerbypc` según hardware real.

### P3 — Mejoras de coherencia y endurecimiento

11. **F-11**: decidir `services.tailscale.openFirewall = true` (UDP 41641) o documentar DERP/relay; validar `tailscale netcheck`.
12. **F-12**: corregir `secrets/service/` en docs, marcar/actualizar auditorías internas históricas y unificar el runbook de provisión.
13. **F-13/F-14**: confirmar alcance de apps GUI en `enerbywork`; considerar TLS interno/reverse proxy para Forgejo/Grafana y reducir export NFS.

---

## 8. Conclusión

La configuración cumple la mayor parte de los perfiles solicitados y mantiene una separación Dendritic clara: los aspectos se importan por nombre, no hay `specialArgs`, Home Manager está embebido correctamente, los cinco hosts evalúan y la matriz CLI/IA/zsh/GUI/SSH/welcome está verificada por evaluación. Las decisiones de `gh`/`worktrunk` solo en `enerbydev`, GUI solo en los 3 COSMIC y exclusión de GUI en headless están documentadas y son coherentes con el código.

No obstante, **no está lista para provisionar hosts nuevos sin corregir F-01, F-02, F-03, F-04, F-05, F-06 y F-07**: hay un bug real de opciones de montaje Btrfs en los 4 templates, una fuga de UUID/hardware real en documentación pública, una contradicción de firewall en `enerbywork`, un bloqueo de bootstrap de contraseña, una interfaz LAN inexistente en `enerbyserver` y una exposición SSH 22 en `enerbyservice` no alineada con el requisito estricto. El estado de `classify` recomienda priorizar estas correcciones antes de la publicación/provisión; la cobertura de perfiles se puntúa en 2.29/4 y la coherencia docs-código en 1.17/4, principalmente por los desfases documentados en este informe.

**Cumplimiento de reglas de la tarea**: solo se modificaron archivos bajo `audits/`; no se tocaron módulos Nix, scripts, docs ni submódulos; no se ejecutaron builds pesados, `nixos-rebuild`, `nix flake update` ni instalaciones. La evidencia de `classify` está en `audits/classify/`.
