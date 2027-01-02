{ config, inputs, ... }:
let
  inherit (config.dendritic) userName userDescription sshAuthorizedKeys;
  home = config.flake.modules.homeManager;
in
{
  flake.modules.nixos.user-enerby = { pkgs, ... }: {
    imports = [ inputs.home-manager.nixosModules.home-manager ];

    programs.zsh = {
      enable = true;
      # Home Manager ejecuta el único compinit (programs.zsh.enableCompletion);
      # desactivamos el global de /etc/zshrc para evitar doble compinit.
      enableGlobalCompInit = false;
    };

    # Sin hashedPassword/initialPassword a propósito: el repo no almacena
    # contraseñas ni hashes. El bootstrap (passwd enerby desde instalador o
    # consola root) se documenta en docs/public/operations.md; sudo mantiene
    # security.sudo.wheelNeedsPassword = true.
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
