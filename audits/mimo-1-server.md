# Auditoría mimo-1-server — `enerbywork`, `enerbyserver`, `enerbyservice`

## Metadatos

| Campo | Valor |
|---|---|
| Modelo | `opencode/mimo-v2.6-flash-free` |
| Slug | `mimo-1-server` |
| Rama | `docs/audit-mimo-1-server` |
| Commit base | `f7b79ac` (`dev`, "docs(validation): actualiza evidencia de nuevas características") |
| Repo / worktree | `/etc/nixos` → `/home/enerby/audit-worktrees/mimo-1-server` |
| Remoto | `origin` = `enerBydev/nixos-dendritic` (GitHub) |
| Fecha | 2026-12-30 |
| Modo | **Solo lectura** (sin builds, sin `nixos-rebuild`, sin `nix flake update/lock`, sin modificar código/docs/submódulos) |
| Herramientas MCP | `nix.*` (nix-super-skill) **no disponibles** en la sesión → se usó la CLI `nix eval` (Nix 2.35.6); documentado en Metodología |
| Artefactos | `audits/mimo-1-server.md`, `audits/classify/mimo-1-server-input.json`, `audits/classify/mimo-1-server-output.json` (8 preguntas) |

---

## Resumen ejecutivo

Se auditaron los tres hosts "no personales" del flake: la workstation endurecida `enerbywork`, el homelab `enerbyserver` (monitoring + NAS + caché + CI) y el VPS edge `enerbyservice` (Dokploy/Traefik). La configuración es **sólida en lo estructural**: separación por aspectos, SSH solo por llave con `AllowUsers`, sops-nix con clave age por host y claves privadas fuera del repo, secretos leídos con `$__file{}`/`LoadCredential` (nunca en el store en claro), firewall por interfaz, y documentación pública/interna muy exhaustiva y en general **concordante con el código**.

Los hallazgos se concentran en tres ejes: (1) `enerbyserver` es el host con más servicios y el **único de los tres sin `hardening-common`** (sin fail2ban, AppArmor, auditd ni sysctl/SSH endurecidos); (2) servicios de monitoring **sin autenticación ni TLS** expuestos a LAN y a toda la tailnet; (3) el edge `enerbyservice` depende de un **guard oneshot de iptables** que solo cubre el puerto 3000, mientras que Docker puede publicar cualquier otro puerto saltándose el firewall de NixOS.

| # | Hallazgo | Severidad | classify |
|---|---|---|---|
| H-01 | `enerbyserver` no importa `hardening-common` (fail2ban/AppArmor/auditd/sysctl/SSH tuning ausentes) | **Alta** | `servidor_sin_hardening_es_hallazgo_critico` = 0.78 (true) |
| H-02 | `forgejo-runner` con grupo `docker` (root-equivalente) + runtime `host` con nix/git | **Alta** | `runner_docker_es_riesgo_alto` = 0.73 (true) |
| H-03 | Prometheus `0.0.0.0:9090` sin auth y Grafana `:3001` HTTP sin TLS en LAN/Tailscale; Loki `0.0.0.0:3100` con `auth_enabled=false` | Media | `prometheus_sin_auth_es_riesgo_aceptable` = 0.34 (false → corregir) |
| H-04 | NFS `/srv/nas` a `192.168.0.0/16` con `rw` + `all_squash` (AUTH_SYS); Samba `smb encrypt=desired` | Media | `nfs_all_squash_16` → `subred_estrecha_hosts` (0.96) |
| H-05 | Docker puede saltarse el firewall en el edge; guard raw del 3000 no autoreparable; `checkReversePath=loose`; `tailscale0` duplicado | Media | `guard_3000_dokploy` → `docker_user_nftables` (0.78) |
| H-06 | Interfaz lógica `lan0` inexistente en la plantilla → todas las reglas LAN no aplican (servicios inalcanzables por LAN) | Media (funcional/de operación) | incluida en `prioridad_remediacion` → `hardening_server_mas_lan0` (0.65) |
| H-07 | `enerbywork` declara UDP **5353** (avahi vía COSMIC) pese a documentarse "sin puertos abiertos" | Baja | — |
| H-08 | Docs nombran `secrets/work/` y `secrets/service/` que no existen en el repo | Baja | `docs_concuerdan_con_codigo` = 0.76 (true: desajustes menores) |
| H-09 | Los secretos vivos están en `secrets/server/example.yaml` (nombre de placeholder) | Baja | `gestion_secrets_vivos` → `renombrar_a_server_yaml` (0.99) |
| H-10 | Sin trabajos de backup declarados (solo `restic`/`borgbackup` instalados) para Forgejo/Grafana/NAS/Dokploy-Postgres | Baja | — |
| H-11 | SSH a internet en `enerbyservice` con `fail2ban` por defecto (bantime corto) y sin límites `MaxStartups` | Baja | — |
| H-12 | `nix.settings.trusted-users = [root @wheel]` y `allowUnfree` global en `base` (aceptado, anotado) | Informativa | — |

**Top 5 (para remediación inmediata):** H-01, H-02, H-05, H-03, H-06.

---

## Metodología

1. **Carga de `nix-super-skill`**: leídos `.opencode/skills/nix-super-skill/SKILL.md` (40 líneas) y `.opencode/skill/nix-super-skill/USAGE.md` (86 líneas). Los MCP `nix.*` **no están disponibles** en esta sesión (catálogo Code Mode sin `nix-super-skill`), por lo que —según el contrato "MCP startup, timeouts and fallback"— se usó la CLI `nix` para la operación concreta (evaluación de opciones/valores) y se declara explícitamente: **no hay resultados MCP, todos los valores vienen de `nix eval`**.
2. **Barrido de inventario**: `git ls-files` (102 entradas, incluye ocultos `.sops.yaml`, `.gitignore`, `.github/*` y los submódulos `docs/public`, `docs/internal` inicializados), `git submodule status`, `wc -l` de todos los ficheros del alcance para dimensionar lecturas (los aspectos del alcance suman 779 líneas + 124 de hardware + 686 de docs).
3. **Lectura íntegra** de: `modules/hosts/{enerbywork,enerbyserver,enerbyservice}.nix`, los 20 aspectos indicados, `modules/aspects/home/*` (6), `modules/aspects/base.nix`, `user-enerby.nix`, `modules/_hardware/*` (3), `.sops.yaml`, `secrets/server/example.yaml`, `docs/public/{hosts,secrets,operations,storage-hibernation}.md` y `docs/internal/runbooks/{pending-and-risks,secrets-and-keys}.md` (más `SECURITY.md`, `scripts/ci/check.sh`, `.github/workflows/host-build.yml` como transversales).
4. **Verificación por evaluación** (comandos reales, sin construir):
   ```bash
   nix flake metadata --no-write-lock-file                       # inputs sin tocar el lock
   nix eval --raw .#nixosConfigurations.enerbyserver.pkgs.path    # ruta de nixpkgs para leer módulos
   nix eval --json .#nixosConfigurations.<host>.config --apply '<expr>'   # ×5 ejecuciones por host
   nix eval --raw .#nixosConfigurations.enerbyserver.config.services.forgejo-runner.instances.default.configFile
   ```
   Se extrajeron: firewall efectivo (globales + `interfaces` + `trustedInterfaces`), ajustes SSH, presencia de fail2ban/AppArmor/auditd/sysctl, secretos sops (owner/mode/ruta), servicios monitoring/NAS/CI, grupos del usuario `enerby` y del runner, `LoadCredential` de `harmonia` y `forgejo-runner`, y versiones de Grafana/plugins.
5. **Lectura de módulos de nixpkgs** (nixpkgs `c0e0185d`, ruta `/nix/store/4z9j2480…-source`) para contrastar comportamiento real: `services.alloy` (`configPath=/etc/alloy` y `environment.etc."alloy/config.alloy"` documentado), `services.harmonia` (`User=harmonia`, `DynamicUser`, `LoadCredential`), `forgejo-runner` (`DynamicUser`, `SupplementaryGroups=[docker]`, `token_url` vía `$CREDENTIALS_DIRECTORY`), `cosmic.nix:171` (`services.avahi.enable = mkDefault true`), `sysctl.nix:114` (`kernel.kptr_restrict = mkDefault 1`).
6. **Fuentes**: `mynixos.com`, `wiki.nixos.org`, `search.nixos.org`, documentación oficial Prometheus/Grafana/Loki/Alloy/Samba/NFS/Forgejo/Dokploy/Traefik/Docker/Tailscale/sops-nix/NixOS; todas las URLs citadas en Fuentes fueron **verificadas con `curl -L -w %{http_code}`** (se descartaron las que devolvieron 404).
7. **classify**: `classify audits/classify/mimo-1-server-input.json audits/classify/mimo-1-server-output.json` → `classify OK` en 1 m 44 s, 8 preguntas (4 `predicate`, 4 `choice`).
8. **Limitaciones**: sin builds ni `nix flake check` (prohibidos por el encargo); `gitleaks` no está instalado localmente (`scripts/ci/check.sh:22` lo invoca sólo en CI), por lo que el barrido de secretos fue heurístico (`grep -E "AGE-SECRET-KEY|BEGIN … PRIVATE|password=…"`, sin coincidencias reales); no se ejecutó `iptables`/`systemctl` en un host real; los submódulos `docs/public` y `docs/internal` se leyeron sin modificar.

---

## Matriz de cobertura

| Archivo / grupo | Estado | Notas |
|---|---|---|
| `modules/hosts/enerbywork.nix` | ✅ leído + eval | imports, firewall, bienvenida |
| `modules/hosts/enerbyserver.nix` | ✅ leído + eval | firewall `interfaces.lan0` |
| `modules/hosts/enerbyservice.nix` | ✅ leído + eval | sin `networking.firewall` propio (lo aporta `hardening-edge`) |
| `openssh`, `network-manager`, `tailscale` | ✅ leído + eval | `openFirewall=false`, `AllowUsers`, sysctl |
| `desktop-cosmic`, `audio-pipewire`, `printing` | ✅ leído + eval | COSMIC ⇒ avahi (ver H-07); CUPS `localhost:631` |
| `hardening-common/-workstation/-edge` | ✅ leído + eval | efectivo en work/service, **ausente en server** |
| `secrets-sops`, `server-secrets` | ✅ leído + eval | claves/rutas/owner/mode verificados |
| `server-monitoring` | ✅ leído + eval | Prometheus/Grafana/Loki/Alloy + firewall |
| `server-nas` | ✅ leído + eval | Samba/NFS + puertos |
| `server-cache` | ✅ leído + eval | Harmonia bind/GC/`signKeyPaths` |
| `server-ci` | ✅ leído + eval | Forgejo/runner/docker |
| `edge-dokploy` | ✅ leído | bootstrap + guard raw (sin ejecutar) |
| `work-browser`, `thunderbird` | ✅ leído | políticas Firefox ESR |
| `filesystem-btrfs`, `power-hibernation` | ✅ leído + eval | `resume=` verificado en `kernelParams` |
| `home/{gui-apps,work-apps,cli-core,ai-agents,user-base,zsh}` | ✅ leído | `ai-agents`/`cli-core` llegan vía `user-enerby.nix` a los 5 hosts |
| `modules/_hardware/{enerbywork,enerbyserver,enerbyservice}.nix` | ✅ leído | plantillas sin config de red (ver H-06) |
| `secrets/server/example.yaml`, `.sops.yaml` | ✅ leído | cifrado, sin volcar valores |
| `docs/public/{hosts,secrets,operations,storage-hibernation}.md` | ✅ leído | concordancia con eval |
| `docs/internal/runbooks/*` | ✅ leído | pendientes y riesgos |
| Transversales: `base.nix`, `user-enerby.nix`, `_lib/mk-ssh-welcome.nix`, `SECURITY.md`, `scripts/ci/check.sh`, `.github/workflows/host-build.yml` | ✅ leído | |
| `modules/aspects/*` fuera del alcance (dev-*, gaming-*, firefox, multimedia, …) | ⬜ no cubierto | fuera del alcance del slug |
| Hosts `enerbypc`, `enerbydev` | ⬜ no cubiertos | fuera del alcance |
| Builds / `nix flake check` / `nixos-rebuild` / `nix flake update` | ⛔ no ejecutados | prohibidos por el encargo |
| Ejecución en vivo de Docker/iptables/Forgejo/Grafana | ⛔ no ejecutada | requiere host real |

---

## Hallazgos

### H-01 — `enerbyserver` carece de `hardening-common` (severidad: **Alta**)

- **Evidencia**:
  - `modules/hosts/enerbyserver.nix:8-20` importa `base filesystem-btrfs power-hibernation tailscale openssh server-monitoring server-nas server-cache server-ci server-secrets user-enerby` — **no** importa `hardening-*`; `modules/hosts/enerbywork.nix:21` sí importa `hardening-workstation` y `modules/hosts/enerbyservice.nix:13` `hardening-edge`.
  - `nix eval --json .#nixosConfigurations.enerbyserver.config --apply '…'` → `{"apparmor":false,"auditd":false,"fail2ban":false,"kptr":1,"rpFilter":"unset","sshMaxAuth":"unset","sshGrace":"unset","sshAlive":"unset"}`.
  - Mismo eval en los otros hosts → `{"fail2ban":true,"apparmor":true,"auditd":true,"kptr":2}` (work) y `{"fail2ban":true,"apparmor":true,"auditd":true,"kptr":2,"dmesg":1,"maxAuth":3}` (service).
  - `modules/aspects/hardening-common.nix:3,5-8,10,12-17,19-38` aporta fail2ban, AppArmor + `apparmor-profiles`, auditd, `MaxAuthTries=3`, `LoginGraceTime=30`, `ClientAliveInterval/CountMax` y 18 sysctls (`kptr_restrict=2`, `dmesg_restrict=1`, `unprivileged_bpf_disabled=1`, `yama.ptrace_scope=1`, rp_filter, anti-redirects, `log_martians`…).
  - `nixpkgs/…/nixos/modules/config/sysctl.nix:114` → `"kernel.kptr_restrict" = lib.mkDefault 1;` (por eso el server queda en 1, no en 2); `dmesg_restrict`, `yama.ptrace_scope` y `unprivileged_bpf_disabled` **no están definidos** en el server (`{"dmesg":"unset","bpf":"unset","ptrace":"unset"}`).
- **Impacto**: el host con más superficie (SSH en LAN, Forgejo+Actions, Grafana/Prometheus, Samba/NFS, Docker, Harmonia) es el único sin detección de intrusos (fail2ban), sin confinamiento (AppArmor), sin auditoría (auditd) y con los sysctls/kernel en valores por defecto; además el ajuste de SSH (`MaxAuthTries=3`, `LoginGraceTime=30`, `ClientAliveInterval/CountMax`) vive en `hardening-common.nix:12-17` y **no llega a aplicarse** en este host (sólo rigen los de `openssh.nix:8-14`, incluidos `PasswordAuthentication=false` y `AllowUsers`).
- **Recomendación**: importar `hardening-common` en `modules/hosts/enerbyserver.nix` (una línea en el `imports`), manteniendo el firewall por interfaz ya existente. Validar con `nix eval --raw .#nixosConfigurations.enerbyserver.config.system.build.toplevel.drvPath` y `nix flake check --no-build`.
- **classify**: `servidor_sin_hardening_es_hallazgo_critico` = **0.78 (true)**; `prioridad_remediacion` → `hardening_server_mas_lan0` (**0.65**, conf. 0.53).

### H-02 — `forgejo-runner`: grupo `docker` + runtime `host` (severidad: **Alta**)

- **Evidencia**:
  - `modules/aspects/server-ci.nix:31-60` (`runtimes = { docker = true; host = true; }`, `hostPackages` con `nix`, `git`, `bash`…, `runner.labels = [ "docker:docker://node:24-bookworm" "host:host" ]`).
  - nixpkgs `nixos/modules/services/continuous-integration/forgejo-runner.nix:495` (`DynamicUser = true`) y `:518-523` (`SupplementaryGroups = optionals instance.runtimes.docker [ "docker" ] …`).
  - Eval → `{"runnerSupp":["docker"],"runnerLoadCred":["server__connections__default__token_url:/run/secrets/server/forgejo-runner-token"]}`.
  - `modules/aspects/server-ci.nix:37` → `uuid = "00000000-0000-0000-0000-000000000000"` (placeholder) y `secrets/server/example.yaml:21` token aún placeholder (confirmado en `docs/internal/runbooks/secrets-and-keys.md`).
  - `docs/public/operations.md:55` ya documenta: "los jobs corren con acceso al daemon Docker: no confiar en PRs no revisados".
- **Impacto**: pertenecer al grupo `docker` equivale a **root** en el host (daemon sin aislamiento): un job malicioso o un token filtrado obtiene control total de `enerbyserver` (NAS, secretos `root:root 0400` en `/run/secrets`, caché firmada). El runtime `host` añade ejecución directa con `nix`/`git` como usuario dinámico. El registro de Forgejo está deshabilitado (`server-ci.nix:20`) lo que reduce, pero no elimina, el riesgo (ya existe un repo con Actions).
- **Recomendación**: (a) retirar `runtimes.host = true` salvo necesidad demostrada; (b) preferir el runner en contenedor sin grupo `docker` (o Docker rootless / `podman` con usuario dedicado); (c) mantener `hostPackages` mínimo; (d) separar un runner de "confianza alta" sólo para repos propios y no registrar runners en repos con PRs externos.
- **classify**: `runner_docker_es_riesgo_alto` = **0.73 (true)**.

### H-03 — Monitoring sin autenticación ni TLS en LAN/Tailscale (severidad: **Media**)

- **Evidencia**:
  - `modules/aspects/server-monitoring.nix:4-6` → `services.prometheus = { listenAddress = "0.0.0.0"; port = 9090; }`; `:32-35` → `networking.firewall.interfaces.lan0.allowedTCPPorts = [ 3001 9090 ]`.
  - Eval → `{"promWebConfig":null}` (no hay `webConfigFile`/basic_auth) y `{"promListen":"0.0.0.0"}`.
  - `server-monitoring.nix:46-49` → Grafana `http_addr = "0.0.0.0"`, `http_port = 3001`, `root_url = "http://enerbyserver:3001/"` (HTTP, sin TLS); `:51-55` → credenciales por `$__file{/run/secrets/server/grafana-*}` ✅.
  - `server-monitoring.nix:81-84` → Loki `auth_enabled = false` y `http_listen_address = "0.0.0.0"` (3100 **no** está en el firewall: eval → `lan0 tcp = [22,111,139,445,2049,3000,3001,5000,9090,20048,32765,32769]`).
  - `modules/aspects/tailscale.nix:7` → `trustedInterfaces = [ "tailscale0" ]`: **toda** la tailnet ve9090/3001 sin auth en Prometheus.
- **Impacto**: cualquier equipo de la LAN (IoT, invitados) o de la tailnet puede leer métricas del host (versiones, rutas, red, procesos), consultar la API de Prometheus y, en Grafana, intentar login por HTTP en claro (credenciales en tránsito). Loki, al no estar abierto en el firewall, sólo es alcanzable desde el propio host (su bind `0.0.0.0` es innecesario). El mismo patrón HTTP-en-claro aplica a Forgejo (`HTTP_ADDR=0.0.0.0`, `PROTOCOL=http`, eval) y al endpoint de la caché Harmonia en la LAN/tailnet.
- **Recomendación**: Prometheus → `listenAddress = "127.0.0.1"` (se scrapea igual desde loopback) o `services.prometheus.webConfigFile` con `basic_auth` (https://prometheus.io/docs/guides/basic-auth/); Grafana → acceso por Tailscale con HTTPS (reverse proxy o `server.protocol = https` con cert) o bind a la IP de Tailscale; Loki → `http_listen_address = "127.0.0.1"`. Documentar en `operations.md`.
- **classify**: `prometheus_sin_auth_es_riesgo_aceptable` = **0.34 → false (debe corregirse)**.

### H-04 — NFS `192.168.0.0/16` `rw` + `all_squash`; Samba `desired` (severidad: **Media**)

- **Evidencia**:
  - `modules/aspects/server-nas.nix:39-51` → `exports."​/srv/nas"."192.168.0.0/16" = [ "rw" "sync" "no_subtree_check" "all_squash" "anonuid=1000" "anongid=100" ]` (comentario `:41`: "Ajustar a la subred LAN real").
  - `server-nas.nix:16-22` → `map to guest = "Never"`, `server min protocol = "SMB2_10"`, `smb encrypt = "desired"`; `:23-31` → share `nas` con `valid users = <enerby>` ✅.
  - Eval → `{"nfsd":true,"sambaShares":["global","nas"],"sambaGlobal":{"encrypt":"desired","minProto":"SMB2_10"}}`; puertos NFS/SMB abiertos en `lan0` (`server-nas.nix:60-77`).
  - `docs/public/operations.md:70` y `hosts.md:52` reproducen la subred `/16`.
- **Impacto**: NFSv3/AUTH_SYS no autentica de verdad: **cualquier host** de `192.168.0.0/16` (red amplia, incluye invitados/IoT si el router la usa) puede montar `/srv/nas` y leer/escribir como UID 1000 (`enerby`) — un rango 655 veces mayor que `/24`. Con `smb encrypt = desired` el cifrado SMB3 es opcional por cliente.
- **Recomendación**: acotar a la subred real o a hosts concretos (`192.168.1.10/32`), valorar `root_squash`+UIDs dedicados en lugar de `all_squash` universal, y subir a `smb encrypt = required` + `server signing = mandatory` en el share (https://linux.die.net/man/5/smb.conf, https://man7.org/linux/man-pages/man5/exports.5.html).
- **classify**: `nfs_all_squash_16` → `subred_estrecha_hosts` = **0.96** (conf. 0.95).

### H-05 — Docker vs firewall en el edge y guard no autoreparable (severidad: **Media**)

- **Evidencia**:
  - `modules/aspects/hardening-edge.nix:6-16` → `allowedTCPPorts = [22 80 443]`, `allowedUDPPorts = [443]`, `trustedInterfaces = [ "tailscale0" ]` (eval → `fwTrusted = ["tailscale0","tailscale0","lo"]`: **duplicado** con `tailscale.nix:7`), `checkReversePath` eval → `"loose"` (por `server-ci.nix:4` y `edge-dokploy.nix:12`).
  - `modules/aspects/edge-dokploy.nix:59-83` → `dokploy-firewall-guard` es un **oneshot** que inserta una única regla `iptables -t raw -C/-I PREROUTING -p tcp --dport 3000 ! -i tailscale0 ! -i lo -j DROP`; no se re-ejecuta si se limpian las reglas, no cubre puertos distintos de 3000 ni el tráfico de contenedores a contenedor.
  - `edge-dokploy.nix:11` → `virtualisation.docker.enable = true`: Docker publica puertos con sus propias cadenas nat/DOCS, **por fuera** del INPUT de NixOS (comentario propio en `:55-58`: "Docker publica el panel en 3000 con mode=host y puede saltarse el firewall de NixOS").
  - `docs/public/hosts.md:62`, `operations.md:89-93`, `docs/internal/runbooks/pending-and-risks.md` ya documentan el riesgo y piden verificar con `iptables -t raw -S PREROUTING`.
- **Impacto**: cualquier aplicación que se publique desde Dokploy/Traefik con `mode=host` (8080, 9090, bases de datos…) queda expuesta a internet **sin pasar por las reglas 22/80/443**; si el guard no vuelve a correr tras un reinicio/limpieza, el panel 3000 queda expuesto también. `checkReversePath = "loose"` relaja el anti-spoofing en ambos hosts.
- **Recomendación**: reglas persistentes en la cadena **`DOCKER-USER`** (o `networking.firewall.extraCommands`/nftables) que sólo permitan 80/443 + tráfico de Tailscale para todo lo que publique Docker; mantener el guard como defensa adicional pero hacerlo verificable (timer o comprobación en runbook/CI); eliminar el `trustedInterfaces` duplicado de `hardening-edge.nix:14` (ya lo aporta `tailscale.nix`); reevaluar `checkReversePath`.
- **classify**: `guard_3000_dokploy` → `docker_user_nftables` = **0.78** (conf. 0.71).

### H-06 — La interfaz `lan0` no existe en la plantilla de hardware (severidad: **Media**, funcional/operación)

- **Evidencia**: `modules/_hardware/enerbyserver.nix:1-59` es una plantilla **sin** configuración de red (`grep -n "networking\|lan0" modules/_hardware/*.nix` → sin coincidencias); `modules/hosts/enerbyserver.nix:34` y `server-{monitoring,nas,cache,ci}.nix` abren todos los puertos en `networking.firewall.interfaces.lan0`. Eval → `firewallIface = {"lan0":{…}}`, es decir, reglas ligadas a un nombre de interfaz que hoy no existe.
- **Impacto**: con la NIC real (`ens3`, `enp1s0`…) **ninguna** regla LAN coincide: SSH por LAN y todos los servicios (3000/3001/5000/9090/SMB/NFS) quedan inalcanzables (sólo Tailscale, que es `trusted`). No es un agujero de seguridad, pero sí una trampa de operación difícil de diagnosticar ("el servidor no responde en LAN") y un falso sentido de "servicios publicados". Los runbooks lo mencionan (`pending-and-risks.md`) pero no la consecuencia concreta.
- **Recomendación**: renombrar a la interfaz real al provisionar (o usar `networking.firewall.interfaces."enp*"`… no soportado: mejor usar `networking.firewall.interfaces.<nombre real>` con un `let interface = "…";` reutilizable en los 4 aspectos), añadir aserción/`warnings` si `lan0` no existe, y documentar el comando de verificación `nft list ruleset | grep lan0`.
- **classify**: incluida en `prioridad_remediacion` → `hardening_server_mas_lan0` (0.65).

### H-07 — `enerbywork` expone UDP 5353 (mDNS) pese a "sin puertos abiertos" (severidad: **Baja**)

- **Evidencia**: eval → `{"avahi":true,"avahiOpenFw":true,"mdns":[5353]}` y `fwUdp = [5353]` en `enerbywork`; origen: `nixpkgs/…/services/desktop-managers/cosmic.nix:171` (`services.avahi.enable = lib.mkDefault true`) + `avahi.openFirewall` por defecto; `docs/public/hosts.md:9,45` ("firewall default-deny", "sin puertos abiertos") y el comentario de `modules/hosts/enerbywork.nix:27` ("sin puertos abiertos a LAN/WAN") contradicen el eval.
- **Impacto**: divulgación de servicios/nombre del host vía mDNS a toda la LAN y desajuste docs↔código (baja, pero en un host declarado "estricto").
- **Recomendación**: `services.avahi = { enable = false; openFirewall = false; }` si no se necesita descubrimiento, o corregir la frase en `hosts.md`/comentario del host a "sin puertos TCP; UDP 5353 (mDNS) por COSMIC".
- **classify**: sin pregunta específica; entra en `docs_concuerdan_con_codigo` = 0.76 (true → desajustes menores).

### H-08 — Docs referencian `secrets/work/` y `secrets/service/` inexistentes (severidad: **Baja**)

- **Evidencia**: `docs/public/secrets.md:7` ("Rutas: `secrets/work/*.yaml`, `secrets/server/*.yaml`, `secrets/service/*.yaml`"), `secrets.md:50` y `hosts.md:64` ("Secretos: `secrets/service/` con clave age propia") frente a `git ls-files secrets` → **sólo** `secrets/server/example.yaml` (los runbooks internos explican que se borraron los dummies: `secrets-and-keys.md`).
- **Impacto**: un operador puede buscar carpetas que no existen o creer que hay secretos desplegados en `enerbyservice` (eval → `sopsSecrets = []` en work y service).
- **Recomendación**: ajustar la redacción a "directorio futuro `secrets/<host>/` (hoy sólo existe `secrets/server/`)".
- **classify**: `docs_concuerdan_con_codigo` = 0.76 (true: consistencia global buena, hallazgos de docs de severidad baja).

### H-09 — Secretos vivos en un archivo llamado `example.yaml` (severidad: **Baja**)

- **Evidencia**: `modules/aspects/server-secrets.nix:10` → `defaultSopsFile = ../../secrets/server/example.yaml`; eval → `defaultSopsFile = "/nix/store/886hrqvg…-source/secrets/server/example.yaml"`, con 4 secretos reales (`sopsSecrets = ["server/forgejo-runner-token","server/grafana-admin","server/grafana-secret-key","server/harmonia-cache-key"]`, `validateSopsFiles = true`); `secrets/server/example.yaml:19-23` contiene cifrado AES256-GCM (valores no volcados aquí) y `docs/public/secrets.md:48` confirma que tres son reales y uno placeholder.
- **Impacto**: riesgo de confusión operativa ("es un ejemplo, borrarlo") que podría romper Grafana/Harmonia, o de que alguien añada secretos a un archivo "de prueba".
- **Recomendación**: renombrar a `secrets/server/server.yaml` (o `grafana.yaml`/`harmonia.yaml` por servicio), actualizar `defaultSopsFile` y las referencias en `secrets.md`/`operations.md`; sin cambiar el contenido cifrado.
- **classify**: `gestion_secrets_vivos` → `renombrar_a_server_yaml` = **0.99** (conf. 0.99).

### H-10 — Sin trabajos de backup declarados (severidad: **Baja**)

- **Evidencia**: `modules/aspects/server-nas.nix:54-57` sólo `environment.systemPackages = [ restic borgbackup ]`; no hay `services.restic.backups` ni timers; `operations.md:103` admite que los backups de Dokploy/Postgres "deben programarse desde Dokploy o con restic" (i.e., no configurados). Datos en `/var/lib/{grafana,prometheus,loki,forgejo}` y `/srv/nas` sin copia declarada; `forgejo.dump.enable = true` (`server-ci.nix:9`) genera dumps locales pero no se copian fuera.
- **Impacto**: pérdida de datos (métricas 15d, repos/Issues de Forgejo, NAS, estado Dokploy) por fallo de disco; sin verificación de restauración.
- **Recomendación**: declarar `services.restic.backups` con destino cifrado y timer, incluir `/var/lib/forgejo`, `/var/lib/grafana`, dumps de Forgejo y `/srv/nas`; probar restauración.

### H-11 — SSH público con `fail2ban` por defecto (severidad: **Baja**)

- **Evidencia**: `hardening-edge.nix:9` abre 22 a internet; eval → `{"ssh":{"pass":false,"root":"no","users":["enerby"],"openFw":false},"maxAuth":3}`; `services.fail2ban` se habilita sin overrides (`hardening-common.nix:3`) → valores por defecto de NixOS (bantime corto, `maxretry` 5).
- **Impacto**: con auth sólo por llave el riesgo es bajo, pero el baneo por defecto es corto y no hay `MaxStartups`/rate-limit en sshd; un escaneo continuo genera ruido en `auditd`/logs.
- **Recomendación**: `services.fail2ban.jails.sshd = { bantime = "1h"; maxretry = 3; }`, `services.openssh.settings.MaxStartups = "10:30:60"`, y valorar cerrar 22 en WAN si todo el acceso ya es por Tailscale.

### H-12 — Notas de configuración base (severidad: **Informativa**)

- `modules/aspects/base.nix:9-12` → `trusted-users = [ "root" "@wheel" ]`: cualquier usuario `wheel` (sólo `enerby`) puede añadir sustitutores/elevar a nivel de daemon Nix. Aceptable con usuario único + `require-sigs` por defecto, pero conviene anotarlo.
- `base.nix:16` → `nixpkgs.config.allowUnfree = true` global (necesario para `claude-code`).
- `modules/aspects/hardening-edge.nix:13` → `allowedUDPPorts = [443]` para HTTP/3: correcto y documentado.
- Lecciones positivas verificadas: secretos nunca en claro (`$__file{}` en Grafana `server-monitoring.nix:53-54`, `token_url` vía `$CREDENTIALS_DIRECTORY` en el config generado del runner), `LoadCredential` de `harmonia`/`forgejo-runner` permite archivos `root:root 0400` sin romper `DynamicUser`, `openssh.openFirewall=false` en los 3 hosts, `tailscale.openFirewall=false`, `map to guest = Never`, `DISABLE_REGISTRATION`/`DISABLE_SSH` en Forgejo, `gitleaks` en CI (`scripts/ci/check.sh:20-25`), `persist-credentials: false` y actions pineadas por SHA en workflows.

---

## Matriz de puertos y servidores (efectiva por `nix eval`)

### `enerbywork` — firewall global: TCP `[]`, UDP `[5353]`, `trustedInterfaces = [tailscale0, lo]`

| Servicio | Puerto | Bind declarado | Regla firewall | Nota |
|---|---|---|---|---|
| `sshd` | 22/tcp | 0.0.0.0 | `openFirewall=false` y sin regla global ⇒ **sólo `tailscale0`** | `openssh.nix:6`, `AllowUsers=[enerby]`, `PasswordAuthentication=false` |
| avahi/mDNS | 5353/udp | 0.0.0.0 | `allowedUDPPorts=[5353]` (global) | vía COSMIC ⇒ H-07 |
| CUPS | 631/tcp | `localhost:631` (eval) | sin regla | sólo local |
| Tailscale | 41641/udp | — | `openFirewall=false` | túnel propio |
| PipeWire/COSMIC/apps | — | — | — | sin puertos declarados |

### `enerbyserver` — firewall global: TCP `[]`, UDP `[]`, `trustedInterfaces=[tailscale0, lo]`, todo lo demás en `interfaces.lan0` (H-06)

| Servicio | Puerto | Bind declarado | Regla | Nota |
|---|---|---|---|---|
| `sshd` | 22/tcp | 0.0.0.0 | `lan0` (`hosts/enerbyserver.nix:34`) | sin fail2ban/MaxAuthTries (H-01) |
| Forgejo | 3000/tcp | `HTTP_ADDR=0.0.0.0`, `PROTOCOL=http` (eval, default del módulo) | `lan0` (`server-ci.nix:63`) | HTTP en claro, registro deshabilitado, `DISABLE_SSH=true` |
| Grafana | 3001/tcp | `0.0.0.0` (`http_addr`) | `lan0` (`server-monitoring.nix:33`) | HTTP sin TLS; auth vía sops `$__file{}` |
| Prometheus | 9090/tcp | `0.0.0.0` | `lan0` (`server-monitoring.nix:34`) | **sin auth** (H-03) |
| Loki HTTP | 3100/tcp | `0.0.0.0` | **sin regla** | `auth_enabled=false`; sólo loopback efectivo |
| Loki gRPC | 9096/tcp | 127.0.0.1 | — | interno |
| node_exporter | 9100/tcp | 127.0.0.1 | — | `openFirewall=false` |
| Alloy UI | 12345/tcp | 127.0.0.1 | — | `extraFlags` (`server-monitoring.nix:128`) |
| Harmonia | 5000/tcp | `0.0.0.0:5000` | `lan0` (`server-cache.nix:19`) | cache de lectura firmada; GC semanal >30d, `ensureFree=10G` |
| Samba `smbd` | 139, 445/tcp | todas las interfaces | `lan0` | `openFirewall=false` + reglas manuales; `valid users` |
| Samba `nmbd` | 137, 138/udp | todas | `lan0` | NetBIOS |
| NFS/RPC | 111, 2049, 20048, 32765, 32769 (tcp+udp) | todas | `lan0` | export `/16` (H-04) |
| Docker | publicaciones de Forgejo/dumps | — | **bypass** del INPUT de NixOS | `virtualisation.docker.enable=true` |
| Tailscale | 41641/udp | — | `openFirewall=false` + `tailscale0` trusted | tailnet ve **todos** los puertos anteriores |

### `enerbyservice` — firewall global: TCP `[22, 80, 443]`, UDP `[443]`, `trustedInterfaces=[tailscale0, tailscale0, lo]` (duplicado), `checkReversePath=loose`

| Servicio | Puerto | Origen | Regla | Nota |
|---|---|---|---|---|
| `sshd` | 22/tcp | NixOS firewall global | `hardening-edge.nix:9` | fail2ban + llave + `MaxAuthTries=3` |
| Traefik (contenedor Dokploy) | 80, 443/tcp + 443/udp | publicación Docker | coincide con 80/443 del firewall | HTTP/3 en 443/udp |
| Panel Dokploy | 3000/tcp `mode=host` | Docker | **guard raw** `PREROUTING DROP` salvo `tailscale0`/`lo` (`edge-dokploy.nix:76-81`) | H-05 |
| Publicaciones Docker futuras | cualquier puerto | Docker | **sin regla** ⇒ expuestas a internet | H-05 |
| Tailscale | 41641/udp | — | `tailscale0` trusted (×2) | |
| SSH-welcome | — | — | — | `mk-ssh-welcome.nix` muestra user/host/uptime/origen (sin datos sensibles) |

---

## Verificación de opciones y paquetes NixOS 26.11 (`nix eval`)

| Afirmación / opción | Resultado del eval | Veredicto |
|---|---|---|
| `services.grafana.provision.datasources.settings` existe | `{"apiVersion":1,"datasources":[…]}` (con `prune:false`, `deleteDatasources:[]`) | ✅ |
| Grafana 13 + plugins separados (`declarativePlugins`) | `grafanaVersion=13.3.4`; `grafanaPlugins = ["prometheus-13.2.5","loki-13.2.5"]` | ✅ coherente con `server-monitoring.nix:39-43` |
| `services.alloy` + `/etc/alloy/config.alloy` | `alloyConfigPath = "/etc/alloy"`; el módulo documenta proveer el fichero con `environment.etc."alloy/config.alloy"`; `ExecStart = alloy run /etc/alloy` | ✅ |
| `services.harmonia.cache.{settings.bind,signKeyPaths}` | `harmoniaBind = "0.0.0.0:5000"`, `harmoniaSignPaths = ["/run/secrets/server/harmonia-cache-key"]`; `LoadCredential = ["sign-key-0:/run/secrets/…"]`, `User=harmonia`, `DynamicUser=true` | ✅ el `0400 root:root` funciona vía `LoadCredential` |
| `services.forgejo-runner.instances.default.secrets…token_url` | config generado: `token_url: file:$CREDENTIALS_DIRECTORY/server__connections__default__token_url`, `uuid: 00000000-…`, `token: null`; `SupplementaryGroups=["docker"]` | ✅ opción válida; riesgo H-02 |
| `sops.{age.keyFile,generateKey,validateSopsFiles,defaultSopsFile}` + 4 `sops.secrets` | `validateSopsFiles=true`, rutas `/run/secrets/server/*`, owner `grafana`/`root`, mode `0400` | ✅ |
| `sops.defaultSopsFile` en work/service | **sin valor definido** (`error: The option 'sops.defaultSopsFile' was accessed but has no value defined`) — sólo al forzar su lectura en el eval; sin secretos declarados no afecta | ⚠️ correcto pero frágil si se añade un secreto sin archivo |
| `services.loki.configuration` (libre-forma) y `limits_config.retention_period` | eval correcto; `http_listen_port=3100`, `auth_enabled=false` | ✅ |
| `services.btrfs.autoScrub.interval = "monthly"` | eval correcto en los 3 hosts | ✅ |
| `boot.resumeDevice` ⇒ `resume=` automático | `{"resume":"/dev/mapper/luks-swap","params":["resume=/dev/mapper/luks-swap"]}` | ✅ coherente con `storage-hibernation.md` |
| `services.printing` + CUPS | `cupsListen = ["localhost:631"]` | ✅ sin exposición |
| `security.auditd.enable`, `security.apparmor`, `services.fail2ban` | existen (eval OK en work/service) | ✅ |
| `networking.firewall.interfaces.lan0.*`, `trustedInterfaces`, `checkReversePath` | `{"lan0":{…},"checkReversePath":"loose"}` | ✅ opciones válidas (ver H-05/H-06) |
| `services.tailscale.openFirewall=false` + `trustedInterfaces` | `tailscaleOpenFw=false` en work/service | ✅ |
| `programs.firefox.policies`, `home-manager` HM `stateVersion="26.11"` | eval de work OK | ✅ |

---

## Recomendaciones (priorizadas)

**P1 — inmediato (cambios de una línea, alto impacto)**
1. **H-01**: añadir `hardening-common` a `modules/hosts/enerbyserver.nix` (H-01) → `nix eval --raw .#nixosConfigurations.enerbyserver.config.system.build.toplevel.drvPath`.
2. **H-06**: definir el nombre real de la NIC una sola vez y usarlo en `hosts/enerbyserver.nix` y en los 4 aspectos (`server-monitoring/nas/cache/ci`), o añadir un `warnings`/aserción si `lan0` no existe.
3. **H-05**: reglas `DOCKER-USER`/nftables para todo lo que publique Docker en `enerbyservice` y desduplicar `trustedInterfaces` en `hardening-edge.nix:14`.

**P2 — corto plazo**
4. **H-03**: Prometheus a `127.0.0.1` o con `basic_auth`; Loki a `127.0.0.1`; Grafana por Tailscale con HTTPS.
5. **H-04**: subred NFS concreta (o `/32` por host) y `smb encrypt = required`.
6. **H-02**: retirar `runtimes.host` y/o sacar el runner del grupo `docker` (contenedor/rootless).

**P3 — higiene**
7. **H-09**: renombrar `secrets/server/example.yaml` → `secrets/server/server.yaml` (+ `defaultSopsFile` y docs).
8. **H-07/H-08**: corregir "sin puertos abiertos" (5353) y las rutas `secrets/work|service` en `hosts.md`/`secrets.md`.
9. **H-11**: `fail2ban` con `bantime`/`maxretry` explícitos y `MaxStartups` en sshd.
10. **H-10**: declarar `services.restic.backups` para `/var/lib/forgejo`, `/var/lib/grafana`, dumps y `/srv/nas`, con prueba de restauración.

**Verificación tras cada cambio (comandos, sin ejecutar en esta auditoría)**
```bash
nix fmt -- --ci
nix flake check --no-build
nix eval --raw .#nixosConfigurations.enerbyserver.config.system.build.toplevel.drvPath
nix eval --json .#nixosConfigurations.enerbyservice.config --apply 'c: { tcp = c.networking.firewall.allowedTCPPorts; trusted = c.networking.firewall.trustedInterfaces; }'
# en el host: nft list ruleset | grep -E 'lan0|DOCKER-USER|dport 3000'
```

---

## Conclusión

La arquitectura Dendritic del repo está bien resuelta y la documentación (pública e interna) es una de las más completas y **consistentes** que se pueden esperar: de las 8 preguntas de `classify`, 6 se resolvieron con probabilidad ≥ 0.73 y la única divergencia de fondo es la ausencia de `hardening-common` en `enerbyserver`, que el propio clasificador sitúa como **prioridad de remediación** (`hardening_server_mas_lan0`, 0.65). Los secretos están bien tratados (cifrados, claves por host, `LoadCredential`/`$__file{}`, sin claves privadas en el repo, `gitleaks` en CI) y las opciones NixOS 26.11 usadas existen y evalúan correctamente —incluida la separación de los plugins de Grafana 13 y la provisión de datasources.

Los riesgos residuales se concentran en **superficie expuesta sin autenticación** (Prometheus/Grafana en LAN+tailnet), **NAS con alcance `/16`**, **CI con privilegios de root vía grupo `docker`** y la **dependencia de un guard de iptables no autoreparable** en el único host público. Ninguno exige reescrituras: todos se corrigen con cambios puntuales y evaluable. La auditoría se limitó a lectura y evaluación; no se ejecutaron builds, switches ni pruebas en vivo (documentado en Metodología).

---

## Fuentes

**NixOS / Nix (verificadas 200)**
- Opciones NixOS: https://search.nixos.org/options · https://mynixos.com/options/nixos/networking/firewall · https://mynixos.com/options/nixos/services/openssh · https://mynixos.com/options/nixos/services/grafana · https://mynixos.com/options/nixos/services/harmonia · https://mynixos.com/options/nixos/services/forgejo · https://mynixos.com/options/nixos/services/nfs/server · https://mynixos.com/options/nixos/services/samba · https://mynixos.com/options/nixos/services/fail2ban · https://mynixos.com/options/nixos/security/apparmor · https://mynixos.com/options/nixos/sops/defaultSopsFile
- Wiki/manual: https://wiki.nixos.org/wiki/Firewall · https://nixos.org/manual/nixos/stable/
- sops-nix: https://github.com/Mic92/sops-nix

**Secretos / red / almacenamiento**
- Prometheus: https://prometheus.io/docs/prometheus/latest/configuration/configuration/ · https://prometheus.io/docs/guides/basic-auth/
- Grafana: https://grafana.com/docs/grafana/latest/administration/provisioning/#data-sources · https://grafana.com/docs/grafana/latest/setup-grafana/configure-grafana/
- Loki: https://grafana.com/docs/loki/latest/configuration/ · Alloy: https://grafana.com/docs/alloy/latest/
- Samba (`smb.conf`): https://linux.die.net/man/5/smb.conf · NFS (`exports`): https://man7.org/linux/man-pages/man5/exports.5.html
- Harmonia: https://github.com/nix-community/harmonia
- Forgejo: https://forgejo.org/docs/ · Dokploy: https://docs.dokploy.com/ · Traefik: https://doc.traefik.io/traefik/
- Docker (iptables/publicaciones): https://docs.docker.com/engine/network/ · https://docs.docker.com/engine/understanding-docker/
- Tailscale (firewalls/SSH): https://tailscale.com/kb/1151/firewalls · https://tailscale.com/kb/1218/tailscale-ssh

**Comandos usados (reproducibles)**
```bash
git ls-files; git submodule status
nix flake metadata --no-write-lock-file
nix eval --raw .#nixosConfigurations.<host>.pkgs.path
nix eval --json .#nixosConfigurations.<host>.config --apply '<expr>'
nix eval --raw .#nixosConfigurations.enerbyserver.config.services.forgejo-runner.instances.default.configFile
classify audits/classify/mimo-1-server-input.json audits/classify/mimo-1-server-output.json   # 8 preguntas, OK
```
