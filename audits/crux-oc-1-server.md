# Auditoría de servidor / edge / workstation — `crux-oc-1-server`

| Metadato | Valor |
|---|---|
| Auditor (modelo) | `opencode/crux-alpha-free` (Crux-Alpha Free) |
| Slug | `crux-oc-1-server` |
| Fecha de auditoría | 2026-12-30 (UTC) |
| Rama de trabajo | `docs/audit-crux-oc-1-server` |
| Worktree | `/home/enerby/audit-worktrees/crux-oc-1-server` |
| Repositorio remoto | `origin` → `https://github.com/enerBydev/nixos-dendritic.git` |
| Commit base | `f7b79aca2b0f0b433121d8dc69131948325ef800` (`f7b79ac`, sobre `dev`) |
| nixpkgs evaluado | `c0e0185d28c3e3e945c9a937dc59cc1f7ea5c684` (`nixos-26.11`) |
| Nix CLI | `nix (Nix) 2.35.6` |
| Alcance principal | `enerbywork`, `enerbyserver`, `enerbyservice` (hardening, red, servicios, secretos) |
| Alcance transversal | Los 5 hosts, CI, secretos, documentación y submódulos `docs/public`, `docs/internal` |
| Tipo | Auditoría estática + evaluación Nix + verificación de fuentes; sin despliegue en vivo |

> **Regla de confidencialidad aplicada:** no se imprime ni copia al informe ningún valor descifrado de
> secretos, ni claves privadas. La inspección con `sops -d` se limitó a metadatos (longitud, formato,
> comparación de hashes y patrones de placeholder). Los UUID de hardware se citan solo cuando ya están
> publicados en el propio repositorio.

---

## 1. Resumen ejecutivo

El repositorio muestra una madurez notable para una infraestructura unipersonal: arquitectura Dendritic
limpia, los tres hosts del alcance **evalúan correctamente**, `nix flake check --no-build` pasa, el servidor
tiene un **build completo previo exitoso** (con validación de configuración de Alloy incluida), SSH está
bien endurecido, los secretos están cifrados con `sops-nix`/age y el bootstrap de Dokploy usa versión
pineada con **hash verificado** y una regla raw de contención del puerto 3000.

Sin embargo, la auditoría confirma **dos debilidades altas** y varias medias que conviene cerrar antes de
desplegar `enerbyserver` o `enerbyservice`:

1. **`lan0` es una interfaz fantasma (ALTA).** Todas las reglas de firewall del servidor, incluida la del
   SSH 22, se generan con `-i lan0`, pero el repositorio no define, renombra ni crea ninguna interfaz
   `lan0` (`networking.interfaces = {}`). En una NIC real (`eth0`/`enp*`) **no se abre ningún puerto**:
   el servidor puede quedar inadministrable por red en el primer arranque (fail-closed), mientras la
   documentación presenta esos puertos como operativos. Además, cuando se cumpla la instrucción de
   "renombrar la NIC a `lan0`", se activará de golpe una superficie amplia (NFS `192.168.0.0/16`,
   Prometheus/Loki sin auth, Forgejo, Harmonia, Samba) sobre la LAN real.
2. **`enerbyserver` no importa ningún módulo de hardening (ALTA).** La evaluación efectiva da
   `fail2ban=false`, `security.apparmor.enable=false`, `security.auditd.enable=false` y cero sysctls de
   hardening, pese a ser el host con más servicios, Docker y un runner CI con runtime `host` y `docker`.
3. **Docker + forgejo-runner con runtime host y docker (MEDIA-ALTA).** Los jobs tienen acceso al daemon
   Docker (equivalente a root) y los puertos publicados por contenedores eluden el firewall de entrada de
   NixOS; en el servidor no existe ninguna regla de contención equivalente a la de Dokploy.
4. **Las claves age privadas de los tres hosts viven centralizadas y online en el host de administración**
   (`~enerby/nixos-secrets/`, permisos 0700/0600 correctos), mientras la documentación las describe como
   "resguardo offline". Comprometer el workstation de desarrollo compromete el material de descifrado de
   work, server y service.
5. **El bootstrap de Dokploy no está validado en NixOS y su guard tiene una ventana de carrera.** El hash
   del instalador es correcto, pero el instalador oficial asume un sistema FHS con `/etc/systemd/system`
   escribible (en NixOS es un symlink de solo lectura), no fija `ADVERTISE_ADDR`, y el guard de iptables
   se ordena *después* de Docker, por lo que el puerto 3000 puede publicarse antes de que la regla raw
   exista en el arranque.

Otros hallazgos relevantes: export NFS a `192.168.0.0/16` (MEDIA), bootstrap de contraseña/sudo del
usuario sin declarar (MEDIA), UDP 5353/Avahi abierto en `enerbywork` pese a declararse "sin puertos"
(BAJA), conflicto entre `rp_filter` estricto y `checkReversePath=loose` en el edge (BAJA-MEDIA), y un
UUID LUKS real de `enerbydev` publicado en la documentación pública (BAJA-MEDIA, transversal).

**Estado de la verificación automática:** 12 preguntas `classify` ejecutadas y guardadas en
`audits/classify/crux-oc-1-server-01-{input,output}.json`; las 12 clasificaciones volvieron con
confianza ≥ 0.73 (diez con ≥ 0.93).

---

## 2. Metodología, comandos y límites

### 2.1 Procedimiento

1. Preparación del worktree con `wt` (verificado con `wt list`), carga de reglas del repositorio
   (`AGENTS.md`) y de la `nix-super-skill` vendoreada; las herramientas MCP `nix.*` no están disponibles
   en esta sesión, así que se usó la **CLI de Nix (fallback documentado en USAGE.md)**.
2. Barrido total con `git ls-files` (102 archivos rastreados) y de los submódulos inicializados
   (`docs/public`: 10 archivos; `docs/internal`: 26), más `rg` sobre todo el repositorio.
3. Lectura completa de los 40 archivos explícitamente solicitados y de 28 archivos transversales
   adicionales; barrido de seguridad del resto.
4. Evaluación Nix de valores efectivos (no solo sintaxis):
   - `nix eval --raw .#nixosConfigurations.<host>.config.system.build.toplevel.drvPath` en
     `enerbyserver`, `enerbyservice`, `enerbywork` (los tres produjeron drvPath; ver §3).
   - Evaluaciones JSON agregadas de firewall, hardening, servicios, versiones, secretos y unidades.
   - `nix flake check --no-build` → **all checks passed** (exit 0; warning esperado `unknown flake output 'modules'`).
5. Inspección del código real de nixpkgs fijado en el flake
   (`/nix/store/4z9j24800...-source`, rev `c0e0185`) para confirmar opciones y comportamiento:
   firewall, Grafana, Alloy, forgejo-runner, Harmonia, sops-nix, Avahi, COSMIC, Forgejo.
6. Inspección del **script de firewall generado** para `enerbyserver`, `enerbyservice` y `enerbywork`
   (artefacto del sistema construido y/o derivación evaluada).
7. Verificación criptográfica/estructural de secretos con `sops` 3.13.3 y la clave age local del servidor,
   extrayendo únicamente metadatos (longitud, formato, comparación de hash con el respaldo).
8. Descarga del `install.sh` de Dokploy v0.31.13 para verificar el hash SRI y auditar su comportamiento
   (sin ejecutarlo).
9. Contraste de documentación (`docs/public`, runbooks) contra código y valores evaluados.
10. Clasificación formal de decisiones con la herramienta nativa `classify` (12 preguntas).

### 2.2 Límites de la auditoría

- **No se ejecutó `nixos-rebuild switch`, ni builds pesados, ni `nix flake update`, ni se modificó código.**
  Solo evaluación, `flake check --no-build`, lectura, `curl` y `sops -d` con redacción.
- `enerbyserver`, `enerbyservice` y `enerbywork` son **plantillas no desplegadas** (el host real de esta
  sesión es `enerbydev`, `hostname=nixos`). No hay sockets ni servicios runtime que inspeccionar; las
  conclusiones de comportamiento se basan en valores evaluados, código de módulos, scripts generados y el
  build previo documentado. Los aspectos que dependen del primer arranque (registro Tailscale, creación de
  admin Forgejo/Grafana, `smbpasswd`, swarm de Dokploy) se señalan como pendientes de validación en vivo.
- El informe se publicará en una rama del repositorio **público**, por lo que se omiten valores secretos y
  se minimizan datos internos; las únicas cadenas de hardware citadas son UUID que ya están públicos en
  `docs/public` y `README.md`.

---

## 3. Evidencia de validación reproducida

### 3.1 Evaluación de hosts (exit 0 en los tres)

```text
enerbyserver  /nix/store/f1069q1jcb0msniy8dagv883irz9ffcj-nixos-system-enerbyserver-26.11.20261228.c0e0185.drv
enerbyservice /nix/store/k70zv5bgz4gvl2qwwxjp05q3gllglgl6vj-nixos-system-enerbyservice-26.11.20261228.c0e0185.drv
enerbywork    /nix/store/096ci3kqdpay8nswnp66y2vlbsrx3prc-nixos-system-enerbywork-26.11.20261228.c0e0185.drv
```

`nix flake check --no-build` (2026-12-30):

```text
checking flake output 'packages'...
checking flake output 'modules'...
warning: unknown flake output 'modules'
all checks passed!
EXIT=0
```

El registro `docs/internal/validation/build-enerbyserver.log` muestra el **build completo exitoso** del
sistema de servidor, incluyendo las derivaciones `alloy-config-checked.drv` (validación `alloy validate`
en build), `config.ini.drv` de Grafana, `smb.conf`, unidades Forgejo/Grafana/Alloy/Samba y el toplevel
`/nix/store/ip5im09c...-nixos-system-enerbyserver-...`.

### 3.2 Versiones efectivas (evaluadas)

| Componente | Versión | Host |
|---|---:|---|
| Kernel | 6.18.71 | los tres |
| Grafana (+ plugins `prometheus`, `loki`) | 13.3.4 | server |
| Prometheus | 3.16.0 | server |
| Loki | 3.7.10 | server |
| Grafana Alloy | 1.22.1 | server |
| Harmonia | 3.3.0 | server |
| Forgejo / forgejo-runner | 15.0.15 / 13.3.0 | server |
| Samba | 4.25.1 | server |
| Docker | 29.10.2 | server, service |
| Tailscale | 1.106.3 | work, server, service |

### 3.3 Verificación de secretos (solo metadatos)

Con `SOPS_AGE_KEY_FILE` apuntando a la clave local del servidor y sin imprimir valores:

| Clave | Longitud | Resultado estructural |
|---|---:|---|
| `grafana-admin` | 32 | No es `admin`; cadena aleatoria con charset base64-ish |
| `grafana-secret-key` | 64 | Aleatoria, charset base64-ish |
| `harmonia-cache-key` | 109 | Formato `nombre:base64` válido; `nombre=enerbyserver-cache-1`; **coincide** con el archivo de respaldo fuera del repo; la pública coincide con `docs/public/secrets.md:51` |
| `forgejo-runner-token` | 36 | **Es exactamente** el placeholder documentado (cadena `dummy-…-rotate-me`, redactada en este informe) |
| `example` | 29 | Valor de ejemplo no sensible |

No se encontraron claves privadas, tokens de GitHub ni contraseñas en claro con el barrido de patrones
(`git grep`), consistente con el `gitleaks` limpio de `docs/internal/validation/local-check.log`.

### 3.4 Hash del instalador Dokploy

```text
URL: https://github.com/Dokploy/dokploy/releases/download/v0.31.13/install.sh
sha256 (hex): 2e15709f7d8098e75f32a529f92de04351f0422b3235560e5cc7a323ac147aad
SRI calculado: sha256-LhVwn32AmOdfMqUp+S3gQ1HwQisyNVYOXMejI6wUeq0=
SRI en modules/aspects/edge-dokploy.nix:7: sha256-LhVwn32AmOdfMqUp+S3gQ1HwQisyNVYOXMejI6wUeq0=
```

**Coincidencia exacta.** La release fijada (v0.31.13, 2026-12-19) tiene 11 días; la última es
**v0.32.1** (2026-12-28, consultado en la API pública de GitHub).

---

## 4. Matriz de cobertura de archivos

Leyenda: **[L]** lectura completa del archivo; **[B]** barrido de seguridad (`rg`/`git grep`/listado) con
lectura de las secciones relevantes; **[E]** verificación adicional por evaluación Nix o código de
nixpkgs. La matriz completa de los 102 archivos del repositorio principal y los 36 de submódulos se
generó a partir de `git ls-files` y se incluye al final de esta sección.

### 4.1 Archivos del enunciado (foco obligatorio)

| Archivo | Estado | Qué se verificó / resultado |
|---|---|---|
| `modules/hosts/enerbywork.nix` | [L][E] | Composición, firewall por defecto, imports; sin reglas de puerto propias |
| `modules/hosts/enerbyserver.nix` | [L][E] | Firewall `lan0` (líneas 29-35), imports (no incluye hardening), DHCP, timezone |
| `modules/hosts/enerbyservice.nix` | [L][E] | Imports `hardening-edge`+`edge-dokploy`+`secrets-sops`; sin bloque de firewall propio |
| `modules/aspects/openssh.nix` | [L][E] | Solo llave, root no, `AllowUsers`, `openFirewall=false`, algoritmos efectivos modernos |
| `modules/aspects/network-manager.nix` | [L] | NM + grupo `networkmanager` |
| `modules/aspects/tailscale.nix` | [L][E] | `trustedInterfaces=[tailscale0]`, `openFirewall=false`; sin authKey |
| `modules/aspects/desktop-cosmic.nix` | [L] | COSMIC + greeter + xkb `latam/nodeadkeys` |
| `modules/aspects/audio-pipewire.nix` | [L] | PipeWire/ALSA; rtkit |
| `modules/aspects/printing.nix` | [L][E] | CUPS; dispara Avahi por dependencias del módulo |
| `modules/aspects/hardening-common.nix` | [L][E] | fail2ban, AppArmor, auditd, sysctl; **solo importado por work/edge** |
| `modules/aspects/hardening-workstation.nix` | [L][E] | Importa common; firewall listas vacías |
| `modules/aspects/hardening-edge.nix` | [L][E] | 22/80/443 TCP + 443 UDP; duplica `trustedInterfaces` |
| `modules/aspects/secrets-sops.nix` | [L][E] | age keyFile, `generateKey=false`, validación; sin secretos en work/service |
| `modules/aspects/server-secrets.nix` | [L][E] | 4 secretos sops, propietarios/modos 0400, defaultSopsFile |
| `modules/aspects/server-monitoring.nix` | [L][E] | Prometheus/Grafana/Loki/Alloy; binds, plugins, provisioning, config Alloy |
| `modules/aspects/server-nas.nix` | [L][E] | Samba, NFS, puertos fijos, `all_squash`, rango /16 |
| `modules/aspects/server-cache.nix` | [L][E] | Harmonia bind 0.0.0.0:5000, clave de firma, GC |
| `modules/aspects/server-ci.nix` | [L][E] | Docker, Forgejo, runner token/uuid/runtimes, `checkReversePath=loose` |
| `modules/aspects/edge-dokploy.nix` | [L][E] | Pin/hash instalador, bootstrap oneshot, guard raw v4/v6 |
| `modules/aspects/work-browser.nix` | [L][E] | Firefox ESR + políticas |
| `modules/aspects/thunderbird.nix` | [L] | Habilitación simple |
| `modules/aspects/filesystem-btrfs.nix` | [L] | autoScrub mensual |
| `modules/aspects/power-hibernation.nix` | [L][E] | Assertion `boot.resumeDevice`; los hardware de work/server lo definen por defecto |
| `modules/aspects/home/gui-apps.nix` | [L] | Sublime4 + Obsidian |
| `modules/aspects/home/work-apps.nix` | [L] | LibreOffice + KeePassXC |
| `modules/aspects/home/cli-core.nix` | [L] | starship/zoxide/fzf/broot/atuin/yazi/carapace/direnv |
| `modules/aspects/home/ai-agents.nix` | [L] | claude-code + opencode |
| `modules/aspects/home/user-base.nix` | [L] | HM user, git identidad, branch `main` |
| `modules/aspects/home/zsh.nix` | [L] | Historial + hook de bienvenida SSH |
| `modules/_hardware/enerbywork.nix` | [L] | Plantilla Btrfs/LUKS placeholder + resume |
| `modules/_hardware/enerbyserver.nix` | [L] | Idem; sin UUID real |
| `modules/_hardware/enerbyservice.nix` | [L] | Plantilla VPS ext4/GRUB, sin swap/hibernación |
| `secrets/server/example.yaml` | [L][E] | Archivo SOPS real (age); metadatos de descifrado verificados |
| `.sops.yaml` | [L] | 3 recipients age y reglas por ruta |
| `docs/public/hosts.md` | [L] | Matriz de hosts; inconsistencia `secrets/service/` y 5353 |
| `docs/public/secrets.md` | [L] | Modelo sops, clave pública Harmonia, estado de secretos |
| `docs/public/operations.md` | [L] | Bootstrap, red, servicios, matriz de puertos, Dokploy |
| `docs/public/storage-hibernation.md` | [L] | Btrfs/hibernación; **contiene UUID LUKS real** (líneas 14, 42, 45) |
| `docs/internal/runbooks/pending-and-risks.md` | [L] | Pendientes reconocidos (lan0, token, smbpasswd, Dokploy) |
| `docs/internal/runbooks/secrets-and-keys.md` | [L] | Ubicación de claves y estado; llama "offline" al respaldo local |

### 4.2 Archivos transversales adicionales revisados en profundidad

| Archivo | Estado | Nota |
|---|---|---|
| `flake.nix` | [L] | Inputs pineados por lock; `import-tree ./modules` |
| `modules/hosts.nix` | [L][E] | `nixosSystem` sin `specialArgs`; los aspectos toman `inputs` del closure de flake-parts |
| `modules/systems.nix` | [L] | `flakeModules.modules` + x86_64-linux |
| `modules/options.nix` | [L] | `dendritic.userName`, clave SSH pública por defecto |
| `modules/hosts/enerbydev.nix` | [L][E] | Abre 22 global; Docker/libvirt; sin hardening |
| `modules/hosts/enerbypc.nix` | [L][E] | Abre 22 global; sin Tailscale/hardening |
| `modules/_hardware/enerbydev.nix`, `enerbypc.nix` | [L] | Plantillas sanitizadas (sin UUID) |
| `modules/aspects/base.nix` | [L][E] | `allowUnfree`, `trusted-users root @wheel`, timezone por defecto |
| `modules/aspects/user-enerby.nix` | [L][E] | UID 1000, wheel, clave autorizada, HM común |
| `modules/aspects/firefox.nix` | [L] | Firefox normal en pc/dev |
| `modules/aspects/dev-infra.nix` | [L] | Docker+libvirt, `checkReversePath=loose`, grupos docker/libvirtd |
| `modules/aspects/dev-databases.nix` | [L] | Solo paquetes CLI (sin servicios de BD expuestos) |
| `modules/aspects/gaming-geforcenow.nix` | [L] | Flatpak + remoto NVIDIA; timer semanal |
| `modules/aspects/home/dev-cli.nix` | [L] | gh + worktrunk + CLIs |
| `modules/_lib/mk-ssh-welcome.nix` | [L] | Banner solo interactivo; no expone secretos |
| `modules/dev/devshell.nix` | [L] | DevShell con gitleaks/actionlint/yamllint/shellcheck/sops/age/jq |
| `scripts/ci/check.sh` | [L] | 7 pasos; eval de 5 hosts |
| `scripts/ci/check-branch-policy.sh` | [L] | Patrones de ramas |
| `scripts/github/configure-branch-protection.sh` | [L] | Checks requeridos, `enforce_admins`, 0 reviews (unipersonal) |
| `scripts/use-local-hardware.sh` | [L] | `cp` + `skip-worktree`; no es frontera de seguridad |
| `.github/workflows/ci.yml` | [L] | Acciones pineadas por SHA, `contents: read`, credenciales no persistidas |
| `.github/workflows/host-build.yml` | [L] | Build manual por host |
| `.github/workflows/pr-policy.yml` | [L] | Política de ramas/título |
| `.github/workflows/release-please.yml` | [L] | Permisos de escritura solo en release |
| `.github/workflows/sync-main-to-dev.yml` | [L] | Back-merge con validación de tag y ancestro |
| `.github/dependabot.yml` | [L] | Actions semanal → dev |
| `.gitignore` | [L] | Ignora `*.age`, `*.key`, descifrados, `.env` |
| `SECURITY.md` | [L] | Política de reporte y modelo de secretos |
| `README.md` | [L] | Estado, hosts, clasificación previa; UUID real en línea 23; sección de publicación desactualizada |
| `docs/public/architecture.md` | [L] | Arquitectura Dendritic consistente con el código |
| `docs/public/ci-cd.md` | [L] | CI/CD; lista de prefijos ligeramente distinta al script |
| `docs/public/validation.md` | [L] | Evidencias; UUID real en línea 15 |
| `docs/internal/validation/build-enerbyserver.log` | [L] | Build exitoso + `alloy-config-checked` |
| `docs/internal/validation/local-check.log` | [L] | Check local completo y drvPath coincidentes |
| `docs/internal/decisions/classify/callA-input.json` y `callC-input.json` | [B] | Contexto de decisiones previas (no se reutilizan como evidencia primaria) |

### 4.3 Resto de archivos rastreados (barrido de seguridad)

La siguiente tabla se genera automáticamente con `git ls-files`; cada archivo no listado en §4.1/§4.2
fue barrido con `rg` en busca de puertos, binds, secretos, tokens, servicios y rutas peligrosas, y se
leyó cuando el barrido lo justificó (scripts, workflows, configuración CI).

| Archivo | Revisión | Nota |
|---|---|---|
| `.editorconfig` | [B] | Barrido de seguridad (git ls-files + rg); sin hallazgo relevante |
| `.github/CODEOWNERS` | [B] | Barrido: plantilla/metadato de GitHub; sin ejecución |
| `.github/ISSUE_TEMPLATE/bug_report.yml` | [B] | Barrido: plantilla/metadato de GitHub; sin ejecución |
| `.github/ISSUE_TEMPLATE/config.yml` | [B] | Barrido: plantilla/metadato de GitHub; sin ejecución |
| `.github/ISSUE_TEMPLATE/feature_request.yml` | [B] | Barrido: plantilla/metadato de GitHub; sin ejecución |
| `.github/ISSUE_TEMPLATE/host_change.yml` | [B] | Barrido: plantilla/metadato de GitHub; sin ejecución |
| `.github/PULL_REQUEST_TEMPLATE.md` | [B] | Barrido: plantilla/metadato de GitHub; sin ejecución |
| `.gitmodules` | [B] | Barrido de seguridad (git ls-files + rg); sin hallazgo relevante |
| `.opencode/skill/nix-super-skill/skill.yaml` | [B] | Barrido: configuración YAML; validada por yamllint/CI |
| `.opencode/skills/nix-super-skill/LICENSE.nix-super-skill` | [B] | Barrido de seguridad (git ls-files + rg); sin hallazgo relevante |
| `.release-please-manifest.json` | [B] | Barrido: metadato/configuración JSON |
| `.yamllint.yml` | [B] | Barrido: configuración YAML; validada por yamllint/CI |
| `CHANGELOG.md` | [B] | Barrido: documentación; revisada para consistencia |
| `CONTRIBUTING.md` | [B] | Barrido: documentación; revisada para consistencia |
| `LICENSE` | [B] | Barrido de seguridad (git ls-files + rg); sin hallazgo relevante |
| `flake.lock` | [B] | Barrido de seguridad (git ls-files + rg); sin hallazgo relevante |
| `modules/aspects/dev-architecture.nix` | [B] | Barrido: toolchain/paquetes de desarrollo; sin puertos ni secretos |
| `modules/aspects/dev-c.nix` | [B] | Barrido: toolchain/paquetes de desarrollo; sin puertos ni secretos |
| `modules/aspects/dev-dotnet.nix` | [B] | Barrido: toolchain/paquetes de desarrollo; sin puertos ni secretos |
| `modules/aspects/dev-infra-packages.nix` | [B] | Barrido: toolchain/paquetes de desarrollo; sin puertos ni secretos |
| `modules/aspects/dev-java.nix` | [B] | Barrido: toolchain/paquetes de desarrollo; sin puertos ni secretos |
| `modules/aspects/dev-node.nix` | [B] | Barrido: toolchain/paquetes de desarrollo; sin puertos ni secretos |
| `modules/aspects/dev-python.nix` | [B] | Barrido: toolchain/paquetes de desarrollo; sin puertos ni secretos |
| `modules/aspects/dev-rust.nix` | [B] | Barrido: toolchain/paquetes de desarrollo; sin puertos ni secretos |
| `modules/aspects/gaming-steam.nix` | [B] | Barrido: apps/ocio de usuario; sin servicios de red |
| `modules/aspects/home/dev-design-apps.nix` | [B] | Barrido: toolchain/paquetes de desarrollo; sin puertos ni secretos |
| `modules/aspects/home/gaming-apps.nix` | [B] | Barrido: apps/ocio de usuario; sin servicios de red |
| `modules/aspects/home/gaming-mangohud.nix` | [B] | Barrido: apps/ocio de usuario; sin servicios de red |
| `modules/aspects/home/multimedia-apps.nix` | [B] | Barrido: paquetes/config Home Manager; sin superficie de red |
| `modules/aspects/multimedia-obs.nix` | [B] | Barrido: apps/ocio de usuario; sin servicios de red |
| `modules/dev/formatter.nix` | [B] | Barrido: módulo Nix; sin hallazgo de red/secretos |
| `release-please-config.json` | [B] | Barrido: metadato/configuración JSON |
| `scripts/ci/check-conventional-title.sh` | [B] | Barrido: script auxiliar; revisado con shellcheck en CI |

### 4.4 Submódulos de documentación

| Submódulo | Archivo | Revisión | Nota |
|---|---|---|---|
| `docs/public` | `.github/CODEOWNERS` | [B] | Owners del submódulo |
| `docs/public` | `README.md` | [B] | Índice de la documentación pública |
| `docs/public` | `architecture.md` | [L] | Documentación pública revisada en consistencia con el código |
| `docs/public` | `ci-cd.md` | [L] | Documentación pública revisada en consistencia con el código |
| `docs/public` | `hosts.md` | [L] | Documentación pública revisada en consistencia con el código |
| `docs/public` | `operations.md` | [L] | Documentación pública revisada en consistencia con el código |
| `docs/public` | `secrets.md` | [L] | Documentación pública revisada en consistencia con el código |
| `docs/public` | `storage-hibernation.md` | [L] | Documentación pública revisada en consistencia con el código |
| `docs/public` | `tools.md` | [B] | Catálogo de herramientas; sin superficie de red |
| `docs/public` | `validation.md` | [L] | Documentación pública revisada en consistencia con el código |
| `docs/internal` | `.github/CODEOWNERS` | [B] | Owners del submódulo privado |
| `docs/internal` | `README.md` | [B] | Índice interno |
| `docs/internal` | `decisions/classify/callA-input.json` | [B parcial] | Contexto classify de arquitectura |
| `docs/internal` | `decisions/classify/callA-output.json` | [B] | Salida classify previa |
| `docs/internal` | `decisions/classify/callB-input.json` | [B] | Contexto classify previa |
| `docs/internal` | `decisions/classify/callB-output.json` | [B] | Salida classify previa |
| `docs/internal` | `decisions/classify/callC-input.json` | [B parcial] | Estado final implementado; usado como contexto |
| `docs/internal` | `decisions/classify/callC-output.json` | [B] | Salida classify previa |
| `docs/internal` | `infrastructure/hardware/enerbydev-full.nix` | [B] | Hardware real privado; no se cita ni copia al informe público |
| `docs/internal` | `research/00-plan.md` | [B] | Plan de investigación |
| `docs/internal` | `research/01-enerbypc.md` | [B] | Investigación de enerbypc (fuera de foco) |
| `docs/internal` | `research/audit-cicd.md` | [B] | Auditoría CI/CD de otra sub-tarea |
| `docs/internal` | `research/audit-dendritic.md` | [B] | Auditoría arquitectónica de otra sub-tarea |
| `docs/internal` | `research/audit-requisitos.md` | [B] | Trazabilidad de requisitos |
| `docs/internal` | `runbooks/pending-and-risks.md` | [L] | Runbook de riesgos/pendientes; base de varios hallazgos reconocidos |
| `docs/internal` | `runbooks/secrets-and-keys.md` | [L] | Runbook de claves y estado de secretos; revisado |
| `docs/internal` | `validation/README.md` | [B] | Índice de evidencias |
| `docs/internal` | `validation/build-enerbyserver.log` | [L] | Build del servidor; revisado (alloy validate/Grafana) |
| `docs/internal` | `validation/build-enerbyservice.log` | [B] | Registro de build del edge |
| `docs/internal` | `validation/build-enerbywork.log` | [B] | Registro de build de work |
| `docs/internal` | `validation/ci-policy-tests.txt` | [B] | 10/10 pruebas de política |
| `docs/internal` | `validation/dry-run-enerbydev.log` | [B] | Dry-run del host dev |
| `docs/internal` | `validation/fresh-clone-features.txt` | [B] | Verificación de clon limpio |
| `docs/internal` | `validation/fresh-clone.txt` | [B] | Verificación de clon limpio |
| `docs/internal` | `validation/local-check.log` | [L parcial] | Check local completo; drvPath y gitleaks revisados |
| `docs/internal` | `workflows/subagents.md` | [B] | Notas de orquestación de subagentes |

---

## 5. Hallazgos detallados

Escala: **Crítica** (compromiso/expulsión inmediata), **Alta** (riesgo serio o bloqueo probable en
producción), **Media** (defensa en profundidad / operación / exposición acotada), **Baja**
(higiene/consistencia), **Informativa**.

### A-01 — `lan0` es una interfaz inexistente: reglas de firewall muertas y riesgo de bloqueo remoto

- **Severidad:** **Alta** (disponibilidad/lockout + falsa superficie documentada).
- **Classify:** `lan0_firewall = alto_bloqueo_remoto_y_doc_enganosa`, confianza **1.00**.
- **Estado:** No reconocido como tal en los runbooks (solo se menciona "ajustar lan0"); la documentación
  pública lo presenta como una LAN operativa.

**Evidencia en código:**

- `modules/hosts/enerbyserver.nix:26-35`:
  ```nix
  # ...la interfaz LAN lógica "lan0" (ajustar al nombre real de la NIC).
  networking.firewall = {
    enable = true;
    allowedTCPPorts = [ ];
    allowedUDPPorts = [ ];
    interfaces.lan0.allowedTCPPorts = [ 22 ];
  };
  ```
- Los aspectos de servicio cuelgan **todos** sus puertos de `interfaces.lan0`:
  - `server-monitoring.nix:32-35` → 3001, 9090.
  - `server-nas.nix:60-77` → 139, 445, 111, 2049, 20048, 32765, 32769 TCP/UDP.
  - `server-ci.nix:63` → 3000.
  - `server-cache.nix:19` → 5000.
- No existe ninguna definición, rename udev/systemd de `lan0`:
  `rg -n "interfaces\.lan0\s*=|lan0 =|Name=|eth0|enp|systemd.link" modules/` no devuelve definición de
  interfaz (solo comentarios y reglas de firewall).
- Evaluación efectiva:
  ```json
  networking.interfaces = {}
  firewall.allInterfaces.default.allowedTCPPorts = []
  firewall.allInterfaces.lan0.allowedTCPPorts =
    [22,111,139,445,2049,3000,3001,5000,9090,20048,32765,32769]
  ```
- El script de firewall **generado** para el sistema
  (`/nix/store/2jrpmz1gvihfjyxnbmlibcdzxg1bvv9w-firewall-start/bin/firewall-start`) confirma que las
  reglas solo aplican a esa interfaz:
  ```text
  70: ip46tables -A nixos-fw -i tailscale0 -j nixos-fw-accept
  78: ip46tables -A nixos-fw -p tcp --dport 22   -j nixos-fw-accept -i lan0
  83: ... --dport 3000 ... -i lan0
  84: ... --dport 3001 ... -i lan0
  86: ... --dport 9090 ... -i lan0
  ...
  148: ip46tables -A INPUT -j nixos-fw   (cadena que termina en nixos-fw-log-refuse/DROP)
  ```

**Impacto:**

1. Con `networking.useDHCP = true` y una NIC real `eth0`/`enp*`, el tráfico LAN entra por la interfaz
   por defecto, donde `allowedTCPPorts=[]`: **ni siquiera el SSH/22 es alcanzable por LAN**. El único
   acceso remoto previsto es Tailscale, pero `services.tailscale` no tiene `authKey`
   (`tailscale.nix:3-8`); el alta es interactiva (`operations.md:20`: `sudo tailscale up`). En un servidor
   headless sin consola remota (o con consola limitada), esto puede traducirse en **pérdida total de
   administración remota en el primer arranque**.
2. La postura actual es *fail-closed* (no hay exposición real mientras no exista `lan0`), pero la
   documentación afirma lo contrario: `docs/public/operations.md:71` lista los puertos como "abiertos
   sólo en lan0/tailscale0" y `docs/public/hosts.md:55` y `README.md:14` describen la LAN como
   `lan0` operativa. Esto genera una falsa expectativa de operación.
3. Cuando el operador siga la instrucción de "renombrar la NIC real a `lan0`"
   (`pending-and-risks.md:9`, `operations.md:26`), **todas** esas reglas se activarán a la vez sobre la
   LAN, incluyendo NFS con `192.168.0.0/16` (ver M-04), Prometheus y Loki sin autenticación (B-05) y
   Forgejo/ Harmonia en HTTP claro. El placeholder de hoy oculta la superficie objetivo de mañana.

**Recomendación:**

- Parametrizar la interfaz LAN real (opción `dendritic.serverLanInterface` o `networking.interfaces.<nic>`
  + `.useDHCP`), o crear el enlace `lan0` de forma declarativa con `systemd.network.links`/udev por MAC.
- No depender de un rename manual no declarado; si se mantiene `lan0` como nombre lógico, declararlo en
  Nix y documentar el mapeo MAC→nombre en el runbook de despliegue.
- Como salvaguarda de lockout, permitir 22 también en la interfaz primaria durante el aprovisionamiento
  (o usar una Tailscale auth key cifrada con `sops` y `tailscale up --auth-key ...`), y verificar acceso
  SSH antes de cerrar la consola.
- Corregir `operations.md:26,71`, `hosts.md:55` y `README.md:14` para indicar que la matriz de puertos
  LAN **solo aplica tras** definir/renombrar la NIC, y que en el estado de plantilla el servidor solo es
  accesible por consola/Tailscale.

**Referencias:** `modules/hosts/enerbyserver.nix:26-35`; `modules/aspects/server-{monitoring,nas,ci,cache}.nix`;
`docs/public/operations.md:19-27,64-71`; `docs/internal/runbooks/pending-and-risks.md:9`.

---

### A-02 — `enerbyserver` se ejecuta sin el baseline de hardening (fail2ban/AppArmor/auditd/sysctl)

- **Severidad:** **Alta** (defensa en profundidad en el host más complejo).
- **Classify:** `server_sin_hardening = alto_defensa_en_profundidad`, confianza **1.00**.

**Evidencia:**

- La lista de imports de `enerbyserver.nix:8-20` es: `base, filesystem-btrfs, power-hibernation,
  tailscale, openssh, server-monitoring, server-nas, server-cache, server-ci, server-secrets,
  user-enerby`. **No aparece `hardening-common` ni ningún `hardening-server`.**
- `hardening-common` solo es importado por `hardening-workstation.nix:4` y `hardening-edge.nix:4`
  (`rg "hardening-common" modules/`).
- Evaluación efectiva en `enerbyserver`:
  ```text
  services.fail2ban.enable = false
  security.apparmor.enable = false
  security.auditd.enable = false
  boot.kernel.sysctl (claves de hardening) = ausentes
  ```
  (el sysctl del servidor solo contiene claves de Docker/forwarding, p. ej.
  `net.ipv4.conf.all.forwarding=true`).
- En contraste, `enerbyservice` y `enerbywork` sí evalúan `true` en los tres y tienen los sysctl
  (`rp_filter=1`, redirects off, `kptr_restrict=2`, etc.).

**Impacto:** el servidor concentra el mayor número de servicios de red, un daemon Docker y un runner CI
con ejecución `host`; una vulnerabilidad en Forgejo, Samba, NFS, Grafana, Loki, Harmonia o en un job de
CI no cuenta con capas adicionales (AppArmor perfiles, auditd, fail2ban, parámetros de kernel). El
firewall por defecto mitiga la exposición remota directa, pero no cubre exploits locales, de servicios
expuestos por Tailscale o de contenedores.

**Recomendación:**

- Crear un `hardening-server` que importe `hardening-common` y ajuste lo necesario para Docker/NFS
  (por ejemplo `rp_filter=2` en las interfaces que lo requieran; ver B-02), y añadirlo a
  `enerbyserver.nix`.
- Validar tras `nixos-rebuild build` que AppArmor no rompe Samba/Forgejo/runner y que fail2ban puede
  observar el journal de SSH.
- Añadir reglas de auditoría mínimas (`security.auditd.rules`) para cambios en `/etc/ssh`, usuarios y
  montajes NFS/Samba.

---

### M-01 — Docker y forgejo-runner (runtimes `host`+`docker`) con bypass de firewall en el servidor

- **Severidad:** **Media-Alta** (riesgo de ejecución de código y exposición de puertos por contenedor).
- **Classify:** `docker_runner_riesgo = medio_alto_aceptado_pero_reducir`, confianza **0.75**
  (probabilidad 0.80 media-alta / 0.20 crítica).

**Evidencia:**

- `server-ci.nix:3-4`: `virtualisation.docker.enable = true;` y
  `networking.firewall.checkReversePath = "loose";`.
- `server-ci.nix:31-60`:
  ```nix
  services.forgejo-runner.instances.default = {
    settings.runner.labels = [ "docker:docker://node:24-bookworm" "host:host" ];
    runtimes = { docker = true; host = true; };
    hostPackages = [ nix git bash coreutils curl gawk gnused nodejs wget ];
  };
  ```
- El módulo de nixpkgs (`services/continuous-integration/forgejo-runner.nix:518-524`) añade el usuario
  del runner al grupo `docker` cuando el runtime docker está activo; el daemon Docker de NixOS escucha
  solo en `fd://` (evaluado: `docker.daemon.settings.hosts=["fd://"]`, sin TCP).
- Docker publica puertos mediante DNAT y la cadena `FORWARD`; las reglas `INPUT` del firewall de NixOS
  no filtran esos puertos publicados. A diferencia de `edge-dokploy.nix`, en el servidor **no existe
  ninguna regla raw/DOCKER-USER de contención**.

**Impacto:**

- Cualquier workflow o acción que se ejecute en el runner con etiqueta `host:host` corre directamente en
  el sistema (usuario `forgejo-runner` con `ExecPaths` sobre su state dir); los jobs `docker` obtienen
  un contenedor con acceso al socket del daemon y, por tanto, capacidad efectiva de root en el host
  (montando `/` o el socket). El propio `operations.md:55` lo reconoce: "los jobs corren con acceso al
  daemon Docker: no confiar en PRs no revisados".
- Un job (o una imagen comprometida) puede publicar puertos con `-p 0.0.0.0:...` que quedan accesibles
  en la interfaz real y/o Tailscale **eludiendo la matriz `lan0`**, que solo gobierna servicios del host.
- El registro de Forgejo está deshabilitado (`DISABLE_REGISTRATION=true`) y el repositorio es unipersonal,
  lo que reduce la probabilidad; de ahí la severidad media-alta y no crítica.

**Recomendación:**

- Eliminar la etiqueta/runtime `host` salvo necesidad explícita; usar solo jobs en contenedor y fijar
  imágenes digest. Si se requiere `host`, documentar que equivale a ejecutar código del repositorio en el
  servidor.
- Añadir una cadena `DOCKER-USER` (o reglas raw) que restrinja los puertos publicados a `tailscale0` y
  loopback, o configurar el daemon para no exponer puertos en `0.0.0.0` por defecto.
- Valorar mover el runner a una VM o contenedor con socket de Docker filtrado (Docker-in-Docker /
  sysbox), y activar revisión obligatoria de workflows.
- Mantener `checkReversePath=loose` solo donde Docker lo necesite y alinearlo con el sysctl (B-02).

---

### M-02 — Claves age privadas centralizadas y online; la documentación las llama "resguardo offline"

- **Severidad:** **Media** (gestión de material criptográfico / blast radius).
- **Classify:** `secretos_centralizados = medio`, confianza **1.00**.

**Evidencia:**

- `.sops.yaml:1-18` define tres recipients (work/server/service) y reglas por `secrets/<host>/`.
- Las tres claves privadas age y la clave de firma Harmonia existen en el host de administración, en un
  directorio local del usuario (ruta interna omitida en este informe público; el runbook privado
  `docs/internal/runbooks/secrets-and-keys.md:5-8` la documenta) con permisos correctos (`0700`,
  archivos `0600`, propietario `enerby`) y nombres `<host>.age` y `enerbyserver-cache-1.{secret,pub}`.
- `docs/public/secrets.md:20` afirma: "Las claves privadas correspondientes viven fuera del repo
  (**resguardo offline del propietario**...)", y `SECURITY.md:15` repite "resguardo offline". En la
  práctica, las tres copias activas están **online en el workstation de desarrollo** (esta misma máquina),
  que además ejecuta Docker, navegador y toolchains.
- La verificación de contenido (§3.3) muestra que el modelo criptográfico es correcto y que la clave
  Harmonia cifrada coincide con el respaldo local.

**Impacto:** un compromiso del host de desarrollo (navegador, dependencias, Docker, robo físico sin
cifrado) expone simultáneamente las claves de descifrado de los tres hosts y la clave de firma de la
caché. Los permisos de archivo mitigan otros usuarios locales, no el compromiso de la cuenta `enerby`.

**Recomendación:**

- Mantener **una única copia maestra offline** (medio cifrado extraíble o gestor de claves) y desplegar en
  cada host solo `/var/lib/sops-nix/key.txt` con la clave de ese host; limpiar del workstation las claves
  que no se usen habitualmente (o moverlas a un almacén cifrado tipo KeePassXC/age).
- Corregir `secrets.md:20` y `SECURITY.md:15` para describir la topología real (copia de trabajo online
  en el host de administración + copia offline), sin rutas internas en el repo público.
- Considerar rotación de claves age y re-cifrado si el workstation se compromete, según el procedimiento
  ya descrito en `SECURITY.md:18`.
- Renombrar `secrets/server/example.yaml` a un nombre que refleje que contiene secretos reales
  (p. ej. `secrets/server/monitoring-ci.yaml`); "example" induce a error y a copiarlo como plantilla.

---

### M-03 — Bootstrap Dokploy: pin/hash correctos, pero instalador no adaptado a NixOS y guard con carrera

- **Severidad:** **Media** (riesgo de despliegue fallido o ventana corta de exposición del panel).
- **Classify:** `dokploy_bootstrap = medio_riesgo_despliegue_no_validado`, confianza **0.99**.

**Lo que está bien (verificado):**

- `edge-dokploy.nix:5-8` pineá `v0.31.13` con `fetchurl` y hash SRI; el hash descargado coincide
  exactamente (§3.4).
- `edge-dokploy.nix:75-82` inserta reglas raw en **IPv4 e IPv6**:
  ```sh
  iptables -t raw -I PREROUTING -p tcp --dport 3000 ! -i tailscale0 ! -i lo -j DROP
  ip6tables ... (ídem)
  ```
  La tabla `raw/PREROUTING` se evalúa antes de la DNAT de Docker, por lo que la regla protege también el
  puerto `3000` publicado por Docker en modo `host` (el instalador usa
  `--publish published=3000,target=3000,mode=host`, línea 691 de `install.sh`).

**Debilidades:**

1. **Compatibilidad con NixOS no validada.** El instalador oficial (sin `set -e` global) escribe unidades
   del sistema directamente:
   ```sh
   # install.sh líneas ~385-410
   cat > /etc/systemd/system/dokploy-traefik.service <<'EOF' ...
   cat > /etc/systemd/system/dokploy-traefik.timer <<'EOF' ...
   systemctl daemon-reload && systemctl enable ...
   ```
   En NixOS, `/etc/systemd/system` es un symlink a `/etc/static/systemd/system` (solo lectura;
   comprobado en esta máquina: `touch ...` → *Sistema de ficheros de sólo lectura*). Esa escritura
   fallará. El paso está encapsulado en `traefik_boot_service_step`, que trata el fallo como *warning*
   no fatal, y el stack principal corre como servicios Swarm (que Docker gestiona), por lo que el
   impacto probable es solo la ausencia del timer/unit auxiliar; pero **el bootstrap completo no se ha
   ejecutado en NixOS** y podrían aparecer otros supuestos FHS.
2. **`ADVERTISE_ADDR` no fijado.** `install.sh:564-587` hace `docker swarm init --advertise-addr
   <IP privada auto-detectada>` con fallback a IP pública. El detector excluye interfaces
   `docker/br-/veth` pero no `tailscale0`; el filtro RFC1918 excluye las direcciones CGNAT 100.64/10 de
   Tailscale, pero en un VPS con varias NICs o direcciones privadas puede elegir una no deseada. La
   unidad `dokploy-bootstrap` (`edge-dokploy.nix:14-53`) no define `Environment.ADVERTISE_ADDR`.
3. **Carrera/orden del guard.** `dokploy-firewall-guard` (`edge-dokploy.nix:59-83`) tiene
   `after=[ "docker.service" "firewall.service" ]` y es un oneshot independiente de
   `dokploy-bootstrap`. Docker/Swarm puede publicar 3000 antes de que la regla raw se inserte en el
   arranque; la ventana es pequeña (el bootstrap tarda minutos en descargar imágenes y el guard es
   inmediato), pero existe. El guard además no tiene `Restart`, ni unidad `.path`, ni re-aplicación si
   se limpia la tabla raw.
4. **Cobertura parcial.** El guard protege solo el 3000. El instalador publica también 80/443
   (`install.sh:719-721`, intencional) y Swarm abre puertos de clúster (2377/tcp, 7946/tcp+udp,
   4789/udp) que quedan a la escucha en el host; el firewall INPUT de NixOS los bloquea en la interfaz
   pública, pero conviene verificarlo en vivo.
5. **Actualizaciones sin hash.** `operations.md:99-102` documenta
   `curl .../v0.31.13/install.sh | sudo bash -s update`; el script sí soporta `update`
   (`install.sh:850`), pero esa ruta actualiza la imagen Docker (posiblemente a un tag más nuevo) sin
   verificación de hash de artefactos, y fija el script a una versión vieja respecto a la última
   (v0.32.1).

**Recomendación:**

- Probar el bootstrap en una VM NixOS con la misma configuración antes del VPS; capturar el resultado de
  `systemctl status dokploy-bootstrap dokploy-firewall-guard` y `iptables -t raw -S PREROUTING`.
- Fijar `ADVERTISE_ADDR` (IP pública o privada del VPS) en `serviceConfig.Environment` o en un secreto
  sops, y considerar `DOCKER_SWARM_INIT_ARGS`.
- Ordenar el guard **antes** de Docker (`Before=docker.service`, `After=firewall.service`) y añadir
  `Restart=on-failure` o una unidad path/timer que re-afirme la regla; opcionalmente crear la unit
  `dokploy-traefik` de forma declarativa en NixOS en vez de dejar que el instalador la escriba.
- Tras el dominio HTTPS, eliminar la publicación del 3000 como ya documenta `operations.md:95-98`.
- Actualizar el procedimiento de update para pinear también la versión de las imágenes y revisar la
  v0.32.1.

---

### M-04 — NFS abierto a `192.168.0.0/16` (rw, all_squash) y Samba con cifrado negociable

- **Severidad:** **Media** (exposición de datos en red amplia / tailnet).
- **Classify:** `nfs_amplio = medio`, confianza **0.99**.

**Evidencia:**

- `server-nas.nix:39-50` (export efectivo evaluado):
  ```text
  /srv/nas 192.168.0.0/16(rw,sync,no_subtree_check,all_squash,anonuid=1000,anongid=100)
  ```
- `server-nas.nix:42` comenta "Ajustar a la subred LAN real del homelab"; el runbook
  `pending-and-risks.md:9` lo reconoce pendiente.
- `server-nas.nix:20-21`: `"server min protocol" = "SMB2_10"; "smb encrypt" = "desired";` y
  `"map to guest" = "Never"` (línea 19).
- Los puertos NFS/Samba se abren solo en `lan0` (A-01) y `tailscale0` es interfaz **trusted**
  (`tailscale.nix:7`), es decir, cualquier peer de la tailnet alcanza esos puertos sin pasar por el
  firewall de NixOS.
- No hay usuario Samba declarado: se requiere `smbpasswd -a enerby` (`operations.md:66-69`,
  `secrets-and-keys.md:24`), por lo que el share no es usable hasta ese paso manual.

**Impacto:** `/16` cubre ~65 534 direcciones, mucho más que una LAN doméstica típica (/24); cualquier
host de esa red (o cualquier nodo Tailscale comprometido o añadido indebidamente) puede intentar montar
`/srv/nas` con escritura, mapeado a UID 1000. `all_squash` evita operaciones como root pero no protege
los datos. En Samba, `smb encrypt=desired` permite que el cliente negocie sin cifrado (downgrade en LAN
no confiable); la autenticación NTLM no envía la contraseña en claro, pero el tráfico de archivos podría
no cifrarse.

**Recomendación:**

- Sustituir `192.168.0.0/16` por la subred real (p. ej. `192.168.1.0/24`) o por hosts concretos;
  considerar exportar solo a través de Tailscale (y restringir las ACL de tailnet) si el acceso LAN no es
  necesario.
- Si solo se usa NFSv4, desactivar rpcbind/statd/lockd y cerrar 111, 32765/32769/20048; si se requiere
  v3, mantener puertos fijos y firewall.
- Evaluar `smb encrypt = required` y `server min protocol = SMB3` si todos los clientes lo soportan.
- Crear el usuario Samba de forma reproducible (contraseña en sops + activación) o documentar el paso
  `smbpasswd` como obligatorio antes de exponer el share.

---

### M-05 — Bootstrap de privilegios: `enerby` sin contraseña declarada y sudo que la requiere

- **Severidad:** **Media** (riesgo de bloqueo administrativo en despliegue limpio).
- **Classify:** `bootstrap_sudo_usuario = medio_operativo`, confianza **1.00**.

**Evidencia (evaluación efectiva):**

```text
users.users.enerby.hashedPassword     = null
users.users.enerby.hashedPasswordFile = null
users.users.enerby.password           = null
users.users.enerby.extraGroups        = ["wheel"]
security.sudo.wheelNeedsPassword      = true
users.mutableUsers                    = true
users.users.root.hashedPassword       = null
```

`user-enerby.nix:12-19` crea el usuario con clave SSH autorizada pero sin contraseña; `openssh.nix:11`
prohíbe root por SSH.

**Impacto:** en una instalación limpia donde el instalador/proveedor no establezca una contraseña para
`enerby` (o root), el acceso por llave funciona, pero `sudo` pedirá una contraseña de una cuenta
bloqueada (`!` en `/etc/shadow`), impidiendo las tareas privilegiadas que documentan los runbooks
(`smbpasswd`, `tailscale up`, `nixos-rebuild`, `install` de claves). `mutableUsers=true` permite
establecerla a posteriori con `passwd` desde consola root, pero en un VPS o servidor headless esa consola
puede no estar disponible.

**Recomendación:**

- Declarar `users.users.enerby.hashedPasswordFile` apuntando a un secreto sops (nueva clave
  `server/user-password` o por host), o documentar explícitamente el paso `passwd enerby`/`sudo` en la
  consola del proveedor durante el primer arranque.
- Para el VPS, usar el mecanismo de inyección de clave/contraseña del proveedor y verificar `sudo` antes
  de depender de SSH.
- Mantener `wheelNeedsPassword = true` (no se recomienda NOPASSWD global).

---

### B-01 — UDP 5353 (Avahi/mDNS) abierto en `enerbywork` pese al firewall "sin puertos"

- **Severidad:** **Baja**.
- **Classify:** `udp5353_work = bajo`, confianza **0.93** (0.96 baja / 0.04 media).

**Evidencia:**

- `hardening-workstation.nix:7-12` declara `allowedTCPPorts=[]` y `allowedUDPPorts=[]`;
  `docs/public/hosts.md:45` y `operations.md:25` afirman "sin puertos abiertos".
- El firewall generado de `enerbywork` contiene:
  ```text
  84: ip46tables -A nixos-fw -p udp --dport 5353 -j nixos-fw-accept
  ```
- Causa raíz en nixpkgs: `desktop-managers/cosmic.nix:171` fija
  `services.avahi.enable = lib.mkDefault true;` y `networking/avahi-daemon.nix:343-348` define
  `openFirewall` con **default true** ("Whether to open the firewall for UDP port 5353").

**Impacto:** el workstation publica nombre/servicios por mDNS en cualquier red LAN (en redes de
cliente/cafetería esto filtra presencia y nombre del equipo y expone el daemon Avahi, con historial de
vulnerabilidades). No abre SSH ni servicios sensibles.

**Recomendación:** en `enerbywork` (y opcionalmente pc/dev) fijar
`services.avahi.openFirewall = false` (el descubrimiento de impresoras sigue funcionando en muchos casos
con mDNS saliente) o `services.avahi.enable = false` si no se usa; actualizar la documentación para
reflejar el puerto 5353 o su cierre.

---

### B-02 — `rp_filter` estricto (hardening) contradice `checkReversePath = "loose"` en el edge

- **Severidad:** **Baja-Media** (consistencia/efectividad; posible drop asimétrico con Docker/Tailscale).
- **Classify:** `rpfilter_edge = inconsistencia_efectividad_baja_media`, confianza **1.00**.

**Evidencia:**

- `hardening-common.nix:29-30` fija `net.ipv4.conf.all.rp_filter = 1` y
  `...default.rp_filter = 1` (modo estricto).
- `edge-dokploy.nix:12` y `server-ci.nix:4` fijan
  `networking.firewall.checkReversePath = "loose"`.
- Evaluación en `enerbyservice`: sysctl efectivo `all=1`, `default=1`.
- El módulo firewall de nixpkgs (`services/networking/firewall-iptables.nix:126-131`) implementa
  `checkReversePath` con una regla mangle `-m rpfilter [--loose]`; además, el **default de nixpkgs para
  `checkReversePath` ya es `"loose"`** (firewall.nix:201-220).

**Impacto:** son dos mecanismos independientes: el sysctl del kernel (estricto, impuesto por hardening)
y la regla iptables `rpfilter` (laxa). El chequeo estricto del kernel puede descartar antes que la regla
laxa en escenarios de routing asimétrico o con varias interfaces (p. ej. Tailscale + Docker + NIC
pública), exactamente el problema que se intenta evitar con `loose`. No es una vulnerabilidad directa,
pero la intención de compatibilidad Docker queda parcialmente anulada y la configuración es confusa. En
el servidor (sin hardening) no hay sysctl y el modo laxo del firewall es el único activo.

**Recomendación:** en el edge (y en el server si se añade hardening) establecer explícitamente
`boot.kernel.sysctl."net.ipv4.conf.all.rp_filter" = 2` y el de `default` a 2 cuando Docker/Tailscale
lo justifiquen, o bien eliminar el `checkReversePath="loose"` redundante y documentar que el sysctl
estricto prevalece; validar tráfico de contenedores y Tailscale tras el switch.

---

### B-03 — Inconsistencias documentales y de higiene de red

- **Severidad:** **Baja**.

1. **Matriz de puertos incompleta (`operations.md:71`).** Lista 22, 3000, 3001, 5000, 9090, 139, 445,
   111, 2049, 20048, 32765, 32769, pero omite **Loki 3100**, que evalúa
   `http_listen_address=0.0.0.0` (`server-monitoring.nix:83-84`) y es alcanzable por Tailscale
   (interfaz trusted), aunque no esté en las reglas `lan0`. También omite 5353 (work), 41641/UDP de
   Tailscale (no abierto; usa DERP), 631 de CUPS (solo localhost) y los puertos Swarm de Dokploy.
2. **`secrets/service/` no existe.** `docs/public/hosts.md:64` dice "**Secretos**: `secrets/service/`
   con clave age propia", pero el directorio no está rastreado (`git ls-files secrets/` → solo
   `secrets/server/example.yaml`); `secrets-and-keys.md:17-18` sí lo explica correctamente ("eliminados
   los dummies; reglas listas").
3. **Publicación remota desactualizada.** `README.md:5` y `README.md:109-120` afirman que no hay remoto
   GitHub ni credenciales; en esta auditoría `origin` existe y `gh` está autenticado (cuenta
   `enerBydev`).
4. **Actualización Dokploy sin verificación de hash** (ver M-03.5).
5. **Prefijos de rama.** `docs/public/ci-cd.md:6` y `README.md:83` listan un subconjunto de prefijos
   mientras `check-branch-policy.sh:15` acepta además `style/refactor/perf/build/experiment/dependabot`.
   No es fallo de seguridad, pero la documentación de política difiere del código.
6. **`sops.validateSopsFiles = true`** está bien, pero en work/service no hay `defaultSopsFile` ni
   secretos; se verificó en el módulo (`sops/default.nix:56-117`) que **no se genera** servicio ni
   activación sops cuando `sops.secrets` está vacío, por lo que la ausencia de
   `/var/lib/sops-nix/key.txt` en esos hosts **no bloquea** el switch (corrige el posible temor de
   `operations.md:39`, que solo aplica a servicios que usan secretos).

**Recomendación:** regenerar la matriz de puertos desde la configuración evaluada, corregir
`hosts.md:64`, actualizar la sección de publicación del README y alinear ci-cd con el script.

---

### B-04 — UUID LUKS real de `enerbydev` publicado en la documentación pública

- **Severidad:** **Baja-Media** (higiene de hardware / política del repositorio).
- **Evidencia:** el UUID `24b26d54-32b3-4c03-9cab-6333057d2ba1` aparece en:
  - `README.md:23` (repositorio público principal).
  - `docs/public/storage-hibernation.md:14,42,45` y `docs/public/validation.md:15` (submódulo
    **público** `nixos-dendritic-docs-public`).
- Las plantillas de `modules/_hardware/*.nix` están correctamente sanitizadas (usan
  `/dev/mapper/luks-root`); el dato se filtró por la documentación, no por el hardware.
- `AGENTS.md` regla 8 pide no commitear UUID reales ni detalles de hardware local si el repo es público.

**Impacto:** el UUID de un contenedor LUKS no es una clave y por sí solo no permite descifrar el disco,
pero proporciona información real de la máquina (nombres de mapper, esquema de swap/tamaños) y contradice
la política de minimización; además quedó en el historial del submódulo público.

**Recomendación:** sustituir el UUID por un placeholder en `README.md` y en el submódulo público
(commit en `docs/public` + actualización del puntero); evaluar si se requiere limpieza de historial
(no es secreto criptográfico, puede bastar con eliminarlo hacia adelante). Mantener el dato real solo en
`docs/internal` (privado), donde ya existe.

---

### B-05 — Servicios de monitoreo sin autenticación dentro de la tailnet; confianza total en `tailscale0`

- **Severidad:** **Baja** (modelo de confianza explícito, pero sin ACLs en el repositorio).

**Evidencia:**

- Prometheus: `listenAddress="0.0.0.0"`, sin auth/TLS (`server-monitoring.nix:3-22`).
- Loki: `auth_enabled=false`, `http_listen_address="0.0.0.0"` (`server-monitoring.nix:78-87`).
- Grafana: HTTP plano en `:3001`, `allow_sign_up=false` (verificado), admin con contraseña aleatoria de
  sops; `cookie_secure` no configurado (relevante solo tras HTTPS).
- `tailscale.nix:7` declara `trustedInterfaces=["tailscale0"]`, lo que **omite el firewall de NixOS** para
  cualquier paquete que llegue por esa interfaz; las ACL de Tailscale viven en el panel del proveedor y
  no están versionadas en el repo.

**Impacto:** cualquier dispositivo de la tailnet (o una clave Tailscale comprometida) puede consultar
métricas, leer/escribir logs en Loki y alcanzar Forgejo/Harmonia/NFS/Samba sin las restricciones de
`lan0`. El cifrado WireGuard protege en tránsito, pero no hay autorización a nivel de aplicación en
Prometheus/Loki.

**Recomendación:** documentar que el modelo de seguridad del servidor depende de las ACL de Tailscale
(restringir por tags/usuarios y deshabilitar aprobación automática de dispositivos); a medio plazo, poner
Prometheus/Loki solo en `127.0.0.1`/IP Tailscale y exponer Grafana con HTTPS (o proxy) y activar
`cookie_secure`/`enforce_domain`; valorar auth en Loki/Prometheus si la tailnet crece.

---

### B-06 — Higiene menor de hardening y operación

- **Severidad:** **Baja/Informativa**.
- Sin `system.autoUpgrade` ni actualizaciones automáticas declaradas en ningún host (un VPS público
  debería tener un plan de parcheo automatizado o recordatorio).
- `security.auditd.enable=true` sin reglas propias (solo el daemon por defecto).
- `trustedInterfaces` duplicado en `enerbyservice`: la evaluación devuelve
  `["tailscale0","tailscale0","lo"]` y el firewall generado tiene dos reglas idénticas
  (`firewall-start` del service, líneas 70-71), por la concatenación de listas entre `tailscale.nix:7`
  y `hardening-edge.nix:14`. Funcional, pero genera ruido; usar `mkDefault`/una sola fuente.
- `networking.firewall.allowPing` queda en `true` (default): ICMP echo permitido; aceptable, pero
  mencionarlo en la superficie.
- fail2ban usa `banaction=iptables-multiport`, backend `systemd`, `maxretry=3`, `bantime=10m` (evaluado
  en edge); verificar en vivo la coexistencia con el firewall de NixOS tras un reload.
- Grafana `admin_password` y `secret_key` se leen por `$__file` (sintaxis correcta según la
  [documentación oficial de Grafana](https://grafana.com/docs/grafana/latest/setup-grafana/configure-grafana/#variable-expansion):
  proveedores `env`/`file`/`vault`), pero la contraseña de admin **solo se aplica en el primer inicio**
  (docs de Grafana: *"Set once on first-run"*); rotar el secreto en sops no cambia la contraseña ya
  creada en la base de datos de Grafana. El `secret_key` no debe rotarse sin re-cifrar datasources.
- Una sola clave SSH pública (`options.nix:19`) está autorizada para `enerby` en los cinco hosts. La
  clave pública no es secreta, pero el compromiso de la privada abre todos los hosts; considerar claves
  distintas por host o una clave FIDO2/hardware y, en el edge, restringir origen si fuera posible.

---

## 6. Matriz de puertos y servicios (estado efectivo)

"FW físico" = cadena por defecto de la interfaz real (sin `lan0`); "Tailscale" = interfaz trusted
(acceso total si el peer está en la tailnet). `local` = solo loopback.

### 6.1 `enerbyserver`

| Puerto/proto | Servicio (versión) | Bind efectivo | FW interfaz real | Regla `lan0` (si existiera) | Tailscale | Auth / notas |
|---|---|---|---|---|---|---|
| 22/tcp | OpenSSH 10.6 | 0.0.0.0:22 | **Bloqueado** | Permitido | Permitido (trusted) | Solo llave, `AllowUsers=enerby`, root no |
| 111/tcp+udp | rpcbind (NFS) | 0.0.0.0:111 | Bloqueado | Permitido | Permitido | NFSv3/rpcbind |
| 139/tcp | smbd (NetBIOS) | 0.0.0.0:139 | Bloqueado | Permitido | Permitido | Samba 4.25; sin usuario SMB creado |
| 445/tcp | smbd | 0.0.0.0:445 | Bloqueado | Permitido | Permitido | `map to guest=Never`, encrypt desired |
| 137/138/udp | nmbd | 0.0.0.0 | Bloqueado | Permitido | Permitido | Navegación NetBIOS |
| 2049/tcp+udp | nfsd | 0.0.0.0:2049 | Bloqueado | Permitido | Permitido | Export `/srv/nas` a /16 rw all_squash |
| 20048/tcp+udp | mountd | fijo | Bloqueado | Permitido | Permitido | Puerto fijado en `server-nas.nix:36` |
| 32765/tcp+udp | statd | fijo | Bloqueado | Permitido | Permitido | `server-nas.nix:38` |
| 32769/tcp+udp | lockd | fijo | Bloqueado | Permitido | Permitido | `server-nas.nix:37` |
| 3000/tcp | Forgejo 15.0.15 | 0.0.0.0:3000 (HTTP) | Bloqueado | Permitido | Permitido | Registro off, SSH de Forgejo off; admin por CLI |
| 3001/tcp | Grafana 13.3.4 | 0.0.0.0:3001 | Bloqueado | Permitido | Permitido | Admin con secreto sops; signup off; HTTP plano |
| 9090/tcp | Prometheus 3.16 | 0.0.0.0:9090 | Bloqueado | Permitido | Permitido | Sin auth ni TLS |
| 3100/tcp | Loki 3.7.10 | **0.0.0.0:3100** | Bloqueado | **No listado** | Permitido | `auth_enabled=false`; matriz docs incompleta |
| 9096/tcp | Loki gRPC | 127.0.0.1:9096 | local | — | No | Solo loopback |
| 9100/tcp | node_exporter | 127.0.0.1:9100 | local | — | No | `openFirewall=false` |
| 12345/tcp | Alloy UI | 127.0.0.1:12345 | local | — | No | `--server.http.listen-addr` loopback |
| 5000/tcp | Harmonia 3.3 | 0.0.0.0:5000 | Bloqueado | Permitido | Permitido | Caché firmada; sin clientes configurados en el flake |
| 41641/udp | Tailscale | — | No abierto | — | Propio | Sin regla inbound; usa DERP si no hay directo |
| efímeros | Contenedores del runner | según `-p` | **Eluden INPUT (DNAT/FORWARD)** | No aplica | Según publicación | Riesgo M-01 |

### 6.2 `enerbyservice` (edge público)

| Puerto/proto | Servicio | Bind | FW NixOS | Notas |
|---|---|---|---|---|
| 22/tcp | OpenSSH | 0.0.0.0 | **Permitido mundo** | fail2ban sshd (maxretry 3, 10m), solo llave |
| 80/tcp | Traefik/Dokploy (Docker) | 0.0.0.0:80 (DNAT) | Permitido | Publicado por Docker; la regla INPUT es redundante pero inofensiva |
| 443/tcp+udp | Traefik (HTTP/3) | 0.0.0.0:443 | Permitido | UDP 443 declarado en `hardening-edge.nix:13` |
| 3000/tcp | Panel Dokploy (Docker, mode=host) | 0.0.0.0:3000 | No permitido en FW; **raw DROP** excepto `tailscale0`/`lo` | Guard `dokploy-firewall-guard`; carrera de arranque (M-03) |
| 2377/tcp, 7946/tcp+udp, 4789/udp | Docker Swarm | host | Bloqueado por INPUT (verificar en vivo) | Puertos de clúster; no publicados por `-p` |
| 41641/udp | Tailscale | — | No abierto | DERP/relay |
| ICMP | echo | — | Permitido (`allowPing=true`) | Recon menor |

### 6.3 `enerbywork`

| Puerto/proto | Servicio | FW | Notas |
|---|---|---|---|
| 22/tcp | OpenSSH | Sin regla global; solo `tailscale0` trusted | SSH exclusivo por Tailscale |
| 5353/udp | Avahi/mDNS | **Permitido global** (no declarado en el host) | B-01 |
| 631/tcp | CUPS | Solo localhost por defecto | Impresión local |
| 41641/udp | Tailscale | No abierto | — |

### 6.4 Referencia transversal (no foco)

- `enerbydev`: `networking.firewall.allowedTCPPorts=[22]` global (`enerbydev.nix:34`), Tailscale,
  Docker + libvirt; sin `hardening-common`.
- `enerbypc`: 22 global (`enerbypc.nix:27`), sin Tailscale, sin hardening; servicios de gaming/multimedia
  como paquetes de usuario (Steam/Flatpak) sin puertos de servidor declarados.

---

## 7. Verificaciones positivas (controles que sí funcionan)

- **SSH robusto en los 5 hosts:** `PasswordAuthentication=false`, `KbdInteractiveAuthentication=false`,
  `PermitRootLogin=no`, `AllowUsers=[enerby]`, `X11Forwarding=false`, `MaxAuthTries=3`,
  `LoginGraceTime=30`, algoritmos/KEX/MAC modernos evaluados (OpenSSH 10.6p2).
- **Firewall por defecto deny** con logging de rechazos; el servidor falla *cerrado*, no *abierto*, ante
  el error de `lan0`.
- **Secretos bien cifrados y con propietarios/modos correctos** (`0400`, dueño servicio); el token del
  runner usa el patrón oficial de LoadCredential del módulo (`secrets...token_url` →
  `file:$CREDENTIALS_DIRECTORY/...`), sin entrar al store.
- **Grafana 13.3.4** con plugins `prometheus`/`loki` declarativos (existen en nixpkgs 26.11),
  datasources provisionados con `access=proxy`, signup deshabilitado y secretos por `$__file`
  (sintaxis documentada y reconocida por la aserción del módulo).
- **Alloy** usa la ruta soportada `/etc/alloy/config.alloy` y la configuración se valida en el build
  (`alloy-config-checked`); el ExecStart evaluado es correcto.
- **Forgejo** con registro deshabilitado, SSH integrado desactivado, LFS y dumps habilitados;
  `INSTALL_LOCK=true` en el módulo (no hay instalador web abierto).
- **Dokploy** con versión pineada y hash verificado, y una regla raw bien concebida para el 3000 en v4/v6.
- **CI/CD** con acciones pineadas por SHA, permisos mínimos, `persist-credentials: false`, concurrencia
  y validación de política de ramas; `gitleaks` sin hallazgos.
- **Gestión Nix:** `trusted-users` limitado a root/wheel, `allowUnfree` explícito, stateVersion 26.11,
  sin `specialArgs`, arquitectura Dendritic consistente con la documentación.
- **Sops en work/service:** al no haber secretos, el módulo no genera activación que exija la clave
  (verificado en el código de sops-nix), reduciendo el riesgo de lockout en esos hosts.
- **Trazabilidad:** versiones, drvPath, logs de build y decisiones `classify` quedan en el repositorio
  privado y público.

---

## 8. Consistencia documentación vs código

| Afirmación doc | Código/evaluación | Veredicto |
|---|---|---|
| Work "firewall sin puertos" (`hosts.md:45`, `operations.md:25`) | UDP 5353 abierto por Avahi/COSMIC | **Inconsistente** (B-01) |
| Server: puertos "abiertos en lan0/tailscale0" (`operations.md:71`) | `lan0` no existe; reglas `-i lan0` inoperantes en NIC real | **Matiza/induce a error** (A-01) |
| Matriz de puertos completa (`operations.md:71`) | Falta Loki 3100 (0.0.0.0) y otros | **Incompleta** (B-03.1) |
| Service: "`secrets/service/` con clave propia" (`hosts.md:64`) | Directorio no existe; sin secretos | **Inconsistente** (B-03.2) |
| Claves age en "resguardo offline" (`secrets.md:20`, `SECURITY.md:15`) | Copias online en host de administración | **Desactualizado** (M-02) |
| Publicación GitHub pendiente (`README.md:5,109`) | `origin` configurado y `gh` autenticado | **Desactualizado** (B-03.3) |
| UUID de hardware fuera del repo (`AGENTS.md` #8; `hosts.md`) | UUID real en README y docs públicas | **Incumplimiento** (B-04) |
| Grafana `$__file` y plugins Grafana 13 (`operations.md:60-61`) | Confirmado por eval, nixpkgs y docs upstream | **Correcto** |
| Alloy journal→Loki (`operations.md:62`) | Config y build de validación correctos | **Correcto** |
| Runner token por sops (`operations.md:51-54`) | Patrón oficial LoadCredential; valor placeholder | **Correcto con pendiente** |
| Dokploy hash y guard 3000 (`operations.md:88-98`) | Hash coincide; guard existe; carrera/compatibilidad no documentadas | **Mayormente correcto, incompleto** (M-03) |
| CI ejecuta lo mismo que check.sh (`ci-cd.md:23,61`) | Workflow llama `nix develop --command ./scripts/ci/check.sh` | **Correcto** |

---

## 9. Recomendaciones priorizadas

### Antes del primer despliegue de `enerbyserver`

1. **Resolver `lan0`/acceso remoto (A-01):** declarar la NIC o parametrizar su nombre; dejar 22
   accesible por una vía de recuperación (consola/Tailscale auth key) y probar login antes de cerrar.
2. **Añadir hardening al servidor (A-02):** importar `hardening-common` (o `hardening-server`) y
   validar servicios.
3. **Definir el bootstrap de `enerby`/sudo (M-05):** contraseña por sops o paso de consola documentado.
4. **Estrechar NFS y validar Samba (M-04):** /24 o hosts, `smbpasswd`, cifrado requerido si es posible.
5. **Completar secretos del runner (token + uuid)** y decidir el modelo de ejecución de jobs (M-01).

### Antes de exponer `enerbyservice`

6. **Validar el bootstrap Dokploy en VM NixOS**, fijar `ADVERTISE_ADDR`, reordenar/reforzar el guard
   (M-03); confirmar con `iptables -t raw -S` y `ss -ltnup` que solo 22/80/443 y (por Tailscale) 3000
   están expuestos.
7. **Plan de parcheo** (`system.autoUpgrade` o ventana semanal) y verificación de fail2ban.
8. **HTTPS/Domain en Traefik**, despublicar 3000 y activar cookies seguras en Grafana si se expone.

### Higiene y documentación (puede entrar en un PR `docs/*`/`fix/*`)

9. Cerrar 5353 en work y corregir docs; actualizar matriz de puertos; corregir `secrets/service`,
   "resguardo offline", estado de publicación y UUID público (B-01/B-03/B-04/M-02).
10. Alinear `rp_filter` con Docker (B-02), eliminar duplicado de `trustedInterfaces`, añadir reglas de
    auditd y revisar ACLs de Tailscale (B-05/B-06).
11. Mover la copia maestra de claves a almacenamiento offline y reducir claves SSH por host/FIDO2.

---

## 10. Apéndice A — Resultados de `classify` (12 preguntas)

Archivos: `audits/classify/crux-oc-1-server-01-input.json` (estado + 12 preguntas con opciones) y
`audits/classify/crux-oc-1-server-01-output.json` (elección, probabilidades y confianza).

| # | Pregunta (`name`) | Elección clasificada | Confianza |
|---:|---|---|---:|
| 1 | `lan0_firewall` | `alto_bloqueo_remoto_y_doc_enganosa` | 1.00 |
| 2 | `server_sin_hardening` | `alto_defensa_en_profundidad` | 1.00 |
| 3 | `docker_runner_riesgo` | `medio_alto_aceptado_pero_reducir` | 0.75 |
| 4 | `secretos_centralizados` | `medio` | 1.00 |
| 5 | `udp5353_work` | `bajo` | 0.93 |
| 6 | `rpfilter_edge` | `inconsistencia_efectividad_baja_media` | 1.00 |
| 7 | `dokploy_bootstrap` | `medio_riesgo_despliegue_no_validado` | 0.99 |
| 8 | `nfs_amplio` | `medio` | 0.99 |
| 9 | `estado_secretos` | `correcto_con_un_pendiente` | 1.00 |
| 10 | `runner_token_wiring` | `correcto_patron_oficial` | 1.00 |
| 11 | `grafana_alloy_validez` | `valido_y_verificado_en_build` | 1.00 |
| 12 | `bootstrap_sudo_usuario` | `medio_operativo` | 1.00 |

Las probabilidades completas por opción están en el JSON de salida. La clasificación se usa como apoyo a
la priorización; la evidencia primaria son los comandos, evaluaciones y código citados en este informe.

---

## 11. Apéndice B — Fuentes y referencias reales

### Locales (nixpkgs fijado por el flake, rev `c0e0185d28c3...`)

- `nixos/modules/services/networking/firewall.nix` y `firewall-iptables.nix` (`checkReversePath`,
  cadenas `nixos-fw`, rpfilter).
- `nixos/modules/services/monitoring/grafana.nix` (`declarativePlugins`, `provision.datasources`,
  proveedor `$__file`, aserciones).
- `nixos/modules/services/monitoring/alloy.nix` (`configPath=/etc/alloy`, validación en build).
- `nixos/modules/services/continuous-integration/forgejo-runner.nix` (`secrets...token_url`,
  LoadCredential, runtimes).
- `nixos/modules/services/misc/forgejo.nix` (`INSTALL_LOCK=true`).
- `nixos/modules/services/networking/harmonia.nix` (`cache.settings.bind`, GC, credenciales de firma).
- `nixos/modules/services/networking/avahi-daemon.nix` (`openFirewall` default true) y
  `nixos/modules/services/desktop-managers/cosmic.nix` (Avahi por defecto).
- `sops-nix` `modules/sops/default.nix` (activación condicionada a `sops.secrets`).
- Script de firewall generado:
  `/nix/store/2jrpmz1gvihfjyxnbmlibcdzxg1bvv9w-firewall-start/bin/firewall-start` (server),
  rutas análogas para work/service.

### Web

- Grafana — Variable expansion (`$__file`):
  <https://grafana.com/docs/grafana/latest/setup-grafana/configure-grafana/#variable-expansion>
- Grafana — Provisioning de datasources:
  <https://grafana.com/docs/grafana/latest/administration/provisioning/>
- Forgejo Runner — Registro y configuración (citado desde el módulo nixpkgs):
  <https://forgejo.org/docs/latest/admin/actions/registration/>
- Dokploy — Release v0.31.13 e instalador:
  <https://github.com/Dokploy/dokploy/releases/tag/v0.31.13> (última consultada: v0.32.1,
  2026-12-28, API `api.github.com/repos/Dokploy/dokploy/releases/latest`).
- Documentación del repositorio: `docs/public/{operations,hosts,secrets,storage-hibernation,ci-cd,validation}.md`,
  `docs/internal/runbooks/{pending-and-risks,secrets-and-keys}.md`.

---

## 12. Conclusión

La configuración auditada está **por encima de la media de un homelab declarativo** en higiene de
secretos, CI, pinning de dependencias y endurecimiento SSH/edge, y es técnicamente válida en NixOS 26.11
(tres hosts evaluando, flake check verde y build de servidor verificado). Los riesgos principales no son
de "configuración que no compila", sino de **operación en el primer despliegue** y de **defensa en
profundidad**: la interfaz `lan0` inexistente puede bloquear la administración remota del servidor y
oculta una superficie amplia que se activará al renombrar la NIC; el servidor carece del baseline de
hardening que sí tienen work y edge; y el runner Docker/host y el bootstrap Dokploy requieren
contención y validación en vivo.

Con las acciones priorizadas de la §9 —especialmente A-01, A-02, M-01, M-03 y M-05— el repositorio
puede pasar de "configuración correcta en evaluación" a "despliegue reproducible y resistente". Los
hallazgos B-* son correcciones de documentación e higiene que pueden acompañar el mismo PR de
auditoría o un `docs/*` posterior.

*Fin del informe `crux-oc-1-server`.*
