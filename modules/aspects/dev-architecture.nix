_: {
  flake.modules.nixos.dev-databases = { pkgs, ... }: {
    environment.systemPackages = with pkgs; [
      postgresql
      sqlite
      redis
    ];
  };

  flake.modules.nixos.dev-architecture = { pkgs, ... }: {
    environment.systemPackages = with pkgs; [
      plantuml
      mermaid-cli
      pandoc
      typst
      graphviz
      d2
    ];
  };
}
