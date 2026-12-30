_: {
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

    # Caché accesible sólo en lan0 (y Tailscale, trusted).
    networking.firewall.interfaces.lan0.allowedTCPPorts = [ 5000 ];
  };
}
