{ config, ... }:
# Precondición: requiere el aspecto `user-enerby` (define el usuario
# config.dendritic.userName) porque añade los grupos docker/libvirtd a
# `users.users.${userName}.extraGroups`. Sin ese usuario la configuración
# queda incompleta/sin efecto.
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
