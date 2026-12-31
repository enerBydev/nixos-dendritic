_: {
  flake.modules.nixos.desktop-cosmic = {
    services = {
      desktopManager.cosmic.enable = true;
      displayManager.cosmic-greeter.enable = true;

      xserver.xkb = {
        layout = "latam";
        variant = "nodeadkeys";
      };
    };
  };
}
