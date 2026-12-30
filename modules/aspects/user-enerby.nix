{ config, inputs, ... }:
let
  inherit (config.dendritic) userName userDescription sshAuthorizedKeys;
  home = config.flake.modules.homeManager;
in
{
  flake.modules.nixos.user-enerby = { pkgs, ... }: {
    imports = [ inputs.home-manager.nixosModules.home-manager ];

    programs.zsh.enable = true;

    users.users.${userName} = {
      isNormalUser = true;
      uid = 1000;
      description = userDescription;
      shell = pkgs.zsh;
      extraGroups = [ "wheel" ];
      openssh.authorizedKeys.keys = sshAuthorizedKeys;
    };

    home-manager = {
      useGlobalPkgs = true;
      useUserPackages = true;
      backupFileExtension = "hm-backup";
      users.${userName}.imports = with home; [
        user-base
        zsh
        cli-core
        ai-agents
      ];
    };
  };
}
