_: {
  flake.modules.nixos.dev-dotnet = { pkgs, ... }: {
    environment.systemPackages = with pkgs; [
      dotnet-sdk_10
      csharp-ls
    ];
  };
}
