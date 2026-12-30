_: {
  flake.modules.nixos.dev-rust = { pkgs, ... }: {
    environment.systemPackages = with pkgs; [
      rustc
      cargo
      clippy
      rustfmt
      rust-analyzer
      cargo-nextest
      cargo-watch
      sccache
      mold
      lld
    ];
  };
}
