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
      modules = [
        {
          nixpkgs.hostPlatform = inputs.nixpkgs.lib.mkDefault "x86_64-linux";
        }
        hostModule
      ];
    }
  ) config.dendritic.hosts;
}
