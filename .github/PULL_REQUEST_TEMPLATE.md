## Resumen

<!-- Qué cambia y por qué. Enlaza issue(s): Closes #... -->

## Tipo de cambio

- [ ] `feat` nueva característica
- [ ] `fix` corrección
- [ ] `docs` documentación
- [ ] `ci` / `build` / `chore`
- [ ] `refactor` / `perf` / `test`
- [ ] **BREAKING CHANGE** (describir migración)

## Hosts y aspectos afectados

<!-- ej. enerbydev, aspects/dev-rust.nix, HM cli-core -->

## Validación ejecutada

- [ ] `nix fmt -- --ci`
- [ ] `nix flake check --no-build`
- [ ] `nix eval --raw .#nixosConfigurations.<host>.config.system.build.toplevel.drvPath` (los 5 hosts si aplica)
- [ ] Build o dry-build del host afectado cuando corresponde
- [ ] `gitleaks`, `actionlint`, `yamllint`, `shellcheck` (vía `./scripts/ci/check.sh`)

## Seguridad y secretos

- [ ] No hay secretos, tokens, claves privadas ni archivos descifrados en el diff
- [ ] Si se añadió un secreto, está cifrado con `sops` para el host correcto
- [ ] No se abren puertos nuevos a internet sin justificación y firewall explícito
- [ ] No se añaden paquetes GUI a hosts headless (server/service)

## Ramas

- [ ] Base correcta: `dev` para trabajo normal; `qa/staging` solo desde `dev`; `main` solo desde `qa/staging` o `hotfix/*`
- [ ] Título del PR en Conventional Commits
- [ ] Documentación actualizada en `docs/public` (y `docs/internal` si es procedimiento interno)
