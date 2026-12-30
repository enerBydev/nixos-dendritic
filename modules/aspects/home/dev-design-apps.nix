_: {
  flake.modules.homeManager.dev-design-apps = { pkgs, ... }: {
    home.packages = with pkgs; [
      gimp
      krita
      inkscape
      blender
      drawio
      dbeaver-bin
      bruno
    ];
  };
}
