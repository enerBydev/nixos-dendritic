{ config, ... }:
{
  flake.modules.nixos.hardening-edge = {
    imports = [ config.flake.modules.nixos.hardening-common ];

    networking.firewall = {
      enable = true;
      # SSH (22) no se expone al público: la administración entra sólo por
      # `tailscale0` (trustedInterfaces definido en `tailscale.nix` para no
      # duplicarlo). OpenSSH, fail2ban y el hardening siguen activos.
      allowedTCPPorts = [
        80 # Traefik HTTP
        443 # Traefik HTTPS
      ];
      allowedUDPPorts = [ 443 ]; # HTTP/3 (Traefik)
      logRefusedConnections = true;
    };
  };
}
