# Changelog

Todos los cambios notables se documentan aquí. El formato sigue [Keep a Changelog](https://keepachangelog.com/es-ES/1.1.0/) y el versionado [SemVer](https://semver.org/lang/es/); las releases las gestiona `release-please` a partir de Conventional Commits en `main`.

## [0.1.0] - 2026-12-30

### Added

- Repositorio NixOS 26.11 Dendritic con `flake-parts`, `import-tree`, Home Manager embebido, `treefmt-nix` y `sops-nix`.
- Cinco hosts: `enerbypc` (COSMIC, ocio/multimedia/gaming), `enerbydev` (COSMIC, I+D multi-lenguaje), `enerbywork` (COSMIC, productividad/hardening/secretos), `enerbyserver` (headless, monitoreo/NAS/caché/CI local), `enerbyservice` (headless, Dokploy/Traefik, firewall 22/80/443).
- Usuario único `enerby` en los cinco hosts con zsh, starship, zoxide, fzf, broot, atuin, yazi, carapace, direnv + nix-direnv, opencode, claude-code y bienvenida SSH dinámica por host.
- Aspectos Home Manager independientes para `sublime4` y `obsidian` en los tres hosts COSMIC.
- `sops-nix` con claves age por host (work/server/service), secretos reales cifrados de Grafana y firma Harmonia en `secrets/server/`, y placeholder documentado para el token del runner de Forgejo.
- Estructura GitFlow simplificada (`main`, `dev`, `qa/staging` temporal), plantillas de issues/PR, CODEOWNERS, workflows CI/PR policy/release-please/back-merge y documentación pública/interna como submódulos.

[0.1.0]: https://github.com/enerBydev/nixos-dendritic/releases/tag/v0.1.0
