{ config, ... }:
{
  flake.modules.homeManager.dev-design-apps = { pkgs, ... }: {
    imports = [ config.flake.modules.homeManager.design-apps ];

    home.packages = with pkgs; [
      drawio
      dbeaver-bin
      bruno
    ];
  };
}
