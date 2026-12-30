_: {
  flake.modules.homeManager.gaming-apps = { pkgs, ... }: {
    home.packages = with pkgs; [
      lutris
      heroic
      bottles
      protonup-qt
      wine
      winetricks
    ];
  };
}
