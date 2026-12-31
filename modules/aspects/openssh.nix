{ config, ... }:
{
  flake.modules.nixos.openssh = {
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
