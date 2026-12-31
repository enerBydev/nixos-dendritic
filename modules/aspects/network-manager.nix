{ config, ... }:
# Precondición: requiere el aspecto `user-enerby` (define el usuario
# config.dendritic.userName) para añadir el grupo `networkmanager` a
# `users.users.${userName}.extraGroups`. Importar solo este aspecto no crea
# el usuario.
let
  inherit (config.dendritic) userName;
in
{
  flake.modules.nixos.network-manager = {
    networking.networkmanager.enable = true;
    users.users.${userName}.extraGroups = [ "networkmanager" ];
  };
}
