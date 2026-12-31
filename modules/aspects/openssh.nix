{ config, ... }:
{
  flake.modules.nixos.openssh = {
    # Este aspecto NO abre puertos de firewall por sí mismo
    # (`openFirewall = false`): la exposición de SSH se compone aparte con
    # `firewall-ssh-lan` (pc/dev), las reglas de la interfaz LAN
    # (`dendritic.lanInterface`) del host server, o `hardening-edge` (VPS).
    # Work confía en `tailscale0`.
    # Clave estable para que el módulo se deduplique si lo importan el host y
    # otro aspecto (p. ej. `hardening-common`) a la vez.
    key = "dendritic-openssh";
    services.openssh = {
      enable = true;
      openFirewall = false;
      ports = [ 22 ];
      settings = {
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
        PermitRootLogin = "no";
        X11Forwarding = false;
        AllowUsers = [ config.dendritic.userName ];
      };
    };
  };
}
