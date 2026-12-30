_: {
  flake.modules.nixos.dev-node = { pkgs, ... }: {
    environment.systemPackages = with pkgs; [
      nodejs_24
      pnpm
      corepack
      bun
      typescript
      tsx
      vue-language-server
      vscode-langservers-extracted
      prettier
      eslint
      biome
    ];
  };
}
