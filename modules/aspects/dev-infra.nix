{ config, ... }:
let
  inherit (config.dendritic) userName;
in
{
  flake.modules.nixos.dev-infra = {
    imports = [ config.flake.modules.nixos.container-docker ];

    virtualisation.libvirtd.enable = true;

    programs.virt-manager.enable = true;

    users.users.${userName}.extraGroups = [
      "docker"
      "libvirtd"
    ];
  };
}
