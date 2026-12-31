{ inputs, ... }:
{
  imports = [
    # `flake-parts.flakeModules.modules` define el output `flake.modules`; el
    # warning `unknown flake output 'modules'` en `nix flake check` es conocido
    # y esperado por este módulo de flake-parts, no un error de configuración.
    inputs.flake-parts.flakeModules.modules
  ];

  systems = [ "x86_64-linux" ];
}
