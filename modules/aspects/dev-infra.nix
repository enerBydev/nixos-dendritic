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

  flake.modules.nixos.dev-infra-packages = { pkgs, ... }: {
    environment.systemPackages = with pkgs; [
      docker-compose
      distrobox
      qemu
      virt-viewer
    ];
  };
}
