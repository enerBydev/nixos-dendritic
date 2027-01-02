_: {
  perSystem = { pkgs, ... }: {
    devShells.default = pkgs.mkShell {
      name = "nixos-dendritic-dev";
      packages = with pkgs; [
        git
        gitleaks
        actionlint
        shellcheck
        yamllint
        sops
        age
        jq
        yq
        nodejs_24
        worktrunk
        zsh
        nixd
        nil
        nixfmt
        statix
        deadnix
        treefmt
        just
      ];
      shellHook = ''
        echo "NixOS Dendritic devShell — comandos:"
        echo "  ./scripts/ci/check.sh        # validación completa local"
        echo "  nix fmt -- --ci              # formato"
        echo "  nix flake check --no-build   # chequeo del flake"
      '';
    };
  };
}
