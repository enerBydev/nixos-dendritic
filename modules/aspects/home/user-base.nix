{ config, ... }:
let
  inherit (config.dendritic) userName;
in
{
  flake.modules.homeManager.user-base = {
    home = {
      username = userName;
      homeDirectory = "/home/${userName}";
      stateVersion = "26.11";
    };

    programs.git.enable = true;
  };
}
