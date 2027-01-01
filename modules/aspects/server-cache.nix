{ config, ... }:
let
  inherit (config.dendritic) lanInterface;
in
{
  flake.modules.nixos.server-cache = {
    services.harmonia = {
      cache = {
        enable = true;
        # El módulo NixOS de harmonia (nixpkgs 26.11) convierte cada entrada de
        # `signKeyPaths` en `systemd.services.harmonia.serviceConfig.LoadCredential`
        # (`sign-key-0:/run/secrets/server/harmonia-cache-key`) y fija
        # `SIGN_KEY_PATHS=%d/sign-key-0`. systemd (root) lee el secreto
        # root:root 0400; el servicio DynamicUser `harmonia` consume la
        # credencial montada, no `/run/secrets` directamente. Validado por
        # `scripts/ci/check-secret-consumers.sh`.
        signKeyPaths = [ "/run/secrets/server/harmonia-cache-key" ];
        settings.bind = "0.0.0.0:5000";
      };
      gc = {
        enable = true;
        automatic = true;
        dates = "weekly";
        deleteOlderThan = "30d";
        ensureFree = "10G";
      };
    };

    # Caché accesible sólo en la interfaz LAN configurada
    # (`dendritic.lanInterface`) y Tailscale (trusted).
    networking.firewall.interfaces.${lanInterface}.allowedTCPPorts = [ 5000 ];
  };
}
