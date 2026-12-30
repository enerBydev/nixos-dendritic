_: {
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
