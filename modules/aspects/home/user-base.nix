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

    programs.git = {
      enable = true;
      settings = {
        user = {
          name = "Rene Mendoza";
          email = "admin@enerby.dev";
        };
        init.defaultBranch = "main";
      };
    };
  };
}
