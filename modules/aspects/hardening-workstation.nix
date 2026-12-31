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

    # COSMIC habilita Avahi con `lib.mkDefault true`. En la workstation de
    # producción se desactiva mDNS/Avahi y no se abre UDP/5353 en la LAN; el
    # descubrimiento de red no es necesario en este perfil hardened.
    services.avahi = {
      enable = false;
      openFirewall = false;
    };
  };
}
