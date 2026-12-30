_: {
  flake.modules.nixos.tailscale = {
    services.tailscale = {
      enable = true;
      openFirewall = false;
    };
    networking.firewall.trustedInterfaces = [ "tailscale0" ];
  };
}
