{ config, ... }:
{
  flake.modules.nixos.hardening-workstation = {
    imports = [ config.flake.modules.nixos.hardening-common ];

    # Firewall cerrado: sin puertos abiertos; SSH sólo por tailscale0 (trusted).
    networking.firewall = {
      enable = true;
      allowedTCPPorts = [ ];
      allowedUDPPorts = [ ];
      logRefusedConnections = true;
    };
  };
}
