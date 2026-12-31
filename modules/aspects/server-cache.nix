{ config, ... }:
let
  inherit (config.dendritic) lanInterface;
in
{
  flake.modules.nixos.server-cache = {
    services.harmonia = {
      cache = {
        enable = true;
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
