{ inputs, ... }:
{
  flake.modules.nixos.server-secrets = {
    imports = [ inputs.sops-nix.nixosModules.sops ];

    sops = {
      age.keyFile = "/var/lib/sops-nix/key.txt";
      age.generateKey = false;
      validateSopsFiles = true;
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
