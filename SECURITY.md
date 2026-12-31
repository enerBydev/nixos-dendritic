# Política de seguridad

## Alcance

Este repositorio contiene configuración declarativa de infraestructura (NixOS, Home Manager, flake-parts). Aunque es público, **nunca** debe contener secretos en claro, claves privadas, tokens ni archivos descifrados.

## Reportar una vulnerabilidad

- No abras un issue público para vulnerabilidades ni para secretos filtrados.
- Usa **GitHub Security Advisories**: https://github.com/enerBydev/nixos-dendritic/security/advisories/new
- Incluye: host/aspecto afectado, impacto, pasos de reproducción y versión/commit. No adjuntes secretos reales; redáctalos.

## Manejo de secretos

- Secretos cifrados con `sops-nix` + `age` en `secrets/<host>/`; claves privadas fuera del repo (`/var/lib/sops-nix/key.txt` en cada host o resguardo offline).
- `.sops.yaml` contiene solo claves públicas de los hosts `enerbywork`, `enerbyserver`, `enerbyservice`.
- `hardware-configuration` real y UUIDs se mantienen fuera del repo público (plantillas genéricas en `modules/_hardware/`).
- Si se filtra una clave privada: revocar/rotar la clave age, re-cifrar secretos con nueva clave, actualizar `.sops.yaml`, rotar credenciales afectadas y forzar re-autenticación en el host.

## Hosts y exposición

- `enerbyservice`: firewall público sólo 80/443 TCP (y 443 UDP para HTTP/3); SSH sólo por Tailscale (`tailscale0` trusted, sin 22 público), por llave y con `fail2ban` activo; panel Dokploy 3000 restringido a Tailscale/loopback mediante regla raw y deshabilitado tras configurar dominio.
- `enerbyserver`: solo LAN/Tailscale; sin puertos a internet.
- `enerbywork`: firewall default-deny, SSH solo por Tailscale; sin toolchains ni apps personales.
- `enerbydev`: LAN doméstica + Tailscale; SSH 22 en LAN y por Tailscale.
- `enerbypc`: LAN doméstica; único host sin Tailscale; SSH 22 en LAN.

## Respuesta

El mantenedor (@enerBydev) confirmará el reporte, coordinará la corrección en una rama `hotfix/*` si es urgente (con CI obligatorio) y publicará un Security Advisory. No se fuerza push ni se salta la protección de ramas.
