# Auditoría de runtime, UX, operación y pruebas — `ds-oc-1-runtime`

## Metadatos

| Campo | Valor |
|---|---|
| Modelo | `opencode/deepseek-v4.1-flash-free` |
| Slug | `ds-oc-1-runtime` |
| Rama | `docs/audit-ds-oc-1-runtime` |
| Commit base | `f7b79aca2b0f0b433121d8dc69131948325ef800` (`dev`) |
| Worktree | `/home/enerby/audit-worktrees/ds-oc-1-runtime` |
| Fecha de auditoría | 2026-12-30 (UTC) |
| Alcance | Runtime, UX, operación, runbooks, CI/pruebas y servicios systemd |
| Herramientas | `nix-super-skill` cargada; sin MCP `nix.*` disponibles en esta sesión → CLI de Nix para consultas puntuales (`nix eval` por host), `classify` real (OpenCode 2.6.7), `wt` 0.83.0 y `gh` 2.108.0 del entorno |
| Restricciones respetadas | Sin builds pesados, sin `nixos-rebuild`, sin `nix flake update/lock`, sin modificar código/docs/submódulos; sólo se crearon archivos en `audits/` |

## Resumen ejecutivo

La configuración tiene una base operativa sólida: los cinco hosts evalúan, las integraciones zsh principales están presentes y el conflicto Ctrl-R entre fzf y Atuin está efectivamente evitado con `FZF_CTRL_R_COMMAND=""`; `flatpak-managed-install` y su timer se generan con reintentos; los timers de Btrfs, Forgejo, Harmonia GC y limpieza existen; y las versiones documentadas de las CLI coinciden con el lock de nixpkgs.

Sin embargo, antes de un `switch` real hay bloqueos operativos y de seguridad:

1. **La caché Harmonia no podrá leer su clave de firma**: el secreto sops está definido `root:root 0400` y el servicio corre como `harmonia:harmonia`.
2. **Hay UUIDs reales y detalles de hardware local en documentación pública** (`docs/public/storage-hibernation.md` y `docs/public/validation.md`), contradiciendo la regla 8 del proyecto, y el runbook de provisión copia hardware real sobre la plantilla rastreada sin `use-local-hardware.sh`.
3. **El runbook de provisión usa `nixos-rebuild switch` en el entorno live en vez de `nixos-install`**, por lo que no instala en `/mnt`.
4. **Dos comandos documentados fallan tal cual**: `wt config shell status` no existe en worktrunk 0.83.0 y `sudo -u forgejo forgejo ...` no encuentra el binario (Forgejo no está en `environment.systemPackages`) ni pasa configuración/work-path.
5. **No hay pruebas automatizadas de runtime**: permisos de secretos, zsh generado, bienvenida SSH, hibernación, Flatpak/Dokploy y runbooks sólo se comprobaron por evaluación o a mano; por eso los fallos anteriores no los detecta el CI.

Top 5 por impacto: **R-01** (clave Harmonia ilegible), **R-02** (UUID/hardware real en docs públicos), **R-03** (runbook de provisión incorrecto), **R-04/R-05** (comandos Forgejo y worktrunk que fallan), **R-06** (hardening común ausente en `enerbyserver` y desktops).

`classify` (8 preguntas, archivos en `audits/classify/ds-oc-1-runtime-{input,output}.json`) confirma la priorización: `permisos_harmonia` 0.99, `estado_runbooks_operativos=errores_comandos_documentados` 1.00, `estado_ctrl_r_zsh=atuin_correcto` 1.00, `cobertura_hardening_common=solo_work_y_service` 1.00, probabilidad `harmonia_clave_legible_servicio` 0.06, `madurez_pruebas_runtime` 0.35/4 (baja/nula) y `riesgo_operativo_actual` 3.75/4 (alto-muy alto).

## Metodología

- Se cargaron `.opencode/skills/nix-super-skill/SKILL.md` y `.opencode/skill/nix-super-skill/USAGE.md`. Al no haber herramientas MCP `nix.*` en el catálogo de este subagente, se usó la CLI de Nix para consultas pequeñas por host, tal como permite el contrato de la skill para operaciones concretas sin MCP; no se infirió ningún resultado ni se ejecutaron operaciones mutantes sobre NixOS.
- Revisión estática con numeración de líneas de todos los archivos solicitados y de los aspectos de soporte necesarios para seguir servicios, timers, secretos y firewalls.
- Evaluaciones puntuales con `nix eval --json .#nixosConfigurations.<host>...` sobre `enerbydev`, `enerbypc`, `enerbywork`, `enerbyserver` y `enerbyservice`, devolviendo sólo atributos pequeños (no la configuración completa de los cinco hosts). Se inspeccionaron también archivos derivados en `/nix/store` (`.zshrc` generado, `key-bindings.zsh`, `br.zsh`, módulos de nixpkgs para firewall/Btrfs/Forgejo, `install.sh` de Dokploy) y se ejecutaron comandos no destructivos de `wt` 0.83.0.
- No se ejecutó `nix flake check --no-build` completo ni builds; se revisaron las evidencias existentes en `docs/internal/validation/` y se complementaron con evals puntuales. No se modificó código, documentación ni submódulos.
- Se ejecutó la herramienta real `classify` (OpenCode 2.6.7) con 8 preguntas (predicate/choice/score) y se guardaron entrada/salida en `audits/classify/`.

## Matriz de cobertura

| Grupo / archivos | Revisado | Verificación y observaciones |
|---|---|---|
| `modules/aspects/home/*.nix` (11 archivos) | Sí | `cli-core`, `zsh`, `dev-cli`, `ai-agents`, `user-base`, apps GUI/gaming/multimedia; eval de `.zshrc` generado en `enerbydev`; versiones de paquetes verificadas |
| `modules/aspects/user-enerby.nix`, `openssh.nix`, `desktop-cosmic.nix`, `audio-pipewire.nix`, `network-manager.nix`, `tailscale.nix` | Sí | Eval de SSH (`PasswordAuthentication=false`, `PermitRootLogin=no`, `AllowUsers=["enerby"]`), grupos (`wheel`, `networkmanager`, etc.), `wireplumber=true`, `tailscale=true`, COSMIC y xkb |
| `modules/_lib/mk-ssh-welcome.nix` | Sí | Condiciones `SSH_CONNECTION`, `SSH_WELCOME_SHOWN`, colores sólo con `-t 1`, subshells, datos mostrados y wrapper zsh |
| `modules/hosts/*.nix` (5 hosts) | Sí | Imports, firewall, `hardware-configuration`, hardware placeholder, Flatpak/Dokploy, hardening, hibernación |
| `modules/options.nix`, `flake.nix` | Sí | Patrón Dendritic, opciones `dendritic.*`, inputs; sin hallazgo runtime propio |
| `scripts/**` (5 scripts) | Sí | Política de ramas, títulos, `check.sh`, `use-local-hardware.sh`, branch protection; falta uso en runbook de provisión y tests automáticos |
| `.github/workflows/**` (5 workflows) | Sí | `ci`, `host-build`, `pr-policy`, `release-please`, `sync-main-to-dev`; nombres de checks coinciden con `configure-branch-protection.sh`; sin pruebas runtime |
| `docs/public/operations.md`, `tools.md`, `storage-hibernation.md` | Sí | Comandos, versiones, runbooks; hallazgos R-02, R-03, R-04, R-05, R-08; `tools.md` verificado contra versiones del lock |
| `docs/public/validation.md` (detectado en el submodule) | Sí | Evidencia pública con UUID real; hallazgo R-02 |
| `docs/internal/runbooks/*` (2) | Sí | `pending-and-risks.md` y `secrets-and-keys.md`; contexto de R-01/R-02 y notas internas desactualizadas |
| `docs/internal/validation/*` (README y logs) | Sí | Evidencia de eval/build/CI; confirma ausencia de pruebas runtime y de `switch` real; hashes de builds difieren entre público/interno (menor) |
| Aspectos de soporte: `base`, `filesystem-btrfs`, `power-hibernation`, `edge-dokploy`, `gaming-geforcenow`, `server-ci`, `server-nas`, `server-cache`, `server-secrets`, `secrets-sops`, `server-monitoring`, `hardening-*`, `work-browser`, `gaming-steam`, `multimedia-obs`, `firefox`, `printing`, `thunderbird` | Sí | Eval de timers (`btrfs-scrub@`, `forgejo-dump`, `harmonia-gc`, `fstrim`, `logrotate`, `flatpak-managed-install-timer`), permisos sops/servicio, firewall `lan0`/Tailscale, `flatpak-managed-install` con `Restart=on-failure`, `services.forgejo`/runner |
| `modules/dev/{devshell,formatter}.nix`, `.yamllint.yml`, `.sops.yaml`, `release-please-config.json`, `.github/PULL_REQUEST_TEMPLATE.md` | Sí | Herramientas de `check.sh` disponibles en devShell; configuración de release y YAML revisada |

## Hallazgos

### R-01 — Alta — La clave sops de Harmonia es ilegible para el servicio `harmonia`

**Evidencia:**
- `modules/aspects/server-cache.nix:5-8`: `services.harmonia.cache.signKeyPaths = [ "/run/secrets/server/harmonia-cache-key" ]` y `settings.bind = "0.0.0.0:5000"`.
- `modules/aspects/server-secrets.nix:36-42`: `sops.secrets."server/harmonia-cache-key"` con `owner = "root"`, `group = "root"`, `mode = "0400"`.
- Evaluación puntual de `enerbyserver` (sin build):
  - `harmonia`: `User=harmonia`, `Group=harmonia`, `signPaths=["/run/secrets/server/harmonia-cache-key"]`.
  - secreto: `owner=root`, `group=root`, `mode=0400`, `path=/run/secrets/server/harmonia-cache-key`.

**Impacto:** El usuario `harmonia` no puede abrir la clave de firma en `/run/secrets`. El servicio de caché binaria fallará al arrancar/firmar o quedará sin clave operativa; el fallo sólo aparecería en el host real o en un VM test, no en `nix eval`/build.

**Recomendación:** Cambiar a `owner = "harmonia"; group = "harmonia"; mode = "0400"` (o `0440` con grupo `harmonia`), aplicar `nixos-rebuild` y verificar `sudo -u harmonia test -r /run/secrets/server/harmonia-cache-key` y `systemctl status harmonia`; añadir una aserción/test que compare `owner/group/mode` de cada secreto con `User/Group` del servicio que lo consume.

**Relación `classify`:** `harmonia_clave_legible_servicio` = 0.06 (predicate) y `prioridad_arreglo_runtime` = `permisos_harmonia` 0.99.

### R-02 — Alta — UUIDs y detalles de hardware real en documentación pública; el runbook favorece commitear hardware real

**Evidencia:**
- `docs/public/storage-hibernation.md:8,14,42,45,48,50`: incluye el mapper LUKS real `luks-24b26d54-…` de la VM `enerbydev`, tamaños de swap/RAM y `boot.resumeDevice` real.
- `docs/public/validation.md:15`: repite el mismo mapper real y tamaños en la tabla pública de validación.
- `grep -rn '24b26d54' docs modules` devuelve coincidencias en `docs/public/...` y en el submódulo `docs/internal/...`; la regla 8 de `AGENTS.md` prohíbe commitear UUIDs reales/detalles de hardware local si el repo es público.
- `docs/public/operations.md:7-10`: el runbook de provisión copia `hardware-configuration.nix` directamente sobre `modules/_hardware/<host>.nix` (archivo rastreado) sin `scripts/use-local-hardware.sh` ni `git update-index --skip-worktree`; un `git add` posterior publicaría UUIDs reales.

**Impacto:** Fuga de detalles de hardware/almacenamiento en un repositorio público (submódulo `docs/public`) y riesgo de que el procedimiento documentado publique hardware real por accidente. `gitleaks` no detecta UUIDs, por lo que la fuga no la cubre el CI actual.

**Recomendación:** Sustituir en `docs/public` el UUID real por marcadores (`/dev/mapper/luks-<uuid>`, tamaños genéricos) y retirar la fila con datos reales de `docs/public/validation.md`; actualizar el runbook para usar `scripts/use-local-hardware.sh <host> <archivo>` y explicar `skip-worktree`; añadir un check de CI que rechace patrones `luks-[0-9a-f]{8}-...`/UUIDs de hardware en `docs/public` y `modules/_hardware` plantillas. Si se quiere conservar el dato real, dejarlo sólo en el submódulo privado.

**Relación `classify`:** `estado_runbooks_operativos` = `errores_comandos_documentados` 1.00; contexto de R-03.

### R-03 — Alta — El runbook de provisión usa `nixos-rebuild switch` en el entorno live, no `nixos-install`

**Evidencia:**
- `docs/public/operations.md:7-10`:
  ```bash
  nixos-generate-config --show-hardware-config | sudo tee /mnt/etc/nixos/hardware-configuration.nix
  sudo cp hardware-configuration.nix /etc/nixos/modules/_hardware/<host>.nix
  sudo nixos-rebuild switch --flake /etc/nixos#<host>
  ```
- El comando `cp` asume que `hardware-configuration.nix` está en el directorio actual, aunque el paso anterior lo escribió en `/mnt/etc/nixos/`; y `nixos-rebuild switch` actúa sobre el sistema live (ISO/minimal) o sobre el host actual, no instala en el sistema montado en `/mnt`.

**Impacto:** El procedimiento de provisión de un host nuevo no instala el sistema en el disco destino; puede modificar el entorno live o fallar por rutas inexistentes. Es un bloqueo de operación para los cuatro hosts con hardware pendiente (`enerbypc`, `enerbywork`, `enerbyserver`, `enerbyservice`).

**Recomendación:** Documentar el montaje y usar `nixos-install --flake /mnt/etc/nixos#<host>` (o la ruta del repo clonado) tras copiar/generar el hardware con `scripts/use-local-hardware.sh`; separar claramente “instalar sistema nuevo” de “actualizar host existente” (`nixos-rebuild switch --flake .#<host>`). Validar el runbook en una VM/ISO limpia.

**Relación `classify`:** `runbook_provision_usa_nixos_install` = 0.03 (predicate); `estado_runbooks_operativos` = `errores_comandos_documentados` 1.00.

### R-04 — Media — El comando documentado para crear el admin de Forgejo falla en NixOS

**Evidencia:**
- `docs/public/operations.md:48-49`:
  ```bash
  sudo -u forgejo forgejo admin user create --admin --username enerby --email admin@enerby.dev --random-password-file /tmp/forgejo-admin-pass
  sudo cat /tmp/forgejo-admin-pass
  ```
- Evaluación de `enerbyserver`: `services.forgejo.package.name = "forgejo-lts-15.0.15"`, pero `environment.systemPackages` no contiene `forgejo` (`forgejoPkgInSystem=false`); el binario del servicio no queda en `/run/current-system/sw/bin`, que es el PATH habitual de `sudo`.
- El comando no pasa `--config`/`--work-path`; ejecutado desde un cwd arbitrario (por ejemplo `/etc/nixos`) no apunta a `/var/lib/forgejo/custom/conf/app.ini` y puede usar una configuración por defecto/incorrecta.

**Impacto:** No se puede crear la cuenta admin siguiendo el runbook, lo que bloquea el registro del runner y el uso inicial de Forgejo. Además `/tmp/forgejo-admin-pass` queda en un directorio compartido hasta que se borra manualmente.

**Recomendación:** Usar la ruta absoluta del binario y la configuración del servicio (o añadir `pkgs.forgejo` a `environment.systemPackages` si se quiere el comando en PATH), por ejemplo resolver el paquete con `nix eval --raw .#nixosConfigurations.enerbyserver.config.services.forgejo.package` y ejecutar `sudo -u forgejo <store>/bin/forgejo --config /var/lib/forgejo/custom/conf/app.ini admin user create ...`; documentar `umask 077`/borrado seguro del archivo y verificarlo en VM antes del `switch`.

**Relación `classify`:** `estado_runbooks_operativos` = `errores_comandos_documentados` 1.00; `prioridad_arreglo_runtime` incluye `runbook_forgejo_wt` como opción secundaria.

### R-05 — Media — `wt config shell status` documentado no existe en worktrunk 0.83.0

**Evidencia:**
- `docs/public/operations.md:160`: `wt config shell status`.
- Ejecución real con worktrunk 0.83.0 del entorno:
  ```text
  $ wt config shell status
  error: unrecognized subcommand 'status'
  Usage: wt config shell [OPTIONS] <COMMAND>
  ```
- `wt config shell --help` lista `init`, `install`, `uninstall`, `show-theme`; `wt config show` es el que muestra el estado de `SHELL INTEGRATION` (probado con el `config.toml` generado en `/nix/store/...-config.toml`: `SHELL INTEGRATION ▲ Shell integration not configured`).
- En cambio, `wt config shell init zsh` sí funciona (`rc=0`) y `wt config plugins opencode install --help` sí existe.

**Impacto:** Un operador que siga el runbook obtiene un error; el diagnóstico de integración de shell queda roto en documentación pública.

**Recomendación:** Cambiar el ejemplo por `wt config show` (estado) y/o `wt config shell init zsh` (código de integración), y añadir una prueba de humo que ejecute todos los comandos documentados con `--help`/modo no destructivo.

**Relación `classify`:** `estado_runbooks_operativos` = `errores_comandos_documentados` 1.00; `prioridad_arreglo_runtime` incluye `runbook_forgejo_wt`.

### R-06 — Media — `hardening-common` sólo se aplica en `enerbywork` y `enerbyservice`

**Evidencia:**
- `modules/aspects/hardening-common.nix:1-40` define fail2ban, AppArmor, auditd, límites sshd y sysctls.
- Sólo lo importan `modules/aspects/hardening-workstation.nix:4` y `modules/aspects/hardening-edge.nix:4`.
- `modules/hosts/enerbyserver.nix:8-20` no importa `hardening-common` pese a exponer SSH (lan0 22), Forgejo (3000), Samba/NFS, Harmonia (5000), Grafana/Prometheus y un runner con Docker/host; `modules/hosts/enerbydev.nix:9-31` y `modules/hosts/enerbypc.nix:9-24` tampoco.
- Evaluación de `enerbyserver`: `services.fail2ban`/AppArmor/auditd no están habilitados por este aspecto; el firewall sí está activo y abre puertos en `lan0`/`tailscale0`.

**Impacto:** El servidor interno y los desktops con SSH abierto a LAN no tienen la misma línea base de hardening (fail2ban, perfiles AppArmor, auditd, `MaxAuthTries`, `LoginGraceTime`, sysctl); la documentación de validación sugiere que el hardening común ya estaba corregido, pero no cubre esos tres hosts.

**Recomendación:** Importar `hardening-common` en `enerbyserver` como mínimo (y evaluar para `enerbydev`/`enerbypc`, donde al menos conviene fail2ban/sshd y sysctl); si se decide no aplicarlo en desktops, documentar la excepción y añadir un test de qué hosts lo importan.

**Relación `classify`:** `cobertura_hardening_common` = `solo_work_y_service` 1.00.

### R-07 — Baja — Doble `compinit` en cada shell zsh (NixOS global + Home Manager)

**Evidencia:**
- `modules/aspects/user-enerby.nix:10`: `programs.zsh.enable = true` en NixOS.
- Eval en `enerbydev`: `programs.zsh.enableGlobalCompInit = true` y `enableCompletion = true` en NixOS; Home Manager también tiene `hm.programs.zsh.enableCompletion = true`.
- El `.zshrc` generado por Home Manager (`nix eval ... enerbydev ... zshInit`) empieza con `autoload -U compinit && compinit`; el módulo NixOS `nixos/modules/programs/zsh/zsh.nix:292-295` genera además `autoload -U compinit && compinit` en `/etc/zshrc`, que zsh lee en shells interactivos antes del `.zshrc` de usuario.

**Impacto:** `compinit` se ejecuta dos veces por shell interactivo (arranque más lento y posibles avisos de completions); con `carapace`/fpath de perfiles Nix puede haber orden no determinista entre ambos cálculos.

**Recomendación:** Desactivar el `compinit` global de NixOS (`programs.zsh.enableGlobalCompInit = false`) y mantener el de Home Manager que conoce los `fpath` de Nix; probar en una shell limpia el tiempo de arranque y que `carapace`/completions siguen funcionando.

**Relación `classify`:** `prioridad_arreglo_runtime` incluye `compinit_duplicado` como opción secundaria (0.00 en la salida porque el modelo priorizó Harmonia).

### R-08 — Media — Actualización de Dokploy documentada sin verificación de hash; bootstrap sin reintento

**Evidencia:**
- `modules/aspects/edge-dokploy.nix:5-8` fija `install.sh` de Dokploy v0.31.13 con `fetchurl` y hash `sha256-LhVwn32...`; el servicio `dokploy-bootstrap` es `Type=oneshot` con `RemainAfterExit=true`, `wants network-online.target` pero sin `Restart=on-failure` ni `RestartSec`.
- `docs/public/operations.md:88,101`: el bootstrap se presenta como “hash verificado”, pero la actualización manual es `curl -fsSL https://github.com/Dokploy/dokploy/releases/download/v0.31.13/install.sh | sudo bash -s update`, sin comprobar hash.
- Se inspeccionó el `install.sh` del store: soporta `update`, usa `get.docker.com` sólo si `docker` no existe (en NixOS existe) y publica el panel en 3000 con `mode=host`; el bootstrap no tiene reintento si en el arranque fallan red/Docker/registro.

**Impacto:** Cadena de suministro no reproducible en una actualización de un host edge público y riesgo de que un fallo transitorio de red/registro durante el primer boot deje Dokploy sin instalar hasta intervención manual; el guard de firewall sí se aplica en `PREROUTING` raw (verificado por evaluación), pero el bootstrap no es resiliente.

**Recomendación:** Para actualizar, descargar el script pinneado y verificar su hash (o servirlo desde una derivación Nix con `fetchurl`) antes de ejecutar `bash -s update`; añadir `Restart=on-failure`/`RestartSec` al bootstrap o una unidad de reintento con condición; probar el bootstrap y la regla raw en una VM/VPS limpia, incluido reinicio de Docker y `nixos-rebuild switch` (la recarga del firewall iptables sólo limpia cadenas `nixos-fw`, no la cadena raw, según el módulo de nixpkgs).

**Relación `classify`:** `riesgo_operativo_actual` = 3.75/4; relacionado con `prioridad_arreglo_runtime`.

### R-09 — Media — Ausencia de pruebas automatizadas de runtime y de comandos documentados

**Evidencia:**
- `scripts/ci/check.sh:1-47` sólo ejecuta formato, `flake check --no-build`, evaluación de los 5 `drvPath`, gitleaks, linters y políticas de rama/título (estas últimas sólo si hay variables de PR).
- `.github/workflows/ci.yml:39-40` ejecuta `./scripts/ci/check.sh`; no hay workflow ni `checks` Nix que ejecuten tests de servicios, permisos, zsh, runbooks o VM (`grep -rnE 'nixosTest|vm-test|bats' scripts .github modules` sin resultados).
- `docs/internal/validation/ci-policy-tests.txt` y `docs/public/validation.md` son evidencias manuales; `docs/internal/validation/README.md:24` reconoce que no se hizo `switch` ni pruebas en vivo de hibernación/GeForceNOW.
- `classify`: `madurez_pruebas_runtime` = 0.35/4 (probabilidad 0.65 de “Nula”, 0.35 de “Baja”).

**Impacto:** Los fallos R-01, R-02, R-03, R-04 y R-05 habrían pasado el CI actual; no hay red de seguridad para próximos cambios de módulos, secretos o runbooks.

**Recomendación:** Añadir una batería mínima en CI: (a) aserciones de `nix eval` que comparen `sops.secrets.*.owner/group` con `systemd.services.*.serviceConfig.User/Group`; (b) test de `scripts/use-local-hardware.sh` y de las políticas en un repo temporal; (c) test de shell generado (bindings Ctrl-R, número de `compinit`, `ssh-welcome` en TTY/no-TTY/subshell); (d) smoke test de comandos documentados (`wt config shell init zsh`, `wt config show`, `forgejo --help` con ruta); (e) como mínimo un `nixosTest` o VM script para `enerbyserver`/`enerbyservice` antes de `switch`.

**Relación `classify`:** `madurez_pruebas_runtime` 0.35/4; `riesgo_operativo_actual` 3.75/4.

### R-10 — Media — `power-hibernation` no valida `resume_offset` en swapfile ni evita falsos positivos con plantillas

**Evidencia:**
- `modules/aspects/power-hibernation.nix:9-14` sólo comprueba `config.boot.resumeDevice != ""`.
- Las plantillas `modules/_hardware/enerbypc.nix:55-59`, `enerbydev.nix:56-59`, `enerbywork.nix`, `enerbyserver.nix` usan `lib.mkDefault "/dev/mapper/luks-swap"`, por lo que la aserción pasa siempre en evaluación aunque el mapper real no exista; en swapfile Btrfs no se exige `resume_offset` en `boot.kernelParams`.
- `docs/public/storage-hibernation.md:85-90` y `docs/internal/validation/README.md:24` indican que hibernación sólo se validó por eval; no se ejecutó `systemctl hibernate`.

**Impacto:** Un host con swapfile Btrfs sin `resume_offset` o con mapper placeholder puede evaluar correctamente y fallar al hibernar (o arrancar de cero perdiendo la sesión); el error sólo aparece en runtime.

**Recomendación:** Añadir aserciones adicionales cuando `swapDevices` apunte a archivo (exigir `resume_offset=` en `boot.kernelParams` o calcularlo de forma documentada) y distinguir en el mensaje placeholders; programar prueba controlada de hibernación en `enerbydev` con ventana de recuperación y verificar `swapon --show`, `/proc/cmdline` y `journalctl -b -u systemd-hibernate-resume`.

**Relación `classify`:** `riesgo_operativo_actual` 3.75/4; `madurez_pruebas_runtime` 0.35/4.

### R-11 — Baja — Documentación de firewall desactualizada/placeholder en `enerbywork` y `enerbyserver`

**Evidencia:**
- `modules/hosts/enerbywork.nix:27-28` y `docs/public/operations.md:25` dicen firewall cerrado sin puertos abiertos; la evaluación de `enerbywork` devuelve `allowedUDPPorts=[5353]` (Avahi/mDNS aportado por el aspecto `printing`) y `trustedInterfaces=["tailscale0","lo"]`.
- `modules/hosts/enerbyserver.nix:26-35` y `server-nas.nix:41,60-77` usan la interfaz lógica `lan0` y subred `192.168.0.0/16`; no hay aserción que valide que la NIC real se llame `lan0`. `docs/internal/runbooks/pending-and-risks.md:9` ya lo reconoce como pendiente.

**Impacto:** Exposición inesperada de mDNS en work (baja) o pérdida de acceso LAN a servicios del servidor si la NIC real no coincide con `lan0` (los servicios seguirían por Tailscale, pero el runbook/documentación de puertos sería engañoso).

**Recomendación:** Documentar o desactivar Avahi/mDNS si no se usa impresión en red en work; renombrar la interfaz con udev a `lan0` o parametrizar el nombre real y añadir una aserción/eval check; actualizar la lista de puertos si se mantiene el placeholder.

**Relación `classify`:** `estado_runbooks_operativos` = `errores_comandos_documentados` 1.00 (parcial).

### R-12 — Info — Atuin sin configuración explícita; defaults de red no fijados

**Evidencia:** `modules/aspects/home/cli-core.nix:22-25` habilita `programs.atuin.enable = true` y `enableZshIntegration = true` sin `settings`; no hay `~/.config/atuin/config.toml` gestionado en `home.file`. Los defaults oficiales de Atuin incluyen sincronización/actualización remota salvo configuración explícita; en un entorno homelab con hardening puede no ser deseado que el cliente intente contactar servicios externos.

**Impacto:** Comportamiento de red/UX no determinista (según versión de Atuin y si hay login/sync) y no reproducible entre hosts.

**Recomendación:** Fijar `programs.atuin.settings = { auto_sync = false; update_check = false; ... }` si el objetivo es historial estrictamente local, o documentar la decisión y la URL de sincronización; probar que Ctrl-R sigue apuntando a `_atuin_search_widget` tras fijar settings.

**Relación `classify`:** `estado_ctrl_r_zsh` = `atuin_correcto` 1.00 (la integración de tecla es correcta; esta observación es de configuración/privacidad).

### R-13 — Info — Notas internas y evidencias de validación desactualizadas/divergentes

**Evidencia:** `docs/internal/runbooks/pending-and-risks.md:24,28` afirma que no hay remoto `origin`/auth `gh` y que faltan repositorios GitHub, mientras la sesión/entorno ya usa `origin` autenticado y el repo existe; `docs/public/validation.md` muestra hashes de builds distintos a `docs/internal/validation/README.md` (por ejemplo `enerbywork`), y `docs/internal/runbooks/pending-and-risks.md:38` dice que worktrunk no se ha probado en vivo (coherente, pero la evidencia pública puede leerse como completa).

**Impacto:** Bajo en runtime; puede confundir la priorización de pendientes y la reproducibilidad de la evidencia.

**Recomendación:** Actualizar ambos runbooks en el próximo commit documental y generar las tablas de validación desde una única fuente/script para evitar divergencias entre público e interno.

## Escenarios de prueba propuestos

| ID | Escenario | Pasos mínimos | Criterio de éxito |
|---|---|---|---|
| T-01 | Permisos de secretos y caché Harmonia (`enerbyserver`) | Desplegar `/var/lib/sops-nix/key.txt`, `sudo -u harmonia test -r /run/secrets/server/harmonia-cache-key`, `systemctl status harmonia`, `curl -fsS http://127.0.0.1:5000/nix-cache-info`, `systemctl status harmonia-gc.timer` | Harmonia arranca, lee la clave y responde `StoreDir: /nix/store`; el timer existe |
| T-02 | Bootstrap y firewall Dokploy (`enerbyservice` limpio) | En VM/VPS con Docker y Tailscale: bootear, `systemctl status dokploy-bootstrap dokploy-firewall-guard`, `sudo iptables -t raw -S PREROUTING`, probar puerto 3000 desde IP pública (debe caer), desde Tailscale/loopback (debe responder), reiniciar Docker/firewall y repetir | Bootstrap sólo una vez e idempotente; 3000 bloqueado en pública y accesible por Tailscale/loopback; regla persiste |
| T-03 | Actualización Dokploy verificada | Descargar `install.sh` v0.31.13, verificar sha256 `LhVwn32...`, ejecutar `bash -s update`, comprobar imagen/versión del servicio | Mismo hash que `edge-dokploy.nix`; actualización sin `curl | bash` sin verificación |
| T-04 | Flatpak/GeForceNOW (`enerbypc`) | Tras `switch`: `systemctl status flatpak-managed-install flatpak-managed-install-timer`, `flatpak list --app`, `flatpak run com.nvidia.geforcenow`, arranque con red temporalmente caída y comprobar reintento cada 60 s | App `com.nvidia.geforcenow` instalada desde remoto `GeForceNOW`; timer semanal activo; el servicio reintenta |
| T-05 | Btrfs/swap/hibernación (`enerbydev`) | `swapon --show`, `cat /proc/cmdline`, `systemctl list-timers | grep btrfs-scrub`, `sudo systemctl hibernate` con ventana de recuperación; si se usa swapfile, verificar `resume_offset` | Resume correcto en la misma sesión; `btrfs-scrub@-.timer` activo; `resume=`/`resume_offset=` correctos |
| T-06 | Zsh e integraciones CLI (`enerbydev` y host con `cli-core`) | `zsh -i` limpio: `bindkey '^R'` (debe ser `_atuin_search_widget`), contar ejecuciones de `compinit`, `echo $FZF_CTRL_R_COMMAND` (vacío), `wt config show`, `wt config shell init zsh`, `br`, `y`, `direnv`, `zoxide`, `starship`, `carapace` | Ctrl-R abre Atuin; `compinit` una vez; integraciones cargan sin errores; `wt config shell status` ya no aparece en docs |
| T-07 | Bienvenida SSH (`zsh.nix` + `mk-ssh-welcome`) | `SSH_CONNECTION="203.0.113.10 2222 192.0.2.1 22" ssh-welcome` en TTY y redirigido; shell local; subshell con `SSH_WELCOME_SHOWN=1`; `ssh-welcome` manual | Sólo aparece en sesión SSH; colores sólo con TTY; no se repite en subshell; no se muestra en local |
| T-08 | Runbook de provisión en ISO limpia | Montar disco en `/mnt`, generar hardware, aplicar `scripts/use-local-hardware.sh`, `nixos-install --flake /mnt/etc/nixos#<host>`, comprobar `git status` y que la plantilla pública sigue en el índice | Sistema instalado en `/mnt`; ninguna UUID real en `git diff`/índice; `git status` limpio |
| T-09 | Forgejo bootstrap y runner (`enerbyserver`) | Ejecutar el comando actualizado de creación de admin, registrar runner y sustituir UUID/token; `systemctl status forgejo forgejo-runner-default forgejo-dump.timer`; `forgejo admin user list` | Admin creado con contraseña en archivo seguro borrado; runner conectado; dump timer activo |
| T-10 | CI y runbooks automáticos | Ejecutar `./scripts/ci/check.sh` en devShell; añadir y correr tests de `use-local-hardware.sh`, políticas de rama/título, comandos `wt`/Forgejo y gitleaks de UUIDs en `docs/public` | CI falla ante regresiones de R-02/R-03/R-04/R-05 y pasa en configuración corregida |

## Recomendaciones priorizadas

1. **Antes de cualquier `switch` real (P0):**
   - Corregir owner/group de `server/harmonia-cache-key` a `harmonia:harmonia` y probar lectura con `sudo -u harmonia`.
   - Sanitizar `docs/public/storage-hibernation.md` y `docs/public/validation.md` (sin UUIDs reales/tamaños de hardware local); actualizar `operations.md` para usar `scripts/use-local-hardware.sh` y `nixos-install --flake` en provisión.
   - Corregir los comandos documentados de Forgejo admin (`forgejo` con ruta/config correctas) y worktrunk (`wt config show`/`wt config shell init zsh`).
   - Importar `hardening-common` en `enerbyserver` (y decidir/documentar desktops) antes de exponer servicios en LAN/Tailscale.
   - Ejecutar T-01, T-02, T-04, T-05, T-08 y T-09 en VM/ventana controlada; no hacer `switch` sin backup y acceso de recuperación.
2. **Siguiente iteración (P1):**
   - Añadir las pruebas de CI descritas en R-09 (aserción sops/servicio, zsh/bindkeys/compinit, SSH welcome, script de hardware, comandos documentados y `nixosTest` mínimo para server/edge).
   - Desactivar el `compinit` global de NixOS (`programs.zsh.enableGlobalCompInit = false`) y medir arranque de zsh.
   - Añadir `Restart=on-failure`/`RestartSec` a `dokploy-bootstrap` y actualizar Dokploy con hash verificado; documentar/ajustar Avahi en work y la interfaz `lan0` en server.
   - Reforzar `power-hibernation` con validación de `resume_offset` en swapfile y actualizar notas internas/evidencias para que público e interno coincidan.
3. **Mejoras de bajo coste (P2):**
   - Fijar `programs.atuin.settings` (`auto_sync`, `update_check`) según política de privacidad.
   - Revisar si conviene habilitar firma de commits (`commit.gpgsign`) en la configuración global de Git si se desea cumplir “idealmente firmados”.
   - Mantener `flatpak-managed-install` con reintentos (ya verificado) y documentar que `uninstallUnmanaged` queda desactivado por defecto.

## `classify` — resumen de ejecución

- Entrada: `audits/classify/ds-oc-1-runtime-input.json`
- Salida: `audits/classify/ds-oc-1-runtime-output.json`
- Preguntas: **8** (2 predicate, 4 choice, 2 score); herramienta real `classify` (OpenCode 2.6.7), `rc=0`.

| Pregunta | Resultado |
|---|---|
| `harmonia_clave_legible_servicio` (predicate) | 0.06 (no legible) |
| `prioridad_arreglo_runtime` (choice) | `permisos_harmonia` 0.99 |
| `runbook_provision_usa_nixos_install` (predicate) | 0.03 (no lo usa) |
| `estado_ctrl_r_zsh` (choice) | `atuin_correcto` 1.00 |
| `cobertura_hardening_common` (choice) | `solo_work_y_service` 1.00 |
| `estado_runbooks_operativos` (choice) | `errores_comandos_documentados` 1.00 |
| `madurez_pruebas_runtime` (score 0-4) | 0.35 (Nula 0.65 / Baja 0.35) |
| `riesgo_operativo_actual` (score 0-4) | 3.75 (Alto 0.25 / Muy alto 0.75) |

## Conclusión

La configuración evalúa y cubre bien la mayor parte del perfil solicitado; en particular, la integración zsh (fzf sin Ctrl-R por `FZF_CTRL_R_COMMAND=""`, Atuin enlazando `_atuin_search_widget`, `broot`/`yazi`/`direnv`/`starship`/`carapace`/`worktrunk` generados), las versiones documentadas y los timers/servicios declarados son coherentes. No obstante, el estado **no está listo para un `switch` de producción sin corregir primero R-01, R-02 y R-03**, y conviene resolver R-04/R-05/R-06 y añadir las pruebas de runtime de R-09 antes de considerar la operación madura. El riesgo principal no es de evaluación Nix sino de **permisos efectivos en runtime, exposición de datos reales en documentación pública y comandos de runbook no ejecutables**, precisamente los puntos que el CI actual no cubre.

## Fuentes y referencias

- NixOS Manual — instalación con `nixos-install`: <https://nixos.org/manual/nixos/stable/#sec-installation-installing>
- NixOS option `programs.zsh.enableGlobalCompInit`: <https://mynixos.com/nixpkgs/option/programs.zsh.enableGlobalCompInit>
- NixOS option `services.btrfs.autoScrub`: <https://mynixos.com/nixpkgs/option/services.btrfs.autoScrub>
- NixOS option `services.harmonia.cache.signKeyPaths`: <https://mynixos.com/nixpkgs/option/services.harmonia.cache.signKeyPaths>
- NixOS option `services.sops` / sops-nix (owner/group/mode de secretos): <https://github.com/Mic92/sops-nix>
- NixOS option `networking.firewall.extraCommands` (base iptables del firewall): <https://mynixos.com/nixpkgs/option/networking.firewall.extraCommands>
- Home Manager options `programs.fzf.historyWidget.command` y `programs.zsh`: <https://nix-community.github.io/home-manager/options.xhtml>
- worktrunk — documentación oficial de CLI/configuración: <https://worktrunk.dev/>
- Atuin — configuración por defecto (`auto_sync`, `update_check`): <https://docs.atuin.sh/configuration/config/>
- Forgejo — línea de comandos/admin: <https://forgejo.org/docs/latest/admin/command-line/>
- Dokploy — instalación oficial: <https://docs.dokploy.com/docs/core/installation>
- nix-flatpak — servicio `flatpak-managed-install` y actualizaciones: <https://github.com/gmodena/nix-flatpak>
- NixOS Wiki — Btrfs: <https://nixos.wiki/wiki/Btrfs>
- Claude Code — repositorio y settings: <https://github.com/anthropics/claude-code>
- OpenCode — documentación: <https://opencode.ai/docs/>
- GeForceNOW Linux (remoto oficial Flatpak declarado en el repo): <https://international.download.nvidia.com/GFNLinux/flatpak/geforcenow.flatpakrepo>
- Código fuente auditado: commit base `f7b79aca2b0f0b433121d8dc69131948325ef800` y derivaciones de nixpkgs/Home Manager inspeccionadas en `/nix/store` durante la evaluación.
