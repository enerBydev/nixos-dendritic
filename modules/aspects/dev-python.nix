_: {
  flake.modules.nixos.dev-python = { pkgs, ... }: {
    environment.systemPackages = with pkgs; [
      python3
      uv
      poetry
      pipx
      ruff
      pyright
      mypy
      black
      virtualenv
      jupyter
    ];
  };
}
