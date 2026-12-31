{ config, ... }:
# Precondición/relación: declara secretos en `/run/secrets/server/*` que
# consumen `server-monitoring` (grafana-admin/grafana-secret-key),
# `server-cache` (harmonia-cache-key) y `server-ci` (forgejo-runner-token).
# Esos servicios no se importan aquí para no invertir la dependencia: el
# host debe importar este aspecto junto con los consumidores que use.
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
    sops.secrets."server/forgejo-runner-token" = {
      key = "forgejo-runner-token";
      owner = "root";
      group = "root";
      mode = "0400";
    };

    # Clave privada de firma de la caché binaria Harmonia (enerbyserver-cache-1).
    sops.secrets."server/harmonia-cache-key" = {
      key = "harmonia-cache-key";
      owner = "root";
      group = "root";
      mode = "0400";
    };
  };
}
