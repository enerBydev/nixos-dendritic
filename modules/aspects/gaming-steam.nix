_: {
  flake.modules.nixos.gaming-steam = {
    programs = {
      steam = {
        enable = true;
        extest.enable = true; # Steam Input bajo Wayland/COSMIC
        protontricks.enable = true;
      };
      gamemode.enable = true;
      gamescope = {
        enable = true;
        capSysNice = true;
      };
    };
  };
}
