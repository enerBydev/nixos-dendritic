_: {
  flake.modules.nixos.dev-databases = { pkgs, ... }: {
    environment.systemPackages = with pkgs; [
      postgresql
      sqlite
      redis
    ];
  };
}
