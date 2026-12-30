_: {
  flake.modules.nixos.gaming-steam = {
    programs.steam = {
      enable = true;
      extest.enable = true; # Steam Input bajo Wayland/COSMIC
      protontricks.enable = true;
    };
    programs.gamemode.enable = true;
    programs.gamescope = {
      enable = true;
      capSysNice = true;
    };
  };
}
