{
  config,
  inputs,
  lib,
  ...
}:
{
  flake.nixosConfigurations = lib.mapAttrs (
    _hostName: hostModule:
    inputs.nixpkgs.lib.nixosSystem {
      modules = [ hostModule ];
    }
  ) config.dendritic.hosts;
}
