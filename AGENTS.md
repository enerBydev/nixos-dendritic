# AGENTS.md — Guía para agentes de IA en este repositorio

Este repositorio contiene la configuración **NixOS 26.11** de los hosts
`enerbypc`, `enerbydev`, `enerbywork`, `enerbyserver` y `enerbyservice`.
Usuario interactivo único: `enerby`.

## Reglas del proyecto

1. **Cargar `nix-super-skill`** antes de trabajar en Nix. La copia vendoreada está
   en `.opencode/skills/nix-super-skill/SKILL.md` y su contrato en
   `.opencode/skill/nix-super-skill/USAGE.md`. Si las herramientas MCP `nix.*`
   no están disponibles en la sesión, usar la CLI de Nix para la operación
   concreta y decirlo; no inventar resultados.
2. **Patrón Dendritic**: cada archivo bajo `modules/` (salvo rutas con `/_`) es
   un módulo de flake-parts auto-importado con `import-tree`. Un archivo =
   una característica. No usar `specialArgs` para compartir valores; usar
   opciones propias (`options.dendritic.*`), `let` bindings o argumentos de
   módulo. Importar un aspecto = habilitar la característica (no introducir
   `mkEnableOption` en aspectos de infraestructura).
3. **No tocar secretos**: nunca commitear claves privadas, tokens, contraseñas
   ni archivos descifrados. Los secretos van cifrados con `sops-nix` en
   `secrets/`; las claves privadas viven fuera del repo (`/var/lib/sops-nix/`).
   `docs/internal` es un submódulo privado; `docs/public` es público.
4. **Idioma**: documentación y mensajes de commit en español; nombres de
   archivos, opciones y ramas en inglés/kebab-case.
5. **Ramas**: `main` estable, `dev` integración, `qa/staging` QA temporal.
   Ramas de trabajo hacia `dev`: `feature/*`, `fix/*`, `docs/*`, `style/*`,
   `refactor/*`, `perf/*`, `test/*`, `build/*`, `ci/*`, `chore/*`,
   `experiment/*`, `dependabot/*` y `sync/main-to-dev-*` (back-merge);
   `hotfix/*` y `release-please--branches--main*` van a `main`. Abrir PR a `dev`;
   `dev -> qa/staging -> main` sólo tras checks verdes; `hotfix/* -> main` y
   back-merge automático a `dev` vía `sync-main-to-dev.yml` (push a `main` o
   release; conflictos fallan con issue `ci` y job summary sin rama vacía).
   `scripts/ci/check-branch-policy.sh`/`pr-policy.yml` validan la topología;
   los rulesets por rama exigen PR con checks strict `nix-validate`/`pr-policy`,
   bloquean force-push y aplican el método de merge (`dev`: squash;
   `main`/`qa/staging`: merge commit) sin bypass para admin.
   `docs/public` tiene CI propio `Docs CI` (`docs-validate`) y ruleset
   `proteccion-docs-main` (PR, merge commit, `docs-validate` strict); `docs-internal`
   usa el mismo CI con `--private` y su branch protection está limitada por el plan
   gratuito (HTTP 403), documentado en `docs/public/ci-cd.md`.
6. **Commits**: Conventional Commits (`feat:`, `fix:`, `docs:`, `ci:`, `chore:`…),
   firmados idealmente con SSH/GPG; no reescribir ramas protegidas.
7. **Chequeos obligatorios antes de PR**:
   ```bash
   nix fmt -- --ci
   nix flake check --no-build
   nix eval --raw .#nixosConfigurations.<host>.config.system.build.toplevel.drvPath
   ```
   Para cambios de host, evaluar los cinco hosts y construir el afectado cuando
   el entorno lo permita. No ejecutar `nixos-rebuild switch` sin intención
   explícita del usuario y objetivo concreto.
8. **Hardware**: `modules/_hardware/<host>.nix` está ignorado por `import-tree`.
   Los archivos de hosts no provisionados son plantillas; reemplazar con
   `nixos-generate-config --show-hardware-config` al instalar. No commitear
   UUIDs reales ni detalles de hardware local si el repo es público.
9. **Herramientas CLI/IA** (`starship`, `zoxide`, `fzf`, `broot`, `atuin`,
   `yazi`, `carapace`, `direnv`+`nix-direnv`, `opencode`, `claude-code`, `zsh`)
   aplican a los 5 hosts; `sublime-text` y `obsidian` sólo a hosts con COSMIC DE.
10. **No inventar fuentes**: las decisiones se documentan con enlaces a
    `wiki.nixos.org`, `mynixos.com`, documentación oficial de cada módulo o
    `nixos.wiki` (legado) y se validan con `nix eval`/`nix flake check`.
11. **Nix Super Skill**: el repo incluye la skill vendoreada; no modificar su
    contenido sin actualizar su licencia/procedencia. Los "super workflows" se
    documentan en `docs/public`/`docs/internal`.
