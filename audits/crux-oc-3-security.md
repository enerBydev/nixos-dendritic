# Auditoría de seguridad, privacidad y exposición de repo público — crux-oc-3-security

| Metadato | Valor |
|---|---|
| Informe | `audits/crux-oc-3-security.md` |
| Slug / auditoría | `crux-oc-3-security` (subagente general de seguridad) |
| Modelo | `opencode/crux-alpha-free` |
| Fecha | 2026-12-30 (UTC) |
| Worktree | `/home/enerby/audit-worktrees/crux-oc-3-security` |
| Rama | `docs/audit-crux-oc-3-security` |
| Commit base | `f7b79aca2b0f0b433121d8dc69131948325ef800` (`dev` = `main` = `qa/staging` en el momento de la auditoría) |
| Repo | `enerBydev/nixos-dendritic` (público) + submódulos `docs/public` (público) y `docs/internal` (privado) |
| Alcance | Repo principal completo (102 entradas `git ls-files`, incluidos 2 gitlinks), submódulos (10 + 26 archivos), historial git, estado de GitHub, configuración local de claves (solo metadatos) |
| Modo | Solo lectura sobre código/configuración; no se modificaron Nix/scripts/docs/submódulos; sin builds, sin `nix flake update`, sin escrituras en GitHub |

> Nota de alcance: el informe evalúa la **configuración declarativa y el estado del repositorio/GitHub**. El único host real es `enerbydev` (VM QEMU); `enerbypc`, `enerbywork`, `enerbyserver` y `enerbyservice` son perfiles declarativos con plantillas de hardware genéricas, aún no desplegados. Los valores efectivos de firewall/servicios se obtuvieron con `nix eval` (no con un `nixos-rebuild`).

---

## 1. Resumen ejecutivo

El repositorio tiene una **base de seguridad notablemente buena para un proyecto unipersonal**: no contiene secretos en claro ni claves privadas en todo el historial (gitleaks 8.30.1 limpio en repo, árbol y submódulos), los secretos reales están cifrados con SOPS/age, las acciones de GitHub están pineadas por SHA, el `flake.lock` fija todos los inputs con `narHash`, el endurecimiento del edge público (`enerbyservice`) es correcto (SSH solo llave, root no, fail2ban + AppArmor + auditd + sysctl, firewall 22/80/443, guard raw para el panel Dokploy), y la documentación de seguridad es seria.

Sin embargo, la auditoría confirma una brecha importante entre los **controles documentados** y los **controles realmente operativos**, y varios riesgos de concentración de credenciales:

1. **La protección de ramas y el CI de GitHub no existen en la práctica.** `main`, `dev` y `qa/staging` devuelven `404 Branch not protected` y **no hay ninguna ejecución de Actions** (`actions/runs.total_count = 0`, sin check-runs en el commit), pese a que `README.md:89` y `docs/public/ci-cd.md:12` afirman que las ramas están protegidas y que los checks son obligatorios. El script `scripts/github/configure-branch-protection.sh` existe pero no se aplicó (o se revirtió).
2. **La clave pública SSH por defecto es la clave REAL del mantenedor** (`modules/options.nix:19`), y coincide con `~/.ssh/id_ed25519` cuya **clave privada no tiene passphrase**; esa única clave autoriza `enerby` en los cinco hosts, incluido el VPS público.
3. **Concentración de claves de descifrado:** las tres claves privadas age (`work`, `server`, `service`) y la clave privada de firma de la caché Harmonia viven en `/home/enerby/nixos-secrets/` del host de uso diario `enerbydev` (Docker, grupo `docker`, herramientas de IA, navegador), no en un resguardo offline. Comprometer `enerbydev` expone el material que descifra todos los secretos del repo.
4. **El perfil con más servicios de red, `enerbyserver`, no importa `hardening-common`:** carece de fail2ban, AppArmor, auditd y del bloque sysctl, mientras ejecuta Prometheus, Grafana, Loki, Forgejo + runner, Samba, NFS, Harmonia y Docker. `enerbypc` y `enerbydev` tampoco lo importan.
5. **Docker puede saltarse el firewall de NixOS** en `enerbyserver` y `enerbyservice`; en el edge solo se protege el puerto 3000 con una regla raw insertada una vez en el arranque. Cualquier puerto publicado por una app Dokploy puede quedar expuesto en el VPS.

Además, un **UUID LUKS real** de la VM de desarrollo aparece en el `README.md` y en la documentación **pública** (`docs/public`), contradiciendo la regla 8 de `AGENTS.md` y la propia `SECURITY.md`.

### Recuento de hallazgos

| Severidad | Cantidad | IDs |
|---|---:|---|
| Crítico | 0 | — (no hay secretos en claro ni acceso público directo comprometido) |
| Alto | 5 | SEC-01, SEC-02, SEC-03, SEC-04, SEC-05 |
| Medio | 3 | SEC-06, SEC-07, SEC-08 |
| Baja / Media-baja | 4 | SEC-09, SEC-10, SEC-11, SEC-12 |
| Baja / Informativa | 3 | SEC-13, SEC-14, SEC-15 |

La clasificación asistida por `classify` (12 preguntas, 3 llamadas) respalda estas prioridades; el detalle y las probabilidades están en la sección 8 y en `audits/classify/`.

---

## 2. Metodología y fuentes

### 2.1 Trabajo de campo (solo lectura)

- **Inventario:** `git ls-files` del repo principal y de cada submódulo; `git log`, `git show`, búsqueda con `git grep`/`rg` sobre árbol e historial.
- **Secretos:** ejecución de **gitleaks 8.30.1** (binario ya presente en el store de Nix, sin instalar nada) en modo `git` (historial) y `dir` (árbol) del repo principal, y `gitleaks git` dentro de cada submódulo. Búsqueda manual adicional de `AGE-SECRET-KEY`, claves PEM/OpenSSH, `ghp_`, `github_pat_`, `AKIA`, `xox`, UUIDs, IPs y correos.
- **Configuración efectiva:** `nix eval --json .#nixosConfigurations.<host>.config` con un selector de opciones de firewall/SSH/hardening/Docker para los 5 hosts (sin construir). El selector completo quedó en `/tmp` (fuera del repo); la salida capturada se conserva en `audits/evidence/host-security-matrix.json`.
- **Estado GitHub:** `gh api` de lectura (repo, ramas, protección, Actions, secretos, alertas, submódulos, colaboradores). No se escribió nada en GitHub.
- **Claves locales:** solo metadatos (`stat`, `ssh-keygen -lf`, prueba de passphrase con clave vacía, `ls` de directorios); **nunca se leyó ni imprimió material privado**, ni los archivos `/tmp/opencode/gh-token` ni `tokenrouter.key`.
- **Classify:** 3 archivos de entrada con 4 preguntas cada uno (12 en total), ejecutados con el `classify` nativo; entradas y salidas en `audits/classify/crux-oc-3-security-{A,B,C}-{input,output}.json`.

### 2.2 Fuentes consultadas (reales)

- Código fuente de nixpkgs 26.11 fijado en `flake.lock` (`c0e0185d28c3e3e945c9a937dc59cc1f7ea5c684`): `nixos/modules/services/networking/firewall.nix` (`trustedInterfaces` líneas 164-173; `checkReversePath` por defecto `"loose"` líneas 201-224). Equivalente upstream: `https://github.com/NixOS/nixpkgs/blob/c0e0185d28c3e3e945c9a937dc59cc1f7ea5c684/nixos/modules/services/networking/firewall.nix`.
- NixOS Wiki — Tailscale (verificado): `https://wiki.nixos.org/wiki/Tailscale` (documenta `checkReversePath = "loose"` como solución conocida a problemas de rp_filter con Tailscale).
- NixOS Wiki — Fail2ban (verificado): `https://wiki.nixos.org/wiki/Fail2ban` (“NixOS comes with a pre-configured SSH jail” con `services.fail2ban.enable = true`).
- NixOS Wiki — Docker (verificado): `https://wiki.nixos.org/wiki/Docker` (“docker group membership is effectively equivalent to being root”).
- GitHub Docs — Protected branches (verificado): `https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-protected-branches/about-protected-branches`.
- Referencia canónica (no fetch en esta sesión, usada para recomendar): sops-nix `https://github.com/Mic92/sops-nix`; age `https://github.com/FiloSottile/age`; Dependabot security updates `https://docs.github.com/en/code-security/dependabot/dependabot-security-updates/about-dependabot-security-updates`; push protection `https://docs.github.com/en/code-security/secret-scanning/protecting-pushes-with-secret-scanning`.

### 2.3 Limitaciones

- No se descifró `secrets/server/example.yaml` (no se usó la clave age; el contenido cifrado se trata como dato).
- No se ejecutó `nix flake check`, `nix fmt` ni builds: la auditoría solo añade archivos bajo `audits/` (Markdown/JSON), sin cambios Nix; la evaluación por host sí se ejecutó.
- El estado de GitHub es una foto del momento (2026-12-30 ~21:5x UTC); otros subagentes estaban publicando ramas de auditoría en paralelo.
- La causa de que Actions tenga 0 ejecuciones no es determinable con API de lectura (posible habilitación de Actions posterior al push o eliminación de runs); se reporta el hecho observable.

---

## 3. Cobertura de archivos revisados

### 3.1 Matriz por componente

| Área / archivos | Revisión | Hallazgos relacionados |
|---|---|---|
| Raíz (`flake.nix`, `flake.lock`, `.gitmodules`, `.gitignore`, `.sops.yaml`, `SECURITY.md`, `README.md`, `CHANGELOG.md`, `CONTRIBUTING.md`, `LICENSE`, configs release/yamllint/editorconfig) | Profunda | SEC-08, SEC-09, SEC-10, SEC-12, SEC-14 |
| `.github/workflows/*.yml` (5) + `dependabot.yml` + `CODEOWNERS` + plantillas ISSUE/PR | Profunda | SEC-01, SEC-08, SEC-14 |
| `scripts/ci/*`, `scripts/github/*`, `scripts/use-local-hardware.sh` | Profunda | SEC-01, SEC-14 |
| `modules/options.nix`, `systems.nix`, `hosts.nix` | Profunda | SEC-02 |
| `modules/hosts/*.nix` (5 hosts) | Profunda | SEC-04, SEC-06, SEC-07, SEC-13 |
| `modules/_hardware/*.nix` (5 plantillas) | Profunda | Sin UUIDs reales (correcto); SEC-09 (el UUID está en docs, no aquí) |
| `modules/aspects/openssh.nix`, `hardening-*.nix`, `tailscale.nix`, `network-manager.nix`, `base.nix`, `user-enerby.nix`, `secrets-sops.nix` | Profunda | SEC-02, SEC-04, SEC-13, SEC-15 |
| `modules/aspects/server-*.nix` (monitoring/nas/cache/ci/secrets) | Profunda | SEC-04, SEC-05, SEC-06, SEC-07, SEC-12 |
| `modules/aspects/edge-dokploy.nix` | Profunda | SEC-05, SEC-10, SEC-13 |
| `modules/aspects/dev-*.nix`, `firefox.nix`, `work-browser.nix`, `thunderbird.nix`, `gaming-*.nix`, `multimedia-obs.nix`, `printing.nix`, `audio-pipewire.nix`, `desktop-cosmic.nix`, `power-hibernation.nix`, `filesystem-btrfs.nix` | Barrido de seguridad + lectura de aspectos de red/servicios | SEC-10, SEC-13 |
| `modules/aspects/home/*.nix` (12) y `modules/_lib/mk-ssh-welcome.nix` | Lectura completa | SEC-11 (identidad git), sin secretos |
| `modules/dev/{devshell,formatter}.nix` | Lectura completa | gitleaks en devShell (correcto) |
| `secrets/server/example.yaml` | Inspección de estructura SOPS (sin descifrar) | SEC-12 |
| `docs/public` (submódulo, 10 archivos) | Lectura completa | SEC-09, SEC-10, SEC-11, SEC-14 |
| `docs/internal` (submódulo privado, 26 archivos) | Lectura de runbooks, hardware, auditorías e inventario; logs escaneados | SEC-03, SEC-09 (UUID root adicional, solo privado) |
| Historial git (10 commits de la rama base; más ramas de auditoría ajenas) | `log -p`, pickaxe, gitleaks | Sin secretos; SEC-09 (UUID introducido en `025f422`/`e886f9c`) |
| Estado GitHub (API) | Lectura | SEC-01, SEC-08, SEC-14 |
| Claves/credenciales locales | Metadatos y huellas | SEC-02, SEC-03 |

### 3.2 Inventario exacto de archivos versionados

El siguiente bloque es la salida literal de `git ls-files` en el commit auditado (102 entradas; las dos entradas `docs/internal` y `docs/public` son gitlinks a submódulos):

**Repositorio principal (`git ls-files`, 102 entradas; `docs/internal` y `docs/public` son gitlinks):**

```text
.editorconfig
.github/CODEOWNERS
.github/ISSUE_TEMPLATE/bug_report.yml
.github/ISSUE_TEMPLATE/config.yml
.github/ISSUE_TEMPLATE/feature_request.yml
.github/ISSUE_TEMPLATE/host_change.yml
.github/PULL_REQUEST_TEMPLATE.md
.github/dependabot.yml
.github/workflows/ci.yml
.github/workflows/host-build.yml
.github/workflows/pr-policy.yml
.github/workflows/release-please.yml
.github/workflows/sync-main-to-dev.yml
.gitignore
.gitmodules
.opencode/skill/nix-super-skill/USAGE.md
.opencode/skill/nix-super-skill/skill.yaml
.opencode/skills/nix-super-skill/LICENSE.nix-super-skill
.opencode/skills/nix-super-skill/SKILL.md
.release-please-manifest.json
.sops.yaml
.yamllint.yml
AGENTS.md
CHANGELOG.md
CONTRIBUTING.md
LICENSE
README.md
SECURITY.md
docs/internal
docs/public
flake.lock
flake.nix
modules/_hardware/enerbydev.nix
modules/_hardware/enerbypc.nix
modules/_hardware/enerbyserver.nix
modules/_hardware/enerbyservice.nix
modules/_hardware/enerbywork.nix
modules/_lib/mk-ssh-welcome.nix
modules/aspects/audio-pipewire.nix
modules/aspects/base.nix
modules/aspects/desktop-cosmic.nix
modules/aspects/dev-architecture.nix
modules/aspects/dev-c.nix
modules/aspects/dev-databases.nix
modules/aspects/dev-dotnet.nix
modules/aspects/dev-infra-packages.nix
modules/aspects/dev-infra.nix
modules/aspects/dev-java.nix
modules/aspects/dev-node.nix
modules/aspects/dev-python.nix
modules/aspects/dev-rust.nix
modules/aspects/edge-dokploy.nix
modules/aspects/filesystem-btrfs.nix
modules/aspects/firefox.nix
modules/aspects/gaming-geforcenow.nix
modules/aspects/gaming-steam.nix
modules/aspects/hardening-common.nix
modules/aspects/hardening-edge.nix
modules/aspects/hardening-workstation.nix
modules/aspects/home/ai-agents.nix
modules/aspects/home/cli-core.nix
modules/aspects/home/dev-cli.nix
modules/aspects/home/dev-design-apps.nix
modules/aspects/home/gaming-apps.nix
modules/aspects/home/gaming-mangohud.nix
modules/aspects/home/gui-apps.nix
modules/aspects/home/multimedia-apps.nix
modules/aspects/home/user-base.nix
modules/aspects/home/work-apps.nix
modules/aspects/home/zsh.nix
modules/aspects/multimedia-obs.nix
modules/aspects/network-manager.nix
modules/aspects/openssh.nix
modules/aspects/power-hibernation.nix
modules/aspects/printing.nix
modules/aspects/secrets-sops.nix
modules/aspects/server-cache.nix
modules/aspects/server-ci.nix
modules/aspects/server-monitoring.nix
modules/aspects/server-nas.nix
modules/aspects/server-secrets.nix
modules/aspects/tailscale.nix
modules/aspects/thunderbird.nix
modules/aspects/user-enerby.nix
modules/aspects/work-browser.nix
modules/dev/devshell.nix
modules/dev/formatter.nix
modules/hosts.nix
modules/hosts/enerbydev.nix
modules/hosts/enerbypc.nix
modules/hosts/enerbyserver.nix
modules/hosts/enerbyservice.nix
modules/hosts/enerbywork.nix
modules/options.nix
modules/systems.nix
release-please-config.json
scripts/ci/check-branch-policy.sh
scripts/ci/check-conventional-title.sh
scripts/ci/check.sh
scripts/github/configure-branch-protection.sh
scripts/use-local-hardware.sh
secrets/server/example.yaml
```

**Submódulo público `docs/public` (10 archivos):**

```text
.github/CODEOWNERS
README.md
architecture.md
ci-cd.md
hosts.md
operations.md
secrets.md
storage-hibernation.md
tools.md
validation.md
```

**Submódulo privado `docs/internal` (26 archivos):**

```text
.github/CODEOWNERS
README.md
decisions/classify/callA-input.json
decisions/classify/callA-output.json
decisions/classify/callB-input.json
decisions/classify/callB-output.json
decisions/classify/callC-input.json
decisions/classify/callC-output.json
infrastructure/hardware/enerbydev-full.nix
research/00-plan.md
research/01-enerbypc.md
research/audit-cicd.md
research/audit-dendritic.md
research/audit-requisitos.md
runbooks/pending-and-risks.md
runbooks/secrets-and-keys.md
validation/README.md
validation/build-enerbyserver.log
validation/build-enerbyservice.log
validation/build-enerbywork.log
validation/ci-policy-tests.txt
validation/dry-run-enerbydev.log
validation/fresh-clone-features.txt
validation/fresh-clone.txt
validation/local-check.log
workflows/subagents.md
```

Los submódulos aportan, además, **10 archivos** en `docs/public` y **26** en `docs/internal` (listas completas en la evidencia y verificables con `git -C docs/public ls-files` y `git -C docs/internal ls-files`).

---

## 4. Hallazgos detallados

Cada hallazgo incluye evidencia, impacto, recomendación y, cuando aplica, el resultado de `classify`.

### SEC-01 — Protección de ramas y puerta de CI inexistentes en GitHub (ALTO)

**Evidencia.**

- API (lectura), 2026-12-30:
  - `GET repos/enerBydev/nixos-dendritic` → `"private": false, "visibility": "public", "default_branch": "main"`.
  - `GET .../branches/main/protection` y `/dev/protection` y `/qa/staging/protection` → `404 {"message":"Branch not protected"}`.
  - `GET .../actions/runs?per_page=1` → `"total_count": 0`; check-runs de `f7b79ac` vacío; los 5 workflows aparecen `active`.
  - `git ls-remote` confirma `main`, `dev` y `qa/staging` en `f7b79ac…` (las tres ramas en el mismo commit).
- La documentación afirma lo contrario: `README.md:89` “`main` y `dev` protegidas: PR, checks `nix-validate`/`pr-policy`… sin force-push/borrado”; `docs/public/ci-cd.md:12` “**`main`: estable, protegida**”.
- El script que debería aplicarlas: `scripts/github/configure-branch-protection.sh:50-72` (PUT protection con `required_status_checks.contexts=["nix-validate","pr-policy"]`, `enforce_admins=true`, `allow_force_pushes=false`, `allow_deletions=false`). `required_approving_review_count` es `0` (línea 61) y `require_code_owner_reviews=false` (línea 59), por lo que incluso aplicado no exige revisión humana (el propio `ci-cd.md:16` lo justifica por repo unipersonal).
- `CODEOWNERS` (`.github/CODEOWNERS:1-10`) solo tiene efecto con protección + `require_code_owner_reviews`; hoy es decorativo.

**Impacto.** En un repo público, cualquier error, force-push, borrado o empuje directo a `main`/`dev` no tiene red; los checks declarados como obligatorios nunca se han ejecutado en GitHub, por lo que la “puerta” de seguridad (gitleaks, eval de 5 hosts, actionlint, etc.) es solo local/manual. La documentación genera una **falsa sensación de control** (riesgo de gobernanza y de respuesta ante incidentes).

**Recomendación.**

1. Ejecutar `scripts/github/configure-branch-protection.sh` con un token admin y verificar con `gh api .../branches/main/protection`; o migrar a **rulesets** (GitHub recomienda rulesets frente a reglas de protección clásicas).
2. Hacer que CI corra realmente en un PR de prueba y confirmar que los contextos `nix-validate`/`pr-policy` aparecen como check-runs antes de marcarlos como requeridos (si se marcan checks que nunca se han ejecutado con `strict:true`, los PR quedan bloqueados).
3. Corregir el drift documental: mientras no exista protección, el README/ci-cd deben decir “protección pendiente de aplicar”.
4. Considerar `required_approving_review_count=1` cuando haya un segundo revisor; en repo unipersonal, al menos mantener checks + `enforce_admins` + no force-push.

**Classify:** `severidad_gobernanza_ramas_sin_proteccion` → **alta** (0.88; media 0.12), confianza 0.82.

---

### SEC-02 — Clave SSH real como default universal y clave privada sin passphrase (ALTO)

**Evidencia.**

- `modules/options.nix:16-25`:
  ```nix
  sshAuthorizedKeys = lib.mkOption {
    default = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGRwndEdRRcV8IFhMGGFaU/mbRH2QHTdgdZKqdJY9yFO enerby@nixos-dendritic"
    ];
  ```
- Esa clave es la **misma** que la clave pública local:
  - `ssh-keygen -lf` de la clave embebida y de `~/.ssh/id_ed25519.pub` → `SHA256:jft/yGQThTE1AUYmKXmriZe+eme3rKO7zuW89UgS6QI` (coincidencia exacta; `diff` de las dos primeras columnas = idéntico).
  - `~/.ssh/authorized_keys` contiene únicamente esa huella.
  - `ssh-keygen -y -P "" -f ~/.ssh/id_ed25519` **éxito** → la clave privada `~/.ssh/id_ed25519` (600, `enerby:users`) **no tiene passphrase**.
- La clave se aplica a los 5 hosts: `modules/aspects/user-enerby.nix:18` (`openssh.authorizedKeys.keys = sshAuthorizedKeys`); `modules/aspects/openssh.nix:8-14` (`PasswordAuthentication=false`, `KbdInteractiveAuthentication=false`, `PermitRootLogin="no"`, `AllowUsers=["enerby"]`).
- `docs/public/operations.md:15` publica de nuevo la clave y dice “Sustituirla por la clave propia al clonar”.

**Impacto.**

- La clave pública no es secreta por diseño, pero aquí **no es un placeholder**: es la clave operativa real del mantenedor y el repo se presenta como plantilla reutilizable. Un tercero que clone y no la sustituya autoriza al mantenedor en sus hosts (riesgo de plantilla/supply-chain, aunque la doc advierte de sustituirla).
- Para la propia infraestructura: **una sola clave** (y una sola clave privada sin passphrase) abre los cinco hosts, incluido el VPS público `enerbyservice`. Cualquier proceso/código malicioso que lea `~/.ssh/id_ed25519` en `enerbydev` (navegador, agentes de IA, dependencias de desarrollo, malware) obtiene acceso SSH como `enerby`; la escalada a root depende de la contraseña sudo (ver SEC-15).

**Recomendación.**

1. Sustituir el default de `sshAuthorizedKeys` por un placeholder evidente (p. ej. `ssh-ed25519 AAAA... CAMBIAR@ejemplo`) o por una lista vacía que obligue a definir `dendritic.sshAuthorizedKeys` por host.
2. Generar claves **separadas por host/propósito** (o una clave hardware/FIDO2 `sk` para el edge) y proteger la privada con passphrase o agente con timeout; valorar `ssh-add -c`/hardware token.
3. En `enerbyservice`, restringir aún más el acceso (Tailscale + llave dedicada; considerar `AuthenticationMethods` o origen) y rotar la clave actual si alguna vez el dev salió del perímetro.
4. Documentar la rotación y el modelo de confianza de la clave.

**Classify:** `severidad_clave_ssh_default_real` → **alta** (1.00), confianza 1.0.

---

### SEC-03 — Concentración de claves age y de firma en el puesto de desarrollo (ALTO)

**Evidencia.**

- Directorio local (metadatos únicamente):
  ```
  drwx------ enerby users /home/enerby/nixos-secrets
  -rw------- enerby users enerbyserver.age
  -rw------- enerby users enerbyservice.age
  -rw------- enerby users enerbywork.age
  -rw------- enerby users enerbyserver-cache-1.secret
  -rw-r--r-- enerby users enerbyserver-cache-1.pub
  ```
- `docs/internal/runbooks/secrets-and-keys.md:5-8` confirma que esas rutas son las claves privadas de `work`, `server`, `service` y la clave de firma Harmonia; las describe como “resguardo offline”, pero están en el disco vivo de `enerbydev`.
- `enerbydev` es el host de uso diario y de desarrollo: `modules/hosts/enerbydev.nix` importa `dev-infra` (Docker + libvirt; `modules/aspects/dev-infra.nix:7-16` añade `enerby` a los grupos `docker` y `libvirtd`), navegador, herramientas de IA (`modules/aspects/home/ai-agents.nix`: `claude-code`, `opencode`) y todo el toolchain.
- Las claves age cifran los secretos del repo: `.sops.yaml:2-4` (públicas work/server/service) y `secrets/server/example.yaml` (cifrado al recipient server). La clave privada del servidor no está en `/var/lib/sops-nix` en esta máquina (esa ruta no existe aquí, coherente con que dev no usa sops), pero la copia maestra sí está en `nixos-secrets`.

**Impacto.** Comprometer `enerbydev` (phishing, dependencia maliciosa, escape de contenedor, robo del equipo) entrega: (a) la clave SSH sin passphrase (SEC-02), (b) las tres claves age que descifran todos los secretos cifrados del repositorio (Grafana, token Forgejo, clave de firma de caché) y (c) la clave de firma de la caché binaria, con la que un atacante podría firmar paquetes maliciosos si la caché se confía en clientes. Los permisos 700/600 son correctos, pero no reducen el riesgo de ejecución como el propio usuario.

**Recomendación.**

1. Mover el resguardo maestro a un medio **realmente offline** (USB cifrado / gestor de contraseñas / HSM) y mantener en `enerbydev` solo la clave del host que lo necesite (hoy dev no importa sops: no debería tener ninguna age).
2. Generar claves age distintas por host (ya lo son) y **no almacenar las tres juntas** en el puesto de uso diario; distribuir solo `/var/lib/sops-nix/key.txt` (0600 root) en cada host.
3. Rotar la clave de firma Harmonia si el directorio `nixos-secrets` se sincronizó alguna vez con la nube/backups no cifrados, y proteger backups con el mismo nivel.
4. Considerar un usuario administrador separado para tareas de infraestructura en `enerbydev` (separación de uso diario vs. administración).

**Classify:** `riesgo_concentracion_claves_age_en_dev` → **alto** (1.00), confianza 1.0.

---

### SEC-04 — `enerbyserver` (y pc/dev) sin el perfil de hardening común (ALTO)

**Evidencia (valores efectivos de `nix eval`, ver `audits/evidence/host-security-matrix.json`).**

| Host | fail2ban | AppArmor | auditd | sysctl de `hardening-common` |
|---|---:|---:|---:|---:|
| enerbypc | false | false | false | No importado |
| enerbydev | false | false | false | No importado |
| enerbywork | **true** | **true** | **true** | Sí (`hardening-workstation`) |
| enerbyserver | **false** | **false** | **false** | **No importado** |
| enerbyservice | **true** | **true** | **true** | Sí (`hardening-edge`) |

- `modules/aspects/hardening-common.nix:3-38` contiene fail2ban, AppArmor + `apparmor-profiles`, auditd y ~20 sysctl (kptr/dmesg, BPF, ptrace, ASLR, hardlinks/symlinks, syncookies, rp_filter, redirects/source-routing).
- `enerbyserver` (`modules/hosts/enerbyserver.nix:8-20`) importa `base, filesystem-btrfs, power-hibernation, tailscale, openssh, server-monitoring, server-nas, server-cache, server-ci, server-secrets, user-enerby`: **no** importa `hardening-common`, ni `hardening-workstation`.
- `enerbypc.nix:9-24` y `enerbydev.nix:9-31` tampoco.
- En work/service, fail2ban sí crea la jail SSH por defecto (eval de `services.fail2ban.jails`: `sshd` puerto 22, `maxretry=3`, `bantime=10m`, backend systemd), coherente con la wiki oficial.

**Impacto.** El host con mayor superficie de red y contenedores (`enerbyserver`: ver SEC-05/06/07) carece de controles de detección/prevención (auditd/fail2ban), confinamiento MAC (AppArmor) y endurecimiento de kernel. Pc/dev abren SSH 22 a la LAN sin fail2ban. Aunque el servidor aún no está desplegado en hardware real, la configuración se activará tal cual en el homelab.

**Recomendación.**

1. Crear un perfil `hardening-server` que importe `hardening-common` y lo importe `enerbyserver`; evaluar también importarlo en `enerbydev` (al menos fail2ban + sysctl).
2. En `enerbypc`, si SSH no se usa, considerar no abrir 22 (`allowedTCPPorts=[]`) o importar un subconjunto de hardening.
3. Verificar tras el despliegue `aa-status`, `auditctl -s`, `fail2ban-client status sshd` y los sysctl efectivos.

**Classify:** `criticidad_servidor_sin_hardening` → **alta** (1.00), confianza 1.0.

---

### SEC-05 — Docker elude el firewall de NixOS; guard de Dokploy parcial y de arranque (ALTO)

**Evidencia.**

- Docker habilitado en `enerbyservice` (`edge-dokploy.nix:11`), `enerbyserver` (`server-ci.nix:3`) y `enerbydev` (`dev-infra.nix:7`).
- El propio repositorio reconoce el problema: `edge-dokploy.nix:55-58` “Docker publica el panel en 3000 con mode=host y puede saltarse el firewall de NixOS”; `docs/internal/runbooks/pending-and-risks.md:34` “Docker puede saltarse el firewall de NixOS”.
- La única contención es `dokploy-firewall-guard` (`edge-dokploy.nix:59-83`): una regla **raw** insertada con `iptables -t raw -I PREROUTING ... --dport 3000 ! -i tailscale0 ! -i lo -j DROP` (también IPv6), en un servicio oneshot que corre tras `docker.service`/`firewall.service`.
- No existe una regla equivalente para otros puertos que Dokploy o las apps desplieguen (Traefik publica 80/443 de forma intencionada; cualquier `ports:` de una app puede publicar en `0.0.0.0`).
- En `enerbyserver`, el runner de Forgejo (`server-ci.nix:31-60`) tiene `runtimes.docker=true` y `runtimes.host=true`, y los jobs “corren con acceso al daemon Docker” (`docs/public/operations.md:55`).
- La wiki de NixOS advierte que pertenecer al grupo `docker` equivale a root (ver fuentes).

**Impacto.** En el VPS público, un contenedor/app que publique un puerto (o una configuración de Dokploy con un puerto publicado) queda accesible desde internet aunque el firewall de NixOS solo liste 22/80/443, porque Docker gestiona sus propias cadenas/NAT. La regla raw del 3000 mitiga ese panel concreto, pero: (i) se inserta una sola vez en el arranque y no se reconcilia si Docker/Dokploy o una recarga del firewall la eliminan/ordenan distinto; (ii) no cubre otros puertos; (iii) no hay monitorización de que siga activa. En el servidor interno, el runner con Docker + host amplía el riesgo de ejecución de jobs no confiables.

**Recomendación.**

1. En el edge, forzar que los puertos de apps se publiquen solo en `127.0.0.1`/`tailscale0` y exponer exclusivamente Traefik 80/443; crear una cadena `DOCKER-USER` con política de allowlist de puertos/orígenes (o usar `networking.firewall` + integración nftables) y un timer que **reconcilie** la regla raw del 3000.
2. Verificar en vivo con `iptables -t raw -S PREROUTING`, `ss -ltnp` y `docker ps` tras cada cambio de Dokploy (el propio runbook lo pide).
3. En el runner de Forgejo, usar un runner **efímero/aislado** (contenedor sin socket Docker del host, o VM), deshabilitar el runtime `host` para PRs no revisados y no dar acceso al daemon del host a jobs de terceros.
4. Valorar Docker rootless donde no se necesite Swarm; en el edge Dokploy requiere Docker, así que aplicar allowlist de red.

**Classify:** `riesgo_docker_bypass_edge` → **alta** (1.00), confianza 1.0.

---

### SEC-06 — Export NFS amplio (`192.168.0.0/16`, rw, squash a UID 1000) (MEDIA-ALTA)

**Evidencia.** `modules/aspects/server-nas.nix:39-51`:

```nix
exports = { "/srv/nas" = {
  "192.168.0.0/16" = [ "rw" "sync" "no_subtree_check"
    "all_squash" "anonuid=1000" "anongid=100" ];
};};
```

Samba (`server-nas.nix:12-31`): `map to guest = Never`, `valid users = enerby`, `smb encrypt = desired` (no `required`), protocolo mínimo SMB2_10. Los puertos NFS/Samba se abren solo en `interfaces.lan0` (`server-nas.nix:60-77`).

**Impacto.** Cualquier host de la enorme red `192.168.0.0/16` (≈65 534 direcciones; una LAN doméstica suele ser `/24`) que monte el recurso con NFS lo hace **rw** y todas las operaciones se mapean a `anonuid=1000` (el usuario principal `enerby`), sin Kerberos ni autenticación de usuario. En una LAN plana con IoT/invitados o un equipo comprometido, la NAS queda expuesta con los permisos del usuario. **Matiz importante:** hoy `lan0` no existe (SEC-07) y el firewall global del servidor no abre esos puertos, por lo que la exposición real actual es prácticamente nula; el riesgo se materializa al crear/renombrar `lan0`.

**Recomendación.**

1. Acotar la exportación a la subred real (p. ej. `192.168.1.0/24`) o a IPs concretas; considerar `root_squash` (ya hay all_squash) y un `anonuid` de servicio con permisos mínimos, no el UID humano 1000.
2. Preferir Samba con autenticación (o NFS con Kerberos/`sec=krb5`) para datos multiusuario; si NFS es solo para backups, usar solo lectura o un export dedicado.
3. Exigir `smb encrypt = required` si el cliente lo soporta y documentar la contraseña Samba manual (`smbpasswd -a enerby`, pendiente según `pending-and-risks.md:18`).

**Classify:** `severidad_nfs_16_squash` → **alta** (0.97; media 0.03), confianza 0.96. El auditor asigna **Alta potencial / Media en el estado actual** por la dependencia de `lan0`.

---

### SEC-07 — Interfaz `lan0` inexistente y servicios sin autenticación en `0.0.0.0` (MEDIA)

**Evidencia.**

- No existe ninguna definición de `networking.interfaces.lan0`, bridge o enlace en el repositorio; el propio `modules/hosts/enerbyserver.nix:26-35` comenta “la interfaz LAN lógica `lan0` (ajustar al nombre real de la NIC)”.
- El firewall del servidor (`enerbyserver.nix:29-35`) deja `allowedTCPPorts=[]` global y solo abre 22 en `interfaces.lan0`; los módulos de servicio añaden ahí 111,139,445,2049,3000,3001,5000,9090,20048,32765,32769 (TCP) y UDP.
- Servicios escuchando en todas las interfaces:
  - Prometheus `listenAddress="0.0.0.0"` `:9090` sin auth (`server-monitoring.nix:3-22`).
  - Loki `http_listen_address="0.0.0.0"` `:3100` con `auth_enabled=false` (`server-monitoring.nix:78-87`); el 3100 **no** se añadió a `lan0` (solo 3001/9090 en líneas 32-35), aunque sí es alcanzable por `tailscale0` (interfaz trusted).
  - Grafana `http_addr="0.0.0.0"` `:3001` (con admin por `$__file`, `server-monitoring.nix:44-56`).
  - Harmonia `bind="0.0.0.0:5000"` (`server-cache.nix:7`); Forgejo `:3000` (registro deshabilitado, `server-ci.nix:20`).
- `tailscale.nix:7` define `networking.firewall.trustedInterfaces=["tailscale0"]`; nixpkgs documenta que el tráfico de interfaces trusted se acepta **incondicionalmente**. Por tanto, la única frontera real para esos puertos es la ACL de Tailscale (configurada fuera del repo, en la consola del proveedor).

**Impacto.** Doble: (a) **funcional/seguridad:** hasta que exista `lan0`, el acceso LAN documentado no funciona y el SSH por LAN falla (solo Tailscale); el sistema queda *fail-closed* por accidente. (b) **Riesgo futuro:** al crear `lan0` con la NIC real se abrirá de golpe un conjunto amplio de servicios, varios sin autenticación (Prometheus, Loki), a la LAN. Además, cualquier nodo Tailscale (o una identidad Tailscale comprometida) alcanza todos los puertos porque `tailscale0` es trusted; Loki sin auth permite leer/escribir logs (que pueden contener datos sensibles) y Prometheus expone métricas de infraestructura.

**Recomendación.**

1. Declarar explícitamente la interfaz/bridge LAN (o sustituir `lan0` por el nombre real) y validar las reglas resultantes; no dejar una interfaz “fantasma” en producción.
2. No confiar solo en el firewall: poner Prometheus/Loki en `127.0.0.1` y exponerlos mediante un proxy con auth (o Tailscale Serve), o habilitar auth en Loki; reducir `0.0.0.0` a la IP de Tailscale/LAN cuando el módulo lo permita.
3. Revisar las ACL de Tailscale con principio de mínimo privilegio (qué nodos pueden llegar a `enerbyserver:9090/3100/...`) y documentarlas en `docs/internal`; valorar `tailscale up --ssh=false` (ya indicado en `operations.md:20`).
4. Añadir el puerto 3100 a la lista LAN si realmente debe exponerse, o corregir la documentación.

**Classify:** `riesgo_interfaz_lan0_inexistente` → **medio_fragil_failclosed** (1.00), confianza 1.0.

---

### SEC-08 — Configuración SDLC de GitHub incompleta: Dependabot/alertas/Actions (MEDIA)

**Evidencia (API).**

- `security_and_analysis`: `secret_scanning=enabled`, `secret_scanning_push_protection=enabled` (positivo), `dependabot_security_updates=disabled`, `secret_scanning_non_provider_patterns=disabled`, `secret_scanning_validity_checks=disabled`.
- `GET /vulnerability-alerts` → `404` (Dependabot alerts no habilitadas o sin acceso); code-scanning/alerts → `404 no analysis found` (sin CodeQL).
- Actions: `allowed_actions="all"`, `sha_pinning_required=false`, `default_workflow_permissions="read"`, `can_approve_pull_request_reviews=false`.
- `dependabot.yml` solo actualiza `github-actions` semanalmente a `dev`; no hay ecosistema Nix (Dependabot no soporta flakes nativamente).
- No existen Actions secrets (`actions/secrets` → `[]`); `release-please.yml:29` y `sync-main-to-dev.yml:28` usan `secrets.RELEASE_PLEASE_TOKEN || secrets.GITHUB_TOKEN`. Con `GITHUB_TOKEN`, los PR de release y los eventos `release` no disparan otros workflows (el propio `ci-cd.md:51` lo advierte).

**Impacto.** Las acciones ya están pineadas por SHA (bueno), pero no hay alertas automáticas de vulnerabilidades en dependencias ni análisis de código; `allowed_actions=all` permite cualquier acción del marketplace y no se exige pinning por SHA a nivel de repositorio. La ausencia de `RELEASE_PLEASE_TOKEN` hace que el flujo de release tenga el problema conocido de checks no disparados, que chocaría con las checks obligatorias de SEC-01.

**Recomendación.**

1. Habilitar **Dependabot alerts** y **security updates**, y activar **CodeQL** (o un análisis equivalente) para el repo; mantener Dependabot de Actions.
2. Endurecer Actions: `allowed_actions` restringido a acciones verificadas/seleccionadas y activar `sha_pinning_required` (las acciones ya cumplen el pinado).
3. Crear `RELEASE_PLEASE_TOKEN` (PAT/GitHub App con permisos mínimos) como secret, o rediseñar el release para no depender de eventos en cascada.
4. Complementar la actualización de Nix con un proceso periódico documentado de `nix flake update` + `check.sh` + PR (con revisión del `flake.lock`).

**Classify:** `prioridad_dependabot_security` → **media** (0.84; alta 0.14), confianza 0.76.

---

### SEC-09 — UUID LUKS real en superficies públicas (BAJA-MEDIA)

**Evidencia.**

- `README.md:23`: `boot.resumeDevice = "/dev/mapper/luks-24b26d54-32b3-4c03-9cab-6333057d2ba1"`.
- Submódulo **público** `docs/public`: `storage-hibernation.md:14,42,45` y `validation.md:15` (mismo UUID), 5 ocurrencias en 3 archivos.
- Introducido en el historial principal en el commit `025f422` y en el público en `e886f9c` (el historial del repo público ya lo contiene).
- El UUID del LUKS raíz `d783b5aa-c85f-4914-9135-06550b8f7d46` y la referencia al keyfile están solo en el submódulo **privado** `docs/internal/infrastructure/hardware/enerbydev-full.nix:15-63` (correcto).
- `AGENTS.md` regla 8: “No commitear UUIDs reales ni detalles de hardware local si el repo es público”; `SECURITY.md:17` afirma que los UUID reales se mantienen fuera del repo público.

**Impacto.** Un UUID de dispositivo LUKS no es una clave de descifrado y las cabeceras LUKS residen en el disco, pero es un identificador estable de almacenamiento/topología de la VM real que la política del proyecto clasifica como no publicable; facilita reconocer el equipo y mapear su almacenamiento en un escenario físico/forense. La fuga ya está en el historial público, por lo que borrarlo en un commit nuevo no elimina la copia histórica.

**Recomendación.**

1. Sustituir el UUID por un placeholder (`luks-<swap-uuid>`) en `README.md` y en `docs/public` (y en una próxima sincronización del submódulo).
2. Evaluar si el UUID se considera sensible: si se decide que sí, limpiar el historial del repo público y del principal con `git filter-repo` y forzar la actualización (coordinando clones), o aceptar el riesgo documentándolo (el UUID de swap no compromete el cifrado sin la passphrase/keyfile).
3. Mantener el hardware completo solo en `docs/internal` y reforzar el checklist de PR para UUIDs.

**Classify:** `severidad_uuid_luks_publico` → **baja_media** (0.99; alta 0.01), confianza 0.98.

---

### SEC-10 — Supply chain y licencias: unfree global, actualización Dokploy sin pin, Flatpak mutable (MEDIA-BAJA)

**Evidencia.**

- `modules/aspects/base.nix:16`: `nixpkgs.config.allowUnfree = true;` para los 5 hosts (justificado en `README.md:15` por `claude-code`, pero habilita cualquier paquete unfree: Sublime, Obsidian, Discord, Spotify, etc.).
- Dokploy: el instalador inicial se fija con `fetchurl` + hash (`edge-dokploy.nix:5-8`, v0.31.13, `sha256-LhVwn32…`), pero la **actualización documentada** en `docs/public/operations.md:101` es `curl -fsSL https://github.com/Dokploy/.../install.sh | sudo bash -s update` (ejecución remota como root sin verificación de hash en ese paso).
- Flatpak (`gaming-geforcenow.nix:10-33`): remotos Flathub y NVIDIA con `update.auto.enable=true` (actualización semanal no revisada de la app y del runtime).
- Flake inputs que siguen ramas sin ref fijo en `flake.nix` (`sops-nix`, `treefmt-nix`, `nix-flatpak`, `flake-parts`), aunque `flake.lock` fija revs+narHash (reproducible hasta un `nix flake update`).
- Positivo: acciones de GitHub pineadas por SHA completo (`ci.yml:31,37`, etc.) y `flake.lock` con `narHash` en todos los nodos.

**Impacto.** Riesgo principalmente de **gobernanza de licencias** (software no libre en todos los hosts sin decisión por paquete) y, en menor medida, de cadena de suministro: el paso de actualización de Dokploy y las apps Flatpak consumen contenido mutable que se ejecuta con privilegios (el instalador, como root; Flatpak dentro de su sandbox). El lock de Nix y el pinado de acciones reducen mucho el riesgo en el resto del flujo.

**Recomendación.**

1. Sustituir `allowUnfree = true` global por `allowUnfreePredicate` o licencias permitidas por paquete, y documentar el motivo de cada uno.
2. Documentar un procedimiento de actualización de Dokploy que fije versión y hash (o revise el script antes de ejecutarlo), evitando el `curl | sudo bash` directo.
3. Fijar versiones/refs de los inputs del flake donde sea crítico y revisar el lock en cada actualización; mantener Dependabot para Actions.
4. Revisar permisos del Flatpak de GeForceNOW (Flatpak sandbox) y desactivar auto-update si se quiere control total.

**Classify:** `riesgo_allow_unfree_global` → **licencias_y_gobernanza** (0.84; seguridad 0.15), confianza 0.76.

---

### SEC-11 — Privacidad de identidad y commits sin firma (BAJA)

**Evidencia.**

- Los 10 commits de `dev` y los de ambos submódulos usan `Rene Mendoza <admin@enerby.dev>` (nombre y correo reales); `modules/aspects/home/user-base.nix:16-19` fija esa identidad en Git; también en `CHANGELOG.md:12` y `README.md:21`.
- `git config commit.gpgsign=false` y los 10 commits de la base muestran estado de firma `N` (sin firma); `README.md:21` lo reconoce.
- El correo no es el noreply de GitHub (`<id>+enerBydev@users.noreply.github.com`), por lo que queda expuesto y los commits no están verificados en GitHub.

**Impacto.** Exposición de datos personales (nombre/correo) en un repo público y ausencia de autenticidad criptográfica de los commits (cualquiera podría proponer commits con esa identidad en forks/PR; la firma ayuda a verificar autoría). El impacto directo es bajo para un repo unipersonal.

**Recomendación.** Migrar a la identidad noreply de GitHub en la configuración HM (o un correo de dominio propio con privacidad), habilitar firma SSH de commits (GitHub la soporta con la misma clave ed25519) o GPG, y activar “vigilant mode” si se desea. El historial existente puede mantenerse o reescribirse si se quiere retirar el correo.

**Classify:** predicado `migrar_email_noreply_y_firmar` → **true** (0.81).

---

### SEC-12 — Higiene del secreto “example”, destinatario único y `.gitignore` (BAJA)

**Evidencia.**

- `modules/aspects/server-secrets.nix:10` define `defaultSopsFile = ../../secrets/server/example.yaml`; ese archivo contiene claves con nombre productivo (`grafana-admin`, `grafana-secret-key`, `forgejo-runner-token`, `harmonia-cache-key`) y es el único archivo SOPS del repo. `docs/public/secrets.md:48` confirma que los valores de Grafana/Harmonia son “reales” (cifrados).
- `.sops.yaml` define una sola clave age por ruta; `secrets/server/example.yaml` tiene un único recipient (`age1lfw…kapm`). No hay clave de recuperación/grupo.
- `.gitignore:10-11`: ignora `*.age` pero luego re-incluye `!secrets/*.age` (una clave age privada con ese nombre dentro de `secrets/` sería susceptible de commitearse); `.gitignore:5-7` cubre `.env`, `.env.*` pero no `*.env` genérico; sí ignora `id_ed25519`/`id_ed25519.pub` (líneas 16-17), `*.pem`, `*.key` y los descifrados `*.dec.yaml`.
- Historial: existieron `secrets/work/example.yaml`, `secrets/service/example.yaml` y módulos `work-secrets.nix`/`service-secrets.nix`, luego eliminados en `bd7352f`; todas las versiones históricas están cifradas (verificado).

**Impacto.** Confusión entre plantilla y secreto real (alguien podría borrar/reemplazar `example.yaml` creyendo que es dummy); pérdida de disponibilidad si se pierde la única clave age del servidor (aunque el runbook indica copia offline en `nixos-secrets`); y una regla `.gitignore` que podría facilitar un commit accidental de una clave `.age` en `secrets/`.

**Recomendación.**

1. Separar `secrets/server/example.yaml` (valores dummy, cifrado o no) del archivo real (p. ej. `secrets/server/server.yaml`), y apuntar `defaultSopsFile` al real; documentar el flujo.
2. Añadir un segundo recipient de recuperación (clave age offline del propietario) a los secretos de servidor.
3. Eliminar la negación `!secrets/*.age` o reemplazarla por una regla que solo permita artefactos cifrados `.yaml`; añadir `*.env` y patrones de claves age (`AGE-SECRET-KEY-*` no es archivo, pero sí `*.age` privadas).
4. Mantener gitleaks en CI (ya existe) y considerar un pre-commit hook.

**Classify:** predicado `archivo_example_es_secreto_productivo` → **true** (0.91).

---

### SEC-13 — Superficie de red menor: Avahi/5353, rp_filter, Tailscale como frontera única, duplicado (BAJA)

**Evidencia.**

- La evaluación efectiva muestra UDP 5353 abierto en `enerbypc`, `enerbydev` y también en `enerbywork` (`fwUDP=[5353]`), pese a que `hardening-workstation.nix:8-11` declara `allowedUDPPorts=[]`; el origen es Avahi (`services.avahi.enable=true`, verificado por eval); el módulo de impresión `ipp-usb` lo habilita explícitamente (`nixos/modules/services/printing/ipp-usb.nix:63-64` en el nixpkgs fijado: `services.avahi.enable = true`). `docs/public/hosts.md:45` describe work como “firewall default-deny y sin puertos abiertos”.
- `checkReversePath="loose"` en todos los hosts (default de nixpkgs 26.11) y fijado explícitamente en `dev-infra.nix:9`, `server-ci.nix:4`, `edge-dokploy.nix:12`; mientras, `hardening-common.nix:29-30` fija sysctl `rp_filter=1` (strict). La wiki de Tailscale documenta `loose` como workaround conocido para túneles (ver fuentes), así que hay una justificación, pero la postura es inconsistente.
- `enerbyservice` muestra `trusted=["tailscale0","tailscale0","lo"]` (entrada duplicada por concatenación de `tailscale.nix` y `hardening-edge.nix`).
- Samba: `smb encrypt = desired` (no obligatorio) y sin firma obligatoria.

**Impacto.** Menor exposición de descubrimiento mDNS en la LAN (work incluido), una defensa rp_filter mixta, y dependencia de las ACL de Tailscale para servicios internos. La duplicación no rompe nada (NixOS genera reglas equivalentes) pero ensucia la configuración.

**Recomendación.** Deshabilitar Avahi/mDNS si no se usa impresión/discovery (o abrir 5353 solo en el perfil que lo necesite); alinear `checkReversePath` con el sysctl o documentar la excepción por Docker/Tailscale; deduplicar `trustedInterfaces` (que solo lo aporte `tailscale.nix`); valorar `smb encrypt = required`.

---

### SEC-14 — Proceso y metadatos: checkboxes opcionales, ramas/docs sin protección, wiki, drift (BAJA)

**Evidencia.**

- `.github/ISSUE_TEMPLATE/host_change.yml:35-38`: los checks “no requiere abrir puertos a internet” y “no afecta secretos/claves” son `required: false`; solo son obligatorios el de “no añadir GUI a headless” y “documentar puerto/firewall/secreto”.
- `qa/staging` no está protegida por el script (solo main/dev, `configure-branch-protection.sh:75-76`); `docs-public` (público) tiene `main` **sin protección** (404); `docs-internal` (privado) devuelve `403` “Upgrade to GitHub Pro” para protección de ramas en repo privado (plan free).
- Wiki del repo principal habilitada (`has_wiki=true`) y vacía (el remoto `.wiki.git` no existe), mientras el script fija `has_wiki=false` (`configure-branch-protection.sh:44`).
- `README.md:109-120` y `docs/public/ci-cd.md:37-52` conservan la sección “Publicación remota pendiente de credenciales”, aunque el repo ya es público y tiene ramas en GitHub; drift documental.
- `.github/CODEOWNERS` existe pero no hay protección que lo haga efectivo (SEC-01).

**Impacto.** Controles de proceso fácilmente omitibles en cambios de host sensibles; superficies de documentación (wiki) no gestionadas que pueden convertirse en fuente de información; y documentación desactualizada sobre el estado real de publicación/CI.

**Recomendación.** Hacer obligatorios los checkboxes de puertos/secretos en `host_change.yml`; proteger también `qa/staging` y el `main` de `docs-public`; en el repo privado interno usar rulesets/plan de pago o convención de revisión; deshabilitar la wiki si no se usa (o gestionarla); actualizar las secciones de “publicación pendiente”.

---

### SEC-15 — Gestión de credenciales de usuario/sudo y recuperación (BAJA/INFORMATIVA)

**Evidencia.** `users.users.enerby` (`user-enerby.nix:12-19`) no define `hashedPassword`, `password` ni `initialPassword`; solo clave SSH. No hay configuración de `security.sudo` (NixOS mantiene `wheelNeedsPassword=true` por defecto). En el sistema real existe una contraseña establecida de forma imperativa (el usuario opera sudo), pero no está declarada ni gestionada con sops.

**Impacto.** En un despliegue nuevo desde cero, `enerby` podría quedar sin contraseña de login/sudo (la clave SSH da acceso pero no sudo si la cuenta está bloqueada para contraseña), generando un problema operativo/de recuperación; a la inversa, no hay política de contraseña/rotación declarada. No es una fuga (no hay contraseñas en el repo).

**Recomendación.** Gestionar la contraseña con `hashedPasswordFile` vía sops (o documentar el primer `passwd`), definir explícitamente `security.sudo.wheelNeedsPassword` y un plan de acceso de emergencia/root, y considerar `security.pam`/polkit según el host.

---

## 5. Matriz de riesgos por host

| Host | Exposición de red efectiva | SSH | Hardening | Secretos | Docker / contenedores | Riesgo global |
|---|---|---|---|---|---|---|
| **enerbypc** | 22/TCP abierto en LAN; 5353/UDP (mDNS); sin Tailscale | Solo llave, root no, `AllowUsers=enerby`; **sin fail2ban** | **Ausente** (sin AppArmor/auditd/sysctl) | No usa sops | No | **Medio-bajo** (LAN doméstica, PC de ocio; SSH abierto sin fail2ban ni hardening) |
| **enerbydev** | 22/TCP en LAN + Tailscale trusted; 5353/UDP | Solo llave; **sin fail2ban** | **Ausente** | Contiene en disco las claves age maestras y la SSH sin passphrase (SEC-02/03) | Docker + libvirt + grupo docker | **Alto (por credenciales)** más que por red: concentra identidad y secretos |
| **enerbywork** | Sin puertos TCP; 5353/UDP; SSH solo por Tailscale (trusted) | Solo llave + fail2ban | **Completo** (AppArmor/auditd/sysctl/fail2ban) | sops configurado (sin secretos aún) | No | **Bajo-medio** (el perfil más coherente; ojo a Avahi y a la clave SSH reutilizada) |
| **enerbyserver** | Global default-deny; puertos de servicios en `lan0` (interfaz inexistente) y todo abierto por Tailscale trusted; servicios 0.0.0.0 sin auth | Solo llave; **sin fail2ban** | **Ausente** | sops con secretos reales (Grafana/runner/Harmonia) | Docker + runner docker/host | **Alto potencial** antes de desplegar: muchos servicios, Docker, NFS amplio y sin hardening; hoy la LAN está fail-closed |
| **enerbyservice** | Público 22/80/443 TCP + 443/UDP; Tailscale trusted; 3000 guardado por raw | Solo llave + fail2ban | **Completo** | sops configurado | Docker Swarm/Dokploy; bypass potencial de puertos | **Medio-alto** por ser el edge público y Docker; la base de hardening es buena y el guard del 3000 ayuda |

Leyenda de exposición: “trusted” en Tailscale implica aceptación total de tráfico desde `tailscale0`; la frontera pasa a ser la ACL de la tailnet.

---

## 6. Buenas prácticas confirmadas (no son hallazgos)

- **Cero secretos en claro** en árbol, historial y submódulos (gitleaks 8.30.1: `no leaks found`; búsqueda manual de marcadores y tokens: 0).
- Secretos reales cifrados con **SOPS + age**, claves privadas fuera del repo (`/var/lib/sops-nix/key.txt` en hosts; copia en `nixos-secrets`), `validateSopsFiles = true`.
- **SSH base correcto:** `PasswordAuthentication=false`, `KbdInteractiveAuthentication=false`, `PermitRootLogin=no`, `AllowUsers=enerby`, `MaxAuthTries=3`, `LoginGraceTime=30`, `X11Forwarding=false`.
- **Edge público bien perfilado:** firewall 22/80/443 (+443/UDP), fail2ban sshd, AppArmor, auditd, sysctl, guard raw del panel Dokploy, instalador pineado por hash.
- **Cadena de suministro Nix/GitHub:** `flake.lock` con rev+narHash; acciones pineadas por SHA completo; `persist-credentials: false` en checkouts de solo lectura; permisos de workflow por defecto `read`.
- **Gestión GitHub:** secret scanning y push protection activados; 0 alertas de secretos; submódulo interno efectivamente **privado**; sin webhooks, deploy keys, secrets ni colaboradores extraños; scripts con modo 755 y archivos regulares 644 (sin permisos inusuales).
- **Hardware:** las plantillas públicas de `_hardware/` no contienen UUIDs; el hardware real completo está solo en el submódulo privado y el mecanismo `skip-worktree` + `use-local-hardware.sh` está bien pensado.
- **Política de seguridad:** `SECURITY.md` con canal privado (Security Advisories), manejo de secretos, rotación y exposición por host; plantillas de issue con aviso de no incluir secretos.

---

## 7. Recomendaciones priorizadas (roadmap)

**Inmediato (días).**

1. Aplicar y verificar la protección de `main`/`dev`/`qa` (o rulesets) y hacer que CI ejecute en un PR de prueba (SEC-01). Corregir el drift del README.
2. Rotar/separar la clave SSH: placeholder en `options.nix`, claves por host, passphrase o token hardware; valorar rotar la clave actual del edge (SEC-02).
3. Sacar las claves age maestras y la de Harmonia de `enerbydev` a un resguardo offline; en dev no debería haber claves age (SEC-03).
4. No desplegar `enerbyserver` hasta importar `hardening-common`, definir `lan0`/NIC real, acotar NFS y poner auth/loopback en Prometheus/Loki (SEC-04/06/07).

**Corto plazo (semanas).**

5. Endurecer Docker en edge y runner: allowlist `DOCKER-USER`, puertos a loopback/Tailscale, reconciliación del guard 3000, runner efímero (SEC-05).
6. Habilitar Dependabot alerts/security updates, CodeQL, `sha_pinning_required`, acciones restringidas y `RELEASE_PLEASE_TOKEN` (SEC-08).
7. Retirar el UUID público de docs/README y decidir limpieza de historial (SEC-09).
8. Separar `example.yaml` dummy del secreto real, añadir recipient de recuperación y endurecer `.gitignore` (SEC-12).

**Medio plazo (gobierno/higiene).**

9. `allowUnfreePredicate`, actualización Dokploy pineada, revisión de Flatpak (SEC-10).
10. Email noreply + commits firmados (SEC-11); deshabilitar Avahi donde no haga falta, alinear rp_filter, limpiar duplicados y `smb encrypt=required` (SEC-13).
11. Hacer obligatorios los checkboxes de seguridad del host-change, proteger `qa` y `docs-public`, gestionar wiki y documentar el modelo de contraseña/sudo (SEC-14/15).

---

## 8. Registro de clasificación `classify`

12 preguntas en 3 llamadas; entradas/salidas crudas en `audits/classify/`. Resumen:

| ID pregunta | Decisión | Resultado | Confianza |
|---|---|---|---:|
| `severidad_clave_ssh_default_real` | choice | alta (1.00) | 1.00 |
| `riesgo_concentracion_claves_age_en_dev` | choice | alto (1.00) | 1.00 |
| `severidad_uuid_luks_publico` | choice | baja_media (0.99) | 0.98 |
| `archivo_example_es_secreto_productivo` | predicate | true (0.91) | — |
| `criticidad_servidor_sin_hardening` | choice | alta (1.00) | 1.00 |
| `riesgo_interfaz_lan0_inexistente` | choice | medio_fragil_failclosed (1.00) | 1.00 |
| `severidad_nfs_16_squash` | choice | alta (0.97) | 0.96 |
| `riesgo_docker_bypass_edge` | choice | alta (1.00) | 1.00 |
| `severidad_gobernanza_ramas_sin_proteccion` | choice | alta (0.88) | 0.82 |
| `prioridad_dependabot_security` | choice | media (0.84) | 0.76 |
| `riesgo_allow_unfree_global` | choice | licencias_y_gobernanza (0.84) | 0.76 |
| `migrar_email_noreply_y_firmar` | predicate | true (0.81) | — |

---

## 9. Conclusión

El repositorio **no tiene fugas de secretos** y muestra prácticas de cifrado, pinado y hardening del edge por encima de la media de proyectos personales. El riesgo principal no es una credencial expuesta hoy, sino la **brecha entre la seguridad declarada y la operativa**: unas protecciones de rama y un CI que la documentación da por hechos pero que en GitHub no existen y nunca han corrido; una clave SSH real y sin passphrase reutilizada en todos los hosts; y la concentración en el puesto de desarrollo de las claves que descifran toda la infraestructura. El servidor interno, cuando se despliegue, debe cerrar sus brechas de hardening, red y contenedores antes de exponer sus servicios. Con las acciones del roadmap (especialmente SEC-01 a SEC-05), el proyecto puede pasar de una configuración “correcta en el papel” a una postura de seguridad verificada y reproducible.

*Evidencia complementaria: `audits/evidence/` (`github-state.txt`, `local-checks.txt`, `host-security-matrix.json`, reportes gitleaks).*
