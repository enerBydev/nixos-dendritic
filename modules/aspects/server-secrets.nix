{ config, ... }:
# Precondición/relación: declara secretos en `/run/secrets/server/*` que
# consumen `server-monitoring` (grafana-admin/grafana-secret-key),
# `server-cache` (harmonia-cache-key) y `server-ci` (forgejo-runner-token).
# Esos servicios no se importan aquí para no invertir la dependencia: el
# host debe importar este aspecto junto con los consumidores que use.
#
# Modelo de permisos (validado por `scripts/ci/check-secret-consumers.sh`):
# - `grafana-admin` y `grafana-secret-key`: owner/group `grafana` 0400 porque
#   el proceso de Grafana (`User=grafana`) los lee directamente con
#   `$__file{/run/secrets/...}`.
# - `forgejo-runner-token` y `harmonia-cache-key`: root:root 0400 a propósito.
#   Ambos servicios usan `DynamicUser=true` y systemd (root) abre el archivo
#   y lo entrega mediante `LoadCredential`; el usuario dinámico no necesita
#   (ni debe tener) acceso directo a `/run/secrets`. No cambiar estos secretos
#   a owner/group `harmonia` o del runner: el usuario dinámico puede no existir
#   durante la activación de sops-nix y root:root + LoadCredential es más
#   restrictivo.
{
  flake.modules.nixos.server-secrets = {
    imports = [ config.flake.modules.nixos.secrets-sops ];

    sops = {
      defaultSopsFile = ../../secrets/server/example.yaml;
    };

    # Password inicial del admin de Grafana (leído vía $__file).
    sops.secrets."server/grafana-admin" = {
      key = "grafana-admin";
      owner = "grafana";
      group = "grafana";
      mode = "0400";
    };

    sops.secrets."server/grafana-secret-key" = {
      key = "grafana-secret-key";
      owner = "grafana";
      group = "grafana";
      mode = "0400";
    };

    # Token de registro de forgejo-runner; sustituir el placeholder por uno real.
    # Consumido por systemd vía LoadCredential (forgejo-runner es DynamicUser):
    # root:root 0400 es intencional, no requiere owner del runner.
    sops.secrets."server/forgejo-runner-token" = {
      key = "forgejo-runner-token";
      owner = "root";
      group = "root";
      mode = "0400";
    };

    # Clave privada de firma de la caché binaria Harmonia (enerbyserver-cache-1).
    # El módulo NixOS de harmonia convierte `signKeyPaths` en
    # `LoadCredential=sign-key-0:<ruta>` y `SIGN_KEY_PATHS=%d/sign-key-0`; es
    # systemd (root) quien abre este secreto root:root 0400 y expone la
    # credencial al usuario dinámico `harmonia`. No hace falta owner `harmonia`.
    sops.secrets."server/harmonia-cache-key" = {
      key = "harmonia-cache-key";
      owner = "root";
      group = "root";
      mode = "0400";
    };
  };
}
