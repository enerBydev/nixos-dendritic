{ config, ... }:
{
  flake.modules.nixos.openssh = {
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
