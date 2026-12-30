_: {
  flake.modules.nixos.multimedia-obs = {
    programs.obs-studio = {
      enable = true;
      enableVirtualCamera = false;
    };
  };
}
