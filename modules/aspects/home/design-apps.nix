_: {
  flake.modules.homeManager.design-apps = { pkgs, ... }: {
    home.packages = with pkgs; [
      gimp
      krita
      inkscape
      blender
    ];
  };
}
