{ config, ... }:
{
  flake.modules.nixos.hardening-edge = {
    imports = [ config.flake.modules.nixos.hardening-common ];

    networking.firewall = {
      enable = true;
      allowedTCPPorts = [
        22 # SSH por llave (fail2ban)
        80 # Traefik HTTP
        443 # Traefik HTTPS
      ];
      allowedUDPPorts = [ 443 ]; # HTTP/3 (Traefik)
      trustedInterfaces = [ "tailscale0" ];
      logRefusedConnections = true;
    };
  };
}
