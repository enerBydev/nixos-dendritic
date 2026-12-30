# Contribuir

Gracias por contribuir a `nixos-dendritic`. Este repositorio gestiona cinco hosts NixOS 26.11 con el patrón Dendritic y Home Manager embebido.

## Flujo de ramas

```text
feature/*, fix/*, docs/*, ci/*, test/*, chore/* ──PR──▶ dev
dev ──PR──▶ qa/staging (QA temporal) ──PR──▶ main (estable)
hotfix/* ──PR──▶ main ──back-merge──▶ dev
```

- `main` y `dev` son permanentes y protegidas: sin force-push, sin borrado, PR obligatorio, checks verdes y conversaciones resueltas.
- `qa/staging` es temporal: se crea/actualiza desde `dev` para QA y se elimina tras promover a `main`.
- Los PR usan **Squash merge** hacia `dev`; las promociones `qa/staging -> main`, `hotfix/* -> main` y back-merges usan **merge commit**.
- Títulos de PR y commits siguen **Conventional Commits** (`feat(enerbydev): ...`, `fix(server): ...`, `docs: ...`).
- Releases: `release-please` en `main` crea el PR de release y el tag `vX.Y.Z`; después `Sync Main to Dev` propone el back-merge.

## Desarrollo local

```bash
nix develop
./scripts/ci/check.sh
```

Antes de abrir PR:

```bash
nix fmt -- --ci
nix flake check --no-build
for h in enerbypc enerbydev enerbywork enerbyserver enerbyservice; do
  nix eval --raw ".#nixosConfigurations.$h.config.system.build.toplevel.drvPath"
done
```

## Reglas de arquitectura Dendritic

1. Un archivo en `modules/` (salvo `/_`) es un módulo de flake-parts auto-importado; un archivo = una característica.
2. Aspectos NixOS en `modules/aspects/*.nix` (`flake.modules.nixos.<aspecto>`); aspectos Home Manager en `modules/aspects/home/*.nix` (`flake.modules.homeManager.<aspecto>`).
3. Hosts en `modules/hosts/<host>.nix`; componen aspectos por nombre y declaran `dendritic.hosts.<host>`.
4. No usar `specialArgs`; compartir con opciones propias (`dendritic.*`) o `let` bindings.
5. Importar un aspecto = habilitar la característica; no usar `mkEnableOption` en aspectos de infraestructura.
6. Hardware en `modules/_hardware/<host>.nix` (ignorado por `import-tree`); las plantillas públicas no llevan UUIDs reales.
7. Secretos: solo cifrados con `sops` en `secrets/<host>/`; claves privadas fuera del repo; nunca commitear `.dec.yaml`, claves age ni tokens.
8. GUI (`sublime4`, `obsidian`) solo en hosts con COSMIC; CLI/IA/zsh en los cinco hosts.

## Documentación

- `docs/public`: documentación pública de uso y configuración (submódulo público).
- `docs/internal`: runbooks, decisiones internas y auditorías (submódulo privado; no requerido para el CI público).
- `AGENTS.md`: guía operativa para agentes de IA; `nix-super-skill` vendoreada en `.opencode/`.

## Checklist de PR

Usa la plantilla `.github/PULL_REQUEST_TEMPLATE.md`. Los PR que añadan paquetes unfree deben justificarlo; los que toquen red/SSH/secretos requieren revisión especial.
