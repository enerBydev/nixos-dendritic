_: {
  flake.modules.nixos.server-secrets = {
    sops.defaultSopsFile = ../../secrets/server/example.yaml;

    # Password inicial del admin de Grafana (leído vía $__FILE).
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

    # Token de registro de forgejo-runner; sustituir el dummy por uno real.
    sops.secrets."server/forgejo-runner-token" = {
      key = "forgejo-runner-token";
      mode = "0400";
    };

    # Clave privada de firma de la caché binaria Harmonia (energyserver-cache-1).
    sops.secrets."server/harmonia-cache-key" = {
      key = "harmonia-cache-key";
      mode = "0400";
    };
  };
}
