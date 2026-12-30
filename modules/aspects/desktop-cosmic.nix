_: {
  flake.modules.nixos.desktop-cosmic = {
    services.desktopManager.cosmic.enable = true;
    services.displayManager.cosmic-greeter.enable = true;

    services.xserver.xkb = {
      layout = "latam";
      variant = "nodeadkeys";
    };
  };
}
