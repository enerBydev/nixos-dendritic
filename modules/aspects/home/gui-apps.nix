_: {
  flake.modules.homeManager.gui-apps = { pkgs, ... }: {
    home.packages = [
      pkgs.sublime4
      pkgs.obsidian
    ];
  };
}
