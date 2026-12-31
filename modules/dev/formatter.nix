{ inputs, ... }:
{
  imports = [ inputs.treefmt-nix.flakeModule ];

  perSystem = {
    treefmt = {
      projectRootFile = "flake.nix";
      programs = {
        nixfmt.enable = true;
        deadnix.enable = true;
        statix.enable = true;
      };
      settings.excludes = [
        "hardware-configuration.nix"
        # `modules/_hardware/*` no se formatea: `enerbydev.nix` puede contener
        # hardware real local marcado con `skip-worktree` y no debe formatearse
        # ni entrar en commits.
        "modules/_hardware/*"
      ];
    };
  };
}
