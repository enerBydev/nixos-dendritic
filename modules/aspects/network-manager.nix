{ config, ... }:
let
  inherit (config.dendritic) userName;
in
{
  flake.modules.nixos.network-manager = {
    networking.networkmanager.enable = true;
    users.users.${userName}.extraGroups = [ "networkmanager" ];
  };
}
