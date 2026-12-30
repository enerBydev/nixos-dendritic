{ config, ... }:
let
  inherit (config.dendritic) userName;
in
{
  flake.modules.nixos.dev-infra = {
    virtualisation.docker.enable = true;
    virtualisation.libvirtd.enable = true;
    networking.firewall.checkReversePath = "loose";

    programs.virt-manager.enable = true;

    users.users.${userName}.extraGroups = [
      "docker"
      "libvirtd"
    ];
  };
}
