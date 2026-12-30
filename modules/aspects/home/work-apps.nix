_: {
  flake.modules.homeManager.work-apps = { pkgs, ... }: {
    home.packages = with pkgs; [
      libreoffice
      keepassxc
    ];
  };
}
